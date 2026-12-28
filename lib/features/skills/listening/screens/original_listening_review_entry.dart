import 'package:flutter/material.dart';
import '../../../../services/original_listening_review_recommendation.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learning_ui.dart';
import '../data/listening_original_practice.dart';
import 'listening_test_screen.dart';

/// Revalidates the original receipt and captured lease before starting any
/// timed round. Only the exact authored source ID enters the existing screen.
class OriginalListeningReviewEntry extends StatefulWidget {
  const OriginalListeningReviewEntry({super.key, required this.launch});
  final OriginalListeningReviewLaunch launch;

  @override
  State<OriginalListeningReviewEntry> createState() => _OriginalListeningReviewEntryState();
}

class _OriginalListeningReviewEntryState extends State<OriginalListeningReviewEntry> {
  late final Future<bool> _ready = widget.launch.revalidate();

  // This route is deliberately unmarked until the loaded exercise publishes
  // its active phase. An inactive loading subtree on the same route can clear
  // that newly mounted phase when disposed after successful validation.
  Widget _state(LearningStateKind kind, String? title, String? message) =>
      Scaffold(
        appBar: AppBar(leading: const AppBackButton(),
          title: const Text('Luyện nghe StudyDeck')),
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
          if (snapshot.data != true ||
              !ListeningOriginalPractice.sourceTotals.containsKey(widget.launch.sourceId)) {
            return _state(LearningStateKind.error, 'Gợi ý không còn khả dụng.',
                'Hãy quay lại và làm mới gợi ý.');
          }
          return ListeningTestScreen.original(
            sourceId: widget.launch.sourceId, launchLease: widget.launch.lease);
        },
      );
    },
  );
}
