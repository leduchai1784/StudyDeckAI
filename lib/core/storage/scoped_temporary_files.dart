import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'user_scope.dart';

/// Only app-owned temporary media. Picked source files and legacy recordings
/// are never deleted. OS temporary storage is not a durable offline backup.
class ScopedTemporaryFiles {
  final UserLease lease = UserScope.instance.capture();

  Future<Directory> directory() async {
    lease.validate(writing: true);
    final root = await getTemporaryDirectory();
    lease.validate(writing: true);
    final ownerSegment = base64Url.encode(utf8.encode(lease.owner!));
    final directory = Directory(
        '${root.path}/studydeck_private_v1/$ownerSegment/${lease.generation}');
    await directory.create(recursive: true);
    lease.validate(writing: true);
    return directory;
  }

  Future<File> importFile(File source) async {
    lease.validate(writing: true);
    final directory = await this.directory();
    final extension = source.path.split('.').last.toLowerCase();
    final suffix =
        RegExp(r'^[a-z0-9]{1,8}$').hasMatch(extension) ? '.$extension' : '.bin';
    final copied = await source.copy(
        '${directory.path}/import_${DateTime.now().microsecondsSinceEpoch}$suffix');
    lease.validate(writing: true);
    return copied;
  }
}
