import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../domain/tetris_game.dart';

const kTetrisBackground = Color(0xFFFFFFFF);
const kTetrisGrid = Color(0xFFECE6DA);

const kPieceColors = <Tetromino, Color>{
  Tetromino.i: Color(0xFF1FA9C9),
  Tetromino.o: Color(0xFFF5BD1F),
  Tetromino.t: Color(0xFF9B51C9),
  Tetromino.s: Color(0xFF47A85A),
  Tetromino.z: Color(0xFFE5534B),
  Tetromino.j: Color(0xFF3D63D6),
  Tetromino.l: Color(0xFFF08A24),
};

class TetrisPainter extends CustomPainter {
  const TetrisPainter({required this.game});

  final TetrisGame game;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = _cellSize(size);
    final board = Size(cell * game.columns, cell * game.rows);
    canvas.save();
    canvas.translate((size.width - board.width) / 2,
        (size.height - board.height) / 2);

    canvas.drawRect(
        Offset.zero & board, Paint()..color = kTetrisBackground);
    _paintGrid(canvas, cell);
    canvas.drawRect(
      Offset.zero & board,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = kBorderStrong
        ..strokeWidth = 2,
    );

    final clearing = game.clearingRows.toSet();
    final falling = game.fallingCells;
    final landing = {for (final fallingCell in falling) (fallingCell.col, fallingCell.toRow)};
    for (var row = 0; row < game.rows; row++) {
      if (clearing.contains(row)) continue;
      for (var col = 0; col < game.columns; col++) {
        if (landing.contains((col, row))) continue;
        final piece = game.settledAt(col, row);
        if (piece != null) _paintCell(canvas, cell, col, row, piece);
      }
    }
    for (final row in clearing) {
      _paintClearing(canvas, cell, row, game.clearProgress);
    }
    for (final fallingCell in falling) {
      _paintCell(canvas, cell, fallingCell.col, fallingCell.row, fallingCell.piece);
    }
    for (final (col, row) in game.activeCells) {
      if (row < 0) continue;
      _paintCell(canvas, cell, col, row, game.piece);
    }
    canvas.restore();
  }

  double _cellSize(Size size) {
    final byWidth = size.width / game.columns;
    final byHeight = size.height / game.rows;
    return byWidth < byHeight ? byWidth : byHeight;
  }

  void _paintGrid(Canvas canvas, double cell) {
    final paint = Paint()
      ..color = kTetrisGrid
      ..strokeWidth = 1;
    for (var column = 1; column < game.columns; column++) {
      canvas.drawLine(Offset(column * cell, 0), Offset(column * cell, cell * game.rows),
          paint);
    }
    for (var row = 1; row < game.rows; row++) {
      canvas.drawLine(Offset(0, row * cell), Offset(cell * game.columns, row * cell),
          paint);
    }
  }

  void _paintClearing(Canvas canvas, double cell, int row, double progress) {
    final height = cell * (1 - progress);
    if (height <= 0) return;
    final rect = Rect.fromLTWH(
      0,
      row * cell + (cell - height) / 2,
      cell * game.columns,
      height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1.5), Radius.circular(cell * 0.18)),
      Paint()..color = kVoiceHighlight.withValues(alpha: 0.95 * (1 - progress * 0.4)),
    );
  }

  void _paintCell(
      Canvas canvas, double cell, int col, num row, Tetromino piece) {
    final color = kPieceColors[piece]!;
    final rect = Rect.fromLTWH(col * cell, row * cell, cell, cell).deflate(1.5);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.18));
    canvas.drawRRect(rrect, Paint()..color = color);
    canvas.drawRRect(
      rrect.deflate(cell * 0.14),
      Paint()..color = Colors.white.withValues(alpha: 0.28),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Color.lerp(color, Colors.black, 0.35)!
        ..strokeWidth = cell * 0.06,
    );
  }

  @override
  bool shouldRepaint(TetrisPainter old) => true;
}
