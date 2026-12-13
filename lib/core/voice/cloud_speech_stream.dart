import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../debug_log.dart';
import '../media/speech_pcm.dart';

const kSpeechStreamUrl =
    String.fromEnvironment('STT_STREAM_URL', defaultValue: '');

@visibleForTesting
String? debugSpeechStreamUrl;

String get _speechStreamUrl {
  final url = debugSpeechStreamUrl ?? kSpeechStreamUrl;
  return Uri.tryParse(url)?.scheme == 'wss' ? url : '';
}

bool get isSpeechServiceConfigured =>
    debugSpeechStreamOverride != null || _speechStreamUrl.isNotEmpty;

const kMaxStreamingSeconds = 180;

const kSpeechBytesPerSecond = kSpeechSampleRate * 2;

const kSpeechMaxChunkBytes = 6400;

const _fallbackStreamingSeconds = 45;

const kSpeechProviders = {'google_v1_default', 'chirp_3'};

class SpeechStreamException implements Exception {
  const SpeechStreamException(this.message);
  final String message;

  @override
  String toString() => message;
}

class SpeechStreamSummary {
  const SpeechStreamSummary({required this.audioSeconds, this.billedSeconds});
  final double audioSeconds;
  final double? billedSeconds;
}

abstract class SpeechStreamConnection {
  Future<SpeechStreamSummary> get completed;

  int get maximumAudioSeconds;

  Future<void> start({
    required String exerciseId,
    required bool adaptation,
    required String provider,
    required void Function(String transcript, bool isFinal) onResult,
    required void Function(Object error) onError,
  });

  void addAudio(Uint8List bytes);

  Future<SpeechStreamSummary> finish();

  Future<void> cancel();
}

SpeechStreamConnection Function()? debugSpeechStreamOverride;

SpeechStreamConnection createSpeechStream() =>
    debugSpeechStreamOverride?.call() ??
    WebSocketSpeechStream(
      url: _speechStreamUrl,
      tokenProvider: () => FirebaseAppCheck.instance.getToken(),
    );

Future<void> warmUpSpeechService() async {
  if (debugSpeechStreamOverride != null) return;
  final socketUri = Uri.tryParse(_speechStreamUrl);
  if (socketUri == null || socketUri.host.isEmpty) return;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    final request =
        await client.getUrl(socketUri.replace(scheme: 'https', path: '/'));
    final response = await request.close().timeout(const Duration(seconds: 10));
    await response.drain<void>();
    debugLog('STT', '叫醒服務:HTTP ${response.statusCode}');
  } catch (e) {
    debugLog('STT', '叫醒服務失敗:$e');
  } finally {
    client.close(force: true);
  }
}

class WebSocketSpeechStream implements SpeechStreamConnection {
  WebSocketSpeechStream({
    required this.url,
    required this.tokenProvider,
    this.connect = _connect,
  }) {
    _ready.future.ignore();
    _done.future.ignore();
  }

  static Future<WebSocket> _connect(String url, String token) =>
      WebSocket.connect(url, headers: {'X-Firebase-AppCheck': token});

  final String url;
  final Future<String?> Function() tokenProvider;
  final Future<WebSocket> Function(String url, String token) connect;

  final _ready = Completer<void>();
  final _done = Completer<SpeechStreamSummary>();
  final _clock = Stopwatch();
  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  void Function(String, bool)? _onResult;
  void Function(Object)? _onError;
  bool _started = false;
  bool _closed = false;
  bool _stopping = false;
  bool _failed = false;
  String? _provider;
  int _audioBytes = 0;
  int _maximumAudioSeconds = _fallbackStreamingSeconds;

  @override
  Future<SpeechStreamSummary> get completed => _done.future;

  @override
  int get maximumAudioSeconds => _maximumAudioSeconds;

  void _log(String message) =>
      debugLog('STT', '${_clock.elapsedMilliseconds}ms $message');

  @override
  Future<void> start({
    required String exerciseId,
    required bool adaptation,
    required String provider,
    required void Function(String, bool) onResult,
    required void Function(Object) onError,
  }) async {
    if (_started || _closed) throw StateError('一條串流只能開一次。');
    _started = true;
    _provider = provider;
    _clock.start();
    _log('開始 $provider $exerciseId 提示詞 ${adaptation ? '開' : '關'}');
    _onResult = onResult;
    _onError = onError;
    try {
      if (!kSpeechProviders.contains(provider)) {
        throw const SpeechStreamException('即時辨識模型設定不正確。');
      }
      final uri = Uri.tryParse(url);
      if (uri == null ||
          uri.scheme != 'wss' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment) {
        throw const SpeechStreamException('尚未設定安全的即時辨識服務位址。');
      }
      final token = await tokenProvider().timeout(const Duration(seconds: 15));
      if (_closed) throw const SpeechStreamException('即時辨識已取消。');
      if (token == null || token.isEmpty) {
        throw const SpeechStreamException('App 驗證未通過,請先檢查 App Check。');
      }
      final connecting = connect(uri.toString(), token).then((socket) {
        if (_closed) unawaited(socket.close());
        return socket;
      });
      final socket = await connecting.timeout(const Duration(seconds: 15));
      if (_closed) {
        await socket.close();
        throw const SpeechStreamException('即時辨識已取消。');
      }
      _socket = socket;
      _log('已連上');
      socket.pingInterval = const Duration(seconds: 10);
      _subscription = socket.listen(
        _receive,
        onError: (Object _) =>
            _fail(const SpeechStreamException('即時辨識連線中斷,請重新開始。')),
        onDone: () {
          if (!_done.isCompleted && !_closed) {
            _fail(const SpeechStreamException('連線提前結束,尚未取得完整結果。'));
          }
        },
      );
      socket.add(jsonEncode({
        'type': 'start',
        'exerciseId': exerciseId,
        'adaptation': adaptation,
        'provider': provider,
      }));
      await _ready.future.timeout(const Duration(seconds: 15));
    } catch (error) {
      final safe = error is SpeechStreamException
          ? error
          : const SpeechStreamException('無法連上即時辨識,請檢查網路與 App 驗證。');
      _fail(safe);
      throw safe;
    }
  }

