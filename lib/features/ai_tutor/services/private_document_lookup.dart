import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart' show PlatformException;

import 'private_document_android_picker.dart';
import 'private_document_limits.dart';
import 'private_docx_lookup.dart';
import 'private_pdf_lookup.dart';

export 'private_document_limits.dart';

const privateDocumentMaxQuery = 300;

enum PrivateDocumentError { unsupported, oversized, empty, invalidText, invalidDocument, tooComplex, unreadable, encrypted, noText }

class PrivateDocumentException implements Exception {
  const PrivateDocumentException(this.kind);
  final PrivateDocumentError kind;
}

/// Deliberately separate from public catalog retrieval and Tutor transport.
class PrivateDocumentInput {
  const PrivateDocumentInput(this.filename, this.bytes);
  final String filename;
  final Uint8List bytes;
}

typedef PrivateDocumentPicker = Future<PrivateDocumentInput?> Function();

/// Original-file admission shared by local extraction and provider file mode.
void validatePrivateDocumentFile(PrivateDocumentInput input) {
  if (input.filename.length > 180 ||
      input.filename.contains(RegExp(r'[/\\\x00-\x1f\x7f]'))) {
    throw const PrivateDocumentException(PrivateDocumentError.unsupported);
  }
  if (input.bytes.length > privateDocumentMaxBytes) {
    throw const PrivateDocumentException(PrivateDocumentError.oversized);
  }
}

/// Direct native Android SAF or a browser-selected local file. No cache,
/// API, local persistence, or request logging.
bool get supportsPrivateDocumentPicker =>
    kIsWeb || defaultTargetPlatform == TargetPlatform.android;

Future<PrivateDocumentInput?> pickPrivateDocument() async {
  if (!kIsWeb) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      throw const PrivateDocumentException(PrivateDocumentError.unsupported);
    }
    try {
      final selected = await pickAndroidPrivateDocument();
      return selected == null
          ? null
          : PrivateDocumentInput(selected.filename, selected.bytes);
    } on PlatformException catch (error) {
      throw _nativeDocumentError(error.code);
    } on FormatException catch (error) {
      throw _nativeDocumentError(error.message);
    } catch (_) {
      throw const PrivateDocumentException(PrivateDocumentError.unreadable);
    }
  }
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['txt', 'docx', 'pdf'],
  );
  if (file == null) return null;
  if (!file.name.toLowerCase().endsWith('.txt') &&
      !file.name.toLowerCase().endsWith('.docx') &&
      !file.name.toLowerCase().endsWith('.pdf')) {
    throw const PrivateDocumentException(PrivateDocumentError.unsupported);
  }
  final reported = file.lengthSync() ?? await file.length();
  if (reported != null && reported > privateDocumentMaxBytes) {
    throw const PrivateDocumentException(PrivateDocumentError.oversized);
  }
  final builder = BytesBuilder(copy: true);
  final clock = Stopwatch()..start();
  await for (final block in file.readAsByteStream().timeout(
      const Duration(seconds: 15))) {
    if (clock.elapsed > const Duration(seconds: 15)) {
      throw const PrivateDocumentException(PrivateDocumentError.unreadable);
    }
    if (block.length > privateDocumentMaxBytes - builder.length) {
      throw const PrivateDocumentException(PrivateDocumentError.oversized);
    }
    builder.add(block);
  }
  return PrivateDocumentInput(file.name, builder.takeBytes());
}

PrivateDocumentException _nativeDocumentError(String code) =>
    PrivateDocumentException(switch (code) {
      'UNSUPPORTED' => PrivateDocumentError.unsupported,
      'OVERSIZED' => PrivateDocumentError.oversized,
      'EMPTY' => PrivateDocumentError.empty,
      _ => PrivateDocumentError.unreadable,
    });

