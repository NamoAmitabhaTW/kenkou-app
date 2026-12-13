import 'dart:math' as math;

import 'baseline_collector.dart';
import 'body_baseline.dart';
import 'body_pose.dart';
import 'clap_counter.dart';
import 'motion_thresholds.dart';
import 'move_detector.dart';
import 'move_result.dart';

class TrackedPerson {
  TrackedPerson._({
    required this.id,
    required MotionThresholds thresholds,
    required double timestampSeconds,
    required double screenX,
    required double shoulderY,
  }) : baselineCollector = BaselineCollector(thresholds: thresholds),
       detector = MoveDetector(thresholds: thresholds),
       clapCounter = ClapCounter(thresholds: thresholds),
       _lastSeenSeconds = timestampSeconds,
       _screenX = screenX,
       _shoulderY = shoulderY;

  final int id;
  final BaselineCollector baselineCollector;
  final MoveDetector detector;
  final ClapCounter clapCounter;
  double _lastSeenSeconds;
  double _screenX;
  double _shoulderY;
  bool _isVisible = false;
  BodyPose? _pose;
  PersonMotionResult? _result;

  BodyBaseline? get baseline => baselineCollector.baseline;
  double get lastSeenSeconds => _lastSeenSeconds;
  double get screenX => _screenX;
  double get shoulderY => _shoulderY;
  bool get isVisible => _isVisible;
  BodyPose? get pose => _pose;
  PersonMotionResult? get result => _result;

  void _observe(_Observation observation, double timestampSeconds) {
    _isVisible = true;
    _lastSeenSeconds = timestampSeconds;
    _screenX = observation.screenX;
    _shoulderY = observation.shoulderY;
    _pose = observation.pose;
    final currentBaseline = baselineCollector
        .update(observation.pose, timestampSeconds)
        .baseline;
    if (currentBaseline == null) {
      _result = null;
      return;
    }
    _result = PersonMotionResult(
      moves: detector.detect(
        observation.pose,
        timestampSeconds,
        currentBaseline,
      ),
      clapCount: clapCounter.update(
        observation.pose,
        timestampSeconds,
        currentBaseline,
      ),
    );
  }

  void _markMissing() {
    _isVisible = false;
    _pose = null;
    _result = null;
    detector.reset();
    if (baseline == null) baselineCollector.reset();
  }
}

class PersonTracker {
  PersonTracker({this.thresholds = const MotionThresholds()});

  final MotionThresholds thresholds;
  final Map<int, TrackedPerson> _people = {};
  double? _lastTimestamp;

  Map<int, TrackedPerson> get people => Map.unmodifiable(_people);

