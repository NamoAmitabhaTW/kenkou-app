import '../../../core/history/activity_details.dart';
import '../../../core/history/activity_record.dart';
import '../../../core/history/week_summary.dart';

typedef Highlight = ({String lead, String value, String tail});

abstract final class RecordText {
  static const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

  static String title(ActivityRecord record) {
    final song = ActivityDetails.textOf(record.details, ActivityDetails.title);
    if (record.type == ActivityType.rhythm && song != null) return song;
    return record.type.label;
  }

  static String summary(ActivityRecord record) {
    final details = record.details;
    final done = record.done;
    final total = record.total;
    final parts = <String>[];
    switch (record.type) {
      case ActivityType.kenkou:
        final skipped = ActivityDetails.intOf(details, ActivityDetails.skipped) ?? 0;
        if (total > 0 && done >= total) {
          parts.add('完成 $done 個動作');
        } else if (done > 0 || total > 0) {
          parts.add(skipped > 0 ? '做了 $done 個動作，跳過 $skipped 個' : '做了 $done 個動作');
        }
      case ActivityType.warmup || ActivityType.rhythm:
        if (done > 0) parts.add('做到 $done 個動作');
      case ActivityType.quiz:
        final answered = ActivityDetails.intOf(details, ActivityDetails.answered);
        if (total > 0) {
          parts.add(
            !record.finished && answered != null && answered < total
                ? '答了 $answered 題，答對 $done 題'
                : '答對 $done / $total 題',
          );
        }
      case ActivityType.pacman:
        parts.add('$done 分');
        final coins = ActivityDetails.intOf(details, ActivityDetails.coins);
        if (coins != null) parts.add('吃到 $coins 顆金幣');
      case ActivityType.tetris:
        parts.add('$done 分');
        final lines = ActivityDetails.intOf(details, ActivityDetails.lines);
        if (lines != null) parts.add('消掉 $lines 列');
      case ActivityType.angpiau:
        if (total > 0) parts.add('$total 人一起玩');
        final winner = ActivityDetails.textOf(details, ActivityDetails.winner);
        if (winner != null) parts.add('第一名 $winner');
      case ActivityType.aiDraw || ActivityType.aiMemory || ActivityType.aiTreasure:
        parts.add(_aiLine(record));
    }
    if (_showsDuration(record.type)) parts.add(minutes(record.duration));
    return parts.join(' · ');
  }

  static String _aiLine(ActivityRecord record) {
    final title = ActivityDetails.textOf(record.details, ActivityDetails.title);
    return switch (record.type) {
      ActivityType.aiDraw when title != null => '畫了「$title」',
      ActivityType.aiDraw when record.done > 0 => '畫了一張圖',
      ActivityType.aiDraw => '和平安一起聊',
      ActivityType.aiMemory when title != null => '做了卡片「$title」',
      ActivityType.aiMemory when record.done > 0 => '做了一張回憶卡片',
      ActivityType.aiMemory => '一起看照片、聊往事',
      _ when record.done > 0 && record.total > 0 => '找到 ${record.done} / ${record.total} 個寶物',
      _ => '一起找寶物',
    };
  }

  static bool _showsDuration(ActivityType type) =>
      type != ActivityType.quiz &&
      type != ActivityType.pacman &&
      type != ActivityType.tetris &&
      type != ActivityType.angpiau;

  static Highlight? highlight(ActivityRecord record) {
    final done = record.done;
    final total = record.total;
    return switch (record.type) {
      ActivityType.kenkou when total > 0 && done >= total => (
        lead: '',
        value: '$done',
        tail: '/ $total 個動作',
      ),
      ActivityType.kenkou when done > 0 || total > 0 => (lead: '做了', value: '$done', tail: '個動作'),
      ActivityType.warmup ||
      ActivityType.rhythm when done > 0 => (lead: '做到', value: '$done', tail: '個動作'),
      ActivityType.quiz when total > 0 =>
        record.finished
            ? (lead: '答對', value: '$done', tail: '/ $total 題')
            : (lead: '答對', value: '$done', tail: '題'),
      ActivityType.pacman || ActivityType.tetris => (lead: '', value: '$done', tail: '分'),
      ActivityType.angpiau when total > 0 => (lead: '', value: '$total', tail: '人一起玩'),
      ActivityType.aiTreasure when done > 0 && total > 0 => (
        lead: '找到',
        value: '$done',
        tail: '/ $total 個寶物',
      ),
      _ => null,
    };
  }

