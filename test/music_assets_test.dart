import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/body_move.dart';
import 'package:futuremode2026/core/motion/song_timeline.dart';
import 'package:futuremode2026/features/rhythm/domain/rhythm_song.dart';

SongTimeline readTimeline(String id) => SongTimeline.fromMap(
  Map<String, Object?>.from(
    jsonDecode(File('assets/music/$id.json').readAsStringSync()) as Map,
  ),
);

void main() {
  for (final id in ['warmup', 'move1', 'move2']) {
    test('$id 時間軸可解析，背景音樂與口令路徑預留 m4a', () {
      final timeline = readTimeline(id);
      expect(timeline.id, id);
      expect(timeline.music, 'assets/music/${id}_bgm.m4a');
      expect(timeline.hasVoices, isTrue);
      expect(timeline.voices, isNotEmpty);
      expect(timeline.duration, greaterThan(timeline.voices.last.at));
      expect(timeline.cues, isNotEmpty);
      expect(timeline.cues.every((cue) => cue.displayText.isNotEmpty), isTrue);
    });
  }

  test('選歌資料對應兩份時間軸', () {
    expect(rhythmSongs.map((song) => song.id), ['move1', 'move2']);
    for (final song in rhythmSongs) {
      expect(readTimeline(song.id).title, song.title);
      expect(File(song.timelineAsset).existsSync(), isTrue);
    }
  });

  test('暖身有兩次聳肩與四個含倒數時間的頭部保持動作', () {
    final timeline = readTimeline('warmup');
    expect(timeline.cues.map((cue) => cue.move), [
      BodyMove.shrug,
      BodyMove.shrug,
      BodyMove.headUp,
      BodyMove.headDown,
      BodyMove.turnRight,
      BodyMove.turnLeft,
    ]);
    for (final cue in timeline.cues.take(2)) {
      expect(cue.kind, CueKind.once);
      expect(cue.displayText, '吸氣，肩膀往上提');
    }
    for (final cue in timeline.cues.skip(2)) {
      expect(cue.kind, CueKind.hold);
      expect(cue.holdSeconds, 2);
      expect(cue.end - cue.start, greaterThanOrEqualTo(6));
    }
  });

  test('兩首歌曲各拍手兩段（第二段口令 1.25 倍速），每段拍兩次；彎腰提示包含對側舉手', () {
    for (final id in ['move1', 'move2']) {
      final timeline = readTimeline(id);
      final claps = timeline.cues.where((cue) => cue.move == BodyMove.clap);
      expect(claps, hasLength(2));
      for (final cue in claps) {
        expect(cue.kind, CueKind.count);
        expect(cue.count, 2);
      }
      final clapVoices =
          timeline.voices.where((voice) => voice.clip == 'v18').toList();
      expect(clapVoices.map((voice) => voice.rate), [1, 1.25]);
      expect(clapVoices[1].duration!, lessThan(clapVoices[0].duration!));
    }
    final bends = readTimeline('move2').cues;
    expect(bends[1].displayText, '右手舉高高，身體往左彎');
    expect(bends[2].displayText, '左手舉高高，身體往右彎');
  });
}
