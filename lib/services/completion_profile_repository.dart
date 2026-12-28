import '../core/storage/user_scope.dart';
import '../models/roadmap_section_progress.dart';
import '../features/skills/speaking/services/speaking_completion_store.dart';
import '../features/skills/speaking/services/shadowing_completion_store.dart';
import '../features/skills/writing/data/writing_original_completion.dart';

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

  Future<ProfileCoverageEvidence> readCurrentSpeaking() => _safe(() async {
        final snapshot = await SpeakingCompletionStore(expectedLease: lease)
            .readProfileCoverage();
        final forecast = snapshot.forecast;
        if (forecast.current == null && forecast.retainedCount == 0) {
          return const ProfileCoverageEvidence.notTracked();
        }
        return _cohort(forecast);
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
