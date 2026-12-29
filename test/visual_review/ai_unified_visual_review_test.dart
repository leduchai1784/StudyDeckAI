import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';

const captureEnabled = bool.fromEnvironment('CAPTURE_AI_UNIFIED_UI');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (!captureEnabled) return;
    final loader = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load(
          'assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('capture unified actual fonts ${width.toInt()} dark=$dark',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        final scope = UserScope.instance..selectForTesting('visual-fixture');
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        final scale = width == 320 ? 1.5 : 1.0;
        final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
        final label = '${width.toInt()}-${dark ? 'dark' : 'light'}';
        Future<void> capture(String state) async {
          final directory = Platform.environment['AI_TRUE_FONT_CAPTURE_DIR']!;
          await tester.runAsync(() async {
            final layer = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final image = await layer.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            await File('$directory/$label-$state.png').writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        Future<void> mount(GoRouter router) async {
          await tester.pumpWidget(MaterialApp.router(
            theme: theme, routerConfig: router,
            builder: (context, child) => RepaintBoundary(
              key: key, child: MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
            ),
          ));
          await tester.pumpAndSettle();
        }
        final actualRouter = GoRouter(initialLocation: '/ai', routes: userRoutes);
        addTearDown(actualRouter.dispose);
        await mount(actualRouter);
        expect(find.text('Trợ lý học tập'), findsOneWidget);
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.text('Mở hội thoại'), findsOneWidget);
        await capture('overview');
        if (width == 320) {
          await tester.ensureVisible(find.text('Gợi ý bài học'));
          await tester.pumpAndSettle();
          await capture('overview-bottom');
        }
        expect(tester.takeException(), isNull);
        // The actual source widget on desktop test harness uses an injected
        // synthetic TXT file, not a real user's data or a native picker.
        await tester.pumpWidget(const SizedBox.shrink());
        final storage = UserScopedStorage();
        await storage.run(() async => (await storage.open()).setString(
          'studydeck_ai_tutor_chat_history_v1',
          jsonEncode([
            {'id': 'visual-q', 'text': 'Khi nào dùng thì hiện tại đơn?',
              'isUser': true, 'timestamp': '2026-01-01T00:00:00Z',
              'modeTag': 'general'},
            {'id': 'visual-a', 'text': 'Dùng để nói về thói quen và sự thật hiển nhiên.\n\nI study English every day.',
              'isUser': false, 'timestamp': '2026-01-01T00:00:01Z',
              'modeTag': 'general'},
          ]),
        ));
        final gateway = AiGateway.forTesting(userId: () => scope.owner,
          transport: (_, __) async => throw StateError('No provider expected'));
        final sourceRouter = GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(
            unifiedComposer: true, testGateway: gateway,
            privateDocumentPicker: () async => PrivateDocumentInput(
              'Ngu-phap-mau.txt', Uint8List.fromList(utf8.encode(
                'Thì hiện tại đơn diễn tả thói quen và sự thật hiển nhiên.')),
            ),
          )),
        ]);
        addTearDown(sourceRouter.dispose);
        await mount(sourceRouter);
        expect(find.byKey(const ValueKey('ai-tutor-mode-materials')), findsNothing);
        await tester.tap(find.byTooltip('Tải tài liệu .txt/.docx'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'hiện tại đơn');
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
        await tester.pumpAndSettle();
        expect(find.text('Ngu-phap-mau.txt · Dòng 1'), findsOneWidget);
        expect(find.text('Thì hiện tại đơn diễn tả thói quen và sự thật hiển nhiên.'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await capture('tutor');
      }, skip: !captureEnabled);
    }
  }
}
