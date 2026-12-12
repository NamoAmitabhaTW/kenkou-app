import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/app.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/core/motion/song_timeline.dart';
import 'package:futuremode2026/core/ui/app_theme.dart';
import 'package:futuremode2026/core/ui/fit_page.dart';
import 'package:futuremode2026/core/ui/kit/navigation.dart';
import 'package:futuremode2026/core/ui/motion_session_page.dart';
import 'package:futuremode2026/features/kenkou/data/settings_store.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/ui/exit_dialog.dart';
import 'package:futuremode2026/features/kenkou/ui/home_page.dart';
import 'package:futuremode2026/features/kenkou/ui/pause_overlay.dart';
import 'package:futuremode2026/features/kenkou/ui/session_controller.dart';
import 'package:futuremode2026/features/kenkou/ui/session_result_view.dart';
import 'package:futuremode2026/features/kenkou/ui/stage_break_view.dart';
import 'package:futuremode2026/features/live_chat/ui/live_chat_home_page.dart';
import 'package:futuremode2026/features/quiz/ui/play_result_view.dart';
import 'package:futuremode2026/features/rhythm/ui/song_selection_page.dart';
import 'package:futuremode2026/games_home_page.dart';

import 'support/layouts.dart';
import 'support/memory_activity_log.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  const record = MethodChannel('com.llfbandit.record/messages');
  const camera = MethodChannel('face_mesh/method');
  late Directory support;

  setUp(() async {
    support = await Directory.systemTemp.createTemp('fixed_pages_fit');
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathProvider, (_) async => support.path);
    messenger.setMockMethodCallHandler(record, (call) async => call.method == 'hasPermission' ? false : null);
    messenger.setMockMethodCallHandler(camera, (_) async => null);
  });

  tearDown(() async {
    final m = binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(pathProvider, null);
    m.setMockMethodCallHandler(record, null);
    m.setMockMethodCallHandler(camera, null);
    if (support.existsSync()) await support.delete(recursive: true);
  });

  final pages = <String, Future<void> Function(WidgetTester)>{
    '健口操首頁': (tester) async {
      await tester.pumpWidget(appFrame(_framed(
        KenkouHomePage(
          settingsStore: const _MemorySettingsStore(),
          activityLog: MemoryActivityLog()
            ..records.addAll([
              for (final day in [19, 20])
                ActivityRecord.started(
                  type: ActivityType.kenkou,
                  startedAt: DateTime(2026, 10, day, 9),
                  endedAt: DateTime(2026, 10, day, 9, 10),
                  finished: true,
                ),
            ]),
          now: () => DateTime(2026, 10, 22, 9),
        ),
        0,
      )));
      await _settle(tester);
      expect(find.text('這一週'), findsOneWidget, reason: '設定、這一週還沒載入完');
    },
    '小遊戲首頁': (tester) async {
      await tester.pumpWidget(appFrame(_framed(const GamesHomePage(), 1)));
      await _settle(tester);
    },
    '玩AI首頁': (tester) async {
      await tester.pumpWidget(appFrame(_framed(const LiveChatHomePage(), 2)));
      await _settle(tester);
    },
    for (final (finished, next, steps) in [
      (KenkouStage.lipsCheeks, KenkouStage.voice, 8),
      (KenkouStage.voice, KenkouStage.tongue, 4),
      (KenkouStage.tongue, KenkouStage.massage, 3),
    ])
      '段落完成頁(${finished.label}做完)': (tester) async {
        await tester.pumpWidget(appFrame(Scaffold(
          body: StageBreakView(
            stageBreak: StageBreak(finished: finished, next: next, nextSteps: steps),
            countdown: 5,
            onExit: () {},
            onRest: () {},
            onContinue: () {},
          ),
        )));
      },
    '休息面板': (tester) async {
      final pausedAt = DateTime(2026, 10, 23, 9);
      await tester.pumpWidget(appFrame(Scaffold(
        body: PauseOverlay(
          pausedAt: pausedAt,
          now: () => pausedAt.add(const Duration(seconds: 80)),
          resumeText: '舌頭用力頂住左邊臉頰',
          onResume: () {},
          onEnd: () {},
        ),
      )));
    },
    '結束確認': (tester) async {
      await tester.pumpWidget(appFrame(const Scaffold(
        body: Center(child: ExitDialog(completedSteps: 2, canRest: true)),
      )));
    },
    for (final finishedAll in [true, false])
      '結果頁(${finishedAll ? '全部做完' : '中途結束'})': (tester) async {
        await tester.pumpWidget(appFrame(Scaffold(
          backgroundColor: kPageBackground,
          body: SafeArea(
            child: SessionResultView(
              completed: finishedAll ? 19 : 10,
              total: 19,
              at: DateTime(2026, 10, 22, 15, 29),
            ),
          ),
        )));
        await _settle(tester, 4);
      },
    '選歌': (tester) async {
      await tester.pumpWidget(appFrame(const SongSelectionPage()));
      await _settle(tester, 4);
    },
    '動一動開場(暖身)': (tester) async {
      await tester.pumpWidget(appFrame(MotionSessionPage(
        timeline: SongTimeline(id: 'test', title: '暖身', audio: 'test.m4a', cues: []),
        title: '暖身動作',
        introduction: '坐著跟著音樂，慢慢做動作。',
        isWarmup: true,
        completionActions: const [],
      )));
      await _settle(tester, 4);
    },
    '快問快答結果': (tester) async {
      await tester.pumpWidget(appFrame(const Scaffold(
        backgroundColor: kPageBackground,
        body: SafeArea(child: QuizResultView(correctCount: 4)),
      )));
    },
  };

  for (final MapEntry(key: page, value: pump) in pages.entries) {
    for (final screen in _screens) {
      testWidgets('$page ${screen.name}:一頁看得完', (tester) async {
        _useScreen(tester, screen);
        await pump(tester);
        _expectFits(tester);
        if (const bool.fromEnvironment('FIT_REPORT')) _report(tester, page, screen);
      });
    }
  }
}

