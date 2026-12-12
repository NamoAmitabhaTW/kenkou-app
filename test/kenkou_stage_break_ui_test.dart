import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/ui/pause_overlay.dart';
import 'package:futuremode2026/features/kenkou/ui/session_controller.dart';
import 'package:futuremode2026/features/kenkou/ui/session_page.dart';
import 'package:futuremode2026/features/kenkou/ui/stage_break_view.dart';

import 'support/face_frames.dart';
import 'support/fake_kenkou_devices.dart';
import 'support/layouts.dart';
import 'support/memory_activity_log.dart';

void main() {
  const firstStage = StageBreak(
    finished: KenkouStage.lipsCheeks,
    next: KenkouStage.voice,
    nextSteps: 8,
  );

  group('段落完成頁', () {
    Future<void> pumpView(
      WidgetTester tester, {
      VoidCallback? onExit,
      VoidCallback? onRest,
      VoidCallback? onContinue,
    }) => tester.pumpWidget(
      appFrame(
        Scaffold(
          body: StageBreakView(
            stageBreak: firstStage,
            countdown: 5,
            onExit: onExit ?? () {},
            onRest: onRest ?? () {},
            onContinue: onContinue ?? () {},
          ),
        ),
      ),
    );

    void expectNoScrolling() => expect(find.byType(Scrollable), findsNothing);

    for (final MapEntry(key: name, value: size) in kLayoutSizes.entries) {
      for (final textScale in [1.0, 2.0]) {
        testWidgets('$name 字級 ${(textScale * 100).round()}%:放得下', (tester) async {
          useScreen(tester, size, textScale: textScale);
          await pumpView(tester);

          expect(find.text('第 1 段完成了！'), findsOneWidget);
          expectNoScrolling();
          expect(find.text('繼續'), findsOneWidget);
          expect(find.text('（5 秒後自動開始）'), findsOneWidget);
          expect(find.text('再休息一下'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('說做了什麼、下一段是什麼', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      await pumpView(tester);

      expect(find.text('嘴唇和臉頰都動過了，做得很好。\n喝口水、休息一下也可以。'), findsOneWidget);
      expect(find.text('下一段'), findsOneWidget);
      expect(find.text('第 2 段：發音'), findsOneWidget);
      expect(find.text('大聲說「怕、踏、卡、啦」，8 個動作'), findsOneWidget);
    });

    testWidgets('按鍵:繼續、再休息一下、結束', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      final pressed = <String>[];
      await pumpView(
        tester,
        onExit: () => pressed.add('exit'),
        onRest: () => pressed.add('rest'),
        onContinue: () => pressed.add('continue'),
      );

      await tester.tap(find.text('結束'));
      await tester.ensureVisible(find.text('再休息一下'));
      await tester.pump();
      await tester.tap(find.text('繼續'));
      await tester.tap(find.text('再休息一下'));
      expect(pressed, ['exit', 'continue', 'rest']);
    });
  });

  group('健口操頁面', () {
    late FakeKenkouDevices fakeDevices;
    late FakeClock clock;

    Future<void> openPage(WidgetTester tester, {bool speechConfigured = true}) async {
      fakeDevices = FakeKenkouDevices();
      fakeDevices.speech.isConfigured = speechConfigured;
      clock = FakeClock();
      useScreen(tester, kLayoutSizes['平板直放']!);
      await tester.pumpWidget(appFrame(const Scaffold(body: Text('首頁'))));
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute(
              builder: (_) => KenkouSessionPage(
                settings: const KenkouSettings(),
                devices: fakeDevices.devices,
                preview: const ColoredBox(color: Colors.grey),
                log: MemoryActivityLog(),
                now: clock.call,
              ),
            ),
          );
      await tester.pump(const Duration(milliseconds: 500));
      for (var i = 0; i < 70; i++) {
        clock.advance(const Duration(milliseconds: 100));
        fakeDevices.camera.emit(contourFrame());
      }
      await tester.pump();
    }

    Future<void> finishFirstStage(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('跳過這個動作'));
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    testWidgets('第一段做完出現段落完成頁;按「繼續」開始發音', (tester) async {
      await openPage(tester);
      await finishFirstStage(tester);

      expect(find.byType(StageBreakView), findsOneWidget);
      expect(find.text('跳過這個動作'), findsNothing, reason: '段落完成頁蓋住練習的畫面');

      await tester.ensureVisible(find.text('繼續'));
      await tester.pump();
      await tester.tap(find.text('繼續'));
      await tester.pump();
      expect(find.byType(StageBreakView), findsNothing);
      expect(find.text('跳過這個動作'), findsOneWidget);
      expect(fakeDevices.speech.starts.last, 'pa_8');
      expect(find.text('大聲說'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('沒設定辨識服務:發音動作一開始就寫「說一次,再按 +1」,有 +1 鍵,按了照樣算', (tester) async {
      await openPage(tester, speechConfigured: false);
      await finishFirstStage(tester);
      await tester.ensureVisible(find.text('繼續'));
      await tester.pump();
      await tester.tap(find.text('繼續'));
      await tester.pump();

      expect(find.text('說一次,再按 +1'), findsOneWidget);
      expect(find.text('大聲說'), findsNothing);
      expect(find.textContaining('位址'), findsNothing);
      expect(find.textContaining('語音辨識'), findsNothing);
      expect(fakeDevices.speech.starts, isEmpty);
      expect(fakeDevices.mic.starts, 0);

      await tester.tap(find.text('+1'));
      await tester.pump();
      expect(find.text('1 / 8 次'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('按「再休息一下」:休息畫面蓋在上面,繼續之後開始發音', (tester) async {
      await openPage(tester);
      await finishFirstStage(tester);

      await tester.ensureVisible(find.text('再休息一下'));
      await tester.pump();
      await tester.tap(find.text('再休息一下'));
      await tester.pump();
      expect(find.byType(PauseOverlay), findsOneWidget);
      expect(find.text('大聲說「怕」'), findsWidgets, reason: '休息畫面寫回來要做什麼');

      await tester.pump(const Duration(seconds: 20));
      expect(find.byType(PauseOverlay), findsOneWidget, reason: '休息時不會自己開始');

      await tester.tap(find.descendant(of: find.byType(PauseOverlay), matching: find.text('繼續')));
      await tester.pump();
      expect(find.byType(PauseOverlay), findsNothing);
      expect(find.byType(StageBreakView), findsNothing);
      expect(fakeDevices.speech.starts.last, 'pa_8');
      expect(find.text('大聲說'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
