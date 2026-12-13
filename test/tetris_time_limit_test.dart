import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/game_settings.dart';
import 'package:futuremode2026/core/ui/stepper_setting_row.dart';
import 'package:futuremode2026/features/pacman/data/settings_store.dart';
import 'package:futuremode2026/features/pacman/ui/settings_sheet.dart';
import 'package:futuremode2026/features/tetris/ui/tetris_page.dart';

import 'support/layouts.dart';
import 'support/memory_activity_log.dart';

void main() {
  const record = MethodChannel('com.llfbandit.record/messages');
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          record,
          (call) async => call.method == 'hasPermission' ? false : null,
        );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(record, null);
  });

  Future<void> pumpFor(WidgetTester tester, double seconds) async {
    const frame = Duration(milliseconds: 16);
    for (var i = 0; i < (seconds * 1000 / frame.inMilliseconds).ceil(); i++) {
      await tester.pump(frame);
    }
  }

  group('設定', () {
    test('舊的設定檔沒有這兩欄:一場 3 分鐘', () {
      final settings = GameSettings.fromJson(const {'tetrisFallSeconds': 2});
      expect(settings.tetrisMinutes, 3);
      expect(settings.tetrisUnlimited, isFalse);
      expect(settings.tetrisLimitSeconds, 180);
    });

    test('新預設:念一次走 1 格、方塊 1.5 秒掉一格;整數秒照讀,不在刻度上的對齊', () {
      expect(const GameSettings().cellsPerCommand, 1);
      expect(const GameSettings().tetrisFallSeconds, 1.5);
      expect(GameSettings.fromJson(const {'tetrisFallSeconds': 3}).tetrisFallSeconds, 3.0);
      expect(GameSettings.fromJson(const {'tetrisFallSeconds': 2.3}).tetrisFallSeconds, 2.5);
      expect(GameSettings.fromJson(const {'tetrisFallSeconds': 9}).tetrisFallSeconds, 6.0);
      expect(GameSettings.fromJson(const {}).tetrisFallSeconds, 1.5);
      expect(GameSettings.fromJson(const {'cellsPerCommand': 2}).cellsPerCommand, 2,
          reason: '存過的設定照舊');
    });

    test('分鐘數夾在 1～5;存了讀回來一樣', () {
      expect(GameSettings.fromJson(const {'tetrisMinutes': 9}).tetrisMinutes, 5);
      expect(GameSettings.fromJson(const {'tetrisMinutes': 0}).tetrisMinutes, 1);

      final saved = const GameSettings()
          .copyWith(tetrisMinutes: 2, tetrisUnlimited: true);
      final loaded = GameSettings.fromJson(saved.toJson());
      expect(loaded.tetrisMinutes, 2, reason: '不限時也留著分鐘數');
      expect(loaded.tetrisUnlimited, isTrue);
      expect(loaded.tetrisLimitSeconds, isNull);
    });
  });

  group('設定選單', () {
    Future<void> openSheet(WidgetTester tester, GameSettings settings,
        {bool pacman = false}) async {
      useScreen(tester, const Size(390, 844));
      await tester.pumpWidget(appFrame(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => (pacman ? showPacmanSettingsSheet : showTetrisSettingsSheet)(
                context,
                settings: settings,
                store: const GameSettingsStore()),
            child: const Text('打開'),
          ),
        ),
      )));
      await tester.tap(find.text('打開'));
      await tester.pumpAndSettle();
      if (!pacman) {
        await tester.ensureVisible(find.text('俄羅斯方塊不限時'));
        await tester.pumpAndSettle();
      }
    }

    Finder minutesButton(IconData icon) => find.descendant(
        of: find.ancestor(
            of: find.text('俄羅斯方塊一場:'), matching: find.byType(StepperSettingRow)),
        matching: find.widgetWithIcon(IconButton, icon));

    IconButton stepButton(WidgetTester tester, IconData icon) =>
        tester.widget<IconButton>(minutesButton(icon));

    testWidgets('小精靈那列叫「小精靈時限」', (tester) async {
      await openSheet(tester, const GameSettings(), pacman: true);
      expect(find.text('小精靈時限:'), findsOneWidget);
      expect(find.text('遊戲時限:'), findsNothing);
    });

    testWidgets('按 ＋／－ 一次差 1 分鐘,到 5、1 那邊的鈕變灰', (tester) async {
      await openSheet(tester, const GameSettings(tetrisMinutes: 4));
      expect(find.text('4 分鐘'), findsOneWidget);

      await tester.tap(minutesButton(Icons.add));
      await tester.pump();
      expect(find.text('5 分鐘'), findsOneWidget);
      expect(stepButton(tester, Icons.add).onPressed, isNull);

      for (var i = 0; i < 4; i++) {
        await tester.tap(minutesButton(Icons.remove));
        await tester.pump();
      }
      expect(find.text('1 分鐘'), findsOneWidget);
      expect(stepButton(tester, Icons.remove).onPressed, isNull);
      expect(stepButton(tester, Icons.add).onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('打開「不限時」:加減鈕都變灰;關掉回到原本的分鐘數', (tester) async {
      await openSheet(tester, const GameSettings(tetrisMinutes: 2));

      await tester.tap(find.text('俄羅斯方塊不限時'));
      await tester.pump();
      expect(stepButton(tester, Icons.add).onPressed, isNull);
      expect(stepButton(tester, Icons.remove).onPressed, isNull);

      await tester.tap(find.text('俄羅斯方塊不限時'));
      await tester.pump();
      expect(find.text('2 分鐘'), findsOneWidget);
      expect(stepButton(tester, Icons.add).onPressed, isNotNull);
    });

    testWidgets('方塊多久掉一格:一次差 0.5 秒,1～6 秒', (tester) async {
      await openSheet(tester, const GameSettings(tetrisFallSeconds: 1.5));
      Finder fall(IconData icon) => find.descendant(
          of: find.ancestor(
              of: find.text('方塊多久掉一格:'), matching: find.byType(StepperSettingRow)),
          matching: find.widgetWithIcon(IconButton, icon));
      expect(find.text('1.5 秒'), findsOneWidget);

      await tester.tap(fall(Icons.add));
      await tester.pump();
      expect(find.text('2 秒'), findsOneWidget, reason: '整數不顯示成 2.0');

      await tester.tap(fall(Icons.remove));
      await tester.pump();
      await tester.tap(fall(Icons.remove));
      await tester.pump();
      expect(find.text('1 秒'), findsOneWidget);
      expect(tester.widget<IconButton>(fall(Icons.remove)).onPressed, isNull);
      final saved =
          (await tester.runAsync(() => const GameSettingsStore().load()))!;
      expect(saved.tetrisFallSeconds, 1.0);
    });

    testWidgets('改了就存', (tester) async {
      await openSheet(tester, const GameSettings());
      await tester.tap(minutesButton(Icons.add));
      await tester.pump();
      await tester.tap(find.text('俄羅斯方塊不限時'));
      await tester.pump();

      final saved =
          (await tester.runAsync(() => const GameSettingsStore().load()))!;
      expect(saved.tetrisMinutes, 4);
      expect(saved.tetrisUnlimited, isTrue);
    });
  });

  group('遊戲中', () {
    Future<MemoryActivityLog> boot(WidgetTester tester, int? limit) async {
      final log = MemoryActivityLog();
      useScreen(tester, const Size(390, 844));
      await tester.pumpWidget(appFrame(TetrisPage(
          fallSeconds: 3, limitSeconds: limit, activityLog: log)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      return log;
    }

    testWidgets('分數旁邊顯示「還剩 3:00」,一秒一秒往下數', (tester) async {
      await boot(tester, 180);
      expect(find.text('還剩'), findsOneWidget);
      expect(find.text('3:00'), findsOneWidget);

      await pumpFor(tester, 1.1);
      expect(find.text('2:59'), findsOneWidget);
    });

    testWidgets('不限時:沒有倒數', (tester) async {
      await boot(tester, null);
      expect(find.text('還剩'), findsNothing);
      await pumpFor(tester, 2);
      expect(find.text('這局結束'), findsNothing);
    });

    testWidgets('時間到:跳結算「時間到！」,記一筆玩完的', (tester) async {
      final log = await boot(tester, 2);
      expect(find.text('0:02'), findsOneWidget);

      await pumpFor(tester, 2.2);
      expect(find.text('時間到！'), findsOneWidget);
      expect(log.records.single.finished, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('限時沒有「結算」(時間到自動結算);不限時才有,按了標題是「這局結束」', (tester) async {
      await boot(tester, 180);
      expect(find.text('結算'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await boot(tester, null);
      await tester.tap(find.text('結算'));
      await tester.pump();
      expect(find.text('這局結束'), findsOneWidget);
    });
  });
}
