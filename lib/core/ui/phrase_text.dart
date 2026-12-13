import 'package:flutter/widgets.dart';

class PhraseText extends StatelessWidget {
  const PhraseText(
    this.text, {
    super.key,
    this.style,
    this.textAlign = TextAlign.start,
    this.minScale = 0.7,
  });

  final String text;
  final TextStyle? style;
  final TextAlign textAlign;
  final double minScale;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = _cachedLayout(
          text,
          base,
          constraints.maxWidth,
          scaler,
          direction,
          minScale,
        );
        final fontSize = base.fontSize ?? 14;
        return Text(
          layout.text,
          textAlign: textAlign,
          style: base.copyWith(fontSize: fontSize * layout.scale),
        );
      },
    );
  }
}

List<String> splitPhrases(String text) {
  final matches = _phrasePattern.allMatches(text);
  final phrases = [
    for (final match in matches)
      if (match.group(0)!.trim().isNotEmpty) match.group(0)!,
  ];
  return phrases.isEmpty ? [text] : phrases;
}

List<String>? packPhrases(
  List<String> phrases,
  double maxWidth,
  double Function(String text) measure,
) {
  final lines = <String>[];
  var current = '';
  for (final phrase in phrases) {
    if (measure(phrase) > maxWidth) return null;
    final candidate = current + phrase;
    if (current.isEmpty || measure(candidate) <= maxWidth) {
      current = candidate;
    } else {
      lines.add(current);
      current = phrase;
    }
  }
  if (current.isNotEmpty) lines.add(current);
  return lines;
}

({String text, double scale}) layoutPhrases(
  String text,
  double maxWidth,
  double Function(String text, double scale) measure, {
  double minScale = 0.7,
}) {
  if (!maxWidth.isFinite || maxWidth <= 0) return (text: text, scale: 1);
  final phrases = splitPhrases(text);
  for (var scale = 1.0; scale >= minScale - 1e-9; scale -= 0.05) {
    final lines = packPhrases(
      phrases,
      maxWidth,
      (value) => measure(value, scale),
    );
    if (lines != null) return (text: lines.join('\n'), scale: scale);
  }
  return (text: phrases.join(), scale: minScale);
}

final _phrasePattern = RegExp(r'「?[^，、。；：！？,;:!?「]+[，、。；：！？,;:!?」]*');

final _layoutCache = <String, ({String text, double scale})>{};
const _layoutCacheLimit = 128;

({String text, double scale}) _cachedLayout(
  String text,
  TextStyle style,
  double maxWidth,
  TextScaler scaler,
  TextDirection direction,
  double minScale,
) {
  final key = '$text|${style.hashCode}|$maxWidth|${scaler.scale(100)}|'
      '$direction|$minScale';
  final cached = _layoutCache.remove(key);
  if (cached != null) {
    _layoutCache[key] = cached;
    return cached;
  }
  final fontSize = style.fontSize ?? 14;
  final layout = layoutPhrases(
    text,
    maxWidth,
    (value, scale) {
      final painter = TextPainter(
        text: TextSpan(
          text: value,
          style: style.copyWith(fontSize: fontSize * scale),
        ),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    },
    minScale: minScale,
  );
  _layoutCache[key] = layout;
  if (_layoutCache.length > _layoutCacheLimit) {
    _layoutCache.remove(_layoutCache.keys.first);
  }
  return layout;
}
