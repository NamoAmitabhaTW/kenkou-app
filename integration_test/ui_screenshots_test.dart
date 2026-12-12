import 'dart:async';
import 'dart:io';

import 'package:face_mesh/face_mesh.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/app.dart';
import 'package:futuremode2026/core/media/motion_session_controller.dart';
import 'package:futuremode2026/core/media/pose_camera.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/core/media/song_clock.dart';
import 'package:futuremode2026/core/motion/motion.dart';
import 'package:futuremode2026/core/ui/adaptive_layout.dart';
import 'package:futuremode2026/core/ui/app_theme.dart';
import 'package:futuremode2026/core/ui/motion_session_page.dart';
import 'package:futuremode2026/core/ui/overlays.dart';
import 'package:futuremode2026/core/voice/cloud_speech_stream.dart';
import 'package:futuremode2026/features/kenkou/data/warmup_timeline.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/face_geometry.dart';
import 'package:futuremode2026/features/kenkou/domain/mouth_shape.dart';
import 'package:futuremode2026/features/kenkou/domain/session_runner.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/domain/feedback.dart';
import 'package:futuremode2026/features/kenkou/ui/session_hud.dart';
import 'package:futuremode2026/features/kenkou/ui/session_result_view.dart';
import 'package:futuremode2026/features/quiz/domain/question.dart';
import 'package:futuremode2026/features/quiz/ui/question_view.dart';
import 'package:futuremode2026/features/quiz/ui/play_page.dart' show QuizPhase;
import 'package:futuremode2026/features/quiz/ui/play_result_view.dart';
import 'package:futuremode2026/features/rhythm/data/song_timeline_repository.dart';
import 'package:futuremode2026/features/rhythm/domain/rhythm_song.dart';
import 'package:futuremode2026/firebase_options.dart';
import 'package:integration_test/integration_test.dart';

const _only = String.fromEnvironment('SHOTS_ONLY');
const _landscape = bool.fromEnvironment('SHOTS_LANDSCAPE');

bool _wants(String group) => _only.isEmpty || _only.split(',').contains(group);

