import 'activity_record.dart';

abstract interface class ActivityLog {
  Future<bool> add(ActivityRecord record);

  Future<List<ActivityRecord>> between(DateTime firstDay, DateTime lastDay);

  Future<List<DateTime>> monthsWithRecords();
}
