import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/services/shared_catalog_lookup_service.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_docx_lookup.dart';

const _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const _types = '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
    '</Types>';
const _rels = '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="r1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
    '</Relationships>';
String _word(String body) => '<w:document xmlns:w="$_w"><w:body>$body</w:body></w:document>';
Uint8List _docx(String xml, {String relations = _rels, bool stored = false,
    Map<String,String> additional = const {}}) {
  final package = Archive();
  for (final entry in {'[Content_Types].xml': _types, '_rels/.rels': relations,
    'word/document.xml': xml, ...additional}.entries) {
    final file = ArchiveFile.bytes(entry.key, utf8.encode(entry.value));
    if (stored) file.compression = CompressionType.none;
    package.addFile(file);
  }
  return ZipEncoder().encodeBytes(package);
}

void main() {
  test('oversized expanded DOCX reports complexity despite a small original file', () {
    final bytes = _docx(_word('<w:p><w:r><w:t>${'x' * (1024 * 1024)}</w:t></w:r></w:p>'));
    expect(bytes.length, lessThan(privateDocumentMaxBytes));
    expect(() => PrivateDocument.parse(PrivateDocumentInput('expanded.docx', bytes)),
        throwsA(isA<PrivateDocumentException>().having(
            (error) => error.kind, 'kind', PrivateDocumentError.tooComplex)));
  });

  for (final stored in [false, true]) {
    test('real synthetic DOCX exact paragraph text and cited index stored=$stored', () {
      final bytes = _docx(_word('<w:p><w:r><w:t>Acid &amp; base.</w:t></w:r></w:p>'
          '<w:p/><w:p><w:r><w:t>Photosynthesis uses </w:t></w:r>'
          '<w:r><w:t>light.</w:t></w:r></w:p>'), stored: stored);
      expect(extractPrivateDocxParagraphs(bytes),
          ['Acid & base.', '', 'Photosynthesis uses light.']);
      final doc = PrivateDocument.parse(PrivateDocumentInput('science.docx', bytes));
      final hit = doc.search('Photosynthesis').single;
      expect(hit.excerpt, 'Photosynthesis uses light.');
      expect(hit.locator, 'Đoạn 3');
      expect(hit.filename, 'science.docx');
      expect(doc.search('base photosynthesis'), isEmpty);
    });
  }
  test('unsafe source and malformed package fail closed', () {
    final good = _word('<w:p><w:r><w:t>Safe sample</w:t></w:r></w:p>');
    final fail = throwsA(isA<PrivateDocxException>());
    expect(() => extractPrivateDocxParagraphs(_docx('<!DOCTYPE foo [<!ENTITY x SYSTEM "https://example.invalid/secret">]>$good')), fail);
    expect(() => extractPrivateDocxParagraphs(_docx(good.replaceFirst('Safe sample','<w:object/>'))), fail);
    expect(() => extractPrivateDocxParagraphs(_docx(good,
        relations: _rels.replaceFirst('Target="word/document.xml"', 'TargetMode="External" Target="https://example.invalid/file"'))), fail);
    expect(() => extractPrivateDocxParagraphs(_docx(good,
        additional: {'word/_rels/document.xml.RELS': _rels.replaceFirst(
            'Target="word/document.xml"', 'TargetMode="External" Target="https://example.invalid/file"')})), fail);
    expect(() => extractPrivateDocxParagraphs(_docx(good.replaceFirst(
        '<w:r>', '<w:r><w:rPr><w:vanish/></w:rPr>'))), fail);
    expect(() => extractPrivateDocxParagraphs(_docx(good.replaceFirst(
        '<w:r>', '<w:AlternateContent/><w:r>'))), fail);
    expect(() => extractPrivateDocxParagraphs(_docx(good,
        relations: _rels.replaceFirst('<Relationships', '<NotRelationships')
            .replaceFirst('</Relationships>', '</NotRelationships>'))), fail);
    expect(() => extractPrivateDocxParagraphs(_docx(good,
        additional: {'word/vbaProject.bin':'macro'})), fail);
    expect(() => extractPrivateDocxParagraphs(_docx(good,
        additional: {'../outside.xml':'bad'})), fail);
    expect(() => extractPrivateDocxParagraphs(_docx(good,
        additional: {'word/DOCUMENT.XML':'ambiguous'})), fail);
    final truncated = _docx(good);
    expect(() => extractPrivateDocxParagraphs(Uint8List.sublistView(truncated,0,truncated.length-3)), fail);
  });
  testWidgets('unified Tutor accepts DOCX with actual paragraph', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.instance..selectForTesting('fixture-owner');
    addTearDown(() => scope.selectForTesting(null));
    var networkCalls = 0;
    final lookup = SharedCatalogLookupService.forTesting((_) async {
      networkCalls++;
      throw StateError('not allowed');
    }, scope, publicExamples: true);
    final file = _docx(_word('<w:p/><w:p><w:r><w:t>Catalysts accelerate reactions.</w:t></w:r></w:p>'));
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(
        unifiedComposer: true, sharedLookup: lookup,
        privateDocumentPicker: () async => PrivateDocumentInput('lab.docx', file),
      )),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tải tài liệu .txt/.docx'));
    await tester.pumpAndSettle();
    final query = find.byType(TextField);
    await tester.enterText(query,'Catalysts');
    await tester.pump();
    final search = find.byKey(const ValueKey('ai-chat-submit'));
    await tester.ensureVisible(search);
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(find.text('lab.docx · Đoạn 2'), findsOneWidget);
    expect(find.text('Catalysts accelerate reactions.'), findsOneWidget);
    expect(networkCalls,0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('forged declared length may not expand past destination cap', () {
    final text = List.generate(90, (i) => 'word$i ').join();
    final bytes = _docx(_word('<w:p><w:r><w:t>$text</w:t></w:r></w:p>'));
    final view = ByteData.sublistView(bytes);
    // Locate the exact target entry in the generated central directory;
    // modify both size fields consistently, retaining the compressed payload.
    for (var i = 0; i < bytes.length - 46; i++) {
      if (view.getUint32(i, Endian.little) != 0x02014b50) continue;
      final size = view.getUint16(i + 28, Endian.little);
      if (i + 46 + size > bytes.length) continue;
      final name = utf8.decode(Uint8List.sublistView(bytes,i+46,i+46+size));
      if (name != 'word/document.xml') continue;
      final local = view.getUint32(i+42,Endian.little);
      view.setUint32(i+24, 10, Endian.little);
      view.setUint32(local+22, 10, Endian.little);
      expect(() => extractPrivateDocxParagraphs(bytes), throwsA(isA<PrivateDocxException>()));
      return;
    }
    fail('fixture missing target central entry');
  });
}
