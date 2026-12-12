import 'dart:async';

import 'activity_log.dart';
import 'activity_record.dart';

class ActivityTracker {
  ActivityTracker(this.type, {required ActivityLog log, DateTime Function()? now})
      : _log = log,
        _now = now ?? DateTime.now;

  final ActivityType type;
  final ActivityLog _log;
  final DateTime Function() _now;

  DateTime? _startedAt;
  ActivityRecord? _record;

  bool get started => _startedAt != null;

  ActivityRecord? get record => _record;

  String? get recordId => switch (_startedAt) {
        final at? => ActivityRecord.idFor(type, at),
        null => null,
      };

  void start() => _startedAt ??= _now();

  ActivityRecord? finish({
    required bool finished,
    int done = 0,
    int total = 0,
    Map<String, Object?> details = const {},
  }) {
    final startedAt = _startedAt;
    if (startedAt == null || _record != null) return null;
    final record = ActivityRecord.started(
      type: type,
      startedAt: startedAt,
      endedAt: _now(),
      finished: finished,
      done: done,
      total: total,
      details: details,
    );
    _record = record;
    unawaited(_log.add(record));
    return record;
  }
}
