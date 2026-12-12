import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/motion.dart';

import 'motion_test_poses.dart';

void main() {
  group('BaselineCollector', () {
    test('依經過秒數完成，保留耳與眼各自的基準', () {
      final collector = BaselineCollector();
      final pose = seatedPose();
      for (var frame = 0; frame <= 10; frame++) {
        collector.update(pose, frame / 5);
      }
      expect(collector.progress, closeTo(2 / 3, 1e-9));
      expect(collector.baseline, isNull);
      for (var frame = 11; frame <= 15; frame++) {
        collector.update(pose, frame / 5);
      }
      final baseline = collector.baseline!;
      expect(collector.progress, 1);
      expect(collector.issue, isNull);
      expect(baseline.shoulderWidth, closeTo(0.3, 1e-9));
      expect(baseline.headReferenceKind, HeadReferenceKind.ears);
      expect(baseline.noseOffsetX, closeTo(0, 1e-9));
      expect(baseline.noseOffsetY, closeTo(0.02 / 0.3, 1e-9));
      expect(baseline.shoulderHeadDistance, closeTo(0.25 / 0.3, 1e-9));
      expect(baseline.shoulderTilt, closeTo(0, 1e-9));
      expect(baseline.turnRatio, closeTo(0, 1e-9));
      expect(
        baseline.metricsFor(HeadReferenceKind.eyes)!.noseOffsetY,
        closeTo(0.06 / 0.3, 1e-9),
      );
    });

    test('鼻子相對參考點的水平與垂直位置都以肩寬正規化', () {
      final pose = poseWith(seatedPose(), {
        BodyLandmark.nose: const BodyPoint(x: 0.515, y: 0.38),
      });
      final baseline = baselineFor(pose);
      expect(baseline.noseOffsetX, closeTo(0.05, 1e-9));
      expect(baseline.noseOffsetY, closeTo(0.1, 1e-9));
      expect(
        baseline.metricsFor(HeadReferenceKind.eyes)!.noseOffsetX,
        closeTo(0.05, 1e-9),
      );
      expect(
        baseline.metricsFor(HeadReferenceKind.eyes)!.noseOffsetY,
        closeTo(0.07 / 0.3, 1e-9),
      );
    });

    test('動了就從新姿勢重新計時', () {
      final collector = BaselineCollector();
      final pose = seatedPose();
      _collect(collector, pose, 0, 20);
      final shifted = _shift(pose, 0.04);
      final restarted = collector.update(shifted, 2.1);
      expect(restarted.issue, BaselineIssue.movement);
      expect(restarted.progress, 0);
      _collect(collector, shifted, 22, 50);
      expect(collector.baseline, isNull);
      collector.update(shifted, 5.2);
      expect(collector.baseline, isNotNull);
    });

    test('慢慢移動也會相對最初姿勢重設，手腳移動不影響校正', () {
      final collector = BaselineCollector();
      final pose = seatedPose();
      collector.update(pose, 0);
      collector.update(_shift(pose, 0.012), 0.1);
      collector.update(_shift(pose, 0.024), 0.2);
      expect(collector.progress, greaterThan(0));
      collector.update(_shift(pose, 0.048), 0.3);
      expect(collector.issue, BaselineIssue.movement);
      collector.reset();
      collector.update(pose, 0);
      collector.update(movedPose(BodyMove.raiseBoth), 0.1);
      expect(collector.issue, BaselineIssue.collecting);
      expect(collector.progress, greaterThan(0));
    });

    test('看不到需要的點時指出原因並清除先前進度', () {
      final collector = BaselineCollector();
      final pose = seatedPose();
      _collect(collector, pose, 0, 10);
      collector.update(hiddenPoints(pose, [BodyLandmark.leftShoulder]), 1.1);
      expect(collector.issue, BaselineIssue.missingShoulders);
      expect(collector.progress, 0);
      collector.update(hiddenPoints(pose, [BodyLandmark.nose]), 1.2);
      expect(collector.issue, BaselineIssue.missingNose);
      collector.update(
        hiddenPoints(pose, [BodyLandmark.leftEar, BodyLandmark.leftEyeOuter]),
        1.3,
      );
      expect(collector.issue, BaselineIssue.missingHeadReference);
      collector.update(pose, 1.4);
      expect(collector.progress, 0);
    });

    test('耳朵不可信時可只用雙眼完成校正', () {
      final pose = hiddenPoints(seatedPose(), [BodyLandmark.leftEar]);
      final baseline = baselineFor(pose);
      expect(baseline.headReferenceKind, HeadReferenceKind.eyes);
      expect(baseline.metricsFor(HeadReferenceKind.ears), isNull);
      expect(baseline.noseOffsetY, closeTo(0.2, 1e-9));
    });

    test('影格中斷不算入連續三秒', () {
      final collector = BaselineCollector();
      final pose = seatedPose();
      _collect(collector, pose, 0, 20);
      collector.update(pose, 3);
      expect(collector.issue, BaselineIssue.frameGap);
      expect(collector.progress, 0);
      expect(collector.baseline, isNull);
    });

    test('已完成的基準不會因後續動作改變，reset 可重新校正', () {
      final collector = BaselineCollector();
      _collect(collector, seatedPose(), 0, 30);
      final first = collector.baseline;
      collector.update(movedPose(BodyMove.headDown), 3.1);
      expect(collector.baseline, same(first));
      collector.reset();
      expect(collector.baseline, isNull);
      expect(collector.progress, 0);
      collector.update(seatedPose(), 0);
    });

    test('肩膀重疊無法當作距離尺', () {
      final pose = seatedPose();
      final collector = BaselineCollector();
      collector.update(
        poseWith(pose, {
          BodyLandmark.leftShoulder: pose[BodyLandmark.rightShoulder],
        }),
        0,
      );
      expect(collector.issue, BaselineIssue.invalidGeometry);
    });

    test('時間必須有限且不可倒退', () {
      final collector = BaselineCollector();
      collector.update(seatedPose(), 1);
      expect(() => collector.update(seatedPose(), 0), throwsArgumentError);
      expect(
        () => collector.update(seatedPose(), double.nan),
        throwsArgumentError,
      );
      expect(collector.update(seatedPose(), 1).progress, 0);
    });
  });

  group('ClapCounter', () {
    test('兩次拍手恰好間隔 0.15 秒仍可計次', () {
      final counter = ClapCounter();
      final baseline = baselineFor();
      counter.update(seatedPose(), 0.1, baseline);
      expect(counter.update(movedPose(BodyMove.clap), 0.2, baseline), 1);
      counter.update(seatedPose(), 0.25, baseline);
      expect(counter.update(movedPose(BodyMove.clap), 0.35, baseline), 2);
    });

    test('必須先開再合，持續合手不會重複計次', () {
      final counter = ClapCounter();
      final baseline = baselineFor();
      final closed = movedPose(BodyMove.clap);
      expect(counter.update(closed, 0, baseline), 0);
      expect(counter.update(seatedPose(), 0.1, baseline), 0);
      expect(counter.update(closed, 0.2, baseline), 1);
      expect(counter.update(closed, 0.5, baseline), 1);
      counter.update(seatedPose(), 0.6, baseline);
      expect(counter.update(closed, 0.8, baseline), 2);
    });

    test('太快的重複不計次，也不會在維持合掌時補算', () {
      final counter = ClapCounter();
      final baseline = baselineFor();
      final closed = movedPose(BodyMove.clap);
      counter.update(seatedPose(), 0, baseline);
      expect(counter.update(closed, 0.1, baseline), 1);
      counter.update(seatedPose(), 0.15, baseline);
      expect(counter.update(closed, 0.2, baseline), 1);
      expect(counter.update(closed, 0.4, baseline), 1);
      counter.update(seatedPose(), 0.5, baseline);
      expect(counter.update(closed, 0.6, baseline), 2);
    });

    test('手腕不可信時保持開合狀態', () {
      final counter = ClapCounter();
      final baseline = baselineFor();
      final closed = movedPose(BodyMove.clap);
      counter.update(seatedPose(), 0, baseline);
      expect(
        counter.update(
          hiddenPoints(closed, [BodyLandmark.leftWrist]),
          0.1,
          baseline,
        ),
        0,
      );
      expect(counter.isOpen, isTrue);
      expect(counter.update(closed, 0.2, baseline), 1);
      counter.update(
        hiddenPoints(seatedPose(), [BodyLandmark.rightWrist]),
        0.3,
        baseline,
      );
      expect(counter.isOpen, isFalse);
      expect(counter.update(closed, 0.4, baseline), 1);
    });

    test('開與合之間的距離不更動狀態', () {
      final counter = ClapCounter();
      final baseline = baselineFor();
      final middle = poseWith(seatedPose(), {
        BodyLandmark.leftWrist: const BodyPoint(x: 0.57, y: 0.8),
        BodyLandmark.rightWrist: const BodyPoint(x: 0.43, y: 0.8),
      });
      counter.update(middle, 0, baseline);
      expect(counter.isOpen, isFalse);
      counter.update(seatedPose(), 0.1, baseline);
      counter.update(middle, 0.2, baseline);
      expect(counter.isOpen, isTrue);
      expect(counter.update(movedPose(BodyMove.clap), 0.3, baseline), 1);
    });

    test('鏡像座標不影響計次，reset 清除歷史與時間', () {
      final counter = ClapCounter();
      final baseline = baselineFor();
      counter.update(mirroredPose(seatedPose()), 0, baseline);
      expect(
        counter.update(mirroredPose(movedPose(BodyMove.clap)), 0.2, baseline),
        1,
      );
      expect(
        () => counter.update(seatedPose(), 0.1, baseline),
        throwsArgumentError,
      );
      counter.reset();
      expect(counter.count, 0);
      expect(counter.isOpen, isFalse);
      expect(counter.update(seatedPose(), 0, baseline), 0);
    });
  });

  group('PersonTracker', () {
    test('首次依鏡像畫面由左到右編號，模型交換順序時保留編號', () {
      final tracker = PersonTracker();
      final screenLeft = _shift(seatedPose(), 0.25);
      final screenRight = _shift(seatedPose(), -0.25);
      var people = tracker.update([screenRight, screenLeft], 0);
      expect(people[0]!.pose, same(screenLeft));
      expect(people[1]!.pose, same(screenRight));
      final firstPerson = people[0];
      people = tracker.update([screenLeft, screenRight], 0.1);
      expect(people[0], same(firstPerson));
      expect(people[0]!.pose, same(screenLeft));
      expect(people[1]!.pose, same(screenRight));
      expect(people[0]!.screenX, lessThan(people[1]!.screenX));
    });

    test('兩人的配對使用全域最小總距離', () {
      final tracker = PersonTracker();
      tracker.update([
        _shift(seatedPose(), 0.3),
        _shift(seatedPose(), -0.15),
      ], 0);
      final nextLeft = _shift(seatedPose(), 0.06);
      final nextRight = _shift(seatedPose(), -0.08);
      final people = tracker.update([nextRight, nextLeft], 0.1);
      expect(people[0]!.pose, same(nextLeft));
      expect(people[1]!.pose, same(nextRight));
    });

    test('消失一秒內保留編號，回來後沿用同一人的狀態', () {
      final tracker = PersonTracker();
      final pose = seatedPose();
      final person = tracker.update([pose], 0)[0]!;
      var people = tracker.update([], 0.5);
      expect(people[0], same(person));
      expect(person.isVisible, isFalse);
      expect(person.pose, isNull);
      expect(person.result, isNull);
      people = tracker.update([pose], 0.9);
      expect(people[0], same(person));
      expect(person.isVisible, isTrue);
    });

    test('超過保留時間才釋放編號，新增的人需要重新校正', () {
      final tracker = PersonTracker(
        thresholds: const MotionThresholds(personRetentionSeconds: 1),
      );
      final pose = seatedPose();
      final person = tracker.update([pose], 0)[0]!;
      expect(tracker.update([], 1)[0], same(person));
      expect(tracker.update([], 1.01), isEmpty);
      final replacement = tracker.update([pose], 1.1)[0]!;
      expect(replacement, isNot(same(person)));
      expect(replacement.baseline, isNull);
      expect(replacement.result, isNull);
    });

    test('第二人中途入鏡，兩人各自完成校正與拍手計次', () {
      final tracker = PersonTracker();
      final left = _shift(seatedPose(), 0.25);
      final right = _shift(seatedPose(), -0.25);
      for (var frame = 0; frame <= 30; frame++) {
        tracker.update([left], frame / 10);
      }
      expect(tracker.people[0]!.baseline, isNotNull);
      final firstBaseline = tracker.people[0]!.baseline;
      for (var frame = 31; frame <= 62; frame++) {
        tracker.update([right, left], frame / 10);
        if (frame == 40) {
          expect(tracker.people[1]!.baseline, isNull);
          expect(tracker.people[1]!.result, isNull);
        }
      }
      expect(tracker.people[0]!.baseline, same(firstBaseline));
      expect(tracker.people[1]!.baseline, isNotNull);
      final people = tracker.update([
        right,
        _shift(movedPose(BodyMove.clap), 0.25),
      ], 6.3);
      expect(people[0]!.result!.clapCount, 1);
      expect(people[1]!.result!.clapCount, 0);
    });

    test('校正途中消失會重新計時，已完成的基準保留', () {
      final tracker = PersonTracker();
      final pose = seatedPose();
      for (var frame = 0; frame <= 20; frame++) {
        tracker.update([pose], frame / 10);
      }
      final person = tracker.people[0]!;
      tracker.update([], 2.1);
      tracker.update([pose], 2.2);
      expect(person.baselineCollector.progress, 0);
      for (var frame = 23; frame <= 53; frame++) {
        tracker.update([pose], frame / 10);
      }
      final baseline = person.baseline;
      expect(baseline, isNotNull);
      tracker.update([], 5.4);
      tracker.update([pose], 5.5);
      expect(person.baseline, same(baseline));
    });

    test('肩膀不可信時不拿猜測位置覆蓋人物', () {
      final tracker = PersonTracker();
      final pose = seatedPose();
      final person = tracker.update([pose], 0)[0]!;
      tracker.update([
        hiddenPoints(pose, [BodyLandmark.leftShoulder]),
      ], 0.1);
      expect(person.isVisible, isFalse);
      expect(person.lastSeenSeconds, 0);
    });

    test('不合法的人數或時間有清楚錯誤，reset 可以重播', () {
      final tracker = PersonTracker();
      final pose = seatedPose();
      expect(() => tracker.update([pose, pose, pose], 0), throwsArgumentError);
      tracker.update([pose], 1);
      expect(() => tracker.update([pose], 0), throwsArgumentError);
      expect(
        () => tracker.update([pose], double.infinity),
        throwsArgumentError,
      );
      tracker.reset();
      expect(tracker.people, isEmpty);
      expect(tracker.update([pose], 0).keys, [0]);
    });
  });
}

void _collect(BaselineCollector collector, BodyPose pose, int first, int last) {
  for (var frame = first; frame <= last; frame++) {
    collector.update(pose, frame / 10);
  }
}

BodyPose _shift(BodyPose pose, double dx) => BodyPose([
  for (final point in pose.points)
    BodyPoint(x: point.x + dx, y: point.y, visibility: point.visibility),
]);
