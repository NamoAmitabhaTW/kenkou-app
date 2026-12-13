import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/history/activity_details.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/core/ui/kit/buttons.dart';
import 'package:futuremode2026/core/ui/kit/game_result.dart';
import 'package:futuremode2026/core/ui/permission_guide.dart';
import 'package:futuremode2026/core/voice/cloud_speech_stream.dart';
import 'package:futuremode2026/features/angpiau/domain/angpiau_game.dart';
import 'package:futuremode2026/features/angpiau/ui/angpiau_page.dart';
import 'package:futuremode2026/features/angpiau/ui/board_view.dart';
import 'package:futuremode2026/features/angpiau/ui/players_dialog.dart';

import 'support/layouts.dart';
import 'support/memory_activity_log.dart';

void main() {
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

  Future<void> pumpFor(WidgetTester tester, double seconds) async {
    const frame = Duration(milliseconds: 16);
    for (var i = 0; i < (seconds * 1000 / frame.inMilliseconds).ceil(); i++) {
      await tester.pump(frame);
    }
  }

  testWidgets('設定彈窗:調人數、填暱稱,按「開始」回傳每個人的暱稱', (tester) async {
    List<String>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showPlayersDialog(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('2號'), findsOneWidget);
    expect(find.text('3號'), findsNothing);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('3號'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, ' 阿公 ');
    await tester.tap(find.text('開始'));
    await tester.pumpAndSettle();
    expect(result, ['阿公', '', '']);
  });

  Future<void> boot(WidgetTester tester, {required MemoryActivityLog log, required List<String> names}) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(home: AngpiauPage(names: names, activityLog: log, random: math.Random(3))),
    );
    await pumpFor(tester, 0.1);
    expect(find.text('尪仔標怎麼玩'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await pumpFor(tester, 0.1);
    expect(find.text('順序抽好了'), findsOneWidget);
    await tester.tap(find.text('開始對戰'));
    await pumpFor(tester, 0.1);
  }

  Future<void> turn(WidgetTester tester, String word, int times) async {
    await tester.tap(find.text('開始'));
    await pumpFor(tester, 0.2);
    for (var i = 0; i < times; i++) {
      await tester.tap(find.text(word));
      await tester.pump();
    }
    await tester.tap(find.text('完成'));
    await pumpFor(tester, 0.1);
  }

  testWidgets('什麼都沒按就完成:請重錄,「確定」不能按', (tester) async {
    await boot(tester, log: MemoryActivityLog(), names: const ['', '']);
    await turn(tester, '卡', 0);
    expect(find.text('沒有按到上下左右的格子'), findsOneWidget);
    expect(tester.widget<AppButton>(find.widgetWithText(AppButton, '確定')).onPressed, isNull);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.data?.replaceAll('\n', '') == '麥克風沒有打開，請用手指按「怕踏卡啦」',
      ),
      findsOneWidget,
    );
  });

  testWidgets('沒設定語音辨識服務:不開麥克風、不問權限、不連線,安靜改用手指', (tester) async {
    var connections = 0;
    debugSpeechStreamOverride = null;
    debugSpeechStreamUrl = '';
    addTearDown(() => debugSpeechStreamUrl = null);
    debugMicPermissionGuideOverride = null;
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(record, (call) async {
      calls.add(call.method);
      return call.method == 'hasPermission' ? false : null;
    });
    addTearDown(() => expect(connections, 0));

    await boot(tester, log: MemoryActivityLog(), names: const ['', '']);
    await tester.tap(find.text('開始'));
    await pumpFor(tester, 0.2);

    expect(
      find.byWidgetPredicate((widget) => widget is Text && widget.data?.replaceAll('\n', '') == '請用手指按「怕踏卡啦」'),
      findsOneWidget,
    );
    expect(find.textContaining('語音辨識'), findsNothing, reason: '不顯示連不上之類的字');
    expect(find.textContaining('位址'), findsNothing);
    expect(find.text('到設定打開麥克風'), findsNothing);
    expect(find.textContaining('正在聽'), findsNothing, reason: '沒有在聽,是用手指按');
    expect(find.textContaining('還剩'), findsWidgets);
    expect(calls, isEmpty, reason: '沒有碰錄音套件(不會跳權限詢問)');
  });

  testWidgets('按格子玩兩回合:壓住對手、結算排名、記一筆', (tester) async {
    final log = MemoryActivityLog();
    const names = ['阿公', '阿明'];
    final first = AngpiauGame(names: names, random: math.Random(3)).current.number;
    final second = 3 - first;
    String toward(int number) => number == 1 ? '卡' : '啦';

    await boot(tester, log: log, names: names);
    for (var i = 0; i < 5; i++) {
      final who = i.isEven ? first : second;
      await turn(tester, toward(who), 6);
      if (i == 0) {
        expect(find.text('壓住 0 人'), findsOneWidget, reason: '輪到那條顯示成績');
        expect(find.text('按了：${toward(first) * 6}'), findsOneWidget);
        expect(find.textContaining('壓到'), findsNothing, reason: '不預告會不會壓到');
      }
      await tester.tap(find.text('確定'));
      await pumpFor(tester, 0.9 + 0.1);
      expect(find.text('壓住了！'), findsNothing);
      await pumpFor(tester, 0.6);
    }

    await turn(tester, toward(second), 6);
    await tester.tap(find.text('確定'));
    await pumpFor(tester, 0.9 + 0.1);
    expect(find.text('壓住了！'), findsOneWidget);

    await pumpFor(tester, 1.7);
    final winner = '$second號 ${names[second - 1]}';
    expect(find.text('第一名：$winner'), findsOneWidget);
    Finder onResult(String text) => find.descendant(of: find.byType(GameResultView), matching: find.text(text));
    expect(onResult('壓住 1 人'), findsOneWidget);
    expect(onResult('壓住 0 人'), findsOneWidget);
    expect(find.text('再玩一次'), findsOneWidget);

    final recorded = log.records.single;
    expect(recorded.type, ActivityType.angpiau);
    expect(recorded.finished, isTrue);
    expect(recorded.total, 2);
    expect(recorded.details[ActivityDetails.winner], winner);
  });

  testWidgets('只往貼著的邊念:說哪個方向到邊了,「確定」不能按', (tester) async {
    const names = ['', ''];
    final first = AngpiauGame(names: names, random: math.Random(3)).current.number;
    await boot(tester, log: MemoryActivityLog(), names: names);
    await turn(tester, first == 1 ? '啦' : '卡', 3);
    expect(find.text(first == 1 ? '往上已經到邊了，請重錄' : '往下已經到邊了，請重錄'), findsOneWidget);
    expect(tester.widget<AppButton>(find.widgetWithText(AppButton, '確定')).onPressed, isNull);
  });

  testWidgets('說明卡一句一行;手機不提示轉橫', (tester) async {
    useScreen(tester, const Size(390, 844));
    await tester.pumpWidget(appFrame(AngpiauPage(names: const ['', ''], random: math.Random(3))));
    await pumpFor(tester, 0.1);
    for (final line in [
      '移動自己的尪仔標。',
      '念越多聲走越遠，可以混著念。',
      '碰到別人的尪仔標，就壓住他，他就出局。',
      '壓住最多人的是第一名。',
      '一樣多的話，比較晚出局的排前面。',
      '滿意按「確定」，不滿意按「重錄」。',
    ]) {
      expect(find.text(line), findsOneWidget);
    }
    expect(find.text('按「開始」後，$kRecordSeconds 秒內念完。'), findsOneWidget);
    expect(find.textContaining(RegExp('[①②③]')), findsNothing);
    expect(find.text('往上'), findsWidgets, reason: '方向小方塊');
    expect(find.text('把平板轉成橫的，場地更大'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('平板直放:說明卡最上面提示轉橫;操作區分兩欄,場地夠大', (tester) async {
    useScreen(tester, const Size(820, 1180));
    await tester.pumpWidget(appFrame(AngpiauPage(names: const ['', ''], random: math.Random(3))));
    await pumpFor(tester, 0.1);
    expect(find.text('把平板轉成橫的，場地更大'), findsOneWidget);
    expect(tester.getSize(find.byType(BoardView)).width, greaterThanOrEqualTo(650));
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1180, 820);
    await pumpFor(tester, 0.1);
    expect(find.text('把平板轉成橫的，場地更大'), findsNothing);
  });
}
