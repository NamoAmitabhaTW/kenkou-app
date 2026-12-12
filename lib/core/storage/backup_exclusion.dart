import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../debug_log.dart';
import '../system_channel.dart';

abstract final class BackupExclusion {
  static const supportFolders = ['media', 'asr'];

  static Future<void> apply({
    Future<Directory> Function()? support,
    Future<bool> Function(String path)? exclude,
    bool? isIOS,
  }) async {
    if (!(isIOS ?? Platform.isIOS)) return;
    for (final folder in supportFolders) {
      try {
        final root = (await (support ?? getApplicationSupportDirectory)()).path;
        final directory = await Directory('$root/$folder').create(recursive: true);
        await (exclude ?? SystemChannel.excludeFromBackup)(directory.path);
      } catch (e) {
        debugLog('STORE', '設定 $folder/ 不備份失敗:$e');
      }
    }
  }
}
