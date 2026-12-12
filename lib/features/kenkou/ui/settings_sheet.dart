import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../core/ui/number_setting_row.dart';
import '../domain/settings.dart';
import '../data/settings_store.dart';

Future<void> showKenkouSettingsSheet(
  BuildContext context, {
  required KenkouSettings settings,
  required KenkouSettingsStore store,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _SettingsSheet(settings: settings, store: store),
  );
}

class _SettingsSheet extends StatefulWidget {
  const _SettingsSheet({required this.settings, required this.store});

  final KenkouSettings settings;
  final KenkouSettingsStore store;

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late KenkouSettings _settings = widget.settings;

  void _update(KenkouSettings next) {
    setState(() => _settings = next);
    widget.store.save(next);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final settings = _settings;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                  child: Text(
                    '健口操設定',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: scheme.outline,
                    ),
                  ),
                ),
                _heading(context, '次數與時間'),
                NumberSettingRow(
                  icon: Icons.repeat,
                  label: '口唇、臉頰體操:',
                  unit: '組',
                  value: settings.faceReps,
                  min: kMinFaceReps,
                  max: kMaxFaceReps,
                  onChanged: (value) => _update(settings.copyWith(faceReps: value)),
                ),
                _SliderRow(
                  icon: Icons.hourglass_bottom,
                  label: '嘴型要維持',
                  valueLabel: '${(settings.holdMillis / 1000).toStringAsFixed(1)} 秒',
                  value: settings.holdMillis / 1000,
                  min: 0.5,
                  max: 5,
                  divisions: 9,
                  onChanged: (value) =>
                      _update(settings.copyWith(holdMillis: (value * 1000).round())),
                ),
                NumberSettingRow(
                  icon: Icons.record_voice_over_outlined,
                  label: '發音體操 每個音:',
                  unit: '次',
                  value: settings.patakaReps,
                  min: kMinPatakaReps,
                  max: kMaxPatakaReps,
                  onChanged: (value) => _update(settings.copyWith(patakaReps: value)),
                ),
                _heading(context, '暖身動作'),
                SwitchListTile(
                  secondary: const Icon(Icons.accessibility_new, size: 28),
                  title: const Text('顯示骨架線', style: TextStyle(fontSize: 19)),
                  value: settings.showSkeleton,
                  onChanged: (value) => _update(settings.copyWith(showSkeleton: value)),
                ),
                const SizedBox(height: kSheetBottomGap),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _heading(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.icon,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 16, 0),
      child: Row(
        children: [
          Icon(icon),
          const SizedBox(width: 16),
          Text(label, style: const TextStyle(fontSize: 17)),
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              valueLabel,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
