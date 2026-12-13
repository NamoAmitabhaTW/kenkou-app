import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/features/records/data/records_repository.dart';

import 'support/memory_activity_log.dart';

void main() {
  late MemoryActivityLog log;
  late RecordsRepository repository;

  setUp(() {
    log = MemoryActivityLog();
    repository = RecordsRepository(log: log);
  });

  Future<void> activity(ActivityType type, DateTime start) async {
    final record = ActivityRecord.started(
      type: type,
      startedAt: start,
      endedAt: start.add(const Duration(minutes: 5)),
      finished: true,
      done: 3,
      total: 5,
    );
    await log.add(record);
  }

  test('一段日子的紀錄,舊的在前', () async {
    await activity(ActivityType.quiz, DateTime(2026, 10, 22, 15, 5));
    await activity(ActivityType.kenkou, DateTime(2026, 10, 22, 9, 0));
    await activity(ActivityType.kenkou, DateTime(2026, 10, 30, 9, 0));

    final entries = await repository.between(DateTime.utc(2026, 10, 20), DateTime.utc(2026, 10, 26));
    expect(entries.map((e) => e.record.type), [ActivityType.kenkou, ActivityType.quiz]);
  });

  test('有紀錄的月份', () async {
    await activity(ActivityType.kenkou, DateTime(2026, 9, 30, 9, 0));
    await activity(ActivityType.kenkou, DateTime(2026, 10, 2, 9, 0));
    expect(await repository.months(), [DateTime.utc(2026, 9), DateTime.utc(2026, 10)]);
  });
}
