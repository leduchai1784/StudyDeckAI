import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_android_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('studydeck/private_document');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('returns only basename and bounded bytes, no owner or URI input', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'pick');
      expect(call.arguments, isNull);
      return {'filename': 'Example.docx', 'bytes': Uint8List.fromList([1, 2])};
    });
    final selected = await pickAndroidPrivateDocument();
    expect(selected!.filename, 'Example.docx');
    expect(selected.bytes, [1, 2]);
  });

  test('cancel returns null and malformed or oversized payloads fail', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    expect(await pickAndroidPrivateDocument(), isNull);
    for (final result in [
      {'filename': '../x.txt', 'bytes': Uint8List.fromList([1])},
      {'filename': 'x.pdf', 'bytes': Uint8List.fromList([1])},
      {'filename': 'x.txt', 'bytes': Uint8List(5 * 1024 * 1024 + 1)},
      {'filename': 'x.txt', 'bytes': Uint8List(0)},
      {'filename': 'x.txt', 'bytes': Uint8List(1), 'uri': 'unexpected'},
    ]) {
      messenger.setMockMethodCallHandler(channel, (_) async => result);
      await expectLater(pickAndroidPrivateDocument(), throwsFormatException);
    }
  });

  test('accepts the exact 5 MB native payload boundary', () async {
    final bytes = Uint8List(5 * 1024 * 1024);
    messenger.setMockMethodCallHandler(channel,
        (_) async => {'filename': 'boundary.txt', 'bytes': bytes});
    expect((await pickAndroidPrivateDocument())!.bytes.length, bytes.length);
  });
}
