import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/app_theme.dart';
import 'package:futuremode2026/core/ui/scroll_more_hint.dart';
import 'package:futuremode2026/features/live_chat/data/live_chat_settings_store.dart';
import 'package:futuremode2026/features/live_chat/data/treasure_bank_store.dart';
import 'package:futuremode2026/features/live_chat/ui/participants_sheet.dart';
import 'package:futuremode2026/features/live_chat/ui/treasure_bank_page.dart';
import 'package:futuremode2026/features/live_chat/ui/treasure_prep_sheet.dart';

const _phone = Size(360, 640);

Future<void> _settleIo(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> _usePhone(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(_phone);
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

double _hintOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(find.descendant(
        of: find.byType(ScrollMoreHint), matching: find.byType(AnimatedOpacity)))
    .opacity;

void _expectOnScreen(WidgetTester tester, Finder button) {
  final rect = tester.getRect(button);
  expect(rect.top, greaterThanOrEqualTo(0));
  expect(rect.bottom, lessThanOrEqualTo(_phone.height));
  expect(button.hitTestable(), findsOneWidget);
}

Future<void> _openSheet(
    WidgetTester tester, Future<void> Function(BuildContext) open) async {
  await tester.pumpWidget(MaterialApp(
    theme: buildAppTheme(),
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(onPressed: () => open(context), child: const Text('打開')),
      ),
    ),
  ));
  await tester.tap(find.text('打開'));
  await _settleIo(tester);
}

void main() {
  group('清單提示', () {
    Widget list(int count) => MaterialApp(
          home: Scaffold(
            body: ScrollMoreHint(
              child: ListView(children: [
                for (var i = 0; i < count; i++)
                  SizedBox(height: 80, child: Text('第 $i 列')),
              ]),
            ),
          ),
        );

    testWidgets('下面還有就出現,捲到底消失', (tester) async {
      await _usePhone(tester);
      await tester.pumpWidget(list(30));
      await tester.pumpAndSettle();
      expect(_hintOpacity(tester), 1);
      expect(find.text('往下滑還有'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -5000));
      await tester.pumpAndSettle();
      expect(_hintOpacity(tester), 0);
      expect(find.text('往下滑還有'), findsNothing);
    });

    testWidgets('不用捲時不出現', (tester) async {
      await _usePhone(tester);
      await tester.pumpWidget(list(3));
      await tester.pumpAndSettle();
      expect(_hintOpacity(tester), 0);
      expect(find.text('往下滑還有'), findsNothing);
    });
  });

  group('360×640 不用捲就按得到主要按鈕', () {
    late Directory temp;
    late TreasureBankStore store;
    setUp(() {
      temp = Directory.systemTemp.createTempSync('fixed_button_test');
      store = TreasureBankStore(support: () async => temp);
    });
    tearDown(() => temp.deleteSync(recursive: true));

    testWidgets('寶物準備:開始', (tester) async {
      await _usePhone(tester);
      await _openSheet(
          tester, (context) => showTreasurePrepSheet(context, bankStore: store));
      _expectOnScreen(tester, find.widgetWithText(FilledButton, '開始'));
    });

    testWidgets('寶物準備:捲到最下面、第 1 格沒填按開始,第 1 格捲回畫面、看得到紅字',
        (tester) async {
      await _usePhone(tester);
      await _openSheet(
          tester, (context) => showTreasurePrepSheet(context, bankStore: store));
      await tester.enterText(find.byType(TextField).at(1), '扇子');
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.text('寶物 1 的名稱').hitTestable(), findsNothing,
          reason: '先確認第 1 格捲出畫面了');

      await tester.tap(find.widgetWithText(FilledButton, '開始'));
      await tester.pumpAndSettle();
      final error = find.text('請填寶物的名稱');
      expect(error, findsOneWidget);
      final barTop = tester.getRect(find.widgetWithText(FilledButton, '開始')).top;
      final rect = tester.getRect(error);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThan(barTop));
    });

    testWidgets('寶物編輯:存進題庫', (tester) async {
      await _usePhone(tester);
      await _openSheet(
          tester, (context) => showTreasureEditorSheet(context, store: store));
      _expectOnScreen(tester, find.widgetWithText(FilledButton, '存進題庫'));
    });

    testWidgets('參與者(第一次、有同意說明):開始', (tester) async {
      await _usePhone(tester);
      await _openSheet(tester,
          (context) => showParticipantsSheet(context, store: const LiveChatSettingsStore()));
      expect(find.text('我知道了,同意使用'), findsOneWidget);
      _expectOnScreen(tester, find.widgetWithText(FilledButton, '開始'));
    });
  });
}
