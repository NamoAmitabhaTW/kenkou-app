import 'exercise_program.dart';
import 'mouth_shape.dart';
import 'session_runner.dart';

enum DemoArrow {
  none,

  parotid,

  circleClockwise,
  circleCounterclockwise,
}

class DemoImage {
  const DemoImage(
    this.asset, {
    this.flipped = false,
    this.alternates = false,
    this.arrow = DemoArrow.none,
  }) : assert(!(flipped && alternates));

  final String asset;

  final bool flipped;

  final bool alternates;

  final DemoArrow arrow;

  static const alternateEvery = Duration(seconds: 2);

  static const _dir = 'assets/kenkou/demo/';

  static DemoImage _of(
    String name, {
    bool flipped = false,
    bool alternates = false,
    DemoArrow arrow = DemoArrow.none,
  }) =>
      DemoImage('$_dir$name.png',
          flipped: flipped, alternates: alternates, arrow: arrow);
}

DemoImage? demoImageFor({
  required String stepId,
  MouthShape? shape,
  int cue = 0,
  FaceMarker marker = FaceMarker.none,
}) {
  final first = cue == 0;
  return switch (stepId) {
    'lips_u_i' => switch (shape) {
        MouthShape.u => DemoImage._of('01_lips_u'),
        MouthShape.i => DemoImage._of('02_lips_i'),
        _ => null,
      },
    'cheek_puff_suck' =>
      DemoImage._of(first ? '03_cheek_puff' : '04_cheek_suck'),
    'tongue_press_left' => DemoImage._of('05_tongue_press'),
    'tongue_press_right' => DemoImage._of('05_tongue_press', flipped: true),
    'saliva_parotid' =>
      DemoImage._of('06_parotid', arrow: DemoArrow.parotid),
    'saliva_submandibular' => DemoImage._of('07_submandibular'),
    'saliva_sublingual' => DemoImage._of('08_sublingual'),
    'tongue_down' => DemoImage._of('18_tongue_down'),
    'tongue_up' => DemoImage._of('19_tongue_up'),
    'tongue_sides' => DemoImage._of('20_tongue_side', alternates: true),
    'tongue_circle' => DemoImage._of(
        '21_tongue_circle',
        arrow: marker == FaceMarker.tongueCircleCounterclockwise
            ? DemoArrow.circleCounterclockwise
            : DemoArrow.circleClockwise,
      ),
    _ => null,
  };
}

DemoImage? demoImageOf(KenkouSession session) {
  final step = session.step;
  return demoImageFor(
    stepId: step.id,
    shape: session.targetShape,
    cue: step.cues.isEmpty ? 0 : session.subIndex % step.cues.length,
    marker: session.currentMarker,
  );
}
