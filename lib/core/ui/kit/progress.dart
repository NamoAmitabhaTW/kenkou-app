import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../adaptive_layout.dart';
import '../app_theme.dart';

class DotsProgress extends StatelessWidget {
  const DotsProgress({super.key, required this.done, required this.total, this.showNow = true});

  final int done;
  final int total;
  final bool showNow;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final size = 22 * scale;
    return Wrap(
      spacing: 8 * scale,
      runSpacing: 6 * scale,
      children: [
        for (var i = 0; i < total; i++)
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < done
                  ? kBrandGreen
                  : (i == done && showNow ? kSurface : kBorder),
              border: i == done && showNow
                  ? Border.all(color: kBrandGreen, width: 3.5 * scale)
                  : null,
            ),
          ),
      ],
    );
  }
}

class CountdownRing extends StatelessWidget {
  const CountdownRing({
    super.key,
    required this.remaining,
    required this.total,
    required this.size,
    this.label = '秒',
    this.color = kBrandGreen,
  });

  final int remaining;
  final int total;

  final double size;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
            fraction: total == 0 ? 0 : remaining / total,
            stroke: size * 0.09,
            color: color),
        child: Padding(
          padding: EdgeInsets.all(size * 0.16),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$remaining',
                    style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w900,
                        color: kInk,
                        height: 1,
                        fontFeatures: [FontFeature.tabularFigures()])),
                Text(label,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w800, color: kInkSoft)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fraction, required this.stroke, required this.color});

  final double fraction;
  final double stroke;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final circle = rect.deflate(stroke / 2);
    canvas.drawOval(circle, Paint()..color = kSurface);
    canvas.drawOval(
        circle,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = kBorder);
    canvas.drawArc(
        circle,
        -math.pi / 2,
        2 * math.pi * fraction.clamp(0.0, 1.0),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.stroke != stroke || old.color != color;
}

class StageDots extends StatelessWidget {
  const StageDots({super.key, required this.labels, required this.current});

  final List<String> labels;

  final int current;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final dot = 40 * scale;
    final now = 48 * scale;
    return LayoutBuilder(builder: (context, box) {
      final count = labels.length;
      final slot = box.maxWidth / count;
      return SizedBox(
        height: now + 30 * scale,
        child: Stack(
          children: [
            Positioned(
              left: slot / 2,
              right: slot / 2,
              top: now / 2 - 2 * scale,
              height: 4 * scale,
              child: DecoratedBox(
                decoration: BoxDecoration(
                    color: kBorder, borderRadius: BorderRadius.circular(2 * scale)),
              ),
            ),
            Positioned(
              left: slot / 2,
              width: slot * math.min(current, count - 1).clamp(0, count - 1),
              top: now / 2 - 2 * scale,
              height: 4 * scale,
              child: DecoratedBox(
                decoration: BoxDecoration(
                    color: kBrandGreen, borderRadius: BorderRadius.circular(2 * scale)),
              ),
            ),
            for (var i = 0; i < count; i++)
              Positioned(
                left: slot * i,
                width: slot,
                top: 0,
                child: Column(
                  children: [
                    SizedBox(
                      height: now,
                      child: Center(child: _stageDot(i, dot, now, scale)),
                    ),
                    SizedBox(height: 4 * scale),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(labels[i],
                          style: TextStyle(
                              fontSize: i == current ? 16 : 15,
                              fontWeight: i == current ? FontWeight.w900 : FontWeight.w800,
                              color: i == current
                                  ? kBrandGreen
                                  : (i < current ? kInkSoft : kInkMuted))),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    });
  }

  Widget _stageDot(int i, double dot, double now, double scale) {
    if (i < current) {
      return Container(
        width: dot,
        height: dot,
        decoration: const BoxDecoration(color: kBrandGreen, shape: BoxShape.circle),
        child: Icon(Icons.check, color: Colors.white, size: dot * 0.6),
      );
    }
    final isNow = i == current;
    return Container(
      width: isNow ? now : dot,
      height: isNow ? now : dot,
      decoration: BoxDecoration(
        color: kSurface,
        shape: BoxShape.circle,
        border: Border.all(
            color: isNow ? kBrandGreen : kBorderStrong.withValues(alpha: 0.6),
            width: isNow ? 4.5 * scale : 2.5 * scale),
        boxShadow: isNow
            ? [BoxShadow(color: kBrandGreen.withValues(alpha: 0.14), spreadRadius: 5 * scale)]
            : null,
      ),
      alignment: Alignment.center,
      child: Text('${i + 1}',
          style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: isNow ? kBrandGreen : kInkMuted)),
    );
  }
}

class SegmentBar extends StatelessWidget {
  const SegmentBar({
    super.key,
    required this.weights,
    required this.current,
    this.currentFraction = 0,
  });

  final List<int> weights;

  final int current;

  final double currentFraction;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Row(
      children: [
        for (var i = 0; i < weights.length; i++) ...[
          if (i > 0) SizedBox(width: 4 * scale),
          Expanded(
            flex: weights[i],
            child: Container(
              height: 12 * scale,
              decoration: BoxDecoration(
                color: i < current ? kBrandGreen : kBorder,
                borderRadius: BorderRadius.circular(6 * scale),
              ),
              alignment: Alignment.centerLeft,
              child: i == current
                  ? FractionallySizedBox(
                      widthFactor: currentFraction.clamp(0.08, 1.0),
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: kBrandGreenLight,
                          borderRadius: BorderRadius.circular(6 * scale),
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ],
      ],
    );
  }
}

class Medal extends StatelessWidget {
  const Medal({
    super.key,
    required this.value,
    required this.caption,
    required this.size,
    this.color = kBrandGreen,
  });

  final String value;
  final String caption;

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ribbonWidth = size * 0.23;
    final ribbonHeight = size * 0.48;
    return SizedBox(
      width: size + size * 0.1,
      height: size + ribbonHeight * 0.8,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          for (final (dx, angle) in [(-1.0, 0.31), (1.0, -0.31)])
            Positioned(
              top: size * 0.72,
              left: size * 0.55 + dx * size * 0.24 - ribbonWidth / 2,
              child: Transform.rotate(
                angle: angle,
                child: ClipPath(
                  clipper: _RibbonClipper(),
                  child: Container(width: ribbonWidth, height: ribbonHeight, color: kGoldDeep),
                ),
              ),
            ),
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: kGold, width: math.max(6, size * 0.055)),
            ),
            child: Padding(
              padding: EdgeInsets.all(size * 0.14),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(value,
                        style: const TextStyle(
                            fontSize: 64,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1)),
                    const SizedBox(height: 4),
                    Text(caption,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RibbonClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(size.width / 2, size.height * 0.82)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_RibbonClipper oldClipper) => false;
}
