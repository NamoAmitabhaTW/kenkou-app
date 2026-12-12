import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/core/storage/app_database.dart';
import 'package:futuremode2026/core/storage/drift_activity_log.dart';

void main() {
  late AppDatabase db;
  late DriftActivityLog log;

  setUp(() {
    db = AppDatabase.memory();
    log = DriftActivityLog(database: db);
  });

  tearDown(() => db.close());

  ActivityRecord record(String local,
      {ActivityType type = ActivityType.kenkou,
      int done = 24,
      Map<String, Object?> details = const {}}) {
    final utc = DateTime.parse('${local}Z').subtract(const Duration(hours: 8));
    return ActivityRecord(
      id: ActivityRecord.idFor(type, utc),
      type: type,
      startedAt: utc,
      utcOffset: const Duration(hours: 8),
      duration: const Duration(minutes: 9, seconds: 40),
      finished: done == 24,
      done: done,
      total: 24,
      details: details,
    );
  }

  Future<List<ActivityRecord>> october([DriftActivityLog? from]) =>
      (from ?? log).between(DateTime.utc(2026, 10, 1), DateTime.utc(2026, 10, 31));

  test('寫進去讀得回來,每個欄位都在(開始時間到微秒)', () async {
    final started = DateTime.utc(2026, 10, 22, 7, 20, 0, 123, 456);
    final activityRecord = ActivityRecord(
      id: ActivityRecord.idFor(ActivityType.kenkou, started),
      type: ActivityType.kenkou,
      startedAt: started,
      utcOffset: const Duration(hours: 8),
      duration: const Duration(minutes: 9, seconds: 40),
      finished: true,
      done: 24,
      total: 24,
      details: const {
        'stages': [4, 8, 3, 5, 4],
        'skipped': 0,
      },
    );

    expect(await log.add(activityRecord), isTrue);

    final loaded = await DriftActivityLog(database: db)
        .between(DateTime.utc(2026, 10, 22), DateTime.utc(2026, 10, 22));
    expect(loaded, [activityRecord]);
    expect(loaded.single.startedAt, started);
    expect(loaded.single.details['stages'], [4, 8, 3, 5, 4]);
  });

  test('照當地的日期算:台灣 10/31 晚上的一筆在 10 月(UTC 還是 10/31),00:30 的在 11 月', () async {
    final late = record('2026-10-31 23:30:00');
    final early = record('2026-11-01 00:30:00');
    await log.add(late);
    await log.add(early);

    expect(await october(), [late]);
    expect(await log.between(DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 1)), [early]);
    expect(await log.monthsWithRecords(), [DateTime.utc(2026, 10), DateTime.utc(2026, 11)]);
  });

  test('同一個 id 出現兩次只算第一次(重試時剛好已經寫進去過)', () async {
    final activityRecord = record('2026-10-22 15:20:00');
    await log.add(activityRecord);
    await log.add(record('2026-10-22 15:20:00', done: 3));

    expect(await october(), [activityRecord]);
  });

  test('同時寫 100 筆:一筆都不少', () async {
    final records = [
      for (var i = 0; i < 100; i++)
        record('2026-10-${(i % 28 + 1).toString().padLeft(2, '0')} '
            '09:${(i ~/ 28).toString().padLeft(2, '0')}:00'),
    ];

    await Future.wait([for (final activityRecord in records) log.add(activityRecord)]);

    expect(await october(), hasLength(100));
  });

  test('寫不進去:先排著,讀得到;之後寫得進去時先補寫', () async {
    await db.customStatement('CREATE TEMP TRIGGER full BEFORE INSERT ON activity_records '
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END");
    final first = record('2026-10-20 09:40:00');

    expect(await log.add(first), isFalse);
    expect(await october(), [first], reason: '還沒寫進去,畫面上也要看得到');
    expect(await log.monthsWithRecords(), [DateTime.utc(2026, 10)]);
    expect(await october(DriftActivityLog(database: db)), isEmpty);

    await db.customStatement('DROP TRIGGER full');
    final second = record('2026-10-22 15:20:00');
    expect(await log.add(second), isTrue);

    expect(await october(DriftActivityLog(database: db)), [first, second]);
  });

  test('只讀要的那幾天;沒有任何紀錄時是空的', () async {
    expect(await october(), isEmpty);
    expect(await log.monthsWithRecords(), isEmpty);

    await log.add(record('2026-10-19 09:00:00'));
    await log.add(record('2026-10-22 09:00:00'));
    await log.add(record('2026-10-26 09:00:00'));

    final week = await log.between(DateTime.utc(2026, 10, 19), DateTime.utc(2026, 10, 25));
    expect(week.map((activityRecord) => activityRecord.day), [DateTime.utc(2026, 10, 19), DateTime.utc(2026, 10, 22)]);
  });

  test('看不懂的種類(比較新的版本寫的)跳過,其他照常', () async {
    final good = record('2026-10-22 15:20:00');
    await log.add(good);
    await db.customStatement(
        "INSERT INTO activity_records (id, type, started_at, utc_offset_min, local_day, finished, "
        "done, total, details) VALUES ('x', '不認得的活動', 0, 480, '2026-10-22', 1, 0, 0, '{}')");

    expect(await october(), [good]);
  });
}
