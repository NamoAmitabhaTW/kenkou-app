import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/game_settings.dart';
import 'package:futuremode2026/features/pacman/ui/game_page.dart';
import 'package:futuremode2026/features/pacman/ui/maze_painter.dart';
import 'package:futuremode2026/features/tetris/ui/tetris_page.dart';
import 'package:futuremode2026/features/tetris/ui/tetris_painter.dart';

import 'support/layouts.dart';
import 'support/memory_activity_log.dart';

void main() {
  Future<void> boot(WidgetTester tester, Size size, Widget page) async {
    useScreen(tester, size);
    await tester.pumpWidget(appFrame(page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Rect boardOf(WidgetTester tester) => tester.getRect(find.byWidgetPredicate((widget) =>
      widget is CustomPaint && (widget.painter is TetrisPainter || widget.painter is MazePainter)));

  final tetris = TetrisPage(
      fallSeconds: 3, limitSeconds: 180, activityLog: MemoryActivityLog());

  for (final (size, minWidth) in const [(Size(820, 1180), 410.0), (Size(1024, 1366), 520.0)]) {
    testWidgets('俄羅斯方塊 ${size.width.toInt()}×${size.height.toInt()}:盤面放大,十字的字還是夠大',
        (tester) async {
      await boot(tester, size, tetris);
      expect(boardOf(tester).width, greaterThanOrEqualTo(minWidth));
      expect(tester.getRect(find.text('怕')).height, greaterThanOrEqualTo(44),
          reason: '要念的字不能比改之前小太多(原本 54)');
      final label = tester.getRect(find.text('向左'));
      final word = tester.getRect(find.text('怕'));
      expect(label.left, greaterThan(word.right), reason: '字和說明左右並排');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('手機、平板橫放、小精靈不變:字和說明上下排', (tester) async {
    for (final size in const [Size(390, 844), Size(1366, 1024)]) {
      await boot(tester, size, tetris);
      expect(tester.getRect(find.text('向左')).top,
          greaterThan(tester.getRect(find.text('怕')).bottom), reason: '$size');
    }
    await boot(tester, const Size(820, 1180),
        PacmanGamePage(settings: const GameSettings(monsterCount: 0)));
    expect(tester.getRect(find.text('往左')).top,
        greaterThan(tester.getRect(find.text('怕')).bottom));
  });
}
