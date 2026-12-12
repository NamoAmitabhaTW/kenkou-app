import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/phrase_text.dart';

double _width(String text) => text.length.toDouble();

void main() {
  group('片語分行', () {
    test('依標點切片語，標點留在片語尾巴', () {
      expect(splitPhrases('先放鬆肩膀和脖子，再一起做健口操。'), [
        '先放鬆肩膀和脖子，',
        '再一起做健口操。',
      ]);
      expect(splitPhrases('拍手、拍手、拍拍手'), ['拍手、', '拍手、', '拍拍手']);
      expect(splitPhrases('舉左手'), ['舉左手']);
      expect(splitPhrases('答題影片已存到「影片記錄」'), ['答題影片已存到', '「影片記錄」']);
    });

    test('放不下時以片語為單位換行，不在片語中間斷', () {
      expect(
        packPhrases(splitPhrases('先放鬆肩膀和脖子，再一起做健口操。'), 12, _width),
        ['先放鬆肩膀和脖子，', '再一起做健口操。'],
      );
      expect(
        packPhrases(splitPhrases('右手舉高高，身體往左彎'), 8, _width),
        ['右手舉高高，', '身體往左彎'],
      );
      expect(
        packPhrases(splitPhrases('拍手、拍手、拍拍手'), 6, _width),
        ['拍手、拍手、', '拍拍手'],
      );
      expect(packPhrases(splitPhrases('輕鬆坐好，跟著音樂'), 20, _width), [
        '輕鬆坐好，跟著音樂',
      ]);
    });

    test('單一片語太長時縮小字級，不在片語中間斷', () {
      final layout = layoutPhrases(
        '請坐好，肩膀和雙手放進畫面',
        8,
        (text, scale) => text.length * scale,
      );
      expect(layout.text, '請坐好，\n肩膀和雙手放進畫面');
      expect(layout.scale, lessThan(1));
      expect('肩膀和雙手放進畫面'.length * layout.scale, lessThanOrEqualTo(8));
    });

    testWidgets('畫面上的文字照片語換行', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Center(
            child: SizedBox(
              width: 260,
              child: PhraseText(
                '先放鬆肩膀和脖子，再一起做健口操。',
                style: TextStyle(fontSize: 24),
              ),
            ),
          ),
        ),
      );
      final text = tester.widget<Text>(find.byType(Text));
      expect(text.data, '先放鬆肩膀和脖子，\n再一起做健口操。');
    });
  });
}
