import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../debug_log.dart';
import 'worker_credentials.dart';

const _defaultWorkerUrl = 'https://kenkou-draw.kenkou-draw-worker.workers.dev/draw';
const _workerUrlDefine = String.fromEnvironment('DRAW_WORKER_URL', defaultValue: _defaultWorkerUrl);

final kWorkerUrl = Uri.tryParse(_workerUrlDefine)?.scheme == 'https' ? _workerUrlDefine : _defaultWorkerUrl;

const kWorkerMaxResponseBytes = 10 * 1024 * 1024;

class WorkerResponse {
  const WorkerResponse(this.status, this.bytes);

  final int status;
  final Uint8List bytes;

  String get text => utf8.decode(bytes, allowMalformed: true);
}

typedef WorkerGet = Future<WorkerResponse> Function(String path, {Duration? timeout, int? maxBytes});

class WorkerException implements Exception {
  const WorkerException(this.detail);

  final Object detail;

  @override
  String toString() => 'WorkerException($detail)';
}

class WorkerClient {
  WorkerClient({
    WorkerCredentials? credentials,
    String? url,
    HttpClient Function()? newClient,
    this.credentialsOptional = false,
    this.maxResponseBytes = kWorkerMaxResponseBytes,
  })  : _credentials = credentials ?? const FirebaseWorkerCredentials(),
        _base = Uri.parse(url ?? kWorkerUrl),
        _newClient = newClient ?? HttpClient.new;

  final bool credentialsOptional;

  final int maxResponseBytes;

  final WorkerCredentials _credentials;
  final Uri _base;
  final HttpClient Function() _newClient;

  Future<WorkerResponse> get(String path, {Duration? timeout, int? maxBytes}) async {
    final limit = timeout ?? const Duration(seconds: 15);
    final client = _newClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      return await _request(client, path, maxBytes ?? maxResponseBytes).timeout(limit);
    } on WorkerException {
      rethrow;
    } on TimeoutException catch (e) {
      throw WorkerException(e);
    } on IOException catch (e) {
      throw WorkerException(e);
    } finally {
      client.close(force: true);
    }
  }

  Future<WorkerResponse> _request(HttpClient client, String path, int maxBytes) async {
    WorkerTokens? tokens;
    try {
      tokens = await _credentials.tokens();
    } catch (e) {
      if (!credentialsOptional) throw WorkerException(e);
      debugLog('WORKER', '$path 拿不到身分,不帶 token 照樣送:$e');
    }
    final request = await client.getUrl(_base.replace(path: path));
    if (tokens != null) {
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer ${tokens.idToken}')
        ..set('X-Firebase-AppCheck', tokens.appCheckToken);
    }
    final response = await request.close();
    if (response.contentLength > maxBytes) {
      throw WorkerException('回應超過 $maxBytes bytes(Content-Length ${response.contentLength})');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
      if (builder.length > maxBytes) {
        throw WorkerException('回應超過 $maxBytes bytes');
      }
    }
    return WorkerResponse(response.statusCode, builder.takeBytes());
  }
}
