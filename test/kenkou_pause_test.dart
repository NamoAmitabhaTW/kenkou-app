import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/voice/syllable.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/mouth_shape.dart';
import 'package:futuremode2026/features/kenkou/domain/session_runner.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/domain/voice_prompts.dart';

void main() {
  final steps = buildProgram(const KenkouSettings());
  ExerciseStep stepOf(String id) => steps.firstWhere((step) => step.id == id);

  KenkouSession sessionAt(String id) {
    final session = KenkouSession(
        steps: steps, defaultHold: const Duration(milliseconds: 1500));
    while (session.step.id != id) {
      session.skip();
      session.advance();
    }
    return session;
  }

  group('KenkouSession 休息一下', () {
    test('暫停中:嘴型分數、音節、倒數結束、手動計次都不算', () {
      final lips = sessionAt('lips_u_i')..pause();
      expect(lips.onFaceScore(0.95), SessionEvent.none);
      expect(lips.tracker!.state, HoldState.idle, reason: '暫停中分數不進狀態機');

      final cheek = sessionAt('cheek_puff_suck')..pause();
      expect(cheek.completeGuided(), SessionEvent.none);
      expect(cheek.subIndex, 0);

      final pa = sessionAt('pataka_pa_1')..pause();
      expect(pa.onSyllable(Syllable.pa, at: DateTime(2026)), SessionEvent.none);
      expect(pa.countManually(), SessionEvent.none);
      expect(pa.reps, 0);
    });

    test('維持到一半去休息:維持時間歸零,回來要重新維持滿', () {
      final session = sessionAt('lips_u_i');
      session.onFaceScore(0.95);
      session.tracker!.held = const Duration(milliseconds: 1200);

      session.pause();
      expect(session.tracker!.held, Duration.zero);
      expect(session.isHolding, isFalse);

      session.resume();
      session.onFaceScore(0.95);
      expect(session.tracker!.state, HoldState.holding);
      expect(session.holdProgress, 0, reason: '休息的時間不算維持');
    });

    test('做完的次數、做到第幾段都保留', () {
      final session = sessionAt('cheek_puff_suck');
      session.completeGuided();
      session.completeGuided();
      expect(session.subIndex, 2);

      session.pause();
      session.resume();

      expect(session.subIndex, 2);
      expect(session.currentRound, 2);
      expect(session.completeGuided(), SessionEvent.partial, reason: '回來照常往下');

      final pa = sessionAt('pataka_pa_1');
      pa.countManually();
      pa.countManually();
      pa.pause();
      pa.resume();
      expect(pa.reps, 2);
    });

    test('休息一下的時候還是可以跳過這個動作', () {
      final session = sessionAt('tongue_down')..pause();
      final skippedBefore = session.skippedSteps;
      expect(session.skip(), SessionEvent.stepDone);
      expect(session.skippedSteps, skippedBefore + 1);
    });

    test('重複按暫停、繼續不會出事', () {
      final session = sessionAt('lips_u_i');
      session
        ..pause()
        ..pause();
      expect(session.paused, isTrue);
      session
        ..resume()
        ..resume();
      expect(session.paused, isFalse);
      expect(session.onFaceScore(0.95), SessionEvent.none);
      expect(session.tracker!.state, HoldState.holding);
    });
  });

  group('休息完要念的口令', () {
    List<String> resume(String id, {int subIndex = 0}) =>
        VoicePrompts.resumeAt(stepOf(id), subIndex: subIndex);

    test('先念「我們繼續」', () {
      for (final step in steps) {
        expect(VoicePrompts.resumeAt(step, subIndex: 0).first,
            VoicePrompts.resume,
            reason: step.id);
      }
    });

    test('第一段重講整個動作;後面的段只念那一段', () {
      expect(resume('lips_u_i'), ['k39', 'k02']);
      expect(resume('lips_u_i', subIndex: 1), ['k39', 'k04']);
      expect(resume('cheek_puff_suck'), ['k39', 'k05', 'k06']);
      expect(resume('cheek_puff_suck', subIndex: 1), ['k39', 'k07']);
      expect(resume('cheek_puff_suck', subIndex: 2), ['k39', 'k06'], reason: '第 2 組的鼓起');
      expect(resume('tongue_circle', subIndex: 1), ['k39', 'k34']);
      expect(resume('tongue_down'), ['k39', 'k30']);
    });

    test('發音只念這個音,不重念發音體操的開場', () {
      expect(resume('pataka_pa_1'), ['k39', 'k11']);
      expect(resume('pataka_ra_2'), ['k39', 'k14']);
    });

    test('休息一下、繼續的句子在「音檔都要在」的清單裡', () {
      expect(VoicePrompts.all, containsAll([VoicePrompts.pause, VoicePrompts.resume]));
    });
  });
}
