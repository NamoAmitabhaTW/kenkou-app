import 'dart:io';

import 'file_lock.dart';

class SafeFile {
  SafeFile(this.path);

  final String path;

  File get file => File(path);
  File get _tempFile => File('$path.tmp');

  Future<R> locked<R>(Future<R> Function() action) => FileLock.run(path, action);

  Future<void> writeBytes(List<int> bytes) => locked(() async {
        await file.parent.create(recursive: true);
        await _tempFile.writeAsBytes(bytes, flush: true);
        await _tempFile.rename(path);
      });

  Future<void> copyFrom(File source) async => writeBytes(await source.readAsBytes());
}
