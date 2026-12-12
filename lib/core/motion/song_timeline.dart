import 'body_move.dart';

enum CueKind { once, hold, count }

class SongCue {
  SongCue({
    required this.move,
    required this.start,
    required this.end,
    required this.kind,
    this.holdSeconds,
    this.count,
    this.text,
  }) {
    if (text != null && text!.trim().isEmpty) {
      throw ArgumentError('cue 的 text 不可空白');
    }
    if (!start.isFinite || !end.isFinite || start < 0 || start >= end) {
      throw ArgumentError('cue 的時間必須有限，且 0 <= start < end');
    }
    if (kind == CueKind.hold &&
        (holdSeconds == null || !holdSeconds!.isFinite || holdSeconds! <= 0)) {
      throw ArgumentError('hold cue 需要大於 0 的 holdSeconds');
    }
    if (kind == CueKind.count && (count == null || count! <= 0)) {
      throw ArgumentError('count cue 需要大於 0 的整數 count');
    }
    if (kind == CueKind.count && move != BodyMove.clap) {
      throw ArgumentError('count cue 只支援 clap');
    }
  }

  factory SongCue.fromMap(Map<String, Object?> map, {String path = 'cue'}) {
    final moveName = map['move'];
    final matchingMoves = BodyMove.values.where(
      (move) => move.name == moveName,
    );
    if (matchingMoves.isEmpty) {
      throw FormatException('$path.move 不認得動作：$moveName');
    }
    final kindName = map['kind'];
    final matchingKinds = CueKind.values.where((kind) => kind.name == kindName);
    if (matchingKinds.isEmpty) {
      throw FormatException('$path.kind 不認得種類：$kindName');
    }
    final kind = matchingKinds.single;
    final start = _number(map['start'], '$path.start');
    final end = _number(map['end'], '$path.end');
    final holdSeconds = kind == CueKind.hold
        ? _number(map['holdSeconds'], '$path.holdSeconds')
        : null;
    final rawCount = map['count'];
    if (kind == CueKind.count && rawCount is! int) {
      throw FormatException('$path.count 必須是整數');
    }
    final text = map['text'] == null ? null : _text(map['text'], '$path.text');
    try {
      return SongCue(
        move: matchingMoves.single,
        start: start,
        end: end,
        kind: kind,
        holdSeconds: holdSeconds,
        count: kind == CueKind.count ? rawCount as int : null,
        text: text,
      );
    } on ArgumentError catch (error) {
      throw FormatException('$path：${error.message}');
    }
  }

  final BodyMove move;
  final double start;
  final double end;
  final CueKind kind;
  final double? holdSeconds;
  final int? count;
  final String? text;

  String get displayText => text ?? move.label;
}

const voiceClipTexts = <String, String>{
  'v01': '大家坐好，我們來暖身',
  'v02': '慢慢做，不勉強，不舒服就先停',
  'v03': '吸氣，肩膀往上提',
  'v04': '呼氣，肩膀放輕鬆',
  'v05': '慢慢抬頭往上看，不用抬太高',
  'v06': '慢慢低頭往下看',
  'v07': '慢慢轉頭看右邊',
  'v08': '慢慢轉頭看左邊',
  'v09': '五、四、三、二、一',
  'v10': '慢慢回來',
  'v11': '深呼吸，好舒服',
  'v12': '暖身做完了，平平安安',
  'v13': '準備好了嗎？跟著音樂動一動',
  'v14': '舉左手',
  'v15': '舉右手',
  'v16': '放下來',
  'v17': '張開雙臂',
  'v18': '拍手、拍手、拍拍手',
  'v19': '雙手舉高高',
  'v20': '雙手摸肩膀',
  'v21': '右手舉高高，身體往左彎',
  'v22': '左手舉高高，身體往右彎',
  'v23': '大家一起動一動，平平安安一級棒',
};

class SongVoice {
  SongVoice({
    required this.at,
    required this.clip,
    this.duration,
    this.show,
    this.rate = 1,
  }) {
    if (!at.isFinite || at < 0) {
      throw ArgumentError('口令的 at 必須是非負有限秒數');
    }
    if (!rate.isFinite || rate < 0.5 || rate > 2) {
      throw ArgumentError('口令的 rate 必須在 0.5～2 之間');
    }
    if (!voiceClipTexts.containsKey(clip)) {
      throw ArgumentError('口令的 clip 必須是 v01～v23');
    }
    if (duration != null && (!duration!.isFinite || duration! <= 0)) {
      throw ArgumentError('口令的 duration 必須是正的有限秒數');
    }
    if (show != null && show!.trim().isEmpty) {
      throw ArgumentError('口令的 show 不可空白');
    }
  }

  factory SongVoice.fromMap(Map<String, Object?> map, {String path = 'voice'}) {
    try {
      return SongVoice(
        at: _number(map['at'], '$path.at'),
        clip: _text(map['clip'], '$path.clip'),
        duration: map.containsKey('duration')
            ? _number(map['duration'], '$path.duration')
            : null,
        show: map.containsKey('show') ? _text(map['show'], '$path.show') : null,
        rate: map.containsKey('rate') ? _number(map['rate'], '$path.rate') : 1,
      );
    } on ArgumentError catch (error) {
      throw FormatException('$path：${error.message}');
    }
  }

  final double at;
  final String clip;

