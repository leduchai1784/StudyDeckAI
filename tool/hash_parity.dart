// Offline parity measurement, not an alternative importer canonicalizer.
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';

Object? sorted(Object? value) {
  if (value is Map<String, dynamic>) {
    final keys = value.keys.toList()..sort();
    return {for (final key in keys) key: sorted(value[key])};
  }
  if (value is List) return value.map(sorted).toList();
  return value;
}

void main() {
  const base = 'docs/dataset-integration/evidence/phase3_6';
  final input =
      jsonDecode(File('$base/hash-vectors.json').readAsStringSync()) as Map;
  final records = <Map<String, dynamic>>[];
  for (final vector in input['records'] as List) {
    final record = Map<String, dynamic>.from(vector['record'] as Map);
    record['metadata'] = Map<String, dynamic>.from(record['metadata'] as Map)
      ..remove('checksum');
    final native = jsonEncode(sorted(record));
    records.add({
      'name': vector['name'],
      'canonical_byte_hash_pass': sha256
              .convert(utf8.encode(vector['canonical'] as String))
              .toString() ==
          vector['sha256'],
      'native_canonical_match': native == vector['canonical'],
      'native': native,
    });
  }
  final files = [
    for (final vector in input['files'] as List)
      {
        'name': vector['name'],
        'pass': sha256
                .convert(List<int>.from(vector['bytes'] as List))
                .toString() ==
            vector['sha256'],
      }
  ];
  final report = {'records': records, 'files': files};
  File('$base/hash-dart.json').writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(report)}\n');
  stdout.writeln(jsonEncode(report));
  if (records.any((x) => x['canonical_byte_hash_pass'] != true) ||
      files.any((x) => x['pass'] != true)) {
    exitCode = 1;
  }
}
