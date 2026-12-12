import 'package:flutter/material.dart';

class StepperSettingRow extends StatelessWidget {
  const StepperSettingRow({
    super.key,
    required this.icon,
    required this.label,
    required this.unit,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final String unit;
  final num value;
  final num min;
  final num max;

  final num step;
  final ValueChanged<num> onChanged;
  final bool enabled;

  static const _oneLineWidth = 480.0;

  static String _format(num value) => value == value.roundToDouble() ? '${value.round()}' : '$value';

  @override
  Widget build(BuildContext context) {
    final tint = enabled ? null : Theme.of(context).colorScheme.outline;

    Widget button(IconData glyph, String tooltip, num next) => IconButton.outlined(
          onPressed: enabled && next >= min && next <= max
              ? () => onChanged(next)
              : null,
          tooltip: tooltip,
          iconSize: 28,
          constraints: const BoxConstraints.tightFor(width: 52, height: 52),
          icon: Icon(glyph),
        );

    final stepper = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(Icons.remove, '減少', value - step),
        const SizedBox(width: 12),
        SizedBox(
          width: 120,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${_format(value)} $unit',
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: tint),
            ),
          ),
        ),
        const SizedBox(width: 12),
        button(Icons.add, '增加', value + step),
      ],
    );

    final title = Row(
      children: [
        Icon(icon, size: 30, color: tint),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
                fontSize: 21, fontWeight: FontWeight.w700, color: tint),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= _oneLineWidth
            ? Row(children: [Expanded(child: title), stepper])
            : Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [title, const SizedBox(height: 8), stepper],
              ),
      ),
    );
  }
}
