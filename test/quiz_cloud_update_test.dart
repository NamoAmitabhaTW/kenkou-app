import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/quiz/data/quiz_cloud_source.dart';
import 'package:futuremode2026/features/quiz/data/quiz_store.dart';
import 'package:futuremode2026/features/quiz/domain/cloud_bank.dart';

class _FakeCloud implements QuizCloudSource {
  _FakeCloud(this.bankValue, {this.images = const {}});

  CloudBank? bankValue;
  Map<String, List<int>> images;
  int bankCalls = 0;
  final imageCalls = <String>[];

  @override
  Future<int?> version() async => bankValue?.version ?? 0;

  @override
  Future<CloudBank?> bank() async {
    bankCalls++;
    return bankValue;
  }

  @override
  Future<Uint8List?> image(String name) async {
    imageCalls.add(name);
    final bytes = images[name];
    return bytes == null ? null : Uint8List.fromList(bytes);
  }
}

CloudBank _bank(int version, String image) => CloudBank(version: version, questions: [
      CloudQuestion(id: 'seedr01', image: image, text: '這是什麼?', optionA: '甲', optionB: '乙', correct: 1),
      const CloudQuestion(id: 'seedr02', image: null, text: '文字題', optionA: '丙', optionB: '丁', correct: 2),
    ]);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  late Directory support;

  setUp(() async {
    support = await Directory.systemTemp.createTemp('quiz_cloud_update_test');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, (_) async => support.path);
  });

  tearDown(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, null);
    if (support.existsSync()) await support.delete(recursive: true);
  });

  File cloudFile(String name) => File('${support.path}/quiz_cloud/$name');

  test('第一次下載:題目和圖都進來,標成雲端題目', () async {
    final cloud = _FakeCloud(_bank(1, 'seedr01-aaaa1111.jpg'), images: {'seedr01-aaaa1111.jpg': [1, 2, 3]});

    expect(await QuizStore().updateFromCloud(cloud), QuizCloudUpdate.updated);

    final bank = await QuizStore().load();
    expect(bank.questions.map((question) => question.id), containsAll(['seedr01', 'seedr02']));
    expect(bank.questions.every((question) => question.fromCloud), isTrue);
    expect(cloudFile('seedr01-aaaa1111.jpg').existsSync(), isTrue);
  });

  test('圖的下載進度:開始報 0,每張報一次;沒有缺圖就不報', () async {
    final cloud = _FakeCloud(
      CloudBank(version: 1, questions: [
        const CloudQuestion(id: 'q1', image: 'q1-aaaa1111.jpg', text: '', optionA: '甲', optionB: '乙', correct: 1),
        const CloudQuestion(id: 'q2', image: 'q2-bbbb2222.jpg', text: '', optionA: '丙', optionB: '丁', correct: 2),
      ]),
      images: {'q1-aaaa1111.jpg': [1], 'q2-bbbb2222.jpg': [2]},
    );
    final progress = <(int, int)>[];

    await QuizStore().updateFromCloud(cloud, onImageProgress: (done, total) => progress.add((done, total)));
    expect(progress, [(0, 2), (1, 2), (2, 2)]);

    cloud.bankValue = CloudBank(version: 2, questions: cloud.bankValue!.questions);
    progress.clear();
    expect(
      await QuizStore().updateFromCloud(cloud, onImageProgress: (done, total) => progress.add((done, total))),
      QuizCloudUpdate.updated,
    );
    expect(progress, isEmpty);
  });

  test('少一張圖下載不到:整份不換,本機照舊', () async {
    final cloud = _FakeCloud(_bank(1, 'seedr01-aaaa1111.jpg'));

    expect(await QuizStore().updateFromCloud(cloud), QuizCloudUpdate.failed);
    expect((await QuizStore().load()).questions, isEmpty);
  });

  test('版本一樣:不下載題庫', () async {
    final cloud = _FakeCloud(_bank(1, 'seedr01-aaaa1111.jpg'), images: {'seedr01-aaaa1111.jpg': [1]});
    await QuizStore().updateFromCloud(cloud);

    expect(await QuizStore().updateFromCloud(cloud), QuizCloudUpdate.current);
    expect(cloud.bankCalls, 1);
  });

  test('換圖更新:只下載新圖、舊圖刪掉、出題次數不歸零', () async {
    final cloud = _FakeCloud(_bank(1, 'seedr01-aaaa1111.jpg'), images: {'seedr01-aaaa1111.jpg': [1]});
    await QuizStore().updateFromCloud(cloud);
    await QuizStore().markAsked(['seedr01']);

    cloud
      ..bankValue = _bank(2, 'seedr01-bbbb2222.jpg')
      ..images = {'seedr01-bbbb2222.jpg': [2]}
      ..imageCalls.clear();
    expect(await QuizStore().updateFromCloud(cloud), QuizCloudUpdate.updated);

    expect(cloud.imageCalls, ['seedr01-bbbb2222.jpg']);
    expect(cloudFile('seedr01-aaaa1111.jpg').existsSync(), isFalse);
    final cloudQuestion = (await QuizStore().load()).questions.firstWhere((candidate) => candidate.id == 'seedr01');
    expect(cloudQuestion.askedCount, 1);
    expect(cloudQuestion.imageFile, 'seedr01-bbbb2222.jpg');
  });
}
