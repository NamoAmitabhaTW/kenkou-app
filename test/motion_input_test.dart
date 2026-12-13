import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/motion.dart';

import 'motion_test_poses.dart';

void main() {
  group('BodyPose', () {
    test('正規化座標依影像比例換成影像寬的單位', () {
      final pose = BodyPose.fromNormalized(
        x: List<double>.filled(33, 0.4),
        y: List<double>.filled(33, 0.75),
        visibility: List<double>.filled(33, 0.9),
        imageWidth: 480,
        imageHeight: 640,
      );

      expect(pose.points, hasLength(33));
      expect(pose[BodyLandmark.nose].x, 0.4);
      expect(pose[BodyLandmark.nose].y, closeTo(1, 1e-12));
      expect(pose[BodyLandmark.nose].visibility, 0.9);
    });

    test('已換算座標不再換算且複製輸入陣列', () {
      final points = List<BodyPoint>.of(seatedPose().points);
      final pose = BodyPose(points);
      points[BodyLandmark.nose] = const BodyPoint(x: 9, y: 9);

      expect(pose[BodyLandmark.nose].y, 0.37);
      expect(
        () => pose.points[BodyLandmark.nose] = points[BodyLandmark.nose],
        throwsUnsupportedError,
      );
    });

    test('visibility 等於門檻可信，-1 與低於門檻不可信', () {
      final pose = poseWith(seatedPose(), {
        BodyLandmark.nose: const BodyPoint(x: 0.5, y: 0.37, visibility: 0.5),
        BodyLandmark.leftEar: const BodyPoint(
          x: 0.57,
          y: 0.35,
          visibility: 0.49,
        ),
        BodyLandmark.rightEar: const BodyPoint(
          x: 0.43,
          y: 0.35,
          visibility: -1,
        ),
      });

      expect(pose.isReliable(BodyLandmark.nose), isTrue);
      expect(pose.isReliable(BodyLandmark.leftEar), isFalse);
      expect(pose.isReliable(BodyLandmark.rightEar), isFalse);
      expect(
        pose.isReliable(BodyLandmark.nose, minimumVisibility: 0.6),
        isFalse,
      );
    });

    test('座標或 visibility 不是有限數值時不可信', () {
      final pose = poseWith(seatedPose(), {
        BodyLandmark.nose: const BodyPoint(x: double.nan, y: 0.37),
        BodyLandmark.leftEar: const BodyPoint(x: 0.57, y: double.infinity),
        BodyLandmark.rightEar: const BodyPoint(
          x: 0.43,
          y: 0.35,
          visibility: double.nan,
        ),
        BodyLandmark.leftWrist: const BodyPoint(
          x: 0.61,
          y: 1.02,
          visibility: 1.1,
        ),
      });

      expect(pose.isReliable(BodyLandmark.nose), isFalse);
      expect(pose.isReliable(BodyLandmark.leftEar), isFalse);
      expect(pose.isReliable(BodyLandmark.rightEar), isFalse);
      expect(pose.isReliable(BodyLandmark.leftWrist), isFalse);
    });

    test('拒絕不足 33 點及不同長度的正規化陣列', () {
      expect(
        () => BodyPose(seatedPose().points.take(32).toList()),
        throwsArgumentError,
      );
      expect(
        () => BodyPose.fromNormalized(
          x: List<double>.filled(33, 0.5),
          y: List<double>.filled(32, 0.5),
          visibility: List<double>.filled(33, 1),
          imageWidth: 480,
          imageHeight: 640,
        ),
        throwsArgumentError,
      );
    });

    test('拒絕零或負數的影像尺寸', () {
      for (final size in [(0.0, 640.0), (480.0, -1.0)]) {
        expect(
          () => BodyPose.fromNormalized(
            x: List<double>.filled(33, 0.5),
            y: List<double>.filled(33, 0.5),
            visibility: List<double>.filled(33, 1),
            imageWidth: size.$1,
            imageHeight: size.$2,
          ),
          throwsArgumentError,
        );
      }
    });
  });

  test('13 個動作都有指定的中文名稱', () {
    expect(
      {for (final move in BodyMove.values) move: move.label},
      {
        BodyMove.headUp: '抬頭',
        BodyMove.headDown: '低頭',
        BodyMove.turnLeft: '頭轉左',
        BodyMove.turnRight: '頭轉右',
        BodyMove.shrug: '聳肩',
        BodyMove.raiseLeft: '舉左手',
        BodyMove.raiseRight: '舉右手',
        BodyMove.raiseBoth: '雙手舉高高',
        BodyMove.armsOpen: '張開雙臂',
        BodyMove.clap: '拍手',
        BodyMove.handsOnShoulders: '雙手摸肩膀',
        BodyMove.leanLeft: '身體往左彎',
        BodyMove.leanRight: '身體往右彎',
      },
    );
  });
}
