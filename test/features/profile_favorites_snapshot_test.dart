import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/screens/favorite_words_screen.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

Map<String, dynamic> _word(int id, String title) => {
      'id': id,
      'title': title,
      'viword': 'Fixture meaning $id',
      'description': 'Fixture definition $id',
      'part_of_speech': 'noun',
      'transcription': '/wɜːd/',
      'example': 'A fixture example.',
      'review_status': 'approved',
    };

List<Map<String, dynamic>> _catalog() => [
      {
        'id': 'base',
        'words': [
          _word(101, 'Old favorite'),
          _word(102, 'Kept favorite'),
          _word(103, 'New favorite'),
        ],
      },
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (const String.fromEnvironment('PERSONAL_LIBRARY_CAPTURE_DIR').isEmpty) return;
    final fonts = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle.load(
          'assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('favorites-snapshot-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    testWidgets('Favorites intersects completed read with current IDs at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final progress = FlashcardProgressService();
      await progress.toggleFavoriteWordId(101);
      await progress.toggleFavoriteWordId(102);

      final started = Completer<void>();
      final pending = Completer<List<Map<String, dynamic>>>();
      addTearDown(() {
        if (!pending.isCompleted) pending.complete(_catalog());
      });
      var reads = 0;
      await tester.pumpWidget(MaterialApp(
        home: FavoriteWordsScreen(loadCatalog: () {
          reads++;
          if (reads == 1) {
            started.complete();
            return pending.future;
          }
          return Future.value(_catalog());
        }),
      ));
      for (var i = 0; i < 20 && !started.isCompleted; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(started.isCompleted, isTrue);

      // An action in another view updates this device's same-account ledger
      // while source verification is still in flight.
      await progress.removeFavoriteWordId(101);
      await progress.toggleFavoriteWordId(103);
      expect(await progress.getFavoriteWordIds(), {102, 103});
      pending.complete(_catalog());
      await tester.pumpAndSettle();

      expect(find.text('Old favorite'), findsNothing);
      expect(find.text('Kept favorite'), findsOneWidget);
      expect(find.text('New favorite'), findsNothing);
      expect(find.textContaining('1 từ đã lưu chưa xác nhận'), findsOneWidget);
      expect(await progress.getFavoriteWordIds(), {102, 103});

      final retry = find.text('Tải lại danh sách');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.text('Old favorite'), findsNothing);
      expect(find.text('Kept favorite'), findsOneWidget);
      expect(find.text('New favorite'), findsOneWidget);
      expect(find.textContaining('từ đã lưu chưa xác nhận'), findsNothing);
      expect(await progress.getFavoriteWordIds(), {102, 103});
      expect(tester.takeException(), isNull);
    });
  }
  for (final width in [320.0, 390.0]) {
    testWidgets('Favorites preserves visible search on refresh at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final progress = FlashcardProgressService();
      for (final id in [101, 102, 999]) {
        await progress.toggleFavoriteWordId(id);
      }

      var reads = 0;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: FavoriteWordsScreen(loadCatalog: () async {
          reads++;
          return _catalog();
        }),
      ));
      await tester.pumpAndSettle();
      expect(find.text('3 từ đã lưu'), findsOneWidget);
      expect(find.textContaining('1 từ đã lưu chưa xác nhận'), findsOneWidget);
      final input = find.byType(TextField);
      await tester.ensureVisible(input);
      await tester.enterText(input, '  KEPT  ');
      await tester.pumpAndSettle();
      expect(find.text('1 kết quả'), findsOneWidget);
      expect(find.text('Kept favorite'), findsOneWidget);
      expect(find.text('Old favorite'), findsNothing);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final retry = find.text('Tải lại danh sách');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(tester.widget<TextField>(input).controller!.text, '  KEPT  ');
      expect(find.text('1 kết quả'), findsOneWidget);
      expect(find.text('Kept favorite'), findsOneWidget);
      expect(find.text('Old favorite'), findsNothing);

      await tester.ensureVisible(input);
      await tester.enterText(input, 'not-a-word');
      await tester.pumpAndSettle();
      expect(find.text('0 kết quả'), findsOneWidget);
      expect(find.text('Không tìm thấy từ'), findsOneWidget);
      final clear = find.byTooltip('Xóa tìm kiếm');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      expect(find.text('0 kết quả'), findsNothing);
      expect(find.text('Kept favorite'), findsOneWidget);
      expect(find.text('Old favorite'), findsOneWidget);
      expect(await progress.getFavoriteWordIds(), {101, 102, 999});
      expect(reads, 2);
      expect(tester.takeException(), isNull);

      // Account switch clears both visible words and private search text.
      await tester.ensureVisible(input);
      await tester.enterText(input, 'Kept');
      await tester.pumpAndSettle();
      UserScope.instance.selectForTesting('other-account');
      await tester.pumpAndSettle();
      expect(find.text('Cần đăng nhập'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Kept favorite'), findsNothing);
      expect(find.text('3 từ đã lưu'), findsNothing);
      expect(await FlashcardProgressService().getFavoriteWordIds(), isEmpty);
    });
  }
  for (final width in [320.0, 390.0]) {
    testWidgets('Favorites retains query when all saved IDs become unresolved at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final progress = FlashcardProgressService();
      for (final id in [101, 102, 999]) {
        await progress.toggleFavoriteWordId(id);
      }

      var reads = 0;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: FavoriteWordsScreen(loadCatalog: () async {
          reads++;
          // A valid empty source snapshot is different from a removed star
          // or a successful search with zero matching confirmed words.
          if (reads == 2) return [];
          return _catalog();
        }),
      ));
      await tester.pumpAndSettle();
      final input = find.byType(TextField);
      await tester.ensureVisible(input);
      await tester.enterText(input, '  KEPT  ');
      await tester.pumpAndSettle();
      expect(find.text('1 kết quả'), findsOneWidget);
      expect(find.text('Kept favorite'), findsOneWidget);
      expect(find.text('Old favorite'), findsNothing);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      final retry = find.text('Tải lại danh sách');
      Future<void> refresh() async {
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pumpAndSettle();
      }

      await refresh();
      expect(reads, 2);
      expect(find.text('3 từ đã lưu'), findsOneWidget);
      expect(find.textContaining('3 từ đã lưu chưa xác nhận'), findsOneWidget);
      expect(find.text('Chưa xác nhận được từ đã lưu'), findsOneWidget);
      expect(find.text('Không tìm thấy từ'), findsNothing);
      expect(find.text('0 kết quả'), findsNothing);
      expect(find.text('Kept favorite'), findsNothing);
      expect(tester.widget<TextField>(input).controller!.text, '  KEPT  ');
      expect(await progress.getFavoriteWordIds(), {101, 102, 999});

      await refresh();
      expect(reads, 3);
      expect(tester.widget<TextField>(input).controller!.text, '  KEPT  ');
      expect(find.text('1 kết quả'), findsOneWidget);
      expect(find.text('Kept favorite'), findsOneWidget);
      expect(find.text('Old favorite'), findsNothing);
      final clear = find.byTooltip('Xóa tìm kiếm');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      expect(find.text('Old favorite'), findsOneWidget);
      expect(find.text('Kept favorite'), findsOneWidget);
      expect(await progress.getFavoriteWordIds(), {101, 102, 999});
      expect(reads, 3);
      expect(tester.takeException(), isNull);
    });
  }


  for (final (width, dark) in [(320.0, false), (390.0, true)]) {
    testWidgets('Favorite cards show verified vocabulary and keep search during refresh ($width, $dark)',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final progress = FlashcardProgressService();
      await progress.toggleFavoriteWordId(101);
      await progress.toggleFavoriteWordId(102);
      final pending = Completer<List<Map<String, dynamic>>>();
      var reads = 0;
      final surfaceKey = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
        key: surfaceKey,
        child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: FavoriteWordsScreen(loadCatalog: () async {
          reads++;
          if (reads == 2) return pending.future;
          return _catalog();
        }),
      )));
      await tester.pumpAndSettle();
      expect(find.text('2 từ đã lưu'), findsOneWidget);
      expect(find.text('/wɜːd/ · n.'), findsNWidgets(2));
      expect(find.byKey(const ValueKey('favorite-open-101')), findsOneWidget);
      expect(find.byTooltip('Bỏ yêu thích Old favorite'), findsOneWidget);
      const capture = String.fromEnvironment('PERSONAL_LIBRARY_CAPTURE_DIR');
      if (capture.isNotEmpty) {
        await tester.runAsync(() async {
          final boundary = surfaceKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1.5);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$capture/favorites-${width.toInt()}-${dark ? 'dark' : 'light'}.png')
              .writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      final input = find.byType(TextField);
      await tester.enterText(input, 'Kept');
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(find.text('Kept favorite'), findsOneWidget);
      expect(find.text('Old favorite'), findsNothing);
      final refresh = tester.widget<RefreshIndicator>(
        find.byType(RefreshIndicator),
      ).onRefresh();
      await tester.pump();
      expect(tester.widget<TextField>(input).controller!.text, 'Kept');
      expect(tester.widget<TextField>(input).enabled, isFalse);
      expect(find.text('Kept favorite'), findsNothing);
      pending.complete(_catalog());
      await refresh;
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, 'Kept');
      expect(tester.widget<TextField>(input).enabled, isTrue);
      expect(find.text('Kept favorite'), findsOneWidget);
      final remove = find.byTooltip('Bỏ yêu thích Kept favorite');
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(await progress.getFavoriteWordIds(), {101});
      expect(find.text('Kept favorite'), findsNothing);
      expect(find.text('Không tìm thấy từ'), findsOneWidget);
      expect(find.text('Mở thư viện từ vựng'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
