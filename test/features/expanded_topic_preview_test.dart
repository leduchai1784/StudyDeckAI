import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/learning/screens/ielts_topic_screen.dart';

void main() {
  testWidgets('pending topic displays real fields without starting study',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: IeltsTopicScreen(topic: {
      'id': 'preview-topic',
      'title': 'Environment',
      'catalog_preview': true,
      'words': [
        {'id': 1, 'title': 'environment', 'viword': 'môi trường'}
      ],
    })));
    expect(find.text('environment'), findsOneWidget);
    expect(find.text('môi trường'), findsOneWidget);
    expect(find.textContaining('Chờ duyệt nội dung'), findsOneWidget);
    expect(find.text('Học bộ thẻ'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large level renders visible rows and can reach its final word',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: IeltsTopicScreen(topic: {
        'id': 'large-cefr-fixture',
        'title': 'CEFR fixture',
        'catalog_preview': true,
        'words': [
          for (var i = 0; i < 250; i++)
            {
              'id': i,
              'title': 'fixture-word-$i',
              'description': 'fixture meaning'
            }
        ],
      }),
    ));
    expect(find.byType(ExpansionTile).evaluate().length, lessThan(20));
    expect(find.text('fixture-word-249'), findsNothing);
    await tester.scrollUntilVisible(find.text('fixture-word-249'), 1500,
        maxScrolls: 30);
    expect(find.text('fixture-word-249'), findsOneWidget);
    await tester.tap(find.text('fixture-word-249'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
