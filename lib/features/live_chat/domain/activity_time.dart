abstract final class ActivityTime {
  static int minutesLeft(Duration elapsed, Duration wrapUpAt) {
    final left = wrapUpAt - elapsed;
    if (left <= Duration.zero) return 0;
    return (left.inSeconds + 59) ~/ 60;
  }

  static String timeLeftLabel(Duration elapsed, Duration wrapUpAt) {
    final left = wrapUpAt - elapsed;
    if (left <= Duration.zero) return '快結束了';
    if (left < const Duration(minutes: 1)) {
      return '還有 ${left.inSeconds < 1 ? 1 : left.inSeconds} 秒';
    }
    return '還有 ${minutesLeft(elapsed, wrapUpAt)} 分鐘';
  }

  static bool isEndingSoon(Duration elapsed, Duration wrapUpAt) =>
      wrapUpAt - elapsed <= const Duration(minutes: 2);
}