Widget _tabletText(BuildContext context, Widget? child) =>
    TabletTextScale(child: child!);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> wait(WidgetTester tester, [int milliseconds = 800]) async {
    final end = DateTime.now().add(Duration(milliseconds: milliseconds));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<bool> waitFor(WidgetTester tester, Finder finder,
      {int seconds = 40, bool gone = false}) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
      if (finder.evaluate().isEmpty == gone) return true;
    }
    return false;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pump();
    await binding.takeScreenshot(name);
  }

  Future<void> back(WidgetTester tester) async {
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await wait(tester);
  }

  Finder tab(String label) => find.descendant(
      of: find.byType(NavigationBar), matching: find.text(label));

  testWidgets('UI 截圖', (tester) async {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    debugSpeechStreamOverride = _SilentSpeechStream.new;
    if (_landscape) {
      await SystemChrome.setPreferredOrientations(
          [DeviceOrientation.landscapeLeft]);
      await wait(tester, 1500);
    }

    final appFlow = _wants('home') || _wants('quiz') || _wants('games');
    if (appFlow) {
      await tester.pumpWidget(const FutureModeApp());
      await wait(tester, 1500);
    }

    if (_wants('home')) {
      await shot(tester, '01_tab_kenkou');

      await tester.tap(find.text('先做暖身'));
      await wait(tester, 1500);
      await shot(tester, '01b_warmup_intro');
      await back(tester);

      await tester.tap(tab('小遊戲'));
      await wait(tester);
      await shot(tester, '02_tab_games');

      await tester.tap(find.text('跟著音樂動一動'));
      await wait(tester, 1000);
      await shot(tester, '02b_rhythm_songs');
      await tester.tap(find.text(rhythmSongs.first.title));
      await wait(tester, 1500);
      await shot(tester, '02c_rhythm_intro');
      await back(tester);
      await back(tester);

      await tester.tap(tab('玩AI'));
      await wait(tester, 1500);
      await shot(tester, '03_tab_ai');
    }

    if (_wants('quiz')) {
      await tester.tap(tab('小遊戲'));
      await wait(tester);
      await tester.tap(find.text('快問快答'));
      await wait(tester, 1500);
      await shot(tester, '04_quiz_home');

      await tester.tap(find.byTooltip('設定'));
      await wait(tester, 1000);
      await shot(tester, '05_quiz_family_menu');
      await tester.tap(find.text('題庫'));
      await wait(tester, 1500);
      await shot(tester, '05b_quiz_bank');
      await back(tester);
      await back(tester);
    }

    if (_wants('games')) {
      await tester.tap(tab('小遊戲'));
      await wait(tester);

      await tester.tap(find.text('小精靈吃金幣'));
      if (await waitFor(tester, find.text('要開始囉！'), seconds: 60)) {
        await wait(tester, 300);
        await shot(tester, '06_pacman_countdown');
        await wait(tester, 4000);
        await shot(tester, '07_pacman_playing');
      }
      await back(tester);

      await tester.tap(find.text('俄羅斯方塊'));
      await waitFor(tester, find.text('正在準備語音辨識'), gone: true);
      await wait(tester, 4000);
      await shot(tester, '08_tetris_playing');
      await tester.tap(find.text('結算'));
      await wait(tester, 1000);
      await shot(tester, '09_tetris_result');
      await back(tester);
    }

    if (_wants('quiz')) {
      Future<void> quiz(String name, QuizPhase phase, int? selected) async {
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          builder: _tabletText,
          home: Scaffold(
            body: SafeArea(
              child: QuizQuestionView(
                question: const QuizQuestion(
                  id: 'shot',
                  questionText: '早餐喝的豆漿,是用什麼做的?',
                  optionA: '黃豆',
                  optionB: '綠豆',
                ),
                index: 0,
                phase: phase,
                imagePath: null,
                remainingSeconds: 12,
                totalSeconds: 15,
                selected: selected,
                onAnswer: (_) {},
                onExit: () {},
              ),
            ),
          ),
        ));
        await wait(tester, 700);
        await shot(tester, name);
      }

      await quiz('10_quiz_answering', QuizPhase.answering, null);
      await quiz('11_quiz_wrong', QuizPhase.feedback, 2);
      await quiz('12_quiz_correct', QuizPhase.feedback, 1);

      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        builder: _tabletText,
        home: const Scaffold(
          body: SafeArea(
            child: QuizResultView(correctCount: 8),
          ),
        ),
      ));
      await wait(tester);
      await shot(tester, '13_quiz_result');
    }

    if (_wants('kenkou')) {
      final steps = buildProgram(const KenkouSettings());
      Future<void> kenkou(String name, ExerciseStep step,
          {FeedbackMessage? feedback, bool holding = false}) async {
        final session = KenkouSession(
            steps: [step], defaultHold: const Duration(seconds: 3));
        if (holding) session.onFaceScore(0.9);
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          builder: _tabletText,
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                const _FakeCamera(),
                const ScrimGradient(),
                SafeArea(
                  child: SessionHud(
                    session: session,
                    settings: const KenkouSettings(),
                    step: session.step,
                    frame: const FaceFrame(hasFace: false),
                    classifier: MouthShapeClassifier(),
                    lips: LipsClosedDetector(),
                    targetScore: 0,
                    voiceReady: true,
                    feedback: feedback,
                    countdown: 8,
                    lastHeard: null,
                    lastHeardDebug: '',
                    onExit: () {},
                    onPause: () {},
                    onSkip: () {},
                    onCountManually: () {},
                  ),
                ),
              ],
            ),
          ),
        ));
        await wait(tester, 700);
        await shot(tester, name);
      }

      final lips = steps.firstWhere((s) => s.id == 'lips_u_i');
      await kenkou('14_kenkou_lips_hold', lips,
          feedback: const FeedbackMessage('很好!維持住', FeedbackTone.hold),
          holding: true);
      await kenkou('15_kenkou_lips_nudge', lips,
          feedback: const FeedbackMessage('再用力一點', FeedbackTone.nudge));
      await kenkou('16_kenkou_pataka',
          steps.firstWhere((s) => s.id.startsWith('pataka_')));
      await kenkou('17_kenkou_guided',
          steps.firstWhere((s) => s.mode == StepMode.guided));

      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        builder: _tabletText,
        home: const Scaffold(
          body: CalibrationOverlay(
              headline: '嘴巴放鬆\n看著螢幕', progress: 0.4, hasFace: false),
        ),
      ));
      await wait(tester);
      await shot(tester, '18_kenkou_calibration');

      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        builder: _tabletText,
        home: Scaffold(
          body: SafeArea(
            child: SessionResultView(
                completed: steps.length - 2,
                total: steps.length,
                at: DateTime(2026, 10, 22, 15, 29)),
          ),
        ),
      ));
      await wait(tester, 1500);
      await shot(tester, '19_kenkou_result');
    }

    if (_wants('motion')) {
      final warmup = await loadWarmupTimeline();
      final move1 = await const SongTimelineRepository().load(rhythmSongs.first);
      var round = 0;

      Future<void> motion(String name, _FakeMotion fake,
          {bool isWarmup = false}) async {
        await tester.pumpWidget(MaterialApp(
          key: ValueKey('motion-${round++}'),
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          builder: _tabletText,
          home: MotionSessionPage(
            timeline: fake.timeline,
            title: isWarmup ? '暖身動作' : fake.timeline.title,
            introduction: '',
            isWarmup: isWarmup,
            activityType: isWarmup ? ActivityType.warmup : ActivityType.rhythm,
            completionActions: isWarmup
                ? [
                    MotionCompletionAction(label: '接著做健口操', onPressed: () {}),
                    MotionCompletionAction(
                        label: '回首頁', onPressed: () {}, secondary: true),
                  ]
                : [
                    MotionCompletionAction(label: '再玩一次', onPressed: () {}),
                    MotionCompletionAction(label: '換一首', onPressed: () {}),
                    MotionCompletionAction(
                        label: '回首頁', onPressed: () {}, secondary: true),
                  ],
            debugController: fake.session,
            debugPreview: const _FakeCamera(),
          ),
        ));
        await wait(tester, 900);
        await shot(tester, name);
      }

      final landscape =
          tester.view.physicalSize.width > tester.view.physicalSize.height;

      await motion(
        '20_warmup_calibrating',
        _FakeMotion(warmup,
            landscape: landscape,
            phase: MotionSessionPhase.calibrating,
            people: const [_Person(0.5)],
            calibrateSeconds: 1.5),
        isWarmup: true,
      );
      await motion(
        '21_warmup_playing',
        _FakeMotion(warmup,
            landscape: landscape,
            at: 44,
            people: const [_Person(0.5, move: BodyMove.headUp)]),
        isWarmup: true,
      );
      await motion(
        '22_rhythm_two_people',
        _FakeMotion(move1, landscape: landscape, at: 28, people: const [
          _Person(0.28, size: 0.62, move: BodyMove.armsOpen),
          _Person(0.72, size: 0.62, misses: {1}),
        ]),
      );
      await motion(
        '23_rhythm_paused',
        _FakeMotion(move1,
            landscape: landscape,
            at: 20,
            paused: true,
            people: const [_Person(0.5, move: BodyMove.raiseRight)]),
      );
      await motion(
        '24_warmup_done',
        _FakeMotion(warmup,
            landscape: landscape,
            phase: MotionSessionPhase.completed,
            at: warmup.duration ?? 96,
            people: const [_Person(0.5, misses: {3})]),
        isWarmup: true,
      );
      await motion(
        '25_rhythm_done',
        _FakeMotion(move1,
            landscape: landscape,
            phase: MotionSessionPhase.completed,
            at: move1.duration ?? 96,
            people: const [
              _Person(0.28, size: 0.62),
              _Person(0.72, size: 0.62, misses: {1, 4, 7}),
            ]),
      );
    }
  });
}

