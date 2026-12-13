import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/motion.dart';

import 'motion_test_poses.dart';

void main() {
  group('跟丟後接回同一個人', () {
    const thresholds = MotionThresholds(baselineSeconds: 0.3);

    BodyPose shifted(BodyPose pose, double dx) => BodyPose([
      for (final point in pose.points) point.copyWith(x: point.x + dx),
    ]);

    BodyPose scaled(BodyPose pose, double factor) => BodyPose([
      for (final point in pose.points)
        point.copyWith(x: 0.5 + (point.x - 0.5) * factor),
    ]);

    PersonTracker calibrated() {
      final tracker = PersonTracker(thresholds: thresholds);
      for (var seconds = 0.0; seconds <= 0.5; seconds += 0.1) {
        tracker.update([seatedPose()], seconds);
      }
      expect(tracker.people[0]!.baseline, isNotNull);
      return tracker;
    }

    test('還在保留時間內、位置跳開：接回原本的編號與基準', () {
      final tracker = calibrated();
      final original = tracker.people[0]!;
      tracker.update([], 1.0);
      final people = tracker.update([shifted(seatedPose(), 0.4)], 1.2);
      expect(people.keys, [0]);
      expect(people[0], same(original));
      expect(people[0]!.baseline, isNotNull);
    });

    test('被釋放後回來：新的編號，但沿用基準、不用重新坐好', () {
      final tracker = calibrated();
      tracker.update([], 4.0);
      expect(tracker.people, isEmpty);
      final people = tracker.update([shifted(seatedPose(), 0.4)], 4.1);
      expect(people.values.single.baseline, isNotNull);
    });

    test('在別的位置出現、肩寬差很多的人：當成新的人，要重新坐好', () {
      final tracker = calibrated();
      tracker.update([], 1.0);
      final people = tracker.update([
        shifted(scaled(seatedPose(), 1.6), 0.4),
      ], 1.2);
      final newcomer = people.values.firstWhere((p) => p.isVisible);
      expect(newcomer.id, 1);
      expect(newcomer.baseline, isNull);
    });
  });

  test('同一個人被偵測成兩個：不產生新編號，基準不會被擠掉', () {
    final tracker = PersonTracker(
      thresholds: const MotionThresholds(baselineSeconds: 0.3),
    );
    for (var seconds = 0.0; seconds <= 0.5; seconds += 0.1) {
      tracker.update([seatedPose()], seconds);
    }
    final original = tracker.people[0]!;
    final duplicate = BodyPose([
      for (final point in seatedPose().points) point.copyWith(x: point.x + 0.001),
    ]);
    tracker.update([seatedPose(), duplicate], 0.6);
    expect(tracker.people.keys, [0]);
    for (var t = 0.7; t <= 4.0; t += 0.1) {
      tracker.update([seatedPose()], t);
    }
    expect(tracker.people[0], same(original));
    expect(tracker.people[0]!.baseline, isNotNull);
  });
}
