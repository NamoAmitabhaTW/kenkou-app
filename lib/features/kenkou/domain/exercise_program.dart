import '../../../core/voice/syllable.dart';
import 'face_geometry.dart';
import 'mouth_shape.dart';
import 'settings.dart';

enum StepMode {
  face,

  speech,

  guided,
}

enum FaceMarker {
  none,

  cheek,

  parotid,

  submandibular,

  sublingual,

  tongueDown,

  tongueUp,

  tongueSides,

  tongueCircleClockwise,

  tongueCircleCounterclockwise,
}

class GuidedCue {
  const GuidedCue(this.text, {required this.seconds, this.marker})
      : assert(seconds > 0);

  final String text;
  final int seconds;

  final FaceMarker? marker;
}

class ExerciseStep {
  const ExerciseStep({
    required this.id,
    required this.section,
    required this.mode,
    this.shapes = const [],
    this.syllable,
    this.side,
    this.marker = FaceMarker.none,
    this.reps = 1,
    this.cues = const [],
    this.detail,
    this.caution,
  }) : assert(mode != StepMode.face || shapes.length > 0),
       assert(mode != StepMode.speech || syllable != null),
       assert(marker != FaceMarker.cheek || side != null),
       assert(mode == StepMode.guided || cues.length == 0);

  final String id;

  final String section;
  final StepMode mode;

  final List<MouthShape> shapes;

  final Syllable? syllable;

  final FaceSide? side;

  final FaceMarker marker;

  final int reps;

  final List<GuidedCue> cues;

  final String? detail;

  final String? caution;

  bool get usesFaceScore => mode == StepMode.face;

  List<GuidedCue> get guidedCues => [for (var i = 0; i < reps; i++) ...cues];
}

enum KenkouStage {
  lipsCheeks('嘴唇臉頰'),
  voice('發音'),
  tongue('舌頭'),
  massage('按摩');

  const KenkouStage(this.label);

  final String label;
}

KenkouStage stageOf(ExerciseStep step) {
  final id = step.id;
  if (id.startsWith('pataka_')) return KenkouStage.voice;
  if (id.startsWith('saliva_')) return KenkouStage.massage;
  return switch (id) {
    'lips_u_i' ||
    'cheek_puff_suck' ||
    'tongue_press_left' ||
    'tongue_press_right' =>
      KenkouStage.lipsCheeks,
    'tongue_down' || 'tongue_up' || 'tongue_sides' || 'tongue_circle' =>
      KenkouStage.tongue,
    _ => throw ArgumentError.value(id, 'step', '這個動作還沒分到任何一段'),
  };
}

const kPatakaSets = 2;

List<ExerciseStep> buildProgram(KenkouSettings settings) {
  const lips = '口唇體操';
  const cheeks = '嘴唇與臉頰體操';
  const tonguePress = '舌壓訓練';
  const saliva = '唾液腺按摩';
  const tongue = '舌頭訓練';

  return [
    ExerciseStep(
      id: 'lips_u_i',
      section: lips,
      mode: StepMode.face,
      shapes: const [MouthShape.u, MouthShape.i],
      reps: settings.faceReps,
    ),
    ExerciseStep(
      id: 'cheek_puff_suck',
      section: cheeks,
      mode: StepMode.guided,
      cues: const [
        GuidedCue('鼓起臉頰', seconds: 5),
        GuidedCue('縮起臉頰', seconds: 5),
      ],
      reps: settings.faceReps,
    ),
    const ExerciseStep(
      id: 'tongue_press_left',
      section: tonguePress,
      mode: StepMode.guided,
      side: FaceSide.left,
      marker: FaceMarker.cheek,
      cues: [GuidedCue('舌頭用力頂住左邊臉頰', seconds: 20)],
      detail: '手指從外面按住抵抗,慢慢頂 10 次',
    ),
    const ExerciseStep(
      id: 'tongue_press_right',
      section: tonguePress,
      mode: StepMode.guided,
      side: FaceSide.right,
      marker: FaceMarker.cheek,
      cues: [GuidedCue('舌頭用力頂住右邊臉頰', seconds: 20)],
      detail: '手指從外面按住抵抗,慢慢頂 10 次',
    ),
    for (var set = 1; set <= kPatakaSets; set++)
      for (final syllable in Syllable.values)
        ExerciseStep(
          id: 'pataka_${syllable.name}_$set',
          section: '發音體操 第 $set 組',
          mode: StepMode.speech,
          syllable: syllable,
          reps: settings.patakaReps,
        ),

    const ExerciseStep(
      id: 'tongue_down',
      section: tongue,
      mode: StepMode.guided,
      marker: FaceMarker.tongueDown,
      cues: [GuidedCue('舌頭往下伸', seconds: 10)],
      detail: '像要碰到下巴尖端一樣',
    ),
    const ExerciseStep(
      id: 'tongue_up',
      section: tongue,
      mode: StepMode.guided,
      marker: FaceMarker.tongueUp,
      cues: [GuidedCue('舌頭往上伸', seconds: 10)],
      detail: '像要碰到鼻尖一樣',
    ),
    const ExerciseStep(
      id: 'tongue_sides',
      section: tongue,
      mode: StepMode.guided,
      marker: FaceMarker.tongueSides,
      cues: [GuidedCue('舌頭往左、往右伸', seconds: 10)],
    ),
    const ExerciseStep(
      id: 'tongue_circle',
      section: tongue,
      mode: StepMode.guided,
      cues: [
        GuidedCue('舌頭順時針轉圈',
            seconds: 10, marker: FaceMarker.tongueCircleClockwise),
        GuidedCue('舌頭逆時針轉圈',
            seconds: 10, marker: FaceMarker.tongueCircleCounterclockwise),
      ],
      detail: '跟著綠色箭頭的方向轉',
    ),

    const ExerciseStep(
      id: 'saliva_parotid',
      section: saliva,
      mode: StepMode.guided,
      marker: FaceMarker.parotid,
      cues: [GuidedCue('手指放耳朵前面,畫圓按摩', seconds: 20)],
      detail: '大約在上排後牙的位置,按 10 圈',
    ),
    const ExerciseStep(
      id: 'saliva_submandibular',
      section: saliva,
      mode: StepMode.guided,
      marker: FaceMarker.submandibular,
      cues: [GuidedCue('按壓下巴骨內側的凹陷處', seconds: 25)],
      detail: '從耳朵下方往下巴,依序按 3～4 處,每處 5 下',
    ),
    const ExerciseStep(
      id: 'saliva_sublingual',
      section: saliva,
      mode: StepMode.guided,
      marker: FaceMarker.sublingual,
      cues: [GuidedCue('兩手拇指往上壓下巴下方', seconds: 20)],
      detail: '拇指併攏,抵住軟軟的地方,慢慢壓 10 次',
    ),
  ];
}