class _SilentSpeechStream implements SpeechStreamConnection {
  _SilentSpeechStream() {
    _done.future.ignore();
  }

  final _done = Completer<SpeechStreamSummary>();

  @override
  Future<SpeechStreamSummary> get completed => _done.future;

  @override
  int get maximumAudioSeconds => kMaxStreamingSeconds;

  @override
  Future<void> start({
    required String exerciseId,
    required bool adaptation,
    required String provider,
    required void Function(String, bool) onResult,
    required void Function(Object) onError,
  }) async {}

  @override
  void addAudio(Uint8List bytes) {}

  @override
  Future<SpeechStreamSummary> finish() async =>
      const SpeechStreamSummary(audioSeconds: 0);

  @override
  Future<void> cancel() async {
    if (!_done.isCompleted) {
      _done.completeError(const SpeechStreamException('即時辨識已取消。'));
    }
  }
}

class _FakeCamera extends StatelessWidget {
  const _FakeCamera();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF55524E), Color(0xFFB9B1A6)],
          ),
        ),
      );
}

class _Person {
  const _Person(this.center, {this.size = 1, this.move, this.misses = const {}});

  final double center;

  final double size;

  final BodyMove? move;

  final Set<int> misses;
}

class _FakeMotion {
  _FakeMotion(
    this.timeline, {
    required bool landscape,
    required List<_Person> people,
    MotionSessionPhase phase = MotionSessionPhase.playing,
    double at = 0,
    double calibrateSeconds = 4,
    bool paused = false,
  }) {
    final clock = SongClock(now: () => 0)..synchronize(at);
    session = MotionSessionController(
      timeline: timeline,
      clock: clock,
    );
    session.phase = phase;
    session.paused = paused;

    final imageSize = landscape ? const Size(1280, 720) : const Size(720, 1280);
    final tracker = PersonTracker();
    PoseCameraFrame? frame;
    var t = 0.0;
    PoseCameraFrame frameAt(double seconds, {bool moving = false}) =>
        PoseCameraFrame(
          rawFrame: PoseFrame(
            people: [
              for (final person in people)
                _pose(person, imageSize, moving ? person.move : null),
            ],
            imageSize: imageSize,
            timestampMs: (seconds * 1000).round(),
            inferenceMs: 18,
          ),
          model: PoseModel.lite,
          fps: 30,
          averageInferenceMs: 18,
        );
    for (; t <= calibrateSeconds; t += 1 / 30) {
      frame = frameAt(t);
      tracker.update(frame.poses, t);
    }
    if (phase != MotionSessionPhase.calibrating) {
      frame = frameAt(t + 1 / 30, moving: true);
      tracker.update(frame.poses, t + 1 / 30);
    }
    session.frame = frame;
    session.people = tracker.people;

    final owner = <int, _Person>{
      for (final entry in tracker.people.entries)
        entry.key: people.reduce((a, b) =>
            ((1 - a.center) - entry.value.screenX).abs() <=
                    ((1 - b.center) - entry.value.screenX).abs()
                ? a
                : b),
    };

    final judge = CueJudge(timeline: timeline);
    final claps = {for (final id in owner.keys) id: 0};
    CueJudgeSnapshot? snapshot;
    for (var s = 0.0; s <= at; s += 0.1) {
      final index = timeline.currentCueIndexAt(s);
      final results = <int, PersonMotionResult>{};
      for (final MapEntry(key: id, value: person) in owner.entries) {
        final hit = index != null && !person.misses.contains(index);
        final cue = index == null ? null : timeline.cues[index];
        if (hit && cue!.move == BodyMove.clap && ((s * 10).round() % 4 == 0)) {
          claps[id] = claps[id]! + 1;
        }
        results[id] = PersonMotionResult(
          moves: {
            for (final move in BodyMove.values)
              move: MoveResult(
                status: hit && cue!.move == move
                    ? MoveStatus.achieved
                    : MoveStatus.notAchieved,
                progress: hit && cue!.move == move ? 1.2 : 0.2,
              ),
          },
          clapCount: claps[id]!,
        );
      }
      snapshot = judge.update(s, results);
    }
    session.score = snapshot;
    session.achievementPulse = 1;
  }

