import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../debug_log.dart';
import 'cloud_speech_stream.dart';
import 'syllable.dart';
import 'transcript_syllables.dart';

const kSpeechProvider =
    String.fromEnvironment('STT_PROVIDER', defaultValue: 'chirp_3');

const kGameSpeechProvider =
    String.fromEnvironment('STT_GAME_PROVIDER', defaultValue: 'chirp_3');

const kSpeechAdaptation =
    bool.fromEnvironment('STT_ADAPTATION', defaultValue: true);

class CloudSyllableListener with WidgetsBindingObserver {
  CloudSyllableListener({
    this.provider = kSpeechProvider,
    this.adaptation = kSpeechAdaptation,
    bool requireStable = false,
    SpeechStreamConnection Function()? connect,
  })  : _connect = connect ?? createSpeechStream,
        _parser = TranscriptSyllableParser(requireStable: requireStable) {
    WidgetsBinding.instance.addObserver(this);
  }

  static const frameBytes = 3200;

  static const maxPendingFrames = 15;

  static const renewMarginSeconds = 10;

  static const finishTimeout = Duration(seconds: 6);

  static const latency = Duration(milliseconds: 700);

  static const spacing = Duration(milliseconds: 500);

  final String provider;
  final bool adaptation;
  final SpeechStreamConnection Function() _connect;
  final _hits = StreamController<SyllableHit>.broadcast();
  final TranscriptSyllableParser _parser;
  final _pending = <Uint8List>[];

  Uint8List _carry = Uint8List(0);

  SpeechStreamConnection? _stream;
  String? _exerciseId;
  bool _ready = false;
  int _sentBytes = 0;

  int _generation = 0;
  bool _disposed = false;

  bool _finishing = false;
  String _lastHeard = '';
  String? _error;

  DateTime? _lastOnset;

  void Function(String reason)? onStopped;

  Stream<SyllableHit> get hits => _hits.stream;

  String get lastHeard => _lastHeard;

  bool get isListening => _ready;

  String? get error => _error;

  Future<bool> start({required String exerciseId}) async {
    if (_disposed) return false;
    _exerciseId = exerciseId;
    _finishing = false;
    _error = null;
    _lastHeard = '';
    _lastOnset = null;
    _carry = Uint8List(0);
    _pending.clear();
    if (await _open()) return true;
    final generation = _generation;
    await Future<void>.delayed(retryDelay);
    if (_disposed || generation != _generation || _exerciseId != exerciseId) {
      return false;
    }
    debugLog('STT', '再試一次連線');
    return _open();
  }

  static const retryDelay = Duration(milliseconds: 1500);

  Future<bool> _open() async {
    final generation = ++_generation;
    unawaited(_dropStream());
    _parser.reset();
    final stream = _connect();
    _stream = stream;
    _sentBytes = 0;
    try {
      await stream
          .start(
            exerciseId: _exerciseId!,
            adaptation: adaptation,
            provider: provider,
            onResult: (text, isFinal) {
              if (generation == _generation) _onResult(text, isFinal);
            },
            onError: (error) {
              if (generation == _generation) _stopUnexpectedly('$error');
            },
          )
          .timeout(const Duration(seconds: 20));
    } catch (error) {
      if (generation != _generation) return false;
      _error = '$error';
      debugLog('STT', '串流連不上:$error');
      await _dropStream();
      return false;
    }
    if (generation != _generation) return false;
    _ready = true;
    unawaited(stream.completed.then(
      (_) {
        if (generation == _generation && !_finishing) unawaited(_renew());
      },
      onError: (Object _) {},
    ));
    final pending = List.of(_pending);
    _pending.clear();
    pending.forEach(_send);
    return true;
  }

  Future<void> _renew() async {
    if (_disposed || _exerciseId == null) return;
    debugLog('STT', '串流快到上限,換一條新的');
    if (!await _open() && !_disposed && _exerciseId != null) {
      _stopUnexpectedly(_error ?? '換新的串流失敗');
    }
  }

  void feed(Uint8List pcm) {
    if (_stream == null || _finishing || pcm.isEmpty) return;
    final bytes = _carry.isEmpty
        ? pcm
        : (BytesBuilder(copy: false)
              ..add(_carry)
              ..add(pcm))
            .takeBytes();
    var offset = 0;
    while (bytes.length - offset >= frameBytes) {
      _send(bytes.sublist(offset, offset + frameBytes));
      offset += frameBytes;
    }
    _carry = bytes.sublist(offset);
  }

  void _send(Uint8List frame) {
    final stream = _stream;
    if (stream == null) return;
    if (!_ready) {
      _pending.add(frame);
      if (_pending.length > maxPendingFrames) _pending.removeAt(0);
      return;
    }
    final seconds = stream.maximumAudioSeconds;
    final usable = seconds > renewMarginSeconds * 2
        ? seconds - renewMarginSeconds
        : seconds;
    if (_sentBytes + frame.length > usable * kSpeechBytesPerSecond) {
      _ready = false;
      _pending.add(frame);
      unawaited(_renew());
      return;
    }
    _sentBytes += frame.length;
    stream.addAudio(frame);
  }

  void _onResult(String text, bool isFinal) {
    _lastHeard = text;
    final heard = _parser.consume(text, isFinal: isFinal);
    debugLog(
        'STT',
        '${isFinal ? '定稿' : '暫時'}「$text」'
            '${heard.isEmpty ? '' : ' → ${heard.map((item) => item.syllable.label).join()}'}');
    if (heard.isEmpty || _hits.isClosed) return;
    final receivedAt = DateTime.now();
    for (var i = 0; i < heard.length; i++) {
      var onset =
          receivedAt.subtract(latency + spacing * (heard.length - 1 - i));
      final earliest = _lastOnset?.add(spacing);
      if (earliest != null && onset.isBefore(earliest)) onset = earliest;
      _lastOnset = onset;
      _hits.add(SyllableHit(heard[i].syllable, heard[i].char, onset));
    }
  }

  Future<bool> finish({Duration timeout = finishTimeout}) async {
    final stream = _stream;
    if (_disposed || stream == null || !_ready || _finishing) {
      await stop();
      return false;
    }
    _finishing = true;
    final generation = _generation;
    final tail = _carry;
    _carry = Uint8List(0);
    if (tail.isNotEmpty &&
        tail.length.isEven &&
        _sentBytes + tail.length <= stream.maximumAudioSeconds * kSpeechBytesPerSecond) {
      _sentBytes += tail.length;
      stream.addAudio(tail);
    }
    var done = false;
    try {
      await stream.finish().timeout(timeout);
      done = true;
    } catch (error) {
      debugLog('STT', '沒等到最後的結果:$error');
    }
    if (generation == _generation) await stop();
    return done;
  }

  Future<void> stop() async {
    ++_generation;
    _finishing = false;
    _exerciseId = null;
    _pending.clear();
    _carry = Uint8List(0);
    await _dropStream();
  }

  Future<void> _dropStream() async {
    final stream = _stream;
    _stream = null;
    _ready = false;
    if (stream == null) return;
    try {
      await stream.cancel();
    } catch (_) {
    }
  }

  void _stopUnexpectedly(String reason) {
    if (_disposed) return;
    _error = reason;
    debugLog('STT', '串流停了:$reason');
    unawaited(stop());
    onStopped?.call(reason);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (_stream != null) _stopUnexpectedly('App 到背景,語音辨識先停下來');
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    onStopped = null;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(stop());
    _hits.close();
  }
}
