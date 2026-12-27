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
    final speaking = await readSpeaking();
    final shadowing = await readShadowing();
    final writing = await readWriting();
    lease.validate(writing: true);
    return CompletionProfileSnapshot(
      speaking: speaking.overall,
      forecast: speaking.forecast,
      roulette: speaking.roulette,
      shadowing: shadowing,
      writing: writing,
    );
  }

  Future<ProfileCoverageEvidence> readWriting() => _safe(() async {
    final receipts = await WritingOriginalCompletionRepository(lease: lease)
        .read();
    lease.validate(writing: true);
    final historical = receipts.map((row) => row.promptId).toSet();
    final current = currentOriginalWritingPromptFingerprints;
    if (current.isEmpty ||
        current.entries.any((entry) =>
            entry.key.trim().isEmpty ||
            entry.key != entry.key.trim() ||
            !RegExp(r'^[a-f0-9]{64}
    final currentIds = <String>{};
    for (final row in receipts) {
      if (current[row.promptId] != row.contentFingerprint) {
        // A changed visual/prompt release is historical, not current completion.
        return ProfileCoverageEvidence.count(historical.length);
      }
      currentIds.add(row.promptId);
    }
    return ProfileCoverageEvidence.count(currentIds.length, total: current.length);
  });

  Future<ProfileCoverageEvidence> readShadowing() => _safe(() async {
    final store = ShadowingCompletionStore(expectedLease: lease);
    try {
      final current = await store.readVerifiedCurrentCoverage();
      lease.validate(writing: true);
      if (current != null) {
        return ProfileCoverageEvidence.count(current.completed, total: current.total);
      }
    } on UserScopeException {
      rethrow;
    } catch (_) {
      // A current manifest failure is not a reason to invent a denominator.
      // Strict historical read below still surfaces malformed local receipts.
    }
    // Web recording is unsupported / source parity may be unresolved.
    // The exact locally retained count remains separate from Speaking.
    final historical = await store.readCompletedSentenceCount();
    return ProfileCoverageEvidence.count(historical);
  });

  Future<({
    ProfileCoverageEvidence overall,
    ProfileCoverageEvidence? forecast,
    ProfileCoverageEvidence? roulette,
  })> readSpeaking() async {
    lease.validate(writing: true);
    try {
      final store = SpeakingCompletionStore(expectedLease: lease);
      final current = await (() async {
        try {
          return await store.readVerifiedCurrentCoverage();
        } on UserScopeException {
          rethrow;
        } catch (_) {
          return null;
        }
      })();
      lease.validate(writing: true);
      final forecast = current?.forecast;
      final roulette = current?.roulette;
      if (forecast != null && roulette != null) {
        // Both disjoint source cohorts are verified against their actual
        // current source release. Only then measure the combined row.
        return (
          overall: ProfileCoverageEvidence.count(
            forecast.completed + roulette.completed,
            total: forecast.total + roulette.total,
          ),
          forecast: null,
          roulette: null,
        );
      }
      final historical = await store.readCompletedPromptCount();
      lease.validate(writing: true);
      return (
        overall: ProfileCoverageEvidence.count(historical),
        forecast: forecast == null ? null : ProfileCoverageEvidence.count(
          forecast.completed, total: forecast.total,
        ),
        roulette: roulette == null ? null : ProfileCoverageEvidence.count(
          roulette.completed, total: roulette.total,
        ),
      );
    } on UserScopeException {
      rethrow;
    } catch (_) {
      lease.validate(writing: true);
      return (
        overall: const ProfileCoverageEvidence.readFailed(),
        forecast: null,
        roulette: null,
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
).hasMatch(entry.value))) {
      return ProfileCoverageEvidence.count(historical.length);
    }
    final currentIds = <String>{};
    for (final row in receipts) {
      if (current[row.promptId] != row.contentFingerprint) {
        // A changed visual/prompt release is historical, not current completion.
        return ProfileCoverageEvidence.count(historical.length);
      }
      currentIds.add(row.promptId);
    }
    return ProfileCoverageEvidence.count(currentIds.length, total: current.length);
  });

  Future<ProfileCoverageEvidence> readShadowing() => _safe(() async {
    final store = ShadowingCompletionStore(scope: lease.scope, expectedLease: lease);
    final current = await store.readVerifiedCurrentCoverage();
    lease.validate(writing: true);
    if (current != null) {
      return ProfileCoverageEvidence.count(current.completed, total: current.total);
    }
    // Web recording is unsupported / source parity may be unresolved.
    // The exact locally retained count remains separate from Speaking.
    final historical = await store.readCompletedSentenceCount();
    return ProfileCoverageEvidence.count(historical);
  });

  Future<ProfileCoverageEvidence> readSpeaking() => _safe(() async {
    final store = SpeakingCompletionStore(scope: lease.scope, expectedLease: lease);
    // Await actual API for verified current Forecast + Roulette cohorts.
    final historical = await store.readCompletedPromptCount();
    lease.validate(writing: true);
    return ProfileCoverageEvidence.count(historical);
  });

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
