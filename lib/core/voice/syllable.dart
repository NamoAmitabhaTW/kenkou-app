enum Syllable {
  pa(label: '怕'),
  ta(label: '踏'),
  ka(label: '卡'),
  ra(label: '啦');

  const Syllable({required this.label});

  final String label;
}

class SyllableHit {
  const SyllableHit(this.syllable, this.char, this.onset, {this.unknown = false});
  final Syllable syllable;
  final String char;
  final DateTime onset;

  final bool unknown;
}
