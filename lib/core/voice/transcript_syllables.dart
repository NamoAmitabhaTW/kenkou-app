import 'syllable.dart';

const kSyllableByCharacter = <String, Syllable>{
  '怕': Syllable.pa, '帕': Syllable.pa, '啪': Syllable.pa, '趴': Syllable.pa,
  '爬': Syllable.pa, '八': Syllable.pa, '巴': Syllable.pa, '吧': Syllable.pa,
  '爸': Syllable.pa, '把': Syllable.pa, '拔': Syllable.pa, '霸': Syllable.pa,
  '叭': Syllable.pa, '芭': Syllable.pa, '疤': Syllable.pa, '琶': Syllable.pa,
  '8': Syllable.pa, '８': Syllable.pa,
  '踏': Syllable.ta, '塔': Syllable.ta, '他': Syllable.ta, '她': Syllable.ta,
  '它': Syllable.ta, '牠': Syllable.ta, '塌': Syllable.ta, '榻': Syllable.ta,
  '大': Syllable.ta, '打': Syllable.ta, '搭': Syllable.ta, '達': Syllable.ta,
  '答': Syllable.ta, '噠': Syllable.ta,
  '探': Syllable.ta, '嘆': Syllable.ta, '叹': Syllable.ta,
  '太': Syllable.ta, '遢': Syllable.ta,
  '卡': Syllable.ka, '咖': Syllable.ka, '咔': Syllable.ka, '喀': Syllable.ka,
  '嘎': Syllable.ka, '尬': Syllable.ka, '噶': Syllable.ka,
  '啦': Syllable.ra, '拉': Syllable.ra, '辣': Syllable.ra, '喇': Syllable.ra,
  '臘': Syllable.ra, '蠟': Syllable.ra, '垃': Syllable.ra, '那': Syllable.ra,
  '娜': Syllable.ra, '腊': Syllable.ra,
};

class HeardSyllable {
  const HeardSyllable(this.syllable, this.char);
  final Syllable syllable;
  final String char;

  @override
  bool operator ==(Object other) =>
      other is HeardSyllable && other.syllable == syllable && other.char == char;

  @override
  int get hashCode => Object.hash(syllable, char);

  @override
  String toString() => '${syllable.name}($char)';
}

class TranscriptSyllableParser {
  TranscriptSyllableParser({this.requireStable = false});

  final bool requireStable;

  static final _separator = RegExp(r'[\s，。！？、,.!?；;：:…·\-—]');

  int _consumed = 0;

  List<Syllable>? _previous;

  List<HeardSyllable> consume(String transcript, {required bool isFinal}) {
    final heard = <HeardSyllable>[];
    var valid = true;
    for (final rune in transcript.replaceAll(_separator, '').runes) {
      final char = String.fromCharCode(rune);
      final syllable = kSyllableByCharacter[char];
      if (syllable == null) {
        valid = false;
        break;
      }
      heard.add(HeardSyllable(syllable, char));
    }
    if (!valid) {
      if (isFinal) _reset();
      return const [];
    }
    var ready = heard.length;
    if (requireStable && !isFinal) {
      final previous = _previous ?? const [];
      ready = 0;
      while (ready < heard.length &&
          ready < previous.length &&
          heard[ready].syllable == previous[ready]) {
        ready++;
      }
      _previous = [for (final item in heard) item.syllable];
    }
    final fresh = ready > _consumed
        ? heard.sublist(_consumed, ready)
        : const <HeardSyllable>[];
    if (ready > _consumed) _consumed = ready;
    if (isFinal) _reset();
    return fresh;
  }

  void reset() => _reset();

  void _reset() {
    _consumed = 0;
    _previous = null;
  }
}
