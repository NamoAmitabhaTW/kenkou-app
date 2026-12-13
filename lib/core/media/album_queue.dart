import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';

import '../debug_log.dart';
import '../storage/app_database.dart';
import '../system_channel.dart';

enum AlbumFailure {
  noAccess,

  noSpace,

  unsupported,

  unexpected,
}

enum AlbumKind {
  picture,

  card,

  certificate,
}

enum AlbumDiscardReason {
  family,

  unsupported,

  missing,
}

enum AlbumDiscardResult {
  discarded,

  saving,
}

class AlbumSaveException implements Exception {
  const AlbumSaveException(this.failure, [this.detail]);

  final AlbumFailure failure;
  final Object? detail;

  @override
  String toString() => 'AlbumSaveException(${failure.name}: $detail)';
}

abstract interface class AlbumSaver {
  Future<void> saveImage(String path);

  Future<bool> hasAccess();

  Future<bool> requestAccess();
}

class GalAlbumSaver implements AlbumSaver {
  const GalAlbumSaver();

  @override
  Future<void> saveImage(String path) => _guard(() => Gal.putImage(path));

  @override
  Future<bool> hasAccess() => _ask(Gal.hasAccess);

  @override
  Future<bool> requestAccess() => _ask(Gal.requestAccess);

  static Future<void> _guard(Future<void> Function() save) async {
    try {
      await save();
    } on GalException catch (e) {
      throw AlbumSaveException(
        switch (e.type) {
          GalExceptionType.accessDenied => AlbumFailure.noAccess,
          GalExceptionType.notEnoughSpace => AlbumFailure.noSpace,
          GalExceptionType.notSupportedFormat => AlbumFailure.unsupported,
          GalExceptionType.unexpected => AlbumFailure.unexpected,
        },
        e,
      );
    } catch (e) {
      throw AlbumSaveException(AlbumFailure.unexpected, e);
    }
  }

  static Future<bool> _ask(Future<bool> Function({bool toAlbum}) ask) async {
    try {
      return await ask();
    } catch (e) {
      debugLog('ALBUM', '查相簿權限失敗:$e');
      return false;
    }
  }
}

enum AlbumItemState {
  held,
  waiting,
  saving,
  saved,
  failed,

  discarded,
}

@immutable
class AlbumItem {
  const AlbumItem({
    required this.fileName,
    required this.state,
    this.failure,
    this.discardReason,
  });

  final String fileName;
  final AlbumItemState state;
  final AlbumFailure? failure;
  final AlbumDiscardReason? discardReason;

  String get recordId => AlbumQueue.recordIdOf(fileName);

  bool get isPending => state != AlbumItemState.saved && state != AlbumItemState.discarded;
}

@immutable
class AlbumStatus {
  const AlbumStatus({this.items = const {}, this.blocked});

  final Map<String, AlbumItem> items;

  final AlbumFailure? blocked;

  int get pendingCount => items.values.where((item) => item.isPending).length;

  Iterable<AlbumItem> get stuck => items.values
      .where((item) => item.isPending && item.state != AlbumItemState.held);
}

class AlbumQueue {
  AlbumQueue({
    AlbumSaver? saver,
    Future<Directory> Function()? root,
    Future<int?> Function()? freeBytes,
    AppDatabase? database,
  })  : _saver = saver ?? const GalAlbumSaver(),
        _root = root ?? _supportMedia,
        _freeBytes = freeBytes ?? SystemChannel.freeBytes,
        _database = database;

  static const pictureFreeBytes = 100 * 1024 * 1024;

  static AlbumQueue? _shared;
  static AlbumQueue get shared => _shared ??= AlbumQueue();

  @visibleForTesting
  static set shared(AlbumQueue? queue) => _shared = queue;

  static Future<Directory> _supportMedia() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/media');

  final AlbumSaver _saver;
  final Future<Directory> Function() _root;
  final Future<int?> Function() _freeBytes;
  final AppDatabase? _database;
  AppDatabase get _db => _database ?? AppDatabase.shared;

  final _status = ValueNotifier(const AlbumStatus());

  ValueListenable<AlbumStatus> get status => _status;

  Future<void>? _running;
  bool _again = false;
  bool _requested = false;

  final _held = <String>{};

  final _unreconciled = <String>{};
  int _lastStamp = 0;

  static String recordIdOf(String fileName) {
    final cut = fileName.lastIndexOf('_');
    return cut <= 0 ? fileName : fileName.substring(0, cut);
  }