const _stop = {
  'a', 'an', 'the', 'is', 'are', 'was', 'were', 'be', 'to', 'of', 'in',
  'on', 'at', 'for', 'from', 'with', 'and', 'or', 'it', 'this', 'that',
  'what', 'how', 'why', 'when', 'where', 'who', 'which', 'does', 'do',
  'did', 'please', 'about', 'tell', 'me', 'you', 'your', 'can', 'could',
  'would', 'should', 'explain', 'give', 'find', 'show', 'information',
  'là', 'gì', 'có', 'của', 'và', 'cho', 'tôi', 'mình', 'bạn', 'về',
  'nào', 'như', 'thế', 'tại', 'sao', 'hãy', 'giải', 'thích',
  'thông', 'tin', 'trong', 'tệp', 'file', 'này', 'đó', 'được', 'không'
};
final _token = RegExp(r'[a-z0-9\u00c0-\u024f\u1e00-\u1eff]+',
    unicode: true);
Set<String> _tokens(String value) => _token.allMatches(value.toLowerCase())
    .map((match) => match.group(0)!)
    .where((token) => token.length >= 2 && !_stop.contains(token))
    .toSet();

class PrivateDocumentCitation {
  const PrivateDocumentCitation._(this.filename, this.startLine, this.endLine,
      this.excerpt, this._words, {this.paragraph = false, this.page = false});
  final String filename;
  final int startLine;
  final int endLine;
  final String excerpt;
  final Set<String> _words;
  final bool paragraph;
  final bool page;
  String get locator => page ? 'Trang $startLine' : paragraph ? 'Đoạn $startLine' : startLine == endLine
      ? 'Dòng $startLine'
      : 'Dòng $startLine–$endLine';
}

class PrivateDocument {
  PrivateDocument._(this.filename, this._chunks);
  final String filename;
  final List<PrivateDocumentCitation> _chunks;

  /// PDF pages come from the bounded on-device Web extractor. Preserve page
  /// positions (including blanks); never combine evidence across pages.
  /// The caller must recheck its owner/generation after this asynchronous step.
  static Future<PrivateDocument> parseAsync(
    PrivateDocumentInput input, {
    Future<List<String>> Function(Uint8List)? pdfExtractor,
  }) async {
    final name = input.filename;
    if (!name.toLowerCase().endsWith('.pdf')) {
      return parse(input);
    }
    _validateNameAndSize(input);
    if (!kIsWeb && pdfExtractor == null) {
      throw const PrivateDocumentException(PrivateDocumentError.unsupported);
    }
    final List<String> pages;
    try {
      pages = await (pdfExtractor ?? extractPrivatePdfPages)(input.bytes);
    } on PrivatePdfException catch (error) {
      throw PrivateDocumentException(switch (error.kind) {
        PrivatePdfError.tooLarge => PrivateDocumentError.oversized,
        PrivatePdfError.tooComplex => PrivateDocumentError.tooComplex,
        PrivatePdfError.encrypted => PrivateDocumentError.encrypted,
        PrivatePdfError.unsupported => PrivateDocumentError.unsupported,
        PrivatePdfError.noText => PrivateDocumentError.noText,
        PrivatePdfError.timeout || PrivatePdfError.unavailable => PrivateDocumentError.unreadable,
        _ => PrivateDocumentError.invalidDocument,
      });
    }
    if (pages.isEmpty || pages.length > 24 ||
        pages.any((page) => page.length > 32 * 1024)) {
      throw const PrivateDocumentException(PrivateDocumentError.tooComplex);
    }
    var total = 0;
    for (final page in pages) {
      if (page.contains(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]'))) {
        throw const PrivateDocumentException(PrivateDocumentError.invalidDocument);
      }
      total += page.length;
      if (total > 256 * 1024) {
        throw const PrivateDocumentException(PrivateDocumentError.tooComplex);
      }
    }
    return _fromLines(name, pages, isPdf: true);
  }

  static void _validateNameAndSize(PrivateDocumentInput input) {
    validatePrivateDocumentFile(input);
  }

