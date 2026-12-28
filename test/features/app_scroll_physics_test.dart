import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/app.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Supabase supabase;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    supabase = await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false, detectSessionInUri: false,
      ),
      httpClient: MockClient((r) async => http.Response('[]', 200,
          request: r, headers: {'content-type': 'application/json'})),
    );
  });
  tearDownAll(() => supabase.dispose());

  void smallViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('actual StudyDeckApp uses bounded iOS scrolling and Welcome still scrolls',
      (tester) async {
    smallViewport(tester);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await tester.runAsync(() => LearnerSetup.instance.refresh());
      await tester.pumpWidget(const StudyDeckApp());
      await tester.pumpAndSettle();
      expect(find.text('Bắt đầu ngay'), findsOneWidget);
      final scroll = find.byType(SingleChildScrollView).first;
      final context = tester.element(scroll);
      final behavior = ScrollConfiguration.of(context);
      expect(behavior.getPlatform(context), TargetPlatform.iOS);
      expect(behavior.getScrollPhysics(context), isA<ClampingScrollPhysics>());
      final position = tester.state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first)
          .position;
      expect(position.maxScrollExtent, greaterThan(0));
      expect(position.pixels, position.minScrollExtent);
      final gesture = await tester.startGesture(tester.getCenter(scroll));
      await gesture.moveBy(const Offset(0, 100));
      await tester.pump();
      expect(position.pixels, position.minScrollExtent,
          reason: 'no exposed blank area while dragging at the top');
      await gesture.up();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bắt đầu ngay'));
      await tester.pumpAndSettle();
      expect(find.text('Bắt đầu ngay').hitTestable(), findsOneWidget);
      expect(position.pixels, inInclusiveRange(
          position.minScrollExtent, position.maxScrollExtent));
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('LearningPage fitting content does not drag; overflow still scrolls',
      (tester) async {
    smallViewport(tester);
    Future<void> show(double contentHeight) async {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: LearningPage(title: 'Fixture',
          children: [SizedBox(height: contentHeight)],
        ),
      ));
      await tester.pumpAndSettle();
    }

    await show(100);
    final finder = find.byType(Scrollable);
    final fitting = tester.state<ScrollableState>(finder).position;
    expect(fitting.maxScrollExtent, 0);
    expect(fitting.physics.shouldAcceptUserOffset(fitting), isFalse);

    await show(800);
    final overflow = tester.state<ScrollableState>(finder).position;
    expect(overflow.maxScrollExtent, greaterThan(0));
    await tester.drag(finder, const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(overflow.pixels, greaterThan(0));
    expect(overflow.pixels, lessThanOrEqualTo(overflow.maxScrollExtent));
    overflow.jumpTo(overflow.maxScrollExtent);
    final gesture = await tester.startGesture(tester.getCenter(finder));
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump();
    expect(overflow.pixels, overflow.maxScrollExtent);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('LearningPage preserves intentional pull-to-refresh on fitting content',
      (tester) async {
    smallViewport(tester);
    var refreshes = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(platform: TargetPlatform.iOS),
      home: LearningPage(
        title: 'Fixture',
        onRefresh: () async { refreshes++; },
        children: const [SizedBox(height: 100)],
      ),
    ));
    await tester.pumpAndSettle();
    final finder = find.byType(Scrollable);
    final position = tester.state<ScrollableState>(finder).position;
    expect(position.maxScrollExtent, 0);
    expect(position.physics.shouldAcceptUserOffset(position), isTrue);
    await tester.drag(finder, const Offset(0, 260));
    await tester.pumpAndSettle();
    expect(refreshes, 1);
    expect(position.pixels, 0);
    expect(tester.takeException(), isNull);
  });
}