  Future<Directory> _dir(String name) async {
    final dir = Directory('${(await _root()).path}/$name');
    await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> workDirectory() => _dir('work');

  Future<void> start() async {
    final work = await workDirectory();
    await for (final entity in work.list()) {
      try {
        await entity.delete(recursive: true);
        debugLog('ALBUM', '刪掉上次沒做完的檔:${entity.path.split('/').last}');
      } on FileSystemException catch (e) {
        debugLog('ALBUM', '刪不掉上次沒做完的檔:$e');
      }
    }
    final pending = await _dir('pending');
    final names = [
      await for (final entity in pending.list())
        if (entity is File) entity.path.split('/').last,
    ];
    final rows = await _reconcile(names);
    if (rows == null) _unreconciled.addAll(names);
    await _settle(pending, names, rows ?? const {});
    await drain();
  }

  Future<void> _settle(
      Directory pending, List<String> names, Map<String, MediaItemRow> rows) async {
    final finished = [
      for (final name in names)
        if (rows[name] case final row? when row.savedAt != null || row.discardedAt != null) name,
    ];
    for (final name in finished) {
      await _delete(File('${pending.path}/$name'));
    }
    final items = Map.of(_status.value.items);
    for (final name in names) {
      if (finished.contains(name)) {
        items.remove(name);
        continue;
      }
      if (items[name] case final item? when item.state != AlbumItemState.waiting) continue;
      final failure = AlbumFailure.values.asNameMap()[rows[name]?.failure];
      items[name] = failure == null
          ? AlbumItem(fileName: name, state: AlbumItemState.waiting)
          : AlbumItem(fileName: name, state: AlbumItemState.failed, failure: failure);
    }
    _status.value = AlbumStatus(items: items, blocked: _status.value.blocked);
  }

  Future<void> _retryReconcile(Directory pending) async {
    final names = [
      await for (final entity in pending.list())
        if (entity is File) entity.path.split('/').last,
    ];
    final rows = await _reconcile(names);
    if (rows == null) return;
    final retry = names.where(_unreconciled.contains).toList();
    _unreconciled.clear();
    await _settle(pending, retry, rows);
  }

  Future<Map<String, MediaItemRow>?> _reconcile(List<String> onDisk) async {
    try {
      final db = _db;
      final table = db.mediaItems;
      return await db.transaction(() async {
        final rows = await (db.select(table)
              ..where((t) =>
                  t.fileName.isIn(onDisk) | (t.savedAt.isNull() & t.discardedAt.isNull())))
            .get();
        final byName = {for (final row in rows) row.fileName: row};
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final name in onDisk) {
          final row = byName[name];
          if (row == null) {
            await db.into(table).insert(_newRow(name, recordIdOf(name), AlbumKind.picture));
          } else if (row.savedAt == null &&
              row.discardReason == AlbumDiscardReason.missing.name) {
            await _where(db, [name]).write(
                const MediaItemsCompanion(discardedAt: Value(null), discardReason: Value(null)));
            byName.remove(name);
          }
        }
        final missing = [
          for (final row in rows)
            if (!onDisk.contains(row.fileName)) row.fileName,
        ];
        if (missing.isNotEmpty) {
          debugLog('ALBUM', '待存區找不到 ${missing.length} 個檔:${missing.join(', ')}');
          await _where(db, missing).write(MediaItemsCompanion(
              discardedAt: Value(now), discardReason: Value(AlbumDiscardReason.missing.name)));
        }
        return {
          for (final name in onDisk)
            if (byName[name] case final row?) name: row,
        };
      });
    } catch (e) {
      debugLog('ALBUM', '待存區和資料庫對不起來,開 App 時就在待存區的檔先不動:$e');
      return null;
    }
  }

  Future<Map<String, AlbumItem>> stored(Iterable<String> fileNames) async {
    final names = fileNames.toSet();
    if (names.isEmpty) return const {};
    try {
      final db = _db;
      final rows = await (db.select(db.mediaItems)..where((t) => t.fileName.isIn(names))).get();
      return {for (final row in rows) row.fileName: _itemOf(row)};
    } catch (e) {
      debugLog('ALBUM', '資料庫讀不出存相簿的狀態:$e');
      return const {};
    }
  }

  static AlbumItem _itemOf(MediaItemRow row) {
    final failure = AlbumFailure.values.asNameMap()[row.failure];
    if (row.discardedAt != null) {
      return AlbumItem(
        fileName: row.fileName,
        state: AlbumItemState.discarded,
        failure: failure,
        discardReason: AlbumDiscardReason.values.asNameMap()[row.discardReason] ??
            AlbumDiscardReason.missing,
      );
    }
    if (row.savedAt != null) {
      return AlbumItem(fileName: row.fileName, state: AlbumItemState.saved);
    }
    return failure == null
        ? AlbumItem(fileName: row.fileName, state: AlbumItemState.waiting)
        : AlbumItem(fileName: row.fileName, state: AlbumItemState.failed, failure: failure);
  }

  static MediaItemsCompanion _newRow(String name, String recordId, AlbumKind kind) =>
      MediaItemsCompanion.insert(
        fileName: name,
        recordId: Value(recordId),
        kind: kind.name,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );

