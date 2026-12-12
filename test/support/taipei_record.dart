import 'package:futuremode2026/core/history/activity_record.dart';

ActivityRecord taipeiRecord(String local,
    {ActivityType type = ActivityType.kenkou,
    int done = 24,
    Map<String, Object?> details = const {}}) {
  final utc = DateTime.parse('${local}Z').subtract(const Duration(hours: 8));
  return ActivityRecord(
    id: ActivityRecord.idFor(type, utc),
    type: type,
    startedAt: utc,
    utcOffset: const Duration(hours: 8),
    duration: const Duration(minutes: 9, seconds: 40),
    finished: done == 24,
    done: done,
    total: 24,
    details: details,
  );
}
