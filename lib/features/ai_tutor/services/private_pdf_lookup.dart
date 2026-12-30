import 'dart:convert';
import 'dart:typed_data';

import 'private_document_limits.dart';

import 'private_pdf_platform_stub.dart'
    if (dart.library.js_interop) 'private_pdf_platform_web.dart' as platform;

enum PrivatePdfError {
  invalid, tooLarge, tooComplex, encrypted, unsupported, noText, timeout, unavailable,
}

class PrivatePdfException implements Exception {
  const PrivatePdfException(this.kind);
  final PrivatePdfError kind;
}

/// Standalone, inactive prototype. A future Web build must package and load
/// the same-origin verified script. No UI or remote fallback here.
Future<List<String>> extractPrivatePdfPages(Uint8List bytes) async {
  if (bytes.length > privateDocumentMaxBytes) {
    throw const PrivatePdfException(PrivatePdfError.tooLarge);
  }
  final String raw;
  try {
    raw = await platform.parsePrivatePdf(bytes).timeout(const Duration(seconds: 12));
  } catch (_) {
    throw const PrivatePdfException(PrivatePdfError.unavailable);
  }
  return decodePrivatePdfReply(raw);
}

/// Validate the exact finite bridge contract without trusting raw JS values.
/// List index + 1 is the original page, even when that page has no text.
/// No OCR, no guess at missing content.
List<String> decodePrivatePdfReply(String raw) {
  if (raw.length > 2 * 1024 * 1024) {
    throw const PrivatePdfException(PrivatePdfError.tooComplex);
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    throw const PrivatePdfException(PrivatePdfError.invalid);
  }
  if (decoded is! Map<String, dynamic>) {
    throw const PrivatePdfException(PrivatePdfError.invalid);
  }
  final status = decoded['status'];
  if (status != 'ok') {
    if (decoded.length != 1) {
      throw const PrivatePdfException(PrivatePdfError.invalid);
    }
    throw PrivatePdfException(switch (status) {
      'too_large' => PrivatePdfError.tooLarge,
      'too_complex' => PrivatePdfError.tooComplex,
      'encrypted' => PrivatePdfError.encrypted,
      'unsupported' => PrivatePdfError.unsupported,
      'no_text' => PrivatePdfError.noText,
      'timeout' => PrivatePdfError.timeout,
      'unavailable' => PrivatePdfError.unavailable,
      _ => PrivatePdfError.invalid,
    });
  }
  final pages = decoded['pages'];
  if (decoded.length != 2 || pages is! List || pages.isEmpty || pages.length > 24) {
    throw const PrivatePdfException(PrivatePdfError.invalid);
  }
  final result = <String>[];
  var total = 0;
  for (final page in pages) {
    if (page is! String || page.length > 32 * 1024) {
      throw const PrivatePdfException(PrivatePdfError.invalid);
    }
    total += page.length;
    if (total > 256 * 1024) {
      throw const PrivatePdfException(PrivatePdfError.tooComplex);
    }
    result.add(page);
  }
  if (!result.any((page) => page.trim().isNotEmpty)) {
    throw const PrivatePdfException(PrivatePdfError.noText);
  }
  return List.unmodifiable(result);
}
