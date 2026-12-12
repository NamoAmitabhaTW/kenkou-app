import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/history/activity_log.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/core/media/motion_session_controller.dart';
import 'package:futuremode2026/core/media/pose_camera.dart';
import 'package:futuremode2026/core/media/song_clock.dart';
import 'package:futuremode2026/core/motion/motion.dart';

import 'motion_test_poses.dart';
import 'support/memory_activity_log.dart';

class _Camera implements PoseCamera {
  final source = StreamController<PoseCameraFrame>.broadcast(sync: true);
  bool owned = false;
  int starts = 0;
  int stops = 0;
  Completer<void>? stopGate;

  Object? startError;

  @override
  Stream<PoseCameraFrame> get frames => source.stream;
  @override
  bool get ownsCamera => owned;
  @override
  bool get isRunning => owned;
  @override
  Future<void> start({PoseModel model = PoseModel.lite}) async {
    starts++;
    final error = startError;
    if (error != null) throw error;
    owned = true;
  }

  @override
  Future<void> stop() async {
    if (!owned) return;
    stops++;
    await stopGate?.future;
    owned = false;
  }

  @override
  Future<void> dispose() async {
    if (owned) await stop();
    await source.close();
  }

  void send(double seconds, [BodyPose? pose]) =>
      sendPeople(seconds, [pose ?? seatedPose()]);

  void sendPeople(double seconds, List<BodyPose> bodies) {
    source.add(
      PoseCameraFrame(
        rawFrame: PoseFrame(
          people: [
            for (final body in bodies)
              PosePerson(
                landmarks: [
                  for (final point in body.points)
                    PoseLandmark(
                      x: point.x,
                      y: point.y * 480 / 640,
                      visibility: point.visibility,
                      presence: 1,
                    ),
                ],
              ),
          ],
          imageSize: const Size(480, 640),
          timestampMs: (seconds * 1000).round(),
          inferenceMs: 10,
        ),
        model: PoseModel.lite,
        fps: 10,
        averageInferenceMs: 10,
      ),
    );
  }
}

class _Player implements AudioPlayer {
  final positions = StreamController<Duration>.broadcast(sync: true);
  final completion = StreamController<void>.broadcast(sync: true);
  int resumes = 0;
  int pauses = 0;
  int sources = 0;
  final sourcePaths = <String>[];
  final volumes = <double>[];
  AudioContext? appliedContext;
  ReleaseMode? lastReleaseMode;
  bool playing = false;
  bool disposed = false;
  Completer<void>? resumeGate;
  Completer<void>? pauseGate;
  Completer<void>? releaseGate;
  final releaseEntered = Completer<void>();
  final disposeCompleted = Completer<void>();

  @override
  Stream<Duration> get onPositionChanged => positions.stream;
  @override
  Stream<void> get onPlayerComplete => completion.stream;
  @override
  Future<void> setReleaseMode(ReleaseMode mode) async {
    lastReleaseMode = mode;
    releaseEntered.complete();
    await releaseGate?.future;
  }

  @override
  Future<void> setAudioContext(AudioContext context) async {
    appliedContext = context;
  }

  @override
  Future<void> setVolume(double volume) async {
    volumes.add(volume);
  }

  final rates = <double>[];

  @override
  Future<void> setPlaybackRate(double playbackRate) async {
    rates.add(playbackRate);
  }

  @override
  Future<void> setSource(Source source) async {
    sources++;
    if (source is AssetSource) sourcePaths.add(source.path);
  }

  @override
  Future<Duration?> getDuration() async => const Duration(seconds: 30);
  @override
  Future<void> resume() async {
    resumes++;
    await resumeGate?.future;
    playing = true;
  }

  @override
  Future<void> pause() async {
    pauses++;
    await pauseGate?.future;
    playing = false;
  }

