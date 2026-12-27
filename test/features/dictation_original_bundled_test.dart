import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/services/listening_service.dart';

class _UnavailableCatalogue extends ListeningService {
  @override
  Future<List<DictationExercise>> fetchDictationExercises(
      {bool forceRefresh = false}) async =>
      throw StateError('Cloud catalogue unavailable');
}

void main() {
  setUp(() {
    ListeningService.overrideForTesting = _UnavailableCatalogue();
  });
  tearDown(() => ListeningService.overrideForTesting = null);

  testWidgets('actual Dictation route retains three local originals when Cloud fails',
      (tester) async {
    final router = GoRouter(initialLocation: '/dictation', routes: [
      userRoutes.whereType<GoRoute>().singleWhere((route) => route.path == '/dictation'),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme, routerConfig: router,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải danh sách chép chính tả từ máy chủ.'), findsOneWidget);
    for (final theme in ['station', 'campus', 'market']) {
      expect(find.byKey(ValueKey('dictation-original-$theme')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
