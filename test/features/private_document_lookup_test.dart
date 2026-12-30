import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';
import 'package:studydeck_ai/features/ai_tutor/services/shared_catalog_lookup_service.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';

PrivateDocumentInput _input(String filename, String text) =>
    PrivateDocumentInput(filename, Uint8List.fromList(utf8.encode(text)));
final _pick = find.byTooltip('Tải tài liệu .txt/.docx');
final _query = find.byType(TextField);
final _search = find.byKey(const ValueKey('ai-chat-submit'));
final _remove = find.byTooltip('Bỏ học liệu');

void main() {
  test('strict UTF8, extension, binary, empty and size limits', () {
    Matcher error(PrivateDocumentError kind) =>
        throwsA(isA<PrivateDocumentException>().having((e) => e.kind, 'kind', kind));
    final valid = PrivateDocument.parse(_input('bài học.TXT', '\uFEFFPhép nhân\r\nMultiply the price.'));
    expect(valid.filename, 'bài học.TXT');
    expect(valid.search('Multiply').single.locator, 'Dòng 1–2');
    expect(() => PrivateDocument.parse(_input('report.pdf','hello')),
        error(PrivateDocumentError.unsupported));
    expect(() => PrivateDocument.parse(_input('../private.txt','hello')),
        error(PrivateDocumentError.unsupported));
    expect(() => PrivateDocument.parse(PrivateDocumentInput('broken.txt',
        Uint8List.fromList([0xff,0xfe]))), error(PrivateDocumentError.invalidText));
    expect(() => PrivateDocument.parse(_input('fake.txt','Hello\u0000world')),
        error(PrivateDocumentError.invalidText));
    expect(() => PrivateDocument.parse(_input('fake.txt','%PDF-1.5\ntext')),
        error(PrivateDocumentError.invalidText));
    expect(() => PrivateDocument.parse(_input('empty.txt','  \r\n ')),
        error(PrivateDocumentError.empty));
    expect(() => PrivateDocument.parse(_input('size.txt',
        List.filled(privateDocumentMaxBytes + 1,'x').join())),
        error(PrivateDocumentError.oversized));
    // File bytes and extracted-content complexity are independent limits.
    final boundary = PrivateDocument.parse(_input('boundary.txt',
        'needle${' ' * (5 * 1024 * 1024 - 6)}'));
    expect(boundary.search('needle').single.excerpt.startsWith('needle '), true);
  });

  for (final (name, bytes, message) in [
    ('too-large.txt', Uint8List(5 * 1024 * 1024 + 1), 'Tệp vượt quá 5 MB.'),
    ('not-utf8.txt', Uint8List.fromList([0xff, 0xfe]),
        'TXT không phải văn bản UTF-8 hợp lệ. Hãy lưu lại tệp dưới dạng UTF-8.'),
    ('invalid.docx', Uint8List.fromList([1, 2, 3]),
        'Tài liệu không hợp lệ hoặc có thành phần chưa được hỗ trợ. Với DOCX, hãy thử xuất thành .txt UTF-8.'),
  ]) {
  testWidgets('$name rejection explains the cause and keeps the existing draft', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.instance..selectForTesting('file-limit-owner');
    addTearDown(() => scope.selectForTesting(null));
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(
        unifiedComposer: true,
        privateDocumentPicker: () async => PrivateDocumentInput(name, bytes),
      )),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.enterText(_query, 'Keep this draft');
    await tester.tap(_pick);
    await tester.pumpAndSettle();
    expect(find.text(message), findsOneWidget);
    expect(tester.widget<TextField>(_query).controller!.text, 'Keep this draft');
    await tester.pumpWidget(const SizedBox.shrink());
  });
  }

  test('exact citations, all meaningful terms, stable max3, no common words', () {
    final doc = PrivateDocument.parse(_input('notes.txt',
        'Intro\n\nPhotosynthesis converts light.\r\nPlants use chlorophyll.\n\n'
        'Plants need water.\n\nPlants need soil.\n\nPlants need sunlight.'));
    final result = doc.search('photosynthesis chlorophyll');
    expect(result, hasLength(1));
    expect(result.single.excerpt, 'Photosynthesis converts light.\nPlants use chlorophyll.');
    expect(result.single.locator, 'Dòng 3–4');
    expect(result.single.filename, 'notes.txt');
    expect(doc.search('what is the'), isEmpty);
    expect(doc.search('photosynthesis banana'), isEmpty);
    expect(doc.search('Plants'), hasLength(3));
    expect(doc.search('Plants').map((e) => e.startLine), [6, 8, 10]);
    expect(() => PrivateDocument.parse(_input('long.txt', '${List.filled(801,'x').join()} falseMatch')), throwsA(isA<PrivateDocumentException>()));
  });

  test('PDF citations preserve original pages, never cross page boundaries', () async {
    final doc = await PrivateDocument.parseAsync(_input('fixture.pdf', '%PDF-1.7'),
        pdfExtractor: (_) async => ['First algebra page.', '', 'Third ecology page.']);
    expect(doc.search('ecology').single.locator, 'Trang 3');
    expect(doc.search('ecology').single.excerpt, 'Third ecology page.');
    expect(doc.search('algebra ecology'), isEmpty);
    expect(doc.search('algebra').single.locator, 'Trang 1');
  });

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('Unified Tutor file input isolates sources $width $brightness', (tester) async {
        SharedPreferences.setMockInitialValues({});
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final scope = UserScope.instance..selectForTesting('owner-one');
        addTearDown(() => scope.selectForTesting(null));
        var transportCalls = 0, providerCalls = 0;
        final lookup = SharedCatalogLookupService.forTesting((_) async {
          transportCalls++;
          throw StateError('file mode must not call public catalog');
        }, scope, publicExamples: true);
        final gateway = AiGateway.forTesting(userId: () => scope.owner, transport: (operation, input) async {
          providerCalls++;
          expect(operation, 'chat');
          expect(input['text'], 'ordinary draft');
          return const AiGatewayReply(200, {'output': {'text': 'Ordinary reply'}});
        });
        final results = <PrivateDocumentInput?>[
          _input('my-notes.txt','First line\n\nPhotosynthesis uses light.'),
          null,
          _input('my-notes.txt','Fresh chemistry content.'),
          _input('wrong.pdf','not supported'),
        ];
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(
            unifiedComposer: true, sharedLookup: lookup, testGateway: gateway,
            privateDocumentPicker: () async => results.removeAt(0),
          )),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: ThemeData(brightness: brightness), routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ai-tutor-mode-materials')), findsNothing);
        expect(_query, findsOneWidget);
        await tester.enterText(_query, 'ordinary draft');
        await tester.tap(_pick);
        await tester.pumpAndSettle();
        expect(find.text('my-notes.txt'), findsOneWidget);
        expect(tester.widget<TextField>(_query).controller!.text, isEmpty);
        await tester.enterText(_query,'Photosynthesis');
        await tester.pump();
        await tester.tap(_search);
        await tester.pumpAndSettle();
        expect(find.text('my-notes.txt · Dòng 3'), findsOneWidget);
        expect(find.text('Photosynthesis uses light.'), findsOneWidget);
        await tester.enterText(_query,'unrelated');
        await tester.pump();
        await tester.tap(_search);
        await tester.pumpAndSettle();
        expect(find.text('Không tìm thấy đoạn phù hợp trong tệp.'), findsOneWidget);
        await tester.tap(_pick);
        await tester.pumpAndSettle();
        expect(find.text('my-notes.txt'), findsWidgets);
        await tester.tap(_pick);
        await tester.pumpAndSettle();
        expect(find.text('Photosynthesis uses light.'), findsNothing);
        await tester.enterText(_query,'chemistry');
        await tester.pump();
        await tester.tap(_search);
        await tester.pumpAndSettle();
        expect(find.text('Fresh chemistry content.'), findsOneWidget);
        await tester.enterText(_query,'private pending draft');
        await tester.pump();
        final stalePrivateSend = tester.widget<IconButton>(_search).onPressed!;
        await tester.tap(_remove);
        await tester.pumpAndSettle();
        expect(find.text('Fresh chemistry content.'), findsNothing);
        expect(tester.widget<TextField>(_query).controller!.text, 'ordinary draft');
        stalePrivateSend();
        await tester.pumpAndSettle();
        expect(providerCalls, 0);
        await tester.tap(_pick);
        await tester.pumpAndSettle();
        expect(find.textContaining('Không đọc được tệp'), findsOneWidget);
        expect(transportCalls, 0);
        expect(providerCalls, 0);
        await tester.tap(_search);
        await tester.pumpAndSettle();
        expect(providerCalls, 1);
        final history = GeminiAiTutorService.forTesting(gateway);
        await history.loadHistory();
        expect(history.messages.map((message) => message.text), ['ordinary draft', 'Ordinary reply']);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets('late owner-one picker cannot leak after owner switch', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.instance..selectForTesting('owner-one');
    addTearDown(() => scope.selectForTesting(null));
    final pending = Completer<PrivateDocumentInput?>();
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(
        unifiedComposer: true, privateDocumentPicker: () => pending.future,
      )),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(_pick);
    await tester.pump();
    scope.selectForTesting('owner-two');
    await tester.pumpAndSettle();
    pending.complete(_input('owner-one.txt','Sensitive owner-one content'));
    await tester.pumpAndSettle();
    expect(find.text('owner-one.txt'), findsNothing);
    expect(find.text('Sensitive owner-one content'), findsNothing);
    expect(tester.widget<TextField>(_query).controller!.text, isEmpty);
    expect(find.byType(TextField), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('late asynchronous document parse cannot leak after owner switch', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.instance..selectForTesting('owner-one');
    addTearDown(() => scope.selectForTesting(null));
    final pending = Completer<PrivateDocument>();
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(
        unifiedComposer: true,
        privateDocumentPicker: () async => _input('owner-one.pdf', '%PDF-1.7'),
        privateDocumentParser: (_) => pending.future,
      )),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(_pick);
    await tester.pump();
    scope.selectForTesting('owner-two');
    await tester.pumpAndSettle();
    pending.complete(await PrivateDocument.parseAsync(_input('owner-one.pdf', '%PDF-1.7'),
        pdfExtractor: (_) async => ['Sensitive owner-one context.']));
    await tester.pumpAndSettle();
    expect(find.text('owner-one.pdf'), findsNothing);
    expect(find.text('Sensitive owner-one context.'), findsNothing);
    expect(tester.widget<TextField>(_query).controller!.text, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
