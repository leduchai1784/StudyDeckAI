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

  testWidgets('two independent original listening sources have direct catalog entries', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ListeningHubScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('listening-studydeck-original')),findsOneWidget);
    final second = find.byKey(const ValueKey('listening-studydeck-original-02'));
    expect(second,findsOneWidget);
    await tester.ensureVisible(second);
    await tester.tap(second);
    await tester.pumpAndSettle();
    expect(find.text('Luyện nghe StudyDeck 2'),findsOneWidget);
    expect(find.text('Đã làm: 0/40'),findsOneWidget);
  });
}
