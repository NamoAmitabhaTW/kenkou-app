import 'dart:async';

import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/debug_log.dart';
import '../../../core/history/activity_details.dart';
import '../../../core/history/activity_log.dart';
import '../../../core/history/activity_record.dart';
import '../../../core/history/activity_tracker.dart';
import '../../../core/storage/activity_logs.dart';
import '../../../core/voice/syllable.dart';
import '../data/session_devices.dart';
import '../domain/calibration.dart';
import '../domain/exercise_program.dart';
import '../domain/face_geometry.dart';
import '../domain/mouth_shape.dart';
import '../domain/session_runner.dart';
import '../domain/settings.dart';
import '../domain/voice_prompts.dart';
import '../domain/feedback.dart';

enum SessionPhase {
  preparing,

  calibrating,

  running,

  done,
}

class StageBreak {
  const StageBreak({required this.finished, required this.next, required this.nextSteps});

  final KenkouStage finished;
  final KenkouStage next;
  final int nextSteps;
}

class KenkouSessionController extends ChangeNotifier {
  KenkouSessionController({
    required this.settings,
    KenkouDevices? devices,
    ActivityLog? log,
    DateTime Function()? now,
  })  : _devices = devices ?? KenkouDevices.real(),
        _log = log ?? ActivityLogs.shared,
        _now = now ?? DateTime.now;

  final KenkouSettings settings;
  final KenkouDevices _devices;
  final ActivityLog _log;

  late final ActivityTracker _activity =
      ActivityTracker(ActivityType.kenkou, log: _log, now: _now);

  final DateTime Function() _now;

  late final List<ExerciseStep> steps = buildProgram(settings);
  late final KenkouSession session = KenkouSession(
    steps: steps,
    defaultHold: settings.hold,
    enterThreshold: settings.enterThreshold,
  );

  final classifier = MouthShapeClassifier();
  final lips = LipsClosedDetector();

  StreamSubscription<FaceFrame>? _frames;
  StreamSubscription<SyllableHit>? _hits;
  bool _disposed = false;

  SessionPhase _phase = SessionPhase.preparing;
  SessionPhase get phase => _phase;

  String? _cameraError;
  String? get cameraError => _cameraError;

  bool _cameraDenied = false;
  bool get cameraDenied => _cameraDenied;

  bool _gotFirstFrame = false;
  FaceFrame _frame = const FaceFrame(hasFace: false);
  FaceFrame get frame => _frame;

  double _targetScore = 0;
  double get targetScore => _targetScore;

  CalibrationWindow? _calibration;

  double get calibrationProgress => _calibration?.progress(_now()) ?? 0;

  bool get calibrationHasFace => !(_calibration?.faceMissing(_now()) ?? false);

  final _lipsHistory = <(DateTime, bool)>[];

  bool _voiceReady = true;
  bool get voiceReady => _voiceReady;

  bool _micOpen = false;

  Future<bool>? _micOpening;

  bool _micFailed = false;

  bool _audioRouted = false;

  String _lastHeardDebug = '';
  String get lastHeardDebug => _lastHeardDebug;
  String get lastHeard => _devices.speech.lastHeard;

  String? _thumbText;
  String? get thumbText => _thumbText;
  Timer? _thumbTimer;

  FeedbackMessage? _hint;
  Timer? _hintTimer;

  final _holdFeedback =
      SettledValue<FeedbackMessage?>(const Duration(milliseconds: 400), null);

  FeedbackMessage? get feedback => _hint ?? _holdFeedback.value;

  Timer? _advanceTimer;

  DateTime? _lastRepAt;

  int _countdown = 0;
  int get countdown => _countdown;
  Timer? _countdownTimer;

  int _markerEpoch = 0;
  int get markerEpoch => _markerEpoch;

  static const stageBreakSeconds = 5;

  static const promptWaitLimit = Duration(seconds: 12);

  static const _lipsWindowBefore = Duration(milliseconds: 450);
  static const _lipsWindowAfter = Duration(milliseconds: 80);

  static const _stepDoneHold = Duration(milliseconds: 1400);

  static const _thumbDuration = Duration(milliseconds: 1100);

  static const _hintDuration = Duration(milliseconds: 2200);

  Timer? _promptWaitTimer;

  StageBreak? _stageBreak;
  StageBreak? get stageBreak => _stageBreak;

  String? get recordId => _activity.recordId;

  ExerciseStep? get currentStep =>
      _phase == SessionPhase.running && _stageBreak == null ? session.step : null;