  static PrivateDocument parse(PrivateDocumentInput input) {
    // Filename must be a plain safe basename, not a path or control sequence.
    final name = input.filename;
    final isDocx = name.toLowerCase().endsWith('.docx');
    if (!isDocx && !name.toLowerCase().endsWith('.txt')) {
      throw const PrivateDocumentException(PrivateDocumentError.unsupported);
    }
    _validateNameAndSize(input);
    final List<String> lines;
    if (isDocx) {
      try {
        lines = extractPrivateDocxParagraphs(input.bytes);
      } on PrivateDocxException catch (error) {
        throw PrivateDocumentException(error.kind == PrivateDocxError.tooComplex
            ? PrivateDocumentError.tooComplex : PrivateDocumentError.invalidDocument);
      }
    } else {
      String text;
      try {
      text = utf8.decode(input.bytes, allowMalformed: false);
    } on FormatException {
      throw const PrivateDocumentException(PrivateDocumentError.invalidText);
    }
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    if (text.contains(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]')) ||
        text.trimLeft().startsWith('%PDF-') ||
        text.trimLeft().startsWith('PK\u0003\u0004')) {
      throw const PrivateDocumentException(PrivateDocumentError.invalidText);
    }
    lines = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    }
    return _fromLines(name, lines, isDocx: isDocx);
  }

  static PrivateDocument _fromLines(
    String name, List<String> lines, {bool isDocx = false, bool isPdf = false}
  ) {
    if (lines.length > 4000) {
      throw const PrivateDocumentException(PrivateDocumentError.tooComplex);
    }
    final chunks = <PrivateDocumentCitation>[];
    var start = 0;
    var last = 0;
    var pending = <String>[];
    var units = 0;
    void flush() {
      if (pending.isEmpty) return;
      final excerpt = pending.join('\n');
      final words = _tokens(excerpt);
      if (words.isNotEmpty) {
        chunks.add(PrivateDocumentCitation._(
            name, start, last, excerpt, Set.unmodifiable(words), paragraph: isDocx, page: isPdf));
      }
      pending = <String>[];
      units = 0;
    }
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) {
        flush();
        continue;
      }
      // Split long lines at whitespace only: no fabricated partial tokens.
      // An overlong uninterrupted token cannot be safely represented.
      final chars = line.runes.toList(growable: false);
      if (chars.length > 800) {
        flush();
        var offset = 0;
        while (offset < chars.length) {
          var end = offset + 800 < chars.length ? offset + 800 : chars.length;
          if (end < chars.length) {
            while (end > offset && ![32, 9, 10, 13].contains(chars[end - 1])) {
              end--;
            }
            if (end == offset) {
              throw const PrivateDocumentException(PrivateDocumentError.tooComplex);
            }
          }
          final excerpt = String.fromCharCodes(chars.sublist(offset, end));
          offset = end;
          final words = _tokens(excerpt);
          if (words.isNotEmpty) {
            chunks.add(PrivateDocumentCitation._(
                name, i + 1, i + 1, excerpt, Set.unmodifiable(words), paragraph: isDocx, page: isPdf));
          }
        }
        continue;
      }
      if (pending.isNotEmpty && units + chars.length + 1 > 800) flush();
      if (pending.isEmpty) start = i + 1;
      pending.add(line);
      last = i + 1;
      units += chars.length + 1;
      if (isDocx || isPdf) flush();
    }
    flush();
    if (chunks.isEmpty) {
      throw const PrivateDocumentException(PrivateDocumentError.empty);
    }
    if (chunks.length > 512) {
      throw const PrivateDocumentException(PrivateDocumentError.tooComplex);
    }
    return PrivateDocument._(name, List.unmodifiable(chunks));
  }

  /// Lexical ranking, not an invented answer. Require meaningful evidence:
  /// all query tokens must occur in a single chunk. Prefer more compact
  /// exact excerpts, stable original order on ties.
  List<PrivateDocumentCitation> search(String rawQuery) {
    if (rawQuery.trim().isEmpty || rawQuery.length > privateDocumentMaxQuery) {
      return const [];
    }
    final query = _tokens(rawQuery);
    if (query.isEmpty || query.length > 24) return const [];
    final hits = <(int, PrivateDocumentCitation)>[];
    for (var i = 0; i < _chunks.length; i++) {
      final chunk = _chunks[i];
      if (chunk._words.containsAll(query)) hits.add((i, chunk));
    }
    hits.sort((a, b) {
      final compact = a.$2._words.length.compareTo(b.$2._words.length);
      return compact != 0 ? compact : a.$1.compareTo(b.$1);
    });
    return List.unmodifiable(hits.take(3).map((hit) => hit.$2));
  }
}
