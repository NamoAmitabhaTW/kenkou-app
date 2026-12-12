import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/text/traditional_chinese.dart';
import 'package:futuremode2026/features/live_chat/domain/draw_activity.dart';

void main() {
  test('字幕的簡體字換成繁體', () {
    expect(Subtitles.clean('这个项链是谁给您的呢？'), '這個項鍊是誰給您的呢？');
    expect(TraditionalChinese.convert('阿嬤說，那時候'), '阿嬤說，那時候');
  });

  test('一字多對應的字不換,寧可留著也不要換錯', () {
    expect(TraditionalChinese.convert('公里、茶几、划船、游泳'), '公里、茶几、划船、游泳');
  });
}
