import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../debug_log.dart';
import '../history/activity_log.dart';
import '../history/activity_record.dart';
import '../history/activity_tracker.dart';
import '../motion/motion.dart';
import '../motion/voice_scheduler.dart';
import '../storage/activity_logs.dart';
import 'audio_session.dart';
import 'motion_voice_playback.dart';
import 'pose_camera.dart';
import 'song_clock.dart';

enum MotionSessionPhase {
  introduction,
  preparing,
  calibrating,
  playing,
  grace,
  closing,
  completed,
  error,
}

class MotionSessionController extends ChangeNotifier {
  MotionSessionController({
    required this.timeline,
    PoseCamera? camera,
    SongClock? clock,
    AudioPlayer Function()? audioPlayerFactory,
    Future<void> Function(String)? loadAudioAsset,
    Future<void> Function()? restorePlayback,
    ActivityType? activityType,
    ActivityLog? activityLog,
    this.activityDetails = const {},
    DateTime Function()? activityNow,
  }) : _activity = activityType == null
           ? null
           : ActivityTracker(activityType,
               log: activityLog ?? ActivityLogs.shared, now: activityNow),
       _camera = camera ?? PoseCamera(),
       _clock = clock ?? SongClock(),
       _audioPlayerFactory = audioPlayerFactory ?? AudioPlayer.new,
       _loadAudioAsset = loadAudioAsset ?? _loadBundledAudio,
       _restorePlayback = restorePlayback ?? AudioSession.restorePlaybackOnly,
       _voiceScheduler = timeline.hasVoices
           ? VoiceScheduler(timeline.voices)
           : null,
       _judge = CueJudge(timeline: timeline);

  final SongTimeline timeline;
  final PoseCamera _camera;
  final _tracker = PersonTracker();
  final CueJudge _judge;
  final SongClock _clock;
  final VoiceScheduler? _voiceScheduler;
  MotionVoicePlayback? _voicePlayback;
  final AudioPlayer Function() _audioPlayerFactory;
  final Future<void> Function(String) _loadAudioAsset;
  final Future<void> Function() _restorePlayback;

  final ActivityTracker? _activity;

  final Map<String, Object?> activityDetails;
  final Map<int, TrackedPerson> _identities = {};

  @visibleForTesting
  final Map<int, int> identityGenerations = {};

  int achievementPulse = 0;
  StreamSubscription<PoseCameraFrame>? _frames;
  StreamSubscription<Duration>? _positions;
  StreamSubscription<void>? _completion;
  Timer? _ticker;
  AudioPlayer? _player;
  Future<void> _audioQueue = Future.value();
  Duration? _duration;
  bool _disposed = false;
  bool _startingSong = false;
  bool _resuming = false;
  bool _background = false;
  int _playbackGeneration = 0;
  MotionSessionPhase phase = MotionSessionPhase.introduction;
  bool paused = false;
  String? errorMessage;

  bool cameraDenied = false;
  PoseCameraFrame? frame;
  Map<int, TrackedPerson> people = const {};
  CueJudgeSnapshot? score;

  double get songSeconds => _clock.seconds;
  bool get _usesVoiceTimeline => timeline.hasVoices;
  double get _graceSeconds => _usesVoiceTimeline
      ? songSeconds - _timelineEnd
      : _clock.graceSeconds;
  bool get cameraVisible =>
      phase == MotionSessionPhase.calibrating ||
      phase == MotionSessionPhase.playing ||
      phase == MotionSessionPhase.grace;
  SongCue? get cue => timeline.currentCueAt(songSeconds);
  double get _timelineEnd =>
      timeline.duration ??
      timeline.cues.fold<double>(
        0,
        (end, cue) => cue.end > end ? cue.end : end,
      );

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  static Future<void> _loadBundledAudio(String asset) async {
    await rootBundle.load(asset);
  }

  bool get _preparing => !_disposed && phase == MotionSessionPhase.preparing;

  bool _canPlay(int generation) =>
      !_disposed &&
      generation == _playbackGeneration &&
      !_background &&
      cameraVisible;

  Future<void> _audio(Future<void> Function(AudioPlayer) operation) {
    final player = _player;
    if (_disposed || player == null) return Future.value();
    final task = _audioQueue.then((_) => operation(player));
    _audioQueue = task.catchError((Object _) {});
    return task;
  }

