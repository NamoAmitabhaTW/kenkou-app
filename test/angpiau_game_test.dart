import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/voice/syllable.dart';
import 'package:futuremode2026/features/angpiau/domain/angpiau_game.dart';

double dist(Spot a, Spot b) => math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));

List<Syllable> say(Syllable syllable, int count) => List.filled(count, syllable);

Matcher near(Spot spot) => predicate<Spot>(
  (s) => (s.x - spot.x).abs() < 1e-9 && (s.y - spot.y).abs() < 1e-9,
  '約 $spot',
);

void main() {
  const tokenRadius = kTokenSize / 2;
  const maxStep = kMaxSyllables / kSyllablesPerStep;

  group('起始位置', () {
    for (var playerCount = kMinPlayers; playerCount <= kMaxPlayers; playerCount++) {
      test('$playerCount 人:都在四周,任兩張隔超過「最多走的距離＋直徑」(第一回合碰不到)', () {
        final spots = startPositions(playerCount);
        expect(spots, hasLength(playerCount));
        for (final spot in spots) {
          final edge = [spot.x, spot.y].any((coordinate) => (coordinate - tokenRadius).abs() < 1e-9 || (coordinate - (kBoardSize - tokenRadius)).abs() < 1e-9);
          expect(edge, isTrue, reason: '$spot 不在四周');
          expect(spot.x, inInclusiveRange(tokenRadius, kBoardSize - tokenRadius));
          expect(spot.y, inInclusiveRange(tokenRadius, kBoardSize - tokenRadius));
        }
        for (var i = 0; i < playerCount; i++) {
          for (var j = i + 1; j < playerCount; j++) {
            expect(dist(spots[i], spots[j]), greaterThan(maxStep + kTokenSize), reason: '${spots[i]} ${spots[j]}');
          }
        }
      });
    }

    test('2 人上下對面', () {
      expect(startPositions(2), [(x: 3.5, y: tokenRadius), (x: 3.5, y: kBoardSize - tokenRadius)]);
    });
  });

  group('念的音換算成位移', () {
    test('6 聲 1 格,上下、左右各自抵消', () {
      final move = VoiceMove.of([...say(Syllable.pa, 2), ...say(Syllable.ta, 1), ...say(Syllable.ka, 3)]);
      expect(move.dx, closeTo(-1 / 6, 1e-9));
      expect(move.dy, closeTo(0.5, 1e-9));
    });

    test('只算前 $kMaxSyllables 聲', () {
      final move = VoiceMove.of([...say(Syllable.ra, kMaxSyllables + 3), ...say(Syllable.ta, 6)]);
      expect(move.heard, hasLength(kMaxSyllables));
      expect(move.dx, 0);
      expect(move.dy, closeTo(-maxStep, 1e-9));
    });

    test('沒聽到', () {
      expect(VoiceMove.of(const []).isEmpty, isTrue);
    });
  });

  AngpiauGame gameStartingWith(int number, int players) {
    for (var seed = 0; ; seed++) {
      final game = AngpiauGame(names: List.filled(players, ''), random: math.Random(seed));
      if (game.current.number == number) return game;
    }
  }

  group('移動', () {
    test('直直滑到終點,最多 1 格', () {
      final game = gameStartingWith(1, 2);
      final plan = game.plan(VoiceMove.of([...say(Syllable.ka, 4), ...say(Syllable.ta, 2)]));
      expect(plan.end, near((x: 3.5 + 1 / 3, y: tokenRadius + 2 / 3)));
      expect(plan.target, isNull);
      expect(plan.stays, isFalse);
      expect(game.plan(VoiceMove.of(say(Syllable.ka, 6))).end, near((x: 3.5, y: tokenRadius + 1)));
    });

    test('貼著上邊念「怕怕怕啦啦啦」:往上出界的不算,往左滑半格', () {
      final game = gameStartingWith(1, 2);
      final plan = game.plan(VoiceMove.of([...say(Syllable.pa, 3), ...say(Syllable.ra, 3)]));
      expect(plan.end, near((x: 3.0, y: tokenRadius)));
      expect(plan.stays, isFalse);
    });

    test('只往已經貼著的邊走:停在原地,回報被擋的方向', () {
      final game = gameStartingWith(1, 2);
      final up = game.plan(VoiceMove.of(say(Syllable.ra, 3)));
      expect(up.stays, isTrue);
      expect(up.blocked, [Heading.up]);
      final p1 = game.current;
      p1.spot = (x: kBoardSize - tokenRadius, y: tokenRadius);
      final corner = game.plan(VoiceMove.of([...say(Syllable.ra, 2), ...say(Syllable.ta, 3)]));
      expect(corner.stays, isTrue);
      expect(corner.blocked, [Heading.right, Heading.up]);
    });

    test('出界的部分不算:只走到邊', () {
      final game = gameStartingWith(1, 2);
      final p1 = game.current;
      p1.spot = (x: kBoardSize - tokenRadius - 0.25, y: 3);
      expect(game.plan(VoiceMove.of(say(Syllable.ta, 6))).end, near((x: kBoardSize - tokenRadius, y: 3)));
      final diagonal = game.plan(VoiceMove.of([...say(Syllable.ta, 3), ...say(Syllable.ka, 3)]));
      expect(diagonal.end, near((x: kBoardSize - tokenRadius, y: 3.5)));
      expect(diagonal.stays, isFalse);
    });

    test('一樣多的抵消:停在原地,沒有被擋的方向', () {
      final game = gameStartingWith(1, 2);
      final plan = game.plan(VoiceMove.of([...say(Syllable.pa, 3), ...say(Syllable.ta, 3)]));
      expect(plan.stays, isTrue);
      expect(plan.blocked, isEmpty);
    });

    test('邊緣碰到就算:停在他的圓心蓋住他,他出局、換人時跳過', () {
      final game = gameStartingWith(1, 3);
      final first = game.current;
      final victim = game.order.firstWhere((player) => player != first);
      first.spot = (x: 3, y: 1);
      victim.spot = (x: 3.8, y: 2.3);
      expect(game.plan(VoiceMove.of(say(Syllable.ka, 3))).target, isNull, reason: '走半格還碰不到');
      final plan = game.plan(VoiceMove.of(say(Syllable.ka, 6)));
      expect(plan.target, victim);
      game.apply(plan);
      expect(first.spot, victim.spot);
      expect(victim.alive, isFalse);
      expect(victim.outOrder, 1);
      expect(game.alive, hasLength(2));
      expect(game.current, isNot(victim));
      expect(game.current, isNot(first));
    });

    test('差一點沒碰到就不算', () {
      final game = gameStartingWith(1, 3);
      final first = game.current;
      final other = game.order.firstWhere((player) => player != first);
      first.spot = (x: 3, y: 1);
      other.spot = (x: 3.95, y: 2);
      final plan = game.plan(VoiceMove.of(say(Syllable.ka, 6)));
      expect(plan.target, isNull);
      expect(plan.end, near((x: 3, y: 2)));
    });

    test('路線上有兩個人,先碰到的那個', () {
      final game = gameStartingWith(1, 3);
      final first = game.current;
      final others = game.order.where((player) => player != first).toList();
      first.spot = (x: 3, y: 1);
      others[0].spot = (x: 3, y: 2.6);
      others[1].spot = (x: 3, y: 1.95);
      expect(game.plan(VoiceMove.of(say(Syllable.ka, 6))).target, others[1]);
    });

    test('剩一個人就結束,排名第一是他、越晚出局越前面', () {
      final game = gameStartingWith(1, 3);
      final byNumber = {for (final player in game.players) player.number: player};
      byNumber[2]!.spot = (x: 3.5, y: 2);
      game.apply(game.plan(VoiceMove.of(say(Syllable.ka, 6))));
      while (game.current != byNumber[1]) {
        game.apply(game.plan(VoiceMove.of(const [])));
      }
      byNumber[3]!.spot = (x: 3.5, y: 3.5);
      game.apply(game.plan(VoiceMove.of(say(Syllable.ka, 6))));
      expect(game.finished, isTrue);
      expect(game.ranking.map((player) => player.number), [1, 3, 2]);
      expect(game.current, byNumber[1], reason: '結束後不換人');
    });
  });

  group('名次看壓住幾人', () {
    void capture(AngpiauGame game, Player who, Player victim) {
      while (game.current != who) {
        game.apply(game.plan(VoiceMove.of(const [])));
      }
      who.spot = (x: victim.spot.x, y: victim.spot.y - 1);
      final plan = game.plan(VoiceMove.of(say(Syllable.ka, 6)));
      expect(plan.target, victim);
      game.apply(plan);
    }

    test('壓住 2 人後被壓出局,還是第一名;都沒壓到的比出局順序', () {
      final game = gameStartingWith(1, 4);
      final byNumber = {for (final player in game.players) player.number: player};
      byNumber[2]!.spot = (x: 1, y: 3);
      byNumber[3]!.spot = (x: 5, y: 3);
      byNumber[4]!.spot = (x: 3, y: 5.5);
      capture(game, byNumber[1]!, byNumber[2]!);
      capture(game, byNumber[1]!, byNumber[3]!);
      capture(game, byNumber[4]!, byNumber[1]!);
      expect(game.finished, isTrue);
      expect(byNumber[1]!.captures, 2);
      expect(byNumber[4]!.captures, 1);
      expect(game.ranking.map((player) => player.number), [1, 4, 3, 2]);
    });

    test('壓住的人數一樣:還在場上的在前,接著越晚出局越前面', () {
      final game = gameStartingWith(1, 3);
      final byNumber = {for (final player in game.players) player.number: player};
      byNumber[2]!.spot = (x: 1, y: 3);
      byNumber[3]!.spot = (x: 5, y: 5);
      capture(game, byNumber[1]!, byNumber[2]!);
      capture(game, byNumber[3]!, byNumber[1]!);
      expect(game.finished, isTrue);
      expect(game.ranking.map((player) => player.number), [3, 1, 2]);
    });

    test('2 人:壓到就是第一名', () {
      final game = gameStartingWith(2, 2);
      final byNumber = {for (final player in game.players) player.number: player};
      capture(game, byNumber[2]!, byNumber[1]!);
      expect(game.finished, isTrue);
      expect(game.ranking.map((player) => player.number), [2, 1]);
    });
  });

  test('暱稱沒填顯示編號', () {
    final game = AngpiauGame(names: ['阿公', ''], random: math.Random(1));
    expect(game.players[0].label, '1號 阿公');
    expect(game.players[1].label, '2號');
  });
}
