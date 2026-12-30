import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml_events.dart';

import 'private_document_limits.dart';

/// Read only WordprocessingML body paragraphs. No file-system extraction,
/// external entity resolution, relationship fetching or executable content.
enum PrivateDocxError { invalidDocument, tooComplex }

class PrivateDocxException implements Exception {
  const PrivateDocxException([this.kind = PrivateDocxError.invalidDocument]);
  final PrivateDocxError kind;
}

Never _reject() => throw const PrivateDocxException();
Never _tooComplex() => throw const PrivateDocxException(PrivateDocxError.tooComplex);
const _xmlMax = 1024 * 1024;
const _packageMax = privateDocumentMaxBytes;
const _wordNs = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const _relsNs = 'http://schemas.openxmlformats.org/package/2006/relationships';
const _typesNs = 'http://schemas.openxmlformats.org/package/2006/content-types';

class _Entry {
  const _Entry(this.start, this.end, this.method, this.crc, this.size);
  final int start, end, method, crc, size;
}

/// Cap at the destination allocation boundary, not after inflate completes.
/// Archive 4.7.1's pure-Dart Inflate.lazy writes directly to this sink.
class _BoundedOutput extends OutputMemoryStream {
  _BoundedOutput(this.limit) : super(size: limit);
  final int limit;
  void _room(int amount) {
    if (amount < 0 || amount > limit - length) {
        _reject();
      }
  }
  @override
  void reserve(int total) {
    if (total > limit) {
        _reject();
      }
    super.reserve(total);
  }
  @override
  void writeByte(int value) {
    _room(1);
    super.writeByte(value);
  }
  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _room(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }
  @override
  void writeStream(InputStream stream) {
    _room(stream.length);
    super.writeStream(stream);
  }
  @override
  void writeBackReference(int distance, int count) {
    _room(count);
    super.writeBackReference(distance, count);
  }
}

class _Zip {
  _Zip(this.bytes) : data = ByteData.sublistView(bytes);
  final Uint8List bytes;
  final ByteData data;
  final entries = <String, _Entry>{};
  final _ranges = <(int, int)>[];
  int _u16(int offset) => data.getUint16(offset, Endian.little);
  int _u32(int offset) => data.getUint32(offset, Endian.little);
  void _bounds(int start, int count, int end) {
    if (start < 0 || count < 0 || start > end || count > end - start) {
        _reject();
      }
  }

  void _extras(int start, int count) {
    final end = start + count;
    while (start < end) {
      _bounds(start, 4, end);
      final type = _u16(start);
      final length = _u16(start + 2);
      if (type == 1 || type == 0x9901) {
        _reject();
      } // ZIP64 or AES.
      start += 4;
      _bounds(start, length, end);
      start += length;
    }
  }

  String _name(int start, int size) {
    if (size == 0 || size > 180) {
        _reject();
      }
    final name = utf8.decode(Uint8List.sublistView(bytes, start, start + size),
        allowMalformed: false);
    if (!RegExp(r'^[A-Za-z0-9_.\[\]/-]+$').hasMatch(name) ||
        name.startsWith('/') || name.contains('//') ||
        name.split('/').any((part) => part == '..' || part == '.')) {
      _reject();
    }
    return name;
  }

