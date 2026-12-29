import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';

enum LearningChoicePurpose { recommendation, agent }
enum LearningChoiceProgress { unknown, notStarted, partial }

/// The only candidate fields that can cross the provider boundary. IDs,
/// titles, raw answers, account information and history never enter this DTO.
class LearningChoiceCandidate {
  const LearningChoiceCandidate({
    required this.skill, required this.progress, this.goalMatch,
  });
  final String skill;
  final LearningChoiceProgress progress;
  final bool? goalMatch;
}

typedef LearningChoiceAvailability = ({bool available, bool consent});
typedef LearningChoiceTransport = Future<Object?> Function(
    Map<String, Object?> input);

/// Optional model arbitration over a locally verified equal-priority pool.
/// Null is the only failure result; caller retains its deterministic action.
class LearningChoiceService {
  LearningChoiceService(this.lease, {
    LearningChoiceTransport? transport,
    bool? enabled,
    bool? publicLane,
  }) : publicLane = publicLane ?? publicEnabled,
       _transport = transport ?? ((input) => _invoke(lease, input,
           publicLane ?? publicEnabled)),
       enabled = enabled ?? ((publicLane ?? publicEnabled) ? publicEnabled : pilotEnabled);

  static const pilotEnabled =
      bool.fromEnvironment('ENABLE_LEARNING_ACTION_SELECTOR');
  static const publicEnabled =
      bool.fromEnvironment('ENABLE_LEARNING_ACTION_SELECTOR_PUBLIC');
  static const releaseEnabled = pilotEnabled || publicEnabled;
  static const policyVersion = 'learning-selector-v1';
  static const publicPolicyVersion = 'learning-selector-v2-public';
  final bool publicLane;
  String get policy => publicLane ? publicPolicyVersion : policyVersion;
  static const _skills = {
    'cefr', 'ielts', 'speaking', 'writing', 'grammar',
    'reading', 'listening', 'ipa',
  };
  static const maxCandidates = 8;
  static const maxWait = Duration(milliseconds: 4500);
  final UserLease lease;
  final LearningChoiceTransport _transport;
  final bool enabled;

  bool get _current => lease.owner != null && lease.isCurrent;
  String get _denyKey => '$policy-pending-revoke';
  String get _ownerLaneKey => '${lease.owner}:$policy';
  static final _sessionDeny = Expando<Set<String>>();
  bool get revokePending => lease.owner != null &&
      (_sessionDeny[lease.scope]?.contains(_ownerLaneKey) ?? false);

  Future<bool> _readDeny() async {
    if (!_current || revokePending) return true;
    final storage = UserScopedStorage(scope: lease.scope);
    try {
      final denied = await storage.run(() async =>
          (await storage.open()).getBool(_denyKey) ?? false)
          .timeout(const Duration(milliseconds: 500));
      if (!_current) return true;
      if (denied) (_sessionDeny[lease.scope] ??= {}).add(_ownerLaneKey);
      return denied;
    } catch (_) {
      // Unreadable local revoke intent is not permission to call a model.
      return true;
    }
  }

