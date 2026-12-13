import 'dart:convert';
import 'dart:typed_data';

import '../../../core/debug_log.dart';
import '../../../core/worker/worker_client.dart';
import '../domain/cloud_bank.dart';

abstract interface class QuizCloudSource {
  Future<int?> version();

  Future<CloudBank?> bank();

  Future<Uint8List?> image(String name);
}

class WorkerQuizCloud implements QuizCloudSource {
  WorkerQuizCloud({WorkerGet? get})
      : _get = get ?? WorkerClient(credentialsOptional: true).get;

  final WorkerGet _get;

  static const versionTimeout = Duration(seconds: 5);

  static const downloadTimeout = Duration(seconds: 30);

  static const maxVersionBytes = 4 * 1024;

  static const maxBankBytes = 1024 * 1024;

  static const maxImageBytes = 2 * 1024 * 1024;

  Future<WorkerResponse?> _fetch(String path, Duration timeout, {int? maxBytes}) async {
    try {
      final response = await _get(path, timeout: timeout, maxBytes: maxBytes);
      if (response.status == 200) return response;
      debugLog('QUIZ', '$path Worker 回 ${response.status} ${response.text}');
    } catch (e) {
      debugLog('QUIZ', '$path 連不上:$e');
    }
    return null;
  }

  @override
  Future<int?> version() async {
    final response = await _fetch('/quiz/version', versionTimeout, maxBytes: maxVersionBytes);
    if (response == null) return null;
    try {
      final version = (jsonDecode(response.text) as Map)['version'];
      if (version is int && version >= 0) return version;
    } catch (_) {}
    debugLog('QUIZ', '/quiz/version 的內容看不懂:${response.text}');
    return null;
  }

  @override
  Future<CloudBank?> bank() async {
    final response = await _fetch('/quiz/bank', downloadTimeout, maxBytes: maxBankBytes);
    if (response == null) return null;
    try {
      return CloudBank.fromJson(
        jsonDecode(response.text) as Map,
        onSkipped: (count) => debugLog('QUIZ', '雲端題庫有 $count 題格式不對,略過'),
      );
    } catch (e) {
      debugLog('QUIZ', '/quiz/bank 的內容看不懂:$e');
      return null;
    }
  }

  @override
  Future<Uint8List?> image(String name) async {
    final response = await _fetch('/quiz/image/$name', downloadTimeout, maxBytes: maxImageBytes);
    if (response == null || response.bytes.isEmpty) return null;
    return response.bytes;
  }
}
