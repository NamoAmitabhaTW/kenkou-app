import 'dart:math' as math;

import 'body_baseline.dart';
import 'body_geometry.dart';
import 'body_move.dart';
import 'body_pose.dart';
import 'motion_thresholds.dart';
import 'move_result.dart';

class MoveDetector {
  MoveDetector({this.thresholds = const MotionThresholds()});

  final MotionThresholds thresholds;
  final Map<BodyMove, _MoveMemory> _memory = {};
  double? _previousSeconds;
  bool _clapArmed = false;
  bool _clapClosedAfterOpen = false;

  Map<BodyMove, MoveResult> detect(
    BodyPose pose,
    double timestampSeconds,
    BodyBaseline baseline,
  ) {
    if (!timestampSeconds.isFinite ||
        (_previousSeconds != null && timestampSeconds < _previousSeconds!)) {
      throw ArgumentError.value(
        timestampSeconds,
        'timestampSeconds',
        '時間必須有限且不可倒退；重播前請 reset',
      );
    }
    if (_previousSeconds != null &&
        timestampSeconds - _previousSeconds! > thresholds.maxFrameGapSeconds) {
      _memory.clear();
      _clapArmed = false;
      _clapClosedAfterOpen = false;
    }
    _previousSeconds = timestampSeconds;
    final results = <BodyMove, MoveResult>{};
    for (final move in BodyMove.values) {
      final progress = _progress(move, pose, baseline);
      final memory = _memory.putIfAbsent(move, _MoveMemory.new);
      if (progress == null || !progress.isFinite) {
        memory.reset();
        if (move == BodyMove.clap) {
          _clapArmed = false;
          _clapClosedAfterOpen = false;
        }
        results[move] = const MoveResult(
          status: MoveStatus.unclear,
          progress: 0,
        );
        continue;
      }
      final normalized = math.max(0.0, progress);
      if (move == BodyMove.clap && !_clapClosedAfterOpen) {
        memory.reset();
      } else if (memory.achieved) {
        if (normalized < thresholds.exitRatio) {
          memory.reset();
          if (move == BodyMove.clap) _clapClosedAfterOpen = false;
        }
      } else if (normalized >= 1) {
        memory.enteredAt ??= timestampSeconds;
        if (timestampSeconds >= memory.enteredAt! + thresholds.enterSeconds) {
          memory.achieved = true;
        }
      } else {
        memory.enteredAt = null;
      }
      results[move] = MoveResult(
        status: memory.achieved ? MoveStatus.achieved : MoveStatus.notAchieved,
        progress: normalized,
      );
    }
    return Map.unmodifiable(results);
  }

  void reset() {
    _previousSeconds = null;
    _memory.clear();
    _clapArmed = false;
    _clapClosedAfterOpen = false;
  }

  bool _reliable(BodyPose pose, int index) =>
      pose.isReliable(index, minimumVisibility: thresholds.visibility);

  double? _progress(BodyMove move, BodyPose pose, BodyBaseline baseline) {
    final width = baseline.shoulderWidth;
    if (!width.isFinite || width <= thresholds.minShoulderWidth) return null;
    switch (move) {
      case BodyMove.headUp:
      case BodyMove.headDown:
      case BodyMove.turnLeft:
      case BodyMove.turnRight:
      case BodyMove.shrug:
        final reference = headReferenceFor(pose, thresholds);
        if (reference == null) return null;
        final metrics = baseline.metricsFor(reference.kind);
        if (metrics == null) return null;
        if (move == BodyMove.shrug) {
          if (!_hasShoulders(pose)) return null;
          final shouldersY =
              (pose[BodyLandmark.leftShoulder].y +
                  pose[BodyLandmark.rightShoulder].y) /
              2;
          final distance = (shouldersY - reference.midpoint.y) / width;
          return (metrics.shoulderHeadDistance - distance) / thresholds.shrug;
        }
        if (!_reliable(pose, BodyLandmark.nose)) return null;
        final nose = pose[BodyLandmark.nose];
        if (move == BodyMove.headUp || move == BodyMove.headDown) {
          final delta =
              (nose.y - reference.midpoint.y) / width - metrics.noseOffsetY;
          return (move == BodyMove.headUp ? -delta : delta) /
              thresholds.headVertical;
        }
        final delta = reference.turnRatio(nose) - metrics.turnRatio;
        return (move == BodyMove.turnLeft ? delta : -delta) /
            thresholds.headTurn;
      case BodyMove.raiseLeft:
        return _raise(pose, width, left: true);
      case BodyMove.raiseRight:
        return _raise(pose, width, left: false);
      case BodyMove.raiseBoth:
        return _both(
          _raise(pose, width, left: true),
          _raise(pose, width, left: false),
        );
      case BodyMove.armsOpen:
        if (!_hasShoulders(pose)) return null;
        final left = pose[BodyLandmark.leftShoulder];
        final right = pose[BodyLandmark.rightShoulder];
        final shoulderWidth = left.distanceTo(right);
        if (!shoulderWidth.isFinite ||
            shoulderWidth <= thresholds.minShoulderWidth) {
          return null;
        }
        final axisX = (left.x - right.x) / shoulderWidth;
        final axisY = (left.y - right.y) / shoulderWidth;
        return _both(
          _outward(pose, width, axisX, axisY, left: true),
          _outward(pose, width, -axisX, -axisY, left: false),
        );
      case BodyMove.clap:
        if (!_reliable(pose, BodyLandmark.leftWrist) ||
            !_reliable(pose, BodyLandmark.rightWrist)) {
          return null;
        }
        final distance =
            pose[BodyLandmark.leftWrist].distanceTo(
              pose[BodyLandmark.rightWrist],
            ) /
            width;
        if (distance > thresholds.clapOpen) {
          _clapArmed = true;
          _clapClosedAfterOpen = false;
        } else if (distance < thresholds.clapClosed && _clapArmed) {
          _clapArmed = false;
          _clapClosedAfterOpen = true;
        }
        return 2 - distance / thresholds.clapClosed;
      case BodyMove.handsOnShoulders:
        return _both(
          _touchShoulder(pose, width, left: true),
          _touchShoulder(pose, width, left: false),
        );
      case BodyMove.leanLeft:
      case BodyMove.leanRight:
        if (!_hasShoulders(pose)) return null;
        final tilt =
            (pose[BodyLandmark.leftShoulder].y -
                pose[BodyLandmark.rightShoulder].y) /
            width;
        final delta = tilt - baseline.shoulderTilt;
        final tiltProgress =
            (move == BodyMove.leanLeft ? delta : -delta) / thresholds.lean;
        if (!_reliable(pose, BodyLandmark.nose)) return null;
        final nose = pose[BodyLandmark.nose];
        final shift =
            ((nose.x - baseline.noseX) * baseline.leftAxisX +
                (nose.y - baseline.noseY) * baseline.leftAxisY) /
            width;
        final shiftProgress =
            (move == BodyMove.leanLeft ? shift : -shift) /
            thresholds.leanHeadShift;
        return math.min(tiltProgress, shiftProgress);
    }
  }

