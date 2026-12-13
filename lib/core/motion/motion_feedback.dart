import 'move_result.dart';

class MotionFeedbackObservation {
  const MotionFeedbackObservation({
    required this.result,
    required this.shouldersVisible,
  });

  final MoveResult? result;
  final bool shouldersVisible;
}

String motionFeedbackMessage({
  required bool hasCue,
  required Iterable<MotionFeedbackObservation> people,
}) {
  if (!hasCue) return '慢慢來，做得到多少都很好';
  final visible = people.toList();
  if (visible.isEmpty) return '請回到畫面裡';
  final unclear = visible.where(
    (person) =>
        person.result == null || person.result!.status == MoveStatus.unclear,
  );
  if (unclear.any((person) => person.shouldersVisible && person.result != null)) {
    return '手要留在畫面裡';
  }
  if (unclear.isNotEmpty) return '慢慢做，別勉強';
  if (visible.any((person) {
    final result = person.result!;
    return result.status != MoveStatus.achieved &&
        result.progress >= 0.5 &&
        result.progress <= 1;
  })) {
    return '再一點點';
  }
  return '慢慢做，別勉強';
}
