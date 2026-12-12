import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/voice/speech_debug_audio.dart';

void main() {
  late Directory dir;
  late DebugPrintCallback previousPrint;

  setUp(() async {
    previousPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {};
    dir = await Directory.systemTemp.createTemp('speech_debug_test');
  });
  tearDown(() async {
    debugPrint = previousPrint;
    await dir.delete(recursive: true);
  });

  test('wavBytes:44 byte 檔頭,16 kHz 單聲道 16-bit,後面接原本的 PCM', () {
    final pcm = Uint8List.fromList([1, 2, 3, 4]);
    final wav = wavBytes(pcm);
    final header = ByteData.sublistView(wav);
    String ascii(int offset) => String.fromCharCodes(wav.sublist(offset, offset + 4));
    expect(wav.length, 48);
    expect(ascii(0), 'RIFF');
    expect(header.getUint32(4, Endian.little), 40);
    expect(ascii(8), 'WAVE');
    expect(ascii(12), 'fmt ');
    expect(header.getUint16(20, Endian.little), 1, reason: 'PCM');
    expect(header.getUint16(22, Endian.little), 1, reason: '單聲道');
    expect(header.getUint32(24, Endian.little), 16000);
    expect(header.getUint32(28, Endian.little), 32000);
    expect(header.getUint16(32, Endian.little), 2);
    expect(header.getUint16(34, Endian.little), 16);
    expect(ascii(36), 'data');
    expect(header.getUint32(40, Endian.little), 4);
    expect(wav.sublist(44), pcm);
  });

  test('save:檔名帶時間,寫成 wav;沒收到錄音回 null;discard 之後不存', () async {
    final audio = SpeechDebugAudio('angpiau', directory: () async => dir);
    expect(audio.save(), isNull);
    audio
      ..begin()
      ..add(Uint8List(32000))
      ..add(Uint8List(8000));
    expect(audio.seconds, 1.25);
    final name = audio.save(now: DateTime(2026, 11, 17, 9, 5, 3, 42));
    expect(name, 'angpiau-20261117-090503-042.wav');
    await audio.lastWrite;
    expect(File('${dir.path}/$name').lengthSync(), 44 + 40000);
    expect(audio.seconds, 0, reason: '存完就清掉');

    audio
      ..begin()
      ..add(Uint8List(100))
      ..discard();
    expect(audio.save(), isNull);
  });

  test('還不到上限時不刪、也不印「存不了」', () async {
    final logs = <String>[];
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    final audio = SpeechDebugAudio('angpiau', directory: () async => dir, keep: 3);
    for (var i = 0; i < 2; i++) {
      audio
        ..begin()
        ..add(Uint8List(2));
      audio.save(now: DateTime(2026, 11, 17, 10, 0, i));
      await audio.lastWrite;
    }
    expect(dir.listSync(), hasLength(2));
    expect(logs, isEmpty);
  });

  test('同一個前綴只留最近幾個,別的前綴不動', () async {
    File('${dir.path}/other-20200101-000000-000.wav').writeAsBytesSync([0]);
    final audio = SpeechDebugAudio('angpiau', directory: () async => dir, keep: 3);
    for (var i = 0; i < 5; i++) {
      audio
        ..begin()
        ..add(Uint8List(2));
      audio.save(now: DateTime(2026, 11, 17, 10, 0, i));
      await audio.lastWrite;
    }
    final names = dir.listSync().map((e) => e.uri.pathSegments.last).toList()..sort();
    expect(names, [
      'angpiau-20261117-100002-000.wav',
      'angpiau-20261117-100003-000.wav',
      'angpiau-20261117-100004-000.wav',
      'other-20200101-000000-000.wav',
    ]);
  });
}
