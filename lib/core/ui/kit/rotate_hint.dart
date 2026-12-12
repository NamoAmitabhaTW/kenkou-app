import 'package:flutter/material.dart';

import '../adaptive_layout.dart';
import '../app_theme.dart';
import '../app_type.dart';
import 'buttons.dart';

bool wantsLandscape(Size size) => size.shortestSide >= kTabletMinShortSide && size.width <= size.height;

class RotateHintLine extends StatelessWidget {
  const RotateHintLine({super.key});

  static const text = '把平板轉成橫的，場地更大';

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 10 * scale),
      decoration: BoxDecoration(
        color: kCautionSoft,
        borderRadius: BorderRadius.circular(16 * scale),
        border: Border.all(color: kCautionAmber, width: 1.5),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.screen_rotation_rounded, size: 30 * scale, color: kCautionInk),
            SizedBox(width: 10 * scale),
            Text(
              text,
              softWrap: false,
              style: AppType.of(context).subheading.copyWith(color: kInk, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }
}

class RotateHint extends StatefulWidget {
  const RotateHint({super.key, required this.onClosed});

  final VoidCallback onClosed;

  @override
  State<RotateHint> createState() => _RotateHintState();
}

class _RotateHintState extends State<RotateHint> {
  bool? _open;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final want = wantsLandscape(MediaQuery.sizeOf(context));
    if (_open == null) {
      _open = want;
      if (!want) widget.onClosed();
    } else if (_open! && !want) {
      _close();
    }
  }

  void _close() {
    _open = false;
    widget.onClosed();
  }

  @override
  Widget build(BuildContext context) {
    if (_open != true) return const SizedBox.shrink();
    final scale = ScreenLayout.of(context).scale;
    return Positioned.fill(
      child: ColoredBox(
        color: kPageBackground.withValues(alpha: 0.95),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(16 * scale),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 520 * scale),
              child: Container(
                padding: EdgeInsets.fromLTRB(22 * scale, 26 * scale, 22 * scale, 18 * scale),
                decoration: panelDecoration(radius: 26 * scale),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.screen_rotation_rounded, size: 72 * scale, color: kBrandGreen),
                    SizedBox(height: 14 * scale),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(RotateHintLine.text, softWrap: false, style: AppType.of(context).title),
                    ),
                    SizedBox(height: 20 * scale),
                    AppButton(
                      label: '知道了',
                      icon: Icons.check,
                      size: AppButtonSize.big,
                      onPressed: () => setState(_close),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