  DateTime now() => _now();

  DateTime? _pausedAt;
  DateTime? get pausedAt => _pausedAt;
  bool get isPaused => _pausedAt != null;

  String? get resumeText {
    if (_phase != SessionPhase.running) return null;
    final step = session.step;
    final syllable = step.syllable;
    if (syllable != null) {
      return _voiceAvailable ? '大聲說「${syllable.label}」' : '說一次「${syllable.label}」,再按 +1';
    }
    return switch (step.mode) {
      StepMode.face => session.targetShape?.prompt,
      _ => session.currentCue?.text,
    };
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> boot() async {
    _frames = _devices.camera.frames.listen(_onFrame);
    await _startCamera();
  }

  bool get _voiceAvailable => _devices.speech.isConfigured && !_micFailed;

  Future<void> retryCamera() async {
    if (_disposed || !_cameraDenied) return;
    _cameraError = null;
    _cameraDenied = false;
    _notify();
    await _startCamera();
  }

  Future<void> _startCamera() async {
    debugLog('KENKOU', '開相機');
    try {
      await _devices.camera.start();
      debugLog('KENKOU', '相機已開始');
    } on PlatformException catch (e) {
      _cameraError = e.message ?? e.code;
      _cameraDenied = e.code == FaceMesh.cameraDeniedCode;
      debugLog('KENKOU', '開相機失敗：$_cameraError');
    }
    if (_disposed) return;

    if (_cameraError != null) {
      _notify();
      return;
    }

    await _prepareVoice();
    if (_disposed) return;

    _phase = SessionPhase.calibrating;
    _calibration = CalibrationWindow();
    _notify();
    _devices.prompts.say(const [VoicePrompts.calibrate]);
  }

  Future<void> _prepareVoice() async {
    _hits = _devices.speech.hits.listen(_onSyllable);
    _devices.speech.onStopped = _onVoiceStopped;
    if (!_devices.speech.isConfigured) {
      debugLog('KENKOU', '沒有設定語音辨識服務,發音體操改按 +1');
      _voiceReady = false;
      return;
    }
    unawaited(_devices.speech.warmUp());
    _audioRouted = true;
    await _devices.audio.allowPlaybackWhileRecording();
    if (_disposed) return;
    await _openMic();
  }

  Future<bool> _openMic() {
    if (_micOpen) return Future.value(true);
    if (_micFailed) return Future.value(false);
    return _micOpening ??= _startMic().whenComplete(() => _micOpening = null);
  }

  Future<bool> _startMic() async {
    final micStarted = await _devices.mic.start(onChunk: _onPcm);
    if (_disposed || _pausedAt != null || _phase == SessionPhase.done) {
      if (micStarted) unawaited(_devices.mic.stop());
      return false;
    }
    _micOpen = micStarted;
    if (!micStarted) {
      debugLog('KENKOU', '麥克風沒開起來(權限?),發音體操改按 +1');
      _micFailed = true;
      _voiceReady = false;
    }
    return micStarted;
  }

  Future<void> _closeMic() async {
    if (!_micOpen) return;
    _micOpen = false;
    await _devices.mic.stop();
  }

  void _onPcm(Uint8List chunk) {
    if (_phase == SessionPhase.running &&
        _pausedAt == null &&
        _stageBreak == null &&
        session.step.syllable != null &&
        !session.stepComplete &&
        !_devices.prompts.isPlaying) {
      _devices.speech.feed(chunk);
    }
  }

  Future<void> _listenFor(Syllable syllable) async {
    final index = session.index;
    if (!_voiceAvailable) {
      _voiceReady = false;
      _notify();
      return;
    }
    _voiceReady = true;
    _notify();
    if (!await _openMic()) {
      if (!_disposed) _notify();
      return;
    }
    if (_disposed || session.index != index) return;
    final speechStarted = await _devices.speech.start(
        exerciseId: '${syllable == Syllable.ra ? 'la' : syllable.name}_8');
    if (_disposed || session.index != index || speechStarted) return;
    debugLog('KENKOU', '語音辨識連不上,這個動作改手動計次:${_devices.speech.error}');
    _voiceReady = false;
    _notify();
  }

  void _onVoiceStopped(String reason) {
    if (_disposed) return;
    debugLog('KENKOU', '語音辨識中斷,這個動作改手動計次:$reason');
    _voiceReady = false;
    unawaited(_closeMic());
    _notify();
  }

  @override
  void dispose() {
    _logActivity();
    _disposed = true;
    _frames?.cancel();
    _hits?.cancel();
    _thumbTimer?.cancel();
    _hintTimer?.cancel();
    _advanceTimer?.cancel();
    _countdownTimer?.cancel();
    _promptWaitTimer?.cancel();
    _devices.prompts.dispose();
    unawaited(_closeMic());
    _devices.speech.dispose();
    _devices.camera.stop();
    super.dispose();
  }

  void _onFrame(FaceFrame frame) {
    if (_disposed) return;
    if (!_gotFirstFrame) {
      _gotFirstFrame = true;
      debugLog('KENKOU', '收到第一格臉部資料（hasFace: ${frame.hasFace}）');
    }
    _recordLips(frame);

    if (_pausedAt != null || _stageBreak != null) {
      _frame = frame;
      return;
    }
    if (_calibration != null) {
      _collectCalibrationFrame(frame);
      return;
    }
    if (_phase != SessionPhase.running) return;

    final step = session.step;
    if (!step.usesFaceScore) {
      _frame = frame;
      if (session.currentMarker != FaceMarker.none) _notify();
      return;
    }

    _frame = frame;
    _applyScore(_scoreFor(step, frame));
  }

  void _applyScore(double score) {
    final event = session.onFaceScore(score);
    _targetScore = score;
    _holdFeedback.update(holdFeedback(session), _now());
    _notify();
    _handle(event);
  }

  void _collectCalibrationFrame(FaceFrame frame) {
    final calibration = _calibration!;
    if (calibration.add(frame, _now())) {
      final frames = calibration.frames;
      classifier.calibrate(frames);
      lips.calibrate(frames);
      _calibration = null;
      _phase = SessionPhase.running;
      _activity.start();
      _enterStep();
    }
    _frame = frame;
    _notify();
  }

  double _scoreFor(ExerciseStep step, FaceFrame frame) {
    if (!frame.isPoseUsable) return 0;
    final shape = session.targetShape;
    return switch (step.mode) {
      StepMode.face => shape == null ? 0 : classifier.scoreFor(frame, shape),
      StepMode.speech || StepMode.guided => 0,
    };
  }

  void _recordLips(FaceFrame frame) {
    _lipsHistory.add((_now(), lips.isClosed(frame)));
    if (_lipsHistory.length > 90) _lipsHistory.removeAt(0);
  }

  bool _lipsClosedBefore(DateTime onset) {
    final from = onset.subtract(_lipsWindowBefore);
    final to = onset.add(_lipsWindowAfter);
    for (final (at, closed) in _lipsHistory) {
      if (closed && !at.isBefore(from) && !at.isAfter(to)) return true;
    }
    return false;
  }

  void _onSyllable(SyllableHit hit) {
    if (_disposed ||
        _phase != SessionPhase.running ||
        _pausedAt != null ||
        _stageBreak != null) {
      return;
    }
    final step = session.step;
    final target = step.syllable;
    if (target == null || session.stepComplete) return;
    if (hit.unknown && target != Syllable.ra) return;

    final lipsClosed = _lipsClosedBefore(hit.onset);
    final effective = resolveSyllable(
        heard: hit.syllable, target: target, lipsClosed: lipsClosed);
    _lastHeardDebug = '「${hit.char}」${hit.syllable.name}'
        '${lipsClosed ? '(閉唇)' : ''} → ${effective?.name ?? '不採信'}';
    debugLog('KENKOU', '目標 ${target.name}:$_lastHeardDebug');

    final event = effective == null
        ? SessionEvent.none
        : session.onSyllable(effective, at: hit.onset);
    if (event == SessionEvent.none) {
      _maybeAskAgain(target);
    } else {
      _lastRepAt = _now();
    }
    _handle(event);
  }

  void _maybeAskAgain(Syllable target) {
    final justCounted = _lastRepAt != null &&
        _now().difference(_lastRepAt!) < const Duration(milliseconds: 800);
    if (justCounted) return;
    _showHint(FeedbackMessage('再說一次「${target.label}」', FeedbackTone.nudge));
  }

  void _enterStep() {
    _countdownTimer?.cancel();
    _hintTimer?.cancel();
    _hint = null;
    _holdFeedback.reset(null);
    final syllable = session.step.syllable;
    if (syllable != null) {
      unawaited(_listenFor(syllable));
    } else {
      unawaited(_devices.speech.stop());
    }
    _devices.prompts.sayNext(VoicePrompts.enter(session.step));

    _markerEpoch++;
    if (session.step.mode == StepMode.guided) _startCueCountdownAfterVoice();
    _notify();
  }

  Future<void> _startCueCountdownAfterVoice() async {
    final index = session.index;
    final segment = session.subIndex;
    final cue = session.currentCue;
    _countdownTimer?.cancel();
    if (cue != null) {
      _countdown = cue.seconds;
      _notify();
    }
    if (!await _waitForPrompts()) return;
    if (_disposed ||
        _phase != SessionPhase.running ||
        _pausedAt != null ||
        session.index != index ||
        session.subIndex != segment ||
        session.stepComplete) {
      return;
    }
    _startCueCountdown();
  }

  void _startCueCountdown() {
    final cue = session.currentCue;
    if (cue == null) return;
    _startCountdown(cue.seconds,
        onDone: () => _handle(session.completeGuided()));
  }

  Future<bool> _waitForPrompts() async {
    final timedOut = Completer<void>();
    _promptWaitTimer?.cancel();
    final timer = _promptWaitTimer = Timer(promptWaitLimit, () {
      debugLog('KENKOU',
          '口令等了 ${promptWaitLimit.inSeconds} 秒還沒念完(${_devices.prompts.current}),先開始倒數');
      timedOut.complete();
    });
    await Future.any([_devices.prompts.idle(), timedOut.future]);
    if (_promptWaitTimer != timer) return false;
    timer.cancel();
    return true;
  }

  void _startCountdown(int seconds, {required VoidCallback onDone}) {
    _countdownTimer?.cancel();
    _countdown = seconds;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed) return;
      _countdown--;
      _notify();
      if (_countdown > 0) return;
      timer.cancel();
      onDone();
    });
  }

  void _handle(SessionEvent event) {
    switch (event) {
      case SessionEvent.none:
        break;
      case SessionEvent.partial:
        if (session.step.mode == StepMode.guided) {
          _markerEpoch++;
          _sayCue();
          _startCueCountdownAfterVoice();
          _notify();
          break;
        }
        _sayShape();
        _holdFeedback.reset(null);
        _notify();
      case SessionEvent.rep:
        _holdFeedback.reset(null);
        _showThumb('做對了!');
        if (session.step.shapes.length > 1) _sayShape();
      case SessionEvent.stepDone:
        _countdownTimer?.cancel();
        _showThumb(session.step.mode == StepMode.guided ? '完成!' : '做對了!');
        _devices.prompts.say(const [VoicePrompts.stepDone]);
        _advanceTimer = Timer(_stepDoneHold, _advance);
    }
  }

  void _sayShape() {
    final shape = session.targetShape;
    final clip = shape == null ? null : VoicePrompts.shapeClip(shape);
    if (clip != null) _devices.prompts.say([clip]);
  }

  void _sayCue() {
    final clip = VoicePrompts.cueClip(session.step, session.subIndex);
    if (clip != null) _devices.prompts.say([clip]);
  }

  void _advance() {
    if (_disposed) return;
    final from = stageOf(session.step);
    session.advance();
    if (session.isFinished) {
      _finish();
      return;
    }
    final to = stageOf(session.step);
    if (to != from) {
      _startStageBreak(finished: from, next: to);
    } else {
      _enterStep();
    }
  }

  void _startStageBreak({required KenkouStage finished, required KenkouStage next}) {
    _stageBreak = StageBreak(
      finished: finished,
      next: next,
      nextSteps: steps.where((step) => stageOf(step) == next).length,
    );
    _hintTimer?.cancel();
    _hint = null;
    _holdFeedback.reset(null);
    unawaited(_devices.speech.stop());
    final clip = VoicePrompts.stageDone(finished);
    if (clip != null) _devices.prompts.sayNext([clip]);
    _countdown = stageBreakSeconds;
    _markerEpoch++;
    _notify();
    unawaited(_startBreakCountdownAfterVoice());
  }

  Future<void> _startBreakCountdownAfterVoice() async {
    final breakAt = _stageBreak;
    if (!await _waitForPrompts()) return;
    if (_disposed || _stageBreak != breakAt || breakAt == null || _pausedAt != null) return;
    _startCountdown(stageBreakSeconds, onDone: continueAfterBreak);
  }

  void continueAfterBreak() {
    if (_disposed || _stageBreak == null || _pausedAt != null) return;
    _countdownTimer?.cancel();
    _stageBreak = null;
    _enterStep();
  }

  void skip() {
    if (_phase != SessionPhase.running || _pausedAt != null || _stageBreak != null) return;
    _countdownTimer?.cancel();
    final event = session.skip();
    if (event != SessionEvent.stepDone) return;
    _devices.prompts.stop();
    _advanceTimer = Timer(const Duration(milliseconds: 200), _advance);
    _notify();
  }

  void countManually() {
    if (_phase != SessionPhase.running || _pausedAt != null || _stageBreak != null) return;
    _handle(session.countManually());
  }

  void pause() {
    if (_disposed || _pausedAt != null) return;
    if (_phase != SessionPhase.running && _phase != SessionPhase.calibrating) return;
    _pausedAt = _now();
    _countdownTimer?.cancel();
    _advanceTimer?.cancel();
    _hintTimer?.cancel();
    _hint = null;
    _thumbTimer?.cancel();
    _thumbText = null;
    _holdFeedback.reset(null);
    _devices.prompts.say(const [VoicePrompts.pause]);
    unawaited(_devices.speech.stop());
    unawaited(_closeMic());
    if (_phase == SessionPhase.calibrating) _calibration = null;
    session.pause();
    debugLog('KENKOU', '休息一下');
    _notify();
  }

  void resume() {
    if (_disposed || _pausedAt == null) return;
    _pausedAt = null;
    debugLog('KENKOU', '繼續');

    if (_phase == SessionPhase.calibrating) {
      _calibration = CalibrationWindow();
      _devices.prompts.say(const [VoicePrompts.resume, VoicePrompts.calibrate]);
      _notify();
      return;
    }

    session.resume();
    if (_stageBreak != null) {
      _stageBreak = null;
      _devices.prompts.say(const [VoicePrompts.resume]);
      _enterStep();
      return;
    }
    if (session.stepComplete) {
      _advance();
      return;
    }

    _devices.prompts
        .say(VoicePrompts.resumeAt(session.step, subIndex: session.subIndex));
    final syllable = session.step.syllable;
    if (syllable != null) unawaited(_listenFor(syllable));
    if (session.step.mode == StepMode.guided) _startCueCountdownAfterVoice();
    _markerEpoch++;
    _notify();
  }

  void _showThumb(String text) {
    _thumbTimer?.cancel();
    _thumbText = text;
    _notify();
    _thumbTimer = Timer(_thumbDuration, () {
      _thumbText = null;
      _notify();
    });
  }

  void _showHint(FeedbackMessage message,
      {Duration duration = _hintDuration}) {
    _hintTimer?.cancel();
    _hint = message;
    _notify();
    _hintTimer = Timer(duration, () {
      _hint = null;
      _notify();
    });
  }

  bool get finishedAll => session.isFinished;

  DateTime? _finishedAt;
  DateTime? get finishedAt => _finishedAt;

  List<StageResult> get stageResults => [
        for (final progress in session.stageProgress) StageResult(progress.stage.label, progress.done, progress.total),
      ];

  bool endEarly() {
    if (_phase == SessionPhase.done) return true;
    if (_phase == SessionPhase.running && session.passedStages >= 1) {
      _finish();
      return true;
    }
    _logActivity();
    return false;
  }

  void _logActivity() {
    if (!session.isFinished && session.completedSteps == 0) return;
    _activity.finish(
      finished: session.isFinished,
      done: session.completedSteps,
      total: steps.length,
      details: {
        ActivityDetails.stages: [for (final stage in stageResults) stage.toJson()],
        ActivityDetails.skipped: session.skippedSteps,
      },
    );
  }

  void _finish() {
    _countdownTimer?.cancel();
    _advanceTimer?.cancel();
    _pausedAt = null;
    _stageBreak = null;
    _finishedAt = _now();
    _phase = SessionPhase.done;
    _markerEpoch++;
    _logActivity();
    _notify();

    final hits = _hits;
    _hits = null;
    if (hits != null) unawaited(hits.cancel());
    unawaited(_devices.speech.stop());
    _devices.camera.stop();
    _devices.prompts.say([finishedAll ? VoicePrompts.finished : VoicePrompts.stepDone]);
    unawaited(_releaseMic());
  }

  Future<void> _releaseMic() async {
    await _closeMic();
    if (_disposed || !_audioRouted) return;
    _audioRouted = false;
    await _devices.audio.restorePlaybackOnly();
  }
}
