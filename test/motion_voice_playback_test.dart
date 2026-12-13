import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/media/motion_voice_playback.dart';
import 'package:futuremode2026/core/motion/song_timeline.dart';

class _Player implements AudioPlayer {
  final completion = StreamController<void>.broadcast(sync: true);
  final sources = <Source>[];
  final volumes = <double>[];
  AudioContext? context;
  @override
  ReleaseMode releaseMode = ReleaseMode.release;
  bool playing = false;
  bool disposed = false;
  int resumes = 0;
  int pauses = 0;
  int stops = 0;
  bool failSource = false;
  Completer<void>? sourceGate;
  Completer<void>? resumeGate;

  @override
  double get volume => volumes.last;

  @override
  Stream<void> get onPlayerComplete => completion.stream;

  @override
  Future<void> setAudioContext(AudioContext context) async {
    this.context = context;
  }

  @override
  Future<void> setReleaseMode(ReleaseMode releaseMode) async {
    this.releaseMode = releaseMode;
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
    sources.add(source);
    await sourceGate?.future;
    if (failSource) throw StateError('無法解碼音檔');
  }

  @override
  Future<void> resume() async {
    resumes++;
    await resumeGate?.future;
    playing = true;
  }

  @override
  Future<void> pause() async {
    pauses++;
    playing = false;
  }

  @override
  Future<void> stop() async {
    stops++;
    playing = false;
  }

  @override
  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    playing = false;
    await completion.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Playback {
  _Playback({
    Set<String> missingAssets = const {},
  }) {
    helper = MotionVoicePlayback(
      timeline: SongTimeline(
        id: 'test',
        title: '測試',
        music: musicAsset,
        voices: [voice],
        duration: 30,
        cues: [],
      ),
      createPlayer: () {
        final player = _Player();
        players.add(player);
        return player;
      },
      loadAsset: (asset) async {
        if (missingAssets.contains(asset)) throw StateError('音檔尚未準備好');
      },
    );
  }

  static const musicAsset = 'assets/music/test_bgm.m4a';
  final voice = SongVoice(at: 3, clip: 'v05', duration: 2);
  final players = <_Player>[];
  late final MotionVoicePlayback helper;

  _Player get musicPlayer => players[0];
  _Player get voicePlayer => players[1];
}

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('背景音樂循環且音量為 0.85，口令音量為 1，兩者設定混音', () async {
    final playback = _Playback();
    addTearDown(playback.helper.dispose);
    await playback.helper.prepare();

    expect(playback.players, hasLength(2));
    expect(playback.musicPlayer.releaseMode, ReleaseMode.loop);
    expect(playback.musicPlayer.volume, 0.85);
    expect(playback.voicePlayer.releaseMode, ReleaseMode.stop);
    expect(playback.voicePlayer.volume, 1);
    expect(
      (playback.musicPlayer.sources.single as AssetSource).path,
      'music/test_bgm.m4a',
    );
    for (final player in playback.players) {
      expect(player.context!.android.audioFocus, AndroidAudioFocus.none);
      expect(player.context!.iOS.category, AVAudioSessionCategory.playback);
    }

    await playback.helper.resume();
    expect(playback.musicPlayer.playing, isTrue);
    expect(playback.voicePlayer.playing, isFalse);
  });

  test('口令播放時背景降為 0.4，播完恢復 0.85', () async {
    final playback = _Playback();
    addTearDown(playback.helper.dispose);
    await playback.helper.prepare();
    await playback.helper.resume();
    await playback.helper.playVoice(playback.voice);

    expect(playback.voicePlayer.playing, isTrue);
    expect(playback.voicePlayer.volume, 1);
    expect(playback.musicPlayer.playing, isTrue);
    expect(playback.musicPlayer.volume, 0.4);
    expect(
      (playback.voicePlayer.sources.single as AssetSource).path,
      'music/voice/v05.m4a',
    );
    playback.voicePlayer.completion.add(null);
    await _flush();
    expect(playback.musicPlayer.volume, 0.85);
  });

  test('略過缺少的口令，背景維持正常音量', () async {
    final playback = _Playback(
      missingAssets: {'assets/music/voice/v05.m4a'},
    );
    addTearDown(playback.helper.dispose);
    await playback.helper.prepare();
    await playback.helper.resume();
    await playback.helper.playVoice(playback.voice);

    expect(playback.players, hasLength(1));
    expect(playback.musicPlayer.playing, isTrue);
    expect(playback.musicPlayer.volume, 0.85);
  });

