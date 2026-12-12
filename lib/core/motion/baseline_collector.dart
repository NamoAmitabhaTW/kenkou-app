import 'dart:math' as math;

import 'body_baseline.dart';
import 'body_geometry.dart';
import 'body_pose.dart';
import 'motion_thresholds.dart';

enum BaselineIssue {
  collecting,
  movement,
  frameGap,
  missingNose,
  missingShoulders,
  missingHeadReference,
  invalidGeometry;

  String get message => switch (this) {
    collecting => '請坐好，不要動',
    movement => '身體移動了，請坐好不要動',
    frameGap => '影像中斷了，請坐好不要動',
    missingNose => '看不到鼻子',
    missingShoulders => '看不到肩膀',
    missingHeadReference => '看不到耳朵或眼睛',
    invalidGeometry => '請面向鏡頭，讓肩膀和頭部清楚入鏡',
  };
}

class BaselineCollectionResult {
  const BaselineCollectionResult({
    required this.baseline,
    required this.progress,
    required this.issue,
  });

  final BodyBaseline? baseline;
  final double progress;
  final BaselineIssue? issue;

  bool get isComplete => baseline != null;
}

class BaselineCollector {
  BaselineCollector({this.thresholds = const MotionThresholds()});

  final MotionThresholds thresholds;
  BodyBaseline? _baseline;
  BodyPose? _anchor;
  double? _startedAt;
  double? _lastTimestamp;
  double _anchorWidth = 0;
  double _widthSum = 0;
  double _tiltSum = 0;
  double _noseXSum = 0;
  double _noseYSum = 0;
  double _axisXSum = 0;
  double _axisYSum = 0;
  int _sampleCount = 0;
  final Map<HeadReferenceKind, _HeadSamples> _headSamples = {};
  double _progress = 0;
  BaselineIssue? _issue = BaselineIssue.collecting;

  BodyBaseline? get baseline => _baseline;
  double get progress => _progress;
  BaselineIssue? get issue => _issue;

  BaselineCollectionResult update(BodyPose pose, double timestampSeconds) {
    if (!timestampSeconds.isFinite ||
        (_lastTimestamp != null && timestampSeconds < _lastTimestamp!)) {
      throw ArgumentError.value(
        timestampSeconds,
        'timestampSeconds',
        '時間必須有限且不可倒退；重新開始前請呼叫 reset()',
      );
    }
    final gap = _lastTimestamp == null
        ? 0.0
        : timestampSeconds - _lastTimestamp!;
    _lastTimestamp = timestampSeconds;
    if (_baseline != null) return _result();

    final problem = _checkPose(pose);
    if (problem != null) {
      _clearCollection();
      _issue = problem;
      return _result();
    }

    final reference = headReferenceFor(pose, thresholds)!;
    if (_anchor == null) {
      _start(pose, timestampSeconds);
      _issue = BaselineIssue.collecting;
    } else if (gap > thresholds.maxFrameGapSeconds) {
      _start(pose, timestampSeconds);
      _issue = BaselineIssue.frameGap;
    } else if (!_isStill(pose, reference.kind)) {
      _start(pose, timestampSeconds);
      _issue = BaselineIssue.movement;
    } else {
      _issue = BaselineIssue.collecting;
    }

    _addSample(pose);
    final elapsed = timestampSeconds - _startedAt!;
    _progress = (elapsed / thresholds.baselineSeconds)
        .clamp(0.0, 1.0)
        .toDouble();
    if (timestampSeconds >= _startedAt! + thresholds.baselineSeconds) {
      final width = _widthSum / _sampleCount;
      final metrics = <HeadReferenceKind, BaselineHeadMetrics>{
        for (final entry in _headSamples.entries)
          entry.key: entry.value.average(width),
      };
      final kind = metrics.containsKey(HeadReferenceKind.ears)
          ? HeadReferenceKind.ears
          : HeadReferenceKind.eyes;
      final primary = metrics[kind]!;
      _baseline = BodyBaseline(
        shoulderWidth: width,
        noseOffsetX: primary.noseOffsetX,
        noseOffsetY: primary.noseOffsetY,
        turnRatio: primary.turnRatio,
        shoulderHeadDistance: primary.shoulderHeadDistance,
        shoulderTilt: _tiltSum / _sampleCount / width,
        noseX: _noseXSum / _sampleCount,
        noseY: _noseYSum / _sampleCount,
        leftAxisX: _axisXSum / _sampleCount,
        leftAxisY: _axisYSum / _sampleCount,
        headReferenceKind: kind,
        headMetrics: metrics,
      );
      _progress = 1;
      _issue = null;
    }
    return _result();
  }

  void seed(BodyBaseline baseline) {
    _clearCollection();
    _baseline = baseline;
    _progress = 1;
    _issue = null;
  }

