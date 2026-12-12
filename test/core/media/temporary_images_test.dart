import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/media/temporary_images.dart';
import 'package:futuremode2026/features/kenkou/data/certificate_file.dart';

const _uuid = '3f2b8c1e-9a47-4d65-8b1c-0e5d7a6f4c21';

void main() {
  late Directory root;
  late DateTime now;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('temporary_images_test');
    now = DateTime(2026, 12, 11, 12);
  });

  tearDown(() => root.delete(recursive: true));

  File fileAt(String relative, {Duration age = const Duration(hours: 3)}) {
    final file = File('${root.path}/$relative')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    file.setLastModifiedSync(now.subtract(age));
    return file;
  }

  Future<int> sweep({Iterable<RegExp> extra = const []}) =>
      sweepTemporaryImages(roots: [root], extraFileNames: extra, now: now);

  group('sweepTemporaryImages 只刪相機與選圖留下的檔名', () {
    test('Android 選圖、縮圖、相機的檔名', () async {
      final files = [
        fileAt('$_uuid/IMG_0001.jpg'),
        fileAt('scaled_IMG_0001.jpg'),
        fileAt('scaled_image_picker.png'),
        fileAt('${_uuid}1234567890123.jpg'),
        fileAt('CAP7523996171234.jpg'),
      ];
      expect(await sweep(), 5);
      for (final file in files) {
        expect(file.existsSync(), isFalse, reason: file.path);
      }
      expect(Directory('${root.path}/$_uuid').existsSync(), isFalse);
    });

    test('iOS 選圖與相機的檔名', () async {
      final files = [
        fileAt('image_picker_E6B2-1234-0000-5678-ABCDEF.jpg'),
        fileAt('image_picker_E6B2-1234-0000-5678-ABCDEF.png'),
        fileAt('camera/pictures/CAP_${_uuid.toUpperCase()}.jpg'),
      ];
      expect(await sweep(), 3);
      for (final file in files) {
        expect(file.existsSync(), isFalse, reason: file.path);
      }
      expect(Directory('${root.path}/camera/pictures').existsSync(), isTrue, reason: '資料夾留著');
    });

    test('不符合規則的檔案、資料夾都不動', () async {
      final kept = [
        fileAt('IMG_0001.jpg'),
        fileAt('image_picker.jpg'),
        fileAt('scaled_notes.txt'),
        fileAt('CAP_not_a_number.jpg'),
        fileAt('flutter_cache.bin'),
        fileAt('$_uuid/database.sqlite'),
        fileAt('other_folder/IMG_0002.jpg'),
        fileAt('camera/videos/REC_$_uuid.mp4'),
        fileAt('camera/pictures/photo.jpg'),
      ];
      expect(await sweep(), 0);
      for (final file in kept) {
        expect(file.existsSync(), isTrue, reason: file.path);
      }
    });

    test('一小時內的檔案先留著', () async {
      final fresh = fileAt('scaled_IMG_0003.jpg', age: const Duration(minutes: 59));
      final stale = fileAt('scaled_IMG_0004.jpg', age: const Duration(minutes: 61));
      expect(await sweep(), 1);
      expect(fresh.existsSync(), isTrue);
      expect(stale.existsSync(), isFalse);
    });

    test('呼叫端補的檔名規則:健口操獎狀', () async {
      final certificate = fileAt('kenkou_certificate_1760000000000.png');
      final other = fileAt('kenkou_certificate_note.png');
      expect(await sweep(), 0, reason: '沒帶規則就不動');
      expect(certificate.existsSync(), isTrue);

      expect(await sweep(extra: [kCertificateFilePattern]), 1);
      expect(certificate.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
    });

    test('share_plus 複製的分享檔:只刪呼叫端指定的檔名', () async {
      final copy = fileAt('share_plus/kenkou_certificate_1760000000000.png');
      final other = fileAt('share_plus/report.pdf');
      expect(await sweep(), 0, reason: '沒帶規則就不動');

      expect(await sweep(extra: [kCertificateFilePattern]), 1);
      expect(copy.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
    });

    test('資料夾不存在也不丟例外', () async {
      final missing = Directory('${root.path}/not_here');
      expect(await sweepTemporaryImages(roots: [missing], now: now), 0);
    });
  });

  group('deleteTemporaryImage', () {
    test('刪掉暫存資料夾裡的檔案,Android 選圖留下的空 UUID 資料夾也一起刪', () async {
      final picked = fileAt('$_uuid/IMG_0005.jpg', age: Duration.zero);
      await deleteTemporaryImage(picked.path, roots: [root]);
      expect(picked.existsSync(), isFalse);
      expect(Directory('${root.path}/$_uuid').existsSync(), isFalse);
    });

    test('UUID 資料夾裡還有別的檔案就留著資料夾', () async {
      final picked = fileAt('$_uuid/IMG_0006.jpg', age: Duration.zero);
      final other = fileAt('$_uuid/IMG_0007.jpg', age: Duration.zero);
      await deleteTemporaryImage(picked.path, roots: [root]);
      expect(picked.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
    });

    test('不在暫存資料夾裡的檔案不刪', () async {
      final elsewhere = await Directory.systemTemp.createTemp('elsewhere');
      addTearDown(() => elsewhere.delete(recursive: true));
      final file = File('${elsewhere.path}/photo.jpg')..writeAsBytesSync([1]);
      await deleteTemporaryImage(file.path, roots: [root]);
      expect(file.existsSync(), isTrue);
    });

    test('暫存資料夾的路徑是捷徑(iOS 的 /var 對 /private/var):解開後在裡面也刪', () async {
      final alias = '${root.path}_alias';
      Link(alias).createSync(root.path);
      addTearDown(() => Link(alias).delete());
      final picked = fileAt('image_picker_ABC.jpg', age: Duration.zero);

      await deleteTemporaryImage(picked.path, roots: [Directory(alias)]);

      expect(picked.existsSync(), isFalse);
    });

    test('檔案已經不在也不丟例外', () async {
      await deleteTemporaryImage('${root.path}/missing.jpg', roots: [root]);
    });
  });

  group('writeCertificateForSharing', () {
    test('寫之前先刪舊獎狀,只留這一張;別的檔案不動', () async {
      final old = fileAt('kenkou_certificate_1.png', age: Duration.zero);
      final unrelated = fileAt('notes.png', age: Duration.zero);
      final file = await writeCertificateForSharing(
          Uint8List.fromList([9, 9]), DateTime.fromMillisecondsSinceEpoch(2), directory: root);
      expect(file.path, '${root.path}/kenkou_certificate_2.png');
      expect(file.readAsBytesSync(), [9, 9]);
      expect(old.existsSync(), isFalse);
      expect(unrelated.existsSync(), isTrue);
    });
  });
}
