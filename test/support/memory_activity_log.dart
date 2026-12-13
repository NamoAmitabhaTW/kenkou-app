import 'package:futuremode2026/core/history/activity_log.dart';
import 'package:futuremode2026/core/history/activity_record.dart';

class MemoryActivityLog implements ActivityLog {
  final records = <ActivityRecord>[];

  @override
  Future<bool> add(ActivityRecord record) async {
    records.add(record);
    return true;
  }

  @override
  Future<List<ActivityRecord>> between(DateTime firstDay, DateTime lastDay) async => [
        for (final record in records)
          if (!record.day.isBefore(dayOf(firstDay)) && !record.day.isAfter(dayOf(lastDay)))
            record,
      ]..sort((a, b) => a.startedAt.compareTo(b.startedAt));

  @override
  Future<List<DateTime>> monthsWithRecords() async =>
      {for (final record in records) DateTime.utc(record.day.year, record.day.month)}.toList()..sort();
}
