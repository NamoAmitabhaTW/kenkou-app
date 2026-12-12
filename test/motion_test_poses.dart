import 'package:futuremode2026/core/motion/motion.dart';

BodyPose seatedPose() {
  final points = List<BodyPoint>.generate(
    BodyLandmark.pointCount,
    (_) => const BodyPoint(x: 0.5, y: 1.25, visibility: 0),
  );
  final visible = <int, BodyPoint>{
    BodyLandmark.nose: const BodyPoint(x: 0.5, y: 0.37),
    1: const BodyPoint(x: 0.52, y: 0.31),
    2: const BodyPoint(x: 0.53, y: 0.31),
    BodyLandmark.leftEyeOuter: const BodyPoint(x: 0.54, y: 0.31),
    4: const BodyPoint(x: 0.48, y: 0.31),
    5: const BodyPoint(x: 0.47, y: 0.31),
    BodyLandmark.rightEyeOuter: const BodyPoint(x: 0.46, y: 0.31),
    BodyLandmark.leftEar: const BodyPoint(x: 0.57, y: 0.35),
    BodyLandmark.rightEar: const BodyPoint(x: 0.43, y: 0.35),
    9: const BodyPoint(x: 0.52, y: 0.4),
    10: const BodyPoint(x: 0.48, y: 0.4),
    BodyLandmark.leftShoulder: const BodyPoint(x: 0.65, y: 0.6),
    BodyLandmark.rightShoulder: const BodyPoint(x: 0.35, y: 0.6),
    BodyLandmark.leftElbow: const BodyPoint(x: 0.7, y: 0.82),
    BodyLandmark.rightElbow: const BodyPoint(x: 0.3, y: 0.82),
    BodyLandmark.leftWrist: const BodyPoint(x: 0.61, y: 1.02),
    BodyLandmark.rightWrist: const BodyPoint(x: 0.39, y: 1.02),
    17: const BodyPoint(x: 0.62, y: 1.05),
    18: const BodyPoint(x: 0.38, y: 1.05),
    BodyLandmark.leftIndex: const BodyPoint(x: 0.61, y: 1.055),
    BodyLandmark.rightIndex: const BodyPoint(x: 0.39, y: 1.055),
    21: const BodyPoint(x: 0.6, y: 1.04),
    22: const BodyPoint(x: 0.4, y: 1.04),
  };
  for (final entry in visible.entries) {
    points[entry.key] = entry.value;
  }
  return BodyPose(points);
}

BodyPose poseWith(BodyPose pose, Map<int, BodyPoint> replacements) {
  final points = List<BodyPoint>.of(pose.points);
  for (final entry in replacements.entries) {
    points[entry.key] = entry.value;
  }
  return BodyPose(points);
}

BodyPose movedPose(BodyMove move) {
  final pose = seatedPose();
  final changes = switch (move) {
    BodyMove.headUp => {BodyLandmark.nose: const BodyPoint(x: 0.5, y: 0.32)},
    BodyMove.headDown => {BodyLandmark.nose: const BodyPoint(x: 0.5, y: 0.42)},
    BodyMove.turnLeft => {BodyLandmark.nose: const BodyPoint(x: 0.55, y: 0.37)},
    BodyMove.turnRight => {
      BodyLandmark.nose: const BodyPoint(x: 0.45, y: 0.37),
    },
    BodyMove.shrug => {
      BodyLandmark.leftShoulder: const BodyPoint(x: 0.65, y: 0.565),
      BodyLandmark.rightShoulder: const BodyPoint(x: 0.35, y: 0.565),
    },
    BodyMove.raiseLeft => {
      BodyLandmark.leftWrist: const BodyPoint(x: 0.65, y: 0.47),
      BodyLandmark.leftElbow: const BodyPoint(x: 0.67, y: 0.53),
    },
    BodyMove.raiseRight => {
      BodyLandmark.rightWrist: const BodyPoint(x: 0.35, y: 0.47),
      BodyLandmark.rightElbow: const BodyPoint(x: 0.33, y: 0.53),
    },
    BodyMove.raiseBoth => {
      BodyLandmark.leftWrist: const BodyPoint(x: 0.65, y: 0.47),
      BodyLandmark.leftElbow: const BodyPoint(x: 0.67, y: 0.53),
      BodyLandmark.rightWrist: const BodyPoint(x: 0.35, y: 0.47),
      BodyLandmark.rightElbow: const BodyPoint(x: 0.33, y: 0.53),
    },
    BodyMove.armsOpen => {
      BodyLandmark.leftWrist: const BodyPoint(x: 0.91, y: 0.6),
      BodyLandmark.rightWrist: const BodyPoint(x: 0.09, y: 0.6),
      BodyLandmark.leftElbow: const BodyPoint(x: 0.82, y: 0.6),
      BodyLandmark.rightElbow: const BodyPoint(x: 0.18, y: 0.6),
    },
    BodyMove.clap => {
      BodyLandmark.leftWrist: const BodyPoint(x: 0.51, y: 0.78),
      BodyLandmark.rightWrist: const BodyPoint(x: 0.49, y: 0.78),
    },
    BodyMove.handsOnShoulders => {
      BodyLandmark.leftIndex: const BodyPoint(x: 0.645, y: 0.615),
      BodyLandmark.rightIndex: const BodyPoint(x: 0.355, y: 0.615),
      BodyLandmark.leftWrist: const BodyPoint(x: 0.63, y: 0.65),
      BodyLandmark.rightWrist: const BodyPoint(x: 0.37, y: 0.65),
    },
    BodyMove.leanLeft => {
      BodyLandmark.leftShoulder: const BodyPoint(x: 0.65, y: 0.635),
      BodyLandmark.rightShoulder: const BodyPoint(x: 0.35, y: 0.565),
      for (var index = 0; index <= 10; index++)
        index: pose[index].copyWith(x: pose[index].x + 0.12),
    },
    BodyMove.leanRight => {
      BodyLandmark.leftShoulder: const BodyPoint(x: 0.65, y: 0.565),
      BodyLandmark.rightShoulder: const BodyPoint(x: 0.35, y: 0.635),
      for (var index = 0; index <= 10; index++)
        index: pose[index].copyWith(x: pose[index].x - 0.12),
    },
  };
  return poseWith(pose, changes);
}

BodyPose mirroredPose(BodyPose pose, {bool swapSides = false}) {
  final points = pose.points
      .map(
        (point) =>
            BodyPoint(x: 1 - point.x, y: point.y, visibility: point.visibility),
      )
      .toList();
  if (swapSides) {
    const pairs = [
      [1, 4],
      [2, 5],
      [3, 6],
      [7, 8],
      [9, 10],
      [11, 12],
      [13, 14],
      [15, 16],
      [17, 18],
      [19, 20],
      [21, 22],
      [23, 24],
      [25, 26],
      [27, 28],
      [29, 30],
      [31, 32],
    ];
    for (final pair in pairs) {
      final left = points[pair[0]];
      points[pair[0]] = points[pair[1]];
      points[pair[1]] = left;
    }
  }
  return BodyPose(points);
}

BodyPose hiddenPoints(BodyPose pose, List<int> indices) => poseWith(pose, {
  for (final index in indices)
    index: BodyPoint(x: pose[index].x, y: pose[index].y, visibility: -1),
});

BodyBaseline baselineFor([BodyPose? pose]) {
  final collector = BaselineCollector();
  final sample = pose ?? seatedPose();
  for (var frame = 0; frame <= 31; frame++) {
    collector.update(sample, frame / 10);
  }
  return collector.baseline ?? (throw StateError('假骨架無法完成基準校正'));
}
