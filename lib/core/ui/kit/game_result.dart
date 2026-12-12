import 'package:flutter/material.dart';

import '../adaptive_layout.dart';
import '../app_theme.dart';
import '../app_type.dart';
import '../phrase_text.dart';
import 'buttons.dart';
import 'progress.dart';

class GameResultView extends StatelessWidget {
  const GameResultView({
    super.key,
    required this.title,
    required this.lead,
    required this.medalValue,
    required this.medalCaption,
    this.medalColor = kBrandGreen,
    this.extra,
    required this.onReplay,
    required this.onBack,
    this.replayLabel = '再玩一次',
    this.backLabel = '回小遊戲',
  });

  final String title;
  final String lead;

  final String medalValue;
  final String medalCaption;
  final Color medalColor;

  final Widget? extra;
  final VoidCallback onReplay;
  final VoidCallback onBack;
  final String replayLabel;
  final String backLabel;

  @override
  Widget build(BuildContext context) {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    final type = AppType.of(context);
    final medalSize = (layout.isTablet ? 186 : 120) * scale;

    final titleText = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        title,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: layout.isTablet ? 51 : 34,
          fontWeight: FontWeight.w900,
          color: kInk,
          height: 1.2,
        ),
      ),
    );
    final leadText = PhraseText(
      lead,
      textAlign: TextAlign.center,
      style: type.body,
    );
    final medal = Semantics(
      label: '$medalValue $medalCaption',
      excludeSemantics: true,
      child: _MedalWithSparkles(
        size: medalSize,
        child: Medal(
          value: medalValue,
          caption: medalCaption,
          size: medalSize,
          color: medalColor,
        ),
      ),
    );
    final buttons = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          label: replayLabel,
          icon: Icons.refresh,
          size: AppButtonSize.big,
          onPressed: onReplay,
        ),
        SizedBox(height: 12 * scale),
        AppButton(
          label: backLabel,
          icon: Icons.home_outlined,
          size: AppButtonSize.big,
          tone: AppButtonTone.secondary,
          onPressed: onBack,
        ),
      ],
    );

    return ColoredBox(
      color: kPageBackground,
      child: ClipRect(
        child: Stack(
          children: [
            const Positioned(
              left: -90,
              bottom: -70,
              child: _Blob(300, Color(0xFFFFF1E3)),
            ),
            const Positioned(
              right: -80,
              top: -90,
              child: _Blob(280, Color(0xFFEEF6F1)),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  final landscape = box.maxWidth > box.maxHeight;
                  final pad = (landscape ? 20 : 17) * scale;
                  if (landscape) {
                    return Padding(
                      padding: EdgeInsets.all(pad),
                      child: Row(
                        children: [
                          Expanded(
                            child: _scrollCentered(
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  medal,
                                  if (extra != null) ...[
                                    SizedBox(height: 14 * scale),
                                    extra!,
                                  ],
                                ],
                              ),
                            ),
                          ),
                          SizedBox(width: 24 * scale),
                          Expanded(
                            child: _scrollCentered(
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  titleText,
                                  SizedBox(height: 8 * scale),
                                  leadText,
                                  SizedBox(height: 28 * scale),
                                  buttons,
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return Padding(
                    padding: EdgeInsets.fromLTRB(pad, pad, pad, pad),
                    child: Column(
                      children: [
                        Expanded(
                          child: _scrollCentered(
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                titleText,
                                SizedBox(height: 8 * scale),
                                leadText,
                                SizedBox(height: 18 * scale),
                                medal,
                                if (extra != null) ...[
                                  SizedBox(height: 14 * scale),
                                  extra!,
                                ],
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: 14 * scale),
                        Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: 520 * scale),
                            child: buttons,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _scrollCentered(Widget child) => LayoutBuilder(
  builder: (context, box) => SingleChildScrollView(
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: box.maxHeight),
      child: Center(child: child),
    ),
  ),
);

class _Blob extends StatelessWidget {
  const _Blob(this.size, this.color);

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _MedalWithSparkles extends StatelessWidget {
  const _MedalWithSparkles({required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = size * 1.7;
    return SizedBox(
      width: width,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            left: width * 0.02,
            top: size * 0.05,
            child: _Sparkle(size * 0.2, kGold),
          ),
          Positioned(
            right: width * 0.03,
            top: size * 0.18,
            child: _Sparkle(size * 0.14, kGold),
          ),
          Positioned(
            right: width * 0.05,
            top: size * 0.85,
            child: _Sparkle(size * 0.12, kPersimmon),
          ),
          child,
        ],
      ),
    );
  }
}

class _Sparkle extends StatelessWidget {
  const _Sparkle(this.size, this.color);

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _SparklePainter(color));
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 24;
    final path = Path()
      ..moveTo(12 * unit, 0)
      ..lineTo(15 * unit, 9 * unit)
      ..lineTo(24 * unit, 12 * unit)
      ..lineTo(15 * unit, 15 * unit)
      ..lineTo(12 * unit, 24 * unit)
      ..lineTo(9 * unit, 15 * unit)
      ..lineTo(0, 12 * unit)
      ..lineTo(9 * unit, 9 * unit)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.color != color;
}
