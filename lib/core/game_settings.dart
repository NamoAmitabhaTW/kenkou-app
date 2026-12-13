const kMinGameSeconds = 10;
const kMaxGameSeconds = 180;
const kMinCellsPerSecond = 1.0;
const kMaxCellsPerSecond = 6.0;
const kMinCellsPerCommand = 1;
const kMaxCellsPerCommand = 3;
const kMinTetrisFallSeconds = 1.0;
const kMaxTetrisFallSeconds = 6.0;
const kTetrisFallSecondsStep = 0.5;
const kMinTetrisMinutes = 1;
const kMaxTetrisMinutes = 5;
const kMinMonsterCount = 0;
const kMaxMonsterCount = 4;
const kMinMonsterSpeed = 0.25;
const kMaxMonsterSpeed = 1.0;
const kMonsterSpeedStep = 0.25;

class GameSettings {
  const GameSettings({
    this.gameSeconds = 30,
    this.cellsPerSecond = 3,
    this.cellsPerCommand = 1,
    this.monsterCount = 1,
    this.monsterSpeed = 0.5,
    this.tetrisFallSeconds = 1.5,
    this.tetrisMinutes = 3,
    this.tetrisUnlimited = false,
    this.showDebug = false,
    this.showSkeleton = true,
  });

  final int gameSeconds;

  final double cellsPerSecond;

  final int cellsPerCommand;

  final int monsterCount;

  final double monsterSpeed;

  final double tetrisFallSeconds;

  final int tetrisMinutes;

  final bool tetrisUnlimited;

  int? get tetrisLimitSeconds => tetrisUnlimited ? null : tetrisMinutes * 60;

  final bool showDebug;

  final bool showSkeleton;

  GameSettings copyWith({
    int? gameSeconds,
    double? cellsPerSecond,
    int? cellsPerCommand,
    int? monsterCount,
    double? monsterSpeed,
    double? tetrisFallSeconds,
    int? tetrisMinutes,
    bool? tetrisUnlimited,
    bool? showDebug,
    bool? showSkeleton,
  }) {
    return GameSettings(
      gameSeconds: gameSeconds ?? this.gameSeconds,
      cellsPerSecond: cellsPerSecond ?? this.cellsPerSecond,
      cellsPerCommand: cellsPerCommand ?? this.cellsPerCommand,
      monsterCount: monsterCount ?? this.monsterCount,
      monsterSpeed: monsterSpeed ?? this.monsterSpeed,
      tetrisFallSeconds: tetrisFallSeconds ?? this.tetrisFallSeconds,
      tetrisMinutes: tetrisMinutes ?? this.tetrisMinutes,
      tetrisUnlimited: tetrisUnlimited ?? this.tetrisUnlimited,
      showDebug: showDebug ?? this.showDebug,
      showSkeleton: showSkeleton ?? this.showSkeleton,
    );
  }

  Map<String, Object?> toJson() => {
        'gameSeconds': gameSeconds,
        'cellsPerSecond': cellsPerSecond,
        'cellsPerCommand': cellsPerCommand,
        'monsterCount': monsterCount,
        'monsterSpeed': monsterSpeed,
        'tetrisFallSeconds': tetrisFallSeconds,
        'tetrisMinutes': tetrisMinutes,
        'tetrisUnlimited': tetrisUnlimited,
        'showDebug': showDebug,
        'showSkeleton': showSkeleton,
      };

  factory GameSettings.fromJson(Map<String, Object?> json) {
    const defaults = GameSettings();
    return GameSettings(
      gameSeconds: ((json['gameSeconds'] as num?)?.toInt() ?? defaults.gameSeconds)
          .clamp(kMinGameSeconds, kMaxGameSeconds),
      cellsPerSecond:
          ((json['cellsPerSecond'] as num?)?.toDouble() ?? defaults.cellsPerSecond)
              .clamp(kMinCellsPerSecond, kMaxCellsPerSecond),
      cellsPerCommand:
          ((json['cellsPerCommand'] as num?)?.toInt() ?? defaults.cellsPerCommand)
              .clamp(kMinCellsPerCommand, kMaxCellsPerCommand),
      monsterCount:
          ((json['monsterCount'] as num?)?.toInt() ?? defaults.monsterCount)
              .clamp(kMinMonsterCount, kMaxMonsterCount),
      monsterSpeed: _readStepped(json['monsterSpeed'], defaults.monsterSpeed,
          kMonsterSpeedStep, kMinMonsterSpeed, kMaxMonsterSpeed),
      tetrisFallSeconds: _readStepped(json['tetrisFallSeconds'],
          defaults.tetrisFallSeconds, kTetrisFallSecondsStep,
          kMinTetrisFallSeconds, kMaxTetrisFallSeconds),
      tetrisMinutes:
          ((json['tetrisMinutes'] as num?)?.toInt() ?? defaults.tetrisMinutes)
              .clamp(kMinTetrisMinutes, kMaxTetrisMinutes),
      tetrisUnlimited: json['tetrisUnlimited'] as bool? ?? defaults.tetrisUnlimited,
      showDebug: json['showDebug'] as bool? ?? defaults.showDebug,
      showSkeleton: json['showSkeleton'] as bool? ?? defaults.showSkeleton,
    );
  }
}

double _readStepped(
    Object? raw, double fallback, double step, double min, double max) {
  final value = (raw as num?)?.toDouble();
  if (value == null) return fallback;
  final snapped = (value / step).round() * step;
  return snapped.clamp(min, max);
}
