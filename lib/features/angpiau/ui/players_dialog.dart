import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/app_type.dart';
import '../../../core/ui/kit/buttons.dart';
import '../../../core/ui/stepper_setting_row.dart';
import '../domain/angpiau_game.dart';

Future<List<String>?> showPlayersDialog(BuildContext context, {List<String>? initial}) =>
    showDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PlayersDialog(initial: initial),
    );

class _PlayersDialog extends StatefulWidget {
  const _PlayersDialog({this.initial});

  final List<String>? initial;

  @override
  State<_PlayersDialog> createState() => _PlayersDialogState();
}

class _PlayersDialogState extends State<_PlayersDialog> {
  late final _fields = [
    for (var i = 0; i < kMaxPlayers; i++)
      TextEditingController(text: (widget.initial ?? const []).elementAtOrNull(i) ?? ''),
  ];
  late int _count = (widget.initial?.length ?? kMinPlayers).clamp(kMinPlayers, kMaxPlayers);

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  void _start() =>
      Navigator.pop(context, [for (var i = 0; i < _count; i++) _fields[i].text.trim()]);

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final type = AppType.of(context);
    return Dialog(
      backgroundColor: kPageBackground,
      insetPadding: EdgeInsets.symmetric(horizontal: 16 * scale, vertical: 24 * scale),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26 * scale)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560 * scale),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20 * scale, 22 * scale, 20 * scale, 18 * scale),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('尪仔標', style: type.title, textAlign: TextAlign.center),
              SizedBox(height: 12 * scale),
              StepperSettingRow(
                icon: Icons.groups_outlined,
                label: '幾個人玩',
                unit: '人',
                value: _count,
                min: kMinPlayers,
                max: kMaxPlayers,
                onChanged: (value) => setState(() => _count = value.toInt()),
              ),
              SizedBox(height: 8 * scale),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (var i = 0; i < _count; i++)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 5 * scale),
                          child: _row(i + 1, _fields[i], scale, type),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 14 * scale),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: '取消',
                      icon: Icons.close,
                      tone: AppButtonTone.secondary,
                      size: AppButtonSize.mid,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  SizedBox(width: 12 * scale),
                  Expanded(
                    child: AppButton(
                      label: '開始',
                      icon: Icons.play_arrow_rounded,
                      size: AppButtonSize.mid,
                      onPressed: _start,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(int number, TextEditingController field, double scale, AppType type) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14 * scale),
      borderSide: const BorderSide(color: kBorderStrong, width: 1.5),
    );
    return Row(
      children: [
        TokenImage(number: number, size: 58 * scale),
        SizedBox(width: 10 * scale),
        SizedBox(
          width: 52 * scale,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('$number號', style: type.subheading),
          ),
        ),
        SizedBox(width: 6 * scale),
        Expanded(
          child: TextField(
            controller: field,
            maxLength: 8,
            textInputAction: number < _count ? TextInputAction.next : TextInputAction.done,
            style: TextStyle(fontSize: type.tablet ? 24 : 21, fontWeight: FontWeight.w700, color: kInk),
            decoration: InputDecoration(
              hintText: '暱稱（可以不填）',
              hintStyle: TextStyle(fontSize: type.tablet ? 20 : 17, color: kInkMuted),
              counterText: '',
              filled: true,
              fillColor: kSurface,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 14 * scale),
              border: border,
              enabledBorder: border,
              focusedBorder: border.copyWith(
                borderSide: const BorderSide(color: kBrandGreen, width: 2.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class TokenImage extends StatelessWidget {
  const TokenImage({super.key, required this.number, required this.size});

  final int number;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$number號 ${kTokenNames[number - 1]}',
    image: true,
    child: Image.asset(
      tokenAsset(number),
      width: size,
      height: size,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      cacheWidth: 320,
    ),
  );
}
