import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/permission_guide.dart';
import 'package:futuremode2026/core/voice/cloud_speech_stream.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/features/tetris/ui/tetris_page.dart';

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

  testWidgets('語音用不了:提示用手指按,四個字按了都會亮起來', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
        const MaterialApp(home: TetrisPage(fallSeconds: 3)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(textWithoutBreaks('麥克風沒有打開，請用手指按「怕踏卡啦」'), findsOneWidget);
    expect(connections, 0, reason: '沒麥克風就不連線');

    for (final move in TetrisMove.values) {
      final cell = find
          .ancestor(of: find.text(move.word), matching: find.byType(AnimatedContainer))
          .first;
      Color? color() => ((tester.widget<AnimatedContainer>(cell).decoration)
              as BoxDecoration)
          .color;
      final before = color();
      await tester.tap(find.text(move.word));
      await tester.pump(const Duration(milliseconds: 16));
      expect(color(), isNot(before), reason: '${move.word} 按了要亮起來');
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }
    expect(tester.takeException(), isNull);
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
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
        const MaterialApp(home: TetrisPage(fallSeconds: 3)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(textWithoutBreaks('請用手指按「怕踏卡啦」'), findsOneWidget);
    expect(find.textContaining('語音辨識'), findsNothing, reason: '不顯示連不上之類的字');
    expect(find.textContaining('位址'), findsNothing);
    expect(find.text('到設定打開麥克風'), findsNothing);
    expect(calls, isEmpty, reason: '沒有碰錄音套件(不會跳權限詢問)');
    expect(connections, 0);
    expect(find.text('怕'), findsWidgets, reason: '手指按的四個格子在');
  });

  group('活動紀錄', () {
    Future<MemoryActivityLog> play(WidgetTester tester) async {
      final log = MemoryActivityLog();
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
          MaterialApp(home: TetrisPage(fallSeconds: 3, activityLog: log)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      return log;
    }

    testWidgets('按「結算」:這一局記一筆(分數、消掉幾列)', (tester) async {
      final log = await play(tester);
      expect(log.records, isEmpty);

      await tester.tap(find.text('結算'));
      await tester.pump();

      final record = log.records.single;
      expect(record.type, ActivityType.tetris);
      expect(record.finished, isTrue);
      expect(record.details, {'lines': 0, 'toppedOut': false});
      await tester.pumpWidget(const SizedBox());
      expect(log.records, hasLength(1), reason: '離開時不會再記一次');
    });

    testWidgets('玩到一半離開:記一筆中途結束的', (tester) async {
      final log = await play(tester);

      await tester.pumpWidget(const SizedBox());

      expect(log.records.single.finished, isFalse);
    });
  });
}
