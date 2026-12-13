import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/app.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/core/media/album_queue.dart';
import 'package:futuremode2026/core/ui/adaptive_layout.dart';
import 'package:futuremode2026/core/ui/app_theme.dart';
import 'package:futuremode2026/core/ui/kit/navigation.dart';
import 'package:futuremode2026/family_settings_page.dart';
import 'package:futuremode2026/features/kenkou/data/settings_store.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/ui/home_page.dart';
import 'package:futuremode2026/features/kenkou/ui/pause_overlay.dart';
import 'package:futuremode2026/features/kenkou/ui/session_page.dart';
import 'package:futuremode2026/features/kenkou/ui/session_result_view.dart';
import 'package:futuremode2026/features/kenkou/ui/stage_break_view.dart';
import 'package:futuremode2026/features/records/ui/record_widgets.dart';
import 'package:futuremode2026/features/records/ui/records_page.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/face_frames.dart';
import '../test/support/fake_album.dart';
import '../test/support/fake_kenkou_devices.dart';
import '../test/support/fake_records.dart';
import '../test/support/memory_activity_log.dart';

const _landscape = bool.fromEnvironment('SHOTS_LANDSCAPE');

class _MemorySettingsStore extends KenkouSettingsStore {
  const _MemorySettingsStore();

  @override
  Future<KenkouSettings> load() async => const KenkouSettings();
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> wait(WidgetTester tester, [int milliseconds = 800]) async {
    final end = DateTime.now().add(Duration(milliseconds: milliseconds));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pump();
    await binding.takeScreenshot(name);
  }

  Widget app(Widget home, {Key? key}) => MaterialApp(
    key: key,
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    builder: (context, child) => TabletTextScale(child: child!),
    home: home,
  );

  Widget framed(Widget page, int tab) => LayoutBuilder(
    builder: (context, box) {
      final rail = box.maxWidth >= 600;
      final body = AppShellScope(
        openFamilySettings: () {},
        showRecords: () {},
        familyInRail: rail,
        child: page,
      );
      if (rail) {
        return Scaffold(
          backgroundColor: kPageBackground,
          body: Row(
            children: [
              AppRail(items: HomeShell.tabs, selected: tab, onSelect: (_) {}, onFamily: () {}),
              Expanded(child: body),
            ],
          ),
        );
      }
      return Scaffold(
        backgroundColor: kPageBackground,
        body: body,
        bottomNavigationBar: AppBottomBar(items: HomeShell.tabs, selected: tab, onSelect: (_) {}),
      );
    },
  );

  Future<void> scrollTo(WidgetTester tester, {required bool end}) async {
    final scroll = find.byType(Scrollable).first;
    final position = tester.state<ScrollableState>(scroll).position;
    position.jumpTo(end ? position.maxScrollExtent : 0);
    await wait(tester, 500);
  }

  Future<void> scrollToEnd(WidgetTester tester) => scrollTo(tester, end: true);

  testWidgets('v2 截圖', (tester) async {
    if (_landscape) {
      await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft]);
      await wait(tester, 1500);
    }

    final week = MemoryActivityLog()
      ..records.addAll([
        for (final day in [19, 20])
          ActivityRecord.started(
            type: ActivityType.kenkou,
            startedAt: DateTime(2026, 10, day, 9),
            endedAt: DateTime(2026, 10, day, 9, 10),
            finished: true,
          ),
      ]);
    await tester.pumpWidget(
      app(
        framed(
          KenkouHomePage(
            settingsStore: const _MemorySettingsStore(),
            activityLog: week,
            now: () => DateTime(2026, 10, 22, 9),
          ),
          0,
        ),
      ),
    );
    await wait(tester, 1500);
    await shot(tester, 'k01_home');
    await scrollToEnd(tester);
    await shot(tester, 'k01b_home_end');

    final d = FakeKenkouDevices();
    final clock = FakeClock();
    await tester.pumpWidget(
      app(
        KenkouSessionPage(
          settings: const KenkouSettings(),
          devices: d.devices,
          preview: const ColoredBox(color: Color(0xFF8A8F8C)),
          log: MemoryActivityLog(),
          now: clock.call,
        ),
        key: const ValueKey('session'),
      ),
    );
    await wait(tester, 600);
    for (var i = 0; i < 70; i++) {
      clock.advance(const Duration(milliseconds: 100));
      d.camera.emit(contourFrame());
    }
    await wait(tester, 600);
    await shot(tester, 'k02_session');

    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('跳過這個動作'));
      await wait(tester, 400);
    }
    await shot(tester, 'k03_stage_break');

    await tester.tap(
      find.descendant(of: find.byType(StageBreakView), matching: find.text('結束')),
    );
    await wait(tester, 600);
    await shot(tester, 'k04_exit_dialog');

    await tester.tap(find.text('休息一下').last);
    await wait(tester, 600);
    await shot(tester, 'k05_pause');

    await tester.tap(find.descendant(of: find.byType(PauseOverlay), matching: find.text('繼續')));
    await wait(tester, 800);
    await shot(tester, 'k06_speech');

    await tester.pumpWidget(
      app(
        Scaffold(
          backgroundColor: kPageBackground,
          body: SafeArea(
            child: SessionResultView(
              completed: 17,
              total: 19,
              at: DateTime(2026, 10, 22, 15, 29),
            ),
          ),
        ),
        key: const ValueKey('result'),
      ),
    );
    await wait(tester, 1000);
    await shot(tester, 'k07_result');
    await scrollToEnd(tester);
    await shot(tester, 'k07b_result_end');

    await tester.pumpWidget(
      app(
        framed(
          RecordsPage(
            repository: sampleRecords(),
            now: () => DateTime(2026, 10, 22, 15, 30),
          ),
          3,
        ),
        key: const ValueKey('records'),
      ),
    );
    await wait(tester, 1000);
    await shot(tester, 'r01_week');
    await scrollToEnd(tester);
    await shot(tester, 'r01b_week_end');

    await scrollTo(tester, end: false);
    await tester.tap(find.text('過去紀錄'));
    await wait(tester, 800);
    await shot(tester, 'r02_past');

    await tester.tap(find.descendant(of: find.byType(RecordsSegments), matching: find.text('這一週')));
    await wait(tester, 800);
    await tester.tap(find.byType(RecordRow).first);
    await wait(tester, 1200);
    await shot(tester, 'r04_detail');
    await scrollToEnd(tester);
    await shot(tester, 'r04b_detail_end');

    final mediaRoot = Directory('${(await Directory.systemTemp.createTemp('v2_shots')).path}/media');
    final album = FakeAlbum()..outcomes.add(AlbumFailure.noAccess);
    AlbumQueue.shared = AlbumQueue(saver: album, root: () async => mediaRoot);
    await tester.runAsync(() async {
      await AlbumQueue.shared.addBytes(Uint8List(4), recordId: 'quiz_1', extension: 'png');
      await AlbumQueue.shared.drain();
    });

    await tester.pumpWidget(app(const FamilySettingsPage(), key: const ValueKey('family')));
    await wait(tester, 1200);
    await scrollToEnd(tester);
    await shot(tester, 'f01_family_settings_end');
    await tester.tap(find.textContaining('沒存到相簿'));
    await wait(tester, 800);
    await shot(tester, 'f02_not_saved_dialog');
    AlbumQueue.shared = null;

    if (_landscape) {
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      await wait(tester, 1500);
    }
  });
}
