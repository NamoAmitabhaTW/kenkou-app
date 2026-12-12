import 'dart:math' as math;

import '../../../core/voice/syllable.dart';

const kBoardSize = 7.0;

const kTokenSize = 0.9;

const kSyllablesPerStep = 6;

const kMaxSyllables = 6;

const kRecordSeconds = 5;

const kMinPlayers = 2;
const kMaxPlayers = 6;

const kTokenNames = ['豬八戒', '無敵鐵金剛', '龍', '櫻木花道', '美少女戰士', '小甜甜'];

String tokenAsset(int number) => 'assets/angpiau/token$number.png';

enum Heading {
  up(0, -1, Syllable.ra, '往上'),
  left(-1, 0, Syllable.pa, '往左'),
  right(1, 0, Syllable.ta, '往右'),
  down(0, 1, Syllable.ka, '往下');

  const Heading(this.dx, this.dy, this.syllable, this.label);

  final int dx;
  final int dy;
  final Syllable syllable;
  final String label;

  static Heading of(Syllable syllable) =>
      values.firstWhere((heading) => heading.syllable == syllable);
}

typedef Spot = ({double x, double y});

double _distance(Spot from, Spot to) => math.sqrt(_square(from.x - to.x) + _square(from.y - to.y));

double _square(double value) => value * value;

const _near = kTokenSize / 2;
const _far = kBoardSize - kTokenSize / 2;

Spot _edge(double x, double y) => (x: _near + x * (_far - _near), y: _near + y * (_far - _near));

List<Spot> startPositions(int count) => switch (count) {
  2 => [_edge(.5, 0), _edge(.5, 1)],
  3 => [_edge(.5, 0), _edge(1, 1), _edge(0, 1)],
  4 => [_edge(.5, 0), _edge(1, .5), _edge(.5, 1), _edge(0, .5)],
  5 => [_edge(.5, 0), _edge(1, .39), _edge(.82, 1), _edge(.18, 1), _edge(0, .39)],
  _ => [
    for (final (x, y) in [(.5, 0.0), (1.0, .2257), (1.0, .7743), (.5, 1.0), (0.0, .7743), (0.0, .2257)])
      _edge(x, y),
  ],
};

class Player {
  Player({required this.number, required this.name, required this.spot});

  final int number;
  final String name;
  Spot spot;

  int? outOrder;

  int captures = 0;

  bool get alive => outOrder == null;

  String get label => name.isEmpty ? '$number號' : '$number號 $name';
}

class VoiceMove {
  const VoiceMove({required this.heard, required this.dx, required this.dy});

  factory VoiceMove.of(List<Syllable> heard) {
    final counted = heard.take(kMaxSyllables).toList();
    var dx = 0;
    var dy = 0;
    for (final syllable in counted) {
      final heading = Heading.of(syllable);
      dx += heading.dx;
      dy += heading.dy;
    }
    return VoiceMove(heard: counted, dx: dx / kSyllablesPerStep, dy: dy / kSyllablesPerStep);
  }

  final List<Syllable> heard;
  final double dx;
  final double dy;

  bool get isEmpty => heard.isEmpty;
}

class MovePlan {
  const MovePlan({required this.start, required this.end, this.target, this.blocked = const []});

  final Spot start;

  final Spot end;

  final Player? target;

  final List<Heading> blocked;

  double get distance => _distance(start, end);

  bool get stays => distance < 1e-6;
}

class AngpiauGame {
  AngpiauGame({required List<String> names, math.Random? random})
    : assert(names.length >= kMinPlayers && names.length <= kMaxPlayers) {
    final spots = startPositions(names.length);
    players = [
      for (var i = 0; i < names.length; i++)
        Player(number: i + 1, name: names[i], spot: spots[i]),
    ];
    order = [...players]..shuffle(random ?? math.Random());
  }

  late final List<Player> players;

  late final List<Player> order;

  int _turn = 0;
  int _outCount = 0;

  Player get current => order[_turn];

  List<Player> get alive => [for (final player in order) if (player.alive) player];

  bool get finished => alive.length <= 1;

  MovePlan plan(VoiceMove move) {
    final start = current.spot;
    final dx = (start.x + move.dx).clamp(_near, _far) - start.x;
    final dy = (start.y + move.dy).clamp(_near, _far) - start.y;
    final blocked = [
      if (move.dx != 0 && dx.abs() < 1e-9) move.dx < 0 ? Heading.left : Heading.right,
      if (move.dy != 0 && dy.abs() < 1e-9) move.dy < 0 ? Heading.up : Heading.down,
    ];

    Player? target;
    var first = double.infinity;
    for (final player in players) {
      if (!player.alive || player == current) continue;
      final hit = _touchAt(start, dx, dy, player.spot);
      if (hit != null && hit < first) {
        first = hit;
        target = player;
      }
    }
    if (target != null) return MovePlan(start: start, end: target.spot, target: target);
    return MovePlan(start: start, end: (x: start.x + dx, y: start.y + dy), blocked: blocked);
  }

  static double? _touchAt(Spot start, double dx, double dy, Spot other) {
    final offsetX = start.x - other.x;
    final offsetY = start.y - other.y;
    final directionSquared = dx * dx + dy * dy;
    if (directionSquared == 0) return null;
    final crossTerm = 2 * (offsetX * dx + offsetY * dy);
    final gapSquared = offsetX * offsetX + offsetY * offsetY - kTokenSize * kTokenSize;
    final discriminant = crossTerm * crossTerm - 4 * directionSquared * gapSquared;
    if (discriminant < 0) return null;
    final touchFraction = (-crossTerm - math.sqrt(discriminant)) / (2 * directionSquared);
    return touchFraction >= 0 && touchFraction <= 1 ? touchFraction : null;
  }

  void apply(MovePlan plan) {
    current.spot = plan.end;
    final target = plan.target;
    if (target != null) {
      target.outOrder = ++_outCount;
      current.captures++;
    }
    if (!finished) _advance();
  }

  void _advance() {
    do {
      _turn = (_turn + 1) % order.length;
    } while (!order[_turn].alive);
  }

  List<Player> get ranking => [...players]..sort((a, b) {
    final byCaptures = b.captures.compareTo(a.captures);
    if (byCaptures != 0) return byCaptures;
    final outA = a.outOrder ?? players.length + 1;
    final outB = b.outOrder ?? players.length + 1;
    return outB.compareTo(outA);
  });
}
