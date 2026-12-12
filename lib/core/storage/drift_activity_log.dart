import 'dart:convert';

import 'package:drift/drift.dart';

import '../debug_log.dart';
import '../history/activity_log.dart';
import '../history/activity_record.dart';
import 'app_database.dart';

class DriftActivityLog implements ActivityLog {
  DriftActivityLog({AppDatabase? database}) : _database = database;

  final AppDatabase? _database;
  AppDatabase get _db => _database ?? AppDatabase.shared;

  final _pending = <ActivityRecord>[];

  @override
  Future<bool> add(ActivityRecord record) => _write(record);

  Future<bool> _write(ActivityRecord record) async {
    final queue = [..._pending, record];
    _pending.clear();
    try {
      await _db.transaction(() async {
        for (final item in queue) {
          await _apply(item);
        }
      });
      return true;
    } catch (e) {
      debugLog('HISTORY', '紀錄寫不進去,先排著下次補寫:$e');
      _pending.insertAll(0, queue);
      return false;
    }
  }

  Future<void> _apply(ActivityRecord record) =>
      _db.into(_db.activityRecords).insert(rowOf(record), mode: InsertMode.insertOrIgnore);

  @override
  Future<List<ActivityRecord>> between(DateTime firstDay, DateTime lastDay) async {
    final from = dayOf(firstDay), to = dayOf(lastDay);
    final records = <String, ActivityRecord>{};
    try {
      final table = _db.activityRecords;
      final rows = await (_db.select(table)
            ..where((t) => t.localDay.isBetweenValues(dayKey(from), dayKey(to))))
          .get();
      for (final row in rows) {
        if (recordOf(row) case final record?) records[record.id] = record;
      }
    } catch (e) {
      debugLog('HISTORY', '紀錄讀不出來:$e');
    }
    for (final record in _pending) {
      if (record.day.isBefore(from) || record.day.isAfter(to)) continue;
      records.putIfAbsent(record.id, () => record);
    }
    return records.values.toList()..sort((a, b) => a.startedAt.compareTo(b.startedAt));
  }

  @override
  Future<List<DateTime>> monthsWithRecords() async {
    final months = <DateTime>{};
    try {
      final rows = await _db
          .customSelect(
            'SELECT DISTINCT substr(local_day, 1, 7) AS month FROM activity_records',
            readsFrom: {_db.activityRecords},
          )
          .get();
      for (final row in rows) {
        final parts = row.read<String>('month').split('-');
        months.add(DateTime.utc(int.parse(parts[0]), int.parse(parts[1])));
      }
    } catch (e) {
      debugLog('HISTORY', '有紀錄的月份讀不出來:$e');
    }
    for (final record in _pending) {
      months.add(DateTime.utc(record.day.year, record.day.month));
    }
    return months.toList()..sort();
  }

  static String dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  static ActivityRecordsCompanion rowOf(ActivityRecord record) =>
      ActivityRecordsCompanion.insert(
        id: record.id,
        type: record.type.name,
        startedAt: record.startedAt.toUtc().microsecondsSinceEpoch,
        utcOffsetMin: record.utcOffset.inMinutes,
        localDay: dayKey(record.day),
        durationSec: Value(record.duration.inSeconds),
        finished: record.finished,
        done: record.done,
        total: record.total,
        details: jsonEncode(record.details),
      );

  static ActivityRecord? recordOf(ActivityRecordRow row) {
    final type = ActivityType.fromName(row.type);
    if (type == null) return null;
    Map<String, Object?> details = const {};
    try {
      if (jsonDecode(row.details) case final Map<String, Object?> map) details = map;
    } on FormatException catch (e) {
      debugLog('HISTORY', '${row.id} 的細節讀不出來,略過細節:$e');
    }
    return ActivityRecord(
      id: row.id,
      type: type,
      startedAt: DateTime.fromMicrosecondsSinceEpoch(row.startedAt, isUtc: true),
      utcOffset: Duration(minutes: row.utcOffsetMin),
      duration: Duration(seconds: row.durationSec ?? 0),
      finished: row.finished,
      done: row.done,
      total: row.total,
      details: details,
    );
  }
}
