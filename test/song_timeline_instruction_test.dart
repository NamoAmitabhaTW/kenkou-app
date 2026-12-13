import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/motion.dart';

void main() {
  group('大字顯示', () {
    final timeline = SongTimeline.fromMap({
      'id': 'sample',
      'title': '範例',
      'duration': 20,
      'voices': [
        {'at': 1, 'clip': 'v13'},
        {'at': 4, 'clip': 'v14'},
        {'at': 12, 'clip': 'v16'},
        {'at': 15, 'clip': 'v23', 'show': '平平安安一級棒'},
      ],
      'cues': [
        {'move': 'raiseLeft', 'start': 4, 'end': 10, 'kind': 'once', 'text': '舉左手'},
      ],
    });

    test('還沒播口令前沒有文字，由畫面顯示預設', () {
      expect(timeline.instructionAt(0.5), isNull);
    });

    test('動作進行中顯示動作；沒有動作時顯示最近一句口令', () {
      expect(timeline.instructionAt(2), '準備好了嗎？跟著音樂動一動');
      expect(timeline.instructionAt(6), '舉左手');
      expect(timeline.instructionAt(13), '放下來');
    });

    test('口令有 show 時顯示 show', () {
      expect(timeline.instructionAt(18), '平平安安一級棒');
    });

    test('show 不可空白', () {
      expect(
        () => SongVoice.fromMap({'at': 1, 'clip': 'v23', 'show': ' '}),
        throwsFormatException,
      );
    });
  });
}
