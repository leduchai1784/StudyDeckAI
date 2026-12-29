import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/network/supabase_service.dart';
import '../core/storage/user_scope.dart';
import '../features/skills/reading/models/cloud_reading_models.dart';
import '../features/skills/reading/models/reading_full_exam.dart';
import 'assessment_service.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'practice_review_deadline.dart';
import 'reading_catalog_service.dart';
import 'reading_full_score_repository.dart';

typedef ReadingReviewHistoryReader = Future<List<ReadingFullPracticeScore>>
    Function();

/// In-memory Reading action tied to the originating learner and exact public view.
/// It is not a route authorization or a release token. The destination still
/// performs its regular fresh catalog/scoring checks before offering Start.
class ReadingReviewLaunch {
  ReadingReviewLaunch._(this._lease, this._recheck);

  final UserLease _lease;
  final Future<bool> Function() _recheck;

  bool get isCurrent => _lease.owner != null && _lease.isCurrent;

  Future<bool> revalidate() async {
    if (!isCurrent) return false;
    try {
      final ready = await _recheck();
      return isCurrent && ready;
    } catch (_) {
      return false;
    }
  }
}

/// Optional rule-based review from a real, acknowledged Cam15 Test 4 result.
/// No estimated proficiency, band, duration or wrong-vs-blank inference.
///
/// Only this test has the owner-enabled immutable full-exam release contract:
/// stage rejects a different SHA, and get_reading_full_exam revalidates the
/// current catalog and answer-map hashes, consent and request access. The
/// RPC does NOT return the release SHA; the retained receipt pin is not a
/// server-returned hash. Never extend this resolver to another test by title.
class ReadingReviewRecommendation {
  ReadingReviewRecommendation({
    UserScope? scope,
    DateTime Function()? now,
    ReadingReviewHistoryReader? readHistory,
    ReadingCatalogService? catalog,
    AssessmentService? assessment,
  })  : _lease = (scope ?? UserScope.instance).capture(),
        _now = now ?? DateTime.now,
        _readHistory = readHistory ??
            ReadingFullScoreRepository(scope: scope).readReceipts,
        _catalog = catalog ?? ReadingCatalogService(),
        _readReady = assessment?.getFullReadingContent ??
            ((id) => AssessmentService(
                    SupabaseService.instance.client, scope: scope)
                .getFullReadingContent(id));

  final UserLease _lease;
  final DateTime Function() _now;
  final ReadingReviewHistoryReader _readHistory;
  final ReadingCatalogService _catalog;
  final Future<Map<String, dynamic>> Function(String) _readReady;
  static const recentWindow = Duration(days: 14);
  static const tapMaxWait = Duration(seconds: 3);
  static final _uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  /// Latest genuine retained result of this single exact test. A newer good,
  /// future, conflicting or incomplete-to-validate receipt suppresses older
  /// scores rather than searching backwards for a convenient recommendation.
  Future<ReadingFullPracticeScore?> readCandidate(
      PracticeReviewDeadline deadline, DateTime now) async {
    if (_lease.owner == null || !_lease.isCurrent) return null;
    final rows = await deadline.run(_readHistory);
    _lease.validate(writing: true);
    if (deadline.expired ||
        rows.isEmpty ||
        rows.length > ReadingFullScoreRepository.historyLimit) {
      return null;
    }
    final ids = <String>{};
    for (final row in rows) {
      if (row.attemptId.length != 36 ||
          !_uuid.hasMatch(row.attemptId) ||
          !ids.add(row.attemptId) ||
          row.correct < 0 ||
          row.correct > ReadingFullPracticeScore.total ||
          (row.answeredCount != null &&
              (row.answeredCount! < row.correct ||
                  row.answeredCount! > ReadingFullPracticeScore.total))) {
        return null;
      }
    }
    final ordered = rows.toList()..sort((a, b) {
      final date = b.receivedAt.compareTo(a.receivedAt);
      return date != 0 ? date : a.attemptId.compareTo(b.attemptId);
    });
    final latest = ordered.first;
    final answered = latest.answeredCount;
    if (ordered.any((row) =>
            row.receivedAt == latest.receivedAt &&
            (row.correct != latest.correct ||
                row.answeredCount != latest.answeredCount)) ||
        latest.receivedAt.isAfter(now) ||
        latest.receivedAt.isBefore(now.subtract(recentWindow)) ||
        answered == null ||
        answered - latest.correct < 2) {
      return null;
    }
    return latest;
  }

  static bool _fields(Object? raw, Set<String> expected) =>
      raw is Map && raw.length == expected.length &&
      expected.containsAll(raw.keys);

  static bool _publicDto(Map<String, dynamic> payload) {
    final sections = payload['sections'], questions = payload['questions'];
    return _fields(payload, {'resource_id', 'kind', 'sections', 'questions'}) &&
        sections is List &&
        sections.every((row) => _fields(row, {'id', 'title', 'body'})) &&
        questions is List &&
        questions.every((row) =>
            _fields(row, {'id', 'number', 'prompt', 'type', 'options'}));
  }

  // Equality of public view between suggestion and tap only; this is not the
  // private server release SHA. Canonical key order avoids JSONB reordering.
  static Object? _canonical(Object? value) {
    if (value is List) return value.map(_canonical).toList();
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    return value;
  }

