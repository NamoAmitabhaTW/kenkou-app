import 'traditional_chinese_data.dart';

abstract final class TraditionalChinese {
  static const _extraPhrases = {'的云': '的雲', '朵云': '朵雲'};

  static final Map<int, int> _chars = () {
    final map = <int, int>{};
    final runes = traditionalChars.runes.toList();
    for (var i = 0; i + 1 < runes.length; i += 2) {
      map[runes[i]] = runes[i + 1];
    }
    return map;
  }();

  static final Map<String, String> _phrases = () {
    final map = <String, String>{};
    for (final line in traditionalPhrases.split('\n')) {
      final space = line.indexOf(' ');
      if (space > 0) map[line.substring(0, space)] = line.substring(space + 1);
    }
    map.addAll(_extraPhrases);
    return map;
  }();

  static final int _maxPhrase = _phrases.keys.fold(
      0, (longest, phrase) => phrase.runes.length > longest ? phrase.runes.length : longest);

  static String convert(String text) {
    final runes = text.runes.toList();
    final out = StringBuffer();
    var i = 0;
    while (i < runes.length) {
      var matched = false;
      for (var length = _maxPhrase; length >= 2; length--) {
        if (i + length > runes.length) continue;
        final hit = _phrases[String.fromCharCodes(runes, i, i + length)];
        if (hit != null) {
          out.write(hit);
          i += length;
          matched = true;
          break;
        }
      }
      if (!matched) {
        out.writeCharCode(_chars[runes[i]] ?? runes[i]);
        i++;
      }
    }
    return out.toString();
  }
}
