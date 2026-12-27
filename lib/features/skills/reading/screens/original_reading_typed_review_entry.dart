import 'package:flutter/material.dart';

import '../../../../services/original_reading_typed_review_recommendation.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learning_ui.dart';
import 'reading_typed_original_screen.dart';

/// A stale recommendation never opens practice for another account or an
/// older result. The original receipt remains on-device and is not route data.
class OriginalReadingTypedReviewEntry extends StatefulWidget {
  const OriginalReadingTypedReviewEntry({super.key, required this.launch});

  final OriginalReadingTypedReviewLaunch launch;

  @override
  State<OriginalReadingTypedReviewEntry> createState() => _OriginalReadingTypedReviewEntryState();
}

class _OriginalReadingTypedReviewEntryState extends State<OriginalReadingTypedReviewEntry> {
  late final Future<bool> _ready = widget.launch.revalidate();

  // The route itself is deliberately unmarked. Do not add an inactive
  // phase on this same route, which could clear the exercise phase when the
  // loading subtree is disposed after the validated practice mounts.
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
          return ReadingTypedOriginalScreen(ownerLease: widget.launch.lease);
        },
      );
    },
  );
}
