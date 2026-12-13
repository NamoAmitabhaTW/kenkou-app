import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/storage/safe_file.dart';

void main() {
  late Directory dir;
  late String path;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safe_file_test');
    path = '${dir.path}/data.bin';
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  List<String> namesIn(Directory directory) =>
      directory.listSync().map((entity) => entity.uri.pathSegments.last).toList()..sort();

  test('寫進去讀得回來,不留暫存檔', () async {
    await SafeFile(path).writeBytes(utf8.encode('1'));

    expect(File(path).readAsStringSync(), '1');
    expect(namesIn(dir), ['data.bin']);
  });

  test('寫到一半被關掉留下的暫存檔,不影響正本;下一次寫入照常', () async {
    await SafeFile(path).writeBytes(utf8.encode('1'));
    await File('$path.tmp').writeAsString('2');

    expect(File(path).readAsStringSync(), '1');

    await SafeFile(path).writeBytes(utf8.encode('3'));
    expect(File(path).readAsStringSync(), '3');
    expect(namesIn(dir), ['data.bin']);
  });

  test('同時發出 100 個寫入:依序寫完,最後是最後一個,檔案一直是完整的', () async {
    final writes = [
      for (var i = 0; i < 100; i++) SafeFile(path).writeBytes(utf8.encode('$i,${'x' * 2000}')),
    ];
    await Future.wait(writes);

    expect(File(path).readAsStringSync().split(',').first, '99');
    expect(namesIn(dir), ['data.bin']);
  });

  test('讀、改、寫回整段排隊:同時 50 個加一,一次都不會被蓋掉', () async {
    await SafeFile(path).writeBytes(utf8.encode('0'));

    Future<void> increment() {
      final file = SafeFile(path);
      return file.locked(() async {
        final count = int.parse(await file.file.readAsString());
        await Future<void>.delayed(Duration.zero);
        await file.writeBytes(utf8.encode('${count + 1}'));
      });
    }

    await Future.wait([for (var i = 0; i < 50; i++) increment()]);

    expect(File(path).readAsStringSync(), '50');
  });

  test('排隊中的動作裡再寫同一個檔案,不會自己等自己', () async {
    final file = SafeFile(path);
    await file
        .locked(() async {
          await file.writeBytes(utf8.encode('1'));
          await file.writeBytes(utf8.encode('2'));
        })
        .timeout(const Duration(seconds: 5));

    expect(File(path).readAsStringSync(), '2');
  });

  test('前一個寫入失敗,後面排隊的寫入照樣進行', () async {
    final blocked = SafeFile('${dir.path}/blocked');
    await Directory('${dir.path}/blocked/inside').create(recursive: true);
    await expectLater(
        blocked.writeBytes(utf8.encode('1')), throwsA(isA<FileSystemException>()));

    await Directory('${dir.path}/blocked').delete(recursive: true);
    await blocked.writeBytes(utf8.encode('2'));
    expect(File('${dir.path}/blocked').readAsStringSync(), '2');
  });

  test('二進位檔也是寫暫存再改名;copyFrom 複製得到完整內容', () async {
    final image = SafeFile('${dir.path}/a.jpg');
    await image.writeBytes([1, 2, 3]);
    expect(File('${dir.path}/a.jpg').readAsBytesSync(), [1, 2, 3]);

    final source = File('${dir.path}/source.bin')..writeAsBytesSync([9, 8, 7, 6]);
    await SafeFile('${dir.path}/b.jpg').copyFrom(source);
    expect(File('${dir.path}/b.jpg').readAsBytesSync(), [9, 8, 7, 6]);
    expect(namesIn(dir), ['a.jpg', 'b.jpg', 'source.bin']);
  });
}
