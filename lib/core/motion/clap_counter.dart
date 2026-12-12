import 'dart:math' as math;

import 'body_baseline.dart';
import 'body_pose.dart';
import 'motion_thresholds.dart';

class ClapCounter {
  ClapCounter({this.thresholds = const MotionThresholds()});

  final MotionThresholds thresholds;
  int _count = 0;
  bool _isOpen = false;
  double? _lastClapSeconds;
  double? _lastTimestamp;

  int get count => _count;
  bool get isOpen => _isOpen;

  int update(BodyPose pose, double timestampSeconds, BodyBaseline baseline) {
    if (!timestampSeconds.isFinite ||
        (_lastTimestamp != null && timestampSeconds < _lastTimestamp!)) {
      throw ArgumentError.value(
        timestampSeconds,
        'timestampSeconds',
        '時間必須有限且不可倒退；重新開始前請呼叫 reset()',
      );
    }
    _lastTimestamp = timestampSeconds;
    if (!pose.isReliable(
          BodyLandmark.leftWrist,
          minimumVisibility: thresholds.visibility,
        ) ||
        !pose.isReliable(
          BodyLandmark.rightWrist,
          minimumVisibility: thresholds.visibility,
        ) ||
        !baseline.shoulderWidth.isFinite ||
        baseline.shoulderWidth <= thresholds.minShoulderWidth) {
      return _count;
    }

    final left = pose[BodyLandmark.leftWrist];
    final right = pose[BodyLandmark.rightWrist];
    final dx = left.x - right.x;
    final dy = left.y - right.y;
    final distance = math.sqrt(dx * dx + dy * dy) / baseline.shoulderWidth;
    if (!distance.isFinite) return _count;
    if (distance > thresholds.clapOpen) {
      _isOpen = true;
    } else if (distance < thresholds.clapClosed && _isOpen) {
      _isOpen = false;
      if (_lastClapSeconds == null ||
          timestampSeconds >=
              _lastClapSeconds! + thresholds.clapMinIntervalSeconds) {
        _count++;
        _lastClapSeconds = timestampSeconds;
      }
    }
    return _count;
  }

  void reset() {
    _count = 0;
    _isOpen = false;
    _lastClapSeconds = null;
    _lastTimestamp = null;
  }
}
