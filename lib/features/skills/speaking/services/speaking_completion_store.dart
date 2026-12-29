import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/storage/user_scope.dart';
import '../../../../core/storage/user_scoped_storage.dart';
import '../data/speaking_forecast_repository.dart';
import '../data/speaking_mock_data.dart';
import '../data/studydeck_speaking_starter_data.dart';
import '../models/speaking_model.dart';

enum SpeakingCompletionKind { typed, recorded, typedAndRecorded }

enum SpeakingCompletionWrite { saved, alreadySaved, guest, untracked }

/// Local confirmation metadata only. It is not a score, proficiency estimate,
/// answer transcript, recording, acoustic evidence, or cloud history.
class SpeakingCompletionReceipt {
  const SpeakingCompletionReceipt._({
    required this.sourceRelease,
    required this.topicId,
    required this.promptId,
    required this.part,
    required this.confirmedAtUtc,
    required this.kind,
  });

  final String sourceRelease, topicId, promptId;
  final SpeakingPart part;
  final DateTime confirmedAtUtc;
  final SpeakingCompletionKind kind;

  String get _key => jsonEncode([sourceRelease, topicId, part.name, promptId]);

  Map<String, dynamic> _json() => {
        'sourceRelease': sourceRelease,
        'topicId': topicId,
        'promptId': promptId,
        'part': part.name,
        'confirmedAtUtc': confirmedAtUtc.toIso8601String(),
        'kind': kind.name,
      };

  static SpeakingCompletionReceipt _parse(Object? value) {
    if (value is! Map<String, dynamic> ||
        !_exact(value, {
          'sourceRelease', 'topicId', 'promptId', 'part', 'confirmedAtUtc', 'kind',
        }) ||
        value['sourceRelease'] is! String ||
        value['topicId'] is! String ||
        value['promptId'] is! String ||
        value['part'] is! String ||
        value['confirmedAtUtc'] is! String ||
        value['kind'] is! String) {
      throw const FormatException('Invalid Speaking completion receipt');
    }
    final source = value['sourceRelease'] as String;
    final topicId = value['topicId'] as String;
    final promptId = value['promptId'] as String;
    final part = _enumByName(SpeakingPart.values, value['part'] as String);
    final kind = _enumByName(
        SpeakingCompletionKind.values, value['kind'] as String);
    final dateText = value['confirmedAtUtc'] as String;
    final date = DateTime.tryParse(dateText);
    if (part == null || kind == null || date == null || !date.isUtc ||
        date.toIso8601String() != dateText ||
        !_validStoredIdentity(source, topicId, promptId, part)) {
      throw const FormatException('Invalid Speaking completion receipt');
    }
    return SpeakingCompletionReceipt._(
      sourceRelease: source,
      topicId: topicId,
      promptId: promptId,
      part: part,
      confirmedAtUtc: date,
      kind: kind,
    );
  }

