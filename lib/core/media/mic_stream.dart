import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:record/record.dart';

import 'speech_pcm.dart';

class MicStream {
  final _recorder = AudioRecorder();

  StreamSubscription<Uint8List>? _subscription;

  bool get isRunning => _subscription != null;

  static Future<bool> hasPermission() async {
    final recorder = AudioRecorder();
    try {
      return await recorder.hasPermission(request: false);
    } catch (_) {
      return false;
    } finally {
      await recorder.dispose();
    }
  }

  Future<bool> start({void Function(Uint8List chunk)? onChunk}) async {
    if (isRunning) return true;
    if (!await _recorder.hasPermission()) return false;

    final stream = await _recorder.startStream(
      RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: kSpeechSampleRate,
        numChannels: 1,
        audioInterruption: Platform.isAndroid
            ? AudioInterruptionMode.none
            : AudioInterruptionMode.pause,
      ),
    );

    _subscription = stream.listen((chunk) => onChunk?.call(chunk));
    return true;
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    await _recorder.dispose();
  }
}