  @override
  Future<void> stop() async {
    playing = false;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    playing = false;
    await positions.close();
    await completion.close();
    disposeCompleted.complete();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Session {
  _Session({
    SongTimeline? timeline,
    bool missingAudio = false,
    ActivityLog? log,
  }) {
    controller = MotionSessionController(
      timeline:
          timeline ??
          SongTimeline(
            id: 'test',
            title: '測試',
            audio: 'assets/music/test.m4a',
            cues: [
              SongCue(
                move: BodyMove.clap,
                start: 0,
                end: 30,
                kind: CueKind.count,
                count: 2,
              ),
            ],
          ),
      camera: camera,
      clock: SongClock(now: () => now),
      audioPlayerFactory: () => switch (playerCreations++) {
        0 => player,
        1 => voicePlayer,
        _ => throw StateError('只應建立兩個播放器'),
      },
      loadAudioAsset: (_) async {
        if (missingAudio) throw StateError('測試音檔不存在');
      },
      restorePlayback: () async {
        await restoreGate?.future;
      },
      activityType: log == null ? null : ActivityType.rhythm,
      activityLog: log,
      activityDetails: const {'title': '動一動①'},
    );
  }

  final camera = _Camera();
  final player = _Player();
  final voicePlayer = _Player();
  late final MotionSessionController controller;
  int playerCreations = 0;
  double now = 0;
  Completer<void>? restoreGate;

  Future<void> calibrate({double start = 0}) async {
    for (var index = 0; index <= 31; index++) {
      camera.send(start + index / 10);
    }
    await _flush();
  }

  Future<void> advance(double seconds) async {
    now = seconds;
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }
}

Future<void> _flush() => Future<void>.delayed(Duration.zero);

SongTimeline _voiceTimeline() => SongTimeline(
  id: 'voice_test',
  title: '口令測試',
  music: 'assets/music/test_bgm.m4a',
  duration: 8,
  voices: [
    SongVoice(at: 1, clip: 'v14', duration: 1),
    SongVoice(at: 3, clip: 'v15', duration: 1),
    SongVoice(at: 5, clip: 'v18', duration: 1),
  ],
  cues: [
    SongCue(
      move: BodyMove.raiseLeft,
      start: 1,
      end: 4,
      kind: CueKind.once,
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  BodyPose side(double center, {double dx = 0}) => BodyPose([
        for (final point in seatedPose().points)
          BodyPoint(
            x: center + (point.x - 0.5) * 0.5 + dx,
            y: point.y,
            visibility: point.visibility,
          ),
      ]);

  test('兩個人時要兩個都校正好才開始;第二個人一直沒好,最多多等 5 秒', () async {
    final session = _Session();
    addTearDown(session.controller.dispose);
    await session.controller.start();
    for (var i = 0; i <= 32; i++) {
      final seconds = i / 10;
      session.camera.sendPeople(seconds, [
        side(0.27),
        side(0.73, dx: seconds < 1.5 ? (i.isEven ? 0.03 : -0.03) : 0),
      ]);
    }
    await _flush();
    expect(session.controller.phase, MotionSessionPhase.calibrating,
        reason: '左邊好了、右邊還在校正,先不要開始');
    for (var i = 33; i <= 47; i++) {
      session.camera.sendPeople(i / 10, [side(0.27), side(0.73)]);
    }
    await _flush();
    expect(session.controller.phase, isNot(MotionSessionPhase.calibrating));

    final restless = _Session();
    addTearDown(restless.controller.dispose);
    await restless.controller.start();
    for (var i = 0; i <= 79; i++) {
      restless.camera.sendPeople(i / 10, [
        side(0.27),
        side(0.73, dx: i.isEven ? 0.03 : -0.03),
      ]);
    }
    await _flush();
    expect(restless.controller.phase, MotionSessionPhase.calibrating);
    for (var i = 80; i <= 82; i++) {
      restless.camera.sendPeople(i / 10, [
        side(0.27),
        side(0.73, dx: i.isEven ? 0.03 : -0.03),
      ]);
    }
    await _flush();
    expect(restless.controller.phase, isNot(MotionSessionPhase.calibrating));
  });

  test('只算一個人：跟丟再出現換了編號，前面做到的動作還算、不重複算', () async {
    final log = MemoryActivityLog();
    final session = _Session(
      timeline: SongTimeline(
        id: 'single',
        title: '單人',
        music: 'assets/music/test_bgm.m4a',
        duration: 12,
        voices: [SongVoice(at: 1, clip: 'v14', duration: 1)],
        cues: [
          SongCue(move: BodyMove.raiseLeft, start: 1, end: 4, kind: CueKind.once),
          SongCue(move: BodyMove.raiseLeft, start: 7, end: 10, kind: CueKind.once),
        ],
      ),
      missingAudio: true,
      log: log,
    );
    addTearDown(session.controller.dispose);
    await session.controller.start();
    await session.calibrate();
    expect(session.controller.phase, MotionSessionPhase.playing);

    await session.advance(2);
    for (var i = 0; i < 10; i++) {
      session.camera.send(3.2 + i / 10, movedPose(BodyMove.raiseLeft));
    }
    await _flush();
    expect(session.controller.achieved, 1);
    final pulses = session.controller.achievementPulse;

    await session.advance(7.5);
    for (var i = 0; i < 10; i++) {
      session.camera.send(8 + i / 10, movedPose(BodyMove.raiseLeft));
    }
    await _flush();
    expect(session.controller.identityGenerations[0], 1, reason: '真的換了編號');
    expect(session.controller.achieved, 2);
    expect(session.controller.displayedAchieved, 2);
    expect(session.controller.achievementPulse, pulses + 1);

    await session.advance(12);
    await session.advance(13.5);
    expect(session.controller.phase, MotionSessionPhase.completed);
    expect(log.records.single.done, 2);
  });

  group('活動紀錄', () {
    test('歌放完:記一筆做完的(做到幾個、一共幾個、哪一首歌)', () async {
      final log = MemoryActivityLog();
      final session = _Session(timeline: _voiceTimeline(), missingAudio: true, log: log);
      await session.controller.start();
      await session.calibrate();
      expect(session.controller.phase, MotionSessionPhase.playing);

      await session.advance(8);
      await session.advance(9);
      expect(session.controller.phase, MotionSessionPhase.completed);

      final record = log.records.single;
      expect(record.type, ActivityType.rhythm);
      expect(record.finished, isTrue);
      expect(record.total, 1);
      expect(record.details, {'title': '動一動①'});
      session.controller.dispose();
      expect(log.records, hasLength(1), reason: '離開時不會再記一次');
    });

    test('歌放到一半離開:記一筆中途結束的', () async {
      final log = MemoryActivityLog();
      final session = _Session(timeline: _voiceTimeline(), missingAudio: true, log: log);
      await session.controller.start();
      await session.calibrate();
      await session.advance(2);

      session.controller.dispose();

      expect(log.records.single.finished, isFalse);
    });

    test('歌還沒開始(還在校正)就離開:不記', () async {
      final log = MemoryActivityLog();
      final session = _Session(timeline: _voiceTimeline(), missingAudio: true, log: log);
      await session.controller.start();

      session.controller.dispose();

      expect(log.records, isEmpty);
    });
  });

  test('新時間軸沒有任何音檔仍可校正，依 duration 加一秒寬限完成', () async {
    final session = _Session(timeline: _voiceTimeline(), missingAudio: true);
    addTearDown(session.controller.dispose);
    await session.controller.start();
    expect(session.controller.phase, MotionSessionPhase.calibrating);
    expect(session.controller.errorMessage, isNull);
    expect(session.playerCreations, 0);
    await session.calibrate();
    expect(session.controller.phase, MotionSessionPhase.playing);
    await session.advance(1);
    await session.advance(4.5);
    expect(session.controller.phase, MotionSessionPhase.playing);
    await session.advance(8);
    expect(session.controller.phase, MotionSessionPhase.grace);
    await session.advance(8.9);
    expect(session.controller.phase, MotionSessionPhase.grace);
    await session.advance(9);
    expect(session.controller.phase, MotionSessionPhase.completed);
    expect(session.camera.ownsCamera, isFalse);
  });

  test('新時間軸忽略背景音樂位置與循環完成事件', () async {
    final session = _Session(timeline: _voiceTimeline());
    addTearDown(session.controller.dispose);
    await session.controller.start();
    await session.calibrate();
    expect(session.playerCreations, 2);
    expect(session.player.lastReleaseMode, ReleaseMode.loop);
    expect(session.player.volumes.last, 0.85);
    expect(session.voicePlayer.volumes.last, 1);
    for (final player in [session.player, session.voicePlayer]) {
      expect(player.appliedContext!.android.audioFocus, AndroidAudioFocus.none);
      expect(
        player.appliedContext!.iOS.category,
        AVAudioSessionCategory.playback,
      );
    }
    await session.advance(1.5);
    session.player.positions.add(const Duration(seconds: 100));
    session.player.completion.add(null);
    await _flush();
    expect(session.controller.songSeconds, 1.5);
    expect(session.controller.phase, MotionSessionPhase.playing);
    session.player.positions.add(Duration.zero);
    session.player.completion.add(null);
    await session.advance(2);
    expect(session.controller.songSeconds, 2);
    expect(session.controller.phase, MotionSessionPhase.playing);
    session.voicePlayer.completion.add(null);
    await _flush();
    expect(session.player.volumes.last, 0.85);
    await session.advance(8.5);
    expect(session.controller.phase, MotionSessionPhase.grace);
    expect(session.player.volumes.last, 0.425);
    await session.advance(9);
    expect(session.controller.phase, MotionSessionPhase.completed);
    expect(session.player.playing, isFalse);
  });

  test('口令播放中暫停及進背景會凍結時鐘，恢復不補播舊口令', () async {
    final session = _Session(timeline: _voiceTimeline());
    addTearDown(session.controller.dispose);
    await session.controller.start();
    await session.calibrate();
    await session.advance(1);
    expect(session.voicePlayer.sourcePaths, ['music/voice/v14.m4a']);
    expect(session.voicePlayer.playing, isTrue);
    expect(session.player.volumes.last, 0.4);
    await session.controller.pause();
    await session.advance(50);
    expect(session.controller.songSeconds, 1);
    expect(session.voicePlayer.playing, isFalse);
    expect(session.player.playing, isFalse);
    await session.controller.resume();
    await session.advance(51);
    expect(session.controller.songSeconds, 2);
    expect(session.voicePlayer.sourcePaths, ['music/voice/v14.m4a']);
    expect(session.player.volumes.last, 0.85);

    session.now = 52;
    session.controller.setBackground(true);
    await _flush();
    await session.advance(100);
    expect(session.controller.songSeconds, 3);
    session.controller.setBackground(false);
    await session.advance(101);
    expect(session.controller.paused, isTrue);
    expect(session.controller.songSeconds, 3);
    expect(session.player.playing, isFalse);
    await session.controller.resume();
    await session.advance(102);
    expect(session.controller.songSeconds, 4);
    expect(session.voicePlayer.sourcePaths, ['music/voice/v14.m4a']);
    await session.advance(103);
    expect(session.controller.songSeconds, 5);
    expect(session.voicePlayer.sourcePaths, [
      'music/voice/v14.m4a',
      'music/voice/v18.m4a',
    ]);
  });

  test('新時間軸背景音樂初次 resume 未完成就進背景，仍會排入暫停', () async {
    final session = _Session(timeline: _voiceTimeline());
    addTearDown(session.controller.dispose);
    await session.controller.start();
    session.player.resumeGate = Completer<void>();
    await session.calibrate();
    expect(session.player.resumes, 1);
    session.controller.setBackground(true);
    session.player.resumeGate!.complete();
    await _flush();
    await session.advance(100);
    expect(session.controller.paused, isTrue);
    expect(session.controller.songSeconds, 0);
    expect(session.player.playing, isFalse);
    expect(session.voicePlayer.resumes, 0);
    session.controller.setBackground(false);
    await session.controller.resume();
    await session.advance(101);
    expect(session.controller.songSeconds, 1);
    expect(session.player.resumes, 2);
    expect(session.voicePlayer.sourcePaths, ['music/voice/v14.m4a']);
  });

  test('繼續正在設定音訊時進背景，回前景仍需手動繼續', () async {
    final session = _Session();
    addTearDown(session.controller.dispose);
    await session.controller.start();
    await session.calibrate();
    expect(session.player.resumes, 1);
    session.now = 1;
    await session.controller.pause();
    final frozen = session.controller.songSeconds;
    session.restoreGate = Completer<void>();
    final resuming = session.controller.resume();
    session.controller.setBackground(true);
    session.controller.setBackground(false);
    session.restoreGate!.complete();
    await resuming;
    await _flush();
    session.now = 10;
    expect(session.controller.paused, isTrue);
    expect(session.player.resumes, 1);
    expect(session.player.playing, isFalse);
    expect(session.controller.songSeconds, frozen);
    await session.controller.resume();
    expect(session.player.resumes, 2);
    expect(session.controller.paused, isFalse);
  });

  test('原生 resume 尚未完成就進背景，後續 pause 排在它後面', () async {
    final session = _Session();
    addTearDown(session.controller.dispose);
    await session.controller.start();
    await session.calibrate();
    await session.controller.pause();
    session.player.resumeGate = Completer<void>();
    final resuming = session.controller.resume();
    await _flush();
    expect(session.player.resumes, 2);
    session.controller.setBackground(true);
    session.player.resumeGate!.complete();
    await resuming;
    await _flush();
    expect(session.player.playing, isFalse);
    expect(session.controller.paused, isTrue);
  });

  test('resume 回覆前收到播完事件，仍累計完整一秒寬限', () async {
    final session = _Session();
    addTearDown(session.controller.dispose);
    await session.controller.start();
    session.player.resumeGate = Completer<void>();
    await session.calibrate();
    expect(session.player.resumes, 1);
    session.player.completion.add(null);
    expect(session.controller.phase, MotionSessionPhase.grace);
    session.now = 0.5;
    expect(session.controller.songSeconds, 30.5);
    session.player.resumeGate!.complete();
    await _flush();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(session.controller.phase, MotionSessionPhase.grace);
    session.now = 1;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(session.controller.phase, MotionSessionPhase.completed);
  });

  test('結束必須等相機停止，結果頁 dispose 不再 stop', () async {
    final session = _Session();
    await session.controller.start();
    session.camera.stopGate = Completer<void>();
    final finishing = session.controller.finish();
    await _flush();
    expect(session.controller.phase, MotionSessionPhase.closing);
    session.camera.stopGate!.complete();
    await finishing;
    expect(session.controller.phase, MotionSessionPhase.completed);
    expect(session.camera.ownsCamera, isFalse);
    session.controller.dispose();
    await session.player.disposeCompleted.future;
    expect(session.camera.stops, 1);
  });

  test('準備音訊期間離開，不會在 dispose 之後繼續設定來源或開相機', () async {
    final session = _Session();
    session.player.releaseGate = Completer<void>();
    final starting = session.controller.start();
    await session.player.releaseEntered.future;
    session.controller.dispose();
    session.player.releaseGate!.complete();
    await starting;
    await session.player.disposeCompleted.future;
    expect(session.player.sources, 0);
    expect(session.camera.starts, 0);
  });

  test('沒有相機權限:進錯誤畫面並標出是權限,其他開不起來的原因不算', () async {
    final denied = _Session();
    denied.camera.startError =
        PlatformException(code: FaceMesh.cameraDeniedCode, message: '使用者未授權相機權限');
    await denied.controller.start();
    expect(denied.controller.phase, MotionSessionPhase.error);
    expect(denied.controller.cameraDenied, isTrue);

    final failed = _Session();
    failed.camera.startError = PlatformException(code: 'camera_failed');
    await failed.controller.start();
    expect(failed.controller.phase, MotionSessionPhase.error);
    expect(failed.controller.cameraDenied, isFalse);
    expect(failed.controller.errorMessage, contains('請確認相機權限'));
  });
}
