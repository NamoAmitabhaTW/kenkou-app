import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:futuremode2026/core/motion/song_timeline.dart';

class ClipDuration {
  ClipDuration(this.seconds, {required this.estimated}) {
    if (!seconds.isFinite || seconds <= 0) {
      throw ArgumentError('口令長度必須是正的有限秒數');
    }
  }

  final double seconds;
  final bool estimated;
}

double estimateClipSeconds(String clip) {
  final text = voiceClipTexts[clip];
  if (text == null) throw ArgumentError.value(clip, 'clip', '未知口令');
  if (clip == 'v09') return 5;
  final characters = RegExp(r'[\u3400-\u9fff]').allMatches(text).length;
  return (characters * 3 + 3) / 10;
}

Map<String, ClipDuration> readClipDurations(Directory voiceDirectory) => {
  for (final clip in voiceClipTexts.keys)
    clip: _readClip(File('${voiceDirectory.path}/$clip.m4a'), clip),
};

ClipDuration _readClip(File file, String clip) {
  if (!file.existsSync()) {
    return ClipDuration(estimateClipSeconds(clip), estimated: true);
  }
  try {
    return ClipDuration(
      readM4aDuration(file.readAsBytesSync()),
      estimated: false,
    );
  } on FormatException catch (error) {
    throw FormatException('${file.path}：${error.message}');
  }
}

double readM4aDuration(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);

  double? scan(int start, int end, {required bool inMovie}) {
    var offset = start;
    while (offset < end) {
      if (end - offset < 8) {
        throw const FormatException('m4a box 標頭不完整');
      }
      var size = data.getUint32(offset);
      var header = 8;
      final type = String.fromCharCodes(bytes.sublist(offset + 4, offset + 8));
      if (size == 1) {
        if (end - offset < 16) {
          throw const FormatException('m4a extended box 標頭不完整');
        }
        size = data.getUint64(offset + 8);
        header = 16;
      } else if (size == 0) {
        size = end - offset;
      }
      if (size < header || size > end - offset) {
        throw const FormatException('m4a box 大小不正確');
      }
      final payload = offset + header;
      final boxEnd = offset + size;
      if (!inMovie && type == 'moov') {
        final seconds = scan(payload, boxEnd, inMovie: true);
        if (seconds != null) return seconds;
      } else if (inMovie && type == 'mvhd') {
        if (payload >= boxEnd) {
          throw const FormatException('m4a mvhd 沒有版本');
        }
        final version = data.getUint8(payload);
        if (version != 0 && version != 1) {
          throw FormatException('不支援 m4a mvhd 版本 $version');
        }
        final timeOffset = payload + (version == 0 ? 12 : 20);
        final durationBytes = version == 0 ? 4 : 8;
        if (timeOffset + 4 + durationBytes > boxEnd) {
          throw const FormatException('m4a mvhd 時間資料不完整');
        }
        final timescale = data.getUint32(timeOffset);
        final durationOffset = timeOffset + 4;
        final duration = version == 0
            ? data.getUint32(durationOffset)
            : data.getUint64(durationOffset);
        final unknown = bytes
            .sublist(durationOffset, durationOffset + durationBytes)
            .every((byte) => byte == 255);
        if (timescale == 0 || duration <= 0 || unknown) {
          throw const FormatException('m4a mvhd 必須提供有效長度與 timescale');
        }
        return duration / timescale;
      }
      offset = boxEnd;
    }
    return null;
  }

  final duration = scan(0, bytes.length, inMovie: false);
  if (duration == null) {
    throw const FormatException('找不到 m4a 的 moov/mvhd 播放長度');
  }
  return duration;
}

List<Map<String, Object?>> readMotionScripts(File file) {
  final value = jsonDecode(file.readAsStringSync());
  if (value is! List) throw const FormatException('腳本必須是陣列');
  return value.map((item) => Map<String, Object?>.from(item as Map)).toList();
}

