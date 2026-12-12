import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:live_audio/live_audio.dart';
import 'package:record/record.dart';

import '../../../core/history/activity_log.dart';
import '../../../core/history/activity_record.dart';
import '../../../core/history/activity_tracker.dart';
import '../../../core/storage/activity_logs.dart';
import '../../../core/debug_log.dart';
import '../../../core/live/live_cost.dart';
import '../../../core/live/live_session.dart';
import '../domain/draw_activity.dart';
import '../domain/pingan_pose.dart';

enum LivePhase { connecting, live, ended, failed }

class TimedPrompt {
  const TimedPrompt({
    required this.at,
    required this.text,
    this.until,
    this.when,
  });

  final Duration at;

  final Duration? until;

  final String Function() text;

  final bool Function()? when;
}

class LiveActivityController extends ChangeNotifier {
  LiveActivityController({
    required this.activity,
    required this.elderName,
    required this.familyNames,
    required this.startMessage,
    required this.wrapUpMessage,
    required this.wrapUpAt,
    required this.giveUpAt,
    required this.finishTimeout,
    required this.onToolCall,
    this.extra = const {},
    this.prompts = const [],
    this.quietAfter,
    this.quietMessage,
    this.onTurnText,
    this.onVoiceStart,
    this.logTag = 'LIVE',
    this.activityType,
    this.activityLog,
    this.describeActivity,
  });

  final ActivityType? activityType;

  final ActivityLog? activityLog;

  final ({int done, int total, Map<String, Object?> details}) Function()?
      describeActivity;

  late final ActivityTracker? _activity = switch (activityType) {
    final type? => ActivityTracker(type, log: activityLog ?? ActivityLogs.shared),
    null => null,
  };

  String? get recordId => _activity?.recordId;

  void _logActivity({required bool finished}) {
    final info = describeActivity?.call();
    _activity?.finish(
      finished: finished,
      done: info?.done ?? 0,
      total: info?.total ?? 0,
      details: info?.details ?? const {},
    );
  }

  final String activity;
  final String elderName;
  final List<String> familyNames;
  final Map<String, Object?> extra;
  final String startMessage;
  final String wrapUpMessage;
  final Duration wrapUpAt;
  final Duration giveUpAt;
  final Duration finishTimeout;
  final List<TimedPrompt> prompts;

  final Duration? quietAfter;
  final String? quietMessage;
  final Future<void> Function(LiveFunctionCall call) onToolCall;

  final void Function(String subtitle)? onTurnText;

  final void Function()? onVoiceStart;
  final String logTag;

  final _elapsed = Stopwatch();
  final _sentPrompts = <TimedPrompt>{};

  LiveSession? _session;
  StreamSubscription<LiveEvent>? _eventSub;
  StreamSubscription<Uint8List>? _micSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<String>? _diagSub;
  Timer? _clock;
  bool _disposed = false;

  LivePhase phase = LivePhase.connecting;
  String? error;

  String subtitle = '';
  bool _newTurn = true;
  bool speaking = false;
  bool waitingForInput = false;

  bool greeting = false;
  bool _gotFirstAudio = false;

  bool _busy = false;

  bool _ending = false;

  bool sentWrapUp = false;
  bool _spokeAfterWrapUp = false;
  bool _closingDone = false;

  Duration _lastSoundAt = Duration.zero;

  bool _quietSent = false;

  bool _someoneTalking = false;
  Duration _talkingSince = Duration.zero;

  static const _voiceRms = 1200;

  static const _talkingTimeout = Duration(seconds: 45);

  static const _endingSoundWait = Duration(seconds: 3);

  double _liveUsd = 0;
  double _otherUsd = 0;
  int _turns = 0;

  Duration get elapsed => _elapsed.elapsed;
  bool get busy => _busy;
  bool get closing => sentWrapUp || _ending;

  set busy(bool value) {
    _busy = value;
    _notify();
    if (!value) _tick();
  }

  PinganPose pose({bool drawing = false}) => PinganPose.of(
        drawing: drawing,
        speaking: speaking,
        greeting: greeting,
        closing: closing,
        ended: phase == LivePhase.ended,
      );

