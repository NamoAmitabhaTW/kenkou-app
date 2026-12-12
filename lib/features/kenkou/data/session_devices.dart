import 'dart:async';
import 'dart:typed_data';

import 'package:face_mesh/face_mesh.dart';

import '../../../core/debug_log.dart';
import '../../../core/media/audio_session.dart';
import '../../../core/media/mic_stream.dart';
import '../../../core/voice/cloud_speech_stream.dart';
import '../../../core/voice/cloud_syllable_listener.dart';
import '../../../core/voice/syllable.dart';
import 'voice_prompt_player.dart';

class KenkouDevices {
  KenkouDevices({
    required this.camera,
    required this.mic,
    required this.speech,
    required this.prompts,
    required this.audio,
  });

  factory KenkouDevices.real() => KenkouDevices(
        camera: _FaceMeshCamera(),
        mic: _Mic(),
        speech: _CloudSpeech(CloudSyllableListener()),
        prompts: _Prompts(
            VoicePromptPlayer(whileRecording: isSpeechServiceConfigured)),
        audio: const _SystemAudioRoute(),
      );

  final FaceCamera camera;
  final SpeechMic mic;
  final SyllableSource speech;
  final PromptVoice prompts;
  final AudioRoute audio;
}

abstract interface class FaceCamera {
  Stream<FaceFrame> get frames;

  Future<void> start();

  void stop();
}

abstract interface class SpeechMic {
  Future<bool> start({required void Function(Uint8List chunk) onChunk});

  Future<void> stop();
}

abstract interface class SyllableSource {
  bool get isConfigured;

  Stream<SyllableHit> get hits;

  set onStopped(void Function(String reason)? callback);

  Future<void> warmUp();

  Future<bool> start({required String exerciseId});

  Future<void> stop();

  void feed(Uint8List pcm);

  String get lastHeard;
  String? get error;

  void dispose();
}

abstract interface class PromptVoice {
  bool get isPlaying;

  void say(List<String> clips);

  void sayNext(List<String> clips);

  Future<void> idle();

  String? get current;

  void stop();

  void dispose();
}

abstract interface class AudioRoute {
  Future<void> allowPlaybackWhileRecording();
  Future<void> restorePlaybackOnly();
}

class _FaceMeshCamera implements FaceCamera {
  @override
  Stream<FaceFrame> get frames => FaceMesh.frames;

  @override
  Future<void> start() => FaceMesh.start();

  @override
  void stop() => FaceMesh.stop();
}

class _Mic implements SpeechMic {
  MicStream? _stream;

  @override
  Future<bool> start({required void Function(Uint8List chunk) onChunk}) async {
    final stream = _stream ??= MicStream();
    try {
      return await stream.start(onChunk: onChunk);
    } catch (e) {
      debugLog('KENKOU', '麥克風開不起來:$e');
      return false;
    }
  }

  @override
  Future<void> stop() async {
    final stream = _stream;
    _stream = null;
    try {
      await stream?.dispose();
    } catch (e) {
      debugLog('KENKOU', '麥克風關不掉:$e');
    }
  }
}

class _CloudSpeech implements SyllableSource {
  _CloudSpeech(this._listener);

  final CloudSyllableListener _listener;

  @override
  bool get isConfigured => isSpeechServiceConfigured;

  @override
  Stream<SyllableHit> get hits => _listener.hits;

  @override
  set onStopped(void Function(String reason)? callback) =>
      _listener.onStopped = callback;

  @override
  Future<void> warmUp() => warmUpSpeechService();

  @override
  Future<bool> start({required String exerciseId}) =>
      _listener.start(exerciseId: exerciseId);

  @override
  Future<void> stop() => _listener.stop();

  @override
  void feed(Uint8List pcm) => _listener.feed(pcm);

  @override
  String get lastHeard => _listener.lastHeard;

  @override
  String? get error => _listener.error;

  @override
  void dispose() => _listener.dispose();
}

class _Prompts implements PromptVoice {
  _Prompts(this._player);

  final VoicePromptPlayer _player;

  @override
  bool get isPlaying => _player.isPlaying;

  @override
  void say(List<String> clips) => _player.say(clips);

  @override
  void sayNext(List<String> clips) => _player.sayNext(clips);

  @override
  Future<void> idle() => _player.idle();

  @override
  String? get current => _player.current;

  @override
  void stop() => _player.stop();

  @override
  void dispose() => _player.dispose();
}

class _SystemAudioRoute implements AudioRoute {
  const _SystemAudioRoute();

  @override
  Future<void> allowPlaybackWhileRecording() =>
      AudioSession.allowPlaybackWhileRecording();

  @override
  Future<void> restorePlaybackOnly() => AudioSession.restorePlaybackOnly();
}
