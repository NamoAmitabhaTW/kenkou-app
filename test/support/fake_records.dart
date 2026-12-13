import 'package:futuremode2026/core/history/activity_details.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/features/records/data/records_repository.dart';

class FakeRecords implements RecordsRepository {
  FakeRecords(this.entries);

  final List<RecordEntry> entries;

  @override
  Future<List<RecordEntry>> between(DateTime firstDay, DateTime lastDay) async => [
    for (final e in entries)
      if (!e.record.day.isBefore(firstDay) && !e.record.day.isAfter(lastDay)) e,
  ]..sort((a, b) => a.record.startedAt.compareTo(b.record.startedAt));

  @override
  Future<List<DateTime>> months() async =>
      {for (final e in entries) DateTime.utc(e.record.day.year, e.record.day.month)}.toList()
        ..sort();
}

RecordEntry recordEntry(
  ActivityType type,
  DateTime start, {
  int minutes = 5,
  int done = 0,
  int total = 0,
  Map<String, Object?> details = const {},
}) {
  final record = ActivityRecord.started(
    type: type,
    startedAt: start,
    endedAt: start.add(Duration(minutes: minutes)),
    finished: total == 0 || done >= total,
    done: done,
    total: total,
    details: details,
  );
  return RecordEntry(record);
}

FakeRecords sampleRecords() => FakeRecords(
  [
    recordEntry(ActivityType.kenkou, DateTime(2026, 9, 30, 9, 0), done: 24, total: 24),
    recordEntry(
      ActivityType.rhythm,
      DateTime(2026, 10, 19, 10, 12),
      done: 7,
      total: 20,
      details: {'title': '動一動①'},
    ),
    recordEntry(
      ActivityType.kenkou,
      DateTime(2026, 10, 20, 9, 40),
      minutes: 9,
      done: 22,
      total: 24,
      details: {
        'skipped': 2,
        'stages': [
          const StageResult('嘴唇臉頰', 4, 4).toJson(),
          const StageResult('發音', 6, 8).toJson(),
        ],
      },
    ),
    recordEntry(ActivityType.pacman, DateTime(2026, 10, 20, 9, 55), done: 130, details: {'coins': 13}),
    recordEntry(ActivityType.warmup, DateTime(2026, 10, 22, 15, 1), done: 6, total: 8),
    recordEntry(
      ActivityType.quiz,
      DateTime(2026, 10, 22, 15, 5),
      minutes: 2,
      done: 4,
      total: 5,
    ),
    recordEntry(
      ActivityType.kenkou,
      DateTime(2026, 10, 22, 15, 20),
      minutes: 9,
      done: 24,
      total: 24,
      details: {
        'stages': [
          for (final name in ['嘴唇臉頰', '發音', '按摩', '吞嚥', '舌頭']) StageResult(name, 4, 4).toJson(),
        ],
      },
    ),
  ],
);
