import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/motion_safety.dart';

void main() {
  test('椅子的提醒不寫輪子', () {
    expect(MotionSafety.chair, '坐在穩固的椅子上');
  });

  test('暖身的坐姿提醒寫平板或手機', () {
    expect(MotionSafety.seat(tablet: true), '坐穩、背靠椅子，平板放在一個手臂遠');
    expect(MotionSafety.seat(tablet: false), '坐穩、背靠椅子，手機放在一個手臂遠');
  });
}
