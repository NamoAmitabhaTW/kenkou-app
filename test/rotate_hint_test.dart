import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/kit/rotate_hint.dart';
import 'package:futuremode2026/core/voice/cloud_speech_stream.dart';
import 'package:futuremode2026/core/game_settings.dart';
import 'package:futuremode2026/features/pacman/ui/game_page.dart';
import 'package:futuremode2026/features/tetris/ui/tetris_page.dart';

import 'support/layouts.dart';
import 'support/memory_activity_log.dart';

void main() {
  const hint = '把平板轉成橫的，場地更大';

  Future<void> pumpFor(WidgetTester tester, double seconds) async {
    const frame = Duration(milliseconds: 50);
    for (var i = 0; i < (seconds * 1000 / frame.inMilliseconds).ceil(); i++) {
      await tester.pump(frame);
    }
  }

  group('提示卡本身', () {
    Future<List<int>> show(WidgetTester tester, Size size) async {
      useScreen(tester, size);
      final closed = <int>[];
      await tester.pumpWidget(appFrame(
        Scaffold(body: Stack(children: [RotateHint(key: UniqueKey(), onClosed: () => closed.add(1))])),
      ));
      return closed;
    }

    testWidgets('手機、平板橫放不出現,馬上算關掉', (tester) async {
      for (final size in const [Size(390, 844), Size(1180, 820)]) {
        final closed = await show(tester, size);
        expect(find.text(hint), findsNothing);
        expect(closed, [1]);
      }
    });

    testWidgets('平板直放出現;按「知道了」關掉,只通知一次', (tester) async {
      final closed = await show(tester, const Size(820, 1180));
      expect(find.text(hint), findsOneWidget);
      expect(closed, isEmpty);
      await tester.tap(find.text('知道了'));
      await tester.pump();
      expect(find.text(hint), findsNothing);
      tester.view.physicalSize = const Size(1180, 820);
      await tester.pump();
      expect(closed, [1]);
    });

    testWidgets('轉成橫放自動關;轉回直放不再出現', (tester) async {
      final closed = await show(tester, const Size(820, 1180));
      tester.view.physicalSize = const Size(1180, 820);
      await tester.pump();
      expect(find.text(hint), findsNothing);
      expect(closed, [1]);
      tester.view.physicalSize = const Size(820, 1180);
      await tester.pump();
      expect(find.text(hint), findsNothing);
    });
  });

  group('遊戲等提示卡關掉才開始', () {
    const record = MethodChannel('com.llfbandit.record/messages');
    setUp(() {
      debugSpeechStreamOverride = () => throw StateError('沒有麥克風就不該連線');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        record,
        (call) async => call.method == 'hasPermission' ? false : null,
      );
    });
    tearDown(() {
      debugSpeechStreamOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(record, null);
    });

    final games = <String, Widget Function(MemoryActivityLog)>{
      '俄羅斯方塊': (log) => TetrisPage(fallSeconds: 3, activityLog: log),
      '吃金幣': (log) => PacmanGamePage(settings: GameSettings(monsterCount: 0), activityLog: log),
    };

    for (final MapEntry(key: name, value: page) in games.entries) {
      testWidgets('$name:平板直放跳卡,開著時不開始;按「知道了」才開始', (tester) async {
        useScreen(tester, const Size(820, 1180));
        var log = MemoryActivityLog();
        await tester.pumpWidget(appFrame(page(log)));
        await pumpFor(tester, 5);
        expect(find.text(hint), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        expect(log.records, isEmpty, reason: '卡還開著,遊戲沒開始');

        log = MemoryActivityLog();
        await tester.pumpWidget(appFrame(page(log)));
        await pumpFor(tester, 0.2);
        await tester.tap(find.text('知道了'));
        await pumpFor(tester, 4);
        expect(find.text(hint), findsNothing);
        await tester.pumpWidget(const SizedBox());
        expect(log.records, hasLength(1));
      });

      testWidgets('$name:轉成橫放提示卡自動關,遊戲開始', (tester) async {
        useScreen(tester, const Size(820, 1180));
        final log = MemoryActivityLog();
        await tester.pumpWidget(appFrame(page(log)));
        await pumpFor(tester, 0.2);
        tester.view.physicalSize = const Size(1180, 820);
        await pumpFor(tester, 4);
        expect(find.text(hint), findsNothing);
        await tester.pumpWidget(const SizedBox());
        expect(log.records, hasLength(1));
      });
    }
  });
}