  Future<void> start() async {
    if (phase != MotionSessionPhase.introduction || _disposed) return;
    phase = MotionSessionPhase.preparing;
    _emit();
    try {
      if (_usesVoiceTimeline) {
        final playback = _voicePlayback = MotionVoicePlayback(
          timeline: timeline,
          createPlayer: _audioPlayerFactory,
          loadAsset: _loadAudioAsset,
        );
        await playback.prepare();
      } else {
        try {
          await _loadAudioAsset(timeline.audio);
        } on FlutterError {
          await _fail('歌曲還沒準備好');
          return;
        }
        if (!_preparing) return;
        final player = _audioPlayerFactory();
        _player = player;
        _positions = player.onPositionChanged.listen((position) {
          if (!_disposed && !paused && phase == MotionSessionPhase.playing) {
            _clock.synchronize(position.inMicroseconds / 1000000);
          }
        }, onError: (Object error) => unawaited(_fail('歌曲播放中斷，請返回再試一次')));
        _completion = player.onPlayerComplete.listen(
          (_) => _beginGrace(),
          onError: (Object error) => unawaited(_fail('歌曲播放中斷，請返回再試一次')),
        );
        await _audio((player) async {
          if (!_preparing) return;
          await player.setReleaseMode(ReleaseMode.stop);
          if (!_preparing) return;
          final asset = timeline.audio;
          await player.setSource(
            AssetSource(
              asset.startsWith('assets/') ? asset.substring(7) : asset,
            ),
          );
          if (!_preparing) return;
          _duration = await player.getDuration();
        });
      }
      if (!_preparing) return;
      _frames = _camera.frames.listen(
        _onFrame,
        onError: (Object error) => unawaited(_fail('相機中斷，請返回再試一次')),
      );
      await _camera.start();
      if (!_preparing) return;
      phase = MotionSessionPhase.calibrating;
      paused = _background;
      _ticker = Timer.periodic(
        const Duration(milliseconds: 50),
        (_) => _tick(),
      );
      _emit();
    } on PlatformException catch (e) {
      cameraDenied = e.code == FaceMesh.cameraDeniedCode;
      if (_preparing) {
        await _fail(cameraDenied ? '沒有相機權限' : '無法開始，請確認相機權限與歌曲後再試一次');
      }
    } catch (error) {
      debugLog('MOTION', '準備失敗:$error');
      if (_preparing) await _fail('無法開始，請確認相機權限與歌曲後再試一次');
    }
  }

  void _onFrame(PoseCameraFrame next) {
    if (_disposed || !cameraVisible) return;
    frame = next;
    try {
      people = _tracker.update(next.poses, next.timestampSeconds);
    } catch (error) {
      debugLog('MOTION', '人物追蹤失敗:$error');
      unawaited(_fail('相機資料中斷，請返回再試一次'));
      return;
    }
    for (final person in people.values) {
      final previous = _identities[person.id];
      if (!identical(previous, person)) {
        _judge.resetPerson(person.id);
        identityGenerations[person.id] =
            (identityGenerations[person.id] ?? -1) + 1;
        _identities[person.id] = person;
      }
    }
    if (!paused) {
      if (phase == MotionSessionPhase.calibrating &&
          _calibrationDone(next.timestampSeconds)) {
        unawaited(_beginSong());
      }
      if (phase == MotionSessionPhase.playing ||
          phase == MotionSessionPhase.grace) {
        _updateScore();
      }
    }
    _emit();
  }

  void _updateScore() {
    score = _judge.update(songSeconds, {
      for (final person in people.values)
        if (person.isVisible)
          person.id:
              person.result ??
              const PersonMotionResult(moves: {}, clapCount: 0),
    });
    for (final achievement in score!.newAchievements) {
      if (!_achievedCues.add(achievement.cueIndex)) continue;
      if (achievement.cue.kind == CueKind.count) {
        _pendingAchievements.add(_phraseEnd(achievement.cue));
      } else {
        achievementPulse++;
      }
    }
    _releasePendingAchievements();
  }

  final Set<int> _achievedCues = {};