  void reset() {
    _clearCollection();
    _baseline = null;
    _lastTimestamp = null;
    _issue = BaselineIssue.collecting;
  }

  BaselineCollectionResult _result() => BaselineCollectionResult(
    baseline: _baseline,
    progress: _progress,
    issue: _issue,
  );

  BaselineIssue? _checkPose(BodyPose pose) {
    if (!_reliable(pose, BodyLandmark.leftShoulder) ||
        !_reliable(pose, BodyLandmark.rightShoulder)) {
      return BaselineIssue.missingShoulders;
    }
    if (!_reliable(pose, BodyLandmark.nose)) {
      return BaselineIssue.missingNose;
    }
    final width = _shoulderWidth(pose);
    if (!width.isFinite || width <= thresholds.minShoulderWidth) {
      return BaselineIssue.invalidGeometry;
    }
    if (headReferenceFor(pose, thresholds) == null) {
      return BaselineIssue.missingHeadReference;
    }
    return null;
  }

  bool _reliable(BodyPose pose, int index) =>
      pose.isReliable(index, minimumVisibility: thresholds.visibility);

  void _clearCollection() {
    _anchor = null;
    _startedAt = null;
    _anchorWidth = 0;
    _widthSum = 0;
    _tiltSum = 0;
    _noseXSum = 0;
    _noseYSum = 0;
    _axisXSum = 0;
    _axisYSum = 0;
    _sampleCount = 0;
    _headSamples.clear();
    _progress = 0;
  }

  void _start(BodyPose pose, double timestampSeconds) {
    _clearCollection();
    _anchor = pose;
    _anchorWidth = _shoulderWidth(pose);
    _startedAt = timestampSeconds;
  }

  bool _isStill(BodyPose pose, HeadReferenceKind kind) {
    final referenceIndices = kind == HeadReferenceKind.ears
        ? [BodyLandmark.leftEar, BodyLandmark.rightEar]
        : [BodyLandmark.leftEyeOuter, BodyLandmark.rightEyeOuter];
    for (final index in [
      BodyLandmark.nose,
      BodyLandmark.leftShoulder,
      BodyLandmark.rightShoulder,
      ...referenceIndices,
    ]) {
      if (!_reliable(_anchor!, index) ||
          _distance(_anchor![index], pose[index]) / _anchorWidth >
              thresholds.baselineStillness) {
        return false;
      }
    }
    return true;
  }

  void _addSample(BodyPose pose) {
    final shoulderY =
        (pose[BodyLandmark.leftShoulder].y +
            pose[BodyLandmark.rightShoulder].y) /
        2;
    _sampleCount++;
    _widthSum += _shoulderWidth(pose);
    _tiltSum +=
        pose[BodyLandmark.leftShoulder].y - pose[BodyLandmark.rightShoulder].y;
    final width = _shoulderWidth(pose);
    _noseXSum += pose[BodyLandmark.nose].x;
    _noseYSum += pose[BodyLandmark.nose].y;
    _axisXSum +=
        (pose[BodyLandmark.leftShoulder].x - pose[BodyLandmark.rightShoulder].x) /
        width;
    _axisYSum +=
        (pose[BodyLandmark.leftShoulder].y - pose[BodyLandmark.rightShoulder].y) /
        width;
    for (final kind in HeadReferenceKind.values) {
      final reference = headReferenceFor(pose, thresholds, kind: kind);
      if (reference == null) continue;
      final samples = _headSamples.putIfAbsent(kind, _HeadSamples.new);
      samples.count++;
      samples.noseOffsetX += pose[BodyLandmark.nose].x - reference.midpoint.x;
      samples.noseOffsetY += pose[BodyLandmark.nose].y - reference.midpoint.y;
      samples.turnRatio += reference.turnRatio(pose[BodyLandmark.nose]);
      samples.shoulderHeadDistance += shoulderY - reference.midpoint.y;
    }
  }

  double _shoulderWidth(BodyPose pose) => _distance(
    pose[BodyLandmark.leftShoulder],
    pose[BodyLandmark.rightShoulder],
  );

  double _distance(BodyPoint first, BodyPoint second) => math.sqrt(
    (first.x - second.x) * (first.x - second.x) +
        (first.y - second.y) * (first.y - second.y),
  );
}

class _HeadSamples {
  int count = 0;
  double noseOffsetX = 0;
  double noseOffsetY = 0;
  double turnRatio = 0;
  double shoulderHeadDistance = 0;

  BaselineHeadMetrics average(double shoulderWidth) => BaselineHeadMetrics(
    noseOffsetX: noseOffsetX / count / shoulderWidth,
    noseOffsetY: noseOffsetY / count / shoulderWidth,
    turnRatio: turnRatio / count,
    shoulderHeadDistance: shoulderHeadDistance / count / shoulderWidth,
  );
}
