import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/live/live_cost.dart';

void main() {
  test('一輪的費用:輸入的文字、音訊,輸出的音訊、思考各自計價', () {
    final usd = LiveCost.turnUsd({
      'promptTokensDetails': [
        {'modality': 'TEXT', 'tokenCount': 1000000},
        {'modality': 'AUDIO', 'tokenCount': 1000000},
      ],
      'responseTokensDetails': [
        {'modality': 'AUDIO', 'tokenCount': 1000000},
      ],
      'thoughtsTokenCount': 1000000,
    });
    expect(usd, closeTo(0.75 + 3 + 12 + 4.5, 1e-9));
  });

  test('沒有明細的那一輪算 0,不會出錯', () {
    expect(LiveCost.turnUsd({'totalTokenCount': 120}), 0);
  });
}