  static T? _enumByName<T extends Enum>(List<T> values, String name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}

bool _exact(Map<String, dynamic> value, Set<String> keys) =>
    value.length == keys.length && keys.every(value.containsKey);

const _forecastSource = 'studydeck.catalog.v1.speaking_forecast';
const _rouletteSource = 'studydeck.speaking.roulette.local.v1';
const _starterSource = 'studydeck.speaking.starter.authored_us.v1';
final _hash = RegExp(r'^[a-f0-9]{64}$');
final _forecastCompulsory = RegExp(r'^speaking_p1_compulsory_[1-9][0-9]*$');
final _forecastPart1 = RegExp(r'^speaking_p1_t[1-9][0-9]*$');
final _forecastPart23 = RegExp(r'^speaking_p23_t[1-9][0-9]*$');
final _positive = RegExp(r'^[1-9][0-9]*$');
final _roulettePrompt = RegExp(r'^roulette_[0-9]{2,6}$');

bool _withNumber(String value, String prefix) =>
    value.startsWith(prefix) && _positive.hasMatch(value.substring(prefix.length));

bool _forecastIdentity(String topicId, String promptId, SpeakingPart part) {
  if (topicId.length > 120 || promptId.length > 160) return false;
  if (_forecastCompulsory.hasMatch(topicId) || _forecastPart1.hasMatch(topicId)) {
    return part == SpeakingPart.part1 && _withNumber(promptId, '${topicId}_q');
  }
  if (!_forecastPart23.hasMatch(topicId)) return false;
  return switch (part) {
    SpeakingPart.part2 => promptId == '${topicId}_cue',
    SpeakingPart.part3 => _withNumber(promptId, '${topicId}_p3_q'),
    SpeakingPart.part1 => false,
  };
}

bool _validStoredIdentity(
    String release, String topicId, String promptId, SpeakingPart part) {
  if (release.startsWith('$_forecastSource@')) {
    return _hash.hasMatch(release.substring(_forecastSource.length + 1)) &&
        _forecastIdentity(topicId, promptId, part);
  }
  if (release.startsWith('$_starterSource@')) {
    return _hash.hasMatch(release.substring(_starterSource.length + 1)) &&
        topicId == StudyDeckSpeakingStarterData.topicId &&
        part == SpeakingPart.part1 &&
        StudyDeckSpeakingStarterData.topic.questions.any((question) => question.id == promptId);
  }
  if (release.startsWith('$_rouletteSource@')) {
    return _hash.hasMatch(release.substring(_rouletteSource.length + 1)) &&
        _roulettePrompt.hasMatch(promptId) && topicId == 'roulette_$promptId';
  }
  return false;
}

String _release(String source, List<List<Object>> projection) {
  // Source is public catalog metadata, never the learner's submitted response.
  // The full source digest distinguishes two revisions with reused prompt IDs.
  projection.sort((a, b) {
    final topic = (a[0] as String).compareTo(b[0] as String);
    return topic != 0 ? topic : (a[1] as String).compareTo(b[1] as String);
  });
  final digest = sha256.convert(utf8.encode(jsonEncode(projection))).toString();
  return '$source@$digest';
}

String? _rouletteRelease() {
  const roulette = SpeakingMockData.rouletteCards;
  if (roulette.isEmpty ||
      roulette.any((item) => !_roulettePrompt.hasMatch(item.id)) ||
      roulette.map((item) => item.id).toSet().length != roulette.length) {
    return null;
  }
  return _release(_rouletteSource, [
    for (final item in roulette)
      ['roulette_${item.id}', item.id, item.part.name, item.question, item.cuePoints],
  ]);
}

String? _forecastRelease({SpeakingTopic? topic, SpeakingQuestion? question,
    List<SpeakingTopic>? freshTopics}) {
  if ((topic == null) != (question == null)) return null;
  final topics = freshTopics ?? SpeakingForecastRepository.getAllTopics();
  if (topics.length != 112 ||
      topics.map((item) => item.id).toSet().length != topics.length) {
    return null;
  }
  final entries = <List<Object>>[];
  final seen = <String>{};
  var matched = topic == null && question == null;
  for (final knownTopic in topics) {
    for (final known in knownTopic.questions) {
      if (!_forecastIdentity(knownTopic.id, known.id, known.part) ||
          !seen.add(known.id) || known.questionText.trim().isEmpty ||
          (known.part == SpeakingPart.part2 &&
              !(known.cueCardPrompts?.isNotEmpty ?? false))) {
        return null;
      }
      final points = known.cueCardPrompts ?? const <String>[];
      entries.add([
        knownTopic.id, known.id, known.part.name, known.questionText, points,
      ]);
      if (topic != null && question != null &&
          knownTopic.id == topic.id && known.id == question.id &&
          known.part == question.part && known.questionText == question.questionText &&
          listEquals(points, question.cueCardPrompts ?? const <String>[])) {
        matched = true;
      }
    }
  }
  if (!matched || entries.length != 576) return null;
  return _release(_forecastSource, entries);
}

String? _starterRelease() {
  const topic = StudyDeckSpeakingStarterData.topic;
  final questions = topic.questions;
  if (questions.length != 3 ||
      questions.map((question) => question.id).toSet().length != questions.length) {
    return null;
  }
  final projection = <List<Object>>[];
  for (final question in questions) {
    final asset = StudyDeckSpeakingStarterData.assetFor(topic, question);
    final digest = StudyDeckSpeakingStarterData.audioSha256[question.id];
    if (asset == null || digest == null || !_hash.hasMatch(digest) ||
        question.questionText.trim().isEmpty) {
      return null;
    }
    projection.add([
      topic.id, question.id, question.part.name, question.questionText, asset, digest,
    ]);
  }
  return _release(_starterSource, projection);
}

/// Verify the exact displayed question against the current playable source.
/// Direct/fixture-only arbitrary route parameters never become a receipt.
String? _sourceFor(SpeakingTopic topic, SpeakingQuestion question) {
  if (topic.id == StudyDeckSpeakingStarterData.topicId) {
    return StudyDeckSpeakingStarterData.assetFor(topic, question) == null
        ? null
        : _starterRelease();
  }
  for (final card in SpeakingMockData.rouletteCards) {
    if (topic.id != 'roulette_${card.id}' || question.id != card.id) continue;
    if (question.part != card.part || question.questionText != card.question ||
        !listEquals(question.ideaHints, card.cuePoints) ||
        (question.cueCardPrompts?.isNotEmpty ?? false)) {
      return null;
    }
    return _rouletteRelease();
  }
  return _forecastRelease(topic: topic, question: question);
}

class SpeakingCompletionCoverage {
  const SpeakingCompletionCoverage(this.sourceRelease, this.completed, this.total);
  final String sourceRelease;
  final int completed, total;
}

/// Profile-only projection of a single retained owner snapshot. A null
/// retained count denotes a future-dated cohort, not confirmed zero.
class SpeakingProfileCohortCoverage {
  const SpeakingProfileCohortCoverage(this.retainedCount, this.current);
  final int? retainedCount;
  final SpeakingCompletionCoverage? current;
}

class SpeakingTopicCompletion {
  SpeakingTopicCompletion(this.total, this.completed,
      Map<SpeakingPart, SpeakingCompletionCoverage> byPart)
      : byPart = Map.unmodifiable(byPart);
  final int total, completed;
  final Map<SpeakingPart, SpeakingCompletionCoverage> byPart;
}

class SpeakingCompletionStore {
  SpeakingCompletionStore({UserScope? scope, UserLease? expectedLease})
      : _expected = expectedLease,
        _storage = UserScopedStorage(scope: expectedLease?.scope ?? scope);