  Future<void> start() async {
    final recorder = AudioRecorder();
    final micAllowed = await recorder.hasPermission();
    await recorder.dispose();
    if (!micAllowed) {
      _fail('需要麥克風權限,才能和平安說話');
      return;
    }
    try {
      _diagSub = LiveAudio.diagnostics.listen((diagnostic) => debugLog('AUDIO', diagnostic));
      await LiveAudio.start();
      final session = await LiveSession.connect(
        activity: activity,
        elderName: elderName,
        familyNames: familyNames,
        extra: extra,
      );
      if (_disposed) {
        await session.close();
        await LiveAudio.stop();
        return;
      }
      _session = session;
      _eventSub = session.events.listen(_onEvent);
      _playingSub = LiveAudio.playing.listen(_onPlaying);
      _micSub = LiveAudio.mic.listen(_onMic);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (_disposed || _session == null) return;
      session.sendText(startMessage);
      _elapsed.start();
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      phase = LivePhase.live;
      _activity?.start();
      _notify();
    } on FirebaseFunctionsException catch (e) {
      debugLog(logTag, '領權杖失敗:${e.code} ${e.message}');
      _fail(e.code == 'unauthenticated'
          ? (kDebugMode
              ? 'App Check 沒有通過。\n開發時請用\nflutter run --dart-define-from-file=dart_defines.json'
              : '這支手機沒有通過驗證,暫時不能和平安玩')
          : e.message ?? '平安暫時沒辦法連線,請稍後再試');
    } catch (e) {
      debugLog(logTag, '連線失敗:$e');
      _fail('平安暫時沒辦法連線,請稍後再試');
    }
  }

  void sendText(String text) {
    if (phase != LivePhase.live) return;
    _lastSoundAt = elapsed;
    _session?.sendText(text);
  }

  void _heard() {
    _lastSoundAt = elapsed;
    _quietSent = false;
  }

  bool get _someoneStillTalking =>
      _someoneTalking && elapsed - _talkingSince < _talkingTimeout;

  static int _rmsOf(Uint8List pcm) {
    final samples = pcm.buffer.asByteData(pcm.offsetInBytes, pcm.lengthInBytes);
    final sampleCount = pcm.lengthInBytes ~/ 2;
    if (sampleCount == 0) return 0;
    var sum = 0.0;
    for (var i = 0; i < sampleCount; i++) {
      final sample = samples.getInt16(i * 2, Endian.little);
      sum += sample * sample;
    }
    return math.sqrt(sum / sampleCount).round();
  }

  void sendImage(Uint8List jpeg) {
    if (phase != LivePhase.live) return;
    _session?.sendImage(jpeg);
  }

  void sendToolResponse(LiveFunctionCall call, Map<String, Object?> response) =>
      _session?.sendToolResponse(call, response);

  void press(String message, {bool finish = false}) {
    if (_busy || phase != LivePhase.live) return;
    sendText(message);
    if (finish) {
      sentWrapUp = true;
      Future.delayed(finishTimeout, () {
        if (phase == LivePhase.live) this.finish();
      });
    }
  }

  void addCost(double usd, String what) {
    _otherUsd += usd;
    debugLog(logTag, '$what 約 US\$${usd.toStringAsFixed(3)}');
  }

  void _onMic(Uint8List pcm) {
    final session = _session;
    if (session == null || phase != LivePhase.live) return;
    if (_busy || speaking) {
      session.sendAudio(Uint8List(pcm.length));
    } else {
      session.sendAudio(pcm);
    }
    if (!speaking && _rmsOf(pcm) > _voiceRms) _heard();
  }

  void _onPlaying(bool playing) {
    debugLog(logTag, playing ? '開始播平安的聲音' : '平安的聲音播完了');
    speaking = playing;
    _heard();
    if (!playing && (_ending || _closingDone)) {
      finish();
      return;
    }
    _notify();
  }