  test('缺少背景音樂仍可正常播放口令', () async {
    final playback = _Playback(missingAssets: {_Playback.musicAsset});
    addTearDown(playback.helper.dispose);
    await playback.helper.prepare();
    await playback.helper.resume();
    await playback.helper.playVoice(playback.voice);

    expect(playback.players, hasLength(1));
    expect(playback.players.single.volume, 1);
    expect(playback.players.single.playing, isTrue);
    playback.players.single.completion.add(null);
    await _flush();
  });

  test('口令存在但播放失敗時，還原背景音量', () async {
    final playback = _Playback();
    addTearDown(playback.helper.dispose);
    await playback.helper.prepare();
    await playback.helper.resume();
    playback.voicePlayer.failSource = true;
    await playback.helper.playVoice(playback.voice);

    expect(playback.voicePlayer.playing, isFalse);
    expect(playback.musicPlayer.volume, 0.85);
  });

  test('口令載入途中暫停，載完也不能開始播放', () async {
    final playback = _Playback();
    addTearDown(playback.helper.dispose);
    await playback.helper.prepare();
    await playback.helper.resume();
    final gate = playback.voicePlayer.sourceGate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    final playing = playback.helper.playVoice(playback.voice);
    await _flush();
    expect(playback.voicePlayer.sources, hasLength(1));

    final pausing = playback.helper.pause();
    gate.complete();
    await Future.wait([playing, pausing]);
    expect(playback.voicePlayer.resumes, 0);
    expect(playback.voicePlayer.playing, isFalse);
    expect(playback.musicPlayer.playing, isFalse);
    await playback.helper.playVoice(playback.voice);
    expect(playback.voicePlayer.sources, hasLength(1));
  });

  test('原生口令 resume 未完成就暫停，完成後仍會停止', () async {
    final playback = _Playback();
    addTearDown(playback.helper.dispose);
    await playback.helper.prepare();
    await playback.helper.resume();
    final gate = playback.voicePlayer.resumeGate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    final playing = playback.helper.playVoice(playback.voice);
    await _flush();
    expect(playback.voicePlayer.resumes, 1);

    final pausing = playback.helper.pause();
    gate.complete();
    await Future.wait([playing, pausing]);
    expect(playback.voicePlayer.playing, isFalse);
    expect(playback.musicPlayer.playing, isFalse);
    expect(playback.musicPlayer.volume, 0.85);
  });

  test('暫停停止口令，恢復只播放背景音樂', () async {
    final playback = _Playback();
    addTearDown(playback.helper.dispose);
    await playback.helper.prepare();
    await playback.helper.resume();
    await playback.helper.playVoice(playback.voice);
    await playback.helper.pause();
    playback.voicePlayer.completion.add(null);
    await _flush();
    await playback.helper.resume();

    expect(playback.musicPlayer.resumes, 2);
    expect(playback.musicPlayer.playing, isTrue);
    expect(playback.musicPlayer.volume, 0.85);
    expect(playback.voicePlayer.resumes, 1);
    expect(playback.voicePlayer.playing, isFalse);
  });

  test('一秒淡出到零再停止，淡出期間口令完成不讓音量回升', () async {
    final playback = _Playback();
    addTearDown(playback.helper.dispose);
    await playback.helper.prepare();
    await playback.helper.resume();
    await playback.helper.playVoice(playback.voice);
    playback.helper.advance(30.5, fadeProgress: 0.5);
    await _flush();
    expect(playback.musicPlayer.volume, closeTo(0.2, 0.000001));

    playback.voicePlayer.completion.add(null);
    await _flush();
    expect(playback.musicPlayer.volume, lessThanOrEqualTo(0.2));
    playback.helper.advance(31, fadeProgress: 1);
    await _flush();
    expect(playback.musicPlayer.volume, 0);
    await playback.helper.stop();
    expect(playback.musicPlayer.playing, isFalse);
    expect(playback.voicePlayer.playing, isFalse);
  });

  test('dispose 中止載入中的口令並釋放兩個播放器', () async {
    final playback = _Playback();
    await playback.helper.prepare();
    await playback.helper.resume();
    final gate = playback.voicePlayer.sourceGate = Completer<void>();
    final playing = playback.helper.playVoice(playback.voice);
    await _flush();
    final disposing = playback.helper.dispose();
    gate.complete();
    await Future.wait([playing, disposing]);

    expect(playback.players.every((player) => player.disposed), isTrue);
    expect(playback.players.every((player) => !player.playing), isTrue);
    expect(playback.voicePlayer.resumes, 0);
    final musicResumes = playback.musicPlayer.resumes;
    await playback.helper.resume();
    await playback.helper.playVoice(playback.voice);
    playback.helper.advance(31, fadeProgress: 1);
    expect(playback.musicPlayer.resumes, musicResumes);
    expect(playback.voicePlayer.resumes, 0);
  });
}
