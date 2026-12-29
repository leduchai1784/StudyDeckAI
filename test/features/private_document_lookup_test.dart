import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';
import 'package:studydeck_ai/features/ai_tutor/services/shared_catalog_lookup_service.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/shared_catalog_lookup_pane.dart';

PrivateDocumentInput _input(String filename, String text) =>
    PrivateDocumentInput(filename, Uint8List.fromList(utf8.encode(text)));
const _entry = ValueKey('shared-rag-private-document');
const _pick = ValueKey('private-document-pick');
const _query = ValueKey('private-document-query');
const _search = ValueKey('private-document-search');
const _remove = ValueKey('private-document-remove');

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
    final boundary = PrivateDocument.parse(_input('boundary.txt',
        'needle ' + List.filled((privateDocumentMaxBytes - 8) ~/ 2, 'x ').join() + 'x'));
    expect(boundary.search('needle').single.excerpt.startsWith('needle '), true);
  });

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
    expect(() => PrivateDocument.parse(_input('long.txt', List.filled(801,'x').join() + ' falseMatch')), throwsA(isA<PrivateDocumentException>()));
  });

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('RAG file sheet isolates sources $width $brightness', (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final scope = UserScope.forTesting()..selectForTesting('owner-one');
        addTearDown(scope.dispose);
        var transportCalls = 0;
        final lookup = SharedCatalogLookupService.forTesting((_) async {
          transportCalls++;
          throw StateError('file mode must not call public catalog');
        }, scope, publicExamples: true);
        final results = <PrivateDocumentInput?>[
          _input('my-notes.txt','First line\n\nPhotosynthesis uses light.'),
          null,
          _input('my-notes.txt','Fresh chemistry content.'),
          _input('wrong.pdf','not supported'),
        ];
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(body: SharedCatalogLookupPane(
            service: lookup,
            scope: scope,
            accessLease: scope.capture(),
            checking: false,
            onRetryAccess: () {},
            documentPicker: () async => results.removeAt(0),
          )),
        ));
        await tester.tap(find.byKey(_entry));
        await tester.pumpAndSettle();
        expect(find.text('Tệp của tôi'), findsWidgets);
        await tester.tap(find.byKey(_pick));
        await tester.pumpAndSettle();
        expect(find.text('my-notes.txt'), findsOneWidget);
        await tester.enterText(find.byKey(_query),'Photosynthesis');
        await tester.pump();
        await tester.ensureVisible(find.byKey(_search));
        await tester.tap(find.byKey(_search));
        await tester.pumpAndSettle();
        expect(find.text('my-notes.txt · Dòng 3'), findsOneWidget);
        expect(find.text('Photosynthesis uses light.'), findsOneWidget);
        await tester.enterText(find.byKey(_query),'unrelated');
        await tester.pumpAndSettle();
        expect(find.text('Photosynthesis uses light.'), findsNothing);
        await tester.enterText(find.byKey(_query),'Photosynthesis');
        await tester.pump();
        await tester.ensureVisible(find.byKey(_search));
        await tester.tap(find.byKey(_search));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(_pick));
        await tester.tap(find.byKey(_pick));
        await tester.pumpAndSettle();
        expect(find.text('Photosynthesis uses light.'), findsOneWidget);
        await tester.ensureVisible(find.byKey(_pick));
        await tester.tap(find.byKey(_pick));
        await tester.pumpAndSettle();
        expect(find.text('Photosynthesis uses light.'), findsNothing);
        await tester.enterText(find.byKey(_query),'chemistry');
        await tester.pump();
        await tester.ensureVisible(find.byKey(_search));
        await tester.tap(find.byKey(_search));
        await tester.pumpAndSettle();
        expect(find.text('Fresh chemistry content.'), findsOneWidget);
        await tester.ensureVisible(find.byKey(_remove));
        await tester.tap(find.byKey(_remove));
        await tester.pumpAndSettle();
        expect(find.text('Fresh chemistry content.'), findsNothing);
        expect(find.byKey(_query), findsNothing);
        await tester.tap(find.byKey(_pick));
        await tester.pumpAndSettle();
        expect(find.text('Chỉ hỗ trợ tệp TXT UTF-8. PDF, DOCX và ảnh chưa được hỗ trợ.'), findsOneWidget);
        expect(transportCalls, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets('late owner-one picker cannot leak after owner switch', (tester) async {
    final scope = UserScope.forTesting()..selectForTesting('owner-one');
    addTearDown(scope.dispose);
    final pending = Completer<PrivateDocumentInput?>();
    final lookup = SharedCatalogLookupService.forTesting((_) async => null,
        scope, publicExamples: true);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SharedCatalogLookupPane(
      service: lookup, scope: scope, accessLease: scope.capture(), checking: false,
      onRetryAccess: () {}, documentPicker: () => pending.future,
    ))));
    await tester.tap(find.byKey(_entry));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_pick));
    await tester.pump();
    scope.selectForTesting('owner-two');
    await tester.pump();
    pending.complete(_input('owner-one.txt','Sensitive owner-one content'));
    await tester.pumpAndSettle();
    expect(find.text('owner-one.txt'), findsNothing);
    expect(find.byKey(_query), findsNothing);
    expect(find.text('Phiên tài khoản đã thay đổi. Tệp không còn khả dụng.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
