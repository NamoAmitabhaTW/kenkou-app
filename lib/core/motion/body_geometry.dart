import 'body_pose.dart';
import 'motion_thresholds.dart';

enum HeadReferenceKind { ears, eyes }

class HeadReference {
  const HeadReference({
    required this.kind,
    required this.left,
    required this.right,
  });

  final HeadReferenceKind kind;
  final BodyPoint left;
  final BodyPoint right;

  BodyPoint get midpoint =>
      BodyPoint(x: (left.x + right.x) / 2, y: (left.y + right.y) / 2);
  double get width => left.distanceTo(right);

  double turnRatio(BodyPoint nose) {
    final dx = left.x - right.x;
    final dy = left.y - right.y;
    return ((nose.x - midpoint.x) * dx + (nose.y - midpoint.y) * dy) /
        (dx * dx + dy * dy);
  }
}

HeadReference? headReferenceFor(
  BodyPose pose,
  MotionThresholds thresholds, {
  HeadReferenceKind? kind,
}) {
  final kinds = kind == null ? HeadReferenceKind.values : [kind];
  for (final candidate in kinds) {
    final leftIndex = candidate == HeadReferenceKind.ears
        ? BodyLandmark.leftEar
        : BodyLandmark.leftEyeOuter;
    final rightIndex = candidate == HeadReferenceKind.ears
        ? BodyLandmark.rightEar
        : BodyLandmark.rightEyeOuter;
    if (!pose.isReliable(leftIndex, minimumVisibility: thresholds.visibility) ||
        !pose.isReliable(
          rightIndex,
          minimumVisibility: thresholds.visibility,
        )) {
      continue;
    }
    final reference = HeadReference(
      kind: candidate,
      left: pose[leftIndex],
      right: pose[rightIndex],
    );
    if (reference.width.isFinite &&
        reference.width > thresholds.minHeadReferenceWidth) {
      return reference;
    }
  }
  return null;
}
