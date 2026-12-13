import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../../../core/debug_log.dart';

final kCertificateFilePattern = RegExp(r'^kenkou_certificate_\d+\.png$');

Future<File> writeCertificateForSharing(Uint8List png, DateTime at, {Directory? directory}) async {
  final folder = directory ?? await getTemporaryDirectory();
  try {
    await for (final entity in folder.list(followLinks: false)) {
      if (entity is File && kCertificateFilePattern.hasMatch(entity.uri.pathSegments.last)) {
        await entity.delete();
      }
    }
  } catch (error) {
    debugLog('KENKOU', '舊獎狀暫存檔刪不掉:$error');
  }
  final file = File('${folder.path}/kenkou_certificate_${at.millisecondsSinceEpoch}.png');
  await file.writeAsBytes(png, flush: true);
  return file;
}
