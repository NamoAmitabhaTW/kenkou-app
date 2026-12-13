import 'package:flutter/material.dart';

import '../domain/exercise_program.dart';

IconData stageIcon(KenkouStage stage) => switch (stage) {
  KenkouStage.lipsCheeks => Icons.face_retouching_natural,
  KenkouStage.voice => Icons.volume_up_rounded,
  KenkouStage.massage => Icons.touch_app_outlined,
  KenkouStage.tongue => Icons.sentiment_very_satisfied_outlined,
};
