import 'dart:async';

import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/services.dart';
import 'package:futuremode2026/core/voice/syllable.dart';
import 'package:futuremode2026/features/kenkou/data/session_devices.dart';

class FakeKenkouDevices {
  final camera = FakeCamera();
  final mic = FakeMic();
  final speech = FakeSpeech();
  final prompts = FakePrompts();
  final audio = FakeAudio();

  KenkouDevices get devices => KenkouDevices(
        camera: camera,
        mic: mic,
        speech: speech,
        prompts: prompts,
        audio: audio,
      );
}

class FakeCamera implements FaceCamera {
  final _frames = StreamController<FaceFrame>.broadcast(sync: true);
  bool started = false;
  int stops = 0;

  PlatformException? startError;

  void emit(FaceFrame frame) => _frames.add(frame);

  @override
  Stream<FaceFrame> get frames => _frames.stream;

  @override
  Future<void> start() async {
    final error = startError;
    if (error != null) throw error;
    started = true;
  }

  @override
  void stop() => stops++;
}

class FakeMic implements SpeechMic {
  bool opens = true;
  bool open = false;
  int starts = 0;
  int stops = 0;
  void Function(Uint8List chunk)? _onChunk;

  void pcm(Uint8List chunk) {
    if (open) _onChunk?.call(chunk);
  }

  @override
  Future<bool> start({required void Function(Uint8List chunk) onChunk}) async {
    starts++;
    if (!opens) return false;
    open = true;
    _onChunk = onChunk;
    return true;
  }

  @override
  Future<void> stop() async {
    stops++;
    open = false;
  }
}

class FakeSpeech implements SyllableSource {
  final _hits = StreamController<SyllableHit>.broadcast(sync: true);
  void Function(String reason)? stopped;
  final starts = <String>[];
  int stops = 0;
  int warmUps = 0;
  int fedChunks = 0;
  bool disposed = false;

  @override
  bool isConfigured = true;

  bool connects = true;

  void hear(Syllable syllable, DateTime onset) =>
      _hits.add(SyllableHit(syllable, syllable.label, onset));

  void drop(String reason) => stopped?.call(reason);

  @override
  Stream<SyllableHit> get hits => _hits.stream;

  @override
  set onStopped(void Function(String reason)? callback) => stopped = callback;

  @override
  Future<void> warmUp() async => warmUps++;

  @override
  Future<bool> start({required String exerciseId}) async {
    starts.add(exerciseId);
    return connects;
  }

  @override
  Future<void> stop() async => stops++;

  @override
  void feed(Uint8List pcm) => fedChunks++;

  @override
  String get lastHeard => '';

  @override
  String? get error => connects ? null : '連不上';

  @override
  void dispose() => disposed = true;
}

class FakePrompts implements PromptVoice {
  final said = <String>[];
  int stops = 0;
  bool disposed = false;

  bool playing = false;
  Completer<void>? _idle;

  bool speakOnSay = false;

  void finishSpeaking() {
    playing = false;
    _idle?.complete();
    _idle = null;
  }

  @override
  bool get isPlaying => playing;

  @override
  void say(List<String> clips) {
    said.addAll(clips);
    if (speakOnSay) playing = true;
  }

  @override
  void sayNext(List<String> clips) => say(clips);

  @override
  Future<void> idle() {
    if (!playing) return Future.value();
    return (_idle ??= Completer<void>()).future;
  }

  @override
  String? get current => playing ? said.lastOrNull : null;

  @override
  void stop() {
    stops++;
    finishSpeaking();
  }

  @override
  void dispose() => disposed = true;
}

class FakeAudio implements AudioRoute {
  int allowed = 0;
  int restored = 0;

  @override
  Future<void> allowPlaybackWhileRecording() async => allowed++;

  @override
  Future<void> restorePlaybackOnly() async => restored++;
}

class FakeClock {
  DateTime value = DateTime(2026, 10, 23, 9);

  DateTime call() => value;

  void advance(Duration duration) => value = value.add(duration);
}
