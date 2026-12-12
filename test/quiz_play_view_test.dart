import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/features/quiz/data/quiz_store.dart';
import 'package:futuremode2026/features/quiz/domain/question.dart';
import 'package:futuremode2026/features/quiz/ui/question_view.dart';
import 'package:futuremode2026/features/quiz/ui/play_page.dart';

import 'support/layouts.dart';
import 'support/memory_activity_log.dart';

class _Player implements AudioPlayer {
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _questions = [
  QuizQuestion(id: 'a', questionText: '早餐喝的豆漿,是用什麼做的?', optionA: '黃豆', optionB: '綠豆'),
  QuizQuestion(id: 'b', questionText: '第二題', optionA: '甲', optionB: '乙'),
];

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  late Directory support;

  setUp(() async {
    support = await Directory.systemTemp.createTemp('quiz_play_view_test');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, (_) async => support.path);
  });

  tearDown(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, null);
    if (support.existsSync()) await support.delete(recursive: true);
  });

  Widget view({
    QuizPhase phase = QuizPhase.answering,
    int? selected,
    VoidCallback? onExit,
    QuizQuestion? question,
  }) =>
      appFrame(Scaffold(
        body: SafeArea(
          child: QuizQuestionView(
            question: question ?? _questions[0],
            index: 0,
            phase: phase,
            imagePath: null,
            remainingSeconds: 12,
            totalSeconds: 15,
            selected: selected,
            onAnswer: (_) {},
            onExit: onExit ?? () {},
          ),
        ),
      ));

  group('作答畫面', () {
    for (final entry in kLayoutSizes.entries) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('${entry.key}、字級 $scale 倍:倒數、結束、題目、兩個選項都在,沒有溢出', (tester) async {
          useScreen(tester, entry.value, textScale: scale);
          await tester.pumpWidget(view());
          await tester.pump(const Duration(milliseconds: 500));

          expect(find.text('結束'), findsOneWidget);
          expect(find.text('12'), findsOneWidget);
          expect(find.textContaining('豆漿'), findsOneWidget);
          expect(find.text('黃豆'), findsOneWidget);
          expect(find.text('綠豆'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('橫放:題目在左、選項在右;直放:題目在上、選項在下', (tester) async {
      useScreen(tester, kLayoutSizes['手機橫放']!);
      await tester.pumpWidget(view());
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.getCenter(find.textContaining('豆漿')).dx, lessThan(tester.getCenter(find.text('黃豆')).dx));

      useScreen(tester, kLayoutSizes['手機直放']!);
      await tester.pumpWidget(view());
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.getCenter(find.textContaining('豆漿')).dy, lessThan(tester.getCenter(find.text('黃豆')).dy));
    });

    testWidgets('倒數只在作答中;回饋時不顯示,「結束」還在', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      await tester.pumpWidget(view());
      expect(find.text('12'), findsOneWidget);

      await tester.pumpWidget(view(phase: QuizPhase.feedback, selected: 2));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('12'), findsNothing);
      expect(find.text('結束'), findsOneWidget);
    });

    testWidgets('按「結束」就呼叫 onExit,作答中和看答案時都按得到', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      var exits = 0;
      await tester.pumpWidget(view(onExit: () => exits++));
      await tester.tap(find.text('結束'));
      expect(exits, 1);

      await tester.pumpWidget(view(phase: QuizPhase.feedback, selected: 2, onExit: () => exits++));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('結束'));
      expect(exits, 2);
    });

    testWidgets('答錯:橫條貼在題目框下緣,寫正解是幾號', (tester) async {
      for (final name in ['手機直放', '平板橫放']) {
        useScreen(tester, kLayoutSizes[name]!);
        await tester.pumpWidget(view(phase: QuizPhase.feedback, selected: 2));
        await tester.pump(const Duration(milliseconds: 600));

        final band = find.text('正確答案是 1');
        expect(band, findsOneWidget, reason: name);
        final box = find.ancestor(
            of: find.textContaining('豆漿'),
            matching: find.byWidgetPredicate((widget) => widget is Container && widget.clipBehavior == Clip.antiAlias));
        final bandBottom = tester.getBottomLeft(find.ancestor(of: band, matching: find.byType(Container)).first).dy;
        expect(tester.getBottomLeft(box.first).dy - bandBottom, inInclusiveRange(0, 2), reason: name);
        expect(tester.takeException(), isNull, reason: name);
      }
    });

    testWidgets('答對:橫條寫「答對了」', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      await tester.pumpWidget(view(phase: QuizPhase.feedback, selected: 1));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('答對了'), findsOneWidget);
    });
  });

  group('出題流程的「結束」', () {
    Future<MemoryActivityLog> openPlayPage(WidgetTester tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      final log = MemoryActivityLog();
      await tester.pumpWidget(appFrame(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => QuizPlayPage(
                  store: QuizStore(),
                  questions: _questions,
                  secondsPerQuestion: 10,
                  activityLog: log,
                  player: _Player(),
                ),
              ),
            ),
            child: const Text('回首頁了'),
          ),
        ),
      )));
      await tester.tap(find.text('回首頁了'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 2100));
      return log;
    }

    testWidgets('答過一題後按「結束」:直接回上一頁,記一筆中途結束', (tester) async {
      final log = await openPlayPage(tester);
      expect(find.text('結束'), findsOneWidget);

      await tester.tap(find.text('黃豆'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('結束'));
      await tester.pumpAndSettle();

      expect(find.byType(QuizPlayPage), findsNothing);
      expect(find.text('回首頁了'), findsOneWidget, reason: '沒有確認視窗,直接回去');
      final record = log.records.single;
      expect(record.type, ActivityType.quiz);
      expect(record.finished, isFalse);
      expect(record.done, 1);
      expect(record.total, 2);
    });

    testWidgets('一題都還沒答就按「結束」:不記', (tester) async {
      final log = await openPlayPage(tester);

      await tester.tap(find.text('結束'));
      await tester.pumpAndSettle();

      expect(find.byType(QuizPlayPage), findsNothing);
      expect(log.records, isEmpty);
    });
  });
}
