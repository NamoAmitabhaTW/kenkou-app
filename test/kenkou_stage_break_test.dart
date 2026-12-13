import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/voice/syllable.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/domain/voice_prompts.dart';
import 'package:futuremode2026/features/kenkou/ui/session_controller.dart';

import 'support/face_frames.dart';
import 'support/fake_kenkou_devices.dart';
import 'support/memory_activity_log.dart';

void main() {
  late FakeKenkouDevices fakeDevices;
  late FakeClock clock;
  late MemoryActivityLog log;
  late KenkouSessionController controller;

  KenkouSessionController create() {
    fakeDevices = FakeKenkouDevices();
    clock = FakeClock();
    log = MemoryActivityLog();
    return KenkouSessionController(
      settings: const KenkouSettings(),
      devices: fakeDevices.devices,
      log: log,
      now: clock.call,
    );
  }

  Future<void> bootAndCalibrate(WidgetTester tester) async {
    await controller.boot();
    await tester.pump();
    for (var i = 0; i < 70; i++) {
      clock.advance(const Duration(milliseconds: 100));
      fakeDevices.camera.emit(contourFrame());
    }
    await tester.pump();
  }

  Future<void> finishFirstStage(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      expect(controller.stageBreak, isNull, reason: '第一段還沒做完');
      controller.skip();
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  testWidgets('第一段做完:停在段落完成頁,念「第一段完成了」,下一段還沒開始', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);
    await finishFirstStage(tester);

    final pause = controller.stageBreak!;
    expect(pause.finished, KenkouStage.lipsCheeks);
    expect(pause.next, KenkouStage.voice);
    expect(pause.nextSteps, 8);
    expect(controller.currentStep, isNull, reason: '畫面不顯示下一個動作');
    expect(controller.session.step.id, 'pataka_pa_1');
    expect(fakeDevices.prompts.said.last, VoicePrompts.stageDone(KenkouStage.lipsCheeks));
    expect(fakeDevices.prompts.said, isNot(contains('k10')), reason: '發音的開場還沒念');
    expect(fakeDevices.speech.starts, isNot(contains('pa_8')), reason: '還沒開始聽');
    controller.dispose();
  });

  testWidgets('停著的時候:說話、按 +1、跳過都不算', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);
    await finishFirstStage(tester);

    clock.advance(const Duration(milliseconds: 700));
    fakeDevices.speech.hear(Syllable.pa, clock());
    controller.countManually();
    controller.skip();
    await tester.pump(const Duration(milliseconds: 300));

    expect(controller.session.reps, 0);
    expect(controller.session.step.id, 'pataka_pa_1');
    expect(controller.stageBreak, isNotNull);
    controller.dispose();
  });

  testWidgets('口令念完才倒數,5 秒後自動開始下一段', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);
    fakeDevices.prompts.speakOnSay = true;
    await finishFirstStage(tester);

    expect(controller.countdown, KenkouSessionController.stageBreakSeconds);
    await tester.pump(const Duration(seconds: 3));
    expect(controller.countdown, KenkouSessionController.stageBreakSeconds);
    expect(controller.stageBreak, isNotNull);

    fakeDevices.prompts.finishSpeaking();
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(controller.countdown, 1);
    expect(controller.stageBreak, isNotNull);

    await tester.pump(const Duration(seconds: 1));
    expect(controller.stageBreak, isNull);
    expect(controller.currentStep?.id, 'pataka_pa_1');
    expect(fakeDevices.speech.starts.last, 'pa_8');
    expect(fakeDevices.prompts.said.sublist(fakeDevices.prompts.said.length - 2), ['k10', 'k11']);
    controller.dispose();
  });

  testWidgets('口令一直念不完:等滿上限就開始倒數,照樣自動開始下一段', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);
    fakeDevices.prompts.speakOnSay = true;
    await finishFirstStage(tester);

    const limit = KenkouSessionController.promptWaitLimit;
    await tester.pump(limit - const Duration(seconds: 1));
    expect(controller.countdown, KenkouSessionController.stageBreakSeconds);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: KenkouSessionController.stageBreakSeconds));

    expect(controller.stageBreak, isNull);
    expect(controller.currentStep?.id, 'pataka_pa_1');
    controller.dispose();
  });

  testWidgets('按「繼續」馬上開始下一段', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);
    await finishFirstStage(tester);

    controller.continueAfterBreak();
    await tester.pump();

    expect(controller.stageBreak, isNull);
    expect(controller.currentStep?.id, 'pataka_pa_1');
    expect(fakeDevices.speech.starts.last, 'pa_8');
    await tester.pump(const Duration(seconds: 10));
    expect(controller.currentStep?.id, 'pataka_pa_1');
    controller.dispose();
  });

  testWidgets('再休息一下:倒數停住;繼續就開始下一段', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);
    await finishFirstStage(tester);

    controller.pause();
    await tester.pump(const Duration(seconds: 30));
    expect(controller.isPaused, isTrue);
    expect(controller.stageBreak, isNotNull, reason: '休息時不會自己開始');
    expect(controller.resumeText, '大聲說「怕」');

    controller.resume();
    await tester.pump();
    expect(controller.isPaused, isFalse);
    expect(controller.stageBreak, isNull);
    expect(controller.currentStep?.id, 'pataka_pa_1');
    expect(fakeDevices.prompts.said.sublist(fakeDevices.prompts.said.length - 3), ['k39', 'k10', 'k11']);
    expect(fakeDevices.speech.starts.last, 'pa_8');
    controller.dispose();
  });

  testWidgets('在段落完成頁結束:做完一段了,顯示結算', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);
    for (var i = 0; i < 3; i++) {
      controller.skip();
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(controller.currentStep?.id, 'tongue_press_right');
    for (var i = 0; i < 25 && controller.stageBreak == null; i++) {
      clock.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(controller.stageBreak, isNotNull);

    expect(controller.endEarly(), isTrue);
    await tester.pump();

    expect(controller.phase, SessionPhase.done);
    expect(controller.stageBreak, isNull);
    expect(log.records.single.finished, isFalse);
    controller.dispose();
  });

  testWidgets('前三段做完各停一次,最後一段做完直接結算', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);

    final breaks = <KenkouStage>[];
    for (var i = 0; i < controller.steps.length; i++) {
      controller.skip();
      await tester.pump(const Duration(milliseconds: 250));
      if (controller.stageBreak case final pause?) {
        breaks.add(pause.finished);
        controller.continueAfterBreak();
        await tester.pump();
      }
    }
    await tester.pump();

    expect(breaks, [
      KenkouStage.lipsCheeks,
      KenkouStage.voice,
      KenkouStage.tongue,
    ]);
    expect(controller.phase, SessionPhase.done);
    expect(controller.finishedAll, isTrue);
    controller.dispose();
  });

  test('第 1～3 段做完各念一句;最後一段沒有(整套做完另外念)', () {
    expect(
      [for (final stage in KenkouStage.values) VoicePrompts.stageDone(stage)],
      ['k40', 'k41', 'k42', null],
    );
    expect(VoicePrompts.all, containsAll(['k40', 'k41', 'k42']));
  });
}