  /// One versioned preferences key inside the existing owner scope envelope.
  static const storageKey = 'speaking.completion_receipts.v1';
  static const _maxReceipts = 4096;
  final UserLease? _expected;
  final UserScopedStorage _storage;

  void _validate({bool writing = false}) {
    final expected = _expected;
    if (expected != null) {
      expected.validate(writing: writing);
      if (expected.owner != _storage.lease.owner ||
          expected.generation != _storage.lease.generation ||
          !identical(expected.scope, _storage.lease.scope)) {
        throw const UserScopeException();
      }
    }
    _storage.lease.validate(writing: writing);
  }

  static List<SpeakingCompletionReceipt> _decode(String? raw) {
    if (raw == null) return [];
    if (raw.length > 2500000) {
      throw const FormatException('Invalid Speaking completion store');
    }
    try {
      final value = jsonDecode(raw);
      if (value is! Map<String, dynamic> ||
          !_exact(value, {'version', 'receipts'}) ||
          value['version'] != 1 || value['receipts'] is! List ||
          (value['receipts'] as List).length > _maxReceipts) {
        throw const FormatException('Invalid Speaking completion store');
      }
      final result = <SpeakingCompletionReceipt>[];
      final seen = <String>{};
      for (final item in value['receipts'] as List) {
        final receipt = SpeakingCompletionReceipt._parse(item);
        if (!seen.add(receipt._key)) {
          throw const FormatException('Duplicate Speaking completion receipt');
        }
        result.add(receipt);
      }
      return result;
    } catch (_) {
      throw const FormatException('Invalid Speaking completion store');
    }
  }

