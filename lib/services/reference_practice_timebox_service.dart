import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../core/storage/user_scope.dart';
import '../features/skills/speaking/data/speaking_forecast_repository.dart';
import '../features/skills/speaking/models/speaking_model.dart';
import '../features/skills/writing/data/writing_catalog_repository.dart';
import '../features/skills/writing/data/writing_task2_completion.dart';
import '../features/skills/writing/models/writing_model.dart';
import 'practice_review_deadline.dart';

enum ReferencePracticeKind { speaking, writing }

/// An optional reference-practice target, not a score, completion estimate,
/// recording, essay or new permission. The lease is transient and never saved.
class ReferencePracticeTimeboxTarget {
  const ReferencePracticeTimeboxTarget._({
    required this.kind,
    required this.id,
    required this.title,
    required this.fingerprint,
    required this.lease,
    this.topic,
    this.prompt,
  });

  final ReferencePracticeKind kind;
  final String id, title, fingerprint;
  final UserLease lease;
  final SpeakingTopic? topic;
  final WritingPrompt? prompt;

  String get route => kind == ReferencePracticeKind.speaking
      ? '/speaking/practice'
      : '/writing/practice';

  Map<String, dynamic> get routeExtra => {
        if (topic != null) 'topic': topic!,
        if (prompt != null) 'prompt': prompt!,
        'launchLease': lease,
      };
}

/// Resolve the same source and typed destination as the existing Learning
/// routes. A fresh publication read is required both before display and at
/// the tap; if a destination's shared catalogue differs, fail closed rather
/// than replacing its cache or opening a different prompt.
class ReferencePracticeTimeboxService {
  ReferencePracticeTimeboxService(this.lease)
      : _routeSpeaking = _speakingRouteTopics,
        _freshSpeaking = SpeakingForecastRepository.loadFreshReferenceTopics,
        _routeWriting = WritingCatalogRepository.instance.getPrompts,
        _freshWriting = WritingCatalogRepository.instance.getFreshPrompts;

  @visibleForTesting
  ReferencePracticeTimeboxService.fixture(
    this.lease, {
    required Future<List<SpeakingTopic>> Function() routeSpeaking,
    required Future<List<SpeakingTopic>> Function() freshSpeaking,
    required Future<List<WritingPrompt>> Function() routeWriting,
    required Future<List<WritingPrompt>> Function() freshWriting,
  })  : _routeSpeaking = routeSpeaking,
        _freshSpeaking = freshSpeaking,
        _routeWriting = routeWriting,
        _freshWriting = freshWriting;

  final UserLease lease;
  final Future<List<SpeakingTopic>> Function() _routeSpeaking, _freshSpeaking;
  final Future<List<WritingPrompt>> Function() _routeWriting, _freshWriting;
  static const maxWait = Duration(seconds: 12);

  bool get _current => lease.owner != null && lease.isCurrent;

  static Future<List<SpeakingTopic>> _speakingRouteTopics() async {
    await SpeakingForecastRepository.ensureLoaded();
    return SpeakingForecastRepository.getAllTopics();
  }

  static bool _identifier(String id) =>
      id.isNotEmpty && id.length <= 160 && id.trim() == id;

  // Exact public prompt projection. Include all displayed question and cue
  // content, not the learner's answer or a title-only comparison.
  static String? _speakingFingerprint(SpeakingTopic topic) {
    if (!_identifier(topic.id) || topic.title.trim().isEmpty ||
        topic.questions.isEmpty) {
      return null;
    }
    final ids = <String>{};
    for (final question in topic.questions) {
      if (!_identifier(question.id) || !ids.add(question.id) ||
          question.questionText.trim().isEmpty ||
          (question.part == SpeakingPart.part2 &&
              (question.cueCardPrompts?.isEmpty != false ||
                question.cueCardPrompts!.any((point) => point.trim().isEmpty)))) {
        return null;
      }
    }
    return sha256.convert(utf8.encode(jsonEncode([
      topic.id, topic.title, topic.titleVi, topic.quarter, topic.categoryTag,
      topic.partNumber, topic.isCompulsory, topic.tagLabel, topic.bandTarget,
      for (final question in topic.questions)
        [
          question.id, question.part.name, question.questionText,
          question.cueCardPrompts, question.ideaHints,
          question.audioDurationSeconds, question.sampleAnswerBand8,
          for (final word in question.usefulVocab)
            [word.word, word.ipa, word.type, word.meaning, word.example],
        ],
    ]))).toString();
  }

  // Speaking confirmation receipts bind the full Forecast catalogue release,
  // not only the selected prompt. A changed sibling topic therefore also
  // invalidates a stale destination cache or the previously shown proposal.
  static String? _speakingCatalogueFingerprint(List<SpeakingTopic> rows) {
    if (rows.isEmpty) return null;
    final fingerprints = <String, String>{};
    for (final topic in rows) {
      final fingerprint = _speakingFingerprint(topic);
      if (fingerprint == null || fingerprints.containsKey(topic.id)) {
        return null;
      }
      fingerprints[topic.id] = fingerprint;
    }
    final ids = fingerprints.keys.toList()..sort();
    return sha256.convert(utf8.encode(jsonEncode([
      for (final id in ids) [id, fingerprints[id]],
    ]))).toString();
  }

  static String? _writingFingerprint(WritingPrompt prompt) =>
      prompt.title.trim().isEmpty || prompt.timeMinutes <= 0
          ? null : writingTask2PromptFingerprint(prompt);

