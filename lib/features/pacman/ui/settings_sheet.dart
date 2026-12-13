import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../core/ui/number_setting_row.dart';
import '../../../core/ui/stepper_setting_row.dart';
import '../../../core/game_settings.dart';
import '../data/settings_store.dart';

Future<void> showRhythmSettingsSheet(
  BuildContext context, {
  required GameSettings settings,
  required GameSettingsStore store,
}) =>
    _show(context, settings, store, '跟著音樂動一動設定', (current, update) => [
          SwitchListTile(
            secondary: const Icon(Icons.accessibility_new, size: 28),
            title: const Text('顯示骨架線', style: TextStyle(fontSize: 19)),
            value: current.showSkeleton,
            onChanged: (value) => update(current.copyWith(showSkeleton: value)),
          ),
        ]);

Future<void> showPacmanSettingsSheet(
  BuildContext context, {
  required GameSettings settings,
  required GameSettingsStore store,
}) =>
    _show(context, settings, store, '小精靈吃金幣設定', (current, update) => [
          NumberSettingRow(
            icon: Icons.timer_outlined,
            label: '小精靈時限:',
            unit: '秒',
            value: current.gameSeconds,
            min: kMinGameSeconds,
            max: kMaxGameSeconds,
            onChanged: (value) => update(current.copyWith(gameSeconds: value)),
          ),
          NumberSettingRow(
            icon: Icons.directions_walk,
            label: '念一次走:',
            unit: '格',
            value: current.cellsPerCommand,
            min: kMinCellsPerCommand,
            max: kMaxCellsPerCommand,
            onChanged: (value) => update(current.copyWith(cellsPerCommand: value)),
          ),
          StepperSettingRow(
            icon: Icons.pets,
            label: '小怪獸數量:',
            unit: '隻',
            value: current.monsterCount,
            min: kMinMonsterCount,
            max: kMaxMonsterCount,
            onChanged: (value) => update(current.copyWith(monsterCount: value.toInt())),
          ),
          StepperSettingRow(
            icon: Icons.speed,
            label: '小怪獸速度(小精靈的幾倍):',
            unit: '倍',
            value: current.monsterSpeed,
            min: kMinMonsterSpeed,
            max: kMaxMonsterSpeed,
            step: kMonsterSpeedStep,
            enabled: current.monsterCount > 0,
            onChanged: (value) => update(current.copyWith(monsterSpeed: value.toDouble())),
          ),
        ]);

Future<void> showTetrisSettingsSheet(
  BuildContext context, {
  required GameSettings settings,
  required GameSettingsStore store,
}) =>
    _show(context, settings, store, '俄羅斯方塊設定', (current, update) => [
          StepperSettingRow(
            icon: Icons.view_agenda_outlined,
            label: '方塊多久掉一格:',
            unit: '秒',
            value: current.tetrisFallSeconds,
            min: kMinTetrisFallSeconds,
            max: kMaxTetrisFallSeconds,
            step: kTetrisFallSecondsStep,
            onChanged: (value) => update(current.copyWith(tetrisFallSeconds: value.toDouble())),
          ),
          StepperSettingRow(
            icon: Icons.hourglass_bottom,
            label: '俄羅斯方塊一場:',
            unit: '分鐘',
            value: current.tetrisMinutes,
            min: kMinTetrisMinutes,
            max: kMaxTetrisMinutes,
            enabled: !current.tetrisUnlimited,
            onChanged: (value) => update(current.copyWith(tetrisMinutes: value.toInt())),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.all_inclusive, size: 28),
            title: const Text('俄羅斯方塊不限時', style: TextStyle(fontSize: 19)),
            value: current.tetrisUnlimited,
            onChanged: (value) => update(current.copyWith(tetrisUnlimited: value)),
          ),
        ]);

typedef _RowsBuilder = List<Widget> Function(
    GameSettings settings, ValueChanged<GameSettings> update);

Future<void> _show(BuildContext context, GameSettings settings,
    GameSettingsStore store, String title, _RowsBuilder rows) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _SettingsSheet(
        settings: settings, store: store, title: title, rows: rows),
  );
}

class _SettingsSheet extends StatefulWidget {
  const _SettingsSheet({
    required this.settings,
    required this.store,
    required this.title,
    required this.rows,
  });

  final GameSettings settings;
  final GameSettingsStore store;
  final String title;
  final _RowsBuilder rows;

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late GameSettings _settings = widget.settings;

  void _update(GameSettings next) {
    setState(() => _settings = next);
    widget.store.save(next);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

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
                    widget.title,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: scheme.outline,
                    ),
                  ),
                ),
                ...widget.rows(_settings, _update),
                const SizedBox(height: kSheetBottomGap),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