  /// Strict, account-scoped historical count. A missing receipt is not a zero
  /// score; denominator/current catalogue parity is a separate consumer decision.
  Future<List<SpeakingCompletionReceipt>> read() async {
    _validate();
    if (_storage.lease.owner == null) return const [];
    final receipts = await _storage.run(() async {
      _validate();
      return _decode((await _storage.open()).getString(storageKey));
    });
    _validate();
    return List.unmodifiable(receipts);
  }

  /// Preserve the original Forecast/Roulette historical count API. Starter
  /// receipts use their own count, never silently enlarge this denominator.
  Future<int> readCompletedPromptCount() => readLegacyCompletedPromptCount();

  /// Independent starter and legacy historical counts, so Profile never
  /// divides a starter receipt by Forecast/Roulette's denominators.
  Future<int> readLegacyCompletedPromptCount() async => (await read())
      .where((item) => item.sourceRelease.startsWith('$_forecastSource@') ||
          item.sourceRelease.startsWith('$_rouletteSource@')).length;

  Future<int> readStarterCompletedPromptCount() async => (await read())
      .where((item) => item.sourceRelease.startsWith('$_starterSource@')).length;

  static SpeakingCompletionCoverage? _verifiedCohort(
      List<SpeakingCompletionReceipt> receipts,
      String source, String? release, Set<String> currentKeys) {
    if (release == null || currentKeys.isEmpty) return null;
    final historical = receipts.where((receipt) =>
        receipt.sourceRelease.startsWith('$source@')).toList();
    if (historical.any((receipt) => receipt.sourceRelease != release ||
        !currentKeys.contains(receipt._key))) {
      return null;
    }
    return SpeakingCompletionCoverage(
        release, historical.length, currentKeys.length);
  }

  static SpeakingCompletionCoverage? _starterCoverage(
      List<SpeakingCompletionReceipt> receipts) {
    final release = _starterRelease();
    if (release == null) return null;
    const topic = StudyDeckSpeakingStarterData.topic;
    final keys = {
      for (final question in topic.questions)
        jsonEncode([release, topic.id, question.part.name, question.id]),
    };
    return _verifiedCohort(receipts, _starterSource, release, keys);
  }

  static SpeakingCompletionCoverage? _forecastCoverage(
      List<SpeakingCompletionReceipt> receipts,
      {List<SpeakingTopic>? freshTopics}) {
    final topics = freshTopics ?? SpeakingForecastRepository.getAllTopics();
    final release = _forecastRelease(freshTopics: topics);
    final keys = {
      if (release != null)
        for (final topic in topics)
          for (final question in topic.questions)
            jsonEncode([release, topic.id, question.part.name, question.id]),
    };
    return _verifiedCohort(receipts, _forecastSource, release, keys);
  }

  static SpeakingCompletionCoverage? _rouletteCoverage(
      List<SpeakingCompletionReceipt> receipts) {
    final release = _rouletteRelease();
    final keys = {
      if (release != null)
        for (final card in SpeakingMockData.rouletteCards)
          jsonEncode([release, 'roulette_${card.id}', card.part.name, card.id]),
    };
    return _verifiedCohort(receipts, _rouletteSource, release, keys);
  }

  Future<SpeakingCompletionCoverage?> readVerifiedStarterCoverage() async {
    _validate();
    if (_storage.lease.owner == null) return null;
    final receipts = await read();
    final result = _starterCoverage(receipts);
    _validate();
    return result;
  }

