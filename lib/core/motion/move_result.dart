import 'body_move.dart';

enum MoveStatus { achieved, notAchieved, unclear }

class MoveResult {
  const MoveResult({required this.status, required this.progress});

  final MoveStatus status;

  final double progress;
}

class PersonMotionResult {
  const PersonMotionResult({required this.moves, required this.clapCount});

  final Map<BodyMove, MoveResult> moves;
  final int clapCount;
}
