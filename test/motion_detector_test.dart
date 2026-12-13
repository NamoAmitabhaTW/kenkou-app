import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/motion.dart';

import 'motion_test_poses.dart';

Map<BodyMove, MoveResult> settled(
  BodyPose pose,
  BodyBaseline baseline, {
  MoveDetector? detector,
  double start = 0,
}) {
  final subject = detector ?? MoveDetector();
  subject.detect(seatedPose(), start, baseline);
  subject.detect(pose, start + 0.01, baseline);
  subject.detect(pose, start + 0.1, baseline);
  return subject.detect(pose, start + 0.17, baseline);
}

List<int> missingFor(BodyMove move) => switch (move) {
  BodyMove.headUp ||
  BodyMove.headDown ||
  BodyMove.turnLeft ||
  BodyMove.turnRight => [BodyLandmark.nose],
  BodyMove.shrug => [BodyLandmark.leftEar, BodyLandmark.leftEyeOuter],
  BodyMove.raiseLeft ||
  BodyMove.raiseBoth ||
  BodyMove.armsOpen => [BodyLandmark.leftWrist, BodyLandmark.leftElbow],
  BodyMove.raiseRight => [BodyLandmark.rightWrist, BodyLandmark.rightElbow],
  BodyMove.clap => [BodyLandmark.leftWrist],
  BodyMove.handsOnShoulders => [BodyLandmark.leftIndex, BodyLandmark.leftWrist],
  BodyMove.leanLeft || BodyMove.leanRight => [BodyLandmark.leftShoulder],
};

BodyPose raisedLeftAtProgress(double progress) => poseWith(seatedPose(), {
  BodyLandmark.leftWrist: BodyPoint(x: 0.65, y: 0.6 - 0.3 * 0.25 * progress),
});