  /// Exact current source intersection only. This never loads or fetches
  /// Forecast; an unloaded/incomplete catalogue or any historical mismatch
  /// remains count-only for that source rather than a false zero/percentage.
  Future<({SpeakingCompletionCoverage? forecast, SpeakingCompletionCoverage? roulette})>
      readVerifiedCurrentCoverage() async {
    _validate();
    if (_storage.lease.owner == null) return (forecast: null, roulette: null);
    final receipts = await read();
    final forecast = _forecastCoverage(receipts);
    final roulette = _rouletteCoverage(receipts);
    _validate();
    return (forecast: forecast, roulette: roulette);
  }

  /// Profile's explicit current-reference query supplies the freshly verified
  /// topics. Empty source means unavailable; never substitute a stale cache.
  /// Only the Forecast cohort is read from one owner-scoped receipt snapshot.
  Future<SpeakingProfileCohortCoverage> readCurrentForecastCoverage(
      {required List<SpeakingTopic> freshTopics}) async {
    _validate(writing: true);
    final receipts = await read();
    _validate(writing: true);
    final rows = receipts.where((receipt) =>
        receipt.sourceRelease.startsWith('$_forecastSource@')).toList(growable: false);
    final now = DateTime.now().toUtc();
    if (rows.any((receipt) => receipt.confirmedAtUtc.isAfter(now))) {
      return const SpeakingProfileCohortCoverage(null, null);
    }
    SpeakingCompletionCoverage? current;
    try {
      current = _forecastCoverage(rows, freshTopics: freshTopics);
    } catch (_) {
      // Preserve verified history without claiming a current denominator.
    }
    _validate(writing: true);
    return SpeakingProfileCohortCoverage(rows.length, current);
  }

  /// All three disjoint Profile cohorts share one strict read. This avoids
  /// a later historical/Starter re-read observing different completions
  /// from the current Forecast/Roulette projection. A future confirmation
  /// is not current evidence; isolate the affected cohort without changing
  /// Learning's existing per-topic reads or the stored receipt.
  Future<({
    SpeakingProfileCohortCoverage forecast,
    SpeakingProfileCohortCoverage roulette,
    SpeakingProfileCohortCoverage starter,
  })> readProfileCoverage() async {
    _validate(writing: true);
    final receipts = await read();
    _validate(writing: true);
    final cutoff = DateTime.now().toUtc();

    SpeakingProfileCohortCoverage project(
        String source,
        SpeakingCompletionCoverage? Function(List<SpeakingCompletionReceipt>)
            verify) {
      final rows = receipts.where((receipt) =>
          receipt.sourceRelease.startsWith('$source@')).toList(growable: false);
      if (rows.any((receipt) => receipt.confirmedAtUtc.isAfter(cutoff))) {
        return const SpeakingProfileCohortCoverage(null, null);
      }
      SpeakingCompletionCoverage? current;
      try {
        current = verify(rows);
      } catch (_) {
        // Manifest failure cannot grant a current denominator. Preserve the
        // strictly read retained count for this cohort only.
      }
      return SpeakingProfileCohortCoverage(rows.length, current);
    }

    final forecast = project(_forecastSource, _forecastCoverage);
    final roulette = project(_rouletteSource, _rouletteCoverage);
    final starter = project(_starterSource, _starterCoverage);
    _validate(writing: true);
    return (forecast: forecast, roulette: roulette, starter: starter);
  }

  /// Filtered Roulette pool progress can only count exact current cards.
  /// One read, no source network. Unknown/mismatch is null, not zero.
  Future<Set<String>?> readVerifiedRoulettePromptIds() async {
    _validate();
    if (_storage.lease.owner == null) return null;
    final receipts = await read();
    final release = _rouletteRelease();
    if (release == null) return null;
    final keys = {
      for (final card in SpeakingMockData.rouletteCards)
        jsonEncode([release, 'roulette_${card.id}', card.part.name, card.id]),
    };
    final historical = receipts.where((receipt) =>
        receipt.sourceRelease.startsWith('$_rouletteSource@')).toList();
    if (keys.isEmpty || historical.any((receipt) =>
        receipt.sourceRelease != release || !keys.contains(receipt._key))) {
      return null;
    }
    _validate();
    return Set.unmodifiable(historical.map((receipt) => receipt.promptId));
  }

