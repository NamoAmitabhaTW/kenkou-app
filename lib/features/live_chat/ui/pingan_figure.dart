import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/pingan_pose.dart';

class PinganFigure extends StatefulWidget {
  const PinganFigure({super.key, required this.pose, required this.height});

  final PinganPose pose;
  final double height;

  static double heightIn(Size area) =>
      math.min(area.width * 0.32, area.height * 0.5).clamp(96.0, 220.0);

  static double widthOf(double height) => height * PinganPose.assetAspectRatio;

  @override
  State<PinganFigure> createState() => _PinganFigureState();
}

class _PinganFigureState extends State<PinganFigure>
    with TickerProviderStateMixin {
  late final AnimationController _loop =
      AnimationController(vsync: this, duration: _halfCycle(widget.pose));
  late final AnimationController _hop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450));
  bool _still = false;
  bool _precached = false;

  static Duration _halfCycle(PinganPose pose) => switch (pose) {
        PinganPose.talk => const Duration(milliseconds: 420),
        PinganPose.draw => const Duration(milliseconds: 800),
        PinganPose.listen ||
        PinganPose.wave =>
          const Duration(milliseconds: 1600),
      };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (!_precached) {
      _precached = true;
      for (final pose in PinganPose.values) {
        precacheImage(AssetImage(pose.asset), context);
      }
      if (widget.pose == PinganPose.wave) _hopOnce();
    }
    _move();
  }

  @override
  void didUpdateWidget(PinganFigure oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pose == widget.pose) return;
    _loop.duration = _halfCycle(widget.pose);
    _move(restart: true);
    if (widget.pose == PinganPose.wave) _hopOnce();
  }

  @override
  void dispose() {
    _loop.dispose();
    _hop.dispose();
    super.dispose();
  }

  void _move({bool restart = false}) {
    if (_still) {
      _loop
        ..stop()
        ..value = 0;
      _hop
        ..stop()
        ..value = 0;
    } else if (restart || !_loop.isAnimating) {
      _loop.repeat(reverse: true);
    }
  }

  void _hopOnce() {
    if (!_still) _hop.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final width = PinganFigure.widthOf(widget.height);
    final image = SizedBox(
      width: width,
      height: widget.height,
      child: Stack(
        children: [
          for (final pose in PinganPose.values)
            AnimatedOpacity(
              key: ValueKey(pose),
              opacity: pose == widget.pose ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: Image.asset(
                pose.asset,
                width: width,
                height: widget.height,
                excludeFromSemantics: true,
              ),
            ),
        ],
      ),
    );
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_loop, _hop]),
        child: image,
        builder: (context, child) {
          final breath = Curves.easeInOut.transform(_loop.value);
          final figureHeight = widget.height;
          final moved = switch (widget.pose) {
            PinganPose.listen || PinganPose.wave => Transform.scale(
                scaleY: 1 + 0.025 * breath,
                alignment: Alignment.bottomCenter,
                child: child,
              ),
            PinganPose.talk => Transform.translate(
                offset: Offset(0, -0.035 * figureHeight * breath),
                child: child,
              ),
            PinganPose.draw => Transform.rotate(
                angle: 0.05 * (2 * breath - 1),
                alignment: Alignment.bottomCenter,
                child: child,
              ),
          };
          return Transform.translate(
            offset: Offset(0, -0.1 * figureHeight * math.sin(math.pi * _hop.value)),
            child: moved,
          );
        },
      ),
    );
  }
}
