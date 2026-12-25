import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/storage/user_scope.dart';

/// Reserves one route per AI entry screen before a transition can repaint.
/// A late callback from a previous history owner cannot acquire the gate.
class AiNavigationGate {
  bool _opening = false;

  Future<void> open(
    BuildContext context,
    String path, {
    UserLease? lease,
    Future<void> Function()? onReturn,
  }) async {
    if (_opening || !context.mounted || lease?.isCurrent == false) return;
    _opening = true;
    try {
      await context.push<void>(path);
      if (context.mounted && lease?.isCurrent != false) {
        await onReturn?.call();
      }
    } finally {
      _opening = false;
    }
  }
}
