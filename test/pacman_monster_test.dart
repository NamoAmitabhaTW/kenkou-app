import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/game_settings.dart';
import 'package:futuremode2026/core/ui/stepper_setting_row.dart';
import 'package:futuremode2026/features/pacman/data/settings_store.dart';
import 'package:futuremode2026/features/pacman/domain/maze_game.dart';
import 'package:futuremode2026/features/pacman/ui/game_page.dart';
import 'package:futuremode2026/features/pacman/ui/settings_sheet.dart';

final _sealedLayout = [
  for (final line in kDefaultMaze)
    line.replaceFirst('P', ' ').replaceFirst('# #', '#P#'),
];

void main() {
  group('小怪獸', () {
    test('0 隻:沒有小怪獸,走法跟原本一樣', () {
      final plain = MazeGame();
      final none = MazeGame(monsterCount: 0)..turn(MoveDirection.right);
      plain.turn(MoveDirection.right);
      for (var i = 0; i < 40; i++) {
        plain.update(0.05);
        none.update(0.05);
      }
      expect(none.monsters, isEmpty);
      expect(none.caught, isFalse);
      expect(none.x, plain.x);
      expect(none.score, plain.score);
    });

    test('預設迷宮的四個角落', () {
      final corners = MazeGame().cornerCells;
      expect(corners, [(x: 1, y: 1), (x: 13, y: 1), (x: 1, y: 15), (x: 13, y: 15)]);
    });

    test('開局都在角落、不重複;最多 4 隻', () {
      for (var seed = 0; seed < 20; seed++) {
        for (var count = 1; count <= 6; count++) {
          final game = MazeGame(monsterCount: count, random: math.Random(seed));
          final places = {for (final monster in game.monsters) (x: monster.x.toInt(), y: monster.y.toInt())};
          expect(game.monsters, hasLength(math.min(count, 4)));
          expect(places, hasLength(game.monsters.length), reason: '一個角落一隻');
          expect(game.cornerCells.toSet().containsAll(places), isTrue);
        }
      }
    });

    test('開局停 3 秒才動,小精靈照樣可以走', () {
      final game = MazeGame(
          layout: _sealedLayout, monsterCount: 4, random: math.Random(1));
      final start = [for (final monster in game.monsters) (monster.x, monster.y)];
      for (var i = 0; i < 59; i++) {
        game.update(0.05);
      }
      expect([for (final monster in game.monsters) (monster.x, monster.y)], start, reason: '2.95 秒還不能動');
      expect(game.monsters.every((monster) => monster.moving == null), isTrue);
      for (var i = 0; i < 4; i++) {
        game.update(0.05);
      }
      expect([for (final monster in game.monsters) (monster.x, monster.y)], isNot(start));
    });

    test('速度是小精靈的幾倍:3 格/秒 × 0.5 → 一秒走 1.5 格', () {
      for (final speed in [0.25, 0.5, 1.0]) {
        final game = MazeGame(
          layout: _sealedLayout,
          monsterCount: 1,
          monsterSpeed: speed,
          monsterDelay: 0,
          random: math.Random(3),
        );
        final monster = game.monsters.single;
        var walked = 0.0;
        var (previousX, previousY) = (monster.x, monster.y);
        for (var i = 0; i < 20; i++) {
          game.update(0.05);
          final now = game.monsters.single;
          walked += (now.x - previousX).abs() + (now.y - previousY).abs();
          (previousX, previousY) = (now.x, now.y);
        }
        expect(walked, closeTo(3 * speed, 1e-6), reason: '速度 $speed 倍');
      }
    });

    test('亂走不會穿牆,也不會停下來', () {
      for (var seed = 0; seed < 10; seed++) {
        final game = MazeGame(
          layout: _sealedLayout,
          monsterCount: 4,
          monsterSpeed: 1,
          monsterDelay: 0,
          random: math.Random(seed),
        );
        final visited = <(int, int)>{};
        for (var i = 0; i < 1200; i++) {
          game.update(0.05);
          for (final monster in game.monsters) {
            for (final (col, row) in [
              (monster.x.floor(), monster.y.floor()),
              (monster.x.ceil(), monster.y.ceil()),
            ]) {
              expect(game.isWall(col, row), isFalse, reason: 'seed $seed 穿牆到 ($col, $row)');
            }
            visited.add((monster.x.round(), monster.y.round()));
          }
          expect(game.monsters.every((monster) => monster.moving != null), isTrue);
        }
        expect(visited.length, greaterThan(30), reason: '60 秒應該逛過大半張地圖');
      }
    });

    test('碰到小精靈就結束,分數照算,之後不再動', () {
      const layout = ['#######', '#. P..#', '#######'];
      final game = MazeGame(
          layout: layout,
          cellsPerCommand: 1,
          monsterCount: 1,
          monsterDelay: 3,
          random: math.Random(0));
      game.turn(MoveDirection.right);
      for (var i = 0; i < 20; i++) {
        game.update(0.05);
      }
      expect(game.score, kCoinScore, reason: '先吃到右邊一顆');
      expect(game.caught, isFalse, reason: '小怪獸還在停');

      for (var i = 0; i < 200 && !game.caught; i++) {
        game.update(0.05);
      }
      expect(game.caught, isTrue);
      expect(game.score, kCoinScore);
      final monster = game.monsters.single;
      final before = (game.x, game.y, monster.x, monster.y);
      game.update(1);
      expect((game.x, game.y, game.monsters.single.x, game.monsters.single.y), before);
    });
  });

  group('設定', () {
    test('預設 1 隻、0.5 倍;舊設定檔沒有這兩項就用預設', () {
      const defaults = GameSettings();
      expect(defaults.monsterCount, 1);
      expect(defaults.monsterSpeed, 0.5);
      final legacy = GameSettings.fromJson({'gameSeconds': 40});
      expect(legacy.monsterCount, 1);
      expect(legacy.monsterSpeed, 0.5);
    });

    test('存了讀回來一樣;超出範圍的夾回來、不在刻度上的對齊', () {
      final saved = const GameSettings().copyWith(monsterCount: 3, monsterSpeed: 0.75);
      final loaded = GameSettings.fromJson(saved.toJson());
      expect(loaded.monsterCount, 3);
      expect(loaded.monsterSpeed, 0.75);

      final odd = GameSettings.fromJson({'monsterCount': 9, 'monsterSpeed': 0.3});
      expect(odd.monsterCount, kMaxMonsterCount);
      expect(odd.monsterSpeed, 0.25);
      expect(GameSettings.fromJson({'monsterCount': -1, 'monsterSpeed': 3})
          .monsterSpeed, kMaxMonsterSpeed);
    });

    Finder rowButton(String label, IconData icon) => find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(StepperSettingRow)),
        matching: find.widgetWithIcon(IconButton, icon));

    Future<void> openSheet(WidgetTester tester, GameSettings settings) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showPacmanSettingsSheet(context,
                  settings: settings, store: const GameSettingsStore()),
              child: const Text('打開'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('打開'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('小怪獸速度(小精靈的幾倍):'));
      await tester.pumpAndSettle();
    }

    testWidgets('小精靈彈窗:數量 0～4 隻、速度 0.25～1 倍每次 0.25', (tester) async {
      await openSheet(tester, const GameSettings());
      expect(find.text('1 隻'), findsOneWidget);
      expect(find.text('0.5 倍'), findsOneWidget);

      await tester.tap(rowButton('小怪獸速度(小精靈的幾倍):', Icons.add));
      await tester.pump();
      expect(find.text('0.75 倍'), findsOneWidget);

      for (var i = 0; i < 5; i++) {
        await tester.tap(rowButton('小怪獸數量:', Icons.add), warnIfMissed: false);
        await tester.pump();
      }
      expect(find.text('4 隻'), findsOneWidget, reason: '最多 4 隻');
      expect(tester.takeException(), isNull);
    });

    testWidgets('0 隻時速度那列變灰', (tester) async {
      await openSheet(tester, const GameSettings(monsterCount: 0));
      final plus = tester.widget<IconButton>(rowButton('小怪獸速度(小精靈的幾倍):', Icons.add));
      expect(plus.onPressed, isNull);
      expect(tester.widget<IconButton>(rowButton('小怪獸數量:', Icons.remove)).onPressed,
          isNull, reason: '已經是 0 隻');
    });
  });

  group('遊戲畫面', () {
    const record = MethodChannel('com.llfbandit.record/messages');
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(record,
              (call) async => call.method == 'hasPermission' ? false : null);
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

    Future<void> boot(WidgetTester tester, GameSettings settings, {int seed = 0}) async {
      await tester.pumpWidget(MaterialApp(
        home: PacmanGamePage(settings: settings, random: math.Random(seed)),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('有小怪獸:開場倒數提醒「小心不要被小怪獸抓到」', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await boot(tester, const GameSettings());
      expect(find.text('小心不要被小怪獸抓到！'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('0 隻:不提醒', (tester) async {
      await boot(tester, const GameSettings(monsterCount: 0));
      expect(find.text('小心不要被小怪獸抓到！'), findsNothing);
    });

    testWidgets('被抓到:跳結算,標題「被小怪獸抓到了！」', (tester) async {
      await boot(tester,
          const GameSettings(gameSeconds: 180, monsterCount: 4, monsterSpeed: 1));
      var caught = false;
      for (var i = 0; i < 120 && !caught; i++) {
        await pumpFor(tester, 1);
        caught = find.text('被小怪獸抓到了！').evaluate().isNotEmpty;
      }
      expect(caught, isTrue);
      expect(find.text('再玩一次'), findsOneWidget);
    });
  });
}
