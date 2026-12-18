import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_card.dart';
import 'package:studydeck_ai/models/edu_word.dart';

void main() {
  const level = 'IELTS_aggregate_environment_and_sustainable_development';
  const label = 'Environment and Sustainable Development';
  final word = EduWord(
    id: 1,
    title: 'air',
    viword: 'khí',
    description: '',
    videscription: '',
    transcription: '',
    example: '',
    level: level,
  );

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('IELTS card at $width dp, text scale $scale', (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var speaks = 0;
        var stars = 0;
        var flips = 0;

        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 640),
                textScaler: TextScaler.linear(scale),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: StatefulBuilder(
                  builder: (context, setState) => FlashcardStudyCard(
                    word: word,
                    levelBadgeText: label,
                    isStarred: stars.isOdd,
                    isFlipped: flips.isOdd,
                    flipAnimation: AlwaysStoppedAnimation(flips.isOdd ? 1 : 0),
                    onFlip: () => setState(() => flips++),
                    onSpeak: () => speaks++,
                    onToggleStar: () => setState(() => stars++),
                  ),
                ),
              ),
            ),
          ),
        ));

        for (var face = 0; face < 2; face++) {
          expect(tester.takeException(), isNull);
          final badge = face == 0 ? label : 'Giải nghĩa chi tiết';
          final chip = tester
              .widgetList<Container>(find.ancestor(
                  of: find.text(badge), matching: find.byType(Container)))
              .first;
          if (face == 0) {
            expect(chip.foregroundDecoration, isNull);
          } else {
            final outline = chip.foregroundDecoration! as BoxDecoration;
            expect(outline.border!.top.color, AppColors.ink);
            expect((chip.decoration! as BoxDecoration).color,
                Color.lerp(AppColors.surface, AppColors.mint, 0.45));
          }
          final speaker = find.byTooltip('Phát âm');
          expect(find.textContaining('IELTS_'), findsNothing);
          expect(tester.widget<Text>(find.text(badge)).overflow,
              TextOverflow.ellipsis);
          expect(
              tester.getRect(speaker).right,
              lessThanOrEqualTo(
                  tester.getRect(find.byTooltip('Yêu thích')).left));
          expect(tester.getRect(find.text(badge)).right,
              lessThanOrEqualTo(tester.getRect(speaker).left));
          expect(find.byTooltip(badge), findsOneWidget);

          if (face == 0) {
            await tester.longPress(find.text(label));
            await tester.pumpAndSettle();
            expect(find.text(label), findsNWidgets(2));
            Tooltip.dismissAllToolTips();
            await tester.pumpAndSettle();
          }

          await tester.tap(speaker);
          await tester.pump();
          expect(speaks, face + 1);
          expect(stars, face);
          await tester.tap(find.byTooltip('Yêu thích'));
          await tester.pump();
          expect(stars, face + 1);
          expect(
              find.byIcon(stars.isOdd
                  ? Icons.star_rounded
                  : Icons.star_outline_rounded),
              findsOneWidget);
          expect(flips, face);

          await tester.tap(find.text(face == 0 ? 'air' : 'khí'));
          await tester.pump();
          expect(flips, face + 1);
        }
        expect(find.text(label), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