class _Screen {
  const _Screen(this.name, this.size, {this.top = 0, this.bottom = 0});
  final String name;
  final Size size;
  final double top, bottom;
}

const _screens = [
  _Screen('360×640', Size(360, 640), top: 24, bottom: 24),
  _Screen('360×740', Size(360, 740), top: 24, bottom: 24),
  _Screen('390×844', Size(390, 844), top: 47, bottom: 34),
  _Screen('820×1180', Size(820, 1180), top: 24, bottom: 20),
  _Screen('1024×1366', Size(1024, 1366), top: 24, bottom: 20),
  _Screen('1180×820', Size(1180, 820), top: 24, bottom: 20),
  _Screen('1366×1024', Size(1366, 1024), top: 24, bottom: 20),
];

void _useScreen(WidgetTester tester, _Screen screen) {
  useScreen(tester, screen.size);
  final padding = FakeViewPadding(top: screen.top, bottom: screen.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
}

void _expectFits(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  for (final state in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
    if (axisDirectionToAxis(state.widget.axisDirection) != Axis.vertical) continue;
    expect(state.position.maxScrollExtent, lessThanOrEqualTo(0.01),
        reason: '${state.context.widget.runtimeType} 要捲');
  }
  for (final fit in _fitPages(tester)) {
    expect(fit.scale, greaterThanOrEqualTo(_minScale), reason: '整頁縮太小');
  }
}

const _minScale = 0.7;

Iterable<RenderFitPage> _fitPages(WidgetTester tester) =>
    find.byType(FitPage).evaluate().map((e) {
      RenderFitPage? found;
      void visit(Element element) {
        if (found != null) return;
        if (element.renderObject case final RenderFitPage r) {
          found = r;
          return;
        }
        element.visitChildren(visit);
      }

      e.visitChildren(visit);
      return found!;
    });

void _report(WidgetTester tester, String page, _Screen screen) {
  final fits = _fitPages(tester).map((fit) => 'squeeze ${fit.squeeze.toStringAsFixed(2)} scale ${fit.scale.toStringAsFixed(3)}');
  // ignore: avoid_print
  print('FIT|$page|${screen.name}|${fits.isEmpty ? '(沒有 FitPage)' : fits.join(' / ')}');
}

Future<void> _settle(WidgetTester tester, [int rounds = 12]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _MemorySettingsStore extends KenkouSettingsStore {
  const _MemorySettingsStore();
  @override
  Future<KenkouSettings> load() async => const KenkouSettings();
}

Widget _framed(Widget page, int tab) => LayoutBuilder(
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
