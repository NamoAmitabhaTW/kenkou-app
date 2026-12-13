import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/features/records/data/records_repository.dart';
import 'package:futuremode2026/features/records/ui/record_detail_page.dart';
import 'package:futuremode2026/features/records/ui/record_widgets.dart';
import 'package:futuremode2026/features/records/ui/records_page.dart';

import 'support/fake_records.dart';
import 'support/layouts.dart';

DateTime _now() => DateTime(2026, 10, 22, 15, 30);

void main() {
  Widget page(FakeRecords records, {RecordsTab tab = RecordsTab.week}) => appFrame(
    RecordsPage(repository: records, now: _now, initialTab: tab),
  );

  Future<void> scrollThrough(WidgetTester tester) async {
    final list = find.byType(Scrollable).first;
    for (var i = 0; i < 40; i++) {
      final position = tester.state<ScrollableState>(list).position;
      if (position.pixels >= position.maxScrollExtent) break;
      await tester.drag(list, const Offset(0, -300));
      await tester.pump();
    }
  }

  Future<void> open(WidgetTester tester, Finder row) async {
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
    await tester.pump();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  Finder rowOf(RecordEntry entry) => find.byWidgetPredicate(
    (widget) => widget is RecordRow && widget.entry.record.id == entry.record.id,
  );

  final todayKenkou = sampleRecords().entries.last;
  final todayWarmup = sampleRecords().entries.firstWhere((e) => e.record.type == ActivityType.warmup);

  Future<void> show(WidgetTester tester, Widget widget) async {
    await tester.pumpWidget(widget);
    await tester.pump();
    await tester.pump();
  }

  group('四種版面、字級 100% 和 200% 都放得下', () {
    for (final MapEntry(key: name, value: size) in kLayoutSizes.entries) {
      for (final textScale in [1.0, 2.0]) {
        for (final tab in RecordsTab.values) {
          testWidgets('$name 字級 ${(textScale * 100).round()}%:${tab.label}', (tester) async {
            useScreen(tester, size, textScale: textScale);
            await show(tester, page(sampleRecords(), tab: tab));
            expect(find.text('紀錄'), findsOneWidget);
            await scrollThrough(tester);
            expect(tester.takeException(), isNull);
          });
        }

        testWidgets('$name 字級 ${(textScale * 100).round()}%:單次紀錄', (tester) async {
          useScreen(tester, size, textScale: textScale);
          await show(tester, page(sampleRecords()));
          await open(tester, rowOf(todayKenkou));
          expect(find.byType(RecordDetailPage), findsOneWidget);
          await scrollThrough(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('這一週', () {
    testWidgets('平安說動了幾天、各類幾次;今天的在最上面,新的在前', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      await show(tester, page(sampleRecords()));

      expect(find.text('這週動了 3 天，很棒！'), findsOneWidget);
      expect(find.text('10 月 19 日～25 日'), findsOneWidget);
      expect(find.text('健口操 2 次'), findsOneWidget);
      expect(find.text('小遊戲 1 次'), findsOneWidget);
      expect(find.text('今天　10 月 22 日（四）'), findsOneWidget);

      final rows = tester.widgetList<RecordRow>(find.byType(RecordRow)).toList();
      expect(rows.take(3).map((row) => row.entry.record.type), [
        ActivityType.kenkou,
        ActivityType.quiz,
        ActivityType.warmup,
      ]);
      expect(find.text('完成 24 個動作 · 9 分鐘'), findsOneWidget);
      expect(find.text('答對 4 / 5 題'), findsOneWidget);

      await scrollThrough(tester);
      expect(find.text('10 月 20 日（二）'), findsOneWidget);
      expect(find.text('做了 22 個動作，跳過 2 個 · 9 分鐘'), findsOneWidget);
      expect(find.textContaining('動一動①'), findsOneWidget, reason: '動一動寫歌名');
      expect(find.text('9 月 30 日（三）'), findsNothing, reason: '上個月的不在這一週');
    });

    testWidgets('還沒有紀錄:平安請大家今天一起動', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      await show(tester, page(FakeRecords([])));
      expect(find.text('這週還沒開始，今天一起動一動吧！'), findsOneWidget);
      expect(find.byType(RecordRow), findsNothing);
    });
  });

  group('過去紀錄', () {
    testWidgets('月曆:這個月動了幾天,先看今天;點別天看那天的', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      await show(tester, page(sampleRecords(), tab: RecordsTab.past));

      expect(find.text('2026 年 10 月'), findsOneWidget);
      expect(find.text('這個月動了 3 天'), findsOneWidget);
      expect(find.text('今天　10 月 22 日（四）'), findsOneWidget);

      await tester.tap(find.text('20'));
      await tester.pump();
      expect(find.text('10 月 20 日（二）'), findsOneWidget);
      expect(find.text('今天　10 月 22 日（四）'), findsNothing);

      await tester.tap(find.text('21'));
      await tester.pump();
      expect(find.byType(RecordRow), findsNothing);
      expect(find.text('點月曆上綠色的日子，看那一天做了什麼'), findsOneWidget);

      await tester.tap(find.text('25'));
      await tester.pump();
      expect(find.text('點月曆上綠色的日子，看那一天做了什麼'), findsOneWidget, reason: '還沒到的日子點了不會選');
    });

    testWidgets('翻月份:最早翻到有紀錄的那個月,最晚到這個月', (tester) async {
      final semantics = tester.ensureSemantics();
      useScreen(tester, kLayoutSizes['平板橫放']!);
      await show(tester, page(sampleRecords(), tab: RecordsTab.past));

      final next = find.bySemanticsLabel('下一個月');
      final previous = find.bySemanticsLabel('上一個月');
      expect(tester.getSemantics(next), containsSemantics(isEnabled: false));

      await tester.tap(previous);
      await tester.pump();
      await tester.pump();
      expect(find.text('2026 年 9 月'), findsOneWidget);
      expect(find.text('這個月動了 1 天'), findsOneWidget);
      expect(find.text('9 月 30 日（三）'), findsOneWidget, reason: '翻到別的月先選最後一天有動的');
      expect(tester.getSemantics(previous), containsSemantics(isEnabled: false));

      await tester.tap(next);
      await tester.pump();
      await tester.pump();
      expect(find.text('2026 年 10 月'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('報讀:幾月幾日、有沒有動、是不是今天', (tester) async {
      final semantics = tester.ensureSemantics();
      useScreen(tester, kLayoutSizes['手機直放']!);
      await show(tester, page(sampleRecords(), tab: RecordsTab.past));
      expect(find.bySemanticsLabel('10 月 20 日，有動'), findsOneWidget);
      expect(find.bySemanticsLabel('10 月 22 日，有動，今天'), findsOneWidget);
      expect(find.bySemanticsLabel('10 月 21 日'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('單次紀錄', () {
    testWidgets('健口操:日期、做了多久、大數字、五段都打勾', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      await show(tester, page(sampleRecords()));
      await tester.tap(find.byType(RecordRow).first);
      await tester.pumpAndSettle();

      expect(find.text('10 月 22 日（四） 下午 3:20　做了 9 分鐘'), findsOneWidget);
      expect(find.textContaining('相簿'), findsNothing);
      expect(find.text('24 / 24 個動作'), findsOneWidget);
      for (final name in ['嘴唇臉頰', '發音', '按摩', '吞嚥', '舌頭']) {
        expect(find.text(name), findsOneWidget);
      }
    });

    testWidgets('做一部分的段寫幾個;跳過的寫在小標籤', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      final records = sampleRecords();
      await show(tester, page(records));
      await open(tester, rowOf(records.entries[2]));

      expect(find.text('做了 22 個動作'), findsOneWidget);
      expect(find.text('嘴唇臉頰'), findsOneWidget);
      expect(find.text('發音 6 / 8'), findsOneWidget);
      expect(find.text('跳過 2 個'), findsOneWidget);
    });

    testWidgets('沒有存相簿檔案的紀錄:不寫相簿', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      await show(tester, page(sampleRecords()));
      await open(tester, rowOf(todayWarmup));
      expect(find.text('暖身'), findsOneWidget);
      expect(find.text('做到 6 個動作'), findsOneWidget);
      expect(find.textContaining('相簿'), findsNothing);
    });
  });
}
