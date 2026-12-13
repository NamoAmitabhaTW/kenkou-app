import 'package:flutter/material.dart';

import '../../history/week_summary.dart';
import '../adaptive_layout.dart';
import '../app_theme.dart';

class WeekStrip extends StatelessWidget {
  const WeekStrip({super.key, required this.week, required this.today});

  final WeekSummary week;

  final DateTime today;

  static const _names = ['一', '二', '三', '四', '五', '六', '日'];

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return LayoutBuilder(builder: (context, box) {
      final size = (box.maxWidth / 7 - 8 * scale).clamp(28.0, 48.0 * scale);
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final (i, day) in week.days.indexed)
            Semantics(
              label: '星期${_names[i]}${week.isActive(day) ? '，有動' : ''}',
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _circle(day, size, scale),
                  SizedBox(height: 4 * scale),
                  Text(_names[i],
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: day == today ? kRust : kInkMuted)),
                ],
              ),
            ),
        ],
      );
    });
  }

  Widget _circle(DateTime day, double size, double scale) {
    if (week.isActive(day)) {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: kBrandGreen, shape: BoxShape.circle),
        child: Icon(Icons.check, color: Colors.white, size: size * 0.55),
      );
    }
    if (day == today) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: kSurface,
          shape: BoxShape.circle,
          border: Border.all(color: kPersimmon, width: 3.5 * scale),
        ),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: EdgeInsets.all(4 * scale),
            child: const Text('今天',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: kRust)),
          ),
        ),
      );
    }
    final future = day.isAfter(today);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: future ? kSurface : kSurfaceMuted,
        shape: BoxShape.circle,
        border: future ? Border.all(color: kBorder, width: 2 * scale) : null,
      ),
    );
  }
}
