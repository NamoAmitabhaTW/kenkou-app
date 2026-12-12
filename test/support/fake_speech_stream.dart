import 'dart:async';
import 'dart:typed_data';

import 'package:futuremode2026/core/voice/cloud_speech_stream.dart';

class FakeSpeechStream implements SpeechStreamConnection {
  FakeSpeechStream({this.maxSeconds = 180, this.autoReady = true, this.failStart = false}) {
    _done.future.ignore();
  }

  final int maxSeconds;
  final bool autoReady;
  final bool failStart;
  final audio = <Uint8List>[];
  final _ready = Completer<void>();
  final _done = Completer<SpeechStreamSummary>();
  bool cancelled = false;
  int finishCalls = 0;

  Future<void> Function(FakeSpeechStream stream)? onFinish;
  String? exerciseId;
  String? provider;
  bool? adaptation;
  late void Function(String, bool) result;
  late void Function(Object) error;

  @override
  Future<SpeechStreamSummary> get completed => _done.future;

  @override
  int get maximumAudioSeconds => maxSeconds;

  @override
  Future<void> start({
    required String exerciseId,
    required bool adaptation,
    required String provider,
    required void Function(String, bool) onResult,
    required void Function(Object) onError,
  }) async {
    this.exerciseId = exerciseId;
    this.provider = provider;
    this.adaptation = adaptation;
    result = onResult;
    error = onError;
    if (failStart) throw const SpeechStreamException('連不上');
    if (!autoReady) await _ready.future;
    if (cancelled) throw const SpeechStreamException('即時辨識已取消。');
  }

  void becomeReady() => _ready.complete();

  void serverDone() => _done.complete(const SpeechStreamSummary(audioSeconds: 1));

  @override
  void addAudio(Uint8List bytes) => audio.add(bytes);

  @override
  Future<SpeechStreamSummary> finish() async {
    finishCalls++;
    await onFinish?.call(this);
    return completed;
  }

  @override
  Future<void> cancel() async {
    cancelled = true;
    if (!_ready.isCompleted) _ready.complete();
    if (!_done.isCompleted) {
      _done.completeError(const SpeechStreamException('即時辨識已取消。'));
    }
  }
}
