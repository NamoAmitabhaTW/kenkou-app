import 'package:flutter/material.dart';

import '../adaptive_layout.dart';
import '../app_theme.dart';
import '../app_type.dart';

enum AppButtonTone {
  primary,

  secondary,

  tonal,
}

enum AppButtonSize {
  big(74),
  normal(66),
  mid(60),
  small(54);

  const AppButtonSize(this.height);

  final double height;
}

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.tone = AppButtonTone.primary,
    this.size = AppButtonSize.normal,
    this.trailing,
    this.fontSize,
    this.iconBuilder,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  final Widget Function(double size, Color color)? iconBuilder;
  final AppButtonTone tone;
  final AppButtonSize size;

  final String? trailing;

  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final type = AppType.of(context);
    final enabled = onPressed != null;
    final (Color background, Color foreground, BorderSide side) = switch (tone) {
      AppButtonTone.primary => (kBrandGreen, Colors.white, BorderSide.none),
      AppButtonTone.secondary =>
        (kSurface, kInk, const BorderSide(color: kBorderStrong, width: 2)),
      AppButtonTone.tonal => (kBrandGreenSoft, kBrandGreen, BorderSide.none),
    };
    final height = size.height * scale;
    final radius = BorderRadius.circular(22 * scale);
    final textStyle = type.button.copyWith(
        fontSize: fontSize ??
            (size == AppButtonSize.small ? type.button.fontSize! - 3 : null));
    final content = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (iconBuilder != null) ...[
            iconBuilder!(30 * scale, foreground),
            SizedBox(width: 10 * scale),
          ] else if (icon != null) ...[
            Icon(icon, size: 30 * scale, color: foreground),
            SizedBox(width: 10 * scale),
          ],
          Text(label, style: textStyle.copyWith(color: foreground)),
          if (trailing != null) ...[
            SizedBox(width: 6 * scale),
            Text(trailing!,
                style: type.caption.copyWith(
                    color: foreground.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w800)),
          ],
        ],
      ),
    );
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: tone == AppButtonTone.primary && enabled
              ? [
                  BoxShadow(color: kBrandGreenDeep, offset: Offset(0, 4 * scale)),
                  BoxShadow(
                      color: kBrandGreen.withValues(alpha: 0.22),
                      blurRadius: 20 * scale,
                      offset: Offset(0, 10 * scale)),
                ]
              : null,
        ),
        child: Material(
          color: background,
          shape: RoundedRectangleBorder(borderRadius: radius, side: side),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              height: height,
              width: double.infinity,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 18 * scale),
                child: Center(child: content),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  }) : primary = false;

  const PillButton.primary({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  }) : primary = true;

  const PillButton.close({super.key, required this.onPressed, this.label = '結束'})
      : icon = Icons.close,
        primary = false;

  const PillButton.back({super.key, required this.onPressed, this.label = '返回'})
      : icon = Icons.arrow_back_ios_new,
        primary = false;

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final icon = this.icon;
    final background = !primary
        ? kSurface
        : onPressed == null
            ? kSurfaceMuted
            : kBrandGreen;
    final foreground = !primary
        ? kInk
        : onPressed == null
            ? kInkMuted
            : Colors.white;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: background,
        shape: const StadiumBorder(),
        shadows: kSoftShadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: 52 * scale, minWidth: 52 * scale),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  (icon == null ? 20 : 14) * scale, 6 * scale, 20 * scale, 6 * scale),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 24 * scale, color: foreground),
                    SizedBox(width: 6 * scale),
                  ],
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800, color: foreground)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
