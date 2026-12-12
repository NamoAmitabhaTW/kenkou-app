import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/debug_log.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/storage/safe_file.dart';
import '../domain/treasure_bank.dart';

class TreasureBankStore {
  TreasureBankStore({Future<Directory> Function()? support, AppDatabase? database})
      : _support = support ?? getApplicationSupportDirectory,
        _database = database;

  final Future<Directory> Function() _support;
  final AppDatabase? _database;
  AppDatabase get _db => _database ?? AppDatabase.shared;

  Future<Directory> directory() async {
    final support = await _support();
    final treasureDirectory = Directory('${support.path}/ai/treasures');
    if (!await treasureDirectory.exists()) await treasureDirectory.create(recursive: true);
    return treasureDirectory;
  }

  Future<File?> photo(SavedTreasure treasure) async {
    final name = treasure.photoFile;
    if (name == null) return null;
    final file = File('${(await directory()).path}/$name');
    return await file.exists() ? file : null;
  }

  Future<TreasureBank> load() async {
    try {
      return await _read();
    } catch (error) {
      debugLog('STORE', '寶物題庫讀不出來,當作空的:$error');
      return const TreasureBank.empty();
    }
  }

  Future<TreasureBank> _read() async {
    final rows = await (_db.select(_db.treasures)
          ..orderBy([(table) => OrderingTerm(expression: table.position)]))
        .get();
    return TreasureBank.fromJson({
      'schemaVersion': kTreasureBankSchemaVersion,
      'items': [
        for (final row in rows) _decode(row.json),
      ],
    });
  }

  static Object? _decode(String json) {
    try {
      return jsonDecode(json);
    } on FormatException {
      return null;
    }
  }

  Future<TreasureBank> _mutate(TreasureBank Function(TreasureBank bank) change) =>
      _db.transaction(() async {
        final bank = change(await _read());
        await _db.delete(_db.treasures).go();
        await _db.batch((batch) => batch.insertAll(
              _db.treasures,
              [
                for (final (i, item) in bank.items.indexed)
                  TreasuresCompanion.insert(
                    id: item.id,
                    position: i,
                    json: jsonEncode(item.toJson()),
                  ),
              ],
              mode: InsertMode.insertOrReplace,
            ));
        return bank;
      });

  Future<TreasureBank> save(
    SavedTreasure treasure, {
    Uint8List? photo,
    bool removePhoto = false,
  }) async {
    final treasureDirectory = await directory();
    var saved = treasure;
    if (photo != null) {
      final name = '${treasure.id}.jpg';
      await SafeFile('${treasureDirectory.path}/$name').writeBytes(photo);
      saved = saved.copyWith(photoFile: name);
    } else if (removePhoto) {
      saved = saved.copyWith(clearPhoto: true);
    }
    final bank = await _mutate((bank) => bank.put(saved));
    if (removePhoto && photo == null) await _deletePhoto(treasure);
    return bank;
  }

  Future<TreasureBank> delete(SavedTreasure treasure) async {
    final bank = await _mutate((bank) => bank.remove(treasure.id));
    await _deletePhoto(treasure);
    return bank;
  }

  Future<TreasureBank> markUsed(Iterable<String> ids) =>
      _mutate((bank) => bank.markUsed(ids));

  Future<void> _deletePhoto(SavedTreasure treasure) async {
    final file = await photo(treasure);
    if (file != null) await file.delete();
  }
}
