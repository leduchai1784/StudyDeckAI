import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/grammar/widgets/grammar_answer_option.dart';

void main() {
  const answers = [
    'She has been studying English since last September.',
    'She studied English last September.',
  ];

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
          'selection hides correctness until review at $width dp, ${scale}x',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 900);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        int? choice;
        var taps = 0;
        var reviewed = false;
        late StateSetter update;
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: StatefulBuilder(builder: (context, setState) {
                  update = setState;
                  return Column(children: [
                    for (var i = 0; i < answers.length; i++)
                      GrammarAnswerOption(
                        label: i == 0 ? 'A' : 'B',
                        answer: answers[i],
                        answered: reviewed,
                        selected: choice == i,
                        correct: i == 0,
                        onTap: () => setState(() {
                          taps++;
                          choice = i;
                        }),
                      ),
                  ]);
                }),
              ),
            ),
          ),
        ));

        void expectPending(int? selected) {
          expect(tester.takeException(), isNull);
          expect(find.byIcon(Icons.check_circle_outline), findsNothing);
          expect(find.byIcon(Icons.cancel_outlined), findsNothing);
          expect(find.bySemanticsLabel(RegExp('đúng')), findsNothing);
          for (var i = 0; i < answers.length; i++) {
            final option = find.byType(GrammarAnswerOption).at(i);
            final matcher = i == selected ? findsOneWidget : findsNothing;
            expect(find.descendant(of: option, matching: find.text('Đã chọn')),
                matcher);
            expect(
                find.descendant(
                    of: option,
                    matching: find.byIcon(Icons.radio_button_checked)),
                matcher);
            final label = i == 0 ? 'A' : 'B';
            expect(
                find.bySemanticsLabel(
                    '$label. ${answers[i]}${i == selected ? ". Đã chọn" : ""}'),
                findsOneWidget);
          }
        }

        expectPending(null);
        for (final i in [0, 1]) {
          await tester.tap(find.text(answers[i]));
          await tester.pumpAndSettle();
          expectPending(i);
        }

        update(() => reviewed = true);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Đã chọn'), findsNothing);
        expect(find.byIcon(Icons.radio_button_checked), findsNothing);
        expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
        expect(find.byIcon(Icons.cancel_outlined), findsOneWidget);
        expect(find.bySemanticsLabel('A. ${answers[0]}. Đáp án đúng'),
            findsOneWidget);
        expect(
            find.bySemanticsLabel('B. ${answers[1]}. Đáp án đã chọn chưa đúng'),
            findsOneWidget);
        for (final answer in answers) {
          await tester.tap(find.text(answer));
          await tester.pump();
        }
        expect(taps, 2);
        expect(choice, 1);
      });
    }
  }
}
