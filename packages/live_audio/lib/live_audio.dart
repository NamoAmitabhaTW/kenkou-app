import 'package:flutter/services.dart';

class LiveAudio {
  static const MethodChannel _channel = MethodChannel('live_audio/method');
  static const EventChannel _micChannel = EventChannel('live_audio/mic');
  static const EventChannel _playbackChannel =
      EventChannel('live_audio/playback');
  static const EventChannel _diagnosticChannel =
      EventChannel('live_audio/diagnostics');

  static Stream<Uint8List> get mic =>
      _micChannel.receiveBroadcastStream().map((e) => e as Uint8List);

  static Stream<bool> get playing =>
      _playbackChannel.receiveBroadcastStream().map((e) => e as bool);

  static Stream<String> get diagnostics =>
      _diagnosticChannel.receiveBroadcastStream().map((e) => e as String);

  static Future<void> start({bool echoCancel = true}) =>
      _channel.invokeMethod<void>('start', {'echoCancel': echoCancel});

  static Future<void> play(Uint8List pcm) =>
      _channel.invokeMethod<void>('play', pcm);

  static Future<void> flush() => _channel.invokeMethod<void>('flush');

  static Future<void> stop() => _channel.invokeMethod<void>('stop');
}
