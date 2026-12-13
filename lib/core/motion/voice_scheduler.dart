import 'song_timeline.dart';

class VoiceScheduler {
  VoiceScheduler(List<SongVoice> voices) : _voices = List.unmodifiable(voices) {
    for (var index = 1; index < _voices.length; index++) {
      if (_voices[index].at < _voices[index - 1].at) {
        throw ArgumentError('voices 必須依時間排序');
      }
    }
  }

  final List<SongVoice> _voices;
  int _nextIndex = 0;
  bool _paused = false;

  bool get isPaused => _paused;

  SongVoice? takeDue(double seconds) {
    final voice = _consumeThrough(seconds);
    return _paused ? null : voice;
  }

  void pause(double seconds) {
    _consumeThrough(seconds);
    _paused = true;
  }

  void resume(double seconds) {
    _checkSeconds(seconds);
    if (!_paused) return;
    _consumeThrough(seconds);
    _paused = false;
  }

  void reset() {
    _nextIndex = 0;
    _paused = false;
  }

  SongVoice? _consumeThrough(double seconds) {
    _checkSeconds(seconds);
    SongVoice? latest;
    while (_nextIndex < _voices.length && _voices[_nextIndex].at <= seconds) {
      latest = _voices[_nextIndex++];
    }
    return latest;
  }
}

double backgroundMusicVolume({
  required bool voicePlaying,
  double fadeProgress = 0,
}) {
  if (!fadeProgress.isFinite) {
    throw ArgumentError.value(fadeProgress, 'fadeProgress', '必須是有限數值');
  }
  final progress = fadeProgress.clamp(0.0, 1.0).toDouble();
  return (voicePlaying ? 0.4 : 0.85) * (1 - progress);
}

void _checkSeconds(double seconds) {
  if (!seconds.isFinite || seconds < 0) {
    throw ArgumentError.value(seconds, 'seconds', '必須是非負有限秒數');
  }
}