  void parse() {
    if (bytes.length < 22 || bytes.length > _packageMax || _u32(0) != 0x04034b50) {
        _reject();
      }
    int eocd = -1;
    // A bounded comment only. Reject ambiguous duplicate footer candidates.
    for (var i = bytes.length - 22; i >= 0 && i >= bytes.length - 150; i--) {
      if (_u32(i) == 0x06054b50 && i + 22 + _u16(i + 20) == bytes.length) {
        if (eocd != -1) {
        _reject();
      }
        eocd = i;
      }
    }
    if (eocd < 0 || _u16(eocd + 4) != 0 || _u16(eocd + 6) != 0) {
        _reject();
      }
    final count = _u16(eocd + 10);
    final centralStart = _u32(eocd + 16);
    if (count == 0 || count > 80 || _u16(eocd + 8) != count ||
        centralStart + _u32(eocd + 12) != eocd) {
        _reject();
      }
    var pos = centralStart;
    var declaredTotal = 0;
    final lowerNames = <String>{};
    for (var i = 0; i < count; i++) {
      _bounds(pos, 46, eocd);
      if (_u32(pos) != 0x02014b50 || _u16(pos + 34) != 0) {
        _reject();
      }
      final flags = _u16(pos + 8);
      final method = _u16(pos + 10);
      final crc = _u32(pos + 16);
      final packed = _u32(pos + 20);
      final size = _u32(pos + 24);
      final nameSize = _u16(pos + 28);
      final extraSize = _u16(pos + 30);
      final commentSize = _u16(pos + 32);
      final local = _u32(pos + 42);
      // Only stored/deflate, UTF-8/descriptor and deflate option bits.
      // Rejected encrypted, spanning, patched, huge or high-ratio entries.
      if (size > _xmlMax) _tooComplex();
      if ((flags & ~0x080e) != 0 || !{0, 8}.contains(method) ||
          (method == 0 && (size != packed || (flags & 6) != 0)) ||
          (packed == 0 && size != 0) ||
          (packed > 0 && size > packed * 150) ||
          ((_u32(pos + 38) >> 16) & 0xf000) == 0xa000) {
        _reject();
      }
      declaredTotal += size;
      if (declaredTotal > 4 * _xmlMax) {
        _tooComplex();
      }
      _bounds(pos + 46, nameSize + extraSize + commentSize, eocd);
      final name = _name(pos + 46, nameSize);
      final lower = name.toLowerCase();
      if (!lowerNames.add(lower) || lower.endsWith('.bin') ||
          lower.contains('/embeddings/') || lower.contains('/activex/') ||
          lower.contains('vbaproject') || lower.contains('vbadata') ||
          lower.contains('/customui/') || lower.contains('/oleobject')) {
        _reject();
      }
      _extras(pos + 46 + nameSize, extraSize);
      pos += 46 + nameSize + extraSize + commentSize;

      _bounds(local, 30, centralStart);
      if (_u32(local) != 0x04034b50 || _u16(local + 6) != flags ||
          _u16(local + 8) != method) {
        _reject();
      }
      final localNameSize = _u16(local + 26);
      final localExtraSize = _u16(local + 28);
      _bounds(local + 30, localNameSize + localExtraSize, centralStart);
      if (_name(local + 30, localNameSize) != name) {
        _reject();
      }
      _extras(local + 30 + localNameSize, localExtraSize);
      final start = local + 30 + localNameSize + localExtraSize;
      _bounds(start, packed, centralStart);
      var end = start + packed;
      if ((flags & 8) == 0) {
        if (_u32(local + 14) != crc || _u32(local + 18) != packed ||
            _u32(local + 22) != size) {
        _reject();
      }
      } else {
        for (final value in [(_u32(local + 14), crc),
          (_u32(local + 18), packed), (_u32(local + 22), size)]) {
          if (value.$1 != 0 && value.$1 != value.$2) {
        _reject();
      }
        }
        _bounds(end, 12, centralStart);
        if (_u32(end) == 0x08074b50) {
          _bounds(end, 16, centralStart);
          end += 4;
        }
        if (_u32(end) != crc || _u32(end + 4) != packed ||
            _u32(end + 8) != size) {
        _reject();
      }
        end += 12;
      }
      if (_ranges.any((r) => local < r.$2 && end > r.$1)) {
        _reject();
      }
      _ranges.add((local, end));
      entries[name] = _Entry(start, start + packed, method, crc, size);
    }
    if (pos != eocd) {
        _reject();
      }
    // No hidden prefix/gaps/local entries omitted by the central directory.
    _ranges.sort((a, b) => a.$1.compareTo(b.$1));
    var expected = 0;
    for (final range in _ranges) {
      if (range.$1 != expected) {
        _reject();
      }
      expected = range.$2;
    }
    if (expected != centralStart) {
        _reject();
      }
  }

