import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part2_3_screen.dart';

import 'speaking_cloud_fixture.dart';

void main() {
  useSpeakingFixture();
  for (final (width, scale) in [
    (320.0, 1.0),
    (390.0, 1.0),
    (320.0, 1.5),
    (390.0, 1.5),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets(
          'Part2–3 detail, source search and retained catalog $width/$scale $brightness',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        String? clipboard;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
        addTearDown(
            () => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
        await tester.runAsync(() async {
          await SpeakingForecastRepository.ensureLoaded();
        });
        await tester.pumpWidget(MaterialApp(
          theme: brightness == Brightness.dark
              ? AppTheme.darkTheme
              : AppTheme.lightTheme,
          home: const SpeakingPart23Screen(),
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!),
        ));
        await tester.pumpAndSettle();

        final topics = SpeakingForecastRepository.getAllTopics()
            .where((t) => t.partNumber == 2 && t.quarter == 'Q3-2026')
            .toList();
        final questionCount = topics.fold<int>(
            0,
            (total, topic) => total +
                topic.questions.where((q) => q.part == SpeakingPart.part3).length);
        expect(topics.length, 66);
        expect(questionCount, 293);
        expect(find.text('${topics.length} chủ đề · $questionCount câu Part 3'),
            findsOneWidget);
        final topic = topics.first;
        final cue = topic.questions.firstWhere((q) => q.part == SpeakingPart.part2);
        final discussion =
            topic.questions.where((q) => q.part == SpeakingPart.part3).toList();
        final search = find.byKey(const ValueKey('speaking-part23-search'));
        final list = find.byKey(const ValueKey('speaking-part23-catalog-list'));
        final detailList = find.byKey(const ValueKey('speaking-part23-detail-list'));
        final card = find.byKey(ValueKey('speaking-part23-topic-${topic.id}'));

        Future<void> searchFor(String value) async {
          await tester.enterText(search, value);
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
        }

        // A Part3 question and Cue Card prompt are both searchable.
        await searchFor(discussion.last.questionText);
        expect(card, findsOneWidget);
        await searchFor(cue.cueCardPrompts!.first);
        expect(card, findsOneWidget);
        await searchFor(topic.title);
        final see = find.descendant(of: card, matching: find.text('Xem đề'));
        await tester.ensureVisible(see);
        await tester.tap(see);
        await tester.pumpAndSettle();
        expect(detailList, findsOneWidget);
        expect(find.text(cue.questionText), findsOneWidget);
        for (final prompt in cue.cueCardPrompts!) {
          expect(find.text(prompt), findsOneWidget);
        }
        expect(find.text('PART 3 · ${discussion.length} câu thảo luận'),
            findsOneWidget);
        for (final q in discussion) {
          expect(find.text(q.questionText), findsOneWidget);
          expect(find.byKey(ValueKey('speaking-part23-detail-question-${q.id}')),
              findsOneWidget);
        }
        final copy = find.byTooltip('Sao chép chủ đề');
        await tester.ensureVisible(copy);
        await tester.tap(copy);
        await tester.pumpAndSettle();
        expect(clipboard, contains(cue.questionText));
        for (final prompt in cue.cueCardPrompts!) {
          expect(clipboard, contains(prompt));
        }
        for (final q in discussion) {
          expect(clipboard, contains(q.questionText));
        }
        expect(find.text('Đã sao chép chủ đề Part 2–3'), findsOneWidget);
        final start = find.text('Luyện tập từ Part 2');
        final footerY = tester.getTopLeft(start).dy;
        await tester.ensureVisible(find.text(discussion.last.questionText));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(start).dy, footerY);
        expect(tester.takeException(), isNull);

        // Back from viewing keeps the previously entered search.
        Navigator.of(tester.element(detailList)).pop();
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(search).controller!.text, topic.title);

        // Search for a broad set, open from a scrolled catalog, then return.
        await searchFor('Describe');
        await tester.drag(list, const Offset(0, -900));
        await tester.pumpAndSettle();
        final visiblePreview = find.text('Xem đề').hitTestable().first;
        await tester.ensureVisible(visiblePreview);
        await tester.pumpAndSettle();
        final controller = tester.widget<ListView>(list).controller!;
        final offset = controller.offset;
        expect(offset, greaterThan(0));
        await tester.tap(visiblePreview);
        await tester.pumpAndSettle();
        expect(detailList, findsOneWidget);
        Navigator.of(tester.element(detailList)).pop();
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(search).controller!.text, 'Describe');
        expect(controller.offset, closeTo(offset, 1));

        await searchFor('not-a-speaking-topic');
        expect(find.textContaining('Không tìm thấy chủ đề nào'), findsOneWidget);
        expect(find.text('0 chủ đề · 0 câu Part 3'), findsOneWidget);
        await tester.tap(find.byTooltip('Xóa tìm kiếm'));
        await tester.pumpAndSettle();
        expect(find.text('66 chủ đề · 293 câu Part 3'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
