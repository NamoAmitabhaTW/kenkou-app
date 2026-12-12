import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/game_settings.dart';
import 'package:futuremode2026/core/storage/app_database.dart';
import 'package:futuremode2026/core/ui/kit/voice_cross.dart';
import 'package:futuremode2026/features/pacman/data/settings_store.dart';
import 'package:futuremode2026/features/pacman/ui/game_page.dart';
import 'package:futuremode2026/features/rhythm/ui/song_selection_page.dart';
import 'package:futuremode2026/features/tetris/ui/tetris_page.dart';
import 'package:futuremode2026/games_home_page.dart';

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

  const sizes = <String, Size>{
    '窄手機 360×740': Size(360, 740),
    '手機 390×844': Size(390, 844),
    '平板直放 1024×1366': Size(1024, 1366),
    '平板橫放 1366×1024': Size(1366, 1024),
  };

  Future<void> pumpFor(WidgetTester tester, double seconds) async {
    const frame = Duration(milliseconds: 16);
    for (var i = 0; i < (seconds * 1000 / frame.inMilliseconds).ceil(); i++) {
      await tester.pump(frame);
    }
  }

  Future<void> closeRotateHint(WidgetTester tester) async {
    final okButton = find.text('知道了');
    if (okButton.evaluate().isEmpty) return;
    await tester.tap(okButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> bootPacman(WidgetTester tester, {int gameSeconds = 30}) async {
    await tester.pumpWidget(
      appFrame(
        PacmanGamePage(
          settings: GameSettings(gameSeconds: gameSeconds),
          activityLog: MemoryActivityLog(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await closeRotateHint(tester);
  }

  Future<void> bootTetris(WidgetTester tester, {int? limitSeconds = 180}) async {
    await tester.pumpWidget(
      appFrame(TetrisPage(
          fallSeconds: 3, limitSeconds: limitSeconds, activityLog: MemoryActivityLog())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await closeRotateHint(tester);
  }

  Finder keyCell(String word) => find
      .ancestor(of: find.text(word), matching: find.byType(AnimatedContainer))
      .first;

  bool isHeard(WidgetTester tester, String word) =>
      ((tester.widget<AnimatedContainer>(keyCell(word)).decoration)
              as BoxDecoration)
          .color ==
      VoiceCross.heardFill;

  void expectCrossPositions(
    WidgetTester tester, {
    required String up,
    required String left,
    required String right,
    required String down,
  }) {
    final upCenter = tester.getCenter(find.text(up));
    final leftCenter = tester.getCenter(find.text(left));
    final rightCenter = tester.getCenter(find.text(right));
    final downCenter = tester.getCenter(find.text(down));
    expect(upCenter.dy, lessThan(leftCenter.dy), reason: '$up 在 $left 上面');
    expect(leftCenter.dy, closeTo(rightCenter.dy, 1), reason: '$left、$right 同一列');
    expect(downCenter.dy, greaterThan(leftCenter.dy), reason: '$down 在下面');
    expect(leftCenter.dx, lessThan(upCenter.dx), reason: '$left 在左');
    expect(upCenter.dx, closeTo(downCenter.dx, 1), reason: '$up、$down 同一欄');
    expect(rightCenter.dx, greaterThan(upCenter.dx), reason: '$right 在右');
  }

  void expectInsideScreen(WidgetTester tester, Finder finder, Size size) {
    final rect = tester.getRect(finder);
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(size.width));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(size.height));
  }

  group('小遊戲首頁', () {
    for (final entry in sizes.entries) {
      testWidgets('${entry.key}:五張卡片都在,沒有溢出', (tester) async {
        useScreen(tester, entry.value);
        await tester.pumpWidget(appFrame(const GamesHomePage()));
        await tester.pumpAndSettle();

        expect(find.text('小遊戲'), findsOneWidget);
        for (final title in ['跟著音樂動一動', '快問快答', '小精靈吃金幣', '俄羅斯方塊', '尪仔標']) {
          expect(find.text(title), findsOneWidget);
        }
        expect(find.byIcon(Icons.play_arrow_rounded), findsNWidgets(5));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('副標:平板寫「挑一個來玩」,手機只寫前半', (tester) async {
      useScreen(tester, sizes.values.first);
      await tester.pumpWidget(appFrame(const GamesHomePage()));
      await tester.pumpAndSettle();
      expect(find.text('動動身體、動動腦'), findsOneWidget);

      useScreen(tester, sizes.values.elementAt(2));
      await tester.pumpWidget(appFrame(const GamesHomePage()));
      await tester.pumpAndSettle();
      expect(find.text('動動身體、動動腦，挑一個來玩'), findsOneWidget);
    });

    testWidgets('時間膠囊讀設定:預設值', (tester) async {
      useScreen(tester, sizes.values.elementAt(2));
      await tester.pumpWidget(appFrame(const GamesHomePage()));
      await tester.pumpAndSettle();

      expect(find.text('約 2 分鐘'), findsOneWidget);
      expect(find.text('5 題'), findsOneWidget);
      expect(find.text('30 秒'), findsOneWidget);
      expect(find.text('3 分鐘'), findsOneWidget);
    });

    testWidgets('時間膠囊讀設定:俄羅斯方塊不限時', (tester) async {
      await tester.runAsync(
        () => const GameSettingsStore().save(
          const GameSettings(tetrisUnlimited: true),
        ),
      );
      useScreen(tester, sizes.values.elementAt(2));
      await tester.pumpWidget(appFrame(const GamesHomePage()));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();

      expect(find.text('不限時'), findsOneWidget);
    });

    testWidgets('時間膠囊讀設定:快問快答每輪題數、小精靈秒數', (tester) async {
      await tester.runAsync(() async {
        await AppDatabase.shared.writeKv(KvKeys.quiz, {
          'questionsPerRound': 8,
          'secondsPerQuestion': 15,
        });
        await const GameSettingsStore().save(
          const GameSettings(gameSeconds: 90),
        );
      });
      useScreen(tester, sizes.values.elementAt(2));
      await tester.pumpWidget(appFrame(const GamesHomePage()));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();

      expect(find.text('8 題'), findsOneWidget);
      expect(find.text('1 分 30 秒'), findsOneWidget);
    });

    testWidgets('整張卡片都能點,不只播放圓鈕', (tester) async {
      useScreen(tester, sizes.values.elementAt(2));
      await tester.pumpWidget(appFrame(const GamesHomePage()));
      await tester.pumpAndSettle();

      final card = find
          .ancestor(of: find.text('跟著音樂動一動'), matching: find.byType(InkWell))
          .first;
      await tester.tapAt(tester.getTopLeft(card) + const Offset(12, 12));
      await tester.pumpAndSettle();
      expect(find.byType(SongSelectionPage), findsOneWidget);
    });
  });

  group('小精靈', () {
    for (final entry in sizes.entries) {
      testWidgets('${entry.key}:倒數、遊戲中都沒有溢出,十字四格位置對', (tester) async {
        useScreen(tester, entry.value);
        await bootPacman(tester);

        expect(find.text('要開始囉！'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('結束'), findsOneWidget);
        expect(find.text('還剩'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '倒數畫面溢出');

        await pumpFor(tester, 3.3);
        expect(find.text('要開始囉！'), findsNothing);
        expectCrossPositions(tester, up: '啦', left: '怕', right: '踏', down: '卡');
        for (final word in ['啦', '怕', '踏', '卡']) {
          expectInsideScreen(tester, find.text(word), entry.value);
        }
        expect(find.text('聽到了'), findsNothing);
        expect(tester.takeException(), isNull, reason: '遊戲中畫面溢出');
      });
    }

    testWidgets('聽到的方向整格變黃、出現「聽到了」(用滑動代替念)', (tester) async {
      useScreen(tester, sizes.values.first);
      await bootPacman(tester);
      await pumpFor(tester, 3.3);

      final maze = find.byWidgetPredicate(
        (widget) => widget is GestureDetector && widget.onPanEnd != null,
      );
      final moves = {
        '踏': const Offset(300, 0),
        '怕': const Offset(-300, 0),
        '啦': const Offset(0, -300),
        '卡': const Offset(0, 300),
      };
      for (final move in moves.entries) {
        await tester.fling(maze, move.value, 1500);
        await tester.pump(const Duration(milliseconds: 16));
        expect(isHeard(tester, move.key), isTrue, reason: '${move.key} 要變黃');
        expect(find.text('聽到了'), findsOneWidget);
        for (final other in moves.keys.where((key) => key != move.key)) {
          expect(isHeard(tester, other), isFalse);
        }
        await pumpFor(tester, 1);
        expect(find.text('聽到了'), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });

    for (final entry in sizes.entries) {
      testWidgets('${entry.key}:結算有獎牌、成績和兩個按鈕', (tester) async {
        useScreen(tester, entry.value);
        await bootPacman(tester, gameSeconds: 1);
        await pumpFor(tester, 3.2 + 1.5);

        expect(find.text('時間到！'), findsOneWidget);
        expect(find.text('顆金幣'), findsOneWidget);
        expect(find.text('吃到金幣'), findsOneWidget);
        expect(find.text('分數'), findsOneWidget);
        expect(find.text('再玩一次'), findsOneWidget);
        expect(find.text('回小遊戲'), findsOneWidget);
        expect(find.text('回小遊戲').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '結算畫面溢出');
      });
    }

    testWidgets('結算的「回小遊戲」回到上一頁', (tester) async {
      useScreen(tester, sizes.values.first);
      await tester.pumpWidget(
        appFrame(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PacmanGamePage(
                      settings: const GameSettings(gameSeconds: 1),
                      activityLog: MemoryActivityLog(),
                    ),
                  ),
                ),
                child: const Text('進遊戲'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('進遊戲'));
      await tester.pump();
      await pumpFor(tester, 0.5 + 3.2 + 1.5);
      await tester.tap(find.text('回小遊戲'));
      await pumpFor(tester, 0.6);
      expect(find.text('進遊戲'), findsOneWidget);
    });
  });

  group('俄羅斯方塊', () {
    for (final entry in sizes.entries) {
      testWidgets('${entry.key}:遊戲中沒有溢出,十字四格位置對', (tester) async {
        useScreen(tester, entry.value);
        await bootTetris(tester);

        expect(find.text('結束'), findsOneWidget);
        expect(find.text('結算'), findsNothing, reason: '限時的時間到會自動結算');
        expect(find.text('分數'), findsOneWidget);
        expect(find.text('3:00'), findsOneWidget);
        expectCrossPositions(tester, up: '啦', left: '怕', right: '踏', down: '卡');
        for (final word in ['啦', '怕', '踏', '卡']) {
          expectInsideScreen(tester, find.text(word), entry.value);
        }
        expect(find.text('旋轉'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '遊戲中畫面溢出');
      });
    }

    testWidgets('按到的格子整格變黃、出現「聽到了」', (tester) async {
      useScreen(tester, sizes.values.first);
      await bootTetris(tester);

      for (final word in ['踏', '怕', '卡', '啦']) {
        await tester.tap(find.text(word));
        await tester.pump(const Duration(milliseconds: 16));
        expect(isHeard(tester, word), isTrue, reason: '$word 要變黃');
        expect(find.text('聽到了'), findsOneWidget);
        await pumpFor(tester, 1);
        expect(find.text('聽到了'), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });

    for (final entry in sizes.entries) {
      testWidgets('${entry.key}:不限時才有「結算」,同一列放得下', (tester) async {
        useScreen(tester, entry.value);
        await bootTetris(tester, limitSeconds: null);

        expect(find.text('結束'), findsOneWidget);
        expect(find.text('結算'), findsOneWidget);
        expectInsideScreen(tester, find.text('結算'), entry.value);
        expect(tester.takeException(), isNull, reason: '遊戲中畫面溢出');
      });

      testWidgets('${entry.key}:結算有獎牌、消掉幾列和兩個按鈕', (tester) async {
        useScreen(tester, entry.value);
        await bootTetris(tester, limitSeconds: null);
        await tester.tap(find.text('結算'));
        await tester.pump();

        expect(find.text('這局結束'), findsOneWidget);
        expect(find.text('消掉 0 列'), findsOneWidget);
        expect(find.text('再玩一次'), findsOneWidget);
        expect(find.text('回小遊戲'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '結算畫面溢出');
      });
    }
  });

  group('手機字級 200%', () {
    const phones = {
      '窄手機 360×740': Size(360, 740),
      '手機 390×844': Size(390, 844),
    };
    for (final entry in phones.entries) {
      testWidgets('${entry.key}:首頁', (tester) async {
        useScreen(tester, entry.value, textScale: 2);
        await tester.pumpWidget(appFrame(const GamesHomePage()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('${entry.key}:小精靈倒數、遊戲中、結算', (tester) async {
        useScreen(tester, entry.value, textScale: 2);
        await bootPacman(tester, gameSeconds: 1);
        expect(tester.takeException(), isNull, reason: '倒數');
        await pumpFor(tester, 3.3);
        expect(tester.takeException(), isNull, reason: '遊戲中');
        await pumpFor(tester, 1.5);
        expect(find.text('時間到！'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '結算');
      });

      testWidgets('${entry.key}:俄羅斯方塊遊戲中、結算', (tester) async {
        useScreen(tester, entry.value, textScale: 2);
        await bootTetris(tester, limitSeconds: null);
        expect(tester.takeException(), isNull, reason: '遊戲中');
        await tester.tap(find.text('結算'));
        await tester.pump();
        expect(find.text('這局結束'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '結算');
      });
    }
  });
}
