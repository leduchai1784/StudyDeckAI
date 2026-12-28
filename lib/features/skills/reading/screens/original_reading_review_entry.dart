import 'package:flutter/material.dart';

import '../../../../services/original_reading_review_recommendation.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learning_ui.dart';
import 'reading_original_practice_screen.dart';

/// A stale recommendation never opens practice for another account or an
/// older result. The original receipt remains on-device and is not route data.
class OriginalReadingReviewEntry extends StatefulWidget {
  const OriginalReadingReviewEntry({super.key, required this.launch});

  final OriginalReadingReviewLaunch launch;

  @override
  State<OriginalReadingReviewEntry> createState() => _OriginalReadingReviewEntryState();
}

class _OriginalReadingReviewEntryState extends State<OriginalReadingReviewEntry> {
  late final Future<bool> _ready = widget.launch.revalidate();

  // The unmarked route has no study phase until practice mounts. An
  // inactive sibling phase could clear its replacement's active state.
  Widget _state(LearningStateKind kind, String? title, String? message) =>
      Scaffold(
          appBar: AppBar(
            leading: const AppBackButton(),
            title: const Text('Luyện đọc StudyDeck'),
          ),
          body: Center(child: Padding(
            padding: const EdgeInsets.all(16),
            child: LearningStatePanel(kind: kind, title: title, message: message),
          )),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.launch.lease.scope,
    builder: (context, _) {
      if (!widget.launch.isCurrent) {
        return _state(LearningStateKind.error, 'Tài khoản đã thay đổi.',
          'Hãy quay lại và mở gợi ý mới.');
      }
      return FutureBuilder<bool>(
        future: _ready,
        builder: (context, snapshot) {
          if (!widget.launch.isCurrent) {
            return _state(LearningStateKind.error, 'Tài khoản đã thay đổi.',
              'Hãy quay lại và mở gợi ý mới.');
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return _state(LearningStateKind.loading, null, null);
          }
          if (snapshot.data != true) {
            return _state(LearningStateKind.error, 'Gợi ý không còn khả dụng.',
              'Hãy quay lại và làm mới gợi ý.');
          }
          return ReadingOriginalPracticeScreen(
            extended: true,
            ownerLease: widget.launch.lease,
            returnLabel: 'Quay lại',
          );
        },
      );
    },
  );
}
