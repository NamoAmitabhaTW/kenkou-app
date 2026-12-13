import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/motion.dart';

import 'motion_test_poses.dart';

void main() {
  group('左右彎要肩膀傾斜加上頭偏', () {
    BodyBaseline baselineFor(BodyPose pose) {
      final collector = BaselineCollector();
      for (var seconds = 0.0; seconds <= 3.2; seconds += 0.1) {
        collector.update(pose, seconds);
      }
      return collector.baseline!;
    }

    MoveStatus statusAfter(BodyPose pose, BodyMove move) {
      final baseline = baselineFor(seatedPose());
      final detector = MoveDetector();
      MoveStatus? status;
      for (var seconds = 10.0; seconds <= 10.5; seconds += 0.05) {
        status = detector.detect(pose, seconds, baseline)[move]!.status;
      }
      return status!;
    }

    test('真的彎腰（肩膀斜、頭也偏）算做到', () {
      expect(
        statusAfter(movedPose(BodyMove.leanLeft), BodyMove.leanLeft),
        MoveStatus.achieved,
      );
      expect(
        statusAfter(movedPose(BodyMove.leanRight), BodyMove.leanRight),
        MoveStatus.achieved,
      );
    });

    test('只有肩膀斜、頭沒偏（舉手時肩膀抬高）不算彎腰', () {
      final tiltedOnly = poseWith(seatedPose(), {
        BodyLandmark.leftShoulder: const BodyPoint(x: 0.65, y: 0.565),
        BodyLandmark.rightShoulder: const BodyPoint(x: 0.35, y: 0.635),
      });
      expect(statusAfter(tiltedOnly, BodyMove.leanRight), isNot(MoveStatus.achieved));
    });
  });
}
