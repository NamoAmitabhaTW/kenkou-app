import 'package:flutter/material.dart';

import '../../history/activity_details.dart';
import '../adaptive_layout.dart';
import 'common_widgets.dart';

class StageChips extends StatelessWidget {
  const StageChips({super.key, required this.stages, this.alignment = WrapAlignment.start});

  final List<StageResult> stages;
  final WrapAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Wrap(
      alignment: alignment,
      spacing: 8 * scale,
      runSpacing: 8 * scale,
      children: [
        for (final stage in stages)
          if (stage.complete)
            InfoChip(stage.name, icon: Icons.check)
          else if (stage.done > 0)
            InfoChip('${stage.name} ${stage.done} / ${stage.total}', tone: ChipTone.neutral),
      ],
    );
  }
}
