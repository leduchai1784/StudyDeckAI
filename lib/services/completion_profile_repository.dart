import '../core/storage/user_scope.dart';
import '../features/skills/speaking/data/speaking_forecast_repository.dart';
import '../features/skills/speaking/models/speaking_model.dart';
import '../models/roadmap_section_progress.dart';
import '../features/skills/speaking/services/speaking_completion_store.dart';
import '../features/skills/speaking/services/shadowing_completion_store.dart';
import '../features/skills/writing/data/writing_original_completion.dart';
import '../features/skills/writing/data/writing_task2_completion.dart';

/// Learner-confirmed completion metadata only. Does not expose a score,
/// voice recording, essay, inferred band, or current denominator without
/// exact same-release source evidence.
class CompletionProfileRepository {
  CompletionProfileRepository({required this.lease});
  final UserLease lease;

  Future<CompletionProfileSnapshot> read() async {
    lease.validate(writing: true);
    final speaking = await _readSpeakingSnapshot();
    final shadowing = await readShadowing();
    final writing = await readWriting();
    lease.validate(writing: true);
    return CompletionProfileSnapshot(
      speaking: speaking.overall,
      forecast: speaking.forecast,
      roulette: speaking.roulette,
      shadowing: shadowing,
      writing: writing,
      starter: speaking.starter,
    );
  }

  Future<ProfileCoverageEvidence> readCurrentSpeaking({
    bool refreshCatalog = false,
  }) => _safe(() async {
        final store = SpeakingCompletionStore(expectedLease: lease);
        final SpeakingProfileCohortCoverage forecast;
        if (refreshCatalog) {
          List<SpeakingTopic> topics = const [];
          try {
            topics = await SpeakingForecastRepository.loadFreshReferenceTopics();
          } on UserScopeException {
            rethrow;
          } catch (_) {
            // Unavailable/changed source cannot grant a denominator. Retain
            // local history separately; never fall back to shared cache.
          }
          lease.validate(writing: true);
          forecast = await store.readCurrentForecastCoverage(freshTopics: topics);
        } else {
          forecast = (await store.readProfileCoverage()).forecast;
        }
        if (forecast.current == null && forecast.retainedCount == 0) {
          return const ProfileCoverageEvidence.notTracked();
        }
        return _cohort(forecast);
      });


  /// Current, explicitly confirmed reference Task 2 prompts only. Older
  /// revisions remain in local history, not in the live source numerator.
  Future<ProfileCoverageEvidence> readCurrentWritingTask2({
    WritingTask2CompletionRepository? repository,
  }) => _safe(() async {
    final source = repository ?? WritingTask2CompletionRepository(lease: lease);
    if (!identical(source.lease.scope, lease.scope) ||
        source.lease.owner != lease.owner ||
        source.lease.generation != lease.generation) {
      throw const UserScopeException();
    }
    final current = await source.currentCatalogueFingerprints(refresh: true)
        .timeout(const Duration(seconds: 20));
    lease.validate(writing: true);
    if (current.isEmpty) return const ProfileCoverageEvidence.notTracked();
    final digest = RegExp(r'^[a-f0-9]{64}$');
    if (current.entries.any((row) =>
        row.key.isEmpty || row.key != row.key.trim() ||
        !digest.hasMatch(row.value))) {
      throw const FormatException('Invalid current Task 2 coverage');
    }
    final receipts = await source.read();
    lease.validate(writing: true);
    final cutoff = DateTime.now().toUtc();
    final completed = <String>{};
    for (final receipt in receipts) {
      if (current[receipt.promptId] != receipt.contentFingerprint) {
        continue;
      }
      if (receipt.confirmedAt.isAfter(cutoff)) {
        return const ProfileCoverageEvidence.readFailed();
      }
      completed.add(receipt.promptId);
    }
    return ProfileCoverageEvidence.count(completed.length, total: current.length);
  });

