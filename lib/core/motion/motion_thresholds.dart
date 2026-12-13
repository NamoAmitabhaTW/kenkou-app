class MotionThresholds {
  static const defaultVisibility = 0.5;

  const MotionThresholds({
    this.visibility = defaultVisibility,
    this.headVertical = 0.08,
    this.headTurn = 0.2,
    this.shrug = 0.06,
    this.raiseWrist = 0.25,
    this.raiseElbow = 0.05,
    this.openWrist = 0.45,
    this.openElbow = 0.3,
    this.clapClosed = 0.35,
    this.clapOpen = 0.6,
    this.shoulderTouch = 0.45,
    this.touchMaxWristHeight = 0.3,
    this.lean = 0.15,
    this.leanHeadShift = 0.3,
    this.enterSeconds = 0.15,
    this.exitRatio = 0.7,
    this.baselineSeconds = 3,
    this.baselineStillness = 0.12,
    this.minShoulderWidth = 0.000001,
    this.minHeadReferenceWidth = 0.000001,
    this.maxFrameGapSeconds = 0.6,
    this.clapMinIntervalSeconds = 0.15,
    this.personRetentionSeconds = 2.5,
    this.personMatchDistance = 0.35,
    this.sameBodyWidthRatio = 0.2,
    this.duplicatePersonDistance = 0.12,
    this.baselineReuseSeconds = 30,
    this.cueEarlySeconds = 0.3,
    this.cueLateSeconds = 1,
  }) : assert(visibility >= 0 && visibility <= 1),
       assert(headVertical > 0),
       assert(headTurn > 0),
       assert(shrug > 0),
       assert(raiseWrist > 0),
       assert(raiseElbow > 0),
       assert(openWrist > 0),
       assert(openElbow > 0),
       assert(clapClosed > 0 && clapOpen > clapClosed),
       assert(shoulderTouch > 0 && touchMaxWristHeight > 0),
       assert(lean > 0 && leanHeadShift > 0 && enterSeconds >= 0),
       assert(exitRatio > 0 && exitRatio < 1),
       assert(baselineSeconds > 0 && baselineStillness > 0),
       assert(minShoulderWidth > 0 && minHeadReferenceWidth > 0),
       assert(maxFrameGapSeconds > 0 && clapMinIntervalSeconds >= 0),
       assert(personRetentionSeconds >= 0 && personMatchDistance > 0),
       assert(cueEarlySeconds >= 0 && cueLateSeconds >= 0);

  final double visibility;
  final double headVertical;
  final double headTurn;
  final double shrug;
  final double raiseWrist;
  final double raiseElbow;
  final double openWrist;
  final double openElbow;
  final double clapClosed;
  final double clapOpen;
  final double shoulderTouch;
  final double touchMaxWristHeight;
  final double lean;
  final double leanHeadShift;
  final double enterSeconds;
  final double exitRatio;
  final double baselineSeconds;
  final double baselineStillness;
  final double minShoulderWidth;
  final double minHeadReferenceWidth;
  final double maxFrameGapSeconds;
  final double clapMinIntervalSeconds;
  final double personRetentionSeconds;
  final double personMatchDistance;
  final double sameBodyWidthRatio;
  final double duplicatePersonDistance;
  final double baselineReuseSeconds;
  final double cueEarlySeconds;
  final double cueLateSeconds;
}
