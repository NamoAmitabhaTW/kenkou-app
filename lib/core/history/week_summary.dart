import 'activity_record.dart';

DateTime mondayOf(DateTime day) =>
    dayOf(day).subtract(Duration(days: day.weekday - DateTime.monday));

class WeekSummary {
  WeekSummary._(this.monday, this.activeDays, this.counts);

  factory WeekSummary.of(DateTime anyDay, Iterable<ActivityRecord> records) {
    final monday = mondayOf(anyDay);
    final sunday = monday.add(const Duration(days: 6));
    final active = <DateTime>{};
    final counts = <ActivityCategory, int>{};
    for (final record in records) {
      final day = record.day;
      if (day.isBefore(monday) || day.isAfter(sunday)) continue;
      active.add(day);
      final category = record.type.category;
      counts[category] = (counts[category] ?? 0) + 1;
    }
    return WeekSummary._(
      monday,
      Set.unmodifiable(active),
      {
        for (final category in ActivityCategory.values)
          if (counts[category] case final n?) category: n,
      },
    );
  }

  final DateTime monday;

  final Set<DateTime> activeDays;

  final Map<ActivityCategory, int> counts;

  List<DateTime> get days =>
      [for (var i = 0; i < 7; i++) monday.add(Duration(days: i))];

  DateTime get sunday => monday.add(const Duration(days: 6));

  int get activeDayCount => activeDays.length;

  bool isActive(DateTime day) => activeDays.contains(dayOf(day));
}

class DayRecords {
  const DayRecords(this.day, this.records);

  final DateTime day;

  final List<ActivityRecord> records;
}

List<DayRecords> groupByDay(Iterable<ActivityRecord> records) {
  final byDay = <DateTime, List<ActivityRecord>>{};
  for (final record in records) {
    byDay.putIfAbsent(record.day, () => []).add(record);
  }
  final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final day in days)
      DayRecords(
          day, byDay[day]!..sort((a, b) => b.startedAt.compareTo(a.startedAt))),
  ];
}

Set<int> activeDaysInMonth(DateTime month, Iterable<ActivityRecord> records) => {
      for (final record in records)
        if (record.day.year == month.year && record.day.month == month.month)
          record.day.day,
    };