  /// Explicit selected skills only; no guessed preference from a goal.
  /// Stable order is not a personal rank or a model-generated plan.
  Future<ReferencePracticeTimeboxTarget?> choose(Set<String> explicitSkills) async {
    if (!_current) return null;
    final deadline = PracticeReviewDeadline(maxWait);
    for (final kind in ReferencePracticeKind.values) {
      if (!explicitSkills.contains(kind.name)) continue;
      if (!_current || deadline.expired) return null;
      final target = await _resolve(kind, deadline);
      if (!_current || deadline.expired) return null;
      if (target != null) return target;
    }
    return null;
  }

  /// Enumerate the same exact public routes for new-action ranking.
  Future<List<ReferencePracticeTimeboxTarget>> collectCurrent(
      Set<String> explicitSkills, PracticeReviewDeadline deadline) async {
    if (!_current) return const [];
    final result = <ReferencePracticeTimeboxTarget>[];
    for (final kind in ReferencePracticeKind.values) {
      if (!explicitSkills.contains(kind.name)) continue;
      if (!_current || deadline.expired) return const [];
      await _resolve(kind, deadline, collect: result);
    }
    return !_current || deadline.expired
        ? const [] : List.unmodifiable(result);
  }

  static bool sameSpeakingTopic(SpeakingTopic first, SpeakingTopic second) {
    final fingerprint = _speakingFingerprint(first);
    return fingerprint != null && fingerprint == _speakingFingerprint(second);
  }

  /// Compute the current full catalogue digest once, not for every topic.
  static Map<String, String> currentSpeakingFingerprints(
      List<SpeakingTopic> current) {
    final catalogue = _speakingCatalogueFingerprint(current);
    if (catalogue == null) return const {};
    return {
      for (final topic in current)
        topic.id: sha256.convert(utf8.encode(jsonEncode([
          catalogue, _speakingFingerprint(topic),
        ]))).toString(),
    };
  }

  /// Verified completion coverage belongs to the full current source.
  static bool sameSpeakingSnapshot(ReferencePracticeTimeboxTarget target,
      List<SpeakingTopic> current) {
    final catalogue = _speakingCatalogueFingerprint(current);
    final topic = current.where((row) => row.id == target.id).singleOrNull;
    if (target.kind != ReferencePracticeKind.speaking ||
        catalogue == null || topic == null) {
      return false;
    }
    final fingerprint = _speakingFingerprint(topic);
    return fingerprint != null && target.fingerprint ==
        sha256.convert(utf8.encode(jsonEncode([catalogue, fingerprint]))).toString();
  }

  Future<ReferencePracticeTimeboxTarget?> revalidate(
      ReferencePracticeTimeboxTarget shown) async {
    if (!_current || !shown.lease.isCurrent ||
        !identical(lease.scope, shown.lease.scope) ||
        lease.owner != shown.lease.owner ||
        lease.generation != shown.lease.generation) {
      return null;
    }
    return _resolve(shown.kind, PracticeReviewDeadline(maxWait), shown: shown);
  }

  Future<ReferencePracticeTimeboxTarget?> _resolve(
    ReferencePracticeKind kind,
    PracticeReviewDeadline deadline, {
    ReferencePracticeTimeboxTarget? shown,
    List<ReferencePracticeTimeboxTarget>? collect,
  }) async {
    try {
      if (!_current || deadline.expired) return null;
      if (kind == ReferencePracticeKind.speaking) {
        final routeRows = await deadline.run(_routeSpeaking);
        if (!_current || deadline.expired) return null;
        final freshRows = await deadline.run(_freshSpeaking);
        if (!_current || deadline.expired) return null;
        final catalogue = _speakingCatalogueFingerprint(routeRows);
        if (catalogue == null ||
            _speakingCatalogueFingerprint(freshRows) != catalogue) {
          return null;
        }
        for (final topic in routeRows) {
          if (shown != null && topic.id != shown.id) continue;
          final topicFingerprint = _speakingFingerprint(topic);
          if (topicFingerprint == null) continue;
          final fingerprint = sha256.convert(utf8.encode(
              jsonEncode([catalogue, topicFingerprint]))).toString();
          if (shown != null &&
              (shown.fingerprint != fingerprint || shown.title != topic.title)) {
            continue;
          }
          if (!_current || deadline.expired) return null;
          final target = ReferencePracticeTimeboxTarget._(
              kind: kind, id: topic.id, title: topic.title,
              fingerprint: fingerprint, lease: lease, topic: topic);
          if (collect == null) return target;
          collect.add(target);
        }
      } else {
        final routeRows = await deadline.run(_routeWriting);
        if (!_current || deadline.expired) return null;
        final freshRows = await deadline.run(_freshWriting);
        if (!_current || deadline.expired) return null;
        for (final prompt in routeRows) {
          if (shown != null && prompt.id != shown.id) continue;
          final fingerprint = _writingFingerprint(prompt);
          if (fingerprint == null || (shown != null &&
              (shown.fingerprint != fingerprint || shown.title != prompt.title))) {
            continue;
          }
          if (routeRows.where((row) => row.id == prompt.id).length != 1) continue;
          final current = freshRows.where((row) => row.id == prompt.id).singleOrNull;
          if (current == null || _writingFingerprint(current) != fingerprint) continue;
          if (!_current || deadline.expired) return null;
          final target = ReferencePracticeTimeboxTarget._(
              kind: kind, id: prompt.id, title: prompt.title,
              fingerprint: fingerprint, lease: lease, prompt: prompt);
          if (collect == null) return target;
          collect.add(target);
        }
      }
    } catch (_) {
      // Missing, retired, changed or unreadable current reference source.
    }
    return null;
  }
}
