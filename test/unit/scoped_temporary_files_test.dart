import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/scoped_temporary_files.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'media paths isolate owner/session, preserve picked source and reject stale import',
      () async {
    final root = await Directory.systemTemp.createTemp('studydeck_scope_test_');
    addTearDown(() => root.delete(recursive: true));
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => root.path);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    UserScope.instance.selectForTesting('a');
    final a = ScopedTemporaryFiles();
    final source = File('${root.path}/picked.m4a');
    await source.writeAsBytes([1, 2, 3]);
    final copy = await a.importFile(source);
    final aDirectory = await a.directory();
    expect(copy.parent.path, aDirectory.path);
    expect(await source.readAsBytes(), [1, 2, 3]);
    UserScope.instance.selectForTesting('b');
    expect((await ScopedTemporaryFiles().directory()).path,
        isNot(aDirectory.path));
    await expectLater(a.importFile(source), throwsA(isA<UserScopeException>()));
    UserScope.instance.selectForTesting('a');
    expect((await ScopedTemporaryFiles().directory()).path,
        isNot(aDirectory.path));
    expect(await copy.readAsBytes(), [1, 2, 3]);
  });
}
