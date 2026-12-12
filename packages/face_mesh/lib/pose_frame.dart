import 'dart:typed_data';
import 'dart:ui';

enum PoseModel { lite, full }

class PoseLandmark {
  const PoseLandmark({
    required this.x,
    required this.y,
    required this.visibility,
    required this.presence,
  });

  final double x, y;

  final double visibility, presence;
}

class PosePerson {
  const PosePerson({required this.landmarks});

  final List<PoseLandmark> landmarks;

  PoseLandmark operator [](int index) => landmarks[index];
}

class PoseFrame {
  const PoseFrame({
    required this.people,
    required this.imageSize,
    required this.timestampMs,
    required this.inferenceMs,
  });

  final List<PosePerson> people;
  final Size imageSize;
  final int timestampMs;
  final double inferenceMs;

  factory PoseFrame.fromMap(Map<Object?, Object?> map) {
    final poseCount = map['poseCount'];
    if (poseCount is! int || poseCount < 0) {
      throw const FormatException('poseCount 必須是非負整數');
    }
    final raw = map['landmarks'];
    final expectedLength = poseCount * 33 * 4;
    if (raw is! Float32List || raw.length != expectedLength) {
      throw FormatException('landmarks 必須是長度 $expectedLength 的 Float32List');
    }

    return PoseFrame(
      people: List.unmodifiable(
        List.generate(poseCount, (personIndex) {
          return PosePerson(
            landmarks: List.unmodifiable(
              List.generate(33, (landmarkIndex) {
                final offset = (personIndex * 33 + landmarkIndex) * 4;
                return PoseLandmark(
                  x: raw[offset],
                  y: raw[offset + 1],
                  visibility: raw[offset + 2],
                  presence: raw[offset + 3],
                );
              }, growable: false),
            ),
          );
        }, growable: false),
      ),
      imageSize: Size(
        (map['imageWidth'] as num).toDouble(),
        (map['imageHeight'] as num).toDouble(),
      ),
      timestampMs: map['timestampMs'] as int,
      inferenceMs: (map['inferenceMs'] as num).toDouble(),
    );
  }
}
