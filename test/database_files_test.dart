import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/core/storage/app_database.dart';
import 'package:futuremode2026/core/storage/database_files.dart';
import 'package:futuremode2026/core/storage/drift_activity_log.dart';
import 'package:sqlite3/sqlite3.dart';

import 'support/taipei_record.dart';

void main() {
  late Directory dir;
  late DatabaseFiles files;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('database_files_test');
    files = DatabaseFiles(dir.path);
  });

  tearDown(() => dir.delete(recursive: true));

  final first = taipeiRecord('2026-10-20 09:40:00');
  final second = taipeiRecord('2026-10-22 15:20:00');

  Future<T> withDatabase<T>(Future<T> Function(DriftActivityLog log) action) async {
    final db = AppDatabase(NativeDatabase(File(files.path)));
    try {
      return await action(DriftActivityLog(database: db));
    } finally {
      await db.close();
    }
  }

  Future<List<ActivityRecord>> october() => withDatabase(
      (log) => log.between(DateTime.utc(2026, 10, 1), DateTime.utc(2026, 10, 31)));

  List<String> names() => [for (final file in files.snapshotFiles()) file.uri.pathSegments.last];

  File snapshotNamed(String day) => File('${files.snapshots.path}/kenkou-$day.sqlite');

  List<String> corrupt() => [
        for (final file in dir.listSync())
          if (file.path.contains('.corrupt-')) file.uri.pathSegments.last,
      ];

  test('第一次開(還沒有檔):不檢查、不留快照', () {
    expect(files.prepare(DateTime(2026, 10, 24)), DatabaseCheck.missing);
    expect(files.snapshotFiles(), isEmpty);
  });

  test('每天第一次開留一份快照(內容一致),同一天不再留;留最近 3 份', () async {
    await withDatabase((log) => log.add(first));

    expect(files.prepare(DateTime(2026, 10, 20, 8)), DatabaseCheck.ok);
    expect(files.prepare(DateTime(2026, 10, 20, 21)), DatabaseCheck.ok);
    expect(names(), ['kenkou-20261020.sqlite']);
    expect(DatabaseFiles.healthy(files.snapshotFiles().single.path), isTrue);

    for (final day in [21, 22, 23, 24]) {
      files.prepare(DateTime(2026, 10, day));
    }
    expect(names(), ['kenkou-20261022.sqlite', 'kenkou-20261023.sqlite', 'kenkou-20261024.sqlite']);
  });

  test('壞掉的檔:改名留著,從最新的快照救回', () async {
    await withDatabase((log) => log.add(first));
    files.prepare(DateTime(2026, 10, 20));
    await withDatabase((log) => log.add(second));
    File(files.path).writeAsStringSync('這不是資料庫,寫到一半壞掉了');
    File('${files.path}-journal').writeAsStringSync('舊的 journal');

    expect(files.prepare(DateTime(2026, 10, 21)), DatabaseCheck.restored);

    expect(corrupt(), contains(startsWith('kenkou.sqlite.corrupt-')), reason: '壞檔改名留著,不刪');
    expect(File('${files.path}-journal').existsSync(), isFalse,
        reason: '舊的 journal 不能留著套到補回來的檔上');
    expect(await october(), [first], reason: '快照之後寫的那一筆救不回來');
    expect(await withDatabase((log) => log.add(second)), isTrue, reason: '救回來之後照常寫');
  });

  test('最新的快照也壞了:用再前一份', () async {
    await withDatabase((log) => log.add(first));
    files.prepare(DateTime(2026, 10, 20));
    await withDatabase((log) => log.add(second));
    files.prepare(DateTime(2026, 10, 21));
    File(files.snapshotFiles().last.path).writeAsStringSync('壞掉的快照');
    File(files.path).writeAsStringSync('壞掉');

    expect(files.prepare(DateTime(2026, 10, 22)), DatabaseCheck.restored);
    expect(await october(), [first]);
  });

  test('壞掉、沒有快照:改名留著,開一個新的空資料庫', () async {
    File(files.path).writeAsStringSync('壞掉');

    expect(files.prepare(DateTime(2026, 10, 24)), DatabaseCheck.reset);

    expect(corrupt(), hasLength(1));
    expect(File(files.path).existsSync(), isFalse);
    expect(await october(), isEmpty);
    expect(await withDatabase((log) => log.add(first)), isTrue);
  });

  test('壞檔、快照複製失敗:主檔還在、沒被改名,下次能救回', () async {
    await withDatabase((log) => log.add(first));
    files.prepare(DateTime(2026, 10, 20));
    File(files.path).writeAsStringSync('壞掉');
    Directory('${files.path}.tmp').createSync();

    expect(() => files.prepare(DateTime(2026, 10, 21)), throwsA(isA<FileSystemException>()));
    expect(File(files.path).readAsStringSync(), '壞掉');
    expect(corrupt(), isEmpty);

    Directory('${files.path}.tmp').deleteSync();
    expect(files.prepare(DateTime(2026, 10, 21)), DatabaseCheck.restored);
    expect(await october(), [first]);
  });

  test('主檔不見、有可用的快照:從快照救回', () async {
    await withDatabase((log) => log.add(first));
    files.prepare(DateTime(2026, 10, 20));
    File(files.path).deleteSync();

    expect(files.prepare(DateTime(2026, 10, 21)), DatabaseCheck.restored);
    expect(corrupt(), isEmpty);
    expect(await october(), [first]);
  });

  test('快照是空檔、或沒有活動紀錄表:救回用再前一份能用的', () async {
    await withDatabase((log) => log.add(first));
    files.prepare(DateTime(2026, 10, 20));
    snapshotNamed('20261021').createSync();
    sqlite3.open(snapshotNamed('20261022').path)
      ..execute('CREATE TABLE other (x INTEGER)')
      ..dispose();
    File(files.path).writeAsStringSync('壞掉');

    expect(files.prepare(DateTime(2026, 10, 23)), DatabaseCheck.restored);
    expect(await october(), [first]);
  });

  test('主檔是 0 byte、有可用的快照:救回,不留空快照、不輪替掉好的快照', () async {
    await withDatabase((log) => log.add(first));
    for (final day in [20, 21, 22]) {
      files.prepare(DateTime(2026, 10, day));
    }
    File(files.path).writeAsBytesSync([]);

    expect(files.prepare(DateTime(2026, 10, 23)), DatabaseCheck.restored);
    expect(names(), ['kenkou-20261020.sqlite', 'kenkou-20261021.sqlite', 'kenkou-20261022.sqlite']);
    expect(await october(), [first]);
  });

  test('主檔是 0 byte、沒有快照:當成第一次開,不改名、不留快照', () async {
    File(files.path).writeAsBytesSync([]);

    expect(files.prepare(DateTime(2026, 10, 24)), DatabaseCheck.missing);
    expect(files.snapshotFiles(), isEmpty);
    expect(corrupt(), isEmpty);
    expect(await october(), isEmpty);
  });

  test('主檔沒有活動紀錄表(第一次開被關掉):照常開,不留快照、不輪替掉好的快照', () async {
    await withDatabase((log) => log.add(first));
    for (final day in [20, 21, 22]) {
      files.prepare(DateTime(2026, 10, day));
    }
    File(files.path).deleteSync();
    sqlite3.open(files.path)
      ..execute('CREATE TABLE other (x INTEGER)')
      ..dispose();

    expect(files.prepare(DateTime(2026, 10, 23)), DatabaseCheck.ok);
    expect(names(), ['kenkou-20261020.sqlite', 'kenkou-20261021.sqlite', 'kenkou-20261022.sqlite']);
  });

  test('有未來日期的快照(內容較舊):救回用正常日期最新的', () async {
    await withDatabase((log) => log.add(first));
    files.prepare(DateTime(2026, 10, 20));
    files.snapshotFiles().single.copySync(snapshotNamed('20991231').path);
    await withDatabase((log) => log.add(second));
    files.prepare(DateTime(2026, 10, 21));
    File(files.path).writeAsStringSync('壞掉');

    expect(files.prepare(DateTime(2026, 10, 22)), DatabaseCheck.restored);
    expect(await october(), [first, second]);
  });

  test('有未來日期的快照:輪替先刪它', () async {
    await withDatabase((log) => log.add(first));
    files.prepare(DateTime(2026, 10, 20));
    files.snapshotFiles().single.copySync(snapshotNamed('20991231').path);
    files.prepare(DateTime(2026, 10, 21));
    files.prepare(DateTime(2026, 10, 22));

    expect(names(), ['kenkou-20261020.sqlite', 'kenkou-20261021.sqlite', 'kenkou-20261022.sqlite']);
  });

  test('表和索引建好、版本號還是 0(第一次開被關掉):下次照常開', () async {
    await withDatabase((log) => log.add(first));
    sqlite3.open(files.path)
      ..execute('PRAGMA user_version = 0')
      ..dispose();

    expect(await october(), [first]);
    final raw = sqlite3.open(files.path);
    addTearDown(raw.dispose);
    expect(raw.userVersion, greaterThan(0));
  });

  test('背景 isolate 裡做也一樣', () async {
    await withDatabase((log) => log.add(first));
    expect(await DatabaseFiles.prepareInBackground(dir.path, DateTime(2026, 10, 24)),
        DatabaseCheck.ok);
    expect(names(), ['kenkou-20261024.sqlite']);
  });
}
