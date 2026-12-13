const kMinFaceReps = 1;
const kMaxFaceReps = 20;
const kMinPatakaReps = 1;
const kMaxPatakaReps = 20;
const kMinHoldMillis = 500;
const kMaxHoldMillis = 5000;
const kMinStrictness = 60;
const kMaxStrictness = 95;

class KenkouSettings {
  const KenkouSettings({
    this.faceReps = 5,
    this.holdMillis = 1500,
    this.patakaReps = 8,
    this.strictness = 80,
    this.showDebug = false,
    this.showSkeleton = true,
  });

  final int faceReps;

  final int holdMillis;

  static const _holdDefaultsVersion = 2;

  final int patakaReps;

  final int strictness;

  final bool showDebug;

  final bool showSkeleton;


  Duration get hold => Duration(milliseconds: holdMillis);

  double get enterThreshold => strictness / 100;

  KenkouSettings copyWith({
    int? faceReps,
    int? holdMillis,
    int? patakaReps,
    int? strictness,
    bool? showDebug,
    bool? showSkeleton,
  }) {
    return KenkouSettings(
      faceReps: faceReps ?? this.faceReps,
      holdMillis: holdMillis ?? this.holdMillis,
      patakaReps: patakaReps ?? this.patakaReps,
      strictness: strictness ?? this.strictness,
      showDebug: showDebug ?? this.showDebug,
      showSkeleton: showSkeleton ?? this.showSkeleton,
    );
  }

  Map<String, Object?> toJson() => {
        'faceReps': faceReps,
        'holdMillis': holdMillis,
        'holdDefaultsVersion': _holdDefaultsVersion,
        'patakaReps': patakaReps,
        'strictness': strictness,
        'showDebug': showDebug,
        'showSkeleton': showSkeleton,
      };

  factory KenkouSettings.fromJson(Map<String, Object?> json) {
    const defaults = KenkouSettings();
    int read(String key, int fallback, int min, int max) =>
        ((json[key] as num?)?.toInt() ?? fallback).clamp(min, max);

    return KenkouSettings(
      faceReps: read('faceReps', defaults.faceReps, kMinFaceReps, kMaxFaceReps),
      holdMillis: json['holdDefaultsVersion'] == null &&
              json['holdMillis'] == 3000
          ? defaults.holdMillis
          : read('holdMillis', defaults.holdMillis, kMinHoldMillis,
              kMaxHoldMillis),
      patakaReps: read(
          'patakaReps', defaults.patakaReps, kMinPatakaReps, kMaxPatakaReps),
      strictness: read(
          'strictness', defaults.strictness, kMinStrictness, kMaxStrictness),
      showDebug: json['showDebug'] as bool? ?? defaults.showDebug,
      showSkeleton: json['showSkeleton'] as bool? ?? defaults.showSkeleton,
    );
  }
}