  int get achieved => {
    ..._achievedCues,
    for (final cues in score?.people.values ?? const <List<CueProgress>>[])
      for (var index = 0; index < cues.length; index++)
        if (cues[index].achieved) index,
  }.length;

  final List<double> _pendingAchievements = [];

  double _phraseEnd(SongCue cue) {
    for (final voice in timeline.voices) {
      if ((voice.at - cue.start).abs() < 0.001 && voice.duration != null) {
        return voice.at + voice.duration!;
      }
    }
    return cue.end;
  }

  void _releasePendingAchievements() {
    _pendingAchievements.removeWhere((showAt) {
      final due = songSeconds >= showAt ||
          phase == MotionSessionPhase.closing ||
          phase == MotionSessionPhase.completed;
      if (due) achievementPulse++;
      return due;
    });
  }

  int get displayedAchieved => achieved - _pendingAchievements.length;

  static const extraCalibrationSeconds = 5.0;

  double? _firstBaselineAt;

  bool _calibrationDone(double timestampSeconds) {
    final visible = [for (final person in people.values) if (person.isVisible) person];
    final ready = visible.where((person) => person.baseline != null).length;
    if (ready == 0) return false;
    final first = _firstBaselineAt ??= timestampSeconds;
    return ready == visible.length ||
        timestampSeconds - first >= extraCalibrationSeconds;
  }

  Future<void> _beginSong() async {
    if (_startingSong ||
        paused ||
        _background ||
        phase != MotionSessionPhase.calibrating) {
      return;
    }
    _startingSong = true;
    _firstBaselineAt = null;
    final generation = _playbackGeneration;
    try {
      await _restorePlayback();
      if (!_canPlay(generation) ||
          paused ||
          phase != MotionSessionPhase.calibrating) {
        return;
      }
      phase = MotionSessionPhase.playing;
      _activity?.start();
      if (_usesVoiceTimeline) {
        await _voicePlayback!.resume();
      } else {
        await _audio((player) async {
          if (_canPlay(generation) &&
              !paused &&
              phase == MotionSessionPhase.playing) {
            await player.resume();
          }
        });
      }
      if (_canPlay(generation) && !paused) {
        _voiceScheduler?.resume(songSeconds);
        _clock.resume();
      }
      _emit();
    } catch (error) {
      debugLog('MOTION', '歌曲播放失敗:$error');
      if (_canPlay(generation)) await _fail('歌曲無法播放，請返回再試一次');
    } finally {
      _startingSong = false;
    }
  }

  void _beginGrace() {
    if (_disposed || phase != MotionSessionPhase.playing) return;
    if (!_usesVoiceTimeline) {
      _clock.complete(
        duration: _duration == null
            ? null
            : _duration!.inMicroseconds / 1000000,
      );
    }
    phase = MotionSessionPhase.grace;
    if (!paused && !_background) _clock.resume();
    _emit();
  }

  void _tick() {
    if (_disposed || paused || _background || _startingSong) {
      return;
    }
    if (_usesVoiceTimeline &&
        phase == MotionSessionPhase.playing &&
        songSeconds >= _timelineEnd) {
      _beginGrace();
    }
    if (_usesVoiceTimeline &&
        (phase == MotionSessionPhase.playing ||
            phase == MotionSessionPhase.grace)) {
      final voice = _voiceScheduler!.takeDue(songSeconds);
      if (voice != null && phase == MotionSessionPhase.playing) {
        unawaited(_voicePlayback!.playVoice(voice).catchError((Object _) {
          return _fail('口令播放中斷，請返回再試一次');
        }));
      }
      _voicePlayback!.advance(
        songSeconds,
        fadeProgress: phase == MotionSessionPhase.grace ? _graceSeconds : 0,
      );
    }
    if (phase == MotionSessionPhase.grace && _graceSeconds >= 1) {
      score = _judge.update(songSeconds, const {});
      unawaited(finish());
    }
    _emit();
  }

  void setBackground(bool background) {
    _background = background;
    if (background) unawaited(pause());
  }

