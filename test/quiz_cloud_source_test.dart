import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/worker/worker_client.dart';
import 'package:futuremode2026/features/quiz/data/quiz_cloud_source.dart';

void main() {
  final requested = <String, int?>{};

  WorkerGet fakeGet(WorkerResponse Function(String path) respond) =>
      (path, {timeout, maxBytes}) async {
        requested[path] = maxBytes;
        return respond(path);
      };

  setUp(requested.clear);

  test('每種內容都帶自己的大小上限', () async {
    final cloud = WorkerQuizCloud(
      get: fakeGet((path) => WorkerResponse(
          200,
          Uint8List.fromList(path == '/quiz/version'
              ? '{"version":2}'.codeUnits
              : path == '/quiz/bank'
                  ? '{"version":2,"questions":[]}'.codeUnits
                  : [1, 2, 3]))),
    );

    await cloud.version();
    await cloud.bank();
    await cloud.image('seedr01-aaaa1111.jpg');

    expect(requested, {
      '/quiz/version': WorkerQuizCloud.maxVersionBytes,
      '/quiz/bank': WorkerQuizCloud.maxBankBytes,
      '/quiz/image/seedr01-aaaa1111.jpg': WorkerQuizCloud.maxImageBytes,
    });
  });

  test('回應超過上限(WorkerClient 丟例外):題庫、圖都當沒下載到', () async {
    final cloud = WorkerQuizCloud(
      get: (path, {timeout, maxBytes}) async => throw const WorkerException('回應超過上限'),
    );

    expect(await cloud.bank(), isNull);
    expect(await cloud.image('seedr01-aaaa1111.jpg'), isNull);
  });
}
