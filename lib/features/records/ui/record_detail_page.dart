import 'package:flutter/material.dart';

import '../../../core/history/activity_details.dart';
import '../../../core/history/activity_record.dart';
import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/app_type.dart';
import '../../../core/ui/kit/common_widgets.dart';
import '../../../core/ui/kit/buttons.dart';
import '../../../core/ui/kit/stage_chips.dart';
import '../data/records_repository.dart';
import '../domain/record_text.dart';
import 'record_widgets.dart';

class RecordDetailPage extends StatelessWidget {
  const RecordDetailPage({
    super.key,
    required this.entry,
    required this.today,
  });

  final RecordEntry entry;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Scaffold(
      backgroundColor: kPageBackground,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final padding = centeredListPadding(box.maxWidth, maxWidth: 820, padding: 20 * scale);
            return ListView(
              padding: padding.copyWith(bottom: 32 * scale),
              children: [
                Row(children: [PillButton.back(onPressed: () => Navigator.maybePop(context))]),
                SizedBox(height: 16 * scale),
                _info(context, scale),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _info(BuildContext context, double scale) {
    final type = AppType.of(context);
    final record = entry.record;
    final style = activityStyle(record.type);
    final highlight = RecordText.highlight(record);
    final stages = record.type == ActivityType.kenkou
        ? ActivityDetails.stagesOf(record.details)
        : const <StageResult>[];
    final notes = RecordText.notes(record);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleIcon(
              style.icon,
              size: 56 * scale,
              background: style.background,
              color: style.color,
            ),
            SizedBox(width: 14 * scale),
            Expanded(child: Text(RecordText.title(record), style: type.title)),
          ],
        ),
        SizedBox(height: 6 * scale),
        Text(
          [
            '${RecordText.date(record.day, today)} ${RecordText.time(record)}',
            '做了 ${RecordText.length(record.duration)}',
          ].join('　'),
          style: type.caption.copyWith(color: kInkSoft, fontSize: 18),
        ),
        if (highlight != null) ...[
          SizedBox(height: 14 * scale),
          Text.rich(
            TextSpan(
              children: [
                if (highlight.lead.isNotEmpty) TextSpan(text: '${highlight.lead} '),
                TextSpan(
                  text: highlight.value,
                  style: TextStyle(
                    fontSize: 56 * scale,
                    fontWeight: FontWeight.w900,
                    color: kBrandGreen,
                    height: 1.1,
                  ),
                ),
                TextSpan(text: ' ${highlight.tail}'),
              ],
            ),
            style: type.subheading,
          ),
        ],
        if (stages.any((stage) => stage.done > 0)) ...[
          SizedBox(height: 14 * scale),
          StageChips(stages: stages),
        ],
        if (notes.isNotEmpty) ...[
          SizedBox(height: 12 * scale),
          Wrap(
            spacing: 8 * scale,
            runSpacing: 8 * scale,
            children: [for (final note in notes) InfoChip(note, tone: ChipTone.neutral)],
          ),
        ],
      ],
    );
  }
}
