import 'package:flutter/services.dart';

import 'debug_log.dart';

class SystemChannel {
  static const _channel = MethodChannel('tw.aarontsai.kenkou/system');

  static Future<bool> openAppSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openAppSettings') ?? false;
    } catch (e) {
      debugLog('SYSTEM', '開不了設定:$e');
      return false;
    }
  }

  static Future<int?> freeBytes() async {
    try {
      return await _channel.invokeMethod<int>('freeBytes');
    } catch (e) {
      debugLog('SYSTEM', '查不到剩餘空間:$e');
      return null;
    }
  }

  static Future<bool> excludeFromBackup(String path) async {
    try {
      return await _channel.invokeMethod<bool>('excludeFromBackup', {'path': path}) ?? false;
    } catch (e) {
      debugLog('SYSTEM', '設不了不備份($path):$e');
      return false;
    }
  }
}
