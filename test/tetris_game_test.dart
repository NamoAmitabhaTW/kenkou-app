import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/tetris/domain/tetris_game.dart';

TetrisGame game({int columns = 10, int rows = 18, double fallSeconds = 1.0}) =>
    TetrisGame(
        columns: columns,
        rows: rows,
        fallSeconds: fallSeconds,
        random: math.Random(1));

void main() {
  group('旋轉', () {
    test('轉四次回到原樣', () {
      for (final piece in Tetromino.values) {
        expect(rotatedCells(piece, 4).toSet(), piece.cells.toSet(),
            reason: '${piece.name} 轉一圈之後應該跟原本一樣');
      }
    });

    test('O 轉了跟沒轉一樣', () {
      expect(rotatedCells(Tetromino.o, 1).toSet(),
          rotatedCells(Tetromino.o, 0).toSet());
    });

    test('I 轉一次會變直的', () {
      final flat = rotatedCells(Tetromino.i, 0);
      final upright = rotatedCells(Tetromino.i, 1);
      expect(flat.map((cell) => cell.$2).toSet().length, 1, reason: '橫的:同一列');
      expect(upright.map((cell) => cell.$1).toSet().length, 1, reason: '直的:同一行');
    });

    test('每一種方塊在每個轉向都是四格', () {
      for (final piece in Tetromino.values) {
        for (var r = 0; r < 4; r++) {
          expect(rotatedCells(piece, r).toSet().length, 4,
              reason: '${piece.name} 轉 $r 次');
        }
      }
    });
  });

  group('移動', () {
    test('往左往右移得動,但不會穿牆', () {
      final tetris = game();
      final startX = tetris.activeCells.map((cell) => cell.$1).reduce(math.min);
      tetris.moveLeft();
      expect(tetris.activeCells.map((cell) => cell.$1).reduce(math.min), startX - 1);
      for (var i = 0; i < 20; i++) {
        tetris.moveLeft();
      }
      expect(tetris.activeCells.map((cell) => cell.$1).reduce(math.min), 0);
    });

    test('往右也不會穿牆', () {
      final tetris = game();
      for (var i = 0; i < 20; i++) {
        tetris.moveRight();
      }
      expect(tetris.activeCells.map((cell) => cell.$1).reduce(math.max), tetris.columns - 1);
    });
  });

  group('落下', () {
    test('時間到才掉一格', () {
      final tetris = game(fallSeconds: 1.0);
      final y = tetris.activeCells.map((cell) => cell.$2).reduce(math.min);
      tetris.update(0.9);
      expect(tetris.activeCells.map((cell) => cell.$2).reduce(math.min), y, reason: '還沒到時間');
      tetris.update(0.2);
      expect(tetris.activeCells.map((cell) => cell.$2).reduce(math.min), y + 1);
    });

    test('喊「卡」往下移一格', () {
      final tetris = game(fallSeconds: 10);
      final y = tetris.activeCells.map((cell) => cell.$2).reduce(math.min);
      tetris.moveDown();
      expect(tetris.activeCells.map((cell) => cell.$2).reduce(math.min), y + 1);
    });

    test('喊「卡」會重新計時,不會馬上又自己掉一格', () {
      final tetris = game(fallSeconds: 1.0)..update(0.9);
      final y = tetris.activeCells.map((cell) => cell.$2).reduce(math.min);
      tetris.moveDown();
      expect(tetris.activeCells.map((cell) => cell.$2).reduce(math.min), y + 1);
      tetris.update(0.2);
      expect(tetris.activeCells.map((cell) => cell.$2).reduce(math.min), y + 1);
    });

    test('落到底時喊「卡」不會把方塊釘死', () {
      final tetris = game(rows: 6, fallSeconds: 10);
      for (var i = 0; i < 20; i++) {
        tetris.moveDown();
      }
      final resting = tetris.activeCells.toList();
      tetris.moveDown();
      expect(tetris.activeCells, resting, reason: '移不動就什麼都不做');
      expect(tetris.score, 0);
    });

    test('落地會堆在盤面上', () {
      final tetris = game(rows: 6, fallSeconds: 1.0);
      tetris.update(20);
      final settled = [
        for (var r = 0; r < tetris.rows; r++)
          for (var cell = 0; cell < tetris.columns; cell++)
            if (tetris.settledAt(cell, r) != null) (cell, r)
      ];
      expect(settled, isNotEmpty);
    });
  });

  group('出題:七個一袋', () {
    List<Tetromino> firstPieces(int count, {int seed = 1}) {
      final tetris = TetrisGame(
          columns: 20, rows: 40, fallSeconds: 0.5, random: math.Random(seed));
      final seen = <Tetromino>[];
      var last = 0;
      var guard = 0;
      while (seen.length < count && !tetris.isOver && guard++ < 100000) {
        if (tetris.pieceCount != last) {
          last = tetris.pieceCount;
          seen.add(tetris.piece);
        }
        tetris.update(0.25);
      }
      return seen;
    }

    test('每七塊七種形狀各出現一次', () {
      for (var seed = 0; seed < 5; seed++) {
        final seven = firstPieces(7, seed: seed);
        expect(seven.length, 7, reason: 'seed $seed 沒發滿七塊');
        expect(seven.toSet().length, 7,
            reason: 'seed $seed 有重複:${seven.map((p) => p.name).join(' ')}');
      }
    });

    test('前兩塊一定不一樣', () {
      for (var seed = 0; seed < 20; seed++) {
        final two = firstPieces(2, seed: seed);
        expect(two[0], isNot(two[1]), reason: 'seed $seed 前兩塊一樣');
      }
    });

    test('十四塊裡每種各兩次', () {
      final all = firstPieces(14, seed: 7);
      for (final piece in Tetromino.values) {
        expect(all.where((p) => p == piece).length, 2,
            reason: '${piece.name} 出現次數不對');
      }
    });
  });

  group('消行與結束', () {
    test('整列填滿就消掉並得分', () {
      final tetris = TetrisGame(
          columns: 4, rows: 8, fallSeconds: 1.0, random: math.Random(1));
      expect(tetris.score, 0);
      var guard = 0;
      while (tetris.score == 0 && !tetris.isOver && guard++ < 200) {
        tetris.update(20);
      }
      expect(tetris.isOver || tetris.score > 0, isTrue);
    });

    test('消行時會先演動畫,演完才真的拿掉那一列', () {
      final tetris = TetrisGame(
          columns: 4, rows: 8, fallSeconds: 0.1, random: math.Random(1));
      var guard = 0;
      while (!tetris.isClearing && !tetris.isOver && guard++ < 2000) {
        tetris.update(0.05);
      }
      expect(tetris.isClearing, isTrue, reason: '應該要有整列被填滿');
      expect(tetris.clearingRows, isNotEmpty);
      expect(tetris.score, greaterThan(0), reason: '分數馬上加,不用等動畫');

      final row = tetris.clearingRows.first;
      expect(
          List.generate(tetris.columns, (cell) => tetris.settledAt(cell, row)).every((x) => x != null),
          isTrue,
          reason: '動畫還沒演完,那一列不該先消失');

      tetris.update(TetrisGame.clearSeconds + 0.01);
      expect(tetris.isClearing, isFalse);
      expect(tetris.clearProgress, 0);
    });

    test('動畫期間方塊不會繼續往下掉', () {
      final tetris = TetrisGame(
          columns: 4, rows: 8, fallSeconds: 0.1, random: math.Random(1));
      var guard = 0;
      while (!tetris.isClearing && !tetris.isOver && guard++ < 2000) {
        tetris.update(0.05);
      }
      expect(tetris.isClearing, isTrue);
      final before = tetris.pieceCount;
      tetris.update(0.1);
      expect(tetris.pieceCount, before, reason: '凍住的時候不該發新的一塊');
    });

    List<String> boardRows(TetrisGame tetris) => [
          for (var r = 0; r < tetris.rows; r++)
            [for (var cell = 0; cell < tetris.columns; cell++) tetris.settledAt(cell, r) == null ? '.' : '#']
                .join()
        ];

    void dropUntilClearing(TetrisGame tetris) {
      var guard = 0;
      while (!tetris.isClearing && !tetris.isOver && guard++ < 2000) {
        tetris.update(0.05);
      }
    }

    bool noFloating(TetrisGame tetris) {
      for (var r = 0; r < tetris.rows - 1; r++) {
        for (var cell = 0; cell < tetris.columns; cell++) {
          if (tetris.settledAt(cell, r) != null && tetris.settledAt(cell, r + 1) == null) {
            return false;
          }
        }
      }
      return true;
    }

    int cellCount(TetrisGame tetris) =>
        boardRows(tetris).join().split('').where((x) => x == '#').length;

    double fallTime(TetrisGame tetris) => (tetris.fallingCells
                .map((cell) => cell.toRow - cell.fromRow)
                .reduce(math.max) *
            TetrisGame.fallRowSeconds)
        .clamp(TetrisGame.fallMinSeconds, TetrisGame.fallMaxSeconds);

    void finishFall(TetrisGame tetris) {
      if (tetris.isFalling) {
        tetris.update(TetrisGame.fallMaxSeconds + TetrisGame.settleSeconds + 0.01);
      }
    }

    test('一次消好幾列(含不相鄰的):只拿掉滿的那幾列,剩下的每一格各自掉到底', () {
      final tetris = TetrisGame(
          columns: 6, rows: 8, fallSeconds: 0.1, random: math.Random(1))
        ..debugSetBoard([
          '######',
          '#.....',
          '######',
          '######',
        ]);
      dropUntilClearing(tetris);
      expect(tetris.clearingRows.toSet(), {4, 6, 7});
      expect(tetris.lines, 3);
      final remaining = cellCount(tetris) - 3 * tetris.columns;

      tetris.update(TetrisGame.clearSeconds + 0.01);
      expect(tetris.isClearing, isFalse);
      expect(cellCount(tetris), remaining, reason: '只拿掉滿的那三列');
      expect(tetris.settledAt(0, 7), isNotNull, reason: '夾在中間那一格要掉到最底下');
      expect(noFloating(tetris), isTrue, reason: '${boardRows(tetris)}');
      expect(boardRows(tetris).where((row) => !row.contains('.')), isEmpty,
          reason: '滿的列不該留在盤面上');
    });

    test('掉下來又湊滿一列:接著再消一輪,每一輪各自算分', () {
      final tetris = TetrisGame(
          columns: 6, rows: 8, fallSeconds: 0.1, random: math.Random(1))
        ..debugSetBoard([
          '#.....',
          '######',
          '.#####',
        ]);
      dropUntilClearing(tetris);
      expect(tetris.clearingRows, [6]);
      expect(tetris.score, 100);
      final pieces = tetris.pieceCount;

      tetris.update(TetrisGame.clearSeconds + 0.01);
      expect(tetris.isClearing, isFalse, reason: '先演掉落,還不能閃下一輪');
      expect(tetris.isFalling, isTrue);

      tetris.update(fallTime(tetris));
      expect(tetris.isFalling, isTrue, reason: '滑完還要停一下');
      expect(tetris.isClearing, isFalse);
      tetris.update(TetrisGame.settleSeconds + 0.001);
      expect(tetris.isFalling, isFalse);
      expect(tetris.isClearing, isTrue, reason: '掉下來又滿了,要再消一輪');
      expect(tetris.clearingRows, [7]);
      expect(tetris.lines, 2);
      expect(tetris.score, 200, reason: '每一輪各消一列,各 100 分');
      expect(tetris.activeCells, isEmpty);
      expect(tetris.pieceCount, pieces, reason: '連鎖消完之前不發新的一塊');

      tetris.update(TetrisGame.clearSeconds + 0.01);
      finishFall(tetris);
      expect(tetris.isClearing, isFalse);
      expect(tetris.isFalling, isFalse);
      expect(tetris.pieceCount, pieces + 1);
      expect(noFloating(tetris), isTrue, reason: '${boardRows(tetris)}');
    });

    test('只消一列、上面沒有懸空:上面的格子也要演掉落,不會直接跳下去', () {
      final tetris = TetrisGame(
          columns: 6, rows: 8, fallSeconds: 0.1, random: math.Random(1))
        ..debugSetBoard([
          '#.....',
          '######',
        ]);
      dropUntilClearing(tetris);
      expect(tetris.clearingRows, [7]);

      tetris.update(TetrisGame.clearSeconds + 0.01);
      expect(tetris.isFalling, isTrue);
      final corner =
          tetris.fallingCells.where((cell) => cell.col == 0 && cell.fromRow == 6).single;
      expect(corner.toRow, 7, reason: '左下角那格往下一格');
      expect(corner.row, 6.0, reason: '剛開始還在原位');
      expect(tetris.settledAt(0, 7), isNotNull, reason: '盤面已經放在終點');
    });

    test('掉落期間:不發新的一塊、不能移動旋轉,演完才發', () {
      final tetris = TetrisGame(
          columns: 6, rows: 8, fallSeconds: 0.1, random: math.Random(1))
        ..debugSetBoard(['######']);
      dropUntilClearing(tetris);
      final pieces = tetris.pieceCount;
      tetris.update(TetrisGame.clearSeconds + 0.01);
      expect(tetris.isFalling, isTrue, reason: '落地那塊在消掉的那列上面,要往下掉');
      expect(tetris.activeCells, isEmpty);

      final before = boardRows(tetris);
      tetris
        ..moveLeft()
        ..moveRight()
        ..rotate()
        ..moveDown()
        ..update(fallTime(tetris) * 0.5);
      expect(boardRows(tetris), before);
      expect(tetris.activeCells, isEmpty);
      expect(tetris.pieceCount, pieces);

      tetris.update(fallTime(tetris));
      expect(tetris.isFalling, isFalse, reason: '沒有又湊滿,滑完不用停');
      expect(tetris.pieceCount, pieces + 1);
      expect(tetris.activeCells, isNotEmpty);
    });

    test('掉落的位置:一起開始、越掉越快、掉得近的先落地,最後停在終點', () {
      final tetris = TetrisGame(
          columns: 6, rows: 8, fallSeconds: 0.1, random: math.Random(1))
        ..debugSetBoard([
          '.#....',
          '......',
          '#.....',
          '######',
        ]);
      dropUntilClearing(tetris);
      tetris.update(TetrisGame.clearSeconds + 0.01);
      final total = fallTime(tetris);
      final farthest =
          tetris.fallingCells.map((cell) => cell.toRow - cell.fromRow).reduce(math.max);
      expect(farthest, greaterThanOrEqualTo(3));

      ({int col, int fromRow}) key(FallingCell cell) =>
          (col: cell.col, fromRow: cell.fromRow);
      final near = key(tetris.fallingCells.firstWhere((cell) => cell.toRow - cell.fromRow == 1));
      final far =
          key(tetris.fallingCells.firstWhere((cell) => cell.toRow - cell.fromRow == farthest));
      FallingCell find(({int col, int fromRow}) wanted) =>
          tetris.fallingCells.firstWhere((cell) => key(cell) == wanted);

      expect(tetris.fallingCells.every((cell) => cell.row == cell.fromRow), isTrue);

      tetris.update(total * 0.1);
      final moved = [for (final cell in tetris.fallingCells) cell.row - cell.fromRow];
      expect(moved.reduce(math.max) - moved.reduce(math.min), lessThan(1e-9));
      expect(moved.first, greaterThan(0));

      tetris.update(total * 0.4);
      final half = find(far);
      expect(half.row - half.fromRow, lessThan(farthest / 2));

      tetris.update(total * 0.2);
      expect(find(near).row, find(near).toRow);
      expect(find(far).row, lessThan(find(far).toRow));

      tetris.update(total * 0.3 - 0.001);
      expect(tetris.isFalling, isTrue);
      expect(tetris.fallingCells.every((cell) => (cell.row - cell.toRow).abs() < 0.05), isTrue);
    });

    test('消行動畫期間:落地那塊不再顯示,也不能移動、旋轉', () {
      final tetris = TetrisGame(
          columns: 6, rows: 8, fallSeconds: 0.1, random: math.Random(1))
        ..debugSetBoard(['######']);
      dropUntilClearing(tetris);
      expect(tetris.isClearing, isTrue);
      expect(tetris.activeCells, isEmpty, reason: '那一塊已經畫在盤面上了');

      final before = boardRows(tetris);
      tetris
        ..moveLeft()
        ..moveRight()
        ..rotate()
        ..moveDown();
      expect(boardRows(tetris), before);
      expect(tetris.activeCells, isEmpty);

      tetris.update(TetrisGame.clearSeconds + 0.01);
      finishFall(tetris);
      expect(tetris.activeCells, isNotEmpty, reason: '演完才發新的一塊');
    });

    test('堆到頂就結束', () {
      final tetris = game(rows: 6, fallSeconds: 1.0);
      var guard = 0;
      while (!tetris.isOver && guard++ < 500) {
        tetris.update(20);
      }
      expect(tetris.isOver, isTrue, reason: '一直不動最後一定會堆到頂');
    });

    test('結束之後就不再接受操作', () {
      final tetris = game(rows: 6, fallSeconds: 1.0);
      var guard = 0;
      while (!tetris.isOver && guard++ < 500) {
        tetris.update(20);
      }
      final before = tetris.activeCells.toList();
      tetris
        ..moveLeft()
        ..moveRight()
        ..rotate()
        ..moveDown();
      tetris.update(10);
      expect(tetris.activeCells, before);
    });
  });
}
