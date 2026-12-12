import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

import '../motion/song_timeline.dart';
import '../motion/voice_scheduler.dart';
import 'audio_session.dart';

class MotionVoicePlayback {
  MotionVoicePlayback({
    required this.timeline,
    required this.createPlayer,
    required this.loadAsset,
  });

  final SongTimeline timeline;
  final AudioPlayer Function() createPlayer;
  final Future<void> Function(String) loadAsset;
  final Set<String> _availableVoices = {};
  AudioPlayer? _music;
  AudioPlayer? _voice;
  StreamSubscription<void>? _completion;
  Future<void> _queue = Future.value();
  bool _disposed = false;
  bool _running = false;
  bool _voicePlaying = false;
  bool? _fadeVoicePlaying;
  int _generation = 0;
  double _fadeProgress = 0;
  double? _musicVolume;

  Future<void> _enqueue(Future<void> Function() operation) {
    final task = _queue.then((_) => operation());
    _queue = task.catchError((Object _) {});
    return task;
  }

  bool _current(int generation) =>
      !_disposed && _running && generation == _generation;

  static AssetSource _source(String asset) =>
      AssetSource(asset.startsWith('assets/') ? asset.substring(7) : asset);

  Future<bool> _exists(String asset) async {
    try {
      await loadAsset(asset);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> prepare() => _enqueue(() async {
    final musicAsset = timeline.music;
    if (musicAsset != null && await _exists(musicAsset) && !_disposed) {
      final player = _music = createPlayer();
      await player.setAudioContext(AudioSession.motionPlaybackContext());
      if (_disposed) return;
      await player.setReleaseMode(ReleaseMode.loop);
      if (_disposed) return;
      await player.setVolume(backgroundMusicVolume(voicePlaying: false));
      if (_disposed) return;
      await player.setSource(_source(musicAsset));
    }
    final checked = <String>{};
    for (final voice in timeline.voices) {
      if (_disposed) return;
      if (!checked.add(voice.clip)) continue;
      if (await _exists(voice.asset)) _availableVoices.add(voice.clip);
    }
    if (_disposed || _availableVoices.isEmpty) return;
    final player = _voice = createPlayer();
    await player.setAudioContext(AudioSession.motionPlaybackContext());
    if (_disposed) return;
    await player.setReleaseMode(ReleaseMode.stop);
    if (_disposed) return;
    await player.setVolume(1);
  });

  Future<void> resume() {
    if (_disposed) return Future.value();
    _running = true;
    final generation = _generation;
    return _enqueue(() async {
      if (!_current(generation)) return;
      await _setMusicVolume();
      if (_current(generation)) await _music?.resume();
    });
  }

  SongVoice? _queuedVoice;

  Future<void> playVoice(SongVoice voice) {
    if (!_running || _disposed) return Future.value();
    if (_voicePlaying) {
      _queuedVoice = voice;
      return Future.value();
    }
    return _startVoice(voice);
  }

  Future<void> _startVoice(SongVoice voice) {
    if (!_running || _disposed) return Future.value();
    final generation = ++_generation;
    return _enqueue(() async {
      if (!_current(generation)) return;
      await _completion?.cancel();
      _completion = null;
      await _voice?.stop();
      if (!_current(generation)) return;
      _voicePlaying = false;
      if (!_availableVoices.contains(voice.clip)) {
        await _setMusicVolume();
        return;
      }
      final player = _voice!;
      try {
        await player.setSource(_source(voice.asset));
        if (!_current(generation)) return;
        await player.setPlaybackRate(voice.rate);
        if (!_current(generation)) return;
        _voicePlaying = true;
        await _setMusicVolume();
        if (!_current(generation)) return;
        _completion = player.onPlayerComplete.listen(
          (_) => _voiceEnded(generation),
          onError: (Object _) => _voiceEnded(generation),
        );
        await player.resume();
      } catch (_) {
        if (!_current(generation)) return;
        await _completion?.cancel();
        _completion = null;
        _voicePlaying = false;
        await _setMusicVolume();
      }
    });
  }

  void _voiceEnded(int generation) {
    unawaited(
      _enqueue(() async {
        if (!_current(generation)) return;
        _voicePlaying = false;
        final next = _queuedVoice;
        _queuedVoice = null;
        if (next != null) {
          unawaited(_startVoice(next).catchError((Object _) {}));
          return;
        }
        await _setMusicVolume();
      }).catchError((Object _) {}),
    );
  }

  Future<void> _setMusicVolume() async {
    final volume = backgroundMusicVolume(
      voicePlaying: _fadeVoicePlaying ?? _voicePlaying,
      fadeProgress: _fadeProgress,
    );
    if (_musicVolume == volume) return;
    await _music?.setVolume(volume);
    _musicVolume = volume;
  }

  void advance(double seconds, {double fadeProgress = 0}) {
    if (_disposed || !_running) return;
    if (fadeProgress == _fadeProgress) return;
    if (fadeProgress > 0) _fadeVoicePlaying ??= _voicePlaying;
    _fadeProgress = fadeProgress;
    unawaited(_enqueue(_setMusicVolume).catchError((Object _) {}));
  }

  Future<void> pause() {
    _running = false;
    _generation++;
    _queuedVoice = null;
    return _enqueue(() async {
      await _completion?.cancel();
      _completion = null;
      try {
        await _voice?.stop();
      } finally {
        _voicePlaying = false;
        await _music?.pause();
        await _setMusicVolume();
      }
    });
  }

  Future<void> stop() {
    _running = false;
    _generation++;
    _queuedVoice = null;
    return _enqueue(() async {
      await _completion?.cancel();
      _completion = null;
      try {
        await _voice?.stop();
      } finally {
        _voicePlaying = false;
        await _music?.stop();
      }
    });
  }

  Future<void> dispose() {
    _disposed = true;
    _running = false;
    _generation++;
    return _enqueue(() async {
      await _completion?.cancel();
      try {
        await _voice?.dispose();
      } finally {
        await _music?.dispose();
      }
    });
  }
}
