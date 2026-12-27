import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_hub_screen.dart';
import 'package:studydeck_ai/services/listening_service.dart';

class _CatalogFixture extends ListeningService {
  @override
  Future<List<ListeningTest>> fetchTests({bool forceRefresh = false}) async => [];
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ListeningService.overrideForTesting = _CatalogFixture();
  });
  tearDown(() => ListeningService.overrideForTesting = null);

  testWidgets('original forty-question practice available directly from Listening',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ListeningHubScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('listening-studydeck-original')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('listening-studydeck-original')));
    await tester.pumpAndSettle();
    expect(find.text('Đã làm: 0/40'), findsOneWidget);
    expect(find.text('Bản đọc máy'), findsOneWidget);
    expect(find.text('Có chấm'), findsOneWidget);
    expect(find.text('Chỉ xem'), findsNothing);
  });
}
