import 'package:flutter/material.dart';

import '../../../services/original_grammar_review_recommendation.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/learning_ui.dart';
import 'grammar_original_practice_screen.dart';

/// A stale recommendation never opens practice for another account or an
/// older result. The original receipt remains on-device and is not route data.
class OriginalGrammarReviewEntry extends StatefulWidget {
  const OriginalGrammarReviewEntry({super.key, required this.launch});

  final OriginalGrammarReviewLaunch launch;

  @override
  State<OriginalGrammarReviewEntry> createState() => _OriginalGrammarReviewEntryState();
}

class _OriginalGrammarReviewEntryState extends State<OriginalGrammarReviewEntry> {
  late final Future<bool> _ready = widget.launch.revalidate();

  // The recommendation route itself is unmarked. Only the validated
  // exercise publishes its active phase; the loading/denied subtree must not
  // clear that phase when disposed after the practice mounts.
  Widget _state(LearningStateKind kind, String? title, String? message) =>
      Scaffold(
          appBar: AppBar(
            leading: const AppBackButton(),
            title: const Text('Luyện ngữ pháp StudyDeck'),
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
          return GrammarOriginalPracticeScreen(
            lessonId: widget.launch.lessonId,
            sectionId: widget.launch.sectionId,
            title: widget.launch.title,
            lease: widget.launch.lease,
            returnLabel: 'Quay lại',
          );
        },
      );
    },
  );
}