  String xml(String name, {int limit = _xmlMax}) {
    final entry = entries[name];
    if (entry == null || entry.size == 0) {
        _reject();
      }
    if (entry.size > limit) _tooComplex();
    final source = Uint8List.sublistView(bytes, entry.start, entry.end);
    Uint8List plain;
    if (entry.method == 0) {
      plain = source;
    } else {
      final input = InputMemoryStream(source);
      final output = _BoundedOutput(entry.size);
      final decoder = Inflate.lazy(input, output: output);
      final clock = Stopwatch()..start();
      var count = 0;
      while (decoder.inflateBlock()) {
        if (++count > 4096 || clock.elapsed > const Duration(seconds: 2)) {
        _tooComplex();
      }
      }
      if (!decoder.isFinished || input.position != source.length ||
          clock.elapsed > const Duration(seconds: 2)) {
        _reject();
      }
      plain = output.getBytes();
    }
    if (plain.length != entry.size || getCrc32(plain) != entry.crc) {
        _reject();
      }
    var text = utf8.decode(plain, allowMalformed: false);
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    if (RegExp(r'<!\s*(DOCTYPE|ENTITY)', caseSensitive: false).hasMatch(text) ||
        text.contains(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]'))) {
        _reject();
      }
    return text;
  }
}

Iterable<XmlEvent> _events(String text) sync* {
  var depth = 0;
  var count = 0;
  for (final event in parseEvents(text, validateNesting: true,
      validateNamespace: true, validateDocument: true, withNamespace: true)) {
    if (++count > 20000) _tooComplex();
    if (event is XmlDoctypeEvent ||
        event is XmlProcessingEvent || event is XmlCDATAEvent) {
        _reject();
      }
    if (event is XmlStartElementEvent && !event.isSelfClosing) {
      if (++depth > 40) {
        _tooComplex();
      }
    } else if (event is XmlEndElementEvent) {
      if (--depth < 0) {
        _reject();
      }
    }
    yield event;
  }
  if (depth != 0) {
        _reject();
      }
}

Iterable<XmlStartElementEvent> _directElements(
    String xml, String namespace, String root, Set<String> allowed) sync* {
  var depth = 0;
  var seenRoot = false;
  for (final event in _events(xml)) {
    if (event is XmlStartElementEvent) {
      if (depth == 0) {
        if (seenRoot || event.namespaceUri != namespace ||
            event.localName != root || event.isSelfClosing) {
          _reject();
        }
        seenRoot = true;
      } else {
        if (depth != 1 || event.namespaceUri != namespace ||
            !allowed.contains(event.localName)) {
          _reject();
        }
        yield event;
      }
      if (!event.isSelfClosing) depth++;
    } else if (event is XmlEndElementEvent) {
      depth--;
    } else if (event is XmlTextEvent && event.value.trim().isNotEmpty) {
      _reject();
    }
  }
  if (!seenRoot || depth != 0) {
    _reject();
  }
}

String? _attr(XmlStartElementEvent element, String name) {
  for (final a in element.attributes) {
    if (a.name == name) return a.value;
  }
  return null;
}

