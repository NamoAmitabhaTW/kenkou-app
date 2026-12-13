import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/live_chat/data/treasure_bank_store.dart';
import 'package:futuremode2026/features/live_chat/domain/treasure_activity.dart';
import 'package:futuremode2026/features/live_chat/domain/treasure_bank.dart';
import 'package:futuremode2026/features/live_chat/ui/treasure_prep_sheet.dart';

Future<void> settleIo(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('從題庫抽兩個:兩格都填好,開始後送出名稱和樣子、記下找過一次', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final temp = Directory.systemTemp.createTempSync('treasure_prep_test');
    addTearDown(() => temp.deleteSync(recursive: true));
    final store = TreasureBankStore(support: () async => temp);
    await tester.runAsync(() async {
      await store.save(const SavedTreasure(id: 'a', name: '老相機', look: '黑色皮套'));
      await store.save(const SavedTreasure(id: 'b', name: '扇子'));
    });

    List<TreasureChoice>? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async =>
                result = await showTreasurePrepSheet(context, bankStore: store),
            child: const Text('打開'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('打開'));
    await tester.pumpAndSettle();
    await settleIo(tester);

    expect(find.text('從題庫抽 2 個'), findsOneWidget);
    await tester.tap(find.text('從題庫抽 2 個'));
    await settleIo(tester);

    final names = tester
        .widgetList<TextField>(find.byType(TextField))
        .map((field) => field.controller!.text)
        .toList();
    expect(names, containsAll(['老相機', '扇子']));

    await tester.tap(find.text('開始'));
    await settleIo(tester);

    expect(result!.map((treasure) => treasure.name).toSet(), {'老相機', '扇子'});
    expect(result!.firstWhere((treasure) => treasure.name == '老相機').look, '黑色皮套');
    final bank = await tester.runAsync(store.load);
    expect(bank!.items.map((i) => i.timesUsed), everyElement(1));
    expect(bank.items, hasLength(2), reason: '題庫的寶物不會又多存一份');
  });
}
