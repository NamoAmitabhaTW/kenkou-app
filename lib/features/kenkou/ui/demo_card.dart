import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../domain/demo_images.dart';
import 'face_markers.dart';

const _demoBackground = Color(0xFFDBF5DE);

class DemoCard extends StatefulWidget {
  const DemoCard({super.key, required this.demo, required this.compact});

  final DemoImage demo;

  final bool compact;

  @override
  State<DemoCard> createState() => _DemoCardState();
}

class _DemoCardState extends State<DemoCard> {
  Timer? _timer;

  bool _mirrored = false;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(DemoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.demo.alternates != widget.demo.alternates) _syncTimer();
  }

  void _syncTimer() {
    _timer?.cancel();
    _timer = null;
    _mirrored = false;
    if (!widget.demo.alternates) return;
    _timer = Timer.periodic(DemoImage.alternateEvery, (_) {
      setState(() => _mirrored = !_mirrored);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final demo = widget.demo;
    final flipped = demo.alternates ? _mirrored : demo.flipped;
    return Container(
      width: compact ? 148 : 200,
      padding: compact
          ? const EdgeInsets.fromLTRB(10, 10, 10, 8)
          : const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(compact ? 24 : 28),
        boxShadow: const [
          BoxShadow(
              color: Color.fromRGBO(40, 30, 10, 0.14),
              offset: Offset(0, 8),
              blurRadius: 22),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(compact ? 16 : 20),
            child: ColoredBox(
              color: _demoBackground,
              child: SizedBox(
                width: compact ? 128 : 172,
                height: compact ? 106 : 150,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Transform.flip(
                          flipX: flipped,
                          child: Image.asset(demo.asset,
                              fit: BoxFit.contain, gaplessPlayback: true),
                        ),
                        if (demo.arrow != DemoArrow.none)
                          CustomPaint(painter: DemoArrowPainter(demo.arrow)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: compact ? 4 : 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '這樣做',
              style: TextStyle(
                  color: kAccentGreen,
                  fontSize: compact ? 22 : 24,
                  fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }
}

class DemoArrowPainter extends CustomPainter {
  const DemoArrowPainter(this.arrow);

  final DemoArrow arrow;

  static const _fingertips = [Offset(0.348, 0.465), Offset(0.664, 0.459)];
  static const _fingertipRadius = 0.08;

  static const _mouth = Offset(0.512, 0.611);
  static const _mouthRadius = Offset(0.17, 0.07);

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final stroke = math.max(2.0, side * 0.017);
    Rect oval(Offset center, double radiusX, double radiusY) => Rect.fromCenter(
          center: center * side,
          width: radiusX * 2 * side,
          height: radiusY * 2 * side,
        );

    switch (arrow) {
      case DemoArrow.none:
        return;
      case DemoArrow.parotid:
        for (final tip in _fingertips) {
          FaceMarkerPainter.paintOrbit(
            canvas,
            oval(tip, _fingertipRadius, _fingertipRadius),
            math.pi * 3 / 4,
            strokeWidth: stroke,
            outline: 2,
          );
        }
      case DemoArrow.circleClockwise || DemoArrow.circleCounterclockwise:
        final clockwise = arrow == DemoArrow.circleClockwise;
        FaceMarkerPainter.paintOrbit(
          canvas,
          oval(_mouth, _mouthRadius.dx, _mouthRadius.dy),
          clockwise ? 0 : math.pi / 2,
          strokeWidth: stroke,
          outline: 2,
          clockwise: clockwise,
        );
    }
  }

  @override
  bool shouldRepaint(DemoArrowPainter old) => old.arrow != arrow;
}
