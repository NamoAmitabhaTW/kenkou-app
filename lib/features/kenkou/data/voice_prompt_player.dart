import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

import '../../../core/debug_log.dart';
import '../../../core/media/audio_session.dart';
import '../domain/voice_prompts.dart';

class VoicePromptPlayer {
  VoicePromptPlayer({AudioPlayer? player, bool whileRecording = true})
      : _player = player ?? AudioPlayer() {
    unawaited(_player
        .setAudioContext(
            AudioSession.motionPlaybackContext(whileRecording: whileRecording))
        .catchError((Object e) => debugLog('KENKOU', '口令播放器設定失敗:$e')));
    unawaited(_player
        .setReleaseMode(ReleaseMode.stop)
        .catchError((Object e) => debugLog('KENKOU', '口令播放器設定失敗:$e')));
    _done = _player.onPlayerComplete.listen((_) => _onComplete());
  }

  static const _gap = Duration(milliseconds: 150);

  final AudioPlayer _player;
  late final StreamSubscription<void> _done;
  final _queue = <String>[];
  String? _current;
  bool _disposed = false;
  Timer? _gapTimer;
  final _idleWaiters = <Completer<void>>[];

  String? get current => _current;

  bool get isPlaying => _current != null;

  Future<void> idle() {
    if (_current == null && _queue.isEmpty) return Future.value();
    final waiter = Completer<void>();
    _idleWaiters.add(waiter);
    return waiter.future;
  }

  void _notifyIdle() {
    final waiters = List.of(_idleWaiters);
    _idleWaiters.clear();
    for (final waiter in waiters) {
      if (!waiter.isCompleted) waiter.complete();
    }
  }

  void say(List<String> clips) {
    if (_disposed || clips.isEmpty) return;
    _gapTimer?.cancel();
    _queue
      ..clear()
      ..addAll(clips);
    unawaited(_playNext());
  }

  void sayNext(List<String> clips) {
    if (_disposed || clips.isEmpty) return;
    final current = _current;
    if (current == VoicePrompts.stepDone || current == VoicePrompts.skipped) {
      _queue
        ..clear()
        ..addAll(clips);
      return;
    }
    say(clips);
  }

  void _onComplete() {
    debugLog('KENKOU', '口令 $_current 播完');
    _gapTimer?.cancel();
    if (_queue.isEmpty) {
      unawaited(_playNext());
      return;
    }
    _gapTimer = Timer(_gap, () => unawaited(_playNext()));
  }

  Future<void> _playNext() async {
    if (_disposed) return;
    if (_queue.isEmpty) {
      _current = null;
      _notifyIdle();
      return;
    }
    final clip = _queue.removeAt(0);
    _current = clip;
    try {
      await _player.stop();
      if (_disposed || _current != clip) return;
      await _player.play(AssetSource('kenkou/voice/$clip.m4a'));
      debugLog('KENKOU', '口令 $clip 開始播');
    } catch (e) {
      debugLog('KENKOU', '口令 $clip 播不出來:$e');
      if (_current == clip) unawaited(_playNext());
    }
  }

  void stop() {
    _gapTimer?.cancel();
    _queue.clear();
    _current = null;
    _notifyIdle();
    unawaited(_player.stop().catchError((Object _) {}));
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _gapTimer?.cancel();
    _queue.clear();
    _current = null;
    _notifyIdle();
    unawaited(_done.cancel());
    unawaited(_player.dispose().catchError((Object _) {}));
  }
}