  Map<int, TrackedPerson> update(
    List<BodyPose> poses,
    double timestampSeconds,
  ) {
    if (poses.length > 2) {
      throw ArgumentError.value(poses.length, 'poses', '每格最多兩人');
    }
    if (!timestampSeconds.isFinite ||
        (_lastTimestamp != null && timestampSeconds < _lastTimestamp!)) {
      throw ArgumentError.value(
        timestampSeconds,
        'timestampSeconds',
        '時間必須有限且不可倒退；重新開始前請呼叫 reset()',
      );
    }
    _lastTimestamp = timestampSeconds;
    _people.removeWhere((_, person) {
      final expired =
          timestampSeconds - person.lastSeenSeconds >
          thresholds.personRetentionSeconds;
      final baseline = person.baseline;
      if (expired && baseline != null) {
        _released.add((baseline: baseline, releasedAt: timestampSeconds));
      }
      return expired;
    });
    _released.removeWhere(
      (item) =>
          timestampSeconds - item.releasedAt > thresholds.baselineReuseSeconds,
    );

    final observations = <_Observation>[];
    for (final pose in poses) {
      if (!pose.isReliable(
            BodyLandmark.leftShoulder,
            minimumVisibility: thresholds.visibility,
          ) ||
          !pose.isReliable(
            BodyLandmark.rightShoulder,
            minimumVisibility: thresholds.visibility,
          )) {
        continue;
      }
      final left = pose[BodyLandmark.leftShoulder];
      final right = pose[BodyLandmark.rightShoulder];
      final width = left.distanceTo(right);
      if (!width.isFinite || width <= thresholds.minShoulderWidth) continue;
      observations.add(
        _Observation(
          pose: pose,
          screenX: 1 - (left.x + right.x) / 2,
          shoulderY: (left.y + right.y) / 2,
        ),
      );
    }
    observations.sort(
      (first, second) => first.screenX.compareTo(second.screenX),
    );
    if (observations.length == 2 &&
        _distance(observations[0], observations[1]) <
            thresholds.duplicatePersonDistance) {
      observations.removeLast();
    }
    final assignments = _bestAssignments(observations);
    final observedIds = <int>{};
    for (var index = 0; index < observations.length; index++) {
      final id = assignments[index];
      if (id == null) continue;
      _people[id]!._observe(observations[index], timestampSeconds);
      observedIds.add(id);
    }

    for (var index = 0; index < observations.length; index++) {
      if (assignments[index] != null) continue;
      final observation = observations[index];
      TrackedPerson? missing;
      for (final person in _people.values) {
        final baseline = person.baseline;
        if (!observedIds.contains(person.id) &&
            baseline != null &&
            _sameBody(baseline, observation)) {
          missing = person;
          break;
        }
      }
      if (missing != null) {
        missing._observe(observation, timestampSeconds);
        observedIds.add(missing.id);
        continue;
      }
      final availableIds = [0, 1].where((id) => !_people.containsKey(id));
      if (availableIds.isEmpty) break;
      final id = availableIds.first;
      final person = TrackedPerson._(
        id: id,
        thresholds: thresholds,
        timestampSeconds: timestampSeconds,
        screenX: observation.screenX,
        shoulderY: observation.shoulderY,
      );
      for (final item in _released.reversed) {
        if (_sameBody(item.baseline, observation)) {
          person.baselineCollector.seed(item.baseline);
          _released.remove(item);
          break;
        }
      }
      _people[id] = person;
      person._observe(observation, timestampSeconds);
      observedIds.add(id);
    }
    for (final person in _people.values) {
      if (!observedIds.contains(person.id)) person._markMissing();
    }
    return people;
  }

  List<int?> _bestAssignments(List<_Observation> observations) {
    var best = List<int?>.filled(observations.length, null);
    var bestCount = -1;
    var bestDistance = double.infinity;
    final trackIds = _people.keys.toList()..sort();

    void search(
      int index,
      List<int?> current,
      Set<int> used,
      int count,
      double distance,
    ) {
      if (index == observations.length) {
        if (count > bestCount ||
            (count == bestCount && distance < bestDistance)) {
          best = List.of(current);
          bestCount = count;
          bestDistance = distance;
        }
        return;
      }
      for (final id in trackIds) {
        if (used.contains(id)) continue;
        final observation = observations[index];
        final person = _people[id]!;
        final dx = observation.screenX - person.screenX;
        final dy = observation.shoulderY - person.shoulderY;
        final candidateDistance = math.sqrt(dx * dx + dy * dy);
        if (!candidateDistance.isFinite ||
            candidateDistance > thresholds.personMatchDistance) {
          continue;
        }
        final cost = candidateDistance +
            (person.baseline == null ? thresholds.duplicatePersonDistance : 0);
        current[index] = id;
        used.add(id);
        search(
          index + 1,
          current,
          used,
          count + 1,
          distance + cost,
        );
        used.remove(id);
      }
      current[index] = null;
      search(index + 1, current, used, count, distance);
    }

    search(0, List<int?>.filled(observations.length, null), {}, 0, 0);
    return best;
  }

  final List<({BodyBaseline baseline, double releasedAt})> _released = [];

  static double _distance(_Observation a, _Observation b) {
    final dx = a.screenX - b.screenX;
    final dy = a.shoulderY - b.shoulderY;
    return math.sqrt(dx * dx + dy * dy);
  }

  bool _sameBody(BodyBaseline baseline, _Observation observation) {
    final left = observation.pose[BodyLandmark.leftShoulder];
    final right = observation.pose[BodyLandmark.rightShoulder];
    final ratio = left.distanceTo(right) / baseline.shoulderWidth;
    return ratio.isFinite &&
        (ratio - 1).abs() <= thresholds.sameBodyWidthRatio;
  }

  void reset() {
    _people.clear();
    _released.clear();
    _lastTimestamp = null;
  }
}

class _Observation {
  const _Observation({
    required this.pose,
    required this.screenX,
    required this.shoulderY,
  });

  final BodyPose pose;
  final double screenX;
  final double shoulderY;
}
