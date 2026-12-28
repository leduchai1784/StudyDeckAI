import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/routes/study_time_tracking.dart';
import '../../../core/storage/user_scope.dart';
import '../../../shared/widgets/foundation_buttons.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../../skills/reading/data/reading_original_practice.dart';
import '../../skills/reading/screens/reading_original_practice_screen.dart';

/// A short, formative Practice entry, not a daily completion tracker.
/// The existing Reading practice itself never saves a score or IELTS band.
class HomeDailyChallengeCard extends StatefulWidget {
  const HomeDailyChallengeCard({
    super.key,
    this.scope,
    this.ownerLease,
    this.onOpen,
  });

  final UserScope? scope;
  final UserLease? ownerLease;
  final Future<void> Function(Future<void> Function())? onOpen;

  @override
  State<HomeDailyChallengeCard> createState() => _HomeDailyChallengeCardState();
}

class _HomeDailyChallengeCardState extends State<HomeDailyChallengeCard> {
  bool _opening = false;

  Future<void> _open() async {
    if (_opening) return;
    final lease = widget.ownerLease ??
        (widget.scope ?? UserScope.instance).capture();
    if (!lease.isCurrent) return;
    setState(() => _opening = true);
    try {
      Future<void> open() async {
        if (!mounted || !lease.isCurrent) return;
        final closed = Completer<void>();
        var built = false;
        // Keep the lesson on the observed root Navigator, not Home's nested
        // shell branch. Opening the Home tile itself does not count time.
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            settings: activeStudyRouteSettings,
            builder: (_) {
              built = true;
              return ReadingOriginalPracticeScreen(
                returnLabel: 'Về Trang chủ',
                ownerLease: lease,
                onSessionClosed: () {
                  if (!closed.isCompleted) closed.complete();
                },
              );
            },
          ),
        );
        // pushReplacement completes the first push even while its summary
        // (or a deliberate retry) is still open. Wait for that session's
        // final screen to close, without changing study-time route settings.
        if (built) await closed.future;
      }

      final onOpen = widget.onOpen;
      if (onOpen == null) {
        await open();
      } else {
        await onOpen(open);
      }
    } finally {
      // No result or study time is credited by releasing the navigation latch.
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => HubTile(
        icon: Icons.flag_outlined,
        title: 'Thử thách hôm nay',
        description: 'Đọc · ${ReadingOriginalPractice.questions.length} câu',
        tint: LearnHub.sky,
        footer: PrimaryButton(
          label: 'Bắt đầu',
          onPressed: _opening ? null : _open,
        ),
      );
}
