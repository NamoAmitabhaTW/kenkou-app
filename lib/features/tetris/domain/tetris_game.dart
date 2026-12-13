import 'dart:math' as math;

enum Tetromino {
  i(box: 4, cells: [(0, 1), (1, 1), (2, 1), (3, 1)]),
  o(box: 2, cells: [(0, 0), (1, 0), (0, 1), (1, 1)]),
  t(box: 3, cells: [(1, 0), (0, 1), (1, 1), (2, 1)]),
  s(box: 3, cells: [(1, 0), (2, 0), (0, 1), (1, 1)]),
  z(box: 3, cells: [(0, 0), (1, 0), (1, 1), (2, 1)]),
  j(box: 3, cells: [(0, 0), (0, 1), (1, 1), (2, 1)]),
  l(box: 3, cells: [(2, 0), (0, 1), (1, 1), (2, 1)]);

  const Tetromino({required this.box, required this.cells});

  final int box;
  final List<(int, int)> cells;
}

List<(int, int)> rotatedCells(Tetromino piece, int rotation) {
  var cells = piece.cells;
  for (var i = 0; i < rotation % 4; i++) {
    cells = [for (final (x, y) in cells) (piece.box - 1 - y, x)];
  }
  return cells;
}

typedef FallingCell = ({
  int col,
  int fromRow,
  int toRow,
  double row,
  Tetromino piece,
});

typedef _Fall = ({int col, int fromRow, int toRow, Tetromino piece});

class TetrisGame {
  TetrisGame({
    this.columns = 8,
    this.rows = 13,
    this.fallSeconds = 2.5,
    math.Random? random,
  })  : assert(columns >= 4),
        assert(rows >= 6),
        _random = random ?? math.Random() {
    _board = List.generate(rows, (_) => List<Tetromino?>.filled(columns, null));
    _spawn();
  }

  final int columns;
  final int rows;

  final double fallSeconds;

  static const _lineScore = [0, 100, 300, 500, 800];

  static const clearSeconds = 0.45;

  static const fallRowSeconds = 0.09;
  static const fallMinSeconds = 0.25;
  static const fallMaxSeconds = 0.6;

  static const settleSeconds = 0.15;

  final math.Random _random;

  final _bag = <Tetromino>[];

  late final List<List<Tetromino?>> _board;

  Tetromino _piece = Tetromino.o;
  int _rotation = 0;
  int _col = 0;
  int _row = 0;

  double _elapsed = 0;
  int _score = 0;
  int _pieceCount = 0;

  List<int> _clearing = const [];
  double _clearElapsed = 0;

  List<_Fall> _falling = const [];
  double _fallElapsed = 0;

  double _fallSeconds = 0;
  double _fallHold = 0;
  int _lines = 0;
  bool _over = false;

  int get score => _score;
  int get lines => _lines;

  int get pieceCount => _pieceCount;

  List<int> get clearingRows => _clearing;

  bool get isClearing => _clearing.isNotEmpty;

  double get clearProgress =>
      _clearing.isEmpty ? 0 : (_clearElapsed / clearSeconds).clamp(0.0, 1.0);

  bool get isFalling => _falling.isNotEmpty;

  List<FallingCell> get fallingCells {
    if (_falling.isEmpty) return const [];
    final farthest = _falling.map((fallingCell) => fallingCell.toRow - fallingCell.fromRow).reduce(math.max);
    final fraction = (_fallElapsed / _fallSeconds).clamp(0.0, 1.0);
    final dropped = farthest * fraction * fraction;
    return [
      for (final fallingCell in _falling)
        (
          col: fallingCell.col,
          fromRow: fallingCell.fromRow,
          toRow: fallingCell.toRow,
          row: fallingCell.fromRow + math.min(dropped, (fallingCell.toRow - fallingCell.fromRow).toDouble()),
          piece: fallingCell.piece,
        ),
    ];
  }

  bool get _animating => _clearing.isNotEmpty || _falling.isNotEmpty;
  bool get isOver => _over;

  Tetromino get piece => _piece;

  Tetromino? settledAt(int col, int row) {
    if (col < 0 || col >= columns || row < 0 || row >= rows) return null;
    return _board[row][col];
  }

  List<(int, int)> get activeCells => _animating
      ? const []
      : [for (final (x, y) in rotatedCells(_piece, _rotation)) (_col + x, _row + y)];

