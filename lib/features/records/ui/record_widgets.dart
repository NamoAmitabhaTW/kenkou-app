import 'package:flutter/material.dart';

import '../../../core/history/activity_record.dart';
import '../../../core/history/week_summary.dart';
import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/app_type.dart';
import '../../../core/ui/kit/common_widgets.dart';
import '../../../core/ui/kit/week_strip.dart';
import '../../../core/ui/pingan_image.dart';
import '../data/records_repository.dart';
import '../domain/record_text.dart';

({IconData icon, Color background, Color color}) activityStyle(ActivityType type) => switch (type) {
  ActivityType.kenkou => (
    icon: Icons.face_retouching_natural,
    background: kBrandGreenSoft,
    color: kBrandGreen,
  ),
  ActivityType.warmup => (icon: Icons.accessibility_new, background: kApricot, color: kRust),
  ActivityType.rhythm => (icon: Icons.music_note, background: kApricot, color: kRust),
  ActivityType.quiz => (icon: Icons.quiz_outlined, background: kBrandGreenSoft, color: kBrandGreen),
  ActivityType.pacman => (
    icon: Icons.videogame_asset_outlined,
    background: const Color(0xFFEEF3FC),
    color: const Color(0xFF2F55C4),
  ),
  ActivityType.tetris => (
    icon: Icons.grid_view_rounded,
    background: const Color(0xFFF7F1FB),
    color: const Color(0xFF7A3FA8),
  ),
  ActivityType.angpiau => (icon: Icons.adjust, background: kApricot, color: kRust),
  ActivityType.aiDraw => (icon: Icons.brush_outlined, background: kApricot, color: kRust),
  ActivityType.aiMemory => (
    icon: Icons.photo_outlined,
    background: kBrandGreenSoft,
    color: kBrandGreen,
  ),
  ActivityType.aiTreasure => (icon: Icons.inventory_2_outlined, background: kRose, color: kRoseInk),
};

