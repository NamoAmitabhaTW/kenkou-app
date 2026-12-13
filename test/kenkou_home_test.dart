import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/core/history/week_summary.dart';
import 'package:futuremode2026/core/ui/kit/navigation.dart';
import 'package:futuremode2026/features/kenkou/data/settings_store.dart';
import 'package:futuremode2026/features/kenkou/domain/home_text.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/ui/home_page.dart';

import 'support/layouts.dart';
import 'support/memory_activity_log.dart';

class MemorySettingsStore extends KenkouSettingsStore {
  const MemorySettingsStore([this.value = const KenkouSettings()]);

  final KenkouSettings value;

  @override
  Future<KenkouSettings> load() async => value;
}

ActivityRecord did(ActivityType type, DateTime start) => ActivityRecord.started(
  type: type,
  startedAt: start,
  endedAt: start.add(const Duration(minutes: 5)),
  finished: true,
);

void main() {
  DateTime morning() => DateTime(2026, 10, 22, 9);

  group('首頁的字', () {
    test('日期', () {
      expect(HomeText.date(DateTime(2026, 10, 22, 9)), '10 月 22 日 星期四');
    });

    test('這一週:只說做了幾天;今天還沒做就邀請一起來', () {
      final today = DateTime.utc(2026, 10, 22);
      WeekSummary week(List<DateTime> days) =>
          WeekSummary.of(today, [for (final d in days) did(ActivityType.kenkou, d)]);

      expect(HomeText.week(week([]), today), '這週還沒開始，今天一起來！');
      expect(HomeText.week(week([]), today, short: true), '今天一起來！');
      final two = week([DateTime(2026, 10, 19, 9), DateTime(2026, 10, 20, 9)]);
      expect(HomeText.week(two, today), '做了 2 天，今天也一起來！');
      expect(HomeText.week(two, today, short: true), '做了 2 天');
      final three = week([
        DateTime(2026, 10, 19, 9),
        DateTime(2026, 10, 20, 9),
        DateTime(2026, 10, 22, 8),
      ]);
      expect(HomeText.week(three, today), '做了 3 天，很棒！');
    });
  });

  group('畫面', () {
    late MemoryActivityLog log;
    late List<String> opened;

    setUp(() {
      log = MemoryActivityLog()
        ..records.addAll([
          did(ActivityType.kenkou, DateTime(2026, 10, 19, 9)),
          did(ActivityType.quiz, DateTime(2026, 10, 20, 15)),
        ]);
      opened = [];
    });

    Widget home({bool inShell = true, bool familyInRail = false}) {
      final page = KenkouHomePage(
        settingsStore: const MemorySettingsStore(),
        activityLog: log,
        now: morning,
      );
      return appFrame(
        inShell
            ? AppShellScope(
                openFamilySettings: () => opened.add('family'),
                showRecords: () => opened.add('records'),
                familyInRail: familyInRail,
                child: page,
              )
            : page,
      );
    }

    Future<void> show(WidgetTester tester, Widget widget) async {
      await tester.pumpWidget(widget);
      await tester.pump();
      await tester.pump();
    }

    void expectNoScrolling() => expect(find.byType(Scrollable), findsNothing);

    for (final MapEntry(key: name, value: size) in kLayoutSizes.entries) {
      for (final textScale in [1.0, 2.0]) {
        testWidgets('$name 字級 ${(textScale * 100).round()}%:放得下,該有的都在', (tester) async {
          useScreen(tester, size, textScale: textScale);
          await show(tester, home(familyInRail: size.width >= 600));

          expect(find.text('10 月 22 日 星期四'), findsOneWidget);
          expectNoScrolling();
          expect(find.text('開始健口操'), findsOneWidget);
          expect(find.text('先做暖身'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    void expectNoProgram() {
      expect(find.textContaining('安，'), findsNothing, reason: '不放問候');
      expect(find.textContaining('安！'), findsNothing, reason: '不放問候');
      expect(find.text('今天的健口操'), findsNothing);
      expect(find.textContaining('嘴唇臉頰'), findsNothing);
      expect(find.textContaining('分鐘'), findsNothing);
      expect(find.textContaining('坐穩、背靠椅子'), findsNothing, reason: '移到暖身開始頁');
    }

    testWidgets('平板直放:這一週寫做了幾天,不放今天的健口操', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      await show(tester, home(familyInRail: true));

      expect(find.text('做了 2 天，今天也一起來！'), findsOneWidget);
      expectNoProgram();
    });

    testWidgets('手機直放:這一週寫短的,設定鍵在右上角,不放今天的健口操', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      await show(tester, home());

      expect(find.text('做了 2 天'), findsOneWidget);
      expect(find.text('設定'), findsOneWidget);
      expectNoScrolling();
      expectNoProgram();
    });

    testWidgets('平板橫放:左右兩欄,按鈕在右欄', (tester) async {
      useScreen(tester, kLayoutSizes['平板橫放']!);
      await show(tester, home(familyInRail: true));

      final pingan = tester.getCenter(find.textContaining('今天也一起動動嘴巴'));
      expect(tester.getCenter(find.text('開始健口操')).dx, greaterThan(pingan.dx));
      expect(tester.getCenter(find.text('先做暖身')).dx, greaterThan(pingan.dx));
      expectNoProgram();
    });

    testWidgets('點這一週切到紀錄分頁', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      await show(tester, home(familyInRail: true));

      await tester.tap(find.text('這一週'));
      await tester.pump();
      expect(opened, ['records']);
    });

    testWidgets('不在 App 外框裡:這一週不能點,也不放箭頭', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      await show(tester, home(inShell: false));
      expect(find.text('這一週'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });
  });
}
