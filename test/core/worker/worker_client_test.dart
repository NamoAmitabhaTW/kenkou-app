import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/worker/worker_client.dart';
import 'package:futuremode2026/core/worker/worker_credentials.dart';

class _Tokens implements WorkerCredentials {
  @override
  Future<WorkerTokens> tokens() async =>
      const WorkerTokens(idToken: 'id-token', appCheckToken: 'app-check-token');
}

class _NoTokens implements WorkerCredentials {
  @override
  Future<WorkerTokens> tokens() async => throw StateError('匿名登入沒開');
}

void main() {
  late HttpServer server;
  late List<HttpHeaders> received;

  setUp(() async {
    received = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      received.add(request.headers);
      request.response
        ..statusCode = 200
        ..write('{"version":3}');
      request.response.close();
    });
  });

  tearDown(() => server.close(force: true));

  String url() => 'http://127.0.0.1:${server.port}/draw';

  test('拿得到 token:兩個身分 header 都帶', () async {
    final response = await WorkerClient(credentials: _Tokens(), url: url()).get('/quiz/version');

    expect(response.status, 200);
    expect(received.single.value(HttpHeaders.authorizationHeader), 'Bearer id-token');
    expect(received.single.value('X-Firebase-AppCheck'), 'app-check-token');
  });

  test('credentialsOptional:拿不到 token 照樣送,不帶身分 header', () async {
    final client = WorkerClient(credentials: _NoTokens(), url: url(), credentialsOptional: true);

    final response = await client.get('/quiz/version');

    expect(response.status, 200);
    expect(response.text, '{"version":3}');
    expect(received.single.value(HttpHeaders.authorizationHeader), isNull);
    expect(received.single.value('X-Firebase-AppCheck'), isNull);
  });

  test('回應超過上限:丟 WorkerException,不把整包收進記憶體', () async {
    final client = WorkerClient(credentials: _Tokens(), url: url(), maxResponseBytes: 8);

    await expectLater(client.get('/quiz/version'), throwsA(isA<WorkerException>()));
  });

  test('回應超過上限(沒有 Content-Length、分段送):收到一半就中斷', () async {
    await server.close(force: true);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.headers.chunkedTransferEncoding = true;
      for (var i = 0; i < 20; i++) {
        request.response.add(List.filled(1024, 65));
        await request.response.flush();
      }
      await request.response.close();
    });
    final client = WorkerClient(credentials: _Tokens(), url: url(), maxResponseBytes: 4096);

    await expectLater(client.get('/quiz/version'), throwsA(isA<WorkerException>()));
  });

  test('單次呼叫指定的上限比預設小:以單次的為準', () async {
    final client = WorkerClient(credentials: _Tokens(), url: url());

    expect((await client.get('/quiz/version')).bytes, hasLength(13));
    await expectLater(client.get('/quiz/version', maxBytes: 8), throwsA(isA<WorkerException>()));
  });

  test('預設(要身分的路徑):拿不到 token 丟 WorkerException、不送出', () async {
    final client = WorkerClient(credentials: _NoTokens(), url: url());

    await expectLater(client.get('/quota'), throwsA(isA<WorkerException>()));
    expect(received, isEmpty);
  });
}
