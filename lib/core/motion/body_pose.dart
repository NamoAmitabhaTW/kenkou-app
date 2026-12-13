import 'dart:math' as math;

import 'motion_thresholds.dart';

abstract final class BodyLandmark {
  static const pointCount = 33;
  static const nose = 0;
  static const leftEyeInner = 1;
  static const leftEye = 2;
  static const leftEyeOuter = 3;
  static const rightEyeInner = 4;
  static const rightEye = 5;
  static const rightEyeOuter = 6;
  static const leftEar = 7;
  static const rightEar = 8;
  static const leftMouth = 9;
  static const rightMouth = 10;
  static const leftShoulder = 11;
  static const rightShoulder = 12;
  static const leftElbow = 13;
  static const rightElbow = 14;
  static const leftWrist = 15;
  static const rightWrist = 16;
  static const leftPinky = 17;
  static const rightPinky = 18;
  static const leftIndex = 19;
  static const rightIndex = 20;
  static const leftThumb = 21;
  static const rightThumb = 22;
  static const leftHip = 23;
  static const rightHip = 24;
  static const leftKnee = 25;
  static const rightKnee = 26;
  static const leftAnkle = 27;
  static const rightAnkle = 28;
  static const leftHeel = 29;
  static const rightHeel = 30;
  static const leftFootIndex = 31;
  static const rightFootIndex = 32;
}

class BodyPoint {
  const BodyPoint({required this.x, required this.y, this.visibility = 1});

  final double x;
  final double y;
  final double visibility;

  double distanceTo(BodyPoint other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  BodyPoint copyWith({double? x, double? y, double? visibility}) => BodyPoint(
    x: x ?? this.x,
    y: y ?? this.y,
    visibility: visibility ?? this.visibility,
  );
}

class BodyPose {
  BodyPose(List<BodyPoint> points) : points = List.unmodifiable(points) {
    if (points.length != BodyLandmark.pointCount) {
      throw ArgumentError.value(points.length, 'points.length', '需要 33 個點');
    }
  }

  factory BodyPose.fromNormalized({
    required List<double> x,
    required List<double> y,
    required List<double> visibility,
    required double imageWidth,
    required double imageHeight,
  }) {
    if (!imageWidth.isFinite ||
        imageWidth <= 0 ||
        !imageHeight.isFinite ||
        imageHeight <= 0) {
      throw ArgumentError('影像寬高必須是有限的正數');
    }
    if (x.length != BodyLandmark.pointCount ||
        y.length != BodyLandmark.pointCount ||
        visibility.length != BodyLandmark.pointCount) {
      throw ArgumentError('x、y、visibility 陣列都需要 33 個值');
    }
    final aspectRatio = imageHeight / imageWidth;
    return BodyPose(
      List.generate(
        BodyLandmark.pointCount,
        (index) => BodyPoint(
          x: x[index],
          y: y[index] * aspectRatio,
          visibility: visibility[index],
        ),
      ),
    );
  }

  final List<BodyPoint> points;

  BodyPoint operator [](int index) => points[index];

  bool isReliable(
    int index, {
    double minimumVisibility = MotionThresholds.defaultVisibility,
  }) {
    final point = points[index];
    return point.x.isFinite &&
        point.y.isFinite &&
        point.visibility.isFinite &&
        point.visibility >= 0 &&
        point.visibility <= 1 &&
        point.visibility >= minimumVisibility;
  }
}