  Future<bool> _writeDeny(bool denied) async {
    if (!_current) return false;
    final owner = _ownerLaneKey;
    if (denied) (_sessionDeny[lease.scope] ??= {}).add(owner);
    final storage = UserScopedStorage(scope: lease.scope);
    try {
      await storage.run(() async {
        final prefs = await storage.open();
        if (denied) {
          await prefs.setBool(_denyKey, true);
        } else {
          await prefs.remove(_denyKey);
        }
      }).timeout(const Duration(milliseconds: 500));
      if (!_current) return false;
      if (!denied) _sessionDeny[lease.scope]?.remove(owner);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<Object?> _invoke(UserLease lease, Map<String, Object?> input,
      bool publicLane) async {
    final client = Supabase.instance.client;
    final session = client.auth.currentSession;
    if (!lease.isCurrent || lease.owner == null || session == null ||
        session.isExpired || session.user.id != lease.owner) {
      return null;
    }
    // Bind the captured bearer before the async transport. SDK refresh or a
    // different login must not adopt these old candidate features.
    final reply = await client.functions.invoke(
      publicLane ? 'learning-action-selector-public' : 'learning-action-selector',
      body: input,
      headers: {'Authorization': 'Bearer ${session.accessToken}'},
    );
    return reply.status == 200 ? reply.data : null;
  }

  Future<LearningChoiceAvailability> availability() async {
    const unavailable = (available: false, consent: false);
    if (!enabled || !_current) return unavailable;
    try {
      final denied = await _readDeny();
      if (!_current) return unavailable;
      final raw = await _transport({'operation': 'availability'}).timeout(maxWait);
      if (!_current || raw is! Map || raw.length != 2 ||
          raw['available'] is! bool || raw['consent'] is! bool) {
        return unavailable;
      }
      return (available: raw['available'] as bool,
          consent: !denied && raw['consent'] == true);
    } catch (_) {
      return unavailable;
    }
  }

  /// Only call on explicit UI consent/revocation, never while ranking.
  Future<bool?> setConsent(bool allowed) async {
    if ((!enabled && allowed) || !_current) return null;
    try {
      if (!allowed) await _writeDeny(true);
      if (!_current) return null;
      final raw = await _transport({
        'operation': 'consent', 'allowed': allowed,
        'policy_version': policy,
      }).timeout(maxWait);
      if (!_current || raw is! Map || raw.length != 2 ||
          raw['policy_version'] != policy ||
          raw['consent'] != allowed) {
        return null;
      }
      if (!await _writeDeny(false) || !_current) return null;
      return allowed;
    } catch (_) {
      return null;
    }
  }

  /// A single bounded attempt. The dedicated server independently verifies
  /// current account, consent, quota and deployment gate; no local approval
  /// can grant access. No retry or provider call at tap revalidation.
  Future<int?> select({
    required LearningChoicePurpose purpose,
    required List<LearningChoiceCandidate> candidates,
    required bool consent,
    int? remainingMinutes,
    Duration budget = maxWait,
  }) async {
    if (!enabled || !_current || !consent ||
        candidates.length < 2 || candidates.length > maxCandidates ||
        candidates.any((row) => !_skills.contains(row.skill)) ||
        (remainingMinutes != null &&
            (remainingMinutes < 1 || remainingMinutes > 30)) ||
        (purpose == LearningChoicePurpose.agent && remainingMinutes == null) ||
        (purpose == LearningChoicePurpose.recommendation && remainingMinutes != null) ||
        budget <= Duration.zero) {
      return null;
    }
    final length = candidates.length;
    final effectiveBudget = budget < maxWait ? budget : maxWait;
    final clock = Stopwatch()..start();
    try {
      if (await _readDeny().timeout(effectiveBudget) || !_current || revokePending) {
        return null;
      }
      final timeout = effectiveBudget - clock.elapsed;
      if (timeout <= Duration.zero) return null;
      final raw = await _transport({
        'operation': 'select',
        'purpose': purpose.name,
        'request_id': _requestId(),
        'candidates': [
          for (final (index, row) in candidates.indexed)
            {'slot': 's$index', 'skill': row.skill,
             'progress': row.progress == LearningChoiceProgress.notStarted
                 ? 'not_started' : row.progress.name, 'goal_match': row.goalMatch},
        ],
        'remaining_minutes': remainingMinutes,
      }).timeout(timeout);
      if (!_current || revokePending || raw is! Map || raw.length != 1 ||
          !raw.containsKey('slot')) {
        return null;
      }
      final slot = raw['slot'];
      if (slot is! String || !RegExp(r'^s[0-7]$').hasMatch(slot)) return null;
      final index = int.parse(slot.substring(1));
      return index < length ? index : null;
    } catch (_) {
      return null;
    }
  }

  static String _requestId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = bytes[6] & 0x0f | 0x40;
    bytes[8] = bytes[8] & 0x3f | 0x80;
    final hex = bytes.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}
