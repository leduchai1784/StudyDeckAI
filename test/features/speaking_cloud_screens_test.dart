import 'speaking_cloud_fixture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part1_topics_screen.dart';

void main() {
  var unavailable = true;
  useSpeakingFixture(fault: () => unavailable ? 'unready' : 'none');
  testWidgets('Speaking reports Cloud failure and retries without mock topics',
      (tester) async {
    await tester.runAsync(() async {
      await tester
          .pumpWidget(const MaterialApp(home: SpeakingPart1TopicsScreen()));
      await expectLater(
          SpeakingForecastRepository.ensureLoaded(),
          throwsA(isA<FormatException>().having((error) => error.message,
              'message', 'Speaking release is incomplete')));
    });
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải chủ đề Speaking.'), findsOneWidget);
    expect(SpeakingForecastRepository.getAllTopics(), isEmpty);
    unavailable = false;
    await tester.runAsync(() async {
      await tester.tap(find.text('Thử lại'));
      await SpeakingForecastRepository.ensureLoaded();
    });
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải chủ đề Speaking.'), findsNothing);
    expect(SpeakingForecastRepository.getAllTopics().length, 112);
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'not-a-speaking-topic');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