class RecordsSegments extends StatelessWidget {
  const RecordsSegments({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Container(
      padding: EdgeInsets.all(5 * scale),
      decoration: BoxDecoration(color: kSurfaceMuted, borderRadius: BorderRadius.circular(26 * scale)),
      child: Row(
        children: [
          for (final (i, label) in labels.indexed)
            Expanded(
              child: Semantics(
                container: true,
                button: true,
                selected: i == selected,
                excludeSemantics: true,
                label: label,
                onTap: () => onSelect(i),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    constraints: BoxConstraints(minHeight: 52 * scale),
                    alignment: Alignment.center,
                    padding: EdgeInsets.symmetric(horizontal: 4 * scale, vertical: 6 * scale),
                    decoration: BoxDecoration(
                      color: i == selected ? kSurface : Colors.transparent,
                      borderRadius: BorderRadius.circular(21 * scale),
                      boxShadow: i == selected ? kSoftShadow : null,
                    ),
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: i == selected ? kBrandGreen : kInkSoft,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class WeekCard extends StatelessWidget {
  const WeekCard({super.key, required this.week, required this.today});

  final WeekSummary week;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final type = AppType.of(context);
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PinganFace(size: 60 * scale, look: PinganLook.wave),
              SizedBox(width: 14 * scale),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(RecordText.weekMessage(week.activeDayCount), style: type.subheading),
                    const SizedBox(height: 2),
                    Text(RecordText.weekRange(week), style: type.caption),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 16 * scale),
          WeekStrip(week: week, today: today),
          if (week.counts.isNotEmpty) ...[
            SizedBox(height: 14 * scale),
            Wrap(
              spacing: 8 * scale,
              runSpacing: 8 * scale,
              children: [
                for (final MapEntry(key: category, value: count) in week.counts.entries)
                  InfoChip('${category.label} $count 次', tone: ChipTone.neutral),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class RecordRow extends StatelessWidget {
  const RecordRow({super.key, required this.entry, required this.onTap});

  final RecordEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final record = entry.record;
    final style = activityStyle(record.type);
    final summary = RecordText.summary(record);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 72 * scale),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16 * scale, vertical: 12 * scale),
          child: Row(
            children: [
              CircleIcon(
                style.icon,
                size: 48 * scale,
                background: style.background,
                color: style.color,
              ),
              SizedBox(width: 14 * scale),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: RecordText.title(record)),
                          TextSpan(
                            text: '  ${RecordText.time(record)}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: kInkMuted,
                            ),
                          ),
                        ],
                      ),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: kInk,
                      ),
                    ),
                    if (summary.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        summary,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: kInkSoft,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DayGroup extends StatelessWidget {
  const DayGroup({super.key, required this.title, required this.entries, required this.onOpen});

  final String title;

  final List<RecordEntry> entries;
  final ValueChanged<RecordEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Padding(
      padding: EdgeInsets.only(top: 18 * scale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.only(left: 4 * scale, bottom: 8 * scale),
            child: Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: kInkSoft),
            ),
          ),
          _WhiteList(
            children: [
              for (final entry in entries) RecordRow(entry: entry, onTap: () => onOpen(entry)),
            ],
          ),
        ],
      ),
    );
  }
}

class _WhiteList extends StatelessWidget {
  const _WhiteList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return DecoratedBox(
      decoration: panelDecoration(radius: 22 * scale),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(22 * scale),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) const Divider(height: 2, thickness: 2, color: kSurfaceMuted),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

List<({DateTime day, List<RecordEntry> entries})> groupEntriesByDay(List<RecordEntry> entries) {
  final byId = {for (final entry in entries) entry.record.id: entry};
  return [
    for (final group in groupByDay(entries.map((entry) => entry.record)))
      (day: group.day, entries: [for (final record in group.records) byId[record.id]!]),
  ];
}

class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.activeDays,
    required this.today,
    required this.selected,
    required this.onSelect,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;

  final Set<int> activeDays;
  final DateTime today;
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;

  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  static const _names = ['一', '二', '三', '四', '五', '六', '日'];

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final type = AppType.of(context);
    final first = DateTime.utc(month.year, month.month);
    final days = DateTime.utc(month.year, month.month + 1, 0).day;
    final leading = first.weekday - DateTime.monday;
    final cells = <DateTime?>[
      for (var i = 0; i < leading; i++) null,
      for (var dayOfMonth = 1; dayOfMonth <= days; dayOfMonth++) DateTime.utc(month.year, month.month, dayOfMonth),
    ];
    return SoftCard(
      child: Column(
        children: [
          Row(
            children: [
              _MonthArrow(icon: Icons.chevron_left, label: '上一個月', onPressed: onPrevious),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      RecordText.monthTitle(month),
                      textAlign: TextAlign.center,
                      style: type.heading,
                    ),
                    Text(
                      RecordText.monthMessage(activeDays.length),
                      textAlign: TextAlign.center,
                      style: type.caption.copyWith(color: kInkSoft),
                    ),
                  ],
                ),
              ),
              _MonthArrow(icon: Icons.chevron_right, label: '下一個月', onPressed: onNext),
            ],
          ),
          SizedBox(height: 14 * scale),
          LayoutBuilder(
            builder: (context, box) {
              final size = (box.maxWidth / 7 - 6 * scale).clamp(30.0, 56.0 * scale);
              return Column(
                children: [
                  Row(
                    children: [
                      for (final name in _names)
                        Expanded(
                          child: ExcludeSemantics(
                            child: Text(
                              name,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: kInkMuted,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: 8 * scale),
                  for (var row = 0; row * 7 < cells.length; row++)
                    Padding(
                      padding: EdgeInsets.only(bottom: 6 * scale),
                      child: Row(
                        children: [
                          for (var col = 0; col < 7; col++)
                            Expanded(
                              child: Center(
                                child: _cell(
                                  row * 7 + col < cells.length ? cells[row * 7 + col] : null,
                                  size,
                                  scale,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _cell(DateTime? day, double size, double scale) {
    if (day == null) return SizedBox(width: size, height: size);
    final active = activeDays.contains(day.day);
    final isToday = day == today;
    final isSelected = day == selected;
    final future = day.isAfter(today);
    return Semantics(
      container: true,
      button: !future,
      selected: isSelected,
      label: '${day.month} 月 ${day.day} 日${active ? '，有動' : ''}${isToday ? '，今天' : ''}',
      excludeSemantics: true,
      onTap: future ? null : () => onSelect(day),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: future ? null : () => onSelect(day),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: active ? kBrandGreen : Colors.transparent,
            shape: BoxShape.circle,
            border: isSelected
                ? Border.all(color: kPersimmon, width: 4 * scale)
                : (isToday ? Border.all(color: kPersimmon, width: 2.5 * scale) : null),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: active ? Colors.white : (future ? kBorderStrong : kInk),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthArrow extends StatelessWidget {
  const _MonthArrow({required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: Material(
        color: onPressed == null ? Colors.transparent : kSurfaceMuted,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 52 * scale,
            height: 52 * scale,
            child: Icon(icon, size: 30 * scale, color: onPressed == null ? kBorder : kInk),
          ),
        ),
      ),
    );
  }
}
