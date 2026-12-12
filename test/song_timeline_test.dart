import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/song_timeline.dart';

Map<String, Object?> voiceTimeline() => {
  'id': 'warmup',
  'title': '暖身動作',
  'music': 'assets/music/warmup_bgm.m4a',
  'duration': 12,
  'voices': [
    {'at': 3, 'clip': 'v01', 'duration': 3},
    {'at': 7.5, 'clip': 'v03', 'duration': 2.4},
  ],
  'cues': [
    {'move': 'shrug', 'start': 7.5, 'end': 11, 'kind': 'once'},
  ],
};

void main() {
  test('新格式不需 audio，保留背景音樂、口令、整段長度', () {
    final timeline = SongTimeline.fromMap(voiceTimeline());
    expect(timeline.audio, isEmpty);
    expect(timeline.music, 'assets/music/warmup_bgm.m4a');
    expect(timeline.hasVoices, isTrue);
    expect(timeline.duration, 12);
    expect(timeline.voices.map((voice) => voice.at), [3, 7.5]);
    expect(timeline.voices.first.duration, 3);
    expect(timeline.voices.first.asset, 'assets/music/voice/v01.m4a');
    expect(timeline.voices.first.text, '大家坐好，我們來暖身');
    expect(() => timeline.voices.clear(), throwsUnsupportedError);
  });

  test('舊格式仍要求 audio，voices 空陣列仍屬新格式', () {
    final old = SongTimeline.fromMap({
      'id': 'old',
      'title': '舊歌曲',
      'audio': 'assets/music/old.m4a',
      'cues': [],
    });
    expect(old.hasVoices, isFalse);
    expect(old.voices, isEmpty);
    expect(old.duration, isNull);
    final empty = SongTimeline.fromMap({...voiceTimeline(), 'voices': []});
    expect(empty.hasVoices, isTrue);
    expect(
      () => SongTimeline.fromMap({'id': 'old', 'title': '舊歌曲', 'cues': []}),
      throwsFormatException,
    );
  });

  test('最小口令格式可省略長度，背景音樂也可省略', () {
    final map = voiceTimeline()..remove('music');
    map['voices'] = [
      {'at': 0, 'clip': 'v05'},
    ];
    final song = SongTimeline.fromMap(map);
    expect(song.voices.single.duration, isNull);
    expect(song.music, isNull);
  });

  for (final entry in <String, Object?>{
    '非陣列': 'wrong',
    'null': null,
    '非物件': [3],
    '非字串鍵': [
      {1: 'wrong'},
    ],
    '逆序': [
      {'at': 4, 'clip': 'v01'},
      {'at': 3, 'clip': 'v02'},
    ],
    '負秒數': [
      {'at': -1, 'clip': 'v01'},
    ],
    'NaN': [
      {'at': double.nan, 'clip': 'v01'},
    ],
    '無限秒數': [
      {'at': double.infinity, 'clip': 'v01'},
    ],
    '秒數字串': [
      {'at': '1', 'clip': 'v01'},
    ],
    '非標準檔名': [
      {'at': 1, 'clip': 'v1'},
    ],
    '不存在的編號': [
      {'at': 1, 'clip': 'v24'},
    ],
    '路徑': [
      {'at': 1, 'clip': '../v01'},
    ],
    '副檔名': [
      {'at': 1, 'clip': 'v01.m4a'},
    ],
    '零長度': [
      {'at': 1, 'clip': 'v01', 'duration': 0},
    ],
    'NaN 長度': [
      {'at': 1, 'clip': 'v01', 'duration': double.nan},
    ],
    '口令起點等於結束': [
      {'at': 12, 'clip': 'v01'},
    ],
    '完整口令超過結束': [
      {'at': 10, 'clip': 'v01', 'duration': 3},
    ],
  }.entries) {
    test('拒絕 voices ${entry.key}', () {
      expect(
        () => SongTimeline.fromMap({...voiceTimeline(), 'voices': entry.value}),
        throwsFormatException,
      );
    });
  }

  test('duration 檢查所有 cue，包含較早開始但較晚結束的 cue', () {
    expect(
      () => SongTimeline.fromMap({
        ...voiceTimeline(),
        'cues': [
          {'move': 'shrug', 'start': 1, 'end': 13, 'kind': 'once'},
          {'move': 'headUp', 'start': 2, 'end': 4, 'kind': 'once'},
        ],
      }),
      throwsFormatException,
    );
    final full = SongTimeline.fromMap({
      ...voiceTimeline(),
      'voices': [
        {'at': 9, 'clip': 'v01', 'duration': 3},
      ],
    });
    expect(full.voices.single.at + full.voices.single.duration!, full.duration);
  });

  test('拒絕缺少或無效 duration、空白 music', () {
    for (final duration in [
      null,
      0,
      -1,
      double.nan,
      double.infinity,
      '12',
      10,
    ]) {
      expect(
        () => SongTimeline.fromMap({...voiceTimeline(), 'duration': duration}),
        throwsFormatException,
      );
    }
    expect(
      () => SongTimeline.fromMap(voiceTimeline()..remove('duration')),
      throwsFormatException,
    );
    expect(
      () => SongTimeline.fromMap({...voiceTimeline(), 'music': ' '}),
      throwsFormatException,
    );
  });

  test('直接建構同樣驗證口令，並複製原清單', () {
    final voices = [SongVoice(at: 0, clip: 'v01', duration: 1)];
    final song = SongTimeline(
      id: 'test',
      title: '測試',
      duration: 2,
      voices: voices,
      cues: [],
    );
    voices.clear();
    expect(song.voices, hasLength(1));
    expect(() => SongVoice(at: -1, clip: 'v01'), throwsArgumentError);
    expect(() => SongVoice(at: 0, clip: 'v00'), throwsArgumentError);
    expect(
      () => SongTimeline(id: 'test', title: '測試', voices: [], cues: []),
      throwsArgumentError,
    );
  });
}
