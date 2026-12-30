import 'package:flutter/services.dart';

import 'private_document_limits.dart';

/// Native result, with no URI or file path crossing the platform channel.
/// The caller must recheck the current owner/generation after awaiting.
class AndroidPrivateDocument {
  const AndroidPrivateDocument(this.filename, this.bytes);
  final String filename;
  final Uint8List bytes;
}

Future<AndroidPrivateDocument?> pickAndroidPrivateDocument() async {
  const channel = MethodChannel('studydeck/private_document');
  final result = await channel.invokeMethod<Object?>('pick');
  if (result == null) {
    return null;
  }
  if (result is! Map ||
      result.length != 2 ||
      result['filename'] is! String ||
      result['bytes'] is! Uint8List) {
    throw const FormatException('UNREADABLE');
  }
  final filename = result['filename'] as String;
  final bytes = result['bytes'] as Uint8List;
  if (filename.length > 180 ||
      filename.contains(RegExp(r'[/\\\x00-\x1f\x7f]')) ||
      !(filename.toLowerCase().endsWith('.txt') ||
          filename.toLowerCase().endsWith('.docx'))) {
    throw const FormatException('UNSUPPORTED');
  }
  if (bytes.length > privateDocumentMaxBytes) {
    throw const FormatException('OVERSIZED');
  }
  if (bytes.isEmpty) {
    throw const FormatException('EMPTY');
  }
  return AndroidPrivateDocument(filename, bytes);
}
