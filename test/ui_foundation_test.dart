import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/app.dart';
import 'package:futuremode2026/core/game_settings.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/core/history/week_summary.dart';
import 'package:futuremode2026/core/media/album_queue.dart';
import 'package:futuremode2026/core/ui/kit/common_widgets.dart';
import 'package:futuremode2026/core/ui/kit/buttons.dart';
import 'package:futuremode2026/core/ui/kit/navigation.dart';
import 'package:futuremode2026/core/ui/kit/progress.dart';
import 'package:futuremode2026/core/ui/kit/week_strip.dart';
import 'package:futuremode2026/family_settings_page.dart';
import 'package:futuremode2026/features/pacman/data/settings_store.dart';
import 'package:futuremode2026/features/quiz/data/quiz_store.dart';

import 'support/fake_album.dart';
import 'support/layouts.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory documents;

  setUp(() async {
    documents = await Directory.systemTemp.createTemp('ui_foundation_test');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => documents.path,
    );
  });

  tearDown(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (documents.existsSync()) await documents.delete(recursive: true);
  });

  group('共用元件', () {
    Widget gallery() {
      final today = DateTime.utc(2026, 10, 22);
      final week = WeekSummary.of(today, [
        ActivityRecord(
          id: 'a',
          type: ActivityType.kenkou,
          startedAt: DateTime.utc(2026, 10, 19, 1),
          utcOffset: const Duration(hours: 8),
          duration: const Duration(minutes: 5),
          finished: true,
        ),
      ]);
      return Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppButton(
                label: '接著做健口操',
                icon: Icons.play_arrow,
                trailing: '（5 秒後自動開始）',
                onPressed: null),
            const SizedBox(height: 12),
            AppButton(
                label: '回首頁',
                icon: Icons.home,
                tone: AppButtonTone.secondary,
                size: AppButtonSize.small,
                onPressed: () {}),
            const SizedBox(height: 12),
            Row(children: [
              Flexible(child: PillButton.close(onPressed: () {})),
              const SizedBox(width: 8),
              const Flexible(child: InfoChip('第 2 / 5 組', tone: ChipTone.neutral)),
            ]),
            const SizedBox(height: 12),
            const PinganSay('很好!維持住', small: '還要 7 秒'),
            const SizedBox(height: 12),
            const PinganSay('嘴唇再往前一點', tone: SayTone.nudge),
            const SizedBox(height: 12),
            const SpeechBubble('今天也一起動動嘴巴，\n吃飯咬得動、說話更清楚！'),
            const SizedBox(height: 12),
            const StageDots(labels: ['嘴唇臉頰', '發音', '舌頭', '按摩'], current: 1),
            const SizedBox(height: 12),
            const SegmentBar(weights: [4, 8, 4, 3], current: 1, currentFraction: 0.5),
            const SizedBox(height: 12),
            const Row(children: [
              Expanded(child: DotsProgress(done: 3, total: 8)),
              CountdownRing(remaining: 7, total: 10, size: 96, label: '維持住'),
            ]),
            const SizedBox(height: 12),
            const Center(child: Medal(value: '19', caption: '個動作', size: 160)),
            const SizedBox(height: 12),
            WeekStrip(week: week, today: today),
          ],
        ),
        ),
      );
    }

    for (final entry in kLayoutSizes.entries) {
      testWidgets('${entry.key}:都放得下(字級 100%、200%)', (tester) async {
        for (final textScale in [1.0, 2.0]) {
          useScreen(tester, entry.value, textScale: textScale);
          await tester.pumpWidget(appFrame(gallery()));
          expect(tester.takeException(), isNull, reason: '字級 $textScale');
        }
      });
    }

    testWidgets('這一週:有動的日子打勾、今天有圈', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(appFrame(gallery()));
      expect(find.byIcon(Icons.check), findsWidgets);
      expect(find.text('今天'), findsOneWidget);
      expect(find.bySemanticsLabel('星期一，有動'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('導覽', () {
    testWidgets('手機直放:下方四個分頁,設定在右上角', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      await tester.pumpWidget(appFrame(const HomeShell()));
      await tester.pump();

      expect(find.byType(AppBottomBar), findsOneWidget);
      expect(find.byType(AppRail), findsNothing);
      for (final tab in HomeShell.tabs) {
        expect(find.text(tab.label), findsWidgets);
      }
      expect(find.text('設定'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final name in ['手機橫放', '平板直放', '平板橫放']) {
      testWidgets('$name:左側導覽,設定在最下面', (tester) async {
        useScreen(tester, kLayoutSizes[name]!);
        await tester.pumpWidget(appFrame(const HomeShell()));
        await tester.pump();

        expect(find.byType(AppRail), findsOneWidget);
        expect(find.byType(AppBottomBar), findsNothing);
        expect(find.text('設定'), findsOneWidget, reason: '左側已經有,右上角不重複');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('iPad 11 吋橫放(820 高、有安全區):左側導覽不放平安,分頁不超出', (tester) async {
      useScreen(tester, const Size(1180, 820));
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 20);
      await tester.pumpWidget(appFrame(const HomeShell()));
      await tester.pump();

      final pinganInRail =
          find.descendant(of: find.byType(AppRail), matching: find.byType(PinganFace));
      expect(pinganInRail, findsNothing);
      expect(find.text('設定'), findsOneWidget);
      expect(tester.takeException(), isNull);

      useScreen(tester, kLayoutSizes['平板橫放']!);
      await tester.pump();
      expect(pinganInRail, findsOneWidget, reason: '13 吋橫放放得下');
      expect(tester.takeException(), isNull);
    });

    testWidgets('切分頁、打開設定:設定頁和健口操設定都沒有看紀錄(紀錄在導覽有分頁)', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      await tester.runAsync(() => QuizStore().load());
      await tester.pumpWidget(appFrame(const HomeShell()));
      await tester.pump();

      await tester.tap(find.text('小遊戲'));
      await tester.pump();
      expect(find.text('俄羅斯方塊'), findsWidgets);

      await tester.tap(find.text('設定'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(FamilySettingsPage), findsOneWidget);
      expect(find.text('看紀錄'), findsNothing);

      final summary = find.text('口唇 5 組 · 發音 8 次 · 維持 1.5 秒');
      for (var i = 0; i < 50 && summary.evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }
      await tester.tap(summary);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final sheetScroll =
          find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(
          find.descendant(of: find.byType(BottomSheet), matching: find.text('顯示骨架線')), 200,
          scrollable: sheetScroll);
      expect(find.text('健口操設定'), findsOneWidget);
      expect(find.text('看紀錄'), findsNothing);
    });

    testWidgets('從設定回來:小遊戲首頁用新的設定(不是進設定前讀的那一份)', (tester) async {
      useScreen(tester, kLayoutSizes['手機直放']!);
      await tester.runAsync(() => QuizStore().load());
      await tester.pumpWidget(appFrame(const HomeShell()));
      await tester.pump();
      await tester.tap(find.text('小遊戲'));
      await tester.pump();

      Future<void> waitFor(Finder finder) async {
        for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await tester.pump();
        }
      }

      await waitFor(find.text('30 秒'));
      expect(find.text('30 秒'), findsOneWidget);

      await tester.tap(find.text('設定'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.runAsync(
          () => const GameSettingsStore().save(const GameSettings(gameSeconds: 45, monsterCount: 4)));
      await tester.tap(find.text('返回'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      await waitFor(find.text('45 秒'));
      expect(find.text('45 秒'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('家人設定', () {
    for (final entry in kLayoutSizes.entries) {
      testWidgets('${entry.key}:每一組都在,寫出現在的設定值;沒有卡住的圖就沒有紀錄這組', (tester) async {
        useScreen(tester, entry.value);
        await tester.runAsync(() => QuizStore().load());
        await tester.pumpWidget(appFrame(const FamilySettingsPage()));
        final summary = find.text('口唇 5 組 · 發音 8 次 · 維持 1.5 秒');
        for (var i = 0; i < 50 && summary.evaluate().isEmpty; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await tester.pump();
        }

        expect(find.text('口唇 5 組 · 發音 8 次 · 維持 1.5 秒'), findsOneWidget);
        final title = tester.getCenter(find.text('設定'));
        expect(title.dy, closeTo(tester.getCenter(find.text('返回')).dy, 2));
        expect(title.dx, closeTo(entry.value.width / 2, 2));
        for (final title in ['健口操', '小遊戲', '玩AI']) {
          await tester.scrollUntilVisible(find.text(title), 200);
          expect(find.text(title), findsOneWidget);
        }
        for (final row in ['跟著音樂動一動', '快問快答', '小精靈吃金幣', '俄羅斯方塊']) {
          await tester.scrollUntilVisible(find.text(row), 200);
          expect(find.text(row), findsOneWidget);
        }
        await tester.scrollUntilVisible(find.text('30 秒 · 念一次走 1 格 · 小怪獸 1 隻'), 200);
        expect(find.text('一場 3 分鐘 · 1.5 秒掉一格'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('寶物題庫'), 200);
        expect(find.text('紀錄'), findsNothing);
        expect(find.text('看紀錄'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    for (final name in ['手機直放', '平板橫放']) {
      testWidgets('$name:有圖沒存到相簿時才出現紀錄這組', (tester) async {
        useScreen(tester, kLayoutSizes[name]!);
        final album = FakeAlbum()
          ..access = false
          ..grantOnRequest = false;
        final queue = AlbumQueue(
            saver: album, root: () async => Directory('${documents.path}/media'));
        await tester.runAsync(() async {
          await queue.addBytes(Uint8List(4), recordId: 'aiDraw_1', extension: 'png');
          await queue.drain();
        });
        AlbumQueue.shared = queue;
        addTearDown(() => AlbumQueue.shared = null);

        await tester.pumpWidget(appFrame(const FamilySettingsPage()));
        await tester.scrollUntilVisible(find.text('還有 1 張圖沒存到相簿'), 200);
        expect(find.text('紀錄'), findsOneWidget);
        expect(find.text('看紀錄'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
