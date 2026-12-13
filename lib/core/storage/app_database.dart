import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../debug_log.dart';
import 'database_files.dart';

part 'app_database.g.dart';

@DataClassName('ActivityRecordRow')
@TableIndex.sql(
    'CREATE INDEX IF NOT EXISTS activity_records_local_day ON activity_records (local_day)')
class ActivityRecords extends Table {
  TextColumn get id => text()();
  TextColumn get type => text()();

  IntColumn get startedAt => integer()();
  IntColumn get utcOffsetMin => integer()();

  TextColumn get localDay => text()();
  IntColumn get durationSec => integer().nullable()();
  BoolColumn get finished => boolean()();
  IntColumn get done => integer()();
  IntColumn get total => integer()();

  TextColumn get details => text()();
  TextColumn get videoFile => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('MediaItemRow')
@TableIndex.sql('CREATE INDEX IF NOT EXISTS media_items_record_id ON media_items (record_id)')
class MediaItems extends Table {
  TextColumn get fileName => text()();
  TextColumn get recordId => text().nullable()();

  TextColumn get kind => text()();

  IntColumn get createdAt => integer()();
  IntColumn get savedAt => integer().nullable()();

  TextColumn get failure => text().nullable()();
  IntColumn get discardedAt => integer().nullable()();

  TextColumn get discardReason => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {fileName};
}

@DataClassName('QuizQuestionRow')
class QuizQuestions extends Table {
  TextColumn get id => text()();

  IntColumn get position => integer()();
  TextColumn get json => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TreasureRow')
class Treasures extends Table {
  TextColumn get id => text()();
  IntColumn get position => integer()();
  TextColumn get json => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('KvRow')
class Kv extends Table {
  TextColumn get key => text()();
  TextColumn get json => text()();

  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

abstract final class KvKeys {
  static const quiz = 'quiz';

  static const quizCloud = 'quiz.cloud';

  static const quizCloudAsked = 'quiz.cloudAsked';

  static String settings(String name) => 'settings.$name';
}

@DriftDatabase(tables: [ActivityRecords, MediaItems, QuizQuestions, Treasures, Kv])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  AppDatabase.memory() : super(NativeDatabase.memory());

  static AppDatabase? _shared;

  static AppDatabase get shared => _shared ??= AppDatabase(_openFile());

  @visibleForTesting
  static set shared(AppDatabase? db) => _shared = db;

  static QueryExecutor _openFile() => driftDatabase(
        name: 'kenkou',
        native: DriftNativeOptions(databasePath: _prepareFile),
      );

  static Future<String> _prepareFile() async {
    final directory = (await getApplicationSupportDirectory()).path;
    try {
      final check = await DatabaseFiles.prepareInBackground(directory, DateTime.now());
      if (check == DatabaseCheck.restored || check == DatabaseCheck.reset) {
        debugLog('STORE', '資料庫壞掉了(改名留著):${check.name}');
      }
    } catch (e) {
      debugLog('STORE', '開資料庫前的檢查沒做完:$e');
    }
    return DatabaseFiles(directory).path;
  }

  @override
  int get schemaVersion => 1;

  Future<Object?> readKv(String key) async {
    final row = await (select(kv)..where((t) => t.key.equals(key))).getSingleOrNull();
    return row == null ? null : jsonDecode(row.json);
  }

  Future<void> writeKv(String key, Object? value) => into(kv).insertOnConflictUpdate(
        KvCompanion.insert(
          key: key,
          json: jsonEncode(value),
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
}
