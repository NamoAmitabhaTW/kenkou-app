import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../domain/angpiau_game.dart';
import 'players_dialog.dart';

Duration slideDuration(double distance) =>
    Duration(milliseconds: (350 + distance * 275).clamp(350, 900).round());

const _boardFill = Color(0xFFF6EEDC);

const _ringBox = 1.45;

const _greyscale = ColorFilter.matrix([
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
]);

class BoardView extends StatefulWidget {
  const BoardView({
    super.key,
    required this.game,
    this.highlight,
    this.covered,
    this.coveredDown = false,
    this.moveDuration = Duration.zero,
  });

  final AngpiauGame game;

  final Player? highlight;

  final Player? covered;

  final bool coveredDown;

  final Duration moveDuration;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final side = math.min(box.maxWidth, box.maxHeight);
        final pad = side * 0.02;
        final unit = (side - pad * 2) / kBoardSize;
        final token = kTokenSize * unit;
        final outer = token * _ringBox;
        final covered = widget.covered;
        final highlight = widget.highlight;
        final players = [
          ?covered,
          for (final player in widget.game.players)
            if (player.alive && player != highlight) player,
          if (highlight != null && highlight.alive) highlight,
        ];

        Widget tokenOf(Player player) {
          final down = player == covered && widget.coveredDown;
          final badge = token * 0.4;
          final badgeInset = outer / 2 + token / 2 * math.sqrt1_2 - badge / 2;
          Widget body = Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (player == highlight)
                Positioned.fill(
                  child: IgnorePointer(
                    child: still
                        ? CustomPaint(painter: _RingPainter(0))
                        : AnimatedBuilder(
                            animation: _pulse,
                            builder: (_, _) => CustomPaint(painter: _RingPainter(_pulse.value)),
                          ),
                  ),
                ),
              TokenImage(number: player.number, size: token),
              Positioned(
                left: badgeInset,
                top: badgeInset,
                child: _NumberBadge(number: player.number, size: badge),
              ),
            ],
          );
          if (down) body = Opacity(opacity: 0.55, child: ColorFiltered(colorFilter: _greyscale, child: body));
          return AnimatedPositioned(
            key: ValueKey(player.number),
            duration: widget.moveDuration,
            curve: Curves.easeInOut,
            left: pad + player.spot.x * unit - outer / 2,
            top: pad + player.spot.y * unit - outer / 2,
            width: outer,
            height: outer,
            child: body,
          );
        }

        return Center(
          child: SizedBox.square(
            dimension: side,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: pad,
                  top: pad,
                  width: unit * kBoardSize,
                  height: unit * kBoardSize,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _boardFill,
                      borderRadius: BorderRadius.circular(unit * 0.3),
                    ),
                  ),
                ),
                for (final player in players) tokenOf(player),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NumberBadge extends StatelessWidget {
  const _NumberBadge({required this.number, required this.size});

  final int number;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: kSurface,
      shape: BoxShape.circle,
      border: Border.all(color: kInk, width: math.max(1, size * 0.07)),
    ),
    child: Text(
      '$number',
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: size * 0.62,
        fontWeight: FontWeight.w900,
        color: kInk,
        height: 1,
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final token = size.shortestSide / _ringBox / 2;
    final stroke = math.max(3.0, token * 0.16);
    canvas.drawCircle(
      center,
      token + stroke * 0.4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = kAlertRed,
    );
    canvas.drawCircle(
      center,
      token + stroke * 0.4 + (size.shortestSide / 2 - token - stroke) * progress,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * (1 - 0.5 * progress)
        ..color = kAlertRed.withValues(alpha: 0.7 * (1 - progress)),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}