  void debugSetBoard(List<String> layout) {
    assert(layout.length <= rows);
    final top = rows - layout.length;
    for (var row = 0; row < rows; row++) {
      final line = row < top ? null : layout[row - top];
      assert(line == null || line.length == columns);
      for (var col = 0; col < columns; col++) {
        _board[row][col] = line != null && line[col] == '#' ? Tetromino.o : null;
      }
    }
  }

  void moveLeft() => _shift(-1);

  void moveRight() => _shift(1);

  void moveDown() {
    if (_over || _animating) return;
    if (!_fits(_piece, _rotation, _col, _row + 1)) return;
    _row++;
    _elapsed = 0;
  }

  void rotate() {
    if (_over || _animating) return;
    final next = (_rotation + 1) % 4;
    for (final kick in const [0, -1, 1, -2, 2]) {
      if (_fits(_piece, next, _col + kick, _row)) {
        _rotation = next;
        _col += kick;
        return;
      }
    }
  }

  void _shift(int dx) {
    if (_over || _animating) return;
    if (_fits(_piece, _rotation, _col + dx, _row)) _col += dx;
  }

  void update(double deltaSeconds) {
    if (_over) return;
    if (_clearing.isNotEmpty) {
      _clearElapsed += deltaSeconds;
      if (_clearElapsed >= clearSeconds) _finishClear();
      return;
    }
    if (_falling.isNotEmpty) {
      _fallElapsed += deltaSeconds;
      if (_fallElapsed >= _fallSeconds + _fallHold) _finishFall();
      return;
    }
    _elapsed += deltaSeconds;
    while (_elapsed >= fallSeconds) {
      _elapsed -= fallSeconds;
      _stepDown();
      if (_over) return;
    }
  }

  void _stepDown() {
    if (_fits(_piece, _rotation, _col, _row + 1)) {
      _row++;
      return;
    }
    _lock();
  }

  void _lock() {
    for (final (x, y) in activeCells) {
      if (y >= 0 && y < rows && x >= 0 && x < columns) _board[y][x] = _piece;
    }
    if (!_startClear()) _spawn();
  }

  bool _startClear() {
    final full = _fullRows();
    if (full.isEmpty) return false;
    _clearing = full;
    _clearElapsed = 0;
    _lines += full.length;
    _score += _lineScore[math.min(full.length, _lineScore.length - 1)];
    return true;
  }

  List<int> _fullRows() => [
    for (var row = 0; row < rows; row++)
      if (_board[row].every((cell) => cell != null)) row,
  ];

  void _finishClear() {
    for (final row in _clearing) {
      _board[row].fillRange(0, columns, null);
    }
    _clearing = const [];
    _clearElapsed = 0;
    _falling = _settleCells();
    if (_falling.isEmpty) {
      _finishFall();
      return;
    }
    final farthest = _falling.map((fallingCell) => fallingCell.toRow - fallingCell.fromRow).reduce(math.max);
    _fallSeconds = (farthest * fallRowSeconds).clamp(
      fallMinSeconds,
      fallMaxSeconds,
    );
    _fallHold = _fullRows().isEmpty ? 0 : settleSeconds;
    _fallElapsed = 0;
  }

  void _finishFall() {
    _falling = const [];
    _fallElapsed = 0;
    if (!_startClear()) _spawn();
  }

  List<_Fall> _settleCells() {
    final moved = <_Fall>[];
    for (var col = 0; col < columns; col++) {
      var bottom = rows - 1;
      for (var row = rows - 1; row >= 0; row--) {
        final cell = _board[row][col];
        if (cell == null) continue;
        _board[row][col] = null;
        _board[bottom][col] = cell;
        if (bottom != row) {
          moved.add((col: col, fromRow: row, toRow: bottom, piece: cell));
        }
        bottom--;
      }
    }
    return moved;
  }

  void _spawn() {
    _piece = _draw();
    _pieceCount++;
    _rotation = 0;
    _col = (columns - _piece.box) ~/ 2;
    _row = 0;
    _elapsed = 0;
    if (!_fits(_piece, _rotation, _col, _row)) _over = true;
  }

  Tetromino _draw() {
    if (_bag.isEmpty) {
      _bag.addAll(Tetromino.values);
      _bag.shuffle(_random);
    }
    return _bag.removeLast();
  }

  bool _fits(Tetromino piece, int rotation, int col, int row) {
    for (final (x, y) in rotatedCells(piece, rotation)) {
      final boardColumn = col + x;
      final boardRow = row + y;
      if (boardColumn < 0 || boardColumn >= columns || boardRow >= rows) return false;
      if (boardRow < 0) continue;
      if (_board[boardRow][boardColumn] != null) return false;
    }
    return true;
  }
}
