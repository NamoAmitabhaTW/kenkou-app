import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/storage/app_database.dart';
import 'package:futuremode2026/core/ui/permission_guide.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  setUp(() {
    AppDatabase.shared = db = AppDatabase.memory();
    debugMicPermissionGuideOverride = () async => false;
  });
  tearDown(() async {
    debugMicPermissionGuideOverride = null;
    AppDatabase.shared = null;
    await db.close();
  });
  await testMain();
}