/// Entire package is checked before any paragraph becomes a searchable source;
/// it is never opened as a Word document or written to disk.
List<String> extractPrivateDocxParagraphs(Uint8List bytes) {
  try {
    final z = _Zip(bytes)..parse();
    var mainType = false;
    for (final event in _directElements(z.xml('[Content_Types].xml', limit: 65536),
        _typesNs, 'Types', {'Default','Override'})) {
      final contentType = (_attr(event, 'ContentType') ?? '').toLowerCase();
        if (contentType.contains('macroenabled') || contentType.contains('oleobject') ||
            contentType.contains('activex') || contentType.contains('vba')) {
          _reject();
        }
      if (event.localName == 'Override' && _attr(event,'PartName') == '/word/document.xml') {
        if (mainType || _attr(event,'ContentType') !=
            'application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml') {
        _reject();
      }
        mainType = true;
      }
    }
    if (!mainType || !z.entries.containsKey('_rels/.rels')) {
        _reject();
      }
    var rootTarget = false;
    for (final name in z.entries.keys.where((name) => name.toLowerCase().endsWith('.rels'))) {
      for (final event in _directElements(z.xml(name, limit: 65536),
          _relsNs, 'Relationships', {'Relationship'})) {
        final mode = _attr(event, 'TargetMode');
        if (mode != null && mode != 'Internal') {
        _reject();
      }
        final target = _attr(event, 'Target');
        if (target == null || target.contains(':') || target.startsWith('//') ||
            target.contains('\\') || target.contains('%')) {
        _reject();
      }
        if (name == '_rels/.rels' &&
            _attr(event,'Type') == 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument') {
          if (rootTarget || (target != 'word/document.xml' && target != '/word/document.xml')) {
        _reject();
      }
          rootTarget = true;
        }
      }
    }
    if (!rootTarget) {
        _reject();
      }

    // Hidden text inherited from styles is outside the supported text-only subset.
    for (final name in z.entries.keys.where((name) => name.toLowerCase() == 'word/styles.xml')) {
      for (final event in _events(z.xml(name))) {
        if (event is XmlStartElementEvent && event.namespaceUri == _wordNs &&
            {'vanish','webHidden','specVanish'}.contains(event.localName)) {
          _reject();
        }
      }
    }
    final paragraphs = <String>[];
    final tags = <(String?, String)>[];
    StringBuffer? paragraph;
    var textUnits = 0;
    var seenBody = false;
    var bodyDepth = 0;
    var paragraphDepth = 0;
    for (final event in _events(z.xml('word/document.xml'))) {
      if (event is XmlStartElementEvent) {
        final tag = (event.namespaceUri, event.localName);
        if (tags.isEmpty && tag != (_wordNs,'document')) {
        _reject();
      }
        if (tag == (_wordNs,'body')) {
          if (seenBody || tags.length != 1 || event.isSelfClosing) {
        _reject();
      }
          seenBody = true;
          bodyDepth = tags.length + 1;
        }
        if ({'AlternateContent','Choice','Fallback'}.contains(event.localName)) {
          _reject();
        }
        if (event.namespaceUri == _wordNs &&
            {'vanish','webHidden','specVanish','object','altChunk','del','ins','moveFrom','moveTo','fldSimple','fldChar',
             'instrText','txbxContent','subDoc','control','drawing','pict'}.contains(event.localName)) {
        _reject();
      }
        if (bodyDepth > 0 && tag == (_wordNs,'p')) {
          if (paragraphs.length >= 2000) _tooComplex();
          if (paragraph != null) {
        _reject();
      }
          if (event.isSelfClosing) {
            paragraphs.add('');
          } else {
            paragraph = StringBuffer();
            paragraphDepth = tags.length + 1;
          }
        }
        if (paragraph != null && event.namespaceUri == _wordNs &&
            {'tab','br','cr'}.contains(event.localName)) {
          paragraph.write(' ');
          textUnits++;
        }
        if (!event.isSelfClosing) tags.add(tag);
      } else if (event is XmlEndElementEvent) {
        if (tags.isEmpty) {
        _reject();
      }
        if (paragraph != null && tags.length == paragraphDepth) {
          paragraphs.add(paragraph.toString());
          paragraph = null;
        }
        if (bodyDepth == tags.length && tags.last == (_wordNs,'body')) bodyDepth = 0;
        tags.removeLast();
      } else if (event is XmlTextEvent && paragraph != null &&
          tags.isNotEmpty && tags.last == (_wordNs,'t')) {
        textUnits += event.value.length;
        if (textUnits > 256 * 1024) {
        _tooComplex();
      }
        paragraph.write(event.value);
      }
    }
    if (!seenBody || bodyDepth != 0 || paragraph != null || tags.isNotEmpty ||
        paragraphs.isEmpty) {
        _reject();
      }
    return List.unmodifiable(paragraphs);
  } on PrivateDocxException {
    rethrow;
  } catch (_) {
    // No filename, XML, entry payload, stack or external link in diagnostics.
    throw const PrivateDocxException();
  }
}
