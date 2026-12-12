import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/kenkou/domain/exit_text.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/ui/exit_dialog.dart';
import 'package:futuremode2026/features/kenkou/ui/pause_overlay.dart';
import 'package:futuremode2026/features/kenkou/ui/session_page.dart';

import 'support/face_frames.dart';
import 'support/fake_kenkou_devices.dart';
import 'support/layouts.dart';
import 'support/memory_activity_log.dart';

void main() {
  group('字', () {
    test('做了幾個;沒做也不說沒做', () {
      expect(ExitText.message(0), '今天先休息也沒關係。');
      expect(ExitText.message(2), '已經做了 2 個動作，\n做到這裡也很好。');
    });

    test('先結束會留下什麼', () {
      expect(ExitText.note(completedSteps: 5), '先結束的話，做到這裡的練習會記下來');
      expect(ExitText.note(completedSteps: 0), '先結束的話，這次不會記下來');
    });
  });

  group('對話框', () {
    late List<ExitChoice?> chosen;

    Future<void> open(
      WidgetTester tester, {
      bool canRest = true,
      int completedSteps = 2,
    }) async {
      chosen = [];
      await tester.pumpWidget(
        appFrame(
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () async => chosen.add(
                    await showExitDialog(
                      context,
                      completedSteps: completedSteps,
                      canRest: canRest,
                    ),
                  ),
                  child: const Text('打開'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打開'));
      await tester.pumpAndSettle();
    }

    for (final MapEntry(key: name, value: size) in kLayoutSizes.entries) {
      for (final textScale in [1.0, 2.0]) {
        testWidgets('$name 字級 ${(textScale * 100).round()}%:放得下', (tester) async {
          useScreen(tester, size, textScale: textScale);
          await open(tester);

          expect(find.text('今天先到這裡嗎？'), findsOneWidget);
          for (final label in ['繼續做', '休息一下', '先結束']) {
            await tester.ensureVisible(find.text(label));
            expect(find.text(label), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('三個鍵各回傳自己的選擇;點外面當作繼續做', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      for (final (label, choice) in [
        ('繼續做', ExitChoice.keepGoing),
        ('休息一下', ExitChoice.rest),
        ('先結束', ExitChoice.end),
      ]) {
        await open(tester);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(chosen, [choice], reason: label);
      }

      await open(tester);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(chosen, [null]);
    });

    testWidgets('說明:做了動作寫練習會記下來;一個都沒做寫不會記', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      await open(tester);
      expect(find.text('先結束的話，做到這裡的練習會記下來'), findsOneWidget);
      expect(find.textContaining('影片'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await open(tester, completedSteps: 0);
      expect(find.text('先結束的話，這次不會記下來'), findsOneWidget);
    });

    testWidgets('相機還在開(不能休息):不放「休息一下」', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      await open(tester, canRest: false);
      expect(find.text('休息一下'), findsNothing);
      expect(find.text('先結束'), findsOneWidget);
    });
  });

  group('健口操頁面', () {
    late FakeKenkouDevices fakeDevices;
    late FakeClock clock;

    Future<void> openPage(WidgetTester tester) async {
      fakeDevices = FakeKenkouDevices();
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

    Future<void> tapEnd(WidgetTester tester) async {
      await tester.tap(find.text('結束'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ExitDialog), findsOneWidget);
    }

    testWidgets('繼續做:關掉對話框,接著做', (tester) async {
      await openPage(tester);
      await tapEnd(tester);
      await tester.tap(find.text('繼續做'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(ExitDialog), findsNothing);
      expect(find.byType(PauseOverlay), findsNothing);
      expect(find.text('跳過這個動作'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('休息一下:出現休息畫面', (tester) async {
      await openPage(tester);
      await tapEnd(tester);
      await tester.tap(find.text('休息一下').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(ExitDialog), findsNothing);
      expect(find.byType(PauseOverlay), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('先結束(還沒做動作):說明這次不會記下來,離開頁面', (tester) async {
      await openPage(tester);
      await tapEnd(tester);
      expect(find.text('先結束的話，這次不會記下來'), findsOneWidget);
      await tester.tap(find.text('先結束'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(KenkouSessionPage), findsNothing);
    });
  });
}
