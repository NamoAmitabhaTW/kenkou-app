import 'body_geometry.dart';

class BaselineHeadMetrics {
  const BaselineHeadMetrics({
    this.noseOffsetX = 0,
    required this.noseOffsetY,
    required this.turnRatio,
    required this.shoulderHeadDistance,
  });

  final double noseOffsetX;
  final double noseOffsetY;
  final double turnRatio;
  final double shoulderHeadDistance;
}

class BodyBaseline {
  BodyBaseline({
    this.noseOffsetX = 0,
    required this.shoulderWidth,
    required this.noseOffsetY,
    required this.turnRatio,
    required this.shoulderHeadDistance,
    required this.shoulderTilt,
    this.noseX = 0,
    this.noseY = 0,
    this.leftAxisX = 1,
    this.leftAxisY = 0,
    required this.headReferenceKind,
    Map<HeadReferenceKind, BaselineHeadMetrics>? headMetrics,
  }) : headMetrics = Map.unmodifiable({
         ...?headMetrics,
         headReferenceKind: BaselineHeadMetrics(
           noseOffsetX: noseOffsetX,
           noseOffsetY: noseOffsetY,
           turnRatio: turnRatio,
           shoulderHeadDistance: shoulderHeadDistance,
         ),
       });

  final double shoulderWidth;
  final double noseOffsetX;
  final double noseOffsetY;
  final double turnRatio;
  final double shoulderHeadDistance;
  final double shoulderTilt;

  final double noseX;
  final double noseY;
  final double leftAxisX;
  final double leftAxisY;
  final HeadReferenceKind headReferenceKind;
  final Map<HeadReferenceKind, BaselineHeadMetrics> headMetrics;

  BaselineHeadMetrics? metricsFor(HeadReferenceKind kind) => headMetrics[kind];
}
