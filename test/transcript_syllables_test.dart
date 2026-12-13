import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/voice/syllable.dart';
import 'package:futuremode2026/core/voice/transcript_syllables.dart';

List<Syllable> syllables(List<HeardSyllable> heard) =>
    [for (final item in heard) item.syllable];

void main() {
  test('四個音照念的順序出來,標點、空白不影響', () {
    final parser = TranscriptSyllableParser();
    expect(syllables(parser.consume('怕、塔，卡 啦！', isFinal: true)),
        [Syllable.pa, Syllable.ta, Syllable.ka, Syllable.ra]);
    expect(syllables(parser.consume('帕他咖拉', isFinal: true)),
        [Syllable.pa, Syllable.ta, Syllable.ka, Syllable.ra]);
  });

  test('demo 真人錄音實際出現過的字都對得到', () {
    final cases = {
      '八': Syllable.pa,
      '帕': Syllable.pa,
      '他': Syllable.ta,
      '噠': Syllable.ta,
      '卡': Syllable.ka,
      '拉': Syllable.ra,
      '辣': Syllable.ra,
    };
    cases.forEach((char, expected) {
      expect(syllables(TranscriptSyllableParser().consume(char, isFinal: true)),
          [expected],
          reason: char);
    });
    expect(syllables(TranscriptSyllableParser().consume('88', isFinal: true)),
        [Syllable.pa, Syllable.pa]);
  });

  test('暫時結果改寫同一段:每個位置只送一次,定稿不重送', () {
    final parser = TranscriptSyllableParser();
    expect(syllables(parser.consume('怕', isFinal: false)), [Syllable.pa]);
    expect(parser.consume('怕', isFinal: false), isEmpty);
    expect(syllables(parser.consume('帕踏', isFinal: false)), [Syllable.ta]);
    expect(parser.consume('塔', isFinal: false), isEmpty);
    expect(parser.consume('塔卡', isFinal: false), isEmpty);
    expect(syllables(parser.consume('塔卡啦', isFinal: true)), [Syllable.ra]);
    expect(syllables(parser.consume('啦', isFinal: true)), [Syllable.ra]);
    expect(syllables(parser.consume('啦', isFinal: true)), [Syllable.ra]);
  });

  test('同樣的暫時結果接著定稿,不會重複', () {
    final parser = TranscriptSyllableParser();
    expect(syllables(parser.consume('卡卡', isFinal: false)),
        [Syllable.ka, Syllable.ka]);
    expect(parser.consume('卡卡。', isFinal: true), isEmpty);
    expect(syllables(parser.consume('卡', isFinal: false)), [Syllable.ka]);
  });

  test('一般說話、夾雜其他字的句子不算', () {
    final parser = TranscriptSyllableParser();
    for (final text in ['我怕了', '他說卡片', '咖啡', '大家好', '怕踏 hello', '卡🙂', '123', '']) {
      expect(parser.consume(text, isFinal: true), isEmpty, reason: text);
    }
    expect(syllables(parser.consume('卡', isFinal: false)), [Syllable.ka]);
    parser.reset();
    expect(syllables(parser.consume('卡', isFinal: false)), [Syllable.ka],
        reason: 'reset 之後從頭算');
  });

  test('送出來的字是模型實際寫的字', () {
    final heard = TranscriptSyllableParser().consume('八噠', isFinal: true);
    expect(heard, const [
      HeardSyllable(Syllable.pa, '八'),
      HeardSyllable(Syllable.ta, '噠'),
    ]);
  });

  test('評測對照表有的「琶」「腊」也對得到', () {
    expect(syllables(TranscriptSyllableParser().consume('琶腊', isFinal: true)),
        [Syllable.pa, Syllable.ra]);
  });

  test('iPad 實機短促的「踏」被寫成「探」「嘆」「叹」,也算踏', () {
    expect(syllables(TranscriptSyllableParser().consume('探嘆叹', isFinal: true)),
        [Syllable.ta, Syllable.ta, Syllable.ta]);
  });

  test('連念「踏」被寫成「太」「遢」,也算踏', () {
    expect(syllables(TranscriptSyllableParser().consume('他太遢', isFinal: true)),
        [Syllable.ta, Syllable.ta, Syllable.ta]);
  });

  group('遊戲:暫時結果要連續兩次同一個音才送', () {
    test('一聲「怕」暫時結果先猜「卡」:不會往下走,定稿時才送「怕」', () {
      final parser = TranscriptSyllableParser(requireStable: true);
      expect(parser.consume('卡。', isFinal: false), isEmpty);
      expect(parser.consume('帕。', isFinal: false), isEmpty);
      expect(syllables(parser.consume('怕。', isFinal: true)), [Syllable.pa]);
    });

    test('連念時,同一個位置連續兩次是同一個音(怕、帕算同一個)就送', () {
      final parser = TranscriptSyllableParser(requireStable: true);
      final got = <Syllable>[];
      for (final text in ['帕。', '帕。', 'Part。', '怕他。', '怕他。', '怕他卡。', '怕他卡。', '怕他卡拉。', '怕他卡娜。']) {
        got.addAll(syllables(parser.consume(text, isFinal: false)));
      }
      got.addAll(syllables(parser.consume('怕他卡啦。', isFinal: true)));
      expect(got, [Syllable.pa, Syllable.ta, Syllable.ka, Syllable.ra]);
    });

    test('定稿之後下一段從頭比對', () {
      final parser = TranscriptSyllableParser(requireStable: true);
      expect(syllables(parser.consume('怕', isFinal: true)), [Syllable.pa]);
      expect(parser.consume('踏', isFinal: false), isEmpty);
      expect(syllables(parser.consume('踏', isFinal: false)), [Syllable.ta]);
    });
  });
}