  final SongTimeline timeline;
  late final MotionSessionController session;

  static const _seated = <int, (double, double)>{
    0: (0.5, 0.37),
    1: (0.52, 0.31),
    2: (0.53, 0.31),
    3: (0.54, 0.31),
    4: (0.48, 0.31),
    5: (0.47, 0.31),
    6: (0.46, 0.31),
    7: (0.57, 0.35),
    8: (0.43, 0.35),
    9: (0.52, 0.4),
    10: (0.48, 0.4),
    11: (0.65, 0.6),
    12: (0.35, 0.6),
    13: (0.7, 0.8),
    14: (0.3, 0.8),
    15: (0.6, 0.93),
    16: (0.4, 0.93),
    17: (0.61, 0.95),
    18: (0.39, 0.95),
    19: (0.6, 0.955),
    20: (0.4, 0.955),
    21: (0.59, 0.94),
    22: (0.41, 0.94),
  };

  static Map<int, (double, double)> _moved(BodyMove? move) => switch (move) {
        BodyMove.headUp => {0: (0.5, 0.33)},
        BodyMove.raiseLeft => {15: (0.65, 0.47), 13: (0.67, 0.53), 19: (0.65, 0.45)},
        BodyMove.raiseRight => {16: (0.35, 0.47), 14: (0.33, 0.53), 20: (0.35, 0.45)},
        BodyMove.armsOpen => {
            15: (0.91, 0.6),
            16: (0.09, 0.6),
            13: (0.82, 0.6),
            14: (0.18, 0.6),
            19: (0.94, 0.6),
            20: (0.06, 0.6),
          },
        _ => const {},
      };

  static PosePerson _pose(_Person person, Size imageSize, BodyMove? move) {
    final points = {..._seated, ..._moved(move)};
    final squeeze = imageSize.width > imageSize.height
        ? imageSize.height / imageSize.width * (720 / 1280)
        : 1.0;
    final k = person.size;
    return PosePerson(landmarks: [
      for (var i = 0; i < 33; i++)
        if (points[i] case (final x, final y))
          PoseLandmark(
            x: person.center + (x - 0.5) * k * squeeze,
            y: 0.62 + (y - 0.62) * k,
            visibility: 0.99,
            presence: 0.99,
          )
        else
          const PoseLandmark(x: 0.5, y: 1.3, visibility: 0, presence: 0),
    ]);
  }
}
