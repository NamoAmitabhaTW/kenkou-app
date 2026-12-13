abstract final class ActivityDetails {
  static const title = 'title';

  static const skipped = 'skipped';

  static const stages = 'stages';

  static const answered = 'answered';

  static const coins = 'coins';
  static const cleared = 'cleared';

  static const lines = 'lines';
  static const toppedOut = 'toppedOut';

  static const winner = 'winner';

  static const picture = 'picture';
  static const images = 'images';

  static const found = 'found';

  static int? intOf(Map<String, Object?> details, String key) => switch (details[key]) {
    final int number => number,
    final num number when number.isFinite => number.round(),
    _ => null,
  };

  static String? textOf(Map<String, Object?> details, String key) => switch (details[key]) {
    final String s when s.trim().isNotEmpty => s.trim(),
    _ => null,
  };

  static List<String> textsOf(Map<String, Object?> details, String key) => switch (details[key]) {
    final List<Object?> items => [
      for (final item in items)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ],
    _ => const [],
  };

  static List<StageResult> stagesOf(Map<String, Object?> details) => switch (details[stages]) {
    final List<Object?> items => [
      for (final item in items)
        if (StageResult.fromJson(item) case final stage?) stage,
    ],
    _ => const [],
  };
}

class StageResult {
  const StageResult(this.name, this.done, this.total);

  final String name;
  final int done;
  final int total;

  bool get complete => total > 0 && done >= total;

  Map<String, Object?> toJson() => {'name': name, 'done': done, 'total': total};

  static StageResult? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    final done = json['done'];
    final total = json['total'];
    if (name is! String || name.isEmpty || done is! num || total is! num) return null;
    if (!done.isFinite || !total.isFinite) return null;
    return StageResult(name, done.round(), total.round());
  }

  @override
  bool operator ==(Object other) =>
      other is StageResult && other.name == name && other.done == done && other.total == total;

  @override
  int get hashCode => Object.hash(name, done, total);

  @override
  String toString() => 'StageResult($name, $done/$total)';
}