  bool _hasShoulders(BodyPose pose) =>
      _reliable(pose, BodyLandmark.leftShoulder) &&
      _reliable(pose, BodyLandmark.rightShoulder);

  double? _both(double? left, double? right) =>
      left == null || right == null ? null : math.min(left, right);

  double? _raise(BodyPose pose, double width, {required bool left}) {
    final shoulder = left
        ? BodyLandmark.leftShoulder
        : BodyLandmark.rightShoulder;
    final wrist = left ? BodyLandmark.leftWrist : BodyLandmark.rightWrist;
    final elbow = left ? BodyLandmark.leftElbow : BodyLandmark.rightElbow;
    if (!_reliable(pose, shoulder)) return null;
    if (_reliable(pose, wrist)) {
      return (pose[shoulder].y - pose[wrist].y) / width / thresholds.raiseWrist;
    }
    if (_reliable(pose, elbow)) {
      return (pose[shoulder].y - pose[elbow].y) / width / thresholds.raiseElbow;
    }
    return null;
  }

  double? _outward(
    BodyPose pose,
    double width,
    double axisX,
    double axisY, {
    required bool left,
  }) {
    final shoulder =
        pose[left ? BodyLandmark.leftShoulder : BodyLandmark.rightShoulder];
    final wrist = left ? BodyLandmark.leftWrist : BodyLandmark.rightWrist;
    final elbow = left ? BodyLandmark.leftElbow : BodyLandmark.rightElbow;
    final int point;
    final double threshold;
    if (_reliable(pose, wrist)) {
      point = wrist;
      threshold = thresholds.openWrist;
    } else if (_reliable(pose, elbow)) {
      point = elbow;
      threshold = thresholds.openElbow;
    } else if (_outsideFrame(pose[wrist])) {
      point = wrist;
      threshold = thresholds.openWrist;
    } else if (_outsideFrame(pose[elbow])) {
      point = elbow;
      threshold = thresholds.openElbow;
    } else {
      return null;
    }
    return ((pose[point].x - shoulder.x) * axisX +
            (pose[point].y - shoulder.y) * axisY) /
        width /
        threshold;
  }

  static bool _outsideFrame(BodyPoint point) =>
      point.x.isFinite && (point.x < 0 || point.x > 1);

  double? _touchShoulder(BodyPose pose, double width, {required bool left}) {
    final shoulder = left
        ? BodyLandmark.leftShoulder
        : BodyLandmark.rightShoulder;
    final wrist = left ? BodyLandmark.leftWrist : BodyLandmark.rightWrist;
    final index = left ? BodyLandmark.leftIndex : BodyLandmark.rightIndex;
    if (!_reliable(pose, shoulder) || !_reliable(pose, wrist)) return null;
    final hand = _reliable(pose, index) ? index : wrist;
    final distance = pose[hand].distanceTo(pose[shoulder]) / width;
    final height = math.max(0.0, pose[shoulder].y - pose[wrist].y) / width;
    return math.min(
      2 - distance / thresholds.shoulderTouch,
      2 - height / thresholds.touchMaxWristHeight,
    );
  }
}

class _MoveMemory {
  double? enteredAt;
  bool achieved = false;

  void reset() {
    enteredAt = null;
    achieved = false;
  }
}