  static UpdateStatement<$MediaItemsTable, MediaItemRow> _where(
          AppDatabase db, List<String> names) =>
      db.update(db.mediaItems)..where((t) => t.fileName.isIn(names));

  Future<bool> _note(List<String> names, MediaItemsCompanion change) async {
    if (names.isEmpty) return true;
    try {
      final db = _db;
      await db.transaction(() async {
        final updated = await _where(db, names).write(change);
        if (updated >= names.length) return;
        final have = {
          for (final row in await (db.select(db.mediaItems)..where((t) => t.fileName.isIn(names))).get())
            row.fileName,
        };
        for (final name in names.where((name) => !have.contains(name))) {
          await db.into(db.mediaItems).insert(RawValuesInsertable<MediaItemRow>({
                ..._newRow(name, recordIdOf(name), AlbumKind.picture).toColumns(false),
                ...change.toColumns(false),
              }));
        }
      });
      return true;
    } catch (e) {
      debugLog('ALBUM', '${names.join(', ')} 的狀態沒記進資料庫:$e');
      return false;
    }
  }

  Future<String> addFile(File file,
      {required String recordId, AlbumKind? kind, bool hold = false}) async {
    final name = _nameFor(recordId, file.path.split('.').last);
    final target = '${(await _dir('pending')).path}/$name';
    try {
      await file.rename(target);
    } on FileSystemException {
      final copy = await file.copy('${(await workDirectory()).path}/$name');
      final handle = await copy.open(mode: FileMode.append);
      await handle.flush();
      await handle.close();
      await copy.rename(target);
      await file.delete();
    }
    try {
      await _db
          .into(_db.mediaItems)
          .insertOnConflictUpdate(_newRow(name, recordId, kind ?? AlbumKind.picture));
    } catch (e) {
      debugLog('ALBUM', '$name 沒記進資料庫:$e');
    }
    if (hold) {
      _held.add(name);
      _set(name, AlbumItemState.held);
      return name;
    }
    _set(name, AlbumItemState.waiting);
    _again = true;
    unawaited(drain());
    return name;
  }

  void release(String fileName) {
    if (!_held.remove(fileName)) return;
    _set(fileName, AlbumItemState.waiting);
    _again = true;
    unawaited(drain());
  }

  Future<bool> replaceHeld(String fileName, Uint8List bytes) async {
    if (!_held.contains(fileName)) return false;
    final work = File('${(await workDirectory()).path}/$fileName');
    await work.writeAsBytes(bytes, flush: true);
    await work.rename('${(await _dir('pending')).path}/$fileName');
    return true;
  }

  Future<String> addBytes(Uint8List bytes,
      {required String recordId,
      required String extension,
      AlbumKind? kind,
      bool hold = false}) async {
    final name = _nameFor(recordId, extension);
    final work = File('${(await workDirectory()).path}/$name');
    await work.writeAsBytes(bytes, flush: true);
    return addFile(work, recordId: recordId, kind: kind, hold: hold);
  }