  Future<void> pause() async {
    if (_disposed || !cameraVisible) return;
    _playbackGeneration++;
    final generation = _playbackGeneration;
    paused = true;
    _clock.pause();
    _voiceScheduler?.pause(songSeconds);
    final pausingVoices = _voicePlayback?.pause();
    _judge.update(songSeconds, const {});
    _emit();
    try {
      await _audio((player) => player.pause());
      await pausingVoices;
    } catch (error) {
      debugLog('MOTION', '歌曲暫停失敗:$error');
      if (!_disposed && generation == _playbackGeneration && cameraVisible) {
        await _fail('歌曲無法暫停，請返回再試一次');
      }
    }
  }

  Future<void> resume() async {
    if (_disposed || !paused || _background || _resuming) {
      return;
    }
    _resuming = true;
    final generation = ++_playbackGeneration;
    try {
      if (_usesVoiceTimeline &&
          (phase == MotionSessionPhase.playing ||
              phase == MotionSessionPhase.grace)) {
        await _restorePlayback();
        if (!_canPlay(generation)) return;
        await _voicePlayback!.resume();
      } else if (phase == MotionSessionPhase.playing) {
        await _restorePlayback();
        if (!_canPlay(generation)) return;
        await _audio((player) async {
          if (_canPlay(generation) && phase == MotionSessionPhase.playing) {
            await player.resume();
          }
        });
      }
      if (!_canPlay(generation)) return;
      paused = false;
      _voiceScheduler?.resume(songSeconds);
      if (phase == MotionSessionPhase.playing ||
          phase == MotionSessionPhase.grace) {
        _clock.resume();
      }
      _emit();
    } catch (error) {
      debugLog('MOTION', '歌曲繼續失敗:$error');
      if (_canPlay(generation)) await _fail('歌曲無法繼續，請返回再試一次');
    } finally {
      _resuming = false;
    }
  }

  Future<void> finish() async {
    if (_disposed ||
        phase == MotionSessionPhase.closing ||
        phase == MotionSessionPhase.completed ||
        phase == MotionSessionPhase.error) {
      return;
    }
    phase = MotionSessionPhase.closing;
    _playbackGeneration++;
    _clock.pause();
    _ticker?.cancel();
    _logActivity(finished: true);
    _emit();
    var failed = false;
    try {
      await Future.wait([
        _voicePlayback?.stop() ?? Future<void>.value(),
        _audio((player) => player.stop()),
        _camera.stop(),
      ]);
    } catch (error) {
      debugLog('MOTION', '結束時停止相機或歌曲失敗:$error');
      failed = true;
    }
    if (_disposed) return;
    if (failed) {
      errorMessage = '結束時發生問題，請返回再試一次';
      phase = MotionSessionPhase.error;
    } else {
      phase = MotionSessionPhase.completed;
    }
    _emit();
  }

  Future<void> _fail(String message) async {
    if (_disposed ||
        phase == MotionSessionPhase.error ||
        phase == MotionSessionPhase.closing ||
        phase == MotionSessionPhase.completed) {
      return;
    }
    errorMessage = message;
    phase = MotionSessionPhase.error;
    _playbackGeneration++;
    _clock.pause();
    _ticker?.cancel();
    _logActivity(finished: false);
    _emit();
    try {
      await Future.wait([
        _voicePlayback?.stop() ?? Future<void>.value(),
        _audio((player) => player.stop()),
        _camera.stop(),
      ]);
    } catch (_) {
    }
  }

  void _logActivity({required bool finished}) {
    _activity?.finish(
      finished: finished,
      done: achieved,
      total: timeline.cues.length,
      details: activityDetails,
    );
  }

  @override
  void dispose() {
    if (phase != MotionSessionPhase.completed) _logActivity(finished: false);
    _disposed = true;
    _playbackGeneration++;
    _clock.pause();
    _ticker?.cancel();
    unawaited(_frames?.cancel());
    unawaited(_positions?.cancel());
    unawaited(_completion?.cancel());
    final voiceRelease = _voicePlayback?.dispose();
    unawaited(_release(voiceRelease));
    super.dispose();
  }

  Future<void> _release(Future<void>? voiceRelease) async {
    try {
      await _camera.dispose();
    } catch (_) {
    }
    try {
      await voiceRelease;
      await _audioQueue;
      await _player?.dispose();
    } catch (_) {
    }
  }
}
