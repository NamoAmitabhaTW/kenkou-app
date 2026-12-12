import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/history/activity_details.dart';
import 'package:futuremode2026/core/voice/syllable.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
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

  Future<void> calibrate(WidgetTester tester) async {
    for (var i = 0; i < 70; i++) {
      clock.advance(const Duration(milliseconds: 100));
      fakeDevices.camera.emit(contourFrame());
    }
    await tester.pump();
  }

  Future<void> bootAndCalibrate(WidgetTester tester) async {
    await controller.boot();
    await tester.pump();
    await calibrate(tester);
  }

  Future<void> skip(WidgetTester tester) async {
    controller.skip();
    await tester.pump(const Duration(milliseconds: 250));
    if (controller.stageBreak != null) {
      controller.continueAfterBreak();
      await tester.pump();
    }
  }

  Future<void> skipTo(WidgetTester tester, String stepId) async {
    while (controller.session.step.id != stepId) {
      await skip(tester);
    }
  }

  testWidgets('開機:開相機、麥克風,叫醒辨識服務,開始校正並念第一句', (tester) async {
    controller = create();

    await controller.boot();
    await tester.pump();

    expect(fakeDevices.camera.started, isTrue);
    expect(fakeDevices.audio.allowed, 1, reason: '口令邊播邊收音,先切 audio session');
    expect(fakeDevices.mic.open, isTrue);
    expect(fakeDevices.speech.warmUps, 1);
    expect(fakeDevices.speech.starts, isEmpty, reason: '輪到發音體操才連線');
    expect(controller.phase, SessionPhase.calibrating);
    expect(fakeDevices.prompts.said, ['k01']);
    controller.dispose();
  });

  testWidgets('校正完開始第一個動作,念這個動作的口令', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);

    expect(controller.phase, SessionPhase.running);
    expect(controller.currentStep?.id, 'lips_u_i');
    expect(fakeDevices.prompts.said.last, 'k02');
    controller.dispose();
  });

  testWidgets('引導動作:口令念完才開始倒數,數完換下一段', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);
    fakeDevices.prompts.speakOnSay = true;
    await skipTo(tester, 'cheek_puff_suck');

    expect(controller.countdown, 5);
    await tester.pump(const Duration(seconds: 3));
    expect(controller.countdown, 5);

    fakeDevices.prompts.finishSpeaking();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));

    expect(controller.session.subIndex, 1, reason: '鼓起數完,換縮起');
    expect(fakeDevices.prompts.said.last, 'k07');
    expect(controller.countdown, 5);
    controller.dispose();
  });

  testWidgets('+1 只在發音動作有效;休息中不算', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);

    controller.countManually();
    expect(controller.session.reps, 0, reason: '嘴型動作按 +1 沒作用');

    await skipTo(tester, 'pataka_ka_1');
    controller.pause();
    controller.countManually();
    expect(controller.session.reps, 0, reason: '休息中不算');
    controller.resume();
    controller.countManually();
    expect(controller.session.reps, 1);
    controller.dispose();
  });

  group('發音體操的語音計次', () {
    final chunk = Uint8List(3200);

    void say(Syllable syllable, {Duration gap = const Duration(milliseconds: 700)}) {
      clock.advance(gap);
      fakeDevices.speech.hear(syllable, clock());
    }

    testWidgets('開串流、聽到目標音才計次,做滿換下一個音', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();

      expect(controller.session.step.mode, StepMode.speech);
      expect(fakeDevices.speech.starts.last, 'pa_8');
      expect(controller.voiceReady, isTrue);

      say(Syllable.ra);
      expect(controller.session.reps, 0, reason: '不是目標音不算');

      for (var i = 0; i < 8; i++) {
        say(Syllable.pa);
      }
      expect(controller.session.stepComplete, isTrue);
      await tester.pump(const Duration(milliseconds: 1500));

      expect(controller.session.step.id, 'pataka_ta_1');
      expect(fakeDevices.speech.starts.last, 'ta_8');
      expect(controller.session.reps, 0, reason: '換一個音從 0 開始數');
      controller.dispose();
    });

    testWidgets('四個音的題目代號:怕踏卡 pa_8、ta_8、ka_8,啦是 la_8', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();
      for (final id in ['ta_8', 'ka_8', 'la_8']) {
        await skip(tester);
        expect(fakeDevices.speech.starts.last, id);
      }
      controller.dispose();
    });

    testWidgets('跳過、換到嘴型動作:上一條串流關掉', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();
      final stopsBefore = fakeDevices.speech.stops;

      await skipTo(tester, 'tongue_down');
      expect(fakeDevices.speech.stops, greaterThan(stopsBefore));
      controller.dispose();
    });

    testWidgets('語音辨識連不上:這個動作改成自己按 +1,下一個動作再試一次', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      fakeDevices.speech.connects = false;
      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();

      expect(controller.voiceReady, isFalse);
      controller.countManually();
      expect(controller.session.reps, 1);

      fakeDevices.speech.connects = true;
      controller.skip();
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.session.step.id, 'pataka_ta_1');
      expect(controller.voiceReady, isTrue, reason: '換動作會再連一次');
      expect(fakeDevices.speech.starts, ['pa_8', 'ta_8']);
      controller.dispose();
    });

    testWidgets('串流中途斷線:剩下的改按 +1,麥克風先關,下一個動作再開', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();
      say(Syllable.pa);
      expect(controller.session.reps, 1);
      expect(fakeDevices.mic.starts, 1);

      fakeDevices.speech.drop('連線中斷');
      await tester.pump();
      expect(controller.voiceReady, isFalse);
      expect(fakeDevices.mic.open, isFalse);
      controller.countManually();
      expect(controller.session.reps, 2, reason: '改按 +1 照樣算');

      controller.skip();
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.voiceReady, isTrue);
      expect(fakeDevices.mic.open, isTrue);
      expect(fakeDevices.mic.starts, 2);
      expect(fakeDevices.speech.starts.last, 'ta_8');
      controller.dispose();
    });

    testWidgets('麥克風的聲音只在發音動作、沒在念口令時送去辨識', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);

      fakeDevices.mic.pcm(chunk);
      expect(fakeDevices.speech.fedChunks, 0, reason: '嘴型動作不送');

      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();
      fakeDevices.mic.pcm(chunk);
      expect(fakeDevices.speech.fedChunks, 1);

      fakeDevices.prompts.playing = true;
      fakeDevices.mic.pcm(chunk);
      expect(fakeDevices.speech.fedChunks, 1, reason: '念「大聲說怕」的時候不送');
      fakeDevices.prompts.playing = false;

      for (var i = 0; i < 8; i++) {
        say(Syllable.pa);
      }
      expect(controller.session.stepComplete, isTrue);
      fakeDevices.mic.pcm(chunk);
      expect(fakeDevices.speech.fedChunks, 1, reason: '做完等換下一個的時候不送');
      controller.dispose();
    });

    testWidgets('目標是怕、聽成踏或卡、剛才嘴唇閉過:算怕;沒閉過不算,提醒再說一次', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();

      clock.advance(const Duration(seconds: 1));
      fakeDevices.camera.emit(const FaceFrame(hasFace: true, mouthOpenRatio: 0.2));
      say(Syllable.ta, gap: const Duration(milliseconds: 50));
      expect(controller.session.reps, 0);
      expect(controller.feedback?.text, '再說一次「怕」');

      clock.advance(const Duration(milliseconds: 600));
      fakeDevices.camera.emit(const FaceFrame(hasFace: true, mouthOpenRatio: 0));
      say(Syllable.ka, gap: const Duration(milliseconds: 100));
      expect(controller.session.reps, 1);
      expect(controller.lastHeardDebug, contains('閉唇'));
      controller.dispose();
    });

    testWidgets('提醒再說一次:剛算過一次的 0.8 秒內不提醒,過了才提醒,2.2 秒後消失', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();

      say(Syllable.pa);
      say(Syllable.ta, gap: const Duration(milliseconds: 300));
      expect(controller.feedback, isNull, reason: '剛算過,同一聲被吐兩次不用叫人重說');

      say(Syllable.ta, gap: const Duration(seconds: 1));
      expect(controller.feedback?.text, '再說一次「怕」');
      await tester.pump(const Duration(milliseconds: 2300));
      expect(controller.feedback, isNull);
      controller.dispose();
    });

    testWidgets('一口氣連念:400 毫秒內同一個音只算一次', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();

      say(Syllable.pa);
      say(Syllable.pa, gap: const Duration(milliseconds: 100));
      expect(controller.session.reps, 1);
      say(Syllable.pa, gap: const Duration(milliseconds: 500));
      expect(controller.session.reps, 2);
      controller.dispose();
    });

    testWidgets('休息:麥克風和串流關掉、聽到的音不算;回來重新開、次數保留', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await skipTo(tester, 'pataka_ka_1');
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        say(Syllable.ka);
      }
      expect(controller.session.reps, 3);
      final startsBefore = fakeDevices.speech.starts.length;
      final stopsBefore = fakeDevices.speech.stops;

      controller.pause();
      expect(fakeDevices.speech.stops, greaterThan(stopsBefore));
      expect(fakeDevices.mic.open, isFalse, reason: '休息時不開著麥克風');
      expect(controller.resumeText, '大聲說「卡」');
      fakeDevices.mic.pcm(chunk);
      expect(fakeDevices.speech.fedChunks, 0, reason: '休息中不送錄音');
      say(Syllable.ka, gap: const Duration(seconds: 1));
      expect(controller.session.reps, 3);
      expect(controller.feedback, isNull, reason: '休息中不提醒再說一次');

      controller.resume();
      await tester.pump();
      expect(fakeDevices.mic.open, isTrue);
      expect(fakeDevices.speech.starts.length, startsBefore + 1);
      expect(fakeDevices.speech.starts.last, 'ka_8');
      expect(controller.session.reps, 3);
      expect(fakeDevices.prompts.said.sublist(fakeDevices.prompts.said.length - 2), ['k39', 'k13']);
      controller.dispose();
    });

    testWidgets('整套做完:關掉麥克風和辨識,等麥克風停了才還原 audio session', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();
      expect(fakeDevices.mic.open, isTrue);

      for (var i = 0; i < controller.steps.length; i++) {
        await skip(tester);
      }
      await tester.pump();

      expect(controller.phase, SessionPhase.done);
      expect(fakeDevices.mic.open, isFalse);
      expect(fakeDevices.speech.stops, greaterThan(0));
      expect(fakeDevices.audio.restored, 1);
      controller.dispose();
    });

    testWidgets('沒有設定辨識服務:不問麥克風、不連線,發音體操整段按 +1', (tester) async {
      controller = create();
      fakeDevices.speech.isConfigured = false;
      await bootAndCalibrate(tester);

      expect(controller.phase, SessionPhase.running);
      expect(fakeDevices.mic.starts, 0, reason: '不開麥克風,也不會問權限');
      expect(fakeDevices.audio.allowed, 0);
      expect(fakeDevices.speech.warmUps, 0);

      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();
      expect(fakeDevices.speech.starts, isEmpty);
      expect(controller.voiceReady, isFalse);
      expect(controller.resumeText, '說一次「怕」,再按 +1');
      fakeDevices.mic.pcm(chunk);
      expect(fakeDevices.speech.fedChunks, 0);

      controller.countManually();
      expect(controller.session.reps, 1);

      for (var i = 0; i < controller.steps.length; i++) {
        await skip(tester);
      }
      await tester.pump();
      expect(controller.phase, SessionPhase.done);
      expect(fakeDevices.audio.restored, 0, reason: '沒切過就不用還原');
      controller.dispose();
    });

    testWidgets('麥克風沒給權限:只問一次,發音體操整段按 +1,其他動作照做', (tester) async {
      controller = create();
      fakeDevices.mic.opens = false;
      await bootAndCalibrate(tester);

      expect(controller.phase, SessionPhase.running, reason: '沒有麥克風不擋練習');
      expect(fakeDevices.mic.starts, 1);

      await skipTo(tester, 'pataka_pa_1');
      await tester.pump();
      expect(controller.voiceReady, isFalse);
      expect(fakeDevices.speech.starts, isEmpty, reason: '沒有麥克風就不連線');
      expect(controller.resumeText, '說一次「怕」,再按 +1');
      controller.countManually();
      expect(controller.session.reps, 1);

      await skip(tester);
      await skip(tester);
      expect(fakeDevices.mic.starts, 1, reason: '不會每個動作都再問一次權限');
      expect(controller.voiceReady, isFalse);
      controller.dispose();
    });

    testWidgets('開麥克風的時候就離開:開好之後馬上關掉', (tester) async {
      controller = create();
      final boot = controller.boot();
      controller.dispose();
      await boot;
      await tester.pump();

      expect(fakeDevices.mic.open, isFalse);
    });
  });

  testWidgets('整套做完:關相機、念「全部做完了」', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);

    for (var i = 0; i < controller.steps.length; i++) {
      await skip(tester);
    }
    await tester.pump();

    expect(controller.phase, SessionPhase.done);
    expect(controller.recordId, log.records.single.id, reason: '獎狀的檔名對回這次的紀錄');
    expect(fakeDevices.camera.stops, greaterThan(0));
    expect(fakeDevices.prompts.said.last, 'k37');
    controller.dispose();
  });

  testWidgets('中途離開:關掉相機、麥克風、辨識、口令', (tester) async {
    controller = create();
    await bootAndCalibrate(tester);

    controller.dispose();
    await tester.pump();

    expect(fakeDevices.speech.disposed, isTrue);
    expect(fakeDevices.mic.open, isFalse);
    expect(fakeDevices.prompts.disposed, isTrue);
    expect(fakeDevices.camera.stops, greaterThan(0));
  });

  group('休息一下', () {
    testWidgets('引導動作:倒數停住、念「休息一下」;回來從這一段的秒數重新倒數',
        (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await skipTo(tester, 'tongue_down');
      await tester.pump(const Duration(seconds: 6));
      expect(controller.countdown, 4);

      controller.pause();
      await tester.pump(const Duration(seconds: 30));

      expect(controller.isPaused, isTrue);
      expect(controller.countdown, 4, reason: '休息中倒數不動');
      expect(fakeDevices.prompts.said.last, 'k38');
      expect(controller.resumeText, '舌頭往下伸');

      controller.resume();
      await tester.pump();
      expect(fakeDevices.prompts.said.sublist(fakeDevices.prompts.said.length - 2), ['k39', 'k30']);
      expect(controller.countdown, 10, reason: '從這一段的開頭重來');
      await tester.pump(const Duration(seconds: 3));
      expect(controller.countdown, 7);
      controller.dispose();
    });

    testWidgets('口令一直念不完:回來等滿上限就開始倒數,動作做得完', (tester) async {
      final logs = <String>[];
      final originalDebugPrint = debugPrint;
      debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
      try {
        controller = create();
        await bootAndCalibrate(tester);
        await skipTo(tester, 'cheek_puff_suck');
        fakeDevices.prompts.speakOnSay = true;

        controller.pause();
        await tester.pump(const Duration(seconds: 30));
        controller.resume();
        await tester.pump();
        expect(fakeDevices.prompts.said.sublist(fakeDevices.prompts.said.length - 3), ['k39', 'k05', 'k06']);

        const limit = KenkouSessionController.promptWaitLimit;
        await tester.pump(limit - const Duration(seconds: 1));
        expect(controller.countdown, 5, reason: '還在等口令');
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 2));
        expect(controller.countdown, 3, reason: '等滿上限就開始倒數');
        expect(logs.where((logLine) => logLine.contains('12 秒') && logLine.contains('k06')), hasLength(1));

        for (var i = 0; i < 200 && controller.session.step.id == 'cheek_puff_suck'; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(controller.session.step.id, 'tongue_press_left');
        controller.dispose();
      } finally {
        debugPrint = originalDebugPrint;
      }
    });

    testWidgets('辨識不能用時發音動作休息:+1 不算;回來次數保留', (tester) async {
      controller = create();
      fakeDevices.speech.connects = false;
      await bootAndCalibrate(tester);
      await skipTo(tester, 'pataka_ka_1');
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        controller.countManually();
      }
      expect(controller.session.reps, 3);

      controller.pause();
      expect(controller.resumeText, '大聲說「卡」', reason: '回來會再連一次');
      controller.countManually();
      expect(controller.session.reps, 3, reason: '休息中按 +1 不算');

      controller.resume();
      await tester.pump();
      expect(controller.session.reps, 3);
      expect(fakeDevices.prompts.said.sublist(fakeDevices.prompts.said.length - 2), ['k39', 'k13']);
      controller.dispose();
    });

    testWidgets('剛做完一個動作、正要換下一個時去休息:回來直接換下一個', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      controller.skip();
      expect(controller.session.stepComplete, isTrue);

      controller.pause();
      await tester.pump(const Duration(seconds: 5));
      expect(controller.session.step.id, 'lips_u_i', reason: '休息中不換動作');

      controller.resume();
      await tester.pump();
      expect(controller.session.step.id, 'cheek_puff_suck');
      expect(controller.isPaused, isFalse);
      controller.dispose();
    });

    testWidgets('校正中到背景:回來整段重新校正', (tester) async {
      controller = create();
      await controller.boot();
      await tester.pump();
      for (var i = 0; i < 30; i++) {
        clock.advance(const Duration(milliseconds: 100));
        fakeDevices.camera.emit(contourFrame());
      }
      expect(controller.calibrationProgress, greaterThan(0));

      controller.pause();
      expect(controller.resumeText, isNull);
      controller.resume();

      expect(controller.phase, SessionPhase.calibrating);
      expect(controller.calibrationProgress, 0, reason: '整段重來');
      expect(fakeDevices.prompts.said.sublist(fakeDevices.prompts.said.length - 2), ['k39', 'k01']);
      await calibrate(tester);
      expect(controller.phase, SessionPhase.running);
      controller.dispose();
    });

    testWidgets('休息中按跳過沒有作用;準備中、結算後按休息一下也沒有作用', (tester) async {
      controller = create();
      controller.pause();
      expect(controller.isPaused, isFalse, reason: '還在準備');

      await bootAndCalibrate(tester);
      controller.pause();
      controller.skip();
      await tester.pump(const Duration(seconds: 1));
      expect(controller.session.step.id, 'lips_u_i');
      controller.resume();

      for (var i = 0; i < controller.steps.length; i++) {
        await skip(tester);
      }
      await tester.pump();
      expect(controller.phase, SessionPhase.done);
      controller.pause();
      expect(controller.isPaused, isFalse);
      controller.dispose();
    });
  });

  group('活動紀錄', () {
    Future<void> completeGuided(WidgetTester tester, String stepId) async {
      await skipTo(tester, stepId);
      while (controller.session.step.id == stepId) {
        clock.advance(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }
    }

    testWidgets('整套做完:記一筆做完的', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      clock.advance(const Duration(minutes: 9));

      for (var i = 0; i < controller.steps.length; i++) {
        await skip(tester);
      }
      await tester.pump();

      final record = log.records.single;
      expect(record.type.name, 'kenkou');
      expect(record.finished, isTrue);
      expect((record.done, record.total), (0, 19));
      expect(record.details['skipped'], 19);
      expect(record.duration, greaterThanOrEqualTo(const Duration(minutes: 9)));
      controller.dispose();
      expect(log.records, hasLength(1), reason: '離開時不會再記一次');
    });

    testWidgets('做完第一段才結束:顯示結算、記一筆中途結束的', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await completeGuided(tester, 'tongue_press_left');
      await completeGuided(tester, 'tongue_press_right');
      expect(controller.session.passedStages, 1);

      expect(controller.endEarly(), isTrue, reason: '留在這頁看結算');
      await tester.pump();

      expect(controller.phase, SessionPhase.done);
      expect(controller.finishedAll, isFalse);
      final record = log.records.single;
      expect(record.finished, isFalse);
      expect(record.done, 2);
      final stages = ActivityDetails.stagesOf(record.details);
      expect(stages.map((stage) => stage.name), ['嘴唇臉頰', '發音', '舌頭', '按摩']);
      expect(stages.first, const StageResult('嘴唇臉頰', 2, 4));
      expect(stages.skip(1).every((stage) => stage.done == 0), isTrue);
      expect(stages.fold<int>(0, (sum, stage) => sum + stage.total), 19);
      expect(record.details['skipped'], 2);
      expect(fakeDevices.prompts.said.last, 'k35', reason: '中途結束不念「全部做完了」');
      controller.dispose();
    });

    testWidgets('第一段還沒做完就結束:記一筆(有做過動作),頁面直接離開', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await completeGuided(tester, 'tongue_press_left');

      expect(controller.endEarly(), isFalse, reason: '頁面直接離開');
      final record = log.records.single;
      expect((record.finished, record.done), (false, 1));

      controller.dispose();
      expect(log.records, hasLength(1));
    });

    testWidgets('一個動作都還沒做完就離開:不記', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await skip(tester);

      expect(controller.endEarly(), isFalse);
      controller.dispose();
      expect(log.records, isEmpty);
    });

    testWidgets('用返回手勢離開(沒按結束):有做過動作照樣記一筆', (tester) async {
      controller = create();
      await bootAndCalibrate(tester);
      await completeGuided(tester, 'tongue_press_left');

      controller.dispose();

      expect(log.records.single.finished, isFalse);
    });
  });

  testWidgets('相機開不起來:停在準備畫面,顯示原因', (tester) async {
    controller = create();
    fakeDevices.camera.startError =
        PlatformException(code: 'camera_failed', message: '沒有相機權限');

    await controller.boot();
    await tester.pump();

    expect(controller.cameraError, '沒有相機權限');
    expect(controller.phase, SessionPhase.preparing);
    controller.dispose();
  });

  testWidgets('沒有相機權限:標出是權限;打開後 retryCamera 會開始校正', (tester) async {
    controller = create();
    fakeDevices.camera.startError =
        PlatformException(code: FaceMesh.cameraDeniedCode, message: '使用者未授權相機權限');

    await controller.boot();
    await tester.pump();
    expect(controller.cameraDenied, isTrue);
    expect(controller.phase, SessionPhase.preparing);

    fakeDevices.camera.startError = null;
    await controller.retryCamera();
    await tester.pump();
    expect(controller.cameraDenied, isFalse);
    expect(controller.cameraError, isNull);
    expect(controller.phase, SessionPhase.calibrating);
    controller.dispose();
  });
}
