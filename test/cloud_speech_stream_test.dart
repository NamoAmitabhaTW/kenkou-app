import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/voice/cloud_speech_stream.dart';

class FakeSocket extends Stream<dynamic> implements WebSocket {
  final incoming = StreamController<dynamic>.broadcast();
  final sent = <dynamic>[];
  bool closed = false;

  @override
  Duration? pingInterval;

  void receive(Map<String, dynamic> event) => incoming.add(jsonEncode(event));

  @override
  void add(dynamic data) => sent.add(data);

  @override
  Future<void> close([int? code, String? reason]) async {
    closed = true;
  }

  @override
  StreamSubscription<dynamic> listen(
    void Function(dynamic)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      incoming.stream.listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

WebSocketSpeechStream streamFor(FakeSocket socket,
        {Future<String?> Function()? token}) =>
    WebSocketSpeechStream(
      url: 'wss://speech.example/stt',
      tokenProvider: token ?? () async => 'test',
      connect: (_, _) async => socket,
    );

Future<void> startReady(WebSocketSpeechStream stream, FakeSocket socket,
    {Map<String, dynamic> ready = const {'type': 'ready'},
    void Function(String, bool)? onResult,
    void Function(Object)? onError,
    String provider = 'google_v1_default'}) async {
  final starting = stream.start(
    exerciseId: 'patakala',
    adaptation: false,
    provider: provider,
    onResult: onResult ?? (_, _) {},
    onError: onError ?? (_) {},
  );
  await Future<void>.delayed(Duration.zero);
  socket.receive(ready);
  await starting;
}

void main() {
  late DebugPrintCallback previousPrint;
  setUp(() {
    previousPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {};
  });
  tearDown(() => debugPrint = previousPrint);

  test('服務回報 180 秒上限時剛好收滿 180 秒,多一點就失敗', () async {
    final socket = FakeSocket();
    final errors = <Object>[];
    final stream = streamFor(socket);
    await startReady(stream, socket,
        ready: {'type': 'ready', 'maxAudioSeconds': 180}, onError: errors.add);
    expect(stream.maximumAudioSeconds, 180);
    final chunk = Uint8List(6400);
    for (var i = 0; i < 900; i++) {
      stream.addAudio(chunk);
    }
    expect(errors, isEmpty);
    expect(socket.sent.whereType<Uint8List>(), hasLength(900));
    stream.addAudio(Uint8List(2));
    expect(errors, hasLength(1));
    expect(socket.sent.whereType<Uint8List>(), hasLength(900));
    await stream.cancel();
    await socket.incoming.close();
  });

  test('舊版服務沒有回報上限時是 45 秒,回報再大也不超過 180 秒', () async {
    for (final advertised in [null, 300]) {
      final socket = FakeSocket();
      final stream = streamFor(socket);
      await startReady(stream, socket, ready: {
        'type': 'ready',
        if (advertised != null) 'maxAudioSeconds': advertised,
      });
      expect(stream.maximumAudioSeconds, advertised == null ? 45 : 180);
      await stream.cancel();
      await socket.incoming.close();
    }
  });

  test('帶 App Check 權杖連線,送錄音、收暫時與定稿結果,stop 之後等 done', () async {
    final socket = FakeSocket();
    final results = <String>[];
    final errors = <Object>[];
    String? usedToken;
    final stream = WebSocketSpeechStream(
      url: 'wss://speech.example/stt',
      tokenProvider: () async => 'test-only-token',
      connect: (url, token) async {
        usedToken = token;
        return socket;
      },
    );
    await startReady(stream, socket,
        ready: {'type': 'ready', 'provider': 'google_v1_default'},
        onResult: (text, isFinal) => results.add('$isFinal:$text'),
        onError: errors.add);
    expect(usedToken, 'test-only-token');
    final start = jsonDecode(socket.sent.first as String);
    expect(start, {
      'type': 'start',
      'exerciseId': 'patakala',
      'adaptation': false,
      'provider': 'google_v1_default',
    });

    stream.addAudio(Uint8List(3200));
    socket.receive({'type': 'result', 'transcript': '怕', 'isFinal': false});
    await Future<void>.delayed(Duration.zero);
    stream.addAudio(Uint8List(3200));
    final finishing = stream.finish();
    expect(jsonDecode(socket.sent.last as String)['type'], 'stop');
    stream.addAudio(Uint8List(2));
    expect(socket.sent.whereType<Uint8List>(), hasLength(2));
    socket.receive({'type': 'result', 'transcript': '怕怕', 'isFinal': true});
    socket.receive({'type': 'done', 'audioSeconds': 0.2, 'totalBilledSeconds': 1});
    final summary = await finishing;
    expect(summary.audioSeconds, 0.2);
    expect(summary.billedSeconds, 1);
    expect(results, ['false:怕', 'true:怕怕']);
    expect(errors, isEmpty);
    expect(socket.closed, isTrue);
    await stream.cancel();
    await socket.incoming.close();
  });

  test('連線中取消:晚到的連線會被關掉,而且一段錄音都沒送', () async {
    final socket = FakeSocket();
    final connection = Completer<WebSocket>();
    final connecting = Completer<void>();
    final stream = WebSocketSpeechStream(
      url: 'wss://speech.example/stt',
      tokenProvider: () async => 'test',
      connect: (_, _) {
        connecting.complete();
        return connection.future;
      },
    );
    final starting = stream.start(
      exerciseId: 'pa_8',
      adaptation: false,
      provider: 'google_v1_default',
      onResult: (_, _) {},
      onError: (_) {},
    );
    final rejected =
        expectLater(starting, throwsA(isA<SpeechStreamException>()));
    await connecting.future;
    await stream.cancel();
    connection.complete(socket);
    await rejected;
    expect(socket.closed, isTrue);
    expect(socket.sent, isEmpty);
    await socket.incoming.close();
  });

  test('done 回報的秒數跟送出去的不一致就當成失敗', () async {
    final socket = FakeSocket();
    final errors = <Object>[];
    final stream = streamFor(socket);
    await startReady(stream, socket,
        ready: {'type': 'ready', 'maxAudioSeconds': 180}, onError: errors.add);
    stream.addAudio(Uint8List(6400));
    final rejected =
        expectLater(stream.finish(), throwsA(isA<SpeechStreamException>()));
    socket.receive({'type': 'done', 'audioSeconds': 0.1});
    await rejected;
    expect(errors, hasLength(1));
    await stream.cancel();
    await socket.incoming.close();
  });

  test('沒呼叫 finish 服務就結束(到了上限):completed 正常完成', () async {
    final socket = FakeSocket();
    final errors = <Object>[];
    final stream = streamFor(socket);
    await startReady(stream, socket,
        ready: {'type': 'ready', 'maxAudioSeconds': 1}, onError: errors.add);
    stream.addAudio(Uint8List(6400));
    socket.receive({'type': 'done', 'audioSeconds': 0.2, 'totalBilledSeconds': 1});
    final summary = await stream.completed;
    expect(summary.audioSeconds, closeTo(0.2, 0.000001));
    expect(errors, isEmpty);
    await stream.cancel();
    await socket.incoming.close();
  });

  test('ready 回報的模型跟要求的不一樣就當成失敗', () async {
    final socket = FakeSocket();
    final stream = streamFor(socket);
    await expectLater(
      startReady(stream, socket,
          ready: {'type': 'ready', 'provider': 'chirp_3'},
          provider: 'google_v1_default'),
      throwsA(isA<SpeechStreamException>()),
    );
    expect(socket.closed, isTrue);
    await stream.cancel();
    await socket.incoming.close();
  });

  test('連線意外中斷:finish 失敗,不會自己重連', () async {
    final socket = FakeSocket();
    var connections = 0;
    final errors = <Object>[];
    final stream = WebSocketSpeechStream(
      url: 'wss://speech.example/stt',
      tokenProvider: () async => 'test',
      connect: (_, _) async {
        connections++;
        return socket;
      },
    );
    await startReady(stream, socket, onError: errors.add);
    await socket.incoming.close();
    await expectLater(stream.finish(), throwsA(isA<SpeechStreamException>()));
    expect(errors, hasLength(1));
    expect(connections, 1);
    await stream.cancel();
  });

  test('沒有權杖、位址不安全、模型不對,都不會開連線', () async {
    Future<void> rejects(String url, String provider,
        Future<String?> Function() token) async {
      final stream = WebSocketSpeechStream(
        url: url,
        tokenProvider: token,
        connect: (_, _) async => throw StateError('不該連線'),
      );
      await expectLater(
        stream.start(
          exerciseId: 'pa_8',
          adaptation: false,
          provider: provider,
          onResult: (_, _) {},
          onError: (_) {},
        ),
        throwsA(isA<SpeechStreamException>()),
      );
      await stream.cancel();
    }

    await rejects('wss://speech.example/stt', 'google_v1_default', () async => null);
    await rejects('ws://speech.example/stt', 'google_v1_default', () async => 'test');
    await rejects('wss://speech.example/stt?key=1', 'google_v1_default', () async => 'test');
    await rejects('wss://speech.example/stt', 'chirp_2', () async => 'test');
  });

  group('有沒有設定辨識服務', () {
    tearDown(() {
      debugSpeechStreamUrl = null;
      debugSpeechStreamOverride = null;
    });

    test('網址是空字串(clone 的人沒帶 STT_STREAM_URL):沒設定', () {
      debugSpeechStreamUrl = '';
      expect(isSpeechServiceConfigured, isFalse);
    });

    test('網址不是 wss(ws、http、亂打):當成沒設定,不會明文送權杖', () {
      for (final url in ['ws://speech.example/stt', 'https://speech.example/stt', 'speech.example']) {
        debugSpeechStreamUrl = url;
        expect(isSpeechServiceConfigured, isFalse, reason: url);
      }
    });

    test('有網址、或測試換了假串流:有設定', () {
      debugSpeechStreamUrl = 'wss://speech.example/stt';
      expect(isSpeechServiceConfigured, isTrue);

      debugSpeechStreamUrl = '';
      debugSpeechStreamOverride = () => throw StateError('不會被叫到');
      expect(isSpeechServiceConfigured, isTrue);
    });

    test('程式裡沒有預設網址', () {
      if (const bool.hasEnvironment('STT_STREAM_URL')) return;
      expect(kSpeechStreamUrl, isEmpty);
    });

    test('沒設定時叫醒服務什麼都不做', () async {
      debugSpeechStreamUrl = '';
      await warmUpSpeechService();
    });
  });
}
