import 'dart:io';

import 'package:face_mesh/face_mesh.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/voice/syllable.dart';
import 'package:futuremode2026/features/kenkou/domain/calibration.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/face_geometry.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/domain/mouth_shape.dart';
import 'package:futuremode2026/features/kenkou/domain/session_runner.dart';

import 'support/face_frames.dart';

void main() {
  ExerciseStep face(String id, List<MouthShape> shapes, {int reps = 2}) =>
      ExerciseStep(
        id: id,
        section: 's',
        mode: StepMode.face,
        shapes: shapes,
        reps: reps,
      );

  ExerciseStep speech(Syllable syllable, {int reps = 2}) => ExerciseStep(
        id: 'speech_${syllable.name}',
        section: 's',
        mode: StepMode.speech,
        syllable: syllable,
        reps: reps,
      );

  const guided = ExerciseStep(
    id: 'guided',
    section: 's',
    mode: StepMode.guided,
    cues: [GuidedCue('做', seconds: 5)],
  );

  KenkouSession session(List<ExerciseStep> steps) =>
      KenkouSession(steps: steps, defaultHold: Duration.zero);

  SessionEvent doOneRep(KenkouSession kenkouSession) {
    kenkouSession.onFaceScore(0.9);
    final event = kenkouSession.onFaceScore(0.9);
    kenkouSession.onFaceScore(0.0);
    return event;
  }

  group('嘴型動作', () {
    test('維持住算一次,次數到了就完成這個動作', () {
      final kenkouSession = session([face('a', [MouthShape.a], reps: 2), guided]);

      expect(doOneRep(kenkouSession), SessionEvent.rep);
      expect(kenkouSession.reps, 1);
      expect(doOneRep(kenkouSession), SessionEvent.stepDone);
      expect(kenkouSession.stepComplete, isTrue);
      expect(kenkouSession.completedSteps, 1);
    });

    test('沒有放鬆回來就不能刷次數', () {
      final kenkouSession = session([face('a', [MouthShape.a], reps: 5)]);

      kenkouSession.onFaceScore(0.9);
      kenkouSession.onFaceScore(0.9);
      expect(kenkouSession.reps, 1);
      for (var i = 0; i < 10; i++) {
        expect(kenkouSession.onFaceScore(0.9), SessionEvent.none);
      }
      expect(kenkouSession.reps, 1);
    });

    test('分數低於門檻不算', () {
      final kenkouSession = session([face('a', [MouthShape.a])]);
      for (var i = 0; i < 10; i++) {
        expect(kenkouSession.onFaceScore(0.5), SessionEvent.none);
      }
      expect(kenkouSession.reps, 0);
    });

    test('多段動作(鼓頰 → 縮嘴)整組做完才算一次', () {
      final kenkouSession = session([
        face('cheek', [MouthShape.cheekPuff, MouthShape.u], reps: 1),
      ]);

      expect(kenkouSession.targetShape, MouthShape.cheekPuff);
      expect(kenkouSession.nextShape, MouthShape.u);

      expect(doOneRep(kenkouSession), SessionEvent.partial);
      expect(kenkouSession.reps, 0);
      expect(kenkouSession.targetShape, MouthShape.u);
      expect(kenkouSession.nextShape, isNull);

      expect(doOneRep(kenkouSession), SessionEvent.stepDone);
      expect(kenkouSession.reps, 1);
    });

    test('多段動作做完一組就從頭開始,放鬆的臉分數偏高也不會卡住', () {
      final kenkouSession = session([
        face('cheek', [MouthShape.cheekPuff, MouthShape.cheekSuck], reps: 2),
      ]);
      doOneRep(kenkouSession);
      kenkouSession.onFaceScore(0.9);
      expect(kenkouSession.onFaceScore(0.9), SessionEvent.rep);
      expect(kenkouSession.targetShape, MouthShape.cheekPuff);

      kenkouSession.onFaceScore(0.71);
      expect(kenkouSession.tracker!.state, isNot(HoldState.completed));
      kenkouSession.onFaceScore(0.9);
      expect(kenkouSession.onFaceScore(0.9), SessionEvent.partial, reason: '下一組的鼓頰照常算');
    });

    test('次數到了之後的輸入全部忽略,直到 advance', () {
      final kenkouSession = session([face('a', [MouthShape.a], reps: 1), guided]);

      expect(doOneRep(kenkouSession), SessionEvent.stepDone);
      expect(doOneRep(kenkouSession), SessionEvent.none);
      expect(kenkouSession.index, 0);

      kenkouSession.advance();
      expect(kenkouSession.index, 1);
      expect(kenkouSession.stepComplete, isFalse);
      expect(kenkouSession.reps, 0);
    });
  });

  group('パタカラ', () {
    test('只有目標音節算數', () {
      final kenkouSession = session([speech(Syllable.pa, reps: 2)]);
      var at = DateTime(2026);
      SessionEvent say(Syllable syllable) {
        at = at.add(const Duration(seconds: 1));
        return kenkouSession.onSyllable(syllable, at: at);
      }

      expect(say(Syllable.ta), SessionEvent.none);
      expect(kenkouSession.reps, 0);
      expect(say(Syllable.pa), SessionEvent.rep);
      expect(say(Syllable.pa), SessionEvent.stepDone);
    });

    test('一次發音被吐成好幾個結果,只算一次', () {
      final kenkouSession = session([speech(Syllable.pa, reps: 3)]);
      final at = DateTime(2026);

      expect(kenkouSession.onSyllable(Syllable.pa, at: at), SessionEvent.rep);
      expect(kenkouSession.reps, 1);
      expect(kenkouSession.onSyllable(Syllable.pa, at: at), SessionEvent.none);
      expect(
          kenkouSession.onSyllable(Syllable.pa,
              at: at.add(const Duration(milliseconds: 120))),
          SessionEvent.none);
      expect(
          kenkouSession.onSyllable(Syllable.pa,
              at: at.add(const Duration(milliseconds: 399))),
          SessionEvent.none);
      expect(kenkouSession.reps, 1, reason: '整串重複只能算一次');
    });

    test('冷卻過了就是新的一次發音', () {
      final kenkouSession = session([speech(Syllable.pa, reps: 3)]);
      final at = DateTime(2026);

      expect(kenkouSession.onSyllable(Syllable.pa, at: at), SessionEvent.rep);
      expect(kenkouSession.onSyllable(Syllable.pa, at: at.add(KenkouSession.repCooldown)),
          SessionEvent.rep);
      expect(kenkouSession.reps, 2);
    });

    test('換一個動作之後冷卻重新計算', () {
      final kenkouSession = session([
        speech(Syllable.pa, reps: 1),
        speech(Syllable.ta, reps: 1),
      ]);
      final at = DateTime(2026);

      expect(kenkouSession.onSyllable(Syllable.pa, at: at), SessionEvent.stepDone);
      kenkouSession.advance();
      expect(
          kenkouSession.onSyllable(Syllable.ta,
              at: at.add(const Duration(milliseconds: 10))),
          SessionEvent.stepDone);
    });

    test('辨識連不上時按 +1 才算一次,按滿次數就做完', () {
      final kenkouSession = session([speech(Syllable.pa, reps: 2)]);

      expect(kenkouSession.countManually(), SessionEvent.rep);
      expect(kenkouSession.reps, 1);
      expect(kenkouSession.countManually(), SessionEvent.stepDone);
      expect(kenkouSession.reps, 2);
      expect(kenkouSession.completedSteps, 1);
    });

    test('連按 +1 幾下就算幾次,不設冷卻', () {
      final kenkouSession = session([speech(Syllable.pa, reps: 3)]);

      expect(kenkouSession.countManually(), SessionEvent.rep);
      expect(kenkouSession.countManually(), SessionEvent.rep);
      expect(kenkouSession.reps, 2);
    });

    test('做完等換下一個之前,再按 +1 不算', () {
      final kenkouSession = session([speech(Syllable.pa, reps: 1), speech(Syllable.ta, reps: 1)]);

      expect(kenkouSession.countManually(), SessionEvent.stepDone);
      expect(kenkouSession.countManually(), SessionEvent.none);
      expect(kenkouSession.completedSteps, 1);
      kenkouSession.advance();
      expect(kenkouSession.reps, 0, reason: '換一個動作從 0 開始數');
      expect(kenkouSession.countManually(), SessionEvent.stepDone);
    });

    test('嘴型分數餵給語音步驟不會有反應', () {
      final kenkouSession = session([speech(Syllable.pa)]);
      expect(kenkouSession.onFaceScore(0.95), SessionEvent.none);
      expect(kenkouSession.onFaceScore(0.95), SessionEvent.none);
      expect(kenkouSession.reps, 0);
    });

    test('嘴唇偵測只救 パ:目標是パ、聽成タ/カ、剛才有閉唇,才改判成パ', () {
      expect(resolveSyllable(heard: Syllable.ta, target: Syllable.pa, lipsClosed: true), Syllable.pa);
      expect(resolveSyllable(heard: Syllable.ka, target: Syllable.pa, lipsClosed: true), Syllable.pa);
      expect(resolveSyllable(heard: Syllable.ta, target: Syllable.pa, lipsClosed: false), Syllable.ta);
      expect(resolveSyllable(heard: Syllable.pa, target: Syllable.ta, lipsClosed: false), Syllable.pa);
      expect(resolveSyllable(heard: Syllable.pa, target: Syllable.ta, lipsClosed: true), Syllable.pa);
      expect(resolveSyllable(heard: Syllable.ra, target: Syllable.ra, lipsClosed: true), Syllable.ra);
    });

    test('手動計次只在語音步驟有效', () {
      final kenkouSession = session([speech(Syllable.ka, reps: 1), guided]);
      expect(kenkouSession.countManually(), SessionEvent.stepDone);
      kenkouSession.advance();
      expect(kenkouSession.countManually(), SessionEvent.none);
    });

  });

  group('引導步驟與流程', () {
    test('引導步驟只能靠 completeGuided 完成', () {
      final kenkouSession = session([guided]);
      expect(kenkouSession.onSyllable(Syllable.pa, at: DateTime(2026)), SessionEvent.none);
      expect(kenkouSession.countManually(), SessionEvent.none);
      expect(kenkouSession.onFaceScore(0.9), SessionEvent.none);
      expect(kenkouSession.completeGuided(), SessionEvent.stepDone);
      expect(kenkouSession.completedSteps, 1);
    });

    test('跳過不算完成', () {
      final kenkouSession = session([guided, guided]);
      expect(kenkouSession.skip(), SessionEvent.stepDone);
      expect(kenkouSession.skippedSteps, 1);
      expect(kenkouSession.completedSteps, 0);
      expect(kenkouSession.skip(), SessionEvent.none);
    });

    test('最後一個動作 advance 之後整套結束', () {
      final kenkouSession = session([guided, guided]);
      kenkouSession.completeGuided();
      kenkouSession.advance();
      expect(kenkouSession.isFinished, isFalse);
      kenkouSession.completeGuided();
      kenkouSession.advance();
      expect(kenkouSession.isFinished, isTrue);
      expect(kenkouSession.completedSteps, 2);
      kenkouSession.advance();
      expect(kenkouSession.isFinished, isTrue);
    });
  });

  group('分段的引導步驟', () {
    const cued = ExerciseStep(
      id: 'cued',
      section: 's',
      mode: StepMode.guided,
      cues: [
        GuidedCue('一', seconds: 3),
        GuidedCue('二', seconds: 5),
        GuidedCue('三', seconds: 4),
      ],
    );

    test('每段倒數完換下一段,最後一段完才算完成', () {
      final kenkouSession = session([cued]);
      expect(kenkouSession.currentCue!.text, '一');

      expect(kenkouSession.completeGuided(), SessionEvent.partial);
      expect(kenkouSession.currentCue!.text, '二');
      expect(kenkouSession.currentCue!.seconds, 5);

      expect(kenkouSession.completeGuided(), SessionEvent.partial);
      expect(kenkouSession.completeGuided(), SessionEvent.stepDone);
      expect(kenkouSession.completedSteps, 1);
    });

    test('reps 大於 1 時整組分段重複做,第幾組跟著走', () {
      const repeated = ExerciseStep(
        id: 'cheeks',
        section: 's',
        mode: StepMode.guided,
        reps: 3,
        cues: [
          GuidedCue('鼓起臉頰', seconds: 3),
          GuidedCue('縮起臉頰', seconds: 3),
        ],
      );
      final kenkouSession = session([repeated]);
      expect(kenkouSession.step.guidedCues, hasLength(6));
      expect(kenkouSession.currentRound, 1);

      expect(kenkouSession.completeGuided(), SessionEvent.partial);
      expect(kenkouSession.currentCue!.text, '縮起臉頰');
      expect(kenkouSession.currentRound, 1, reason: '鼓起、縮起都做完才換下一組');

      expect(kenkouSession.completeGuided(), SessionEvent.partial);
      expect(kenkouSession.currentCue!.text, '鼓起臉頰');
      expect(kenkouSession.currentRound, 2);

      kenkouSession.completeGuided();
      kenkouSession.completeGuided();
      kenkouSession.completeGuided();
      expect(kenkouSession.currentRound, 3);
      expect(kenkouSession.completeGuided(), SessionEvent.stepDone);
    });

    test('換到下一個動作時分段從頭開始', () {
      final kenkouSession = session([cued, cued]);
      kenkouSession.completeGuided();
      kenkouSession.completeGuided();
      kenkouSession.completeGuided();
      kenkouSession.advance();
      expect(kenkouSession.currentCue!.text, '一');
    });

    test('嘴型步驟的第幾組是「正在做的那一組」', () {
      final kenkouSession = session([face('lips', [MouthShape.u, MouthShape.i], reps: 3)]);
      expect(kenkouSession.currentRound, 1);
      doOneRep(kenkouSession);
      expect(kenkouSession.currentRound, 1, reason: '屋做完、衣還沒,還在第 1 組');
      doOneRep(kenkouSession);
      expect(kenkouSession.currentRound, 2);
    });

    test('嘴型和語音步驟沒有分段提示', () {
      expect(session([face('a', [MouthShape.a])]).currentCue, isNull);
      expect(session([speech(Syllable.pa)]).currentCue, isNull);
    });
  });

  group('整套內容', () {
    test('次數跟著設定走', () {
      const settings = KenkouSettings(faceReps: 7, patakaReps: 3);
      final steps = buildProgram(settings);
      ExerciseStep byId(String id) => steps.firstWhere((kenkouSession) => kenkouSession.id == id);

      expect(byId('lips_u_i').reps, 7);
      expect(byId('cheek_puff_suck').reps, 7);

      final pataka = steps.where((kenkouSession) => kenkouSession.mode == StepMode.speech).toList();
      expect(pataka, hasLength(4 * kPatakaSets));
      expect(pataka.every((kenkouSession) => kenkouSession.reps == 3), isTrue);
      expect(pataka.map((kenkouSession) => kenkouSession.syllable),
          [...Syllable.values, ...Syllable.values]);
    });

    test('整套 19 個動作', () {
      final steps = buildProgram(const KenkouSettings());
      expect(steps.map((kenkouSession) => kenkouSession.id), [
        'lips_u_i', 'cheek_puff_suck',
        'tongue_press_left', 'tongue_press_right',
        'pataka_pa_1', 'pataka_ta_1', 'pataka_ka_1', 'pataka_ra_1',
        'pataka_pa_2', 'pataka_ta_2', 'pataka_ka_2', 'pataka_ra_2',
        'tongue_down', 'tongue_up', 'tongue_sides', 'tongue_circle',
        'saliva_parotid', 'saliva_submandibular', 'saliva_sublingual',
      ]);
      final press = steps.where((kenkouSession) => kenkouSession.marker == FaceMarker.cheek).toList();
      expect(press.map((kenkouSession) => kenkouSession.side), [FaceSide.left, FaceSide.right]);
      expect(press.every((kenkouSession) => kenkouSession.mode == StepMode.guided), isTrue);
    });

    test('體操名稱與順序跟 README 的健口操動作表一致', () {
      final lines = File('README.md').readAsLinesSync();
      final header = lines.indexWhere((l) => l.startsWith('| 動作 | 說明 | 判定方式'));
      expect(header, isNot(-1), reason: 'README 裡找不到健口操動作表');

      final readme = <String>[];
      for (final line in lines.skip(header + 2)) {
        if (!line.startsWith('|')) break;
        final cells = line.split('|').map((cue) => cue.trim()).toList();
        if (cells[3].contains('規劃中')) continue;
        readme.add(cells[1]);
      }

      final program = <String>[];
      for (final step in buildProgram(const KenkouSettings())) {
        final name = step.section.split(' ').first;
        if (program.isEmpty || program.last != name) program.add(name);
      }
      expect(program, readme);
    });

    test('口唇是先屋再衣算一組;臉頰改成倒數引導,鼓起、縮起算一組', () {
      final steps = buildProgram(const KenkouSettings(faceReps: 5));
      ExerciseStep byId(String id) => steps.firstWhere((kenkouSession) => kenkouSession.id == id);

      final lips = byId('lips_u_i');
      expect(lips.mode, StepMode.face);
      expect(lips.shapes, [MouthShape.u, MouthShape.i]);

      final cheeks = byId('cheek_puff_suck');
      expect(cheeks.mode, StepMode.guided);
      expect(cheeks.cues.map((cue) => cue.text), ['鼓起臉頰', '縮起臉頰']);
      expect(cheeks.cues.map((cue) => cue.seconds), [5, 5]);
      expect(cheeks.guidedCues, hasLength(10));
    });

    test('引導步驟都有分段提示,每一段都有字、倒數都大於 0 秒', () {
      final guidedSteps = buildProgram(const KenkouSettings())
          .where((kenkouSession) => kenkouSession.mode == StepMode.guided);
      for (final step in guidedSteps) {
        expect(step.guidedCues, isNotEmpty, reason: step.id);
        for (final cue in step.guidedCues) {
          expect(cue.text, isNotEmpty, reason: step.id);
          expect(cue.seconds, greaterThan(0), reason: step.id);
        }
      }
    });

    test('舌頭往下、往上、左右各 10 秒,繞圈兩個方向各 10 秒', () {
      final tongue = buildProgram(const KenkouSettings())
          .where((kenkouSession) => stageOf(kenkouSession) == KenkouStage.tongue)
          .toList();
      expect(tongue, hasLength(4));
      for (final step in tongue) {
        final total = step.guidedCues.fold(0, (sum, cue) => sum + cue.seconds);
        expect(total, step.id == 'tongue_circle' ? 20 : 10, reason: step.id);
      }
    });

    test('按摩與舌頭訓練都有臉上的標記', () {
      final markers = {
        for (final kenkouSession in buildProgram(const KenkouSettings())) kenkouSession.id: kenkouSession.marker,
      };
      expect(markers['saliva_parotid'], FaceMarker.parotid);
      expect(markers['saliva_submandibular'], FaceMarker.submandibular);
      expect(markers['saliva_sublingual'], FaceMarker.sublingual);
      expect(markers['tongue_down'], FaceMarker.tongueDown);
      expect(markers['tongue_up'], FaceMarker.tongueUp);
      expect(markers['tongue_sides'], FaceMarker.tongueSides);
    });

    test('舌頭繞圈:先順時針 10 秒、再逆時針 10 秒,箭頭跟著換方向', () {
      final circle = buildProgram(const KenkouSettings())
          .firstWhere((kenkouSession) => kenkouSession.id == 'tongue_circle');
      expect(circle.cues.map((cue) => cue.seconds), [10, 10]);
      expect(circle.cues.map((cue) => cue.marker), [
        FaceMarker.tongueCircleClockwise,
        FaceMarker.tongueCircleCounterclockwise,
      ]);

      final kenkouSession = KenkouSession(steps: [circle], defaultHold: Duration.zero);
      expect(kenkouSession.currentMarker, FaceMarker.tongueCircleClockwise);
      kenkouSession.completeGuided();
      expect(kenkouSession.currentMarker, FaceMarker.tongueCircleCounterclockwise);
    });

    test('分段沒指定標記時,沿用步驟的標記', () {
      final down = buildProgram(const KenkouSettings())
          .firstWhere((kenkouSession) => kenkouSession.id == 'tongue_down');
      final kenkouSession = KenkouSession(steps: [down], defaultHold: Duration.zero);
      expect(kenkouSession.currentMarker, FaceMarker.tongueDown);
    });

    test('目前沒有動作有注意事項(原本的張口、額頭、吞嚥已經拿掉)', () {
      final withCaution = buildProgram(const KenkouSettings())
          .where((kenkouSession) => kenkouSession.caution != null)
          .map((kenkouSession) => kenkouSession.id);
      expect(withCaution, isEmpty);
    });

    test('發音體操只放提示字和要說的音,不放發音部位的小字', () {
      final pataka = buildProgram(const KenkouSettings())
          .where((kenkouSession) => kenkouSession.mode == StepMode.speech);
      expect(pataka.every((kenkouSession) => kenkouSession.detail == null), isTrue);
    });

    test('動作 id 不重複', () {
      final ids = buildProgram(const KenkouSettings()).map((kenkouSession) => kenkouSession.id);
      expect(ids.toSet(), hasLength(ids.length));
    });
  });

  group('設定', () {
    test('JSON 來回一致', () {
      const original = KenkouSettings(
        faceReps: 9,
        holdMillis: 2500,
        patakaReps: 6,
        strictness: 70,
        showDebug: true,
      );
      final restored = KenkouSettings.fromJson(original.toJson());
      expect(restored.toJson(), original.toJson());
    });

    test('壞掉或缺欄位的 JSON 退回預設並夾在範圍內', () {
      final kenkouSession = KenkouSettings.fromJson({'faceReps': 999, 'labelSystem': 'nope'});
      expect(kenkouSession.faceReps, kMaxFaceReps);
      expect(kenkouSession.patakaReps, const KenkouSettings().patakaReps);
    });

    test('嚴格度換算', () {
      expect(const KenkouSettings(strictness: 80).enterThreshold, 0.8);
    });
  });

  group('閉唇判定', () {
    FaceFrame open(double ratio) =>
        FaceFrame(hasFace: true, mouthOpenRatio: ratio);

    test('沒校正時用保守的預設門檻(基準 0.008 + 餘裕 0.006)', () {
      final lips = LipsClosedDetector();
      expect(lips.threshold, closeTo(0.014, 1e-9));
      expect(lips.isClosed(open(0.010)), isTrue);
      expect(lips.isClosed(open(0.020)), isFalse);
    });

    test('校正之後門檻跟著使用者的放鬆基準走', () {
      final lips = LipsClosedDetector()
        ..calibrate([open(0.020), open(0.030), open(0.025)]);
      expect(lips.threshold, closeTo(0.031, 1e-9));
      expect(lips.isClosed(open(0.028)), isTrue);
      expect(lips.isClosed(open(0.035)), isFalse);
    });

    test('沒有臉的影格不列入校正,也一律不算閉唇', () {
      final lips = LipsClosedDetector()
        ..calibrate([const FaceFrame(hasFace: false), open(0.020)]);
      expect(lips.threshold, closeTo(0.026, 1e-9));
      expect(lips.isClosed(const FaceFrame(hasFace: false)), isFalse);
    });

    test('全部都沒有臉時保留原本的門檻', () {
      final lips = LipsClosedDetector()
        ..calibrate([const FaceFrame(hasFace: false)]);
      expect(lips.threshold, closeTo(0.014, 1e-9));
    });
  });

  group('校正', () {
    const face = FaceFrame(hasFace: true);
    const noFace = FaceFrame(hasFace: false);
    final startTime = DateTime(2026);
    Duration ms(int n) => Duration(milliseconds: n);

    Duration? feed(CalibrationWindow window, FaceFrame frame, Duration from,
        Duration until) {
      for (var elapsed = from; elapsed <= until; elapsed += ms(33)) {
        if (window.add(frame, startTime.add(elapsed))) return elapsed;
      }
      return null;
    }

    test('臉一直都在:5 秒做完,只收後 2 秒「放鬆」的影格', () {
      final window = CalibrationWindow();
      final doneAt = feed(window, face, Duration.zero, ms(6000))!;
      expect(doneAt, greaterThanOrEqualTo(ms(5000)));
      expect(doneAt, lessThan(ms(5100)));
      expect(window.frames.length, inInclusiveRange(55, 65), reason: '約 2 秒 × 30 張');
    });

    test('一開始沒對到鏡頭:先提醒,臉出現才開始算完整 5 秒', () {
      final window = CalibrationWindow();
      expect(feed(window, noFace, Duration.zero, ms(4000)), isNull);
      expect(window.progress(startTime.add(ms(4000))), 0);
      expect(window.faceMissing(startTime.add(ms(4000))), isTrue);

      final doneAt = feed(window, face, ms(4033), ms(12000))!;
      expect(doneAt, greaterThanOrEqualTo(ms(4033 + 5000)));
    });

    test('做到一半離開、最後一刻才回來:整段重來,不拿剛回來的臉湊數', () {
      final window = CalibrationWindow();
      feed(window, face, Duration.zero, ms(1000));
      expect(feed(window, noFace, ms(1033), ms(4800)), isNull);
      expect(window.progress(startTime.add(ms(4800))), 0, reason: '臉不見超過 0.5 秒就重來');

      final doneAt = feed(window, face, ms(4833), ms(12000))!;
      expect(doneAt, greaterThanOrEqualTo(ms(4833 + 5000)));
    });

    test('偵測偶爾漏一兩張沒關係,不會整段重來', () {
      final window = CalibrationWindow();
      feed(window, face, Duration.zero, ms(2000));
      window.add(noFace, startTime.add(ms(2033)));
      window.add(noFace, startTime.add(ms(2066)));
      final doneAt = feed(window, face, ms(2099), ms(6000))!;
      expect(doneAt, lessThan(ms(5100)));
      expect(window.faceMissing(startTime.add(ms(2066))), isFalse);
    });

    test('偵測太慢、影格不夠就繼續等', () {
      final window = CalibrationWindow();
      Duration? doneAt;
      for (var elapsed = 0; elapsed <= 12000 && doneAt == null; elapsed += 300) {
        if (window.add(face, startTime.add(ms(elapsed)))) doneAt = ms(elapsed);
      }
      expect(doneAt, greaterThan(ms(5000)));
      expect(window.frames.length, greaterThanOrEqualTo(window.minFrames));
    });

    test('剛開始第一張影格還沒到,不急著說沒偵測到臉', () {
      final window = CalibrationWindow();
      window.add(noFace, startTime);
      expect(window.faceMissing(startTime.add(ms(300))), isFalse);
      expect(window.faceMissing(startTime.add(ms(600))), isTrue);
    });
  });

  group('唾液腺按摩的位置', () {
    test('耳下腺:耳前往同一邊的嘴角走兩成', () {
      final points = FaceGeometry.parotidPoints(contourFrame());
      expect(points, hasLength(2));
      expect(points[0].dx, closeTo(0.284, 1e-4));
      expect(points[0].dy, closeTo(0.484, 1e-4));
      expect(points[1].dx, closeTo(0.716, 1e-4));
      expect(points[1].dy, closeTo(0.484, 1e-4));
    });

    test('耳前兩點的順序對調,還是配到同一邊的嘴角', () {
      final points = FaceGeometry.parotidPoints(contourFrame(
          earA: const Offset(0.75, 0.45), earB: const Offset(0.25, 0.45)));
      expect(points[0].dx, closeTo(0.716, 1e-4));
      expect(points[1].dx, closeTo(0.284, 1e-4));
    });

    test('顎下腺:兩邊各 4 點,從下顎角往下巴排,再往下挪到下顎線內側', () {
      final rows = FaceGeometry.submandibularPoints(contourFrame());
      expect(rows, hasLength(2));
      for (final row in rows) {
        expect(row, hasLength(4));
        for (var i = 1; i < row.length; i++) {
          expect((row[i].dx - 0.5).abs(), lessThan((row[i - 1].dx - 0.5).abs()),
              reason: '越後面的點越靠近下巴');
        }
      }
      expect(rows[0][0].dx, closeTo(0.32, 1e-4));
      expect(rows[0][0].dy, closeTo(0.651 + 0.23 * 0.08, 1e-4));
    });

    test('舌下腺:下巴再往下一點', () {
      final point = FaceGeometry.sublingualPoint(contourFrame())!;
      expect(point.dx, closeTo(0.5, 1e-4));
      expect(point.dy, closeTo(0.75 + 0.23 * 0.15, 1e-4));
    });

    test('原生端沒送錨點時不標', () {
      const frame = FaceFrame(hasFace: true);
      expect(FaceGeometry.parotidPoints(frame), isEmpty);
      expect(FaceGeometry.submandibularPoints(frame), isEmpty);
      expect(FaceGeometry.sublingualPoint(frame), isNull);
    });
  });

  test('屋衣預設維持 1.5 秒;舊存檔的 3 秒(當時的預設)換成新的,自己調過的不動', () {
    expect(const KenkouSettings().holdMillis, 1500);
    expect(KenkouSettings.fromJson({'holdMillis': 3000}).holdMillis, 1500);
    expect(KenkouSettings.fromJson({'holdMillis': 2500}).holdMillis, 2500);
    final saved = const KenkouSettings(holdMillis: 3000).toJson();
    expect(KenkouSettings.fromJson(saved).holdMillis, 3000,
        reason: '新版存檔裡的 3 秒是家人自己選的');
  });
}