void main() {
  late BodyBaseline baseline;

  setUp(() {
    baseline = baselineFor();
  });

  for (final move in BodyMove.values) {
    group(move.label, () {
      test('連續達標後做到，進度至少 1', () {
        final result = settled(movedPose(move), baseline)[move]!;

        expect(result.status, MoveStatus.achieved);
        expect(result.progress, greaterThanOrEqualTo(1));
      });

      test('坐姿基準還沒做到', () {
        final result = settled(seatedPose(), baseline)[move]!;

        expect(result.status, MoveStatus.notAchieved);
        expect(result.progress, inInclusiveRange(0, 1));
      });

      test('需要的點不可信時回看不清楚', () {
        final result = settled(
          hiddenPoints(movedPose(move), missingFor(move)),
          baseline,
        )[move]!;

        expect(result.status, MoveStatus.unclear);
        expect(result.progress.isFinite, isTrue);
        expect(result.progress, greaterThanOrEqualTo(0));
      });

      test('鏡像座標保留本人的左右與動作', () {
        final result = settled(
          mirroredPose(movedPose(move)),
          baselineFor(mirroredPose(seatedPose())),
        )[move]!;

        expect(result.status, MoveStatus.achieved);
      });
    });
  }

  test('全部動作只需腰部以上的點', () {
    for (final move in BodyMove.values) {
      final pose = hiddenPoints(
        movedPose(move),
        List<int>.generate(10, (i) => i + 23),
      );
      expect(settled(pose, baseline)[move]!.status, MoveStatus.achieved);
    }
  });

  test('起初持續合掌不能直接算成拍手', () {
    final detector = MoveDetector();
    final pose = movedPose(BodyMove.clap);

    for (final time in [0.0, 0.1, 0.2, 0.3]) {
      expect(
        detector.detect(pose, time, baseline)[BodyMove.clap]!.status,
        MoveStatus.notAchieved,
      );
    }
  });

  test('觀察到開再合，合掌持續達標後才算做到拍手', () {
    final detector = MoveDetector();
    final pose = movedPose(BodyMove.clap);
    detector.detect(pose, 0, baseline);
    detector.detect(seatedPose(), 0.1, baseline);

    expect(
      detector.detect(pose, 0.11, baseline)[BodyMove.clap]!.status,
      MoveStatus.notAchieved,
    );
    detector.detect(pose, 0.2, baseline);
    expect(
      detector.detect(pose, 0.27, baseline)[BodyMove.clap]!.status,
      MoveStatus.achieved,
    );
  });

  test('只有一隻手舉起不能算雙手舉高高', () {
    for (final move in [BodyMove.raiseLeft, BodyMove.raiseRight]) {
      final results = settled(movedPose(move), baseline);

      expect(results[move]!.status, MoveStatus.achieved);
      expect(results[BodyMove.raiseBoth]!.status, MoveStatus.notAchieved);
    }
  });

  test('張開雙臂沿肩膀方向投影，不只看水平距離', () {
    final pose = poseWith(seatedPose(), {
      BodyLandmark.leftShoulder: const BodyPoint(x: 0.59, y: 0.72),
      BodyLandmark.rightShoulder: const BodyPoint(x: 0.41, y: 0.48),
      BodyLandmark.leftWrist: const BodyPoint(x: 0.716, y: 0.888),
      BodyLandmark.rightWrist: const BodyPoint(x: 0.284, y: 0.312),
    });

    expect(
      settled(pose, baseline)[BodyMove.armsOpen]!.status,
      MoveStatus.achieved,
    );
  });

  test('張開雙臂時手伸出畫面（看不清楚、位置在畫面外）也算張開', () {
    final pose = poseWith(seatedPose(), {
      BodyLandmark.leftWrist: const BodyPoint(x: 1.08, y: 0.6, visibility: 0.1),
      BodyLandmark.leftElbow: const BodyPoint(x: 0.95, y: 0.6, visibility: 0.2),
      BodyLandmark.rightWrist: const BodyPoint(x: -0.08, y: 0.6, visibility: 0.1),
      BodyLandmark.rightElbow: const BodyPoint(x: 0.05, y: 0.6, visibility: 0.2),
    });
    expect(
      settled(pose, baseline)[BodyMove.armsOpen]!.status,
      MoveStatus.achieved,
    );
    final down = hiddenPoints(seatedPose(), [
      BodyLandmark.leftWrist, BodyLandmark.leftElbow,
      BodyLandmark.rightWrist, BodyLandmark.rightElbow,
    ]);
    expect(
      settled(down, baseline)[BodyMove.armsOpen]!.status,
      isNot(MoveStatus.achieved),
    );
  });

  test('座標與左右編號一起對調，動作也必須按新編號對調', () {
    final swappedBaseline = baselineFor(
      mirroredPose(seatedPose(), swapSides: true),
    );
    for (final pair in [
      (BodyMove.raiseLeft, BodyMove.raiseRight),
      (BodyMove.raiseRight, BodyMove.raiseLeft),
      (BodyMove.turnLeft, BodyMove.turnRight),
      (BodyMove.leanLeft, BodyMove.leanRight),
    ]) {
      final result = settled(
        mirroredPose(movedPose(pair.$1), swapSides: true),
        swappedBaseline,
      );

      expect(result[pair.$2]!.status, MoveStatus.achieved);
      expect(result[pair.$1]!.status, MoveStatus.notAchieved);
    }
  });

  group('手腕與食指備援', () {
    for (final move in [
      BodyMove.raiseLeft,
      BodyMove.raiseRight,
      BodyMove.raiseBoth,
      BodyMove.armsOpen,
    ]) {
      test('${move.label}手腕看不見時改用手肘', () {
        final pose = hiddenPoints(movedPose(move), [
          BodyLandmark.leftWrist,
          BodyLandmark.rightWrist,
        ]);

        expect(settled(pose, baseline)[move]!.status, MoveStatus.achieved);
      });
    }

    test('看得到的手腕沒舉起時不能讓手肘代替', () {
      final pose = poseWith(movedPose(BodyMove.raiseLeft), {
        BodyLandmark.leftWrist: seatedPose()[BodyLandmark.leftWrist],
      });

      expect(
        settled(pose, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.notAchieved,
      );
    });

    test('食指根看不到時，摸肩膀改用同側手腕', () {
      final pose = hiddenPoints(movedPose(BodyMove.handsOnShoulders), [
        BodyLandmark.leftIndex,
        BodyLandmark.rightIndex,
      ]);

      expect(
        settled(pose, baseline)[BodyMove.handsOnShoulders]!.status,
        MoveStatus.achieved,
      );
    });

    test('食指可信時以食指距離判斷，不被較遠的手腕取代', () {
      final pose = poseWith(movedPose(BodyMove.handsOnShoulders), {
        BodyLandmark.leftWrist: const BodyPoint(x: 0.65, y: 0.8),
        BodyLandmark.rightWrist: const BodyPoint(x: 0.35, y: 0.8),
      });

      expect(
        settled(pose, baseline)[BodyMove.handsOnShoulders]!.status,
        MoveStatus.achieved,
      );
    });

    test('手腕超過肩膀太高不能算摸肩膀', () {
      final pose = poseWith(movedPose(BodyMove.handsOnShoulders), {
        BodyLandmark.leftWrist: const BodyPoint(x: 0.65, y: 0.45),
      });

      expect(
        settled(pose, baseline)[BodyMove.handsOnShoulders]!.status,
        MoveStatus.notAchieved,
      );
    });

    test('食指仍可信但手腕看不清楚時無法確認手的高度', () {
      final pose = hiddenPoints(movedPose(BodyMove.handsOnShoulders), [
        BodyLandmark.leftWrist,
      ]);

      expect(
        settled(pose, baseline)[BodyMove.handsOnShoulders]!.status,
        MoveStatus.unclear,
      );
    });
  });

  group('頭部參考點', () {
    test('切換到未收集過基準的眼角參考時看不清楚', () {
      final earsOnlyBaseline = baselineFor(
        hiddenPoints(seatedPose(), [BodyLandmark.leftEyeOuter]),
      );
      expect(earsOnlyBaseline.metricsFor(HeadReferenceKind.eyes), isNull);

      for (final move in [
        BodyMove.headUp,
        BodyMove.headDown,
        BodyMove.turnLeft,
        BodyMove.turnRight,
        BodyMove.shrug,
      ]) {
        final pose = hiddenPoints(movedPose(move), [BodyLandmark.leftEar]);

        expect(
          settled(pose, earsOnlyBaseline)[move]!.status,
          MoveStatus.unclear,
          reason: move.label,
        );
      }
    });

    test('耳朵和眼角各自重疊時看不清楚，不產生除零進度', () {
      final pose = poseWith(movedPose(BodyMove.turnLeft), {
        BodyLandmark.leftEar: const BodyPoint(x: 0.5, y: 0.35),
        BodyLandmark.rightEar: const BodyPoint(x: 0.5, y: 0.35),
        BodyLandmark.leftEyeOuter: const BodyPoint(x: 0.5, y: 0.31),
        BodyLandmark.rightEyeOuter: const BodyPoint(x: 0.5, y: 0.31),
      });
      final result = settled(pose, baseline)[BodyMove.turnLeft]!;

      expect(result.status, MoveStatus.unclear);
      expect(result.progress.isFinite, isTrue);
    });

    test('轉頭使用兩耳連線投影，傾斜時也保留方向', () {
      final tilted = poseWith(seatedPose(), {
        BodyLandmark.leftEar: const BodyPoint(x: 0.542, y: 0.406),
        BodyLandmark.rightEar: const BodyPoint(x: 0.458, y: 0.294),
      });
      final turned = poseWith(tilted, {
        BodyLandmark.nose: const BodyPoint(x: 0.524, y: 0.402),
      });

      expect(
        settled(turned, baselineFor(tilted))[BodyMove.turnLeft]!.status,
        MoveStatus.achieved,
      );
    });

    for (final move in [
      BodyMove.headUp,
      BodyMove.headDown,
      BodyMove.turnLeft,
      BodyMove.turnRight,
      BodyMove.shrug,
    ]) {
      test('${move.label}耳朵不可信時可改用兩外眼角', () {
        final pose = hiddenPoints(movedPose(move), [BodyLandmark.leftEar]);

        expect(settled(pose, baseline)[move]!.status, MoveStatus.achieved);
      });

      test('${move.label}耳朵和眼角都缺一側時看不清楚', () {
        final pose = hiddenPoints(movedPose(move), [
          BodyLandmark.leftEar,
          BodyLandmark.rightEyeOuter,
        ]);

        expect(settled(pose, baseline)[move]!.status, MoveStatus.unclear);
      });
    }

    test('鼻子和參考點一起移動不能算低頭', () {
      final pose = seatedPose();
      final translated = poseWith(pose, {
        for (final index in [
          BodyLandmark.nose,
          BodyLandmark.leftEar,
          BodyLandmark.rightEar,
          BodyLandmark.leftEyeOuter,
          BodyLandmark.rightEyeOuter,
        ])
          index: BodyPoint(x: pose[index].x, y: pose[index].y + 0.08),
      });

      expect(
        settled(translated, baseline)[BodyMove.headDown]!.status,
        MoveStatus.notAchieved,
      );
    });
  });

  group('進度與兩段門檻', () {
    test('非零起點也在恰好經過 0.15 秒時達標', () {
      final detector = MoveDetector();
      final pose = movedPose(BodyMove.raiseLeft);
      detector.detect(pose, 1, baseline);
      expect(
        detector.detect(pose, 1.15, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.achieved,
      );
    });

    test('舉手到一半回傳 0.5 的進度', () {
      final result = MoveDetector().detect(
        raisedLeftAtProgress(0.5),
        0,
        baseline,
      )[BodyMove.raiseLeft]!;

      expect(result.status, MoveStatus.notAchieved);
      expect(result.progress, closeTo(0.5, 1e-10));
    });

    test('達標持續時間恰好 0.15 秒即進入做到', () {
      final detector = MoveDetector();
      final pose = raisedLeftAtProgress(1.2);

      expect(
        detector.detect(pose, 0, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.notAchieved,
      );
      expect(
        detector.detect(pose, 0.14, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.notAchieved,
      );
      expect(
        detector.detect(pose, 0.15, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.achieved,
      );
    });

    test('進度恰好等於 70% 退出門檻時仍維持做到', () {
      final neutral = poseWith(seatedPose(), {
        BodyLandmark.leftShoulder: const BodyPoint(x: 0.625, y: 0.5),
        BodyLandmark.rightShoulder: const BodyPoint(x: 0.375, y: 0.5),
      });
      final binaryBaseline = baselineFor(neutral);
      final detector = MoveDetector(
        thresholds: const MotionThresholds(raiseWrist: 1.25),
      );
      final raised = poseWith(neutral, {
        BodyLandmark.leftWrist: const BodyPoint(x: 0.625, y: 0.125),
      });
      settled(raised, binaryBaseline, detector: detector);

      final atBoundary = poseWith(neutral, {
        BodyLandmark.leftWrist: const BodyPoint(x: 0.625, y: 0.28125),
      });
      final result = detector.detect(
        atBoundary,
        0.2,
        binaryBaseline,
      )[BodyMove.raiseLeft]!;

      expect(result.progress, 0.7);
      expect(result.status, MoveStatus.achieved);
    });

    test('達標途中降回門檻以下要重新累計', () {
      final detector = MoveDetector();
      final pose = raisedLeftAtProgress(1.2);
      detector.detect(pose, 0, baseline);
      detector.detect(raisedLeftAtProgress(0.9), 0.1, baseline);
      detector.detect(pose, 0.15, baseline);

      expect(
        detector.detect(pose, 0.29, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.notAchieved,
      );
      expect(
        detector.detect(pose, 0.31, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.achieved,
      );
    });

    test('做到後退到 80% 仍維持，低於 70% 才退出', () {
      final detector = MoveDetector();
      settled(raisedLeftAtProgress(1.2), baseline, detector: detector);

      expect(
        detector
            .detect(
              raisedLeftAtProgress(0.8),
              0.2,
              baseline,
            )[BodyMove.raiseLeft]!
            .status,
        MoveStatus.achieved,
      );
      expect(
        detector
            .detect(
              raisedLeftAtProgress(0.69),
              0.25,
              baseline,
            )[BodyMove.raiseLeft]!
            .status,
        MoveStatus.notAchieved,
      );
      expect(
        detector
            .detect(
              raisedLeftAtProgress(0.8),
              0.3,
              baseline,
            )[BodyMove.raiseLeft]!
            .status,
        MoveStatus.notAchieved,
      );
    });

    test('看不清楚不能接續先前的達標時間', () {
      final detector = MoveDetector();
      final pose = movedPose(BodyMove.raiseLeft);
      detector.detect(pose, 0, baseline);
      detector.detect(
        hiddenPoints(pose, missingFor(BodyMove.raiseLeft)),
        0.1,
        baseline,
      );

      expect(
        detector.detect(pose, 0.16, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.notAchieved,
      );
      expect(
        detector.detect(pose, 0.26, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.notAchieved,
      );
      expect(
        detector.detect(pose, 0.32, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.achieved,
      );
    });

    test('影格中斷太久要重新確認動作持續時間', () {
      final detector = MoveDetector();
      final pose = movedPose(BodyMove.raiseLeft);
      detector.detect(pose, 0, baseline);

      expect(
        detector.detect(pose, 1, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.notAchieved,
      );
      expect(
        detector.detect(pose, 1.1, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.notAchieved,
      );
      expect(
        detector.detect(pose, 1.16, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.achieved,
      );
    });

    test('reset 清除之前做到的狀態與計時', () {
      final detector = MoveDetector();
      final pose = movedPose(BodyMove.raiseLeft);
      settled(pose, baseline, detector: detector);
      detector.reset();

      expect(
        detector.detect(pose, 0.2, baseline)[BodyMove.raiseLeft]!.status,
        MoveStatus.notAchieved,
      );
    });

    test('時間倒退或非有限值被拒絕，reset 後可從零開始', () {
      final detector = MoveDetector();
      final pose = movedPose(BodyMove.raiseLeft);
      detector.detect(pose, 0.1, baseline);

      for (final timestamp in [0.0, double.nan, double.infinity]) {
        expect(
          () => detector.detect(pose, timestamp, baseline),
          throwsArgumentError,
        );
      }
      detector.reset();

      expect(
        settled(pose, baseline, detector: detector)[BodyMove.raiseLeft]!.status,
        MoveStatus.achieved,
      );
    });
  });

  test('必要點座標或 visibility 無效時回看不清楚', () {
    for (final point in [
      const BodyPoint(x: double.nan, y: 0.32),
      const BodyPoint(x: 0.5, y: double.infinity),
      const BodyPoint(x: 0.5, y: 0.32, visibility: double.nan),
      const BodyPoint(x: 0.5, y: 0.32, visibility: 1.1),
    ]) {
      final pose = poseWith(movedPose(BodyMove.headUp), {
        BodyLandmark.nose: point,
      });
      final result = settled(pose, baseline)[BodyMove.headUp]!;

      expect(result.status, MoveStatus.unclear);
      expect(result.progress.isFinite, isTrue);
    }
  });

  test('整副骨架與基準等比例縮放仍可辨識所有動作', () {
    BodyPose scale(BodyPose pose) => BodyPose([
      for (final point in pose.points)
        BodyPoint(
          x: 0.5 + (point.x - 0.5) * 0.55,
          y: 0.2 + point.y * 0.55,
          visibility: point.visibility,
        ),
    ]);
    final smallBaseline = baselineFor(scale(seatedPose()));

    for (final move in BodyMove.values) {
      final result = settled(scale(movedPose(move)), smallBaseline)[move]!;
      expect(result.status, MoveStatus.achieved, reason: move.label);
    }
  });
}
