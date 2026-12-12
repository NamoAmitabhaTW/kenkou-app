import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/kenkou/domain/demo_images.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/mouth_shape.dart';
import 'package:futuremode2026/features/kenkou/domain/session_runner.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';

const _hold = Duration(seconds: 3);

void main() {
  final steps = buildProgram(const KenkouSettings(faceReps: 3));
  ExerciseStep step(String id) => steps.firstWhere((step) => step.id == id);

  String? name(DemoImage? image) =>
      image?.asset.split('/').last.replaceFirst('.png', '');

  List<String?> cueNames(String id) {
    final session = KenkouSession(steps: [step(id)], defaultHold: _hold);
    final seen = <String?>[];
    do {
      seen.add(name(demoImageOf(session)));
    } while (session.completeGuided() == SessionEvent.partial);
    return seen;
  }

  group('對照表', () {
    test('口唇體操:屋 01、衣 02', () {
      final session = KenkouSession(steps: [step('lips_u_i')], defaultHold: _hold);
      expect(name(demoImageOf(session)), '01_lips_u');

      session.onFaceScore(0.9);
      session.tracker!.held = session.tracker!.requiredHold;
      session.onFaceScore(0.9);
      expect(session.targetShape, MouthShape.i);
      expect(name(demoImageOf(session)), '02_lips_i');

      expect(demoImageFor(stepId: 'lips_u_i', shape: MouthShape.a), isNull);
    });

    test('臉頰:鼓起 03、縮起 04;第二組從頭再來', () {
      expect(cueNames('cheek_puff_suck'), [
        for (var i = 0; i < 3; i++) ...['03_cheek_puff', '04_cheek_suck'],
      ]);
    });

    test('舌壓:左邊 05,右邊是同一張左右翻轉', () {
      final left = demoImageFor(stepId: 'tongue_press_left')!;
      final right = demoImageFor(stepId: 'tongue_press_right')!;
      expect(name(left), '05_tongue_press');
      expect(left.flipped, isFalse);
      expect(right.asset, left.asset);
      expect(right.flipped, isTrue);
    });

    test('發音體操 8 個動作都不放示範圖', () {
      final pataka = steps.where((step) => step.id.startsWith('pataka_')).toList();
      expect(pataka, hasLength(8));
      for (final step in pataka) {
        final session = KenkouSession(steps: [step], defaultHold: _hold);
        expect(demoImageOf(session), isNull, reason: step.id);
      }
    });

    test('唾液腺按摩:耳朵前面 06(疊圓箭頭)、下巴骨內側 07、下巴下方 08', () {
      final parotid = demoImageFor(stepId: 'saliva_parotid')!;
      expect(name(parotid), '06_parotid');
      expect(parotid.arrow, DemoArrow.parotid);
      expect(name(demoImageFor(stepId: 'saliva_submandibular')), '07_submandibular');
      expect(name(demoImageFor(stepId: 'saliva_sublingual')), '08_sublingual');
    });

    test('舌頭訓練:下 18、上 19、左右 20(每 2 秒翻轉)', () {
      expect(cueNames('tongue_down'), ['18_tongue_down']);
      expect(cueNames('tongue_up'), ['19_tongue_up']);
      expect(cueNames('tongue_sides'), ['20_tongue_side']);
      final sides = demoImageFor(stepId: 'tongue_sides')!;
      expect(sides.alternates, isTrue);
      expect(sides.flipped, isFalse, reason: '翻轉是計時換的,不是固定翻');
      expect(DemoImage.alternateEvery, const Duration(seconds: 2));
    });

    test('舌頭轉圈:同一張圖,箭頭跟著這一段的方向換', () {
      final session = KenkouSession(steps: [step('tongue_circle')], defaultHold: _hold);
      final arrows = <DemoArrow>[];
      final names = <String?>[];
      do {
        final image = demoImageOf(session);
        names.add(name(image));
        arrows.add(image!.arrow);
      } while (session.completeGuided() == SessionEvent.partial);
      expect(names, ['21_tongue_circle', '21_tongue_circle']);
      expect(arrows, [DemoArrow.circleClockwise, DemoArrow.circleCounterclockwise]);
    });

    test('只有 06 和 21 疊箭頭,只有 05 右邊翻轉,只有舌頭左右會翻來翻去', () {
      for (final step in steps) {
        final session = KenkouSession(steps: [step], defaultHold: _hold);
        final image = demoImageOf(session);
        if (image == null) continue;
        final withArrow = {'saliva_parotid', 'tongue_circle'};
        expect(image.arrow != DemoArrow.none, withArrow.contains(step.id), reason: step.id);
        expect(image.flipped, step.id == 'tongue_press_right', reason: step.id);
        expect(image.alternates, step.id == 'tongue_sides', reason: step.id);
      }
    });

    test('19 個動作都處理過:11 個有圖、8 個發音沒有', () {
      expect(steps, hasLength(19));
      final shown = [
        for (final step in steps)
          if (demoImageOf(KenkouSession(steps: [step], defaultHold: _hold)) != null)
            step.id,
      ];
      expect(shown, hasLength(11));
      expect(shown.where((id) => id.startsWith('pataka_')), isEmpty);
    });
  });

  group('圖檔', () {
    Set<String> usedAssets() {
      final used = <String>{};
      for (final step in steps) {
        for (final shape in [null, ...MouthShape.values]) {
          for (final cue in [0, 1, 2]) {
            final image = demoImageFor(stepId: step.id, shape: shape, cue: cue);
            if (image != null) used.add(image.asset);
          }
        }
      }
      return used;
    }

    test('用到的每一張都在 assets/kenkou/demo/,資料夾裡也沒有多放沒用的', () {
      final used = usedAssets();
      for (final asset in used) {
        expect(File(asset).existsSync(), isTrue, reason: asset);
      }
      expect(used, hasLength(12));

      final onDisk = {
        for (final f in Directory('assets/kenkou/demo').listSync())
          if (f is File) 'assets/kenkou/demo/${f.uri.pathSegments.last}',
      };
      expect(onDisk, used);
    });

    test('每一張都是 512×512 的 PNG(1264 的原圖不放進 App)', () {
      for (final asset in usedAssets()) {
        final bytes = File(asset).readAsBytesSync();
        final header = ByteData.sublistView(Uint8List.fromList(bytes.sublist(0, 24)));
        expect(header.getUint32(0), 0x89504E47, reason: asset);
        expect([header.getUint32(16), header.getUint32(20)], [512, 512],
            reason: asset);
      }
    });

    test('pubspec 有列這個資料夾', () {
      expect(File('pubspec.yaml').readAsStringSync(),
          contains('- assets/kenkou/demo/'));
    });
  });
}
