abstract final class LiveCost {
  static const textIn = 0.75;
  static const audioIn = 3.0;
  static const audioOut = 12.0;
  static const thoughts = 4.5;

  static const image = 0.067;

  static const twdPerUsd = 31.78;

  static double turnUsd(Map<String, Object?> usage) {
    final text = _tokens(usage['promptTokensDetails'], 'TEXT');
    final audio = _tokens(usage['promptTokensDetails'], 'AUDIO');
    final spoken = _tokens(usage['responseTokensDetails'], 'AUDIO');
    final thought = (usage['thoughtsTokenCount'] as num?)?.toInt() ?? 0;
    return (text * textIn +
            audio * audioIn +
            spoken * audioOut +
            thought * thoughts) /
        1e6;
  }

  static int _tokens(Object? details, String modality) {
    if (details is! List) return 0;
    var sum = 0;
    for (final detail in details) {
      if (detail is Map && detail['modality'] == modality) {
        sum += (detail['tokenCount'] as num?)?.toInt() ?? 0;
      }
    }
    return sum;
  }
}
