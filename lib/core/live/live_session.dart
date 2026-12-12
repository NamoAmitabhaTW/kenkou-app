import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';

import '../debug_log.dart';
import '../media/speech_pcm.dart';

class LiveSession {
  LiveSession._(this._socket, {required this.minutes});

  static const _wsBase = 'wss://generativelanguage.googleapis.com/ws/'
      'google.ai.generativelanguage.v1beta.GenerativeService.'
      'BidiGenerateContentConstrained';

  static FirebaseFunctions get _functions =>
      FirebaseFunctions.instanceFor(region: 'asia-east1');

  final WebSocket _socket;

  final int minutes;

  final _events = StreamController<LiveEvent>.broadcast();
  final _setupComplete = Completer<void>();
  bool _closed = false;

  Stream<LiveEvent> get events => _events.stream;

  static Future<LiveSession> connect({
    required String activity,
    required String elderName,
    required List<String> familyNames,
    Map<String, Object?> extra = const {},
  }) async {
    final result = await _functions.httpsCallable('createLiveSession').call({
      ...extra,
      'activity': activity,
      'elderName': elderName,
      'familyNames': familyNames,
    });
    final data = Map<String, Object?>.from(result.data as Map);
    final token = data['token'] as String;
    final model = data['model'] as String;
    final minutes = data['minutes'] as int;

    final socket = await WebSocket.connect(
      '$_wsBase?access_token=${Uri.encodeQueryComponent(token)}',
    );
    final session = LiveSession._(socket, minutes: minutes);
    session._listen();
    try {
      session._send({
        'setup': {'model': 'models/$model'},
      });
      await session._setupComplete.future.timeout(const Duration(seconds: 15));
    } catch (_) {
      unawaited(session.close());
      rethrow;
    }
    return session;
  }

  void sendAudio(Uint8List pcm) => _send({
        'realtimeInput': {
          'audio': {'data': base64Encode(pcm), 'mimeType': 'audio/pcm;rate=$kSpeechSampleRate'},
        },
      });

  void sendImage(Uint8List jpeg) => _send({
        'realtimeInput': {
          'video': {'data': base64Encode(jpeg), 'mimeType': 'image/jpeg'},
        },
      });

  void sendText(String text) => _send({
        'clientContent': {
          'turns': [
            {
              'role': 'user',
              'parts': [
                {'text': text},
              ],
            },
          ],
          'turnComplete': true,
        },
      });

  void sendToolResponse(LiveFunctionCall call, Map<String, Object?> response) =>
      _send({
        'toolResponse': {
          'functionResponses': [
            {'id': call.id, 'name': call.name, 'response': response},
          ],
        },
      });

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _socket.close();
  }

  void _send(Map<String, Object?> message) {
    if (_closed || _socket.readyState != WebSocket.open) return;
    _socket.add(jsonEncode(message));
  }

  void _listen() {
    _socket.listen(
      (frame) {
        final text = frame is String ? frame : utf8.decode(frame as List<int>);
        _handle(jsonDecode(text) as Map<String, Object?>);
      },
      onDone: () {
        _closed = true;
        if (!_setupComplete.isCompleted) {
          _setupComplete.completeError(StateError('Live 在 setupComplete 之前就關閉連線'));
        }
        _events.add(LiveClosed(_socket.closeCode, _socket.closeReason));
        _events.close();
      },
      onError: (Object error) => debugLog('LIVE', '連線錯誤:$error'),
      cancelOnError: false,
    );
  }

  void _handle(Map<String, Object?> message) {
    if (message.containsKey('setupComplete') && !_setupComplete.isCompleted) {
      _setupComplete.complete();
    }

    final toolCall = message['toolCall'] as Map<String, Object?>?;
    if (toolCall != null) {
      final calls = (toolCall['functionCalls'] as List<Object?>? ?? [])
          .cast<Map<String, Object?>>()
          .map(LiveFunctionCall.fromJson)
          .toList();
      _events.add(LiveToolCall(calls));
    }

    final usage = message['usageMetadata'] as Map<String, Object?>?;
    if (usage != null) _events.add(LiveUsage(usage));

    final voice = message['voiceActivity'] as Map<String, Object?>?;
    if (voice != null) {
      _events.add(LiveVoiceActivity(voice['type'] == 'ACTIVITY_START'));
    }

    if (message.containsKey('goAway')) {
      debugLog('LIVE', 'GoAway:${message['goAway']}');
    }

    final content = message['serverContent'] as Map<String, Object?>?;
    if (content == null) return;

    final turn = content['modelTurn'] as Map<String, Object?>?;
    for (final part in (turn?['parts'] as List<Object?>? ?? [])
        .cast<Map<String, Object?>>()) {
      final inline = part['inlineData'] as Map<String, Object?>?;
      final data = inline?['data'] as String?;
      if (data != null) _events.add(LiveAudioOut(base64Decode(data)));
    }

    final transcript = (content['outputTranscription']
        as Map<String, Object?>?)?['text'] as String?;
    if (transcript != null && transcript.isNotEmpty) {
      _events.add(LiveTranscript(transcript));
    }
    if (content['interrupted'] == true) _events.add(const LiveInterrupted());
    if (content['waitingForInput'] == true) {
      _events.add(const LiveWaitingForInput());
    }
    if (content['turnComplete'] == true) _events.add(const LiveTurnComplete());
  }
}

sealed class LiveEvent {
  const LiveEvent();
}

class LiveAudioOut extends LiveEvent {
  const LiveAudioOut(this.pcm);
  final Uint8List pcm;
}

class LiveTranscript extends LiveEvent {
  const LiveTranscript(this.text);
  final String text;
}

class LiveTurnComplete extends LiveEvent {
  const LiveTurnComplete();
}

class LiveInterrupted extends LiveEvent {
  const LiveInterrupted();
}

class LiveWaitingForInput extends LiveEvent {
  const LiveWaitingForInput();
}

class LiveToolCall extends LiveEvent {
  const LiveToolCall(this.calls);
  final List<LiveFunctionCall> calls;
}

class LiveVoiceActivity extends LiveEvent {
  const LiveVoiceActivity(this.started);
  final bool started;
}

class LiveUsage extends LiveEvent {
  const LiveUsage(this.usage);
  final Map<String, Object?> usage;
}

class LiveClosed extends LiveEvent {
  const LiveClosed(this.code, this.reason);
  final int? code;
  final String? reason;
}

class LiveFunctionCall {
  const LiveFunctionCall({
    required this.id,
    required this.name,
    required this.args,
  });

  factory LiveFunctionCall.fromJson(Map<String, Object?> json) =>
      LiveFunctionCall(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        args: Map<String, Object?>.from(
            json['args'] as Map<Object?, Object?>? ?? const {}),
      );

  final String id;
  final String name;
  final Map<String, Object?> args;

  String text(String key) => (args[key] as String? ?? '').trim();
}
