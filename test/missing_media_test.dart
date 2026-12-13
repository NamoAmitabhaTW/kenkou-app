import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/app_theme.dart';
import 'package:futuremode2026/features/live_chat/data/treasure_bank_store.dart';
import 'package:futuremode2026/features/live_chat/domain/treasure_bank.dart';
import 'package:futuremode2026/features/live_chat/ui/treasure_bank_page.dart';
import 'package:futuremode2026/features/quiz/data/quiz_store.dart';
import 'package:futuremode2026/features/quiz/domain/question.dart';
import 'package:futuremode2026/features/quiz/ui/question_view.dart';
import 'package:futuremode2026/features/quiz/ui/play_page.dart' show QuizPhase;
import 'package:futuremode2026/features/quiz/ui/question_bank_page.dart';
import 'package:futuremode2026/features/quiz/ui/question_editor_page.dart';
import 'package:record/record.dart';

class _Player implements AudioPlayer {
  @override
  Stream<void> get onPlayerComplete => const Stream.empty();
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Recorder implements AudioRecorder {
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  late Directory support;
  String quizDir() => '${support.path}/quiz';

  setUp(() async {
    support = await Directory.systemTemp.createTemp('missing_media_test');
    binding.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (_) async => support.path);
  });

  tearDown(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, null);
    if (support.existsSync()) await support.delete(recursive: true);
  });

  Future<void> settleIo(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  Future<void> loseQuizMedia() => Directory(quizDir()).delete(recursive: true);

  const photoQuestion = QuizQuestion(
      id: 'q1', imageFile: 'q1_image.jpg', questionText: '這是誰?', optionA: '阿公', optionB: '阿嬤');
  const audioQuestion = QuizQuestion(
      id: 'q2', audioFile: 'q2_audio.m4a', questionText: '早餐吃什麼?', optionA: '稀飯', optionB: '麵包');
  const bothQuestion = QuizQuestion(
      id: 'q3',
      imageFile: 'q3_image.jpg',
      audioFile: 'q3_audio.m4a',
      questionText: '這是哪裡?',
      optionA: '台北',
      optionB: '台南');

  Future<void> addFamilyQuestions(QuizStore store) async {
    final picked = File('${support.path}/picked.jpg')..writeAsBytesSync([1, 2, 3]);
    for (final question in [photoQuestion, bothQuestion]) {
      await store.importImage(picked, question.id);
    }
    for (final question in [audioQuestion, bothQuestion]) {
      await File(await store.audioPathFor(question.id)).writeAsBytes([4, 5]);
    }
    for (final question in [photoQuestion, audioQuestion, bothQuestion]) {
      await store.save(question);
    }
  }

  Future<void> familyOnlyBank(QuizStore store) => addFamilyQuestions(store);

  group('快問快答的題庫', () {
    test('家人做的題目:缺圖的不出、缺錄音的照出但不播;資料庫裡的檔名不動', () async {
      final store = QuizStore();
      await store.load();
      await addFamilyQuestions(store);
      await loseQuizMedia();

      final bank = await QuizStore().load();

      expect(bank.missingMedia,
          {'q1_image.jpg', 'q2_audio.m4a', 'q3_image.jpg', 'q3_audio.m4a'});
      expect(bank.questionsMissingMedia, 3);
      final playable = bank.playable.map((question) => question.id);
      expect(playable, isNot(contains('q1')));
      expect(playable, isNot(contains('q3')));
      expect(playable, contains('q2'));
      final round = bank.withRoundSize(bank.playable.length).drawRound();
      expect(round.firstWhere((question) => question.id == 'q2').hasAudio, isFalse);
      final stored = (await QuizStore().load()).questions;
      expect(stored.firstWhere((question) => question.id == 'q1').imageFile, 'q1_image.jpg');
      expect(stored.firstWhere((question) => question.id == 'q2').audioFile, 'q2_audio.m4a');
    });

    test('從快照救回:題目回來了、媒體檔已經刪了,一樣標成不見了', () async {
      final store = QuizStore();
      await store.load();
      await addFamilyQuestions(store);
      await File('${quizDir()}/q1_image.jpg').delete();

      expect((await QuizStore().load()).missingMedia, {'q1_image.jpg'});
    });

    test('重新放圖之後就不算不見了', () async {
      final store = QuizStore();
      await store.load();
      await addFamilyQuestions(store);
      await loseQuizMedia();
      final restored = QuizStore();
      expect((await restored.load()).missingMedia, contains('q1_image.jpg'));

      final picked = File('${support.path}/again.jpg')..writeAsBytesSync([7]);
      await restored.importImage(picked, 'q1');

      final bank = await restored.load();
      expect(bank.missingMedia, isNot(contains('q1_image.jpg')));
      expect(bank.playable.map((question) => question.id), contains('q1'));
    });
  });

  group('快問快答的畫面', () {
    testWidgets('題庫頁:最上面提醒幾題不見了,每一題標出缺什麼,沒有破圖', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.runAsync(() async {
        await familyOnlyBank(QuizStore());
        await loseQuizMedia();
      });

      await tester.pumpWidget(MaterialApp(
          theme: buildAppTheme(), home: QuestionBankPage(store: QuizStore())));
      await settleIo(tester);

      expect(find.textContaining('有 3 題的圖片或錄音不見了'), findsOneWidget);
      expect(find.text('圖片不見了,請點進去重新放一張'), findsOneWidget);
      expect(find.text('錄音不見了,請點進去重錄'), findsOneWidget);
      expect(find.text('圖片和錄音不見了,請點進去重新放'), findsOneWidget);
      expect(find.byIcon(Icons.image_not_supported_outlined), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('題庫頁:檔案都在就不提醒', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.runAsync(() => familyOnlyBank(QuizStore()));

      await tester.pumpWidget(MaterialApp(
          theme: buildAppTheme(), home: QuestionBankPage(store: QuizStore())));
      await settleIo(tester);

      expect(find.textContaining('不見了'), findsNothing);
    });

    testWidgets('出題畫面:圖片萬一讀不到,留白、不出破圖,題目文字照常', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SafeArea(
            child: QuizQuestionView(
              question: photoQuestion,
              index: 0,
              phase: QuizPhase.answering,
              imagePath: '${support.path}/q1_image.jpg',
              remainingSeconds: 12,
              totalSeconds: 15,
              selected: null,
              onAnswer: (_) {},
              onExit: () {},
            ),
          ),
        ),
      ));
      await settleIo(tester);

      expect(find.textContaining('這是誰'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    Future<void> openEditor(WidgetTester tester, QuizStore store, QuizQuestion question,
        {double width = 430}) async {
      await tester.binding.setSurfaceSize(Size(width, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => QuestionEditorPage(
                      store: store, question: question, player: _Player(), recorder: _Recorder()),
                ),
              ),
              child: const Text('打開'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('打開'));
      await tester.pumpAndSettle();
      await settleIo(tester);
    }

    ButtonStyleButton button(WidgetTester tester, String label) => tester.widget(find.ancestor(
        of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));

    testWidgets('編輯頁:360 寬「正解是」那一列不超出', (tester) async {
      final store = QuizStore();
      await tester.runAsync(() => familyOnlyBank(store));

      await openEditor(tester, store, audioQuestion, width: 360);

      expect(find.text('正解是:'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('編輯頁:標出圖片和錄音不見了;缺圖不能存,播放不給按', (tester) async {
      final store = QuizStore();
      await tester.runAsync(() async {
        await familyOnlyBank(store);
        await loseQuizMedia();
      });

      await openEditor(tester, store, bothQuestion);

      expect(find.text('圖片不見了'), findsOneWidget);
      expect(find.text('點一下重新放一張'), findsOneWidget);
      expect(find.text('錄音不見了,可以重錄'), findsOneWidget);
      expect(find.text('圖片不見了,要重新放一張'), findsOneWidget);
      expect(find.text('重錄'), findsOneWidget);
      expect(button(tester, '儲存').onPressed, isNull);
      expect(button(tester, '播放').onPressed, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('編輯頁:錄音不見了、沒重錄直接儲存,就當這題沒有錄音', (tester) async {
      final store = QuizStore();
      await tester.runAsync(() async {
        await familyOnlyBank(store);
        await loseQuizMedia();
      });

      await openEditor(tester, store, audioQuestion);
      await tester.tap(find.text('儲存'));
      await settleIo(tester);
      await tester.pumpAndSettle();

      expect(find.byType(QuestionEditorPage), findsNothing);
      final bank = await tester.runAsync(QuizStore().load);
      final saved = bank!.questions.firstWhere((question) => question.id == 'q2');
      expect(saved.audioFile, isNull);
      expect(bank.audioMissing(saved), isFalse);
      expect(bank.playable.map((question) => question.id), contains('q2'));
    });
  });

  group('家中尋寶', () {
    Future<TreasureBankStore> treasureWithLostPhoto() async {
      final store = TreasureBankStore(support: () async => support);
      await store.save(const SavedTreasure(id: 'a', name: '老相機', look: '黑色皮套'),
          photo: Uint8List.fromList([1, 2, 3]));
      await store.save(const SavedTreasure(id: 'b', name: '扇子'));
      await Directory('${support.path}/ai/treasures').delete(recursive: true);
      return store;
    }

    test('照片不見了:寶物照樣讀得到、抽得到,平安要的名稱和樣子都在', () async {
      final store = await treasureWithLostPhoto();

      final bank = await store.load();
      final camera = bank.byId('a')!;
      expect(camera.photoFile, 'a.jpg');
      expect(await store.photo(camera), isNull);
      expect(bank.draw().map((treasure) => treasure.name), containsAll(['老相機', '扇子']));
    });

    testWidgets('題庫頁標出照片不見了;修改時提示可以重拍,不拍直接存就不再標', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = (await tester.runAsync(treasureWithLostPhoto))!;

      await tester.pumpWidget(MaterialApp(home: TreasureBankPage(store: store)));
      await settleIo(tester);

      expect(find.text('照片不見了'), findsOneWidget, reason: '只有老相機有照片');
      expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);

      await tester.tap(find.text('老相機'));
      await tester.pumpAndSettle();
      await settleIo(tester);
      expect(find.text('照片不見了,可以重拍或從相簿選,不拍也能照樣尋寶'), findsOneWidget);

      await tester.tap(find.text('存進題庫'));
      await settleIo(tester);
      await tester.pumpAndSettle();
      await settleIo(tester);

      final camera = (await tester.runAsync(store.load))!.byId('a')!;
      expect(camera.photoFile, isNull);
      expect(camera.look, '黑色皮套');
      expect(find.text('照片不見了'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
