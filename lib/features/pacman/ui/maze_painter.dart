import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../domain/maze_game.dart';

const kMazeWall = Color(0xFF2F55C4);
const kMazeWallFill = Color(0xFFDCE6FA);
const kMazeBackground = kPageBackground;
const kCoinColor = Color(0xFFF2B21B);
const kPacmanColor = Color(0xFFFFD60A);

const kCoinEdge = Color(0xFF8A5A00);
const kPacmanEdge = Color(0xFF5C4A00);

const kCoinInk = Color(0xFF8A5A00);

const kMonsterBody = Color(0xFFE03131);
const kMonsterEdge = Color(0xFF7A1518);
const kMonsterHorn = Color(0xFFFFE3B8);
const kMonsterPupil = Color(0xFF1B1B1B);

class MazePainter extends CustomPainter {
  const MazePainter({
    required this.game,
    required this.mouth,
    required this.pulse,
    this.monsterStep = false,
  });

  final MazeGame game;

  final double mouth;

  final double pulse;

  final bool monsterStep;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = math.min(size.width / game.width, size.height / game.height);
    final origin = Offset(
      (size.width - cell * game.width) / 2,
      (size.height - cell * game.height) / 2,
    );

    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    _paintWalls(canvas, cell);
    _paintCoins(canvas, cell);
    _paintPacman(canvas, cell);
    for (final monster in game.monsters) {
      _paintMonster(canvas, cell, monster);
    }
    canvas.restore();
  }

  void _paintWalls(Canvas canvas, double cell) {
    final path = Path();
    for (var row = 0; row < game.height; row++) {
      for (var col = 0; col < game.width; col++) {
        if (!game.isWall(col, row)) continue;
        final center = Offset((col + 0.5) * cell, (row + 0.5) * cell);
        var joined = false;
        for (final step in const [Offset(1, 0), Offset(0, 1)]) {
          final nextCol = col + step.dx.toInt();
          final nextRow = row + step.dy.toInt();
          if (!_inside(nextCol, nextRow) || !game.isWall(nextCol, nextRow)) continue;
          path.moveTo(center.dx, center.dy);
          path.lineTo(center.dx + step.dx * cell, center.dy + step.dy * cell);
          joined = true;
        }
        if (joined) continue;
        if (_wallInside(col - 1, row) || _wallInside(col, row - 1)) continue;
        path.moveTo(center.dx, center.dy);
        path.lineTo(center.dx, center.dy);
      }
    }

    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = kMazeWall
      ..strokeWidth = cell * 0.62;
    final hollow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = kMazeWallFill
      ..strokeWidth = cell * 0.38;

    canvas.drawPath(path, outline);
    canvas.drawPath(path, hollow);
  }

  bool _inside(int col, int row) =>
      col >= 0 && col < game.width && row >= 0 && row < game.height;

  bool _wallInside(int col, int row) => _inside(col, row) && game.isWall(col, row);

  void _paintCoins(Canvas canvas, double cell) {
    final paint = Paint()..color = kCoinColor;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..color = kCoinEdge
      ..strokeWidth = cell * 0.035;
    for (var row = 0; row < game.height; row++) {
      for (var col = 0; col < game.width; col++) {
        final tile = game.tileAt(col, row);
        if (tile != Tile.coin && tile != Tile.power) continue;
        final center = Offset((col + 0.5) * cell, (row + 0.5) * cell);
        final radius = tile == Tile.power
            ? cell * (0.20 + 0.05 * pulse)
            : cell * 0.10;
        canvas.drawCircle(center, radius, paint);
        canvas.drawCircle(center, radius, edge);
      }
    }
  }

  void _paintPacman(Canvas canvas, double cell) {
    final center = Offset((game.x + 0.5) * cell, (game.y + 0.5) * cell);
    final radius = cell * 0.44;

    final half = mouth * 0.22 * math.pi;

    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = kPacmanEdge
      ..strokeWidth = cell * 0.05;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(game.facing.angle);
    if (half < 0.01) {
      canvas.drawCircle(Offset.zero, radius, Paint()..color = kPacmanColor);
      canvas.drawCircle(Offset.zero, radius, edge);
    } else {
      final path = Path()
        ..moveTo(0, 0)
        ..arcTo(
          Rect.fromCircle(center: Offset.zero, radius: radius),
          half,
          2 * math.pi - 2 * half,
          false,
        )
        ..close();
      canvas.drawPath(path, Paint()..color = kPacmanColor);
      canvas.drawPath(path, edge);
    }
    canvas.restore();
  }

  void _paintMonster(Canvas canvas, double cell, Monster monster) {
    final moving = monster.moving;
    final step = moving != null && monsterStep;
    final lift = step ? -4.0 : 0.0;
    final spriteScale = cell * 0.95 / 100;

    final body = Paint()..color = kMonsterBody;
    Paint edge(double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = kMonsterEdge
      ..strokeWidth = width;
    void shape(Path path, Paint fill, double stroke) {
      canvas.drawPath(path, fill);
      canvas.drawPath(path, edge(stroke));
    }

    canvas.save();
    canvas.translate((monster.x + 0.5) * cell - 50 * spriteScale,
        (monster.y + 0.5) * cell - 50 * spriteScale + lift * spriteScale);
    canvas.scale(spriteScale);

    final horn = Paint()..color = kMonsterHorn;
    shape(Path()..moveTo(27, 30)..lineTo(19, 5)..lineTo(42, 21)..close(), horn, 4);
    shape(Path()..moveTo(73, 30)..lineTo(81, 5)..lineTo(58, 21)..close(), horn, 4);

    for (final (x, y) in [(21.0, step ? 72.0 : 78.0), (60.0, step ? 81.0 : 78.0)]) {
      shape(
          Path()
            ..addRRect(RRect.fromRectAndRadius(
                Rect.fromLTWH(x, y - lift, 19, 17), const Radius.circular(8))),
          body,
          4.5);
    }
    shape(
        Path()
          ..addRRect(RRect.fromRectAndRadius(
              const Rect.fromLTWH(9, 17, 82, 69), const Radius.circular(28))),
        body,
        5);

    shape(Path()..addOval(Rect.fromCircle(center: const Offset(50, 46), radius: 19)),
        Paint()..color = Colors.white, 3.5);
    final pupil = Offset(50 + (moving?.dx ?? 0) * 6.0, 46 + (moving?.dy ?? 0) * 6.0);
    canvas.drawCircle(pupil, 9, Paint()..color = kMonsterPupil);
    canvas.drawCircle(pupil - const Offset(3, 3), 2.6, Paint()..color = Colors.white);

    canvas.drawPath(
        Path()
          ..moveTo(33, 69)
          ..quadraticBezierTo(50, 79, 67, 69),
        edge(4));
    final fang = Paint()..color = Colors.white;
    shape(Path()..moveTo(39, 71.5)..lineTo(42.5, 79)..lineTo(46, 73.5)..close(), fang, 2);
    shape(Path()..moveTo(54, 73.5)..lineTo(57.5, 79)..lineTo(61, 71.5)..close(), fang, 2);
    canvas.restore();
  }

  @override
  bool shouldRepaint(MazePainter oldDelegate) => true;
}
