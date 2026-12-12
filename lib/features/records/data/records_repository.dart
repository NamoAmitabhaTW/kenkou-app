import '../../../core/history/activity_log.dart';
import '../../../core/history/activity_record.dart';
import '../../../core/storage/activity_logs.dart';

class RecordEntry {
  const RecordEntry(this.record);

  final ActivityRecord record;
}

class RecordsRepository {
  RecordsRepository({ActivityLog? log}) : _log = log ?? ActivityLogs.shared;

  final ActivityLog _log;

  Future<List<RecordEntry>> between(DateTime firstDay, DateTime lastDay) async {
    final records = await _log.between(firstDay, lastDay);
    return [for (final record in records) RecordEntry(record)];
  }

  Future<List<DateTime>> months() => _log.monthsWithRecords();
}