  static List<String> notes(ActivityRecord record) {
    final details = record.details;
    switch (record.type) {
      case ActivityType.kenkou:
        final skipped = ActivityDetails.intOf(details, ActivityDetails.skipped) ?? 0;
        return [if (skipped > 0) '跳過 $skipped 個'];
      case ActivityType.quiz:
        final answered = ActivityDetails.intOf(details, ActivityDetails.answered);
        return [
          if (!record.finished && answered != null && answered < record.total) '答了 $answered 題',
        ];
      case ActivityType.pacman:
        final coins = ActivityDetails.intOf(details, ActivityDetails.coins);
        return [
          if (coins != null) '吃到 $coins 顆金幣',
          if (details[ActivityDetails.cleared] == true) '金幣全部吃完',
        ];
      case ActivityType.tetris:
        final lines = ActivityDetails.intOf(details, ActivityDetails.lines);
        return [if (lines != null) '消掉 $lines 列'];
      case ActivityType.angpiau:
        final winner = ActivityDetails.textOf(details, ActivityDetails.winner);
        return [if (winner != null) '第一名 $winner'];
      case ActivityType.aiDraw || ActivityType.aiMemory:
        return [_aiLine(record)];
      case ActivityType.aiTreasure:
        final found = ActivityDetails.textsOf(details, ActivityDetails.found);
        return found.isEmpty && record.done == 0 ? ['一起找寶物'] : found;
      case ActivityType.warmup || ActivityType.rhythm:
        return const [];
    }
  }

  static String minutes(Duration duration) {
    final minutes = (duration.inSeconds / 60).round();
    return minutes < 1 ? '不到 1 分鐘' : '$minutes 分鐘';
  }

  static String length(Duration duration) {
    final seconds = duration.inSeconds;
    if (seconds < 60) return '${seconds < 1 ? 1 : seconds} 秒';
    final hours = duration.inHours;
    final minutes = duration.inMinutes % 60;
    if (hours > 0) return minutes == 0 ? '$hours 小時' : '$hours 小時 $minutes 分';
    final rest = seconds % 60;
    return rest == 0 ? '$minutes 分鐘' : '$minutes 分 $rest 秒';
  }

  static String time(ActivityRecord record) => clock(record.localStart);

  static String clock(DateTime local) {
    final hour = local.hour;
    final period = switch (hour) {
      < 5 => '凌晨',
      < 12 => '上午',
      12 => '中午',
      < 18 => '下午',
      _ => '晚上',
    };
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$period $hour12:${local.minute.toString().padLeft(2, '0')}';
  }

  static String date(DateTime day, DateTime today) {
    final year = day.year == today.year ? '' : '${day.year} 年 ';
    return '$year${day.month} 月 ${day.day} 日（${_weekdays[day.weekday - 1]}）';
  }

  static String dayHeading(DateTime day, DateTime today) => switch (_relative(day, today)) {
    final word? => '$word　${date(day, today)}',
    null => date(day, today),
  };

  static String? _relative(DateTime day, DateTime today) {
    if (day == today) return '今天';
    if (day == today.subtract(const Duration(days: 1))) return '昨天';
    return null;
  }

  static String weekRange(WeekSummary week) {
    final monday = week.monday;
    final sunday = week.sunday;
    final end = sunday.month == monday.month
        ? '${sunday.day} 日'
        : '${sunday.month} 月 ${sunday.day} 日';
    return '${monday.month} 月 ${monday.day} 日～$end';
  }

  static String weekMessage(int activeDays) => switch (activeDays) {
    0 => '這週還沒開始，今天一起動一動吧！',
    7 => '這週天天都有動，太厲害了！',
    _ => '這週動了 $activeDays 天，很棒！',
  };

  static String monthTitle(DateTime month) => '${month.year} 年 ${month.month} 月';

  static String monthMessage(int activeDays) =>
      activeDays == 0 ? '這個月還沒有紀錄' : '這個月動了 $activeDays 天';
}
