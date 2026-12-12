abstract final class ExitText {
  static String message(int completedSteps) =>
      completedSteps == 0 ? '今天先休息也沒關係。' : '已經做了 $completedSteps 個動作，\n做到這裡也很好。';

  static String note({required int completedSteps}) =>
      completedSteps >= 1 ? '先結束的話，做到這裡的練習會記下來' : '先結束的話，這次不會記下來';
}