  /// One strict read, measured per current Forecast topic and actual Part.
  /// Catalogue screen must already load the actual complete source. A
  /// source mismatch, guest or unavailable manifest returns unknown (null)
  /// for the entire topic projection; never manufactures zero.
  Future<Map<String, SpeakingTopicCompletion>?> readVerifiedForecastTopicCoverage({
    DateTime? notAfterUtc,
  }) async {
    _validate();
    if (_storage.lease.owner == null) return null;
    final receipts = await read();
    final release = _forecastRelease();
    if (release == null) return null;
    final topics = SpeakingForecastRepository.getAllTopics();
    String key(SpeakingTopic topic, SpeakingQuestion question) =>
        jsonEncode([release, topic.id, question.part.name, question.id]);
    final currentKeys = {
      for (final topic in topics)
        for (final question in topic.questions) key(topic, question),
    };
    final historical = receipts.where((receipt) =>
        receipt.sourceRelease.startsWith('$_forecastSource@')).toList();
    if (currentKeys.isEmpty || historical.any((receipt) =>
        receipt.sourceRelease != release || !currentKeys.contains(receipt._key) ||
        (notAfterUtc != null && receipt.confirmedAtUtc.isAfter(notAfterUtc)))) {
      return null;
    }
    final confirmed = historical.map((receipt) => receipt._key).toSet();
    final result = <String, SpeakingTopicCompletion>{};
    for (final topic in topics) {
      final byPart = <SpeakingPart, SpeakingCompletionCoverage>{};
      var completed = 0;
      for (final part in SpeakingPart.values) {
        final questions = topic.questions.where((question) => question.part == part).toList();
        if (questions.isEmpty) continue;
        final matching = questions.where((question) =>
            confirmed.contains(key(topic, question))).length;
        completed += matching;
        byPart[part] = SpeakingCompletionCoverage(release, matching, questions.length);
      }
      result[topic.id] = SpeakingTopicCompletion(topic.questions.length, completed, byPart);
    }
    _validate();
    return Map.unmodifiable(result);
  }

  /// Only the original, current source prompt and explicit confirmation
  /// with typed words and/or a platform-prepared local recording qualify.
  /// Caller must separately verify its own current screen/lease and media state.
  Future<SpeakingCompletionWrite> record({
    required SpeakingTopic topic,
    required SpeakingQuestion question,
    required bool typed,
    required bool recorded,
    required DateTime confirmedAt,
  }) async {
    _validate();
    if (_storage.lease.owner == null) return SpeakingCompletionWrite.guest;
    if (!typed && !recorded) return SpeakingCompletionWrite.untracked;
    final release = _sourceFor(topic, question);
    if (release == null) return SpeakingCompletionWrite.untracked;
    final kind = typed && recorded
        ? SpeakingCompletionKind.typedAndRecorded
        : typed ? SpeakingCompletionKind.typed : SpeakingCompletionKind.recorded;
    final receipt = SpeakingCompletionReceipt._(
      sourceRelease: release, topicId: topic.id, promptId: question.id,
      part: question.part, confirmedAtUtc: confirmedAt.toUtc(), kind: kind,
    );
    _validate(writing: true);
    final outcome = await _storage.run(() async {
      _validate(writing: true);
      final prefs = await _storage.open();
      final existing = _decode(prefs.getString(storageKey));
      if (existing.any((item) => item._key == receipt._key)) {
        return SpeakingCompletionWrite.alreadySaved;
      }
      if (existing.length >= _maxReceipts) {
        throw StateError('Speaking completion receipt limit reached');
      }
      await prefs.setString(storageKey, jsonEncode({
        'version': 1,
        'receipts': [...existing.map((item) => item._json()), receipt._json()],
      }));
      _validate(writing: true);
      return SpeakingCompletionWrite.saved;
    });
    _validate(writing: true);
    return outcome;
  }
}
