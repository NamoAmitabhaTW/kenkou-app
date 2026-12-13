enum ActivityType {
  kenkou('健口操'),
  warmup('暖身'),
  rhythm('跟著音樂動一動'),
  quiz('快問快答'),
  pacman('小精靈吃金幣'),
  tetris('俄羅斯方塊'),
  angpiau('尪仔標'),
  aiDraw('一起說畫'),
  aiMemory('我們的好時光'),
  aiTreasure('家中尋寶');

  const ActivityType(this.label);

  final String label;

  ActivityCategory get category => switch (this) {
        kenkou => ActivityCategory.kenkou,
        warmup => ActivityCategory.warmup,
        rhythm => ActivityCategory.rhythm,
        quiz => ActivityCategory.quiz,
        pacman || tetris || angpiau => ActivityCategory.games,
        aiDraw || aiMemory || aiTreasure => ActivityCategory.ai,
      };

  static ActivityType? fromName(String? name) {
    for (final type in values) {
      if (type.name == name) return type;
    }
    return null;
  }
}

enum ActivityCategory {
  kenkou('健口操'),
  warmup('暖身'),
  rhythm('動一動'),
  quiz('快問快答'),
  games('小遊戲'),
  ai('玩AI');

  const ActivityCategory(this.label);

  final String label;
}

class ActivityRecord {
  const ActivityRecord({
    required this.id,
    required this.type,
    required this.startedAt,
    required this.utcOffset,
    required this.duration,
    required this.finished,
    this.done = 0,
    this.total = 0,
    this.details = const {},
  });

  factory ActivityRecord.started({
    required ActivityType type,
    required DateTime startedAt,
    required DateTime endedAt,
    required bool finished,
    int done = 0,
    int total = 0,
    Map<String, Object?> details = const {},
  }) =>
      ActivityRecord(
        id: idFor(type, startedAt),
        type: type,
        startedAt: startedAt.toUtc(),
        utcOffset: startedAt.toLocal().timeZoneOffset,
        duration: endedAt.difference(startedAt),
        finished: finished,
        done: done,
        total: total,
        details: details,
      );

  static String idFor(ActivityType type, DateTime startedAt) =>
      '${type.name}_${startedAt.microsecondsSinceEpoch}';

  final String id;
  final ActivityType type;

  final DateTime startedAt;

  final Duration utcOffset;

  final Duration duration;

  final bool finished;

  final int done;

  final int total;

  final Map<String, Object?> details;

  DateTime get localStart => startedAt.toUtc().add(utcOffset);

  DateTime get day => dayOf(localStart);

  @override
  bool operator ==(Object other) =>
      other is ActivityRecord &&
      other.id == id &&
      other.type == type &&
      other.startedAt == startedAt &&
      other.utcOffset == utcOffset &&
      other.duration == duration &&
      other.finished == finished &&
      other.done == done &&
      other.total == total &&
      _sameDetails(other.details, details);

  @override
  int get hashCode => Object.hash(id, type, startedAt, done, total);

  static bool _sameDetails(Map<String, Object?> a, Map<String, Object?> b) =>
      _deepEquals(a, b);

  static bool _deepEquals(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.keys.every((k) => b.containsKey(k) && _deepEquals(a[k], b[k]));
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  @override
  String toString() => 'ActivityRecord($id, done $done/$total)';
}

DateTime dayOf(DateTime wallClock) =>
    DateTime.utc(wallClock.year, wallClock.month, wallClock.day);

DateTime today([DateTime? now]) => dayOf((now ?? DateTime.now()).toLocal());
