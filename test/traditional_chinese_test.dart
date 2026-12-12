import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/text/traditional_chinese.dart';

void main() {
  test('11/16 實機語音漏轉的字:輩、灣、然後、用於', () {
    expect(
      TraditionalChinese.convert('画一张长辈用于说早安的图然后地点是台湾'),
      '畫一張長輩用於說早安的圖然後地點是台灣',
    );
  });

  test('着一律換成台灣用的著', () {
    expect(TraditionalChinese.convert('有着花草，骑着筋斗云'), '有著花草，騎著筋斗雲');
  });

  test('后、于、云單字不換(皇后、姓于、人云亦云)', () {
    expect(TraditionalChinese.convert('皇后'), '皇后');
    expect(TraditionalChinese.convert('于先生'), '于先生');
    expect(TraditionalChinese.convert('人云亦云'), '人云亦云');
  });

  test('11/16 實機:白云、天上的云', () {
    expect(TraditionalChinese.convert('晴朗的天空然后有白云'), '晴朗的天空然後有白雲');
    expect(TraditionalChinese.convert('天上的云和一朵云'), '天上的雲和一朵雲');
    expect(TraditionalChinese.convert('乌云'), '烏雲');
  });

  test('一對多看詞組:頭髮、複習、日曆、沖水、一隻、這裡、乾淨、麵包', () {
    expect(TraditionalChinese.convert('头发'), '頭髮');
    expect(TraditionalChinese.convert('发现'), '發現');
    expect(TraditionalChinese.convert('复习'), '複習');
    expect(TraditionalChinese.convert('日历'), '日曆');
    expect(TraditionalChinese.convert('冲水'), '沖水');
    expect(TraditionalChinese.convert('一只猫'), '一隻貓');
    expect(TraditionalChinese.convert('这里很干净'), '這裡很乾淨');
    expect(TraditionalChinese.convert('面包'), '麵包');
  });

  test('台灣慣用:台、鍊;原本就是繁體的字不動', () {
    expect(TraditionalChinese.convert('台湾的项链'), '台灣的項鍊');
    expect(TraditionalChinese.convert('游泳'), '游泳');
    expect(TraditionalChinese.convert('灶脚'), '灶腳');
    expect(TraditionalChinese.convert('健口操，晴朗的天空。'), '健口操，晴朗的天空。');
  });
}
