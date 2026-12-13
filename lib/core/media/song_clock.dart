import 'dart:math' as math;

class SongClock {
  SongClock({double Function()? now}) {
    final watch = Stopwatch()..start();
    _now = now ?? () => watch.elapsedMicroseconds / 1000000;
  }

  late final double Function() _now;
  double _position = 0;
  double _anchor = 0;
  double _last = 0;
  double _graceElapsed = 0;
  bool _completed = false;
  bool _running = false;

  double get seconds {
    final value = _position + (_running ? _now() - _anchor : 0);
    _last = math.max(_last, value);
    return _last;
  }

  double get graceSeconds =>
      !_completed ? 0 : _graceElapsed + (_running ? _now() - _anchor : 0);

  void synchronize(double position) {
    if (_completed || !position.isFinite || position < 0) return;
    _position = position;
    _anchor = _now();
  }

  void resume() {
    if (_running) return;
    _anchor = _now();
    _running = true;
  }

  void pause() {
    if (!_running) return;
    final elapsed = _now() - _anchor;
    _position += elapsed;
    _last = math.max(_last, _position);
    if (_completed) _graceElapsed += elapsed;
    _running = false;
  }

  void complete({double? duration}) {
    if (_completed) return;
    final now = _now();
    final position = _position + (_running ? now - _anchor : 0);
    _position = duration != null && duration.isFinite && duration >= 0
        ? duration
        : position;
    _last = math.max(_last, _position);
    _anchor = now;
    _graceElapsed = 0;
    _completed = true;
  }
}
