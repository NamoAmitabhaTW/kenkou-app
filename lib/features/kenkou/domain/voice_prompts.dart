import '../../../core/voice/syllable.dart';
import 'exercise_program.dart';
import 'mouth_shape.dart';

abstract final class VoicePrompts {
  static const calibrate = 'k01';

  static const stepDone = 'k35';

  static const skipped = 'k36';

  static const finished = 'k37';

  static const pause = 'k38';

  static const resume = 'k39';

  static const stageDoneClips = ['k40', 'k41', 'k42'];

  static String? stageDone(KenkouStage stage) =>
      stage.index < stageDoneClips.length ? stageDoneClips[stage.index] : null;

  static List<String> resumeAt(ExerciseStep step, {required int subIndex}) {
    final List<String> segment;
    final syllable = step.syllable;
    if (syllable != null) {
      segment = [_sayClip[syllable]!];
    } else if (subIndex == 0) {
      segment = enter(step);
    } else {
      final clip = switch (step.mode) {
        StepMode.face => shapeClip(step.shapes[subIndex % step.shapes.length]),
        _ => cueClip(step, subIndex),
      };
      segment = clip == null ? enter(step) : [clip];
    }
    return [resume, ...segment];
  }

  static List<String> enter(ExerciseStep step) {
    final syllable = step.syllable;
    if (syllable != null) {
      final say = _sayClip[syllable]!;
      if (syllable == Syllable.pa) {
        return [step.id.endsWith('_1') ? 'k10' : 'k15', say];
      }
      return [say];
    }
    return switch (step.id) {
      'lips_u_i' => const ['k02'],
      'cheek_puff_suck' => const ['k05', 'k06'],
      'tongue_press_left' => const ['k08'],
      'tongue_press_right' => const ['k09'],
      'saliva_parotid' => const ['k16'],
      'saliva_submandibular' => const ['k17'],
      'saliva_sublingual' => const ['k18'],
      'tongue_down' => const ['k30'],
      'tongue_up' => const ['k31'],
      'tongue_sides' => const ['k32'],
      'tongue_circle' => const ['k33'],
      _ => const [],
    };
  }

  static String? shapeClip(MouthShape shape) => switch (shape) {
        MouthShape.u => 'k03',
        MouthShape.i => 'k04',
        _ => null,
      };

  static String? cueClip(ExerciseStep step, int subIndex) {
    final clips = _cueClips[step.id];
    if (clips == null) return null;
    return clips[subIndex % clips.length];
  }

  static const _sayClip = {
    Syllable.pa: 'k11',
    Syllable.ta: 'k12',
    Syllable.ka: 'k13',
    Syllable.ra: 'k14',
  };

  static const _cueClips = {
    'cheek_puff_suck': ['k06', 'k07'],
    'tongue_circle': ['k33', 'k34'],
  };

  static List<String> get all => [
        for (var i = 1; i <= 42; i++)
          if (i < 19 || i > 29) 'k${i.toString().padLeft(2, '0')}',
      ];
}