  final double? duration;

  final String? show;

  final double rate;

  String get asset => 'assets/music/voice/$clip.m4a';
  String get text => voiceClipTexts[clip]!;
  String get displayText => show ?? text;
}

class SongTimeline {
  SongTimeline({
    required this.id,
    required this.title,
    this.audio = '',
    this.music,
    List<SongVoice>? voices,
    this.duration,
    required List<SongCue> cues,
  }) : cues = List.unmodifiable(cues),
       voices = List.unmodifiable(voices ?? const <SongVoice>[]),
       hasVoices = voices != null {
    if (id.trim().isEmpty || title.trim().isEmpty) {
      throw ArgumentError('id、title 不可空白');
    }
    if (!hasVoices && audio.trim().isEmpty) {
      throw ArgumentError('舊格式的 audio 不可空白');
    }
    if (music != null && music!.trim().isEmpty) {
      throw ArgumentError('music 不可空白');
    }
    if (hasVoices && duration == null) {
      throw ArgumentError('有 voices 的時間軸必須提供 duration');
    }
    if (duration != null && (!duration!.isFinite || duration! <= 0)) {
      throw ArgumentError('duration 必須是正的有限秒數');
    }
    for (var index = 1; index < cues.length; index++) {
      if (cues[index].start < cues[index - 1].start) {
        throw ArgumentError('cues[$index].start 必須依開始時間排序');
      }
    }
    for (var index = 0; index < this.voices.length; index++) {
      final voice = this.voices[index];
      if (index > 0 && voice.at < this.voices[index - 1].at) {
        throw ArgumentError('voices[$index].at 必須依開始時間排序');
      }
      if (duration != null &&
          (voice.at >= duration! ||
              voice.at + (voice.duration ?? 0) > duration! + 0.000000001)) {
        throw ArgumentError('duration 必須涵蓋 voices[$index] 的口令');
      }
    }
    if (duration != null && cues.any((cue) => cue.end > duration!)) {
      throw ArgumentError('duration 必須涵蓋所有 cue');
    }
  }

  factory SongTimeline.fromMap(Map<String, Object?> map) {
    final id = _text(map['id'], 'id');
    final title = _text(map['title'], 'title');
    final hasVoices = map.containsKey('voices');
    final audio = hasVoices && !map.containsKey('audio')
        ? ''
        : _text(map['audio'], 'audio');
    final music = map.containsKey('music') ? _text(map['music'], 'music') : null;
    final duration = map.containsKey('duration')
        ? _number(map['duration'], 'duration')
        : null;
    List<SongVoice>? voices;
    if (hasVoices) {
      final rawVoices = map['voices'];
      if (rawVoices is! List) {
        throw const FormatException('voices 必須是陣列');
      }
      voices = [
        for (var index = 0; index < rawVoices.length; index++)
          SongVoice.fromMap(
            _object(rawVoices[index], 'voices[$index]'),
            path: 'voices[$index]',
          ),
      ];
    }
    final rawCues = map['cues'];
    if (rawCues is! List) {
      throw const FormatException('cues 必須是陣列');
    }
    final cues = <SongCue>[];
    for (var index = 0; index < rawCues.length; index++) {
      final rawCue = rawCues[index];
      if (rawCue is! Map || rawCue.keys.any((key) => key is! String)) {
        throw FormatException('cues[$index] 必須是字串鍵的物件');
      }
      cues.add(
        SongCue.fromMap(
          Map<String, Object?>.from(rawCue),
          path: 'cues[$index]',
        ),
      );
    }
    try {
      return SongTimeline(
        id: id,
        title: title,
        audio: audio,
        music: music,
        voices: voices,
        duration: duration,
        cues: cues,
      );
    } on ArgumentError catch (error) {
      throw FormatException('${error.message}');
    }
  }

  final String id;
  final String title;
  final String audio;
  final String? music;
  final List<SongVoice> voices;
  final bool hasVoices;
  final double? duration;
  final List<SongCue> cues;

  int? currentCueIndexAt(double songSeconds) {
    if (!songSeconds.isFinite) {
      throw ArgumentError.value(songSeconds, 'songSeconds', '必須是有限秒數');
    }
    int? current;
    for (var index = 0; index < cues.length; index++) {
      final cue = cues[index];
      if (cue.start > songSeconds) break;
      if (songSeconds <= cue.end) current = index;
    }
    return current;
  }

  SongCue? currentCueAt(double songSeconds) {
    final index = currentCueIndexAt(songSeconds);
    return index == null ? null : cues[index];
  }

  String? instructionAt(double songSeconds) {
    final cue = currentCueAt(songSeconds);
    if (cue != null) return cue.displayText;
    SongVoice? latest;
    for (final voice in voices) {
      if (voice.at > songSeconds) break;
      latest = voice;
    }
    return latest?.displayText;
  }
}

Map<String, Object?> _object(Object? value, String path) {
  if (value is! Map || value.keys.any((key) => key is! String)) {
    throw FormatException('$path 必須是字串鍵的物件');
  }
  return Map<String, Object?>.from(value);
}

double _number(Object? value, String path) {
  if (value is! num || !value.isFinite) {
    throw FormatException('$path 必須是有限數值');
  }
  return value.toDouble();
}

String _text(Object? value, String path) {
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$path 必須是非空白字串');
  }
  return value;
}
