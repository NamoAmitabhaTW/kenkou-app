import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/pingan_image.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/ui/pause_overlay.dart';
import 'package:futuremode2026/features/kenkou/ui/session_page.dart';

import 'support/face_frames.dart';
import 'support/fake_kenkou_devices.dart';
import 'support/layouts.dart';
import 'support/memory_activity_log.dart';

void main() {
  group('休息畫面', () {
    Future<void> pumpOverlay(WidgetTester tester,
        {DateTime Function()? now, VoidCallback? onResume, VoidCallback? onEnd}) {
      final pausedAt = DateTime(2026, 10, 23, 9);
      return tester.pumpWidget(appFrame(Scaffold(
        body: PauseOverlay(
          pausedAt: pausedAt,
          now: now ?? () => pausedAt.add(const Duration(seconds: 80)),
          resumeText: '舌頭用力頂住左邊臉頰',
          onResume: onResume ?? () {},
          onEnd: onEnd ?? () {},
        ),
      )));
    }

    for (final entry in kLayoutSizes.entries) {
      testWidgets('${entry.key}:放得下(字級 100%、200%)', (tester) async {
        for (final textScale in [1.0, 2.0]) {
          useScreen(tester, entry.value, textScale: textScale);
          await pumpOverlay(tester);
          expect(tester.takeException(), isNull, reason: '字級 $textScale');
          expect(find.text('休息一下'), findsOneWidget);
          expect(find.text('繼續'), findsOneWidget);
          expect(find.text('今天先到這裡'), findsOneWidget);
          expect(find.text('已經休息 1 分 20 秒'), findsOneWidget);
          expect(find.text('舌頭用力頂住左邊臉頰'), findsOneWidget);
        }
      });
    }

    testWidgets('手機橫放太矮:不放平安的圖;平板直放有', (tester) async {
      useScreen(tester, kLayoutSizes['手機橫放']!);
      await pumpOverlay(tester);
      expect(find.byType(PinganImage), findsNothing);

      useScreen(tester, kLayoutSizes['平板直放']!);
      await pumpOverlay(tester);
      expect(find.byType(PinganImage), findsOneWidget);
    });

    testWidgets('每秒更新已經休息多久;按鍵接到繼續和結束', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      var now = DateTime(2026, 10, 23, 9, 0, 5);
      var resumed = 0;
      var ended = 0;
      await pumpOverlay(tester,
          now: () => now, onResume: () => resumed++, onEnd: () => ended++);
      expect(find.text('已經休息 5 秒'), findsOneWidget);

      now = now.add(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('已經休息 1 分 6 秒'), findsOneWidget);

      await tester.tap(find.text('繼續'));
      await tester.tap(find.text('今天先到這裡'));
      expect((resumed, ended), (1, 1));
    });
  });

  group('健口操頁面', () {
    late FakeKenkouDevices fakeDevices;
    late FakeClock clock;

    Future<void> openPage(WidgetTester tester) async {
      fakeDevices = FakeKenkouDevices();
      clock = FakeClock();
      useScreen(tester, kLayoutSizes['手機直放']!);
      await tester.pumpWidget(appFrame(const Scaffold(body: Text('首頁'))));
      tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute(
        builder: (_) => KenkouSessionPage(
          settings: const KenkouSettings(),
          devices: fakeDevices.devices,
          preview: const ColoredBox(color: Colors.grey),
          log: MemoryActivityLog(),
          now: clock.call,
        ),
      ));
      await tester.pump(const Duration(milliseconds: 500));
      for (var i = 0; i < 70; i++) {
        clock.advance(const Duration(milliseconds: 100));
        fakeDevices.camera.emit(contourFrame());
      }
      await tester.pump();
    }

    testWidgets('按「休息一下」出現休息畫面;按「繼續」回到動作', (tester) async {
      await openPage(tester);
      expect(find.text('跳過這個動作'), findsOneWidget);

      await tester.tap(find.text('休息一下'));
      await tester.pump();
      expect(find.byType(PauseOverlay), findsOneWidget);
      expect(find.text('嘴唇往前噘起'), findsWidgets, reason: '寫出回來要做什麼');

      await tester.tap(find.text('繼續'));
      await tester.pump();
      expect(find.byType(PauseOverlay), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('App 到背景自動休息一下,回來停在休息畫面', (tester) async {
      await openPage(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byType(PauseOverlay), findsNothing, reason: '只是拉下通知列不算');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(PauseOverlay), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('休息畫面按「今天先到這裡」:離開頁面', (tester) async {
      await openPage(tester);
      await tester.tap(find.text('休息一下'));
      await tester.pump();

      await tester.tap(find.text('今天先到這裡'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(KenkouSessionPage), findsNothing);
      expect(find.text('首頁'), findsOneWidget);
    });
  });
}
