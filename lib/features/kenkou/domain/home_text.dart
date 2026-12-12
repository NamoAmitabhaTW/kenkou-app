import '../../../core/history/week_summary.dart';

abstract final class HomeText {
  static const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

  static String date(DateTime now) => '${now.month} 月 ${now.day} 日 星期${_weekdays[now.weekday - 1]}';

  static String week(WeekSummary week, DateTime today, {bool short = false}) {
    final days = week.activeDayCount;
    if (days == 0) return short ? '今天一起來！' : '這週還沒開始，今天一起來！';
    if (short) return '做了 $days 天';
    return week.isActive(today) ? '做了 $days 天，很棒！' : '做了 $days 天，今天也一起來！';
  }

  static const pingan = '今天也一起動動嘴巴！';
}
