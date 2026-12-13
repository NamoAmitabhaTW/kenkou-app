import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/storage/backup_exclusion.dart';
import 'package:futuremode2026/core/system_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BackupExclusion.apply', () {
    late Directory support;
    late List<String> excluded;

    setUp(() async {
      support = await Directory.systemTemp.createTemp('backup_exclusion_test');
      excluded = [];
    });
    tearDown(() => support.delete(recursive: true));

    Future<Directory> supportDir() async => support;

    test('iOS:資料夾不存在先建,每個都設一次', () async {
      await BackupExclusion.apply(
        support: supportDir,
        isIOS: true,
        exclude: (path) async {
          excluded.add(path);
          return true;
        },
      );

      expect(excluded, [for (final folder in BackupExclusion.supportFolders) '${support.path}/$folder']);
      for (final path in excluded) {
        expect(Directory(path).existsSync(), isTrue);
      }
    });

    test('iOS:設旗標失敗不丟例外,下一個資料夾照做', () async {
      var calls = 0;
      await BackupExclusion.apply(
        support: supportDir,
        isIOS: true,
        exclude: (path) async {
          calls++;
          throw PlatformException(code: 'set_failed');
        },
      );

      expect(calls, BackupExclusion.supportFolders.length);
    });

    test('iOS:取不到 Application Support 也不丟例外', () async {
      await BackupExclusion.apply(
        support: () async => throw const FileSystemException('沒有'),
        isIOS: true,
        exclude: (path) async => true,
      );
    });

    test('Android 等其他平台:什麼都不做', () async {
      await BackupExclusion.apply(
        support: supportDir,
        isIOS: false,
        exclude: (path) async {
          excluded.add(path);
          return true;
        },
      );

      expect(excluded, isEmpty);
      expect(support.listSync(), isEmpty);
    });
  });

  group('SystemChannel.excludeFromBackup', () {
    const channel = MethodChannel('tw.aarontsai.kenkou/system');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('把路徑用 path 傳給原生', () async {
      MethodCall? received;
      messenger.setMockMethodCallHandler(channel, (call) async {
        received = call;
        return true;
      });

      expect(await SystemChannel.excludeFromBackup('/a/media'), isTrue);
      expect(received?.method, 'excludeFromBackup');
      expect(received?.arguments, {'path': '/a/media'});
    });

    test('原生丟錯或沒有這個方法:回 false,不丟例外', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'set_failed');
      });
      expect(await SystemChannel.excludeFromBackup('/a'), isFalse);

      messenger.setMockMethodCallHandler(channel, null);
      expect(await SystemChannel.excludeFromBackup('/a'), isFalse);
    });
  });
}
