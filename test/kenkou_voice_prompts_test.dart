import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/mouth_shape.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/domain/voice_prompts.dart';

void main() {
  final steps = buildProgram(const KenkouSettings());

  test('31 個口令音檔都在,資料夾裡也沒有多放的(k19～k29、k43 已刪)', () {
    expect(VoicePrompts.all, hasLength(31));
    for (final clip in VoicePrompts.all) {
      expect(File('assets/kenkou/voice/$clip.m4a').existsSync(), isTrue,
          reason: clip);
    }
    final onDisk = {
      for (final file in Directory('assets/kenkou/voice').listSync())
        if (file is File && file.path.endsWith('.m4a'))
          file.uri.pathSegments.last.replaceFirst('.m4a', ''),
    };
    expect(onDisk, VoicePrompts.all.toSet());
  });

  test('每個動作進來都有口令;發音體操每組第一個音先念開場', () {
    for (final step in steps) {
      expect(VoicePrompts.enter(step), isNotEmpty, reason: step.id);
    }
    final pa1 = steps.firstWhere((s) => s.id == 'pataka_pa_1');
    final pa2 = steps.firstWhere((s) => s.id == 'pataka_pa_2');
    final ta2 = steps.firstWhere((s) => s.id == 'pataka_ta_2');
    expect(VoicePrompts.enter(pa1), ['k10', 'k11']);
    expect(VoicePrompts.enter(pa2), ['k15', 'k11']);
    expect(VoicePrompts.enter(ta2), ['k12']);
  });

  test('分段的引導動作:每一段都有口令,段數跟提示一樣', () {
    for (final step in steps.where((s) => s.mode == StepMode.guided && s.cues.length > 1)) {
      for (var i = 0; i < step.guidedCues.length; i++) {
        expect(VoicePrompts.cueClip(step, i), isNotNull, reason: '${step.id} 第 $i 段');
      }
      expect(VoicePrompts.enter(step).last, VoicePrompts.cueClip(step, 0),
          reason: step.id);
    }
    final cheek = steps.firstWhere((s) => s.id == 'cheek_puff_suck');
    expect([for (var i = 0; i < 4; i++) VoicePrompts.cueClip(cheek, i)],
        ['k06', 'k07', 'k06', 'k07']);
  });

  test('屋衣的嘴型各有一句', () {
    expect(VoicePrompts.shapeClip(MouthShape.u), 'k03');
    expect(VoicePrompts.shapeClip(MouthShape.i), 'k04');
  });
}
