import 'package:flutter/material.dart';
import '../../../../services/original_dictation_review_recommendation.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learning_ui.dart';
import '../data/dictation_original_practice.dart';
import 'listening_dictation_screen.dart';

/// Revalidates the same owner and exact latest original receipt at route entry.
/// No receipt or answer is passed to the actual practice screen.
class OriginalDictationReviewEntry extends StatefulWidget {
  const OriginalDictationReviewEntry({super.key, required this.launch});
  final OriginalDictationReviewLaunch launch;

  @override
  State<OriginalDictationReviewEntry> createState() => _OriginalDictationReviewEntryState();
}

class _OriginalDictationReviewEntryState extends State<OriginalDictationReviewEntry> {
  late final Future<bool> _ready = widget.launch.revalidate();

  // The route is unmarked until its actual loaded exercise publishes the
  // active phase. A separate inactive phase could clear that new phase when
  // the loading subtree is disposed after a successful check.
  Widget _state(LearningStateKind kind, String? title, String? message) =>
      Scaffold(
        appBar: AppBar(leading: const AppBackButton(),
          title: const Text('Chép chính tả StudyDeck')),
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
          final exercise = DictationOriginalPractice.exerciseById(widget.launch.exerciseId);
          if (snapshot.data != true || exercise == null) {
            return _state(LearningStateKind.error, 'Gợi ý không còn khả dụng.',
                'Hãy quay lại và làm mới gợi ý.');
          }
          return ListeningDictationScreen(exercise: exercise, launchLease: widget.launch.lease);
        },
      );
    },
  );
}