  String _nameFor(String recordId, String extension) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastStamp = now > _lastStamp ? now : _lastStamp + 1;
    return '${recordId}_$_lastStamp.$extension';
  }

  Future<AlbumFailure?> canProduce({int needBytes = pictureFreeBytes}) async {
    if (!await _ensureAccess()) return AlbumFailure.noAccess;
    await drain();
    final status = _status.value;
    if (status.stuck.any((item) => !_unreconciled.contains(item.fileName))) {
      return status.blocked ?? AlbumFailure.unexpected;
    }
    if (await lowOnSpace(needBytes: needBytes)) return AlbumFailure.noSpace;
    return null;
  }

  Future<bool> lowOnSpace({int needBytes = pictureFreeBytes}) async {
    final free = await _freeBytes();
    if (free == null || free >= needBytes) return false;
    debugLog('ALBUM', '剩餘空間 ${free >> 20} MB,不到 ${needBytes >> 20} MB');
    return true;
  }

  Future<AlbumDiscardResult> discard(String fileName) async {
    if (_status.value.items[fileName]?.state == AlbumItemState.saving) {
      return AlbumDiscardResult.saving;
    }
    _set(fileName, AlbumItemState.discarded, reason: AlbumDiscardReason.family);
    if (!await _note([fileName], _discardedNow(AlbumDiscardReason.family))) {
      debugLog('ALBUM', '家人刪掉的 $fileName 沒記進資料庫,檔照刪');
    }
    final file = File('${(await _dir('pending')).path}/$fileName');
    try {
      if (await file.exists()) await file.delete();
      debugLog('ALBUM', '家人刪掉沒存進去的:$fileName');
    } on FileSystemException catch (e) {
      debugLog('ALBUM', '刪不掉 $fileName:$e');
    }
    return AlbumDiscardResult.discarded;
  }

  Future<void> drain() => _running ??= _loop();

  Future<void> _loop() async {
    try {
      do {
        _again = false;
        await _drainOnce();
      } while (_again);
    } finally {
      _running = null;
    }
  }

  Future<void> _drainOnce() async {
    final pending = await _dir('pending');
    if (_unreconciled.isNotEmpty) await _retryReconcile(pending);
    final all = [
      await for (final entity in pending.list())
        if (entity is File) entity,
    ];
    final onDisk = {for (final file in all) file.path.split('/').last};
    final files = [
      for (final file in all)
        if (!_skip(file.path.split('/').last)) file,
    ]..sort((a, b) => a.path.compareTo(b.path));
    _status.value = AlbumStatus(items: {
      for (final MapEntry(:key, :value) in _status.value.items.entries)
        if (!value.isPending || onDisk.contains(key)) key: value,
    });
    if (files.isEmpty) return;

    if (!await _ensureAccess()) {
      await _block(AlbumFailure.noAccess, files);
      return;
    }
    for (final file in files) {
      final name = file.path.split('/').last;
      if (!await file.exists()) continue;
      if (_skip(name)) continue;
      _set(name, AlbumItemState.saving);
      try {
        await _saver.saveImage(file.path);
      } on AlbumSaveException catch (e) {
        debugLog('ALBUM', '$name 存不進相簿:$e');
        switch (e.failure) {
          case AlbumFailure.noAccess || AlbumFailure.noSpace:
            await _block(e.failure, files);
            return;
          case AlbumFailure.unsupported:
            await _discardUnsupported(file, e.failure);
          case AlbumFailure.unexpected:
            await _failed(name, e.failure);
        }
        continue;
      } catch (e) {
        debugLog('ALBUM', '$name 存不進相簿:$e');
        await _failed(name, AlbumFailure.unexpected);
        continue;
      }
      final noted = await _note([name], MediaItemsCompanion(
          savedAt: Value(DateTime.now().millisecondsSinceEpoch), failure: const Value(null)));
      if (noted) {
        await _delete(file);
      } else {
        debugLog('ALBUM', '$name 已存到相簿但沒記進資料庫,檔先留著');
      }
      _set(name, AlbumItemState.saved);
      debugLog('ALBUM', '已存到相簿:$name');
    }
  }

  bool _skip(String name) =>
      _held.contains(name) ||
      _unreconciled.contains(name) ||
      _status.value.items[name]?.isPending == false;

  Future<bool> _ensureAccess() async {
    if (await _saver.hasAccess()) return true;
    if (_requested) return false;
    _requested = true;
    return _saver.requestAccess();
  }

  Future<void> _block(AlbumFailure failure, List<File> files) async {
    final items = Map.of(_status.value.items);
    final names = <String>[];
    for (final file in files) {
      final name = file.path.split('/').last;
      final item = items[name];
      if (item != null && !item.isPending) continue;
      names.add(name);
      items[name] = AlbumItem(
          fileName: name, state: AlbumItemState.failed, failure: failure);
    }
    _status.value = AlbumStatus(items: items, blocked: failure);
    await _note(names, MediaItemsCompanion(failure: Value(failure.name)));
  }

  Future<void> _discardUnsupported(File file, AlbumFailure failure) async {
    final name = file.path.split('/').last;
    if (!await _note([name], _discardedNow(AlbumDiscardReason.unsupported, failure))) {
      debugLog('ALBUM', '$name 相簿不收的沒記進資料庫,檔照刪');
    }
    await _delete(file);
    _set(name, AlbumItemState.discarded,
        failure: failure, reason: AlbumDiscardReason.unsupported);
  }

  Future<void> _failed(String name, AlbumFailure failure) async {
    _set(name, AlbumItemState.failed, failure: failure);
    await _note([name], MediaItemsCompanion(failure: Value(failure.name)));
  }

  static MediaItemsCompanion _discardedNow(AlbumDiscardReason reason, [AlbumFailure? failure]) =>
      MediaItemsCompanion(
        discardedAt: Value(DateTime.now().millisecondsSinceEpoch),
        discardReason: Value(reason.name),
        failure: failure == null ? const Value.absent() : Value(failure.name),
      );

  void _set(String name, AlbumItemState state,
      {AlbumFailure? failure, AlbumDiscardReason? reason}) {
    _status.value = AlbumStatus(
      items: {
        ..._status.value.items,
        name: AlbumItem(fileName: name, state: state, failure: failure, discardReason: reason),
      },
      blocked: _status.value.blocked,
    );
  }

  Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on FileSystemException catch (e) {
      debugLog('ALBUM', '存好了但刪不掉 ${file.path}:$e');
    }
  }
}
