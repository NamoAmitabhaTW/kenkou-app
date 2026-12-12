import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../adaptive_layout.dart';
import '../app_theme.dart';
import '../app_type.dart';
import '../phrase_text.dart';
import 'voice_cross.dart';

class ScorePill extends StatelessWidget {
  const ScorePill({
    super.key,
    required this.value,
    this.prefix,
    this.suffix,
    this.icon,
    this.iconColor = kInkSoft,
    this.valueColor = kInk,
    this.unitColor = kInkSoft,
  });

  final String value;

  final String? prefix;

  final String? suffix;
  final IconData? icon;
  final Color iconColor;
  final Color valueColor;
  final Color unitColor;

  @override
  Widget build(BuildContext context) {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    final unit = TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w800,
      color: unitColor,
      height: 1.2,
    );
    return Container(
      height: (layout.isTablet ? 60 : 50) * scale,
      padding: EdgeInsets.symmetric(horizontal: 18 * scale),
      alignment: Alignment.centerLeft,
      decoration: const ShapeDecoration(
        color: kSurface,
        shape: StadiumBorder(),
        shadows: kSoftShadow,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 26 * scale, color: iconColor),
              SizedBox(width: 8 * scale),
            ],
            if (prefix != null) ...[
              Text(prefix!, softWrap: false, style: unit),
              SizedBox(width: 6 * scale),
            ],
            Text(
              value,
              softWrap: false,
              style: TextStyle(
                fontSize: layout.isTablet ? 34 : 26,
                fontWeight: FontWeight.w900,
                color: valueColor,
                height: 1.1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (suffix != null) ...[
              SizedBox(width: 4 * scale),
              Text(suffix!, softWrap: false, style: unit),
            ],
          ],
        ),
      ),
    );
  }
}

class GameStage extends StatelessWidget {
  const GameStage({
    super.key,
    required this.board,
    required this.boardAspect,
    required this.end,
    required this.stats,
    required this.cross,
    this.trailing,
    this.caption,
    this.footer,
    this.statsStacked = true,
  });

  final Widget board;

  final double boardAspect;

  final Widget end;

  final List<Widget> stats;

  final Widget cross;

  final Widget? trailing;

  final String? caption;

  final Widget? footer;

  final bool statsStacked;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => CrossLayout(
        landscape: box.maxWidth > box.maxHeight,
        short: box.maxWidth <= box.maxHeight &&
            ScreenLayout.of(context).isTablet &&
            boardAspect < 0.75,
        child: _build(context, box.maxWidth > box.maxHeight),
      ),
    );
  }

  Widget _build(BuildContext context, bool landscape) {
    final scale = ScreenLayout.of(context).scale;
    final tablet = ScreenLayout.of(context).isTablet;

    Widget framed(double width) => Container(
      width: width,
      height: width / boardAspect,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: kPageBackground,
        borderRadius: BorderRadius.circular(21 * scale),
        boxShadow: kSoftShadow,
      ),
      child: board,
    );

    if (!landscape) {
      final side = (tablet ? 29 : 17) * scale;
      final largeText = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
      Widget statsRow(Alignment alignment) => Align(
        alignment: alignment,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: _spaced(stats, 10 * scale),
          ),
        ),
      );
      return Padding(
        padding: EdgeInsets.fromLTRB(side, 8 * scale, side, 12 * scale),
        child: Column(
          children: [
            if (!largeText)
              Row(
                children: [
                  end,
                  SizedBox(width: 10 * scale),
                  Expanded(child: statsRow(Alignment.centerRight)),
                  if (trailing != null) ...[SizedBox(width: 10 * scale), trailing!],
                ],
              )
            else ...[
              Row(
                children: [
                  end,
                  const Spacer(),
                  if (trailing != null) trailing!,
                ],
              ),
              SizedBox(height: 8 * scale),
              statsRow(Alignment.center),
            ],
            SizedBox(height: 12 * scale),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => Center(
                  child: framed(
                    math.max(
                      0,
                      math.min(box.maxWidth, box.maxHeight * boardAspect),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: 10 * scale),
            cross,
            if (footer != null)
              Padding(
                padding: EdgeInsets.only(top: 6 * scale),
                child: _calm(footer!),
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(26 * scale, 17 * scale, 26 * scale, 20 * scale),
      child: LayoutBuilder(
        builder: (context, box) {
          final boardWidth = math.max(
            0.0,
            math.min(box.maxHeight * boardAspect, box.maxWidth * 0.62),
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              framed(boardWidth),
              SizedBox(width: 24 * scale),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, side) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: end,
                            ),
                          ),
                          if (trailing != null) ...[
                            const Spacer(),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: trailing,
                              ),
                            ),
                          ],
                        ],
                      ),
                      SizedBox(height: 12 * scale),
                      if (statsStacked)
                        ..._spaced(stats, 12 * scale, axis: Axis.vertical)
                      else
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: _spaced(stats, 10 * scale),
                          ),
                        ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: SizedBox(width: side.maxWidth, child: cross),
                          ),
                        ),
                      ),
                      if (caption != null)
                        Padding(
                          padding: EdgeInsets.only(top: 8 * scale),
                          child: PhraseText(
                            caption!,
                            textAlign: TextAlign.center,
                            style: AppType.of(context).caption,
                          ),
                        ),
                      if (footer != null)
                        Padding(
                          padding: EdgeInsets.only(top: 6 * scale),
                          child: _calm(footer!),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

Widget _calm(Widget child) =>
    MediaQuery.withClampedTextScaling(maxScaleFactor: 1.5, child: child);

List<Widget> _spaced(
  List<Widget> items,
  double gap, {
  Axis axis = Axis.horizontal,
}) => [
  for (var i = 0; i < items.length; i++) ...[
    if (i > 0)
      axis == Axis.horizontal ? SizedBox(width: gap) : SizedBox(height: gap),
    items[i],
  ],
];
