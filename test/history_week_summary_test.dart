import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/core/history/week_summary.dart';

void main() {
  ActivityRecord at(String local, {ActivityType type = ActivityType.kenkou, int utcOffsetHours = 8}) {
    final wall = DateTime.parse('${local}Z');
    final utc = wall.subtract(Duration(hours: utcOffsetHours));
    return ActivityRecord(
      id: '${type.name}_$local',
      type: type,
      startedAt: utc,
      utcOffset: Duration(hours: utcOffsetHours),
      duration: const Duration(minutes: 5),
      finished: true,
    );
  }

  test('哪一天看的是當時當地的日期,不是 UTC', () {
    expect(at('2026-10-23 07:00:00').day, DateTime.utc(2026, 10, 23));
    expect(at('2026-10-22 23:00:00', utcOffsetHours: -7).day, DateTime.utc(2026, 10, 22));
  });

  test('一週從週一開始', () {
    expect(mondayOf(DateTime.utc(2026, 10, 22)), DateTime.utc(2026, 10, 19));
    expect(mondayOf(DateTime.utc(2026, 10, 19)), DateTime.utc(2026, 10, 19));
    expect(mondayOf(DateTime.utc(2026, 10, 25)), DateTime.utc(2026, 10, 19));
    expect(mondayOf(DateTime.utc(2026, 11, 1)), DateTime.utc(2026, 10, 26));
    expect(mondayOf(DateTime.utc(2027, 1, 2)), DateTime.utc(2026, 12, 28));
  });

  test('一週的整理:同一天做很多次只算一天;各類算次數;別週的不算', () {
    final records = [
      at('2026-10-19 09:00:00'),
      at('2026-10-19 10:00:00', type: ActivityType.quiz),
      at('2026-10-20 09:40:00'),
      at('2026-10-20 09:55:00', type: ActivityType.pacman),
      at('2026-10-22 15:01:00', type: ActivityType.warmup),
      at('2026-10-22 15:20:00'),
      at('2026-10-22 16:00:00', type: ActivityType.aiDraw),
      at('2026-10-22 16:30:00', type: ActivityType.tetris),
      at('2026-10-18 09:00:00'),
      at('2026-10-26 09:00:00'),
    ];

    final week = WeekSummary.of(DateTime.utc(2026, 10, 22), records);

    expect(week.monday, DateTime.utc(2026, 10, 19));
    expect(week.activeDayCount, 3);
    expect(week.isActive(DateTime.utc(2026, 10, 21)), isFalse);
    expect(week.counts, {
      ActivityCategory.kenkou: 3,
      ActivityCategory.warmup: 1,
      ActivityCategory.quiz: 1,
      ActivityCategory.games: 2,
      ActivityCategory.ai: 1,
    });
    expect(week.counts.keys.first, ActivityCategory.kenkou, reason: '照分類的順序');
    expect(week.days, hasLength(7));
  });

  test('依日期分組:新的日子在前,同一天裡新的在前', () {
    final groups = groupByDay([
      at('2026-10-20 09:40:00'),
      at('2026-10-22 15:01:00'),
      at('2026-10-22 15:20:00'),
    ]);
    expect(groups.map((dayGroup) => dayGroup.day), [DateTime.utc(2026, 10, 22), DateTime.utc(2026, 10, 20)]);
    expect(groups.first.records.map((record) => record.id),
        ['kenkou_2026-10-22 15:20:00', 'kenkou_2026-10-22 15:01:00']);
  });

  test('一個月裡有動的日子', () {
    final records = [
      at('2026-10-01 09:00:00'),
      at('2026-10-01 10:00:00'),
      at('2026-10-22 09:00:00'),
      at('2026-11-02 09:00:00'),
    ];
    expect(activeDaysInMonth(DateTime.utc(2026, 10, 15), records), {1, 22});
  });

  test('新的一筆:id 由種類和開始時間決定,時區取開始那一刻', () {
    final start = DateTime(2026, 10, 23, 9, 30);
    final record = ActivityRecord.started(
      type: ActivityType.quiz,
      startedAt: start,
      endedAt: start.add(const Duration(minutes: 3)),
      finished: false,
      done: 2,
      total: 5,
    );
    expect(record.id, 'quiz_${start.microsecondsSinceEpoch}');
    expect(record.startedAt.isUtc, isTrue);
    expect(record.utcOffset, start.timeZoneOffset);
    expect(record.duration, const Duration(minutes: 3));
    expect(record.day, DateTime.utc(2026, 10, 23));
  });
}
