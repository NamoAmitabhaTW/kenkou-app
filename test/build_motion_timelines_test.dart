import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/body_move.dart';
import 'package:futuremode2026/core/motion/song_timeline.dart';

import '../tool/build_motion_timelines.dart' as builder;

Uint8List atom(String type, Uint8List payload, {bool extended = false}) {
  final header = extended ? 16 : 8;
  final bytes = Uint8List(header + payload.length);
  final data = ByteData.sublistView(bytes);
  data.setUint32(0, extended ? 1 : bytes.length);
  bytes.setRange(4, 8, type.codeUnits);
  if (extended) data.setUint64(8, bytes.length);
  bytes.setRange(header, bytes.length, payload);
  return bytes;
}

Uint8List m4a({int version = 0, int timescale = 1000, int ticks = 3456}) {
  final payload = Uint8List(version == 0 ? 20 : 32);
  final data = ByteData.sublistView(payload);
  data.setUint8(0, version);
  final offset = version == 0 ? 12 : 20;
  data.setUint32(offset, timescale);
  if (version == 0) {
    data.setUint32(offset + 4, ticks);
  } else {
    data.setUint64(offset + 4, ticks);
  }
  return atom('moov', atom('mvhd', payload), extended: version == 1);
}

void main() {
  final scripts = builder.readMotionScripts(File('tool/motion_scripts.json'));
  final estimates = {
    for (final clip in voiceClipTexts.keys)
      clip: builder.ClipDuration(
        builder.estimateClipSeconds(clip),
        estimated: true,
      ),
  };
  final expected = <String, List<BodyMove>>{
    'warmup': [
      BodyMove.shrug,
      BodyMove.shrug,
      BodyMove.headUp,
      BodyMove.headDown,
      BodyMove.turnRight,
      BodyMove.turnLeft,
    ],
    'move1': [
      BodyMove.raiseLeft,
      BodyMove.raiseRight,
      BodyMove.armsOpen,
      BodyMove.clap,
      BodyMove.raiseBoth,
      BodyMove.armsOpen,
      BodyMove.clap,
    ],
    'move2': [
      BodyMove.handsOnShoulders,
      BodyMove.leanLeft,
      BodyMove.leanRight,
      BodyMove.clap,
      BodyMove.handsOnShoulders,
      BodyMove.armsOpen,
      BodyMove.handsOnShoulders,
      BodyMove.armsOpen,
      BodyMove.clap,
    ],
  };

  test('預估以中文字計算、不算標點，倒數固定五秒', () {
    expect(builder.estimateClipSeconds('v01'), 3);
    expect(builder.estimateClipSeconds('v14'), 1.2);
    expect(builder.estimateClipSeconds('v09'), 5);
  });

  for (final script in scripts) {
    final id = script['id'] as String;
    test('$id 預估結果可解析，動作依腳本排列、涵蓋末句與結尾', () {
      final result = builder.buildMotionTimeline(script, estimates);
      final timeline = SongTimeline.fromMap(result);
      expect(timeline.hasVoices, isTrue);
      expect(timeline.cues.map((cue) => cue.move), expected[id]);
      expect((result['generation'] as Map)['estimated'], isTrue);
      expect(timeline.voices.first.at, 3);
      final last = timeline.voices.last;
      expect(
        timeline.duration,
        closeTo(last.at + last.duration! + 0.3 + 3, 0.00001),
      );
      for (var index = 1; index < timeline.voices.length; index++) {
        final previous = timeline.voices[index - 1];
        expect(
          timeline.voices[index].at + 0.00001,
          greaterThanOrEqualTo(previous.at + previous.duration!),
        );
      }
    });

    test('$id 已存的時間軸符合目前可用音檔與腳本', () {
      final durations = builder.readClipDurations(
        Directory('assets/music/voice'),
      );
      final checkedIn = jsonDecode(
        File('assets/music/$id.json').readAsStringSync(),
      );
      expect(checkedIn, builder.buildMotionTimeline(script, durations));
    });
  }

  test('暖身 hold 視窗從動作口令起點涵蓋整段倒數', () {
    final song = SongTimeline.fromMap(
      builder.buildMotionTimeline(scripts.first, estimates),
    );
    final countdowns = song.voices
        .where((voice) => voice.clip == 'v09')
        .toList();
    final holds = song.cues.where((cue) => cue.kind == CueKind.hold).toList();
    expect(holds, hasLength(4));
    for (var index = 0; index < holds.length; index++) {
      expect(holds[index].start, lessThan(countdowns[index].at));
      expect(holds[index].end, closeTo(countdowns[index].at + 5 + 0.3, 1e-9));
      expect(holds[index].holdSeconds, 2);
    }
  });

  test('實測長度改變會推移後續時間、更新結束與預估標記', () {
    final actual = {
      for (final clip in voiceClipTexts.keys)
        clip: builder.ClipDuration(2.1234, estimated: false),
    };
    final result = builder.buildMotionTimeline(scripts.first, actual);
    final song = SongTimeline.fromMap(result);
    expect(song.voices.first.duration, 2.124);
    expect(song.voices[1].at, closeTo(5.424, 1e-9));
    expect((result['generation'] as Map)['estimated'], isFalse);
    expect((result['generation'] as Map)['estimatedClips'], isEmpty);
    expect(
      song.duration,
      closeTo(song.voices.last.at + 2.124 + 0.3 + 3, 0.00001),
    );
  });

  test('m4a 支援 mvhd 版本 0、版本 1 與 extended box', () {
    expect(builder.readM4aDuration(m4a()), 3.456);
    expect(builder.readM4aDuration(m4a(version: 1, ticks: 9876)), 9.876);
  });

  test('m4a 拒絕截斷、未知長度、零 timescale、缺少 mvhd', () {
    for (final bytes in [
      Uint8List(3),
      Uint8List.fromList(m4a().sublist(0, 10)),
      m4a(timescale: 0),
      m4a(ticks: 0),
      m4a(ticks: 0xffffffff),
      atom('moov', Uint8List(0)),
    ]) {
      expect(() => builder.readM4aDuration(bytes), throwsFormatException);
    }
  });

  test('缺檔使用預估，現有壞檔會報錯而不默默改成預估', () {
    final directory = Directory.systemTemp.createTempSync('motion_voice_test_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/v01.m4a');
    file.writeAsBytesSync(m4a());
    final durations = builder.readClipDurations(directory);
    expect(durations['v01']!.seconds, 3.456);
    expect(durations['v01']!.estimated, isFalse);
    expect(durations['v02']!.estimated, isTrue);
    file.writeAsBytesSync([1, 2, 3]);
    expect(() => builder.readClipDurations(directory), throwsFormatException);
  });
}
