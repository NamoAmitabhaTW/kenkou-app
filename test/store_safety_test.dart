import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/storage/app_database.dart';
import 'package:futuremode2026/features/kenkou/data/settings_store.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/quiz/data/quiz_store.dart';
import 'package:futuremode2026/features/quiz/domain/question.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory support;

  setUp(() async {
    support = await Directory.systemTemp.createTemp('store_safety_test');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => support.path,
    );
  });

  tearDown(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (support.existsSync()) await support.delete(recursive: true);
  });

  group('快問快答題庫', () {
    QuizQuestion custom(String id) => QuizQuestion(
          id: id,
          questionText: '家人出的題目 $id',
          optionA: '甲',
          optionB: '乙',
          correctOption: 1,
        );

    test('同時存 10 題,一題都不少', () async {
      final store = QuizStore();
      await store.load();

      await Future.wait([for (var i = 0; i < 10; i++) store.save(custom('q$i'))]);

      final ids = (await QuizStore().load()).questions.map((question) => question.id);
      expect(ids, containsAll([for (var i = 0; i < 10; i++) 'q$i']));
    });

    test('兩個 QuizStore 交錯修改,不會用舊的記憶體蓋掉對方', () async {
      final a = QuizStore();
      final b = QuizStore();
      await a.load();
      await b.load();

      await a.save(custom('fromA'));
      await b.save(custom('fromB'));

      final ids = (await QuizStore().load()).questions.map((question) => question.id);
      expect(ids, containsAll(['fromA', 'fromB']));
    });

    test('讀不出來的一題略過,其他題目和設定照常', () async {
      await QuizStore().save(custom('family1'));
      await QuizStore().setSeconds(30);
      final db = AppDatabase.shared;
      await db.into(db.quizQuestions).insert(
          QuizQuestionsCompanion.insert(id: 'broken', position: 999, json: '{"questions": ['));

      final bank = await QuizStore().load();

      expect(bank.questions.map((question) => question.id), contains('family1'));
      expect(bank.questions.map((question) => question.id), isNot(contains('broken')));
      expect(bank.secondsPerQuestion, 30);
    });
  });

  group('設定', () {
    test('存了讀得回來;沒存過、或存的值讀不出來,用預設值', () async {
      const store = KenkouSettingsStore();
      expect((await store.load()).faceReps, const KenkouSettings().faceReps);

      await store.save(const KenkouSettings(faceReps: 3));
      expect((await store.load()).faceReps, 3);

      await AppDatabase.shared.writeKv(KvKeys.settings('kenkou'), [1, 2]);
      expect((await store.load()).faceReps, const KenkouSettings().faceReps);
    });
  });
}
