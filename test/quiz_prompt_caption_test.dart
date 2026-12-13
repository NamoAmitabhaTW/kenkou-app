import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/app_theme.dart';
import 'package:futuremode2026/features/quiz/domain/question.dart';
import 'package:futuremode2026/features/quiz/ui/question_view.dart';
import 'package:futuremode2026/features/quiz/ui/play_page.dart' show QuizPhase;

void main() {
  testWidgets('圖片題:題目文字顯示在圖片上方,手機和字級放大都不會擠爆', (tester) async {
    final temp = Directory.systemTemp.createTempSync('quiz_caption');
    addTearDown(() => temp.deleteSync(recursive: true));
    const question = QuizQuestion(
      id: 'seedr14',
      imageFile: 'seedr14-1a2b3c4d.jpg',
      questionText: '一杯珍珠奶茶 50 元，買兩杯要多少錢？',
      optionA: '150 元',
      optionB: '100 元',
      correctOption: 2,
      fromCloud: true,
    );
    File('assets/games/quiz_card.jpg').copySync('${temp.path}/${question.imageFile}');

    for (final scale in [1.0, 2.0]) {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: MediaQuery(
          data: MediaQueryData(
              size: const Size(390, 844), textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: SafeArea(
              child: QuizQuestionView(
                question: question,
                index: 0,
                phase: QuizPhase.answering,
                imagePath: '${temp.path}/${question.imageFile}',
                remainingSeconds: 12,
                totalSeconds: 15,
                selected: null,
                onAnswer: (_) {},
                onExit: () {},
              ),
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(find.textContaining('珍珠奶茶'), findsOneWidget, reason: '字級 $scale');
      expect(tester.takeException(), isNull, reason: '字級 $scale');
    }
    await tester.binding.setSurfaceSize(null);
  });
}
