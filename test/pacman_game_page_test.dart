import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/permission_guide.dart';
import 'package:futuremode2026/core/voice/cloud_speech_stream.dart';
import 'package:futuremode2026/features/pacman/domain/maze_game.dart';
import 'package:futuremode2026/features/pacman/ui/game_page.dart';
import 'package:futuremode2026/features/pacman/ui/maze_painter.dart';
import 'package:futuremode2026/core/game_settings.dart';
import 'package:futuremode2026/core/history/activity_record.dart';

import 'support/memory_activity_log.dart';

Finder textWithoutBreaks(String text) => find.byWidgetPredicate(
    (widget) => widget is Text && widget.data?.replaceAll('\n', '') == text);

void main() {
  const record = MethodChannel('com.llfbandit.record/messages');
  var connections = 0;
  setUp(() {
    connections = 0;
    debugSpeechStreamOverride = () {
      connections++;
      throw StateError('沒有麥克風就不該連線');
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(record,
            (call) async => call.method == 'hasPermission' ? false : null);
  });
  tearDown(() {
    debugSpeechStreamOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(record, null);
  });

  Future<void> pumpFor(WidgetTester tester, double seconds) async {
    const frame = Duration(milliseconds: 16);
    for (var i = 0; i < (seconds * 1000 / frame.inMilliseconds).ceil(); i++) {
      await tester.pump(frame);
    }
  }

  Future<void> boot(WidgetTester tester, {int gameSeconds = 30}) async {
    await tester.pumpWidget(MaterialApp(
      home: PacmanGamePage(
          settings: GameSettings(gameSeconds: gameSeconds, monsterCount: 0)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('沒給麥克風權限:提示用手指滑,而且不去連雲端', (tester) async {
    await boot(tester);
    expect(textWithoutBreaks('麥克風沒有打開，請用手指滑動操控'), findsOneWidget);
    expect(connections, 0);
  });

  testWidgets('沒設定語音辨識服務:不開麥克風、不問權限、不連線,安靜改用手指', (tester) async {
    debugSpeechStreamOverride = null;
    debugSpeechStreamUrl = '';
    addTearDown(() => debugSpeechStreamUrl = null);
    debugMicPermissionGuideOverride = null;
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(record, (call) async {
      calls.add(call.method);
      return call.method == 'hasPermission' ? false : null;
    });

    await boot(tester);
    expect(textWithoutBreaks('請用手指滑動操控'), findsOneWidget);
    expect(find.textContaining('語音辨識'), findsNothing, reason: '不顯示連不上之類的字');
    expect(find.textContaining('位址'), findsNothing);
    expect(find.text('到設定打開麥克風'), findsNothing);
    expect(calls, isEmpty, reason: '沒有碰錄音套件(不會跳權限詢問)');
    expect(connections, 0);

    await pumpFor(tester, 3.1);
    expect(find.text('要開始囉！'), findsNothing, reason: '照常倒數、開始玩');
  });

  testWidgets('沒給麥克風權限:開局前跳說明,按「先用手指玩」就關掉、改用手指', (tester) async {
    debugMicPermissionGuideOverride = null;
    await boot(tester);
    expect(find.text('到設定打開麥克風'), findsOneWidget);

    await tester.ensureVisible(find.text('先用手指玩'));
    await tester.pump();
    await tester.tap(find.text('先用手指玩'));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('到設定打開麥克風'), findsNothing);
    expect(textWithoutBreaks('麥克風沒有打開，請用手指滑動操控'), findsOneWidget);
    expect(connections, 0);
  });

  testWidgets('倒數完會自己開始,不會停在「3」', (tester) async {
    await boot(tester);
    expect(find.text('要開始囉！'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    await pumpFor(tester, 1.1);
    expect(find.text('2'), findsOneWidget, reason: '倒數要真的在動');

    await pumpFor(tester, 2.2);
    expect(find.text('要開始囉！'), findsNothing, reason: '倒數完就直接開始');
  });

  testWidgets('開場倒數的時候,遊戲計時還不能開始扣', (tester) async {
    await boot(tester);
    expect(find.text('30'), findsOneWidget);
    await pumpFor(tester, 2.0);
    expect(find.text('要開始囉！'), findsOneWidget);
    expect(find.text('30'), findsOneWidget, reason: '還沒開始玩就不該扣秒數');
  });

  testWidgets('開始之後倒數計時會往下跑', (tester) async {
    await boot(tester);
    await pumpFor(tester, 3.1);
    expect(find.text('30'), findsOneWidget);
    await pumpFor(tester, 2.0);
    expect(find.text('28'), findsOneWidget);
  });

  testWidgets('按十字上的格子,小精靈會往那邊走', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await boot(tester);
    await pumpFor(tester, 3.1);

    MazeGame game() => (tester
            .widget<CustomPaint>(find.byWidgetPredicate(
                (widget) => widget is CustomPaint && widget.painter is MazePainter))
            .painter as MazePainter)
        .game;
    final startX = game().x;
    await tester.tap(find.text(MoveDirection.left.word));
    await pumpFor(tester, 1);
    expect(game().x, lessThan(startX), reason: '按「怕」要往左走');

    final leftX = game().x;
    await tester.tap(find.text(MoveDirection.right.word));
    await pumpFor(tester, 1);
    expect(game().x, greaterThan(leftX), reason: '按「踏」要往右走');
  });

  testWidgets('時間到會跳出結算', (tester) async {
    await boot(tester, gameSeconds: 10);
    await pumpFor(tester, 3.1 + 10.2);
    expect(find.text('時間到！'), findsOneWidget);
    expect(find.text('再玩一次'), findsOneWidget);
  });

  testWidgets('窄螢幕上四個方向的提示都在,而且沒有被擠爆', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await boot(tester);
    for (final direction in MoveDirection.values) {
      expect(find.text(direction.word), findsOneWidget);
      expect(find.text(direction.short), findsOneWidget);
    }
    expect(tester.takeException(), isNull, reason: '排版不能溢出');

    for (final direction in MoveDirection.values) {
      final box = tester.getRect(find.text(direction.short));
      expect(box.right, lessThanOrEqualTo(390),
          reason: '${direction.short} 被切掉了');
      expect(box.left, greaterThanOrEqualTo(0));
    }
  });

  group('活動紀錄', () {
    Future<MemoryActivityLog> play(WidgetTester tester, {int gameSeconds = 30}) async {
      final log = MemoryActivityLog();
      await tester.pumpWidget(MaterialApp(
        home: PacmanGamePage(
            settings: GameSettings(gameSeconds: gameSeconds, monsterCount: 0),
            activityLog: log),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      return log;
    }

    testWidgets('時間到:這一局記一筆(分數、吃到幾顆金幣)', (tester) async {
      final log = await play(tester, gameSeconds: 1);
      await pumpFor(tester, 3.2);
      expect(log.records, isEmpty, reason: '倒數中還沒開始');

      await pumpFor(tester, 1.2);

      final record = log.records.single;
      expect(record.type, ActivityType.pacman);
      expect(record.finished, isTrue);
      expect(record.details['coins'], isA<int>());
      await tester.pumpWidget(const SizedBox());
      expect(log.records, hasLength(1));
    });

    testWidgets('倒數完、玩到一半離開:記一筆中途結束的;倒數中離開不記', (tester) async {
      var log = await play(tester);
      await pumpFor(tester, 3.5);
      await tester.pumpWidget(const SizedBox());
      expect(log.records.single.finished, isFalse);

      log = await play(tester);
      await pumpFor(tester, 1);
      await tester.pumpWidget(const SizedBox());
      expect(log.records, isEmpty);
    });
  });
}
