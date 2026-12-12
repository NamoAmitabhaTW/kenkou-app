import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:path_provider/path_provider.dart';

import '../debug_log.dart';
import '../media/speech_pcm.dart';

class SpeechDebugAudio {
  SpeechDebugAudio(this.prefix, {Future<Directory> Function()? directory, this.keep = 20})
      : _directory = directory ?? _defaultDirectory;

  static const folder = 'speech_debug';

  final String prefix;
  final int keep;
  final Future<Directory> Function() _directory;
  final _pcm = BytesBuilder();

  static Future<Directory> _defaultDirectory() async =>
      Directory('${(await getApplicationDocumentsDirectory()).path}/$folder');

  double get seconds => _pcm.length / 2 / kSpeechSampleRate;

  void begin() => _pcm.clear();

  void add(Uint8List pcm) => _pcm.add(pcm);

  String? save({DateTime? now}) {
    if (!kDebugMode || _pcm.isEmpty) return null;
    final name = '$prefix-${_stamp(now ?? DateTime.now())}.wav';
    final wav = wavBytes(_pcm.takeBytes());
    _write(name, wav);
    return name;
  }

  void discard() => _pcm.clear();

  Future<void> lastWrite = Future.value();

  void _write(String name, Uint8List wav) {
    lastWrite = () async {
      try {
        final dir = await _directory();
        await dir.create(recursive: true);
        await File('${dir.path}/$name').writeAsBytes(wav, flush: true);
        await _prune(dir);
      } catch (e) {
        debugLog('STT', '錄音存不了($name):$e');
      }
    }();
  }

  Future<void> _prune(Directory dir) async {
    bool mine(File file) {
      final name = file.uri.pathSegments.last;
      return name.startsWith('$prefix-') && name.endsWith('.wav');
    }

    final files = [
      await for (final entity in dir.list())
        if (entity is File && mine(entity)) entity,
    ]..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files.take(files.length > keep ? files.length - keep : 0)) {
      await file.delete();
    }
  }

  static String _stamp(DateTime time) {
    String two(int number) => number.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}-'
        '${time.millisecond.toString().padLeft(3, '0')}';
  }
}

Uint8List wavBytes(Uint8List pcm, {int sampleRate = kSpeechSampleRate}) {
  final header = ByteData(44);
  void ascii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      header.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  header.setUint32(4, 36 + pcm.length, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, 1, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  header.setUint32(40, pcm.length, Endian.little);
  return (BytesBuilder(copy: false)
        ..add(header.buffer.asUint8List())
        ..add(pcm))
      .takeBytes();
}
