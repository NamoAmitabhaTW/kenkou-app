import 'package:flutter/foundation.dart';

import '../history/activity_log.dart';
import 'drift_activity_log.dart';

abstract final class ActivityLogs {
  static ActivityLog? _shared;

  static ActivityLog get shared => _shared ??= DriftActivityLog();

  @visibleForTesting
  static set shared(ActivityLog? log) => _shared = log;
}
