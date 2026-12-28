import 'dart:async';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/profile/screens/edit_profile_screen.dart';
import 'package:studydeck_ai/features/profile/widgets/avatar_editor_dialog.dart';

void main() {
  late String owner;
  const hidden = {
    'phone': '  test-phone  ',
    'gender': null,
    'pob': 'Old town',
    'province': 'Old province',
    'website': 'https://example.invalid',
    'intro': 'Original introduction',
    'custom_field': 'keep-existing',
  };
  late Supabase supabase;
  late Map<String, dynamic> metadata;
  Map<String, dynamic>? update;
  Completer<void>? pending;
  var failRead = false;
  var writes = 0;
  var syncs = 0;
  Map<String, dynamic> user() => {
        'id': owner,
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': 'learner@example.invalid',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {'provider': 'google'},
        'user_metadata': metadata,
      };
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    supabase = await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-public',
      debug: false,
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        Object? body;
        if (request.url.path == '/auth/v1/user') {
          if (request.method == 'PUT') {
            writes++;
            if (pending != null) {
              await pending!.future;
              return http.Response('{"message":"offline"}', 400,
                  request: request);
            }
            update = jsonDecode(request.body) as Map<String, dynamic>;
            metadata = Map<String, dynamic>.from(update!['data']);
          }
          body = user();
        } else if (request.url.path == '/rest/v1/users') {
          if (failRead) return http.Response("{}", 400, request: request);
          body = {
            'id': owner,
            'email': 'learner@example.invalid',
            'full_name': metadata['full_name']
          };
        } else if (request.url.path == '/rest/v1/rpc/sync_learner_profile') {
          syncs++;
        } else {
          body = [];
        }
        return http.Response(jsonEncode(body), 200,
            request: request, headers: {'content-type': 'application/json'});
      }),
    );
  });
  Future<void> seedSession() async {
    final expiry =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
            1000;
    final payload = base64Url
        .encode(utf8.encode(jsonEncode({'sub': owner, 'exp': expiry})));
    await supabase.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_at': expiry,
      'expires_in': 3600,
      'user': user(),
    }));
    UserScope.instance.attach(supabase.client);
  }

  setUp(() async {
    owner = '11111111-1111-4111-8111-111111111111';
    metadata = {
      ...hidden,
      'firstname': 'Original',
      'lastname': 'Learner',
      'full_name': 'Original Learner',
      'dob': '2004-08-17'
    };
    pending = null;
    failRead = false;
    writes = 0;
    update = null;
    syncs = 0;
    await seedSession();
  });
  tearDownAll(() async {
    UserScope.instance.dispose();
    await supabase.dispose();
  });

  Future<void> showEditor(WidgetTester tester,
      {bool fromProfile = false,
      double scale = 1,
      bool dark = false,
      Future<XFile?> Function(ImageSource source)? pickAvatar}) async {
    final router =
        GoRouter(initialLocation: fromProfile ? '/' : '/edit-profile', routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => fromProfile
              ? const ProfileScreen()
              : const Scaffold(body: Text('Profile test host')),
          routes: [
            GoRoute(
                path: 'edit-profile',
                builder: (_, __) => EditProfileScreen(pickAvatar: pickAvatar))
          ]),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
    ));
    await tester.pumpAndSettle();
    if (fromProfile) {
      await tester.tap(find.byTooltip('Sửa hồ sơ'));
      await tester.pumpAndSettle();
    }
  }

  Future<void> closeEditor(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
        () => supabase.client.auth.signOut(scope: SignOutScope.local));
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0, 412.0, 800.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('compact edit profile fits $width at scale $scale',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await showEditor(tester, scale: scale);
        expect(find.byType(TextField), findsNWidgets(3));
        expect(tester.widget<TextField>(find.byType(TextField).at(1)).readOnly,
            isTrue);
        for (final label in [
          'Số điện thoại',
          'Giới tính',
          'Quê quán',
          'Tỉnh / Thành phố',
          'Website / Link cá nhân',
          'Giới thiệu bản thân (Intro)'
        ]) {
          expect(find.text(label), findsNothing);
        }
        await tester.ensureVisible(find.text('Lưu thay đổi'));
        await tester.pumpAndSettle();
        expect(find.text('Lưu thay đổi').hitTestable(), findsOneWidget);
        final date = tester.getRect(find.byType(TextField).at(2));
        final save = tester.getRect(find.byType(FilledButton));
        expect(save.top - date.bottom, closeTo(AppSpace.s16, 1));
        expect(tester.takeException(), isNull);
        expect(update, isNull);
        await closeEditor(tester);
      });
    }
  }
  for (final width in [320.0, 390.0]) {
    for (final scenario in [
      'invalid',
      'tomorrow',
      'today',
      'unchanged future',
      'leap',
      'legacy',
      'offset',
      'missing',
      'clear',
      'unknown',
      'iso'
    ]) {
      testWidgets('DOB $scenario at $width', (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final now = DateTime.now();
        final today = now.toIso8601String().substring(0, 10);
        final tomorrow = DateTime(now.year, now.month, now.day + 1)
            .toIso8601String()
            .substring(0, 10);
        final tomorrowDisplay = tomorrow.split('-').reversed.join('/');
        final original = switch (scenario) {
          'unchanged future' => '${tomorrow}T00:01:00+07:00',
          'legacy' => '2004-08-17 00:00:00',
          'offset' => '2004-08-17T00:01:00+07:00',
          'missing' => null,
          'unknown' => '2004-02-31Tbad',
          _ => '2004-08-17',
        };
        if (original == null) {
          metadata.remove('dob');
        } else {
          metadata['dob'] = original;
        }
        await seedSession();
        await showEditor(tester, fromProfile: true, scale: 1.3);
        await tester.enterText(find.byType(TextField).first, 'Test Learner');
        final dob = find.byType(TextField).at(2);
        final display = tester.widget<TextField>(dob).controller!.text;
        final input = switch (scenario) {
          'tomorrow' => tomorrowDisplay,
          'today' => today,
          'invalid' => '31/02/2024',
          'leap' => '29/02/2024',
          'iso' => '2024-02-29',
          'clear' => '',
          _ => null,
        };
        if (input != null) await tester.enterText(dob, input);
        final save = find.text('Lưu thay đổi');
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();

        if (scenario == 'invalid' || scenario == 'tomorrow') {
          expect(find.byType(EditProfileScreen), findsOneWidget);
          expect(writes, 0);
          expect(syncs, 0);
          expect(find.text('Test Learner'), findsOneWidget);
          expect(find.text(input!), findsOneWidget);
          expect(
              find.textContaining(scenario == 'tomorrow'
                  ? 'sau hôm nay'
                  : 'Ngày sinh không hợp lệ'),
              findsOneWidget);
        } else {
          expect(writes, 1);
          expect(syncs, 1);
          expect(
              metadata['dob'],
              switch (scenario) {
                'clear' => '',
                'today' => today,
                'leap' || 'iso' => '2024-02-29',
                _ => original,
              });
          expect(metadata.containsKey('dob'), original != null);
          expect(
              display,
              switch (scenario) {
                'unknown' => original,
                'missing' => '',
                'unchanged future' => tomorrowDisplay,
                _ => '17/08/2004',
              });
        }
        await closeEditor(tester);
      });
    }
  }

  testWidgets('DOB draft is hidden after account switch', (tester) async {
    await showEditor(tester, fromProfile: true);
    await tester.enterText(find.byType(TextField).at(2), '29/02/2024');
    owner = '22222222-2222-4222-8222-222222222222';
    metadata = {'full_name': 'Second Learner'};
    await tester.runAsync(() async {
      await seedSession();
      await Future<void>.delayed(Duration.zero);
    });
    expect(UserScope.instance.owner, owner);
    await tester.pumpAndSettle();
    expect(supabase.client.auth.currentUser?.id, owner);
    expect(find.text('29/02/2024'), findsNothing);
    expect(find.text('Lưu thay đổi'), findsNothing);
    expect(writes, 0);
    expect(syncs, 0);
    await closeEditor(tester);
  });

  testWidgets('name remains required and validation sends no update',
      (tester) async {
    await showEditor(tester);
    await tester.enterText(find.byType(TextField).first, '  ');
    await tester.ensureVisible(find.text('Lưu thay đổi'));
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập Họ và Tên của bạn.'), findsOneWidget);
    expect(update, isNull);
    expect(syncs, 0);
    await closeEditor(tester);
  });
  testWidgets(
      'visible edits preserve hidden metadata and existing profile sync',
      (tester) async {
    await showEditor(tester);
    await tester.enterText(find.byType(TextField).first, 'New Learner');
    await tester.enterText(find.byType(TextField).at(2), '05/06/2003');
    await tester.ensureVisible(find.text('Lưu thay đổi'));
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(update, isNotNull);
    expect(update!.containsKey('email'), isFalse);
    expect(metadata['firstname'], 'New');
    expect(metadata['lastname'], 'Learner');
    expect(metadata['dob'], '2003-06-05');
    for (final entry in hidden.entries) {
      expect(metadata[entry.key], entry.value);
    }
    expect(syncs, 1);
    expect(find.text('Profile test host'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await closeEditor(tester);
  });

  testWidgets(
      'profile entry: double tap sends one request and failure keeps draft for retry',
      (tester) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await showEditor(tester, fromProfile: true, scale: 2);
    final name = find.byType(TextField).first;
    await tester.enterText(find.byType(TextField).at(2), '29/02/2024');
    await tester.enterText(name, 'New Learner');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    final save = find.text('Lưu thay đổi');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    pending = Completer<void>();
    await tester.tap(save);
    await tester.tap(save);
    await tester.pump();
    expect(writes, 1);
    final locked = tester.widget<TextField>(name).readOnly;
    pending!.complete();
    await tester.pumpAndSettle();
    expect(writes, 1);
    expect(locked, isTrue);
    expect(find.text('New Learner'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    pending = null;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(writes, 2);
    expect(metadata['dob'], '2024-02-29');
    expect(syncs, 1);
    expect(find.byTooltip('Sửa hồ sơ'), findsOneWidget);
    await closeEditor(tester);
  });

  testWidgets(
      'failed read blocks incomplete edits until retry and Back discards draft',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    failRead = true;
    await showEditor(tester);
    expect(find.text('Lưu thay đổi'), findsNothing);
    expect(find.text('Thử lại'), findsOneWidget);
    failRead = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('17/08/2004'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Discard me');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Profile test host'), findsOneWidget);
    expect(writes, 0);
    await closeEditor(tester);
  });

  testWidgets(
      'session loss during save hides old draft and suppresses late result',
      (tester) async {
    await showEditor(tester);
    await tester.enterText(find.byType(TextField).first, 'Private Draft');
    await tester.enterText(find.byType(TextField).at(2), '29/02/2024');
    final save = find.text('Lưu thay đổi');
    await tester.ensureVisible(save);
    pending = Completer<void>();
    await tester.tap(save);
    await tester.pump();
    expect(writes, 1);
    UserScope.instance.blockForSignOut(supabase.client);
    pending!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Private Draft'), findsNothing);
    expect(find.text('29/02/2024'), findsNothing);
    expect(find.textContaining('Phiên đăng nhập'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(syncs, 0);
    await closeEditor(tester);
  });

  Future<Uint8List> syntheticPng() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(Colors.blue, BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(4, 4);
    try {
      return (await image.toByteData(format: ui.ImageByteFormat.png))!
          .buffer
          .asUint8List();
    } finally {
      image.dispose();
      picture.dispose();
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Profile camera opens source chooser $width dark=$dark',
          (tester) async {
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final picked = <ImageSource>[];
        await showEditor(tester, fromProfile: true, dark: dark, scale: 1.5,
            pickAvatar: (source) async {
          picked.add(source);
          return null;
        });
        expect(find.text('Đổi ảnh đại diện'), findsNothing);
        expect(find.bySemanticsLabel('Đổi ảnh đại diện'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.camera_alt_outlined));
        await tester.pumpAndSettle();
        expect(picked, isEmpty);
        expect(find.text('Chọn ảnh từ Thư viện ảnh'), findsOneWidget);
        final camera = find.text('Chụp ảnh mới bằng Camera');
        await tester.ensureVisible(camera);
        await tester.tap(camera);
        await tester.pumpAndSettle();
        expect(picked, [ImageSource.camera]);
        expect(writes, 0);
        expect(tester.takeException(), isNull);
        await closeEditor(tester);
      });
    }
  }

  Future<void> pickGallery(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.camera_alt_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn ảnh từ Thư viện ảnh'));
    await tester.pump();
  }

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    testWidgets('profile snackbar contrast in $mode', (tester) async {
      await showEditor(tester, dark: dark);
      final name = find.byType(TextField).first;
      final save = find.text('Lưu thay đổi');
      await tester.enterText(name, '  ');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      _expectSnackbarContrast(tester, AppTheme.brandAccent, AppColors.ink);
      expect(writes, 0);

      await tester.enterText(name, 'Contrast Learner');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(writes, 1);
      _expectSnackbarContrast(tester, AppTheme.brandSuccess, AppColors.ink);
      expect(tester.takeException(), isNull);
      await closeEditor(tester);
    });

    testWidgets('profile error snackbar contrast in $mode', (tester) async {
      await showEditor(tester, dark: dark);
      pending = Completer<void>();
      await tester.enterText(find.byType(TextField).first, 'Contrast Learner');
      await tester.ensureVisible(find.text('Lưu thay đổi'));
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pump();
      expect(writes, 1);
      pending!.complete();
      await tester.pumpAndSettle();
      final scheme = (dark ? AppTheme.darkTheme : AppTheme.lightTheme).colorScheme;
      _expectSnackbarContrast(tester, scheme.error, scheme.onError);
      expect(syncs, 0);
      expect(tester.takeException(), isNull);
      await closeEditor(tester);
    });

    testWidgets('avatar confirmation and cancel labels have contrast in $mode',
        (tester) async {
      tester.view.physicalSize = Size(dark ? 320 : 390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final bytes = (await tester.runAsync(syntheticPng))!;
      await showEditor(tester, dark: dark,
          pickAvatar: (_) async => XFile.fromData(bytes, name: 'fixture.png'));
      await pickGallery(tester);
      final confirm = find.widgetWithText(ElevatedButton, 'Xác Nhận & Đổi');
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 30));
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        });
        if (confirm.evaluate().isNotEmpty &&
            tester.widget<ElevatedButton>(confirm).onPressed != null) {
          break;
        }
      }
      await tester.pumpAndSettle();
      final button = tester.widget<ElevatedButton>(confirm);
      expect(button.onPressed, isNotNull);
      final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
      final fill = button.style!.backgroundColor!.resolve({})!;
      final label = tester.widget<Text>(find.text('Xác Nhận & Đổi'));
      final check = tester.widget<Icon>(find.descendant(
          of: confirm, matching: find.byIcon(Icons.check_rounded)));
      expect(fill, theme.colorScheme.primary);
      expect(label.style!.color, theme.colorScheme.onPrimary);
      expect(check.color, theme.colorScheme.onPrimary);
      expect(_contrast(label.style!.color!, fill), greaterThanOrEqualTo(4.5));
      expect(_contrast(check.color!, fill), greaterThanOrEqualTo(3));

      final cancel = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Hủy'));
      final cancelColor = (cancel.child! as Text).style!.color!;
      final cancelFill =
          theme.outlinedButtonTheme.style!.backgroundColor!.resolve({})!;
      expect(_contrast(cancelColor, cancelFill), greaterThanOrEqualTo(4.5));
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(writes, 0);
      expect(tester.takeException(), isNull);
      await closeEditor(tester);
    });
  }

  testWidgets('late avatar picker result cannot open old account image',
      (tester) async {
    final pendingPicker = Completer<XFile?>();
    await showEditor(tester, pickAvatar: (_) => pendingPicker.future);
    final storage = UserScopedStorage();
    final prefs = await SharedPreferences.getInstance();
    final original = prefs.getString(storage.namespace!);
    final bytes = await tester.runAsync(syntheticPng);
    await pickGallery(tester);
    await tester.pumpAndSettle();
    UserScope.instance.blockForSignOut(supabase.client);
    pendingPicker.complete(XFile.fromData(bytes!, name: 'fixture.png'));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarEditorDialog), findsNothing);
    expect(find.textContaining('Phiên đăng nhập'), findsOneWidget);
    expect(prefs.getString(storage.namespace!), original);
    expect(writes, 0);
    expect(tester.takeException(), isNull);
    await closeEditor(tester);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('open avatar image disappears on session loss at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final bytes = (await tester.runAsync(syntheticPng))!;
      await showEditor(tester,
          pickAvatar: (_) async => XFile.fromData(bytes, name: 'fixture.png'));
      final storage = UserScopedStorage();
      final prefs = await SharedPreferences.getInstance();
      final original = prefs.getString(storage.namespace!);
      await pickGallery(tester);
      final confirm = find.widgetWithText(ElevatedButton, 'Xác Nhận & Đổi');
      // The image codec performs asynchronous work outside the fake clock.
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 30));
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        });
        if (confirm.evaluate().isNotEmpty &&
            tester.widget<ElevatedButton>(confirm).onPressed != null) {
          break;
        }
      }
      await tester.pumpAndSettle();
      expect(find.byType(AvatarEditorDialog), findsOneWidget);
      expect(confirm, findsOneWidget);
      final staleConfirm = tester.widget<ElevatedButton>(confirm).onPressed;
      expect(staleConfirm, isNotNull);
      expect(tester.takeException(), isNull);

      UserScope.instance.blockForSignOut(supabase.client);
      await tester.pumpAndSettle();
      expect(
          find.byType(AvatarEditorDialog, skipOffstage: false), findsNothing);
      expect(find.text('Ảnh chưa lưu đã được đóng.'), findsOneWidget);
      expect(confirm, findsNothing);
      // A queued old confirmation cannot export or persist the image.
      staleConfirm!();
      await tester.pumpAndSettle();
      expect(prefs.getString(storage.namespace!), original);
      expect(writes, 0);
      expect(find.byType(SnackBar), findsNothing);
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Phiên đăng nhập'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await closeEditor(tester);
    });
  }
}

void _expectSnackbarContrast(WidgetTester tester, Color fill, Color foreground) {
  final snack = tester.widget<SnackBar>(find.byType(SnackBar));
  expect(snack.backgroundColor, fill);
  final text = snack.content as Text;
  expect(text.style!.color, foreground);
  expect(_contrast(foreground, fill), greaterThanOrEqualTo(4.5));
}

double _contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return a >= b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
}