  Future<({ReadingFullExam exam, String viewFingerprint})> _check(
      ReadingCatalogItem item, PracticeReviewDeadline deadline,
      {Map<String, dynamic>? currentCapability}) async {
    _lease.validate(writing: true);
    final passages = await deadline.run(() => _catalog.loadTest(item));
    _lease.validate(writing: true);
    final Map<String, dynamic> payload = currentCapability ??
        await deadline.run<Map<String, dynamic>>(() => _readReady(item.id));
    _lease.validate(writing: true);
    if (deadline.expired || !_publicDto(payload)) {
      throw const FormatException('Reading review unavailable');
    }
    final exam = ReadingFullExam.parse(item, passages, payload);
    final viewFingerprint = sha256.convert(utf8.encode(jsonEncode([
      _canonical(payload),
      for (final part in exam.parts)
        [
          part.number, part.title, part.body,
          for (final q in part.questions)
            [
              q.id, q.number, q.prompt, q.instructions, q.choose,
              for (final option in q.options) [option.value, option.label],
            ],
        ],
    ]))).toString();
    return (exam: exam, viewFingerprint: viewFingerprint);
  }

  Future<ReadingCatalogItem?> _target(PracticeReviewDeadline deadline) async {
    _lease.validate(writing: true);
    final rows = await deadline.run(() => _catalog.listTests());
    _lease.validate(writing: true);
    final matches = rows.where((row) =>
        row.id == ReadingFullPracticeScore.testId).toList();
    if (matches.length != 1) return null;
    final item = matches.single;
    if (item.book != 15 ||
        item.number != 4 ||
        item.questionCount != ReadingFullPracticeScore.total ||
        item.title.trim().isEmpty) {
      return null;
    }
    return item;
  }

  Future<Map<String, dynamic>> _starterCapability(
      PracticeReviewDeadline deadline) async {
    _lease.validate(writing: true);
    final payload = await deadline.run(
        () => _readReady(ReadingFullPracticeScore.testId));
    _lease.validate(writing: true);
    if (deadline.expired || !_publicDto(payload) ||
        payload['kind'] != 'reading' ||
        payload['resource_id'] != ReadingFullPracticeScore.testId ||
        (payload['sections'] as List).length != 3 ||
        (payload['questions'] as List).length != ReadingFullPracticeScore.total) {
      throw const FormatException('Reading starter unavailable');
    }
    return payload;
  }

  /// An exact currently scoreable public Reading starter, independent of any
  /// retained receipt. Read-only and scoped to the initiating owner; the same
  /// capability check is repeated at tap time. No duration, score or band
  /// is inferred from the catalog or the learner's preferences.
  Future<FirstLessonSuggestion?> starter() async {
    if (_lease.owner == null || !_lease.isCurrent) return null;
    final deadline = PracticeReviewDeadline(const Duration(seconds: 6));
    try {
      // A preview catalog row alone conveys no scoring permission. First
      // check the exact authenticated capability; a denied/invalid response
      // must not cause any extra preview catalog reads.
      final initialCapability = await _starterCapability(deadline);
      final item = await _target(deadline);
      if (item == null) return null;
      final initial = await _check(item, deadline,
          currentCapability: initialCapability);
      _lease.validate(writing: true);
      if (deadline.expired) return null;
      final launch = ReadingReviewLaunch._(_lease, () async {
        final tap = PracticeReviewDeadline(tapMaxWait);
        final capability = await _starterCapability(tap);
        final target = await _target(tap);
        if (target == null || target.title != item.title) return false;
        final current = await _check(target, tap,
            currentCapability: capability);
        _lease.validate(writing: true);
        return !tap.expired &&
            current.viewFingerprint == initial.viewFingerprint;
      });
      return FirstLessonSuggestion(
        id: item.id,
        title: initial.exam.title,
        route: Uri(path: '/reading', queryParameters: {'test': item.id})
            .toString(),
        extra: launch,
      );
    } catch (_) {
      return null;
    }
  }

  Future<EntryCheckRecommendation?> resolve(
      ReadingFullPracticeScore score, PracticeReviewDeadline deadline) async {
    if (_lease.owner == null || !_lease.isCurrent) return null;
    final now = _now().toUtc();
    final answered = score.answeredCount;
    if (score.receivedAt.isAfter(now) ||
        score.receivedAt.isBefore(now.subtract(recentWindow)) ||
        answered == null ||
        answered - score.correct < 2) {
      return null;
    }
    final item = await _target(deadline);
    if (item == null) return null;
    final initial = await _check(item, deadline);
    _lease.validate(writing: true);
    if (deadline.expired) return null;

    bool same(ReadingFullPracticeScore? latest) =>
        latest != null &&
        latest.attemptId == score.attemptId &&
        latest.correct == score.correct &&
        latest.answeredCount == answered &&
        latest.receivedAt == score.receivedAt;

    // The catalog and capability requests can overlap a newly saved receipt.
    final latest = await readCandidate(deadline, _now().toUtc());
    if (!_lease.isCurrent || deadline.expired || !same(latest)) return null;

    final launch = ReadingReviewLaunch._(_lease, () async {
      final tap = PracticeReviewDeadline(tapMaxWait);
      if (!same(await readCandidate(tap, _now().toUtc()))) return false;
      final target = await _target(tap);
      if (target == null || target.title != item.title) return false;
      final current = await _check(target, tap);
      _lease.validate(writing: true);
      if (tap.expired || current.viewFingerprint != initial.viewFingerprint) {
        return false;
      }
      // The learner may have obtained another result during the network read.
      final latest = await readCandidate(tap, _now().toUtc());
      return !tap.expired && same(latest);
    });
    return EntryCheckRecommendation(
      FirstLessonSuggestion(
        id: item.id,
        title: initial.exam.title,
        route: Uri(path: '/reading', queryParameters: {'test': item.id})
            .toString(),
        extra: launch,
      ),
      'Lần nhận kết quả Reading gần đây, bạn đúng '
      '${score.correct}/40 câu, đã trả lời $answered/40. '
      'Bạn có thể luyện lại đề này.',
    );
  }
}
