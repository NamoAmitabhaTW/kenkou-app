import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/storage/app_database.dart';

import 'generated/schema.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  test('最新的結構快照就是現在的 schemaVersion', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    expect(GeneratedHelper.versions.last, db.schemaVersion,
        reason: '升了 schemaVersion 要跑 dart run drift_dev make-migrations');
  });

  test('現在的資料表跟最新一版的結構快照一樣', () async {
    final latest = GeneratedHelper.versions.last;
    final schema = await verifier.schemaAt(latest);
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, latest);
    await db.close();
  });

  group('從舊版升上來(結構)', () {
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      for (final toVersion in versions.skip(i + 1)) {
        test('第 $fromVersion 版 → 第 $toVersion 版', () async {
          final schema = await verifier.schemaAt(fromVersion);
          final db = AppDatabase(schema.newConnection());
          await verifier.migrateAndValidate(db, toVersion);
          await db.close();
        });
      }
    }
  });
}
