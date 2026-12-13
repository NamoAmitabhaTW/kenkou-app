import 'dart:ui' as ui;

import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/kit/common_widgets.dart';
import 'package:futuremode2026/core/ui/kit/buttons.dart';
import 'package:futuremode2026/core/ui/kit/progress.dart';
import 'package:futuremode2026/features/kenkou/domain/face_geometry.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/mouth_shape.dart';
import 'package:futuremode2026/features/kenkou/domain/session_runner.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/ui/face_markers.dart';
import 'package:futuremode2026/features/kenkou/domain/feedback.dart';
import 'package:futuremode2026/features/kenkou/ui/feedback_badge.dart';
import 'package:futuremode2026/features/kenkou/ui/session_hud.dart';

import 'support/face_frames.dart';

const _hold = Duration(milliseconds: 3000);

const _nudge = FeedbackMessage('再用力一點', FeedbackTone.nudge);
const _holding = FeedbackMessage('很好!維持住', FeedbackTone.hold);

void useNarrowPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void completeShape(KenkouSession session) {
  session.onFaceScore(0.9);
  session.tracker!.held = session.tracker!.requiredHold;
  session.onFaceScore(0.9);
}

void main() {
  group('動作卡', () {
    Future<void> pumpHud(
      WidgetTester tester,
      KenkouSession session, {
      FeedbackMessage? feedback,
      bool voiceReady = false,
      int countdown = 10,
      VoidCallback? onCountManually,
    }) {
      return tester.pumpWidget(MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: SessionHud(
            session: session,
            settings: const KenkouSettings(),
            step: session.step,
            frame: const FaceFrame(hasFace: false),
            classifier: MouthShapeClassifier(),
            lips: LipsClosedDetector(),
            targetScore: 0,
            voiceReady: voiceReady,
            feedback: feedback,
            countdown: countdown,
            lastHeard: null,
            lastHeardDebug: '',
            onExit: () {},
            onPause: () {},
            onSkip: () {},
            onCountManually: onCountManually ?? () {},
          ),
        ),
      ));
    }

    testWidgets('每個動作(含每一段提示)在窄螢幕上都放得下', (tester) async {
      useNarrowPhone(tester);

      final steps = buildProgram(const KenkouSettings());
      final session = KenkouSession(steps: steps, defaultHold: _hold);
      while (!session.isFinished) {
        final step = session.step;
        final feedback = step.mode == StepMode.guided ? null : _nudge;
        await pumpHud(tester, session, feedback: feedback);
        expect(find.text(step.section), findsOneWidget, reason: step.id);
        if (step.detail != null) {
          expect(find.text(step.detail!), findsOneWidget, reason: step.id);
        }
        if (step.caution != null) {
          expect(find.text(step.caution!), findsOneWidget, reason: step.id);
        }

        if (step.mode == StepMode.guided) {
          expect(find.text(session.currentCue!.text), findsOneWidget);
          while (session.completeGuided() == SessionEvent.partial) {
            await pumpHud(tester, session);
            expect(find.text(session.currentCue!.text), findsOneWidget,
                reason: step.id);
          }
        }
        session.skip();
        session.advance();
      }
    });

    testWidgets('上方寫第幾段、還剩幾個;最後一個寫「最後一個」', (tester) async {
      final steps = buildProgram(const KenkouSettings());
      final session = KenkouSession(steps: steps, defaultHold: _hold);

      await pumpHud(tester, session);
      expect(find.text('第 1 段：嘴唇臉頰　還剩 18 個'), findsOneWidget);
      expect(find.byType(SegmentBar), findsOneWidget);

      while (session.step.id != 'pataka_pa_1') {
        session.skip();
        session.advance();
      }
      await pumpHud(tester, session);
      expect(find.text('第 2 段：發音　還剩 14 個'), findsOneWidget);
      final bar = tester.widget<SegmentBar>(find.byType(SegmentBar));
      expect(bar.weights, [4, 8, 4, 3]);
      expect(bar.current, 1);

      while (session.index < steps.length - 1) {
        session.skip();
        session.advance();
      }
      await pumpHud(tester, session);
      expect(find.text('第 4 段：按摩　最後一個'), findsOneWidget);
    });

    testWidgets('口唇體操:先大字顯示「屋～」,做到了才換「衣～」,兩個都做到算一組',
        (tester) async {
      final lips = buildProgram(const KenkouSettings(faceReps: 5))
          .firstWhere((step) => step.id == 'lips_u_i');
      final session = KenkouSession(steps: [lips], defaultHold: _hold);

      await pumpHud(tester, session);
      expect(find.text('嘴唇往前噘起'), findsOneWidget);
      expect(find.text('屋～'), findsOneWidget);
      expect(find.text('衣～'), findsNothing, reason: '一次只顯示一個嘴型');
      expect(find.text('第 1 / 5 組'), findsOneWidget);

      completeShape(session);
      await pumpHud(tester, session);
      expect(find.text('嘴角往兩邊拉開'), findsOneWidget);
      expect(find.text('衣～'), findsOneWidget);
      expect(find.text('屋～'), findsNothing);
      expect(find.text('第 1 / 5 組'), findsOneWidget);

      completeShape(session);
      await pumpHud(tester, session);
      expect(find.text('屋～'), findsOneWidget);
      expect(find.text('第 2 / 5 組'), findsOneWidget);
    });

    testWidgets('回饋是動作卡下面另一個元件,動作的大字不會被換掉', (tester) async {
      final face = buildProgram(const KenkouSettings())
          .firstWhere((step) => step.mode == StepMode.face);
      final session = KenkouSession(steps: [face], defaultHold: _hold);

      await pumpHud(tester, session, feedback: _nudge);
      expect(find.text('嘴唇往前噘起'), findsOneWidget);
      expect(find.byType(FeedbackBadge), findsOneWidget);
      expect(find.text('再用力一點'), findsOneWidget);
      expect(tester.getRect(find.byType(FeedbackBadge)).top,
          greaterThan(tester.getRect(find.byType(LinearProgressIndicator)).bottom));

      await pumpHud(tester, session);
      expect(find.text('嘴唇往前噘起'), findsOneWidget);
      expect(find.byType(FeedbackBadge), findsNothing);
    });

    testWidgets('回饋出現、消失時,動作卡不會被推動', (tester) async {
      final face = buildProgram(const KenkouSettings())
          .firstWhere((step) => step.mode == StepMode.face);
      final session = KenkouSession(steps: [face], defaultHold: _hold);

      await pumpHud(tester, session);
      final without = tester.getRect(find.text('嘴唇往前噘起'));
      await pumpHud(tester, session, feedback: _nudge);
      expect(tester.getRect(find.text('嘴唇往前噘起')), without);
    });

    testWidgets('發音體操:要說的音放在提示字右邊,放到最大,不放部位的說明;有 +1 鍵',
        (tester) async {
      final pa = buildProgram(const KenkouSettings(patakaReps: 8))
          .firstWhere((step) => step.id == 'pataka_pa_1');
      final session = KenkouSession(steps: [pa], defaultHold: _hold);
      session.countManually();

      await pumpHud(tester, session);
      expect(find.text('說一次,再按 +1'), findsOneWidget);
      expect(find.text('怕'), findsOneWidget);
      expect(find.text('1 / 8 次'), findsOneWidget);
      expect(find.text('嘴唇先閉緊,再用力彈開'), findsNothing);
      final prompt = tester.getRect(find.text('說一次,再按 +1'));
      final sound = tester.getRect(find.text('怕'));
      expect(sound.left, greaterThan(prompt.right));
      expect(sound.top, lessThan(prompt.bottom));
    });

    testWidgets('語音辨識起來了:寫「大聲說」,沒有 +1 鍵;連不上才改成「說一次,再按 +1」',
        (tester) async {
      final pa = buildProgram(const KenkouSettings(patakaReps: 8))
          .firstWhere((step) => step.id == 'pataka_pa_1');
      final session = KenkouSession(steps: [pa], defaultHold: _hold);

      await pumpHud(tester, session, voiceReady: true);
      expect(find.text('大聲說'), findsOneWidget);
      expect(find.text('說一次,再按 +1'), findsNothing);
      expect(find.text('怕'), findsOneWidget);
      expect(find.text('+1'), findsNothing);
      expect(find.text('休息一下'), findsOneWidget);
      final prompt = tester.getRect(find.text('大聲說'));
      final sound = tester.getRect(find.text('怕'));
      expect(sound.left, greaterThan(prompt.right));
      expect(sound.top, lessThan(prompt.bottom));
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

      await pumpHud(tester, session);
      expect(find.text('大聲說'), findsNothing);
      expect(find.text('說一次,再按 +1'), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);
    });

    testWidgets('回饋「再說一次」放在動作卡下面', (tester) async {
      final pa = buildProgram(const KenkouSettings())
          .firstWhere((step) => step.id == 'pataka_pa_1');
      final session = KenkouSession(steps: [pa], defaultHold: _hold);

      await pumpHud(tester, session,
          voiceReady: true,
          feedback: const FeedbackMessage('再說一次「怕」', FeedbackTone.nudge));
      expect(find.text('再說一次「怕」'), findsOneWidget);
      expect(tester.getRect(find.text('再說一次「怕」')).top,
          greaterThan(tester.getRect(find.text('怕')).bottom));
    });

    testWidgets('+1 鍵只在發音體操出現,按了就叫一次計次;做完這個動作就按不了', (tester) async {
      var taps = 0;
      final pa = buildProgram(const KenkouSettings(patakaReps: 1))
          .firstWhere((step) => step.id == 'pataka_pa_1');
      final session = KenkouSession(steps: [pa], defaultHold: _hold);

      await pumpHud(tester, session, onCountManually: () => taps++);
      await tester.tap(find.text('+1'));
      expect(taps, 1);

      session.countManually();
      await pumpHud(tester, session, onCountManually: () => taps++);
      expect(tester.widget<AppButton>(find.widgetWithText(AppButton, '+1')).onPressed,
          isNull, reason: '次數到了,等換下一個動作');

      final lips = buildProgram(const KenkouSettings())
          .firstWhere((step) => step.id == 'lips_u_i');
      await pumpHud(tester, KenkouSession(steps: [lips], defaultHold: _hold));
      expect(find.text('+1'), findsNothing);
    });

    testWidgets('+1 鍵跟休息、跳過一樣高;手機、平板橫放 +1 固定寬,休息、跳過不放圖示', (tester) async {
      final pa = buildProgram(const KenkouSettings())
          .firstWhere((step) => step.id == 'pataka_pa_1');
      final session = KenkouSession(steps: [pa], defaultHold: _hold);
      Rect rectOf(String label) => tester.getRect(find.widgetWithText(AppButton, label));
      Future<void> pumpAt(Size size) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        return pumpHud(tester, session);
      }

      addTearDown(tester.view.reset);
      await pumpAt(const Size(360, 740));
      expect(rectOf('+1').width, 86);
      expect(rectOf('+1').height, rectOf('休息一下').height);
      expect(find.byIcon(Icons.pause_rounded), findsNothing);
      expect(find.byIcon(Icons.skip_next_rounded), findsNothing);

      await pumpAt(const Size(1366, 1024));
      expect(rectOf('+1').width, 130);
      expect(find.byIcon(Icons.pause_rounded), findsNothing);

      await pumpAt(const Size(1024, 1366));
      expect(rectOf('+1').width, moreOrLessEquals(rectOf('休息一下').width));
      expect(rectOf('+1').width, moreOrLessEquals(rectOf('跳過這個動作').width));
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('維持時間設到最長(5 秒):「維持住」和還要撐幾秒放在回饋元件上,不畫進度條',
        (tester) async {
      useNarrowPhone(tester);
      final lips = buildProgram(const KenkouSettings())
          .firstWhere((step) => step.id == 'lips_u_i');
      final session = KenkouSession(
          steps: [lips], defaultHold: const Duration(seconds: 5));

      await pumpHud(tester, session);
      expect(find.text('嘴唇往前噘起'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      session.onFaceScore(0.95);
      await pumpHud(tester, session, feedback: _holding);
      expect(find.text('很好!維持住'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);

      session.tracker!.held = const Duration(seconds: 2);
      await pumpHud(tester, session, feedback: _holding);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('維持時間短(預設 3 秒):畫進度條,回饋不帶秒數', (tester) async {
      useNarrowPhone(tester);
      final lips = buildProgram(const KenkouSettings())
          .firstWhere((step) => step.id == 'lips_u_i');
      final session = KenkouSession(steps: [lips], defaultHold: _hold);

      session.onFaceScore(0.95);
      await pumpHud(tester, session, feedback: _holding);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('很好!維持住'), findsOneWidget);
      expect(find.text(' 秒'), findsNothing);
    });

    testWidgets('引導步驟:名稱小字、動作大字,重複的分段顯示第幾組', (tester) async {
      final cheeks = buildProgram(const KenkouSettings(faceReps: 5))
          .firstWhere((step) => step.id == 'cheek_puff_suck');
      final session = KenkouSession(steps: [cheeks], defaultHold: _hold);

      await pumpHud(tester, session, countdown: 5);
      expect(find.text('嘴唇與臉頰體操'), findsOneWidget);
      expect(find.text('鼓起臉頰'), findsOneWidget);
      expect(find.text('第 1 / 5 組'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);

      session.completeGuided();
      session.completeGuided();
      await pumpHud(tester, session, countdown: 5);
      expect(find.text('鼓起臉頰'), findsOneWidget);
      expect(find.text('第 2 / 5 組'), findsOneWidget);
    });
  });

  group('回饋元件', () {
    Future<void> pumpBadge(WidgetTester tester, FeedbackMessage message,
        {int? seconds}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(child: FeedbackBadge(message: message, seconds: seconds)),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('「很好!維持住」是平安說的;帶倒數秒數時不放平安,讓秒數大一點;提醒不放',
        (tester) async {
      await pumpBadge(tester, _holding);
      expect(find.text('很好!維持住'), findsOneWidget);
      expect(find.byType(PinganFace), findsOneWidget);

      await pumpBadge(tester, _holding, seconds: 7);
      expect(find.byType(PinganFace), findsNothing);
      expect(find.text('7'), findsOneWidget);
      expect(find.text(' 秒'), findsOneWidget);
      double size(String text) =>
          tester.widget<Text>(find.text(text)).style!.fontSize!;
      expect(size(' 秒'), size('很好!維持住'));
      expect(size('7'), greaterThan(size('很好!維持住')));

      await pumpBadge(tester, _nudge);
      expect(find.byType(PinganFace), findsNothing);
    });

    testWidgets('沒有給秒數就不顯示倒數', (tester) async {
      await pumpBadge(tester, _holding);
      expect(find.text(' 秒'), findsNothing);
    });
  });

  group('回饋', () {
    ExerciseStep faceStep() => ExerciseStep(
          id: 'a',
          section: 's',
          mode: StepMode.face,
          shapes: const [MouthShape.a],
          reps: 3,
        );

    test('跟著嘴型狀態:差一點是提醒、維持中、沒在做就不講', () {
      final step = KenkouSession(steps: [faceStep()], defaultHold: _hold);
      expect(holdFeedback(step), isNull, reason: '還沒開始做,不用講話');

      step.onFaceScore(0.75);
      expect(holdFeedback(step), _nudge);

      step.onFaceScore(0.9);
      expect(holdFeedback(step), _holding, reason: '「很好」併在維持住裡,不另外跳');

      step.onFaceScore(0.1);
      expect(holdFeedback(step), isNull);
    });

    test('做完那一刻不另外講「很好」', () {
      final step = KenkouSession(steps: [faceStep()], defaultHold: _hold);
      step.onFaceScore(0.9);
      step.tracker!.held = step.tracker!.requiredHold;
      step.onFaceScore(0.9);
      expect(step.tracker!.state, HoldState.completed);
      expect(holdFeedback(step), isNull);
    });

    test('引導步驟不講', () {
      const guided = ExerciseStep(
        id: 'g',
        section: 's',
        mode: StepMode.guided,
        cues: [GuidedCue('做', seconds: 5)],
      );
      expect(holdFeedback(KenkouSession(steps: [guided], defaultHold: _hold)),
          isNull);
    });

    test('同一句話、同一個語氣才算相同 —— 穩定判斷靠這個', () {
      expect(const FeedbackMessage('很好!維持住', FeedbackTone.hold), _holding);
      expect(const FeedbackMessage('很好!維持住', FeedbackTone.nudge),
          isNot(_holding));
    });

    Duration ms(int n) => Duration(milliseconds: n);

    test('新的字要連續 0.4 秒都一樣才換上去', () {
      final shown = SettledValue<String?>(ms(400), null);
      final t0 = DateTime(2026);
      expect(shown.update('再用力一點', t0), isNull);
      expect(shown.update('再用力一點', t0.add(ms(399))), isNull);
      expect(shown.update('再用力一點', t0.add(ms(400))), '再用力一點');
    });

    test('中途跳回原本的值就重新計時,抖動被濾掉', () {
      final shown = SettledValue<String?>(ms(400), null);
      final t0 = DateTime(2026);
      shown.update('再用力一點', t0);
      shown.update(null, t0.add(ms(200)));
      shown.update('再用力一點', t0.add(ms(300)));
      expect(shown.update('再用力一點', t0.add(ms(650))), isNull,
          reason: '從 300 毫秒重新算,還不到 0.4 秒');
      expect(shown.update('再用力一點', t0.add(ms(700))), '再用力一點');
    });

    test('換動作時直接清掉,不等', () {
      final shown = SettledValue<String?>(ms(400), '維持住');
      shown.reset(null);
      expect(shown.value, isNull);
    });
  });

  group('臉上的標記', () {
    testWidgets('每一種標記在呼吸動畫的各個時間點都畫得出來', (tester) async {
      final frame = contourFrame();
      for (final marker in FaceMarker.values) {
        for (final pulse in const [0.0, 0.37, 0.99]) {
          final recorder = ui.PictureRecorder();
          FaceMarkerPainter(
            frame: frame,
            marker: marker,
            side: FaceSide.left,
            pulse: pulse,
          ).paint(Canvas(recorder), const Size(390, 844));
          recorder.endRecording().dispose();
        }
      }
    });

    testWidgets('沒有臉或沒有輪廓資料時什麼都不畫,也不會出錯', (tester) async {
      for (final frame in [
        const FaceFrame(hasFace: false),
        const FaceFrame(hasFace: true),
      ]) {
        for (final marker in FaceMarker.values) {
          final recorder = ui.PictureRecorder();
          FaceMarkerPainter(frame: frame, marker: marker, side: FaceSide.right)
              .paint(Canvas(recorder), const Size(390, 844));
          recorder.endRecording().dispose();
        }
      }
    });
  });
}
