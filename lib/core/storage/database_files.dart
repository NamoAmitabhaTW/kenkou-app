import 'dart:io';
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart';

enum DatabaseCheck {
  missing,
  ok,

  restored,

  reset,
}

class DatabaseFiles {
  DatabaseFiles(this.directory, {this.keep = 3});

  static const fileName = 'kenkou.sqlite';

  final String directory;
  final int keep;

  String get path => '$directory/$fileName';
  Directory get snapshots => Directory('$directory/db_snapshots');

  static Future<DatabaseCheck> prepareInBackground(String directory, DateTime now) =>
      Isolate.run(() => DatabaseFiles(directory).prepare(now));

  DatabaseCheck prepare(DateTime now) {
    final main = File(path);
    final present = main.existsSync();
    final empty = present && main.lengthSync() == 0;
    if (present && !empty) {
      if (usable(path)) {
        _snapshot(now);
        return DatabaseCheck.ok;
      }
      if (healthy(path)) return DatabaseCheck.ok;
    }
    final staged = _stageRestore(now);
    if (staged == null) {
      if (!present || empty) return DatabaseCheck.missing;
      _quarantine(now);
      return DatabaseCheck.reset;
    }
    _quarantine(now);
    staged.renameSync(path);
    return DatabaseCheck.restored;
  }

  File? _stageRestore(DateTime now) {
    for (final snapshot in snapshotFiles(now: now).reversed) {
      if (!usable(snapshot.path)) continue;
      final tempFile = File('$path.tmp');
      tempFile.writeAsBytesSync(snapshot.readAsBytesSync(), flush: true);
      return tempFile;
    }
    return null;
  }

  List<File> snapshotFiles({DateTime? now}) {
    if (!snapshots.existsSync()) return [];
    final pattern = RegExp(r'^kenkou-(\d{8})\.sqlite$');
    final today = now == null ? null : _dayStamp(now);
    String dayOf(File file) => pattern.firstMatch(file.uri.pathSegments.last)!.group(1)!;
    int future(File file) => today != null && dayOf(file).compareTo(today) > 0 ? 1 : 0;
    return [
      for (final entity in snapshots.listSync())
        if (entity is File && pattern.hasMatch(entity.uri.pathSegments.last)) entity,
    ]..sort((a, b) {
        final byFuture = future(b) - future(a);
        return byFuture != 0 ? byFuture : a.path.compareTo(b.path);
      });
  }

  static bool healthy(String path) => _quickCheck(path, requireTable: false);

  static bool usable(String path) {
    final file = File(path);
    return file.existsSync() && file.lengthSync() > 0 && _quickCheck(path, requireTable: true);
  }

  static const _requiredTable = 'activity_records';

  static bool _quickCheck(String path, {required bool requireTable}) {
    Database? db;
    try {
      db = sqlite3.open(path);
      final rows = db.select('PRAGMA quick_check');
      if (rows.length != 1 || rows.first.values.first != 'ok') return false;
      if (!requireTable) return true;
      return db.select("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
          [_requiredTable]).isNotEmpty;
    } on SqliteException {
      return false;
    } finally {
      db?.dispose();
    }
  }

  void _snapshot(DateTime now) {
    final target = _snapshotFile(now);
    if (target.existsSync() && target.lengthSync() > 0) return;
    final tempFile = _snapshotTempFile(target);
    final db = sqlite3.open(path);
    try {
      db.execute('VACUUM INTO ?', [tempFile.path]);
    } finally {
      db.dispose();
    }
    _keepSnapshot(tempFile, target, now);
  }

  static String _dayStamp(DateTime now) =>
      '${now.year.toString().padLeft(4, '0')}${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}';

  File _snapshotFile(DateTime now) => File('${snapshots.path}/kenkou-${_dayStamp(now)}.sqlite');

  File _snapshotTempFile(File target) {
    snapshots.createSync(recursive: true);
    final tempFile = File('${target.path}.tmp');
    if (tempFile.existsSync()) tempFile.deleteSync();
    return tempFile;
  }

  void _keepSnapshot(File tempFile, File target, DateTime now) {
    final handle = tempFile.openSync(mode: FileMode.append);
    try {
      handle.flushSync();
    } finally {
      handle.closeSync();
    }
    tempFile.renameSync(target.path);
    final all = snapshotFiles(now: now);
    for (final old in all.take(all.length > keep ? all.length - keep : 0)) {
      old.deleteSync();
    }
  }

  void _quarantine(DateTime now) {
    final stamp = now.toUtc().toIso8601String().replaceAll(':', '-');
    for (final suffix in ['', '-journal', '-wal', '-shm']) {
      final file = File('$path$suffix');
      if (file.existsSync()) file.renameSync('$path$suffix.corrupt-$stamp');
    }
  }
}