  Future<ProfileCoverageEvidence> readWriting() => _safe(() async {
        final receipts = await WritingOriginalCompletionRepository(lease: lease)
            .read();
        lease.validate(writing: true);
        final cutoff = DateTime.now().toUtc();
        if (receipts.any((row) => row.confirmedAt.isAfter(cutoff))) {
          return const ProfileCoverageEvidence.readFailed();
        }
        final historical = receipts.map((row) => row.promptId).toSet();
        final current = currentOriginalWritingPromptFingerprints;
        final validDigest = RegExp(r'^[a-f0-9]{64}$');
        if (current.isEmpty ||
            current.entries.any((entry) =>
                entry.key.trim().isEmpty ||
                entry.key != entry.key.trim() ||
                !validDigest.hasMatch(entry.value))) {
          return ProfileCoverageEvidence.count(historical.length);
        }
        final currentIds = <String>{};
        for (final row in receipts) {
          if (current[row.promptId] != row.contentFingerprint) {
            // A changed visual/prompt release is historical, not current.
            return ProfileCoverageEvidence.count(historical.length);
          }
          currentIds.add(row.promptId);
        }
        return ProfileCoverageEvidence.count(
            currentIds.length, total: current.length);
      });

  Future<ProfileCoverageEvidence> readStarter() async =>
      (await _readSpeakingSnapshot()).starter;

  Future<ProfileCoverageEvidence> readShadowing() => _safe(() async {
        final snapshot = await ShadowingCompletionStore(expectedLease: lease)
            .readProfileCoverage();
        lease.validate(writing: true);
        final historical = snapshot.retainedCount;
        if (historical == null) {
          return const ProfileCoverageEvidence.readFailed();
        }
        final current = snapshot.current;
        return current == null
            ? ProfileCoverageEvidence.count(historical)
            : ProfileCoverageEvidence.count(current.completed, total: current.total);
      });

  Future<({
    ProfileCoverageEvidence overall,
    ProfileCoverageEvidence? forecast,
    ProfileCoverageEvidence? roulette,
  })> readSpeaking() async {
    final snapshot = await _readSpeakingSnapshot();
    return (
      overall: snapshot.overall,
      forecast: snapshot.forecast,
      roulette: snapshot.roulette,
    );
  }

  static ProfileCoverageEvidence _cohort(SpeakingProfileCohortCoverage value) {
    final count = value.retainedCount;
    if (count == null) return const ProfileCoverageEvidence.readFailed();
    final current = value.current;
    return current == null
        ? ProfileCoverageEvidence.count(count)
        : ProfileCoverageEvidence.count(current.completed, total: current.total);
  }

  /// One store read for the legacy aggregate, independent source rows and
  /// Starter. Never join separately timed owner snapshots.
  Future<({
    ProfileCoverageEvidence overall,
    ProfileCoverageEvidence? forecast,
    ProfileCoverageEvidence? roulette,
    ProfileCoverageEvidence starter,
  })> _readSpeakingSnapshot() async {
    lease.validate(writing: true);
    try {
      final snapshot = await SpeakingCompletionStore(expectedLease: lease)
          .readProfileCoverage();
      lease.validate(writing: true);
      final forecast = _cohort(snapshot.forecast);
      final roulette = _cohort(snapshot.roulette);
      final starter = _cohort(snapshot.starter);
      if (snapshot.forecast.retainedCount == null ||
          snapshot.roulette.retainedCount == null) {
        // A future cohort prevents an honest combined count. Keep the
        // independent valid cohort visible, with its own evidence state.
        return (
          overall: const ProfileCoverageEvidence.readFailed(),
          forecast: forecast,
          roulette: roulette,
          starter: starter,
        );
      }
      if (snapshot.forecast.current != null &&
          snapshot.roulette.current != null) {
        return (
          overall: ProfileCoverageEvidence.count(
            forecast.completed! + roulette.completed!,
            total: forecast.total! + roulette.total!,
          ),
          forecast: null,
          roulette: null,
          starter: starter,
        );
      }
      return (
        overall: ProfileCoverageEvidence.count(
            snapshot.forecast.retainedCount! + snapshot.roulette.retainedCount!),
        forecast: snapshot.forecast.current == null ? null : forecast,
        roulette: snapshot.roulette.current == null ? null : roulette,
        starter: starter,
      );
    } on UserScopeException {
      rethrow;
    } catch (_) {
      lease.validate(writing: true);
      return (
        overall: const ProfileCoverageEvidence.readFailed(),
        forecast: null,
        roulette: null,
        starter: const ProfileCoverageEvidence.readFailed(),
      );
    }
  }

  Future<ProfileCoverageEvidence> _safe(
      Future<ProfileCoverageEvidence> Function() read) async {
    lease.validate(writing: true);
    try {
      final result = await read();
      lease.validate(writing: true);
      return result;
    } on UserScopeException {
      rethrow;
    } catch (_) {
      lease.validate(writing: true);
      return const ProfileCoverageEvidence.readFailed();
    }
  }
}
