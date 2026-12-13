import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/quiz/domain/question.dart';
import 'package:futuremode2026/features/quiz/domain/bank.dart';
import 'package:futuremode2026/features/quiz/domain/auto_question.dart';

void main() {
  QuizQuestion q(String id, {int asked = 0, bool complete = true}) =>
      QuizQuestion(
        id: id,
        questionText: complete ? '$id 的題目' : '',
        optionA: complete ? '$id-甲' : '',
        optionB: complete ? '$id-乙' : '',
        askedCount: asked,
      );

  QuizBank bankOf(int n, {int round = 5}) => QuizBank(
        questions: [for (var i = 0; i < n; i++) q('q$i')],
        questionsPerRound: round,
      );

  group('抽題', () {
    test('抽出設定的題數,而且不重複', () {
      final round = bankOf(10, round: 5).drawRound(random: Random(1));

      expect(round, hasLength(5));
      expect(round.map((question) => question.id).toSet(), hasLength(5));
    });

    test('題庫不夠時有幾題出幾題', () {
      final bank = bankOf(3, round: 5);

      expect(bank.roundSize, 3);
      expect(bank.drawRound(random: Random(1)), hasLength(3));
    });

    test('沒填完的題目不會被抽到', () {
      final bank = QuizBank(
        questions: [q('a'), q('b', complete: false), q('c')],
        questionsPerRound: 5,
      );

      expect(bank.drawRound(random: Random(1)).map((question) => question.id).toSet(),
          {'a', 'c'});
    });

    test('出過最少次的優先被抽中', () {
      final bank = QuizBank(
        questions: [
          q('熱門', asked: 9),
          q('冷門甲', asked: 0),
          q('冷門乙', asked: 0),
        ],
        questionsPerRound: 2,
      );

      final round = bank.drawRound(random: Random(7));

      expect(round.map((question) => question.id).toSet(), {'冷門甲', '冷門乙'});
    });

    test('連續出很多輪之後,任兩題的出題次數差不超過 1', () {
      var bank = bankOf(7, round: 3);
      final rng = Random(42);

      for (var i = 0; i < 50; i++) {
        final round = bank.drawRound(random: rng);
        bank = bank.markAsked([for (final question in round) question.id]);
      }

      final counts = [for (final question in bank.questions) question.askedCount];
      expect(counts.reduce(max) - counts.reduce(min), lessThanOrEqualTo(1));
      expect(counts.reduce((a, b) => a + b), 50 * 3);
    });

    test('同一批題目每輪的順序不會固定', () {
      final bank = bankOf(4, round: 4);
      final rng = Random(3);

      final orders = {
        for (var i = 0; i < 12; i++)
          bank.drawRound(random: rng).map((question) => question.id).join(),
      };

      expect(orders.length, greaterThan(1));
    });

    test('空題庫抽出空的一輪', () {
      expect(QuizBank.empty().drawRound(random: Random(1)), isEmpty);
      expect(QuizBank.empty().canPlay, isFalse);
    });
  });

  group('題庫', () {
    test('存檔會寫入格式版本,不認得的版本會被擋下來', () {
      final encoded =
          jsonDecode(bankOf(1).encode()) as Map<String, Object?>;
      expect(encoded['version'], kBankSchemaVersion);

      expect(
        () => QuizBank.fromJson({...encoded, 'version': 99}),
        throwsFormatException,
      );
      expect(
        () => QuizBank.fromJson({'questions': []}),
        throwsFormatException,
      );
    });

    test('編碼再解碼會拿回一樣的內容', () {
      final bank = QuizBank(
        questions: [q('a', asked: 3), q('b')],
        secondsPerQuestion: 20,
        questionsPerRound: 8,
      );

      final restored = QuizBank.decode(bank.encode());

      expect(restored.questions.map((question) => question.id), ['a', 'b']);
      expect(restored.questions.first.askedCount, 3);
      expect(restored.secondsPerQuestion, 20);
      expect(restored.questionsPerRound, 8);
    });

    test('markAsked 只加到出過的那幾題', () {
      final bank = bankOf(3).markAsked(['q0', 'q2']);

      expect([for (final question in bank.questions) question.askedCount], [1, 0, 1]);
    });

    test('刪題會從清單消失', () {
      expect(bankOf(3).removing('q1').questions.map((question) => question.id), ['q0', 'q2']);
    });

    test('mediaFiles 只收實際有引用到的檔名', () {
      const question = QuizQuestion(id: 'x', imageFile: 'x.jpg');
      expect(question.mediaFiles, ['x.jpg']);
    });
  });

  group('可以出題的條件', () {
    const base = QuizQuestion(
      id: 'x',
      questionText: '這是題目',
      optionA: '甲',
      optionB: '乙',
    );

    test('題目本體加兩個選項就算完成', () {
      expect(base.isComplete, isTrue);
    });

    test('錄音是選配,沒錄也能出題', () {
      expect(base.hasAudio, isFalse);
      expect(base.isComplete, isTrue);
      expect(base.copyWith(audioFile: 'x.m4a').isComplete, isTrue);
    });

    test('圖片題和文字題二選一,有一個就算有題目本體', () {
      const imageOnly = QuizQuestion(
        id: 'y',
        imageFile: 'y.jpg',
        optionA: '甲',
        optionB: '乙',
      );

      expect(imageOnly.hasPrompt, isTrue);
      expect(imageOnly.isComplete, isTrue);
      expect(base.copyWith(questionText: '').isComplete, isFalse);
    });

    test('少一個選項不能出題', () {
      expect(base.copyWith(optionB: '  ').isComplete, isFalse);
    });
  });

  group('雲端題目', () {
    final family = q('mine');
    const cloud = QuizQuestion(
      id: 'seedr01',
      imageFile: 'seedr01-1a2b3c4d.jpg',
      optionA: '甲',
      optionB: '乙',
      fromCloud: true,
    );
    const cloudFlag = QuizQuestion(
      id: 'seedr02',
      questionText: '雲端的題',
      optionA: '甲',
      optionB: '乙',
      fromCloud: true,
    );

    test('接在家人的題目後面,抽題時不分來源', () {
      final bank = QuizBank(questions: [family]).withCloud([cloudFlag]);

      expect(bank.questions.map((question) => question.id), ['mine', 'seedr02']);
      expect(bank.hasCloud, isTrue);
      expect(bank.cloudCount, 1);
      expect(bank.withRoundSize(5).drawRound(random: Random(1)).map((question) => question.id).toSet(),
          {'mine', 'seedr02'});
    });

    test('沒有雲端題目:hasCloud 是 false', () {
      expect(QuizBank(questions: [family]).hasCloud, isFalse);
      expect(QuizBank.empty().cloudCount, 0);
    });

    test('copyWith 帶著來源;家人的題庫存檔裡沒有這個欄位', () {
      expect(cloudFlag.copyWith(askedCount: 3).fromCloud, isTrue);
      expect(cloudFlag.toJson().containsKey('fromCloud'), isFalse);
      expect(QuizQuestion.fromJson(cloudFlag.toJson()).fromCloud, isFalse);
    });

    test('缺圖的雲端題目這一輪不出,而且不算進「家人的題目缺圖」', () {
      final bank = QuizBank(questions: [family, cloud])
          .withMissingMedia({'seedr01-1a2b3c4d.jpg'});

      expect(bank.playable.map((question) => question.id), ['mine']);
      expect(bank.questionsMissingMedia, 0);
    });
  });

  group('自動題', () {
    final weekday = QuizQuestion(
      id: 'seedX',
      questionText: '今天星期幾?',
      auto: QuizAutoQuestion.weekday,
    );

    test('題庫裡沒有選項也算填完了', () {
      expect(weekday.hasOptions, isFalse);
      expect(weekday.isComplete, isTrue);
    });

    test('正解是出題當天的星期,另一個選項是別天', () {
      final resolved =
          weekday.resolved(now: DateTime(2026, 9, 6), random: Random(1));

      expect(resolved.correctText, '星期日');
      expect(resolved.optionA, isNot(resolved.optionB));
    });

    test('隔天再出同一題,正解跟著換', () {
      final monday =
          weekday.resolved(now: DateTime(2026, 9, 7), random: Random(1));

      expect(monday.correctText, '星期一');
    });

    test('正解不會固定在同一邊', () {
      final sides = {
        for (var seed = 0; seed < 20; seed++)
          weekday
              .resolved(now: DateTime(2026, 9, 6), random: Random(seed))
              .correctOption,
      };

      expect(sides, containsAll([1, 2]));
    });

    test('抽題就會把選項生好,出題流程拿到的是普通題目', () {
      final bank = QuizBank(questions: [weekday]);

      final drawn = bank.drawRound(random: Random(1), now: DateTime(2026, 9, 6));

      expect(drawn.single.isAuto, isTrue);
      expect(drawn.single.hasOptions, isTrue);
      expect(drawn.single.correctText, '星期日');
    });

    test('存檔再讀回來還是自動題', () {
      final restored = QuizQuestion.fromJson(
          jsonDecode(jsonEncode(weekday.toJson())) as Map<String, Object?>);

      expect(restored.auto, QuizAutoQuestion.weekday);
    });

    test('一般題目讀回來不會變成自動題', () {
      expect(QuizQuestion.fromJson(q('q1').toJson()).auto, isNull);
    });
  });

  group('媒體檔不見了(還原手機、從快照救回之後)', () {
    final withImage = q('img').copyWith(imageFile: 'img_image.jpg');
    final withAudio = q('aud').copyWith(audioFile: 'aud_audio.m4a');
    final both = q('both').copyWith(imageFile: 'both_image.jpg', audioFile: 'both_audio.m4a');
    final missingAll = {'img_image.jpg', 'aud_audio.m4a', 'both_image.jpg', 'both_audio.m4a'};

    test('缺圖的題目這一輪不出;缺錄音的照出,出題時沒有錄音', () {
      final bank = QuizBank(
        questions: [withImage, withAudio, both, q('plain')],
        questionsPerRound: 10,
      ).withMissingMedia(missingAll);

      expect(bank.playable.map((question) => question.id), ['aud', 'plain']);
      expect(bank.roundSize, 2);
      final round = bank.drawRound(random: Random(1));
      expect(round.map((question) => question.id).toSet(), {'aud', 'plain'});
      expect(round.every((question) => !question.hasAudio), isTrue, reason: '錄音不見了就不播');
      expect(bank.questionsMissingMedia, 3);
    });

    test('檔案都在時跟原本一樣,錄音照播', () {
      final bank = QuizBank(questions: [withImage, withAudio, both], questionsPerRound: 10);

      expect(bank.playable, hasLength(3));
      expect(bank.questionsMissingMedia, 0);
      expect(bank.drawRound(random: Random(1)).where((question) => question.hasAudio), hasLength(2));
    });

    test('題目全部缺圖:不能開始,跟題庫空的時候一樣', () {
      final bank = QuizBank(questions: [withImage]).withMissingMedia({'img_image.jpg'});

      expect(bank.canPlay, isFalse);
      expect(bank.drawRound(random: Random(1)), isEmpty);
    });

    test('缺的檔名不寫進存檔,改題庫時也帶著', () {
      final bank = QuizBank(questions: [withImage]).withMissingMedia({'img_image.jpg'});

      expect(QuizBank.decode(bank.encode()).missingMedia, isEmpty);
      expect(bank.withSeconds(30).missingMedia, {'img_image.jpg'});
      expect(bank.questions.single.imageFile, 'img_image.jpg');
    });
  });
}