  void _onEvent(LiveEvent event) {
    switch (event) {
      case LiveAudioOut(:final pcm):
        if (!_gotFirstAudio) {
          _gotFirstAudio = true;
          debugLog(logTag, '收到平安的第一段聲音');
          greeting = true;
          Future.delayed(PinganPose.greetingTime, () {
            greeting = false;
            _notify();
          });
        }
        waitingForInput = false;
        _heard();
        if (sentWrapUp) _spokeAfterWrapUp = true;
        LiveAudio.play(pcm);
        _notify();
      case LiveTranscript(:final text):
        final shown = Subtitles.clean(text);
        if (shown.isEmpty) return;
        if (_newTurn) {
          subtitle = '';
          _newTurn = false;
        }
        subtitle += shown;
        _notify();
      case LiveTurnComplete():
        onTurnText?.call(subtitle);
        _newTurn = true;
        if (sentWrapUp && _spokeAfterWrapUp && !_closingDone) {
          _closingDone = true;
          debugLog(logTag, '平安說完結尾');
          if (!speaking) finish();
        }
      case LiveInterrupted():
        debugLog(logTag, '平安被打斷');
        LiveAudio.flush();
        _newTurn = true;
      case LiveVoiceActivity(:final started):
        _heard();
        _someoneTalking = started;
        if (started) {
          _talkingSince = elapsed;
          onVoiceStart?.call();
        }
      case LiveWaitingForInput():
        waitingForInput = true;
        _notify();
      case LiveToolCall(:final calls):
        for (final call in calls) {
          _handleToolCall(call);
        }
      case LiveUsage(:final usage):
        final turn = LiveCost.turnUsd(usage);
        _liveUsd += turn;
        _turns++;
        debugLog(
            logTag,
            '第 $_turns 輪用量 ${usage['totalTokenCount']} token,'
                '這輪約 US\$${turn.toStringAsFixed(4)},'
                'Live 累計約 US\$${_liveUsd.toStringAsFixed(3)}');
      case LiveClosed(:final code, :final reason):
        debugLog(logTag, '連線關閉 $code $reason');
        if (phase == LivePhase.live) finish();
    }
  }

  void _handleToolCall(LiveFunctionCall call) {
    if (call.name != 'end_activity') {
      onToolCall(call);
      return;
    }
    sendToolResponse(call, {'result': 'ok'});
    _ending = true;
    Future.delayed(_endingSoundWait, () {
      if (_ending && !speaking) finish();
    });
  }

  void _tick() {
    if (_session == null || phase != LivePhase.live) return;
    final now = elapsed;
    if (now >= giveUpAt) {
      finish();
      return;
    }
    if (!_busy && !speaking && !_someoneStillTalking) {
      final due = prompts.where((candidate) =>
          !_sentPrompts.contains(candidate) &&
          now >= candidate.at &&
          (candidate.until == null || now < candidate.until!));
      if (due.isNotEmpty) {
        final prompt = due.first;
        _sentPrompts.add(prompt);
        if (prompt.when?.call() ?? true) sendText(prompt.text());
      } else if (!sentWrapUp && now >= wrapUpAt) {
        sentWrapUp = true;
        sendText(wrapUpMessage);
      } else {
        _remindIfQuiet(now);
      }
    }
    _notify();
  }

  void _remindIfQuiet(Duration now) {
    final after = quietAfter;
    final message = quietMessage;
    if (after == null || message == null) return;
    if (!_gotFirstAudio || sentWrapUp || _quietSent) return;
    if (now - _lastSoundAt < after) return;
    _quietSent = true;
    debugLog(logTag, '安靜了 ${after.inSeconds} 秒,提醒平安接話');
    sendText(message);
  }

  Future<void> finish() async {
    if (phase == LivePhase.ended || phase == LivePhase.failed) return;
    _clock?.cancel();
    final total = _liveUsd + _otherUsd;
    debugLog(
        logTag,
        '這一場估算:Live $_turns 輪 US\$${_liveUsd.toStringAsFixed(3)}'
            ' + 其他 US\$${_otherUsd.toStringAsFixed(3)}'
            ' = US\$${total.toStringAsFixed(3)}'
            '(約 NT\$${(total * LiveCost.twdPerUsd).toStringAsFixed(1)})');
    phase = LivePhase.ended;
    _logActivity(finished: true);
    _notify();
    await _teardown();
  }

  void _fail(String message) {
    _clock?.cancel();
    _teardown();
    _logActivity(finished: false);
    phase = LivePhase.failed;
    error = message;
    _notify();
  }

  Future<void> _teardown() async {
    await _micSub?.cancel();
    _micSub = null;
    await _eventSub?.cancel();
    _eventSub = null;
    await _playingSub?.cancel();
    _playingSub = null;
    await _diagSub?.cancel();
    _diagSub = null;
    final session = _session;
    _session = null;
    await session?.close();
    await LiveAudio.stop();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (phase != LivePhase.ended) _logActivity(finished: false);
    _disposed = true;
    _clock?.cancel();
    _teardown();
    super.dispose();
  }
}
