import '../core/storage/user_scope.dart';
import '../features/skills/listening/data/ipa_bundled_catalog.dart';
import '../features/skills/listening/models/dictation_model.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'ipa_progress_service.dart';
import 'listening_service.dart';
import 'practice_review_deadline.dart';
import 'tts_service.dart';

typedef IpaReviewReceiptReader = Future<IpaExactPracticeReceipt?> Function(DateTime now);
typedef IpaReviewPairReader = Future<IpaMinimalPairCategory?> Function(String pairId);
typedef IpaReviewSettingsReader = Future<IpaTtsSettings?> Function();

/// A typed navigation capability, not raw route parameters. The destination
/// performs a fresh check of the same exact receipt, approved pair and device
/// TTS configuration before displaying anything.
class IpaExactReviewLaunch {
  IpaExactReviewLaunch._(this._service, this._receipt, this._settings)
      : pairId = _receipt.categoryId;
  final IpaExactReviewRecommendation _service;
  final IpaExactPracticeReceipt _receipt;
  final IpaTtsSettings _settings;
  final String pairId;
  UserLease get lease => _service._lease;
  bool get isCurrent => lease.owner != null && lease.isCurrent;
  String get sourceFingerprint => _receipt.contentFingerprint;
  bool belongsTo(UserLease owner) => isCurrent && _receipt.belongsTo(owner);
  bool sameIdentity(IpaExactReviewLaunch other) =>
      isCurrent && other.isCurrent && belongsTo(other.lease) &&
      _settings == other._settings && _receipt.sameReceipt(other._receipt);

  Future<IpaMinimalPairCategory?> resolvePair() async {
    if (!isCurrent) return null;
    return _service._verifiedPair(_receipt,
        PracticeReviewDeadline(const Duration(seconds: 10)),
        expectedSettings: _settings).then((value) => value?.pair);
  }
}

/// Current approved original IPA answer-choice evidence only. This does not
/// estimate pronunciation, a Listening band or whether a human heard audio.
class IpaExactReviewRecommendation {
  IpaExactReviewRecommendation({
    UserScope? scope,
    DateTime Function()? now,
    IpaReviewReceiptReader? readReceipt,
    IpaReviewPairReader? readPair,
    IpaReviewSettingsReader? readSettings,
  }) : _lease = (scope ?? UserScope.instance).capture(),
      _now = now ?? DateTime.now,
      _readReceipt = readReceipt ?? ((now) async {
        final service = IpaProgressService(scope: scope);
        try {
          return await service.readLatestExactMissedReview(now);
        } finally {
          service.dispose();
        }
      }),
      _readPair = readPair ?? ListeningService.effective.fetchApprovedIpaReviewPair,
      _readSettings = readSettings ?? TtsService().readIpaScoringSettings;

  final UserLease _lease;
  final DateTime Function() _now;
  final IpaReviewReceiptReader _readReceipt;
  final IpaReviewPairReader _readPair;
  final IpaReviewSettingsReader _readSettings;

  Future<IpaExactPracticeReceipt?> readCandidate(
      PracticeReviewDeadline budget, DateTime now) async {
    if (_lease.owner == null || !_lease.isCurrent) return null;
    try {
      final candidate = await budget.run(() => _readReceipt(now));
      if (!_lease.isCurrent || budget.expired || candidate == null ||
          !candidate.belongsTo(_lease) ||
          candidate.completedAt.isAfter(now) ||
          candidate.completedAt.isBefore(now.subtract(const Duration(days: 14))) ||
          candidate.correct >= candidate.total) {
        return null;
      }
      return candidate;
    } catch (_) {
      return null;
    }
  }

  Future<({IpaMinimalPairCategory pair, IpaTtsSettings settings})?> _verifiedPair(
      IpaExactPracticeReceipt candidate, PracticeReviewDeadline budget,
      {IpaTtsSettings? expectedSettings}) async {
    if (_lease.owner == null || !_lease.isCurrent ||
        !candidate.belongsTo(_lease)) {
      return null;
    }
    try {
      final settings = await budget.run(_readSettings);
      if (!_lease.isCurrent || budget.expired || settings == null ||
          (expectedSettings != null && settings != expectedSettings)) {
        return null;
      }
      final pair = await budget.run(() => _readPair(candidate.categoryId));
      if (!_lease.isCurrent || budget.expired || pair == null ||
          IpaBundledCatalog.hasPartialSource(pair) ||
          (settings.locale == 'en-US' && IpaBundledCatalog.hasMatchingClip(pair)) ||
          !candidate.matchesPair(pair, locale: settings.locale,
              rate: settings.rate, browserTts: settings.browserTts)) {
        return null;
      }
      final latest = await readCandidate(budget, _now().toUtc());
      final freshSettings = await budget.run(_readSettings);
      if (!_lease.isCurrent || budget.expired || latest == null ||
          !candidate.sameReceipt(latest) || settings != freshSettings) {
        return null;
      }
      return (pair: pair, settings: settings);
    } catch (_) {
      return null;
    }
  }

  Future<EntryCheckRecommendation?> resolve(
      IpaExactPracticeReceipt candidate, PracticeReviewDeadline budget) async {
    final result = await _verifiedPair(candidate, budget);
    if (result == null || !_lease.isCurrent || budget.expired) return null;
    final pair = result.pair;
    final launch = IpaExactReviewLaunch._(this, candidate, result.settings);
    return EntryCheckRecommendation(
      FirstLessonSuggestion(id: pair.id, title: pair.soundPairTitle,
          route: '/listening/ipa', extra: launch),
      'Lượt phân biệt âm IPA gần đây: đúng ${candidate.correct}/${candidate.total} câu. '
      'Ôn lại cặp âm này.',
    );
  }
}
