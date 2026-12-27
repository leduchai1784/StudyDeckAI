import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';
import 'package:studydeck_ai/features/skills/speaking/widgets/speaking_topic_progress_bars.dart';

const topic = SpeakingTopic(
  id: 'fixture',
  quarter: '',
  title: 'A topic',
  titleVi: 'Một chủ đề',
  categoryTag: 'daily_life',
  bandTarget: '',
  questions: [
    SpeakingQuestion(id: 'cue', part: SpeakingPart.part2,
        questionText: 'Original Cue', ideaHints: [], usefulVocab: [],
        sampleAnswerBand8: ''),
    SpeakingQuestion(id: 'p3-1', part: SpeakingPart.part3,
        questionText: 'Discussion one', ideaHints: [], usefulVocab: [],
        sampleAnswerBand8: ''),
    SpeakingQuestion(id: 'p3-2', part: SpeakingPart.part3,
        questionText: 'Discussion two', ideaHints: [], usefulVocab: [],
        sampleAnswerBand8: ''),
  ],
);

void main() {
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('unknown and verified zero/partial have same footprint $width dark=$dark',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        Future<void> show(SpeakingTopicCompletion? completion) async {
          await tester.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(20),
                child: SpeakingTopicProgressBars(topic: topic, completion: completion),
              ),
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();
        }

        await show(null);
        expect(find.text('—/1'), findsOneWidget);
        expect(find.text('—/2'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsNothing);
        final unknownHeight = tester.getSize(find.byType(SpeakingTopicProgressBars)).height;
        await show(SpeakingTopicCompletion(3, 1, {
          SpeakingPart.part2: const SpeakingCompletionCoverage('fixture', 0, 1),
          SpeakingPart.part3: const SpeakingCompletionCoverage('fixture', 1, 2),
        }));
        expect(find.text('0/1'), findsOneWidget);
        expect(find.text('1/2'), findsOneWidget);
        expect(tester.getSize(find.byType(SpeakingTopicProgressBars)).height, unknownHeight);
        final progress = tester.widgetList<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator)).toList();
        expect(progress.map((bar) => bar.value), [0.0, 0.5]);
        for (final bar in progress) {
          final values = [bar.color!.computeLuminance(),
            bar.backgroundColor!.computeLuminance()]..sort();
          expect((values.last + 0.05) / (values.first + 0.05),
              greaterThanOrEqualTo(3));
        }
        await show(SpeakingTopicCompletion(3, 3, {
          SpeakingPart.part2: const SpeakingCompletionCoverage('fixture', 1, 1),
          SpeakingPart.part3: const SpeakingCompletionCoverage('fixture', 2, 2),
        }));
        expect(find.text('1/1'), findsOneWidget);
        expect(find.text('2/2'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
