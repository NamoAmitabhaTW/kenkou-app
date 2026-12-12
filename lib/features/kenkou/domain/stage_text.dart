import 'exercise_program.dart';

abstract final class StageText {
  static String title(KenkouStage stage) => '第 ${stage.index + 1} 段：${stage.label}';

  static String doneTitle(KenkouStage stage) => '第 ${stage.index + 1} 段完成了！';

  static String done(KenkouStage stage) => switch (stage) {
    KenkouStage.lipsCheeks => '嘴唇和臉頰都動過了，做得很好。',
    KenkouStage.voice => '「怕、踏、卡、啦」都大聲說過了，做得很好。',
    KenkouStage.massage => '口水腺都按摩過了，做得很好。',
    KenkouStage.tongue => '舌頭也動過了，做得很好。',
  };

  static String preview(KenkouStage stage, int steps) {
    final what = switch (stage) {
      KenkouStage.lipsCheeks => '嘟嘴、鼓臉頰、舌頭頂臉頰',
      KenkouStage.voice => '大聲說「怕、踏、卡、啦」',
      KenkouStage.massage => '按摩耳朵前、下巴下面',
      KenkouStage.tongue => '舌頭往上下左右伸、轉圈',
    };
    return '$what，$steps 個動作';
  }
}