  static const _maxMessageChars = 65536;

  void _receive(dynamic message) {
    if (_closed) return;
    try {
      if (message is! String || message.length > _maxMessageChars) {
        throw const FormatException();
      }
      final data = jsonDecode(message) as Map<String, dynamic>;
      switch (data['type']) {
        case 'ready':
          _handleReady(data);
        case 'result':
          _handleResult(data);
        case 'done':
          _handleDone(data);
        case 'error':
          _log('服務回報錯誤 ${data['code']}');
          _fail(const SpeechStreamException('即時辨識服務無法完成,請稍後重新開始。'));
        default:
          throw const FormatException();
      }
    } catch (_) {
      _fail(const SpeechStreamException('即時辨識回應不完整,請重新開始。'));
    }
  }

  void _handleReady(Map<String, dynamic> data) {
    if (_ready.isCompleted) throw const FormatException();
    if (data['provider'] != null && data['provider'] != _provider) {
      throw const FormatException();
    }
    final advertised = data['maxAudioSeconds'] ?? _fallbackStreamingSeconds;
    if (advertised is! int || advertised <= 0) {
      throw const FormatException();
    }
    _maximumAudioSeconds =
        advertised > kMaxStreamingSeconds ? kMaxStreamingSeconds : advertised;
    _log('服務準備好了,上限 $_maximumAudioSeconds 秒');
    _ready.complete();
  }

  void _handleResult(Map<String, dynamic> data) {
    if (!_ready.isCompleted ||
        data['transcript'] is! String ||
        data['isFinal'] is! bool) {
      throw const FormatException();
    }
    _onResult?.call(data['transcript'] as String, data['isFinal'] as bool);
  }

  void _handleDone(Map<String, dynamic> data) {
    final audioSeconds = data['audioSeconds'];
    final billedSeconds = data['totalBilledSeconds'];
    if (!_ready.isCompleted ||
        _done.isCompleted ||
        audioSeconds is! num ||
        !audioSeconds.isFinite ||
        audioSeconds < 0 ||
        audioSeconds > _maximumAudioSeconds ||
        (audioSeconds - _audioBytes / kSpeechBytesPerSecond).abs() > 0.000001 ||
        (billedSeconds != null &&
            (billedSeconds is! num ||
                !billedSeconds.isFinite ||
                billedSeconds < 0))) {
      throw const FormatException();
    }
    _log('結束:錄音 $audioSeconds 秒、計費 ${billedSeconds ?? '-'} 秒');
    _clock.stop();
    _done.complete(SpeechStreamSummary(
      audioSeconds: audioSeconds.toDouble(),
      billedSeconds: (billedSeconds as num?)?.toDouble(),
    ));
    _closed = true;
    unawaited(_socket?.close());
  }

  @override
  void addAudio(Uint8List bytes) {
    if (_closed || _stopping || !_ready.isCompleted || _failed) return;
    if (bytes.isEmpty ||
        bytes.length.isOdd ||
        bytes.length > kSpeechMaxChunkBytes ||
        _audioBytes + bytes.length > kSpeechBytesPerSecond * _maximumAudioSeconds) {
      _fail(const SpeechStreamException('錄音格式或長度超出即時辨識範圍。'));
      return;
    }
    try {
      _socket!.add(bytes);
      _audioBytes += bytes.length;
    } catch (_) {
      _fail(const SpeechStreamException('錄音傳送中斷,請重新開始。'));
    }
  }

  @override
  Future<SpeechStreamSummary> finish() async {
    if (!_started) throw StateError('串流還沒開始。');
    if (!_closed && !_stopping) {
      try {
        _socket!.add(jsonEncode({'type': 'stop'}));
        _stopping = true;
        _log('送出 stop,已送 ${_audioBytes * 1000 ~/ kSpeechBytesPerSecond} ms 錄音');
      } catch (_) {
        _fail(const SpeechStreamException('錄音傳送中斷,請重新開始。'));
      }
    }
    try {
      return await _done.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      const error = SpeechStreamException('等待完整辨識結果逾時,請重新開始。');
      _fail(error);
      throw error;
    }
  }

  void _fail(Object error) {
    if (_failed || _closed) return;
    _failed = true;
    _closed = true;
    _log('失敗:$error');
    _clock.stop();
    if (!_ready.isCompleted) _ready.completeError(error);
    if (!_done.isCompleted) _done.completeError(error);
    unawaited(_socket?.close());
    _onError?.call(error);
  }

  @override
  Future<void> cancel() async {
    if (!_closed) {
      _log('取消');
      _clock.stop();
    }
    _closed = true;
    const error = SpeechStreamException('即時辨識已取消。');
    if (!_ready.isCompleted) _ready.completeError(error);
    if (!_done.isCompleted) _done.completeError(error);
    await _subscription?.cancel();
    await _socket?.close();
  }
}