Map<String, Object?> buildMotionTimeline(
  Map<String, Object?> script,
  Map<String, ClipDuration> durations,
) {
  int milliseconds(num seconds) => (seconds * 1000).round();
  var elapsed = milliseconds(script['intro'] as num);
  final gap = milliseconds((script['gap'] as num?) ?? 0.3);
  final voices = <Map<String, Object?>>[];
  final cues = <Map<String, Object?>>[];
  final estimatedClips = <String>{};
  for (final rawStep in script['steps'] as List) {
    final step = Map<String, Object?>.from(rawStep as Map);
    final clips = List<String>.from(step['clips'] as List);
    if (clips.isEmpty) throw const FormatException('每一步至少需要一句口令');
    final start = elapsed;
    final rate = (step['rate'] as num?)?.toDouble() ?? 1;
    if (!rate.isFinite || rate < 0.5 || rate > 2) {
      throw const FormatException('rate 必須在 0.5～2 之間');
    }
    for (final clip in clips) {
      final duration = durations[clip];
      if (duration == null || !voiceClipTexts.containsKey(clip)) {
        throw FormatException('缺少 $clip 的口令長度或文字');
      }
      final clipMilliseconds = (duration.seconds * 1000 / rate).ceil();
      voices.add({
        'at': elapsed / 1000,
        'clip': clip,
        'duration': clipMilliseconds / 1000,
        if (step.containsKey('show')) 'show': step['show'],
        if (rate != 1) 'rate': rate,
      });
      elapsed += clipMilliseconds + gap;
      if (duration.estimated) estimatedClips.add(clip);
    }
    final wait = (step['wait'] as num?) ?? 0;
    if (!wait.isFinite || wait < 0) {
      throw const FormatException('wait 必須是非負有限秒數');
    }
    elapsed += milliseconds(wait);
    if (step.containsKey('move')) {
      cues.add({
        'move': step['move'],
        'start': start / 1000,
        'end': elapsed / 1000,
        'kind': step['kind'],
        if (step.containsKey('holdSeconds')) 'holdSeconds': step['holdSeconds'],
        if (step.containsKey('count')) 'count': step['count'],
        'text': step['text'] ?? voiceClipTexts[clips.first],
      });
    }
  }
  elapsed += milliseconds(script['outro'] as num);
  final result = <String, Object?>{
    'id': script['id'],
    'title': script['title'],
    'music': 'assets/music/${script['id']}_bgm.m4a',
    'duration': elapsed / 1000,
    'generation': {
      'estimated': estimatedClips.isNotEmpty,
      'estimatedClips': estimatedClips.toList()..sort(),
      'estimateRule': '每個中文字 0.3 秒＋0.3 秒；v09 固定 5 秒',
    },
    'voices': voices,
    'cues': cues,
  };
  SongTimeline.fromMap(result);
  return result;
}

void main(List<String> arguments) {
  if (arguments.isNotEmpty) {
    stderr.writeln(
      '用法：在 kenkou-app 目錄執行 dart run tool/build_motion_timelines.dart',
    );
    exitCode = 64;
    return;
  }
  try {
    final durations = readClipDurations(Directory('assets/music/voice'));
    final scripts = readMotionScripts(File('tool/motion_scripts.json'));
    final results = scripts
        .map((script) => buildMotionTimeline(script, durations))
        .toList();
    const encoder = JsonEncoder.withIndent('  ');
    for (final result in results) {
      final output = File('assets/music/${result['id']}.json');
      output.writeAsStringSync('${encoder.convert(result)}\n');
      final generation = result['generation'] as Map;
      final label = generation['estimated'] == true ? '含預估長度' : '全數實測';
      stdout.writeln('${output.path}：${result['duration']} 秒（$label）');
    }
  } on Object catch (error) {
    stderr.writeln('時間軸產生失敗：$error');
    exitCode = 1;
  }
}
