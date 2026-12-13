import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/storage/backup_exclusion.dart';
import 'package:futuremode2026/core/storage/database_files.dart';
import 'package:futuremode2026/features/live_chat/data/treasure_bank_store.dart';
import 'package:futuremode2026/features/quiz/data/quiz_store.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  final manifest = File('android/app/src/main/AndroidManifest.xml');
  final rulesApi31 = File('android/app/src/main/res/xml/data_extraction_rules.xml');
  final rulesApi30 = File('android/app/src/main/res/xml/backup_rules.xml');

  String bare(String xml) => xml.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');

  Set<String> excludesIn(String xml) => {
        for (final rule in RegExp(r'<exclude\s+domain="([^"]+)"\s+path="([^"]+)"\s*/>')
            .allMatches(bare(xml)))
          '${rule.group(1)}:${rule.group(2)}',
      };

  String section(String xml, String tag) {
    final match = RegExp('<$tag>(.*?)</$tag>', dotAll: true).firstMatch(bare(xml));
    expect(match, isNotNull, reason: 'data_extraction_rules.xml 缺 <$tag>');
    return match!.group(1)!;
  }

  Map<String, String> allRules() {
    final api31 = rulesApi31.readAsStringSync();
    return {
      'backup_rules.xml': rulesApi30.readAsStringSync(),
      'cloud-backup': section(api31, 'cloud-backup'),
      'device-transfer': section(api31, 'device-transfer'),
    };
  }

  final shared = {for (final folder in BackupExclusion.supportFolders) 'file:$folder'};
  const androidOnly = {'file:db_snapshots', 'file:quiz', 'file:quiz_cloud', 'file:ai/treasures'};
  const documents = 'root:app_flutter';

  test('manifest 開了備份,兩個屬性各指到規則檔', () {
    final xml = manifest.readAsStringSync();
    expect(xml, contains('android:allowBackup="true"'));
    expect(xml, contains('android:fullBackupContent="@xml/backup_rules"'),
        reason: 'API 30 以下靠這個屬性');
    expect(xml, contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
        reason: 'API 31 以上靠這個屬性');
  });

  test('兩份規則檔都在', () {
    for (final file in [rulesApi30, rulesApi31]) {
      expect(file.existsSync(), isTrue, reason: '${file.path} 不存在;manifest 指到它,build 會失敗');
    }
  });

  test('iOS 設旗標的資料夾是待存區,快照、題庫與尋寶的媒體照常備份', () {
    expect(BackupExclusion.supportFolders, unorderedEquals(['media']));
    for (final folder in androidOnly) {
      expect(shared, isNot(contains(folder)), reason: '$folder 在 iOS 要備份');
    }
  });

  test('三段規則一樣:iOS 也排除的、只有 Android 排除的、Documents', () {
    for (final MapEntry(key: name, value: xml) in allRules().entries) {
      expect(excludesIn(xml), {...shared, ...androidOnly, documents}, reason: name);
    }
  });

  test('資料庫檔、files/ 整個都沒被排除,規則也沒有 include', () {
    for (final MapEntry(key: name, value: xml) in allRules().entries) {
      expect(bare(xml), isNot(contains('<include')), reason: '$name:有 include 會讓其他資料不備份');
      final excluded = excludesIn(xml);
      for (final kept in [DatabaseFiles.fileName, '.', '']) {
        expect(excluded, isNot(contains('file:$kept')), reason: '$name:file:$kept 要備份');
      }
      for (final rule in excluded.where((e) => e.startsWith('file:'))) {
        expect(rule, isNot(startsWith('file:${DatabaseFiles.fileName}')),
            reason: '$name:$rule 會排除到資料庫檔');
      }
    }
  });

  test('只有 Android 排除的路徑,就是快照、題庫(家人的、雲端的)、尋寶實際用的資料夾', () async {
    final support = await Directory.systemTemp.createTemp('backup_rules_test');
    addTearDown(() => support.delete(recursive: true));
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => support.path);
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    String relative(String path) => 'file:${path.substring(support.path.length + 1)}';
    expect({
      relative(DatabaseFiles(support.path).snapshots.path),
      relative((await QuizStore().directory()).path),
      relative((await QuizStore().cloudDirectory()).path),
      relative((await TreasureBankStore(support: () async => support).directory()).path),
    }, androidOnly);
  });
}
