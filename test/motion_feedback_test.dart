import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/move_result.dart';
import 'package:futuremode2026/core/motion/motion_feedback.dart';

MotionFeedbackObservation observation({
  MoveStatus status = MoveStatus.notAchieved,
  double progress = 0,
  bool shouldersVisible = true,
}) => MotionFeedbackObservation(
  result: MoveResult(status: status, progress: progress),
  shouldersVisible: shouldersVisible,
);

void main() {
  test('空拍保持鼓勵，有口令但沒有人時請他回到畫面', () {
    expect(motionFeedbackMessage(hasCue: false, people: []), '慢慢來，做得到多少都很好');
    expect(motionFeedbackMessage(hasCue: true, people: []), '請回到畫面裡');
  });

  test('看不清楚：手出了畫面才提醒；肩膀偶爾判不清楚不叫人坐遠', () {
    expect(
      motionFeedbackMessage(
        hasCue: true,
        people: [
          observation(status: MoveStatus.unclear, shouldersVisible: false),
        ],
      ),
      '慢慢做，別勉強',
    );
    expect(
      motionFeedbackMessage(
        hasCue: true,
        people: [observation(status: MoveStatus.unclear)],
      ),
      '手要留在畫面裡',
    );
    expect(
      motionFeedbackMessage(
        hasCue: true,
        people: [
          const MotionFeedbackObservation(
            result: null,
            shouldersVisible: false,
          ),
        ],
      ),
      '慢慢做，別勉強',
    );
  });

  test('進度一半到達標前才提示再一點點，做到不催促', () {
    for (final progress in [0.5, 0.75, 1.0]) {
      expect(
        motionFeedbackMessage(
          hasCue: true,
          people: [observation(progress: progress)],
        ),
        '再一點點',
      );
    }
    for (final person in [
      observation(progress: 0.49),
      observation(progress: 1.1),
      observation(status: MoveStatus.achieved, progress: 1),
    ]) {
      expect(motionFeedbackMessage(hasCue: true, people: [person]), '慢慢做，別勉強');
    }
  });

  test('兩人時先提醒看不清楚，沒有扣分或叉叉訊息', () {
    expect(
      motionFeedbackMessage(
        hasCue: true,
        people: [
          observation(progress: 0.8),
          observation(status: MoveStatus.unclear),
        ],
      ),
      '手要留在畫面裡',
    );
  });
}
