import 'dart:math' as math;

import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/material.dart';

import '../media/pose_camera.dart';
import '../motion/motion.dart';
import 'app_theme.dart';

const _points = [11, 12, 13, 14, 15, 16, 19, 20];
const _connections = [
  (11, 12),
  (11, 13),
  (13, 15),
  (15, 19),
  (12, 14),
  (14, 16),
  (16, 20),
];

const _facePoints = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10];

Color personColor(int id) => id == 0 ? kCameraAccent : kCautionAmber;

bool _isVisible(PoseLandmark point) =>
    point.x.isFinite &&
    point.y.isFinite &&
    point.visibility.isFinite &&
    point.visibility >= 0.5 &&
    point.visibility <= 1;

Rect? estimateHeadRect(List<Offset> facePoints, {double? earDistance}) {
  if (facePoints.isEmpty) return null;
  var left = facePoints.first.dx;
  var right = left;
  var top = facePoints.first.dy;
  var bottom = top;
  for (final point in facePoints.skip(1)) {
    left = math.min(left, point.dx);
    right = math.max(right, point.dx);
    top = math.min(top, point.dy);
    bottom = math.max(bottom, point.dy);
  }
  final size = math.max(earDistance ?? (right - left), 24.0);
  final centerX = (left + right) / 2;
  final halfWidth = math.max(size * 0.65, (right - left) / 2 + size * 0.15);
  return Rect.fromLTRB(
    centerX - halfWidth,
    top - size * 1.1,
    centerX + halfWidth,
    bottom + size * 0.6,
  );
}

Rect placePersonLabel({
  required Rect head,
  required Size label,
  required Size view,
  required bool preferLeft,
  double gap = 6,
}) {
  double clampX(double x) =>
      x.clamp(0.0, math.max(0.0, view.width - label.width)).toDouble();
  double clampY(double y) =>
      y.clamp(0.0, math.max(0.0, view.height - label.height)).toDouble();

  final above = head.top - gap - label.height;
  if (above >= 0) {
    return Offset(clampX(head.center.dx - label.width / 2), above) & label;
  }

  final y = clampY(head.center.dy - label.height / 2);
  final leftX = head.left - gap - label.width;
  final rightX = head.right + gap;
  final fitsLeft = leftX >= 0;
  final fitsRight = rightX + label.width <= view.width;
  if (fitsLeft && (preferLeft || !fitsRight)) return Offset(leftX, y) & label;
  if (fitsRight) return Offset(rightX, y) & label;

  return Offset(
        clampX(head.center.dx - label.width / 2),
        clampY(head.bottom + gap),
      ) &
      label;
}

Rect? poseHeadRect(PoseCameraFrame frame, BodyPose pose, Size viewSize) {
  final raw = frame.rawPersonFor(pose);
  if (raw == null) return null;
  final projection = FaceMeshProjection(
    imageSize: frame.rawFrame.imageSize,
    viewSize: viewSize,
  );
  Offset project(int index) =>
      projection.project(Offset(raw[index].x, raw[index].y));
  final face = [
    for (final index in _facePoints)
      if (_isVisible(raw[index])) project(index),
  ];
  double? distance(int a, int b) => _isVisible(raw[a]) && _isVisible(raw[b])
      ? (project(a) - project(b)).distance
      : null;
  final eyes = distance(3, 6);
  return estimateHeadRect(
    face,
    earDistance: distance(7, 8) ?? (eyes == null ? null : eyes * 1.6),
  );
}

class PoseSkeleton extends StatelessWidget {
  const PoseSkeleton({super.key, required this.frame, required this.people});

  final PoseCameraFrame? frame;
  final Map<int, TrackedPerson> people;

  @override
  Widget build(BuildContext context) {
    final current = frame;
    return IgnorePointer(
      child: CustomPaint(
        painter: _PoseSkeletonPainter(
          frame: current,
          people: {
            if (current != null)
              for (final person in people.values)
                if (person.isVisible && person.pose != null)
                  person.id: current.rawPersonFor(person.pose!),
          },
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _PoseSkeletonPainter extends CustomPainter {
  const _PoseSkeletonPainter({required this.frame, required this.people});

  final PoseCameraFrame? frame;
  final Map<int, PosePerson?> people;

  @override
  void paint(Canvas canvas, Size size) {
    final current = frame;
    if (current == null || size.isEmpty) return;
    final projection = FaceMeshProjection(
      imageSize: current.rawFrame.imageSize,
      viewSize: size,
    );
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final entry in people.entries) {
      final person = entry.value;
      if (person == null) continue;
      final outline = Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round;
      final paint = Paint()
        ..color = personColor(entry.key)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;
      final projected = <int, Offset>{
        for (final index in _points)
          if (_isVisible(person[index]))
            index: projection.project(Offset(person[index].x, person[index].y)),
      };
      for (final layer in [outline, paint]) {
        final dot = layer == outline ? 6.5 : 5.0;
        for (final (from, to) in _connections) {
          if (projected.containsKey(from) && projected.containsKey(to)) {
            canvas.drawLine(projected[from]!, projected[to]!, layer);
          }
        }
        for (final point in projected.values) {
          canvas.drawCircle(point, dot, layer);
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PoseSkeletonPainter oldDelegate) => true;
}
