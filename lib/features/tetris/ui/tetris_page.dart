import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/debug_log.dart';
import '../../../core/history/activity_details.dart';
import '../../../core/history/activity_log.dart';
import '../../../core/history/activity_record.dart';
import '../../../core/history/activity_tracker.dart';
import '../../../core/media/mic_stream.dart';
import '../../../core/storage/activity_logs.dart';
import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/app_type.dart';
import '../../../core/ui/kit/buttons.dart';
import '../../../core/ui/kit/game_result.dart';
import '../../../core/ui/kit/game_stage.dart';
import '../../../core/ui/kit/rotate_hint.dart';
import '../../../core/ui/kit/voice_cross.dart';
import '../../../core/ui/overlays.dart';
import '../../../core/ui/permission_guide.dart';
import '../../../core/ui/phrase_text.dart';
import '../../../core/voice/cloud_speech_stream.dart';
import '../../../core/voice/cloud_syllable_listener.dart';
import '../../../core/voice/syllable.dart';
import '../domain/tetris_game.dart';
import 'tetris_painter.dart';

enum TetrisMove {
  left(Syllable.pa, '向左', '←'),
  right(Syllable.ta, '向右', '→'),
  down(Syllable.ka, '向下', '↓'),
  rotate(Syllable.ra, '旋轉', '↻');

  const TetrisMove(this.syllable, this.label, this.arrow);

  final Syllable syllable;
  final String label;
  final String arrow;

  String get word => syllable.label;
}

final _moveBySyllable = <Syllable, TetrisMove>{
  for (final move in TetrisMove.values) move.syllable: move,
};

enum _Phase { loading, playing, finished }

class TetrisPage extends StatefulWidget {
  const TetrisPage({
    super.key,
    required this.fallSeconds,
    this.limitSeconds,
    this.activityLog,
  });

  final ActivityLog? activityLog;

  final double fallSeconds;

  final int? limitSeconds;

  @override
  State<TetrisPage> createState() => _TetrisPageState();
}

class _TetrisPageState extends State<TetrisPage>
    with SingleTickerProviderStateMixin {
  late TetrisGame _game = _newGame();

  TetrisGame _newGame() => TetrisGame(fallSeconds: widget.fallSeconds);

  late final Ticker _ticker;

  final _voice = CloudSyllableListener(
      provider: kGameSpeechProvider, requireStable: true);
  MicStream? _mic;
  StreamSubscription<SyllableHit>? _hits;
  String? _voiceError;

  bool _micDenied = false;

  _Phase _phase = _Phase.loading;

  final _hintClosed = Completer<void>();

  void _closeHint() {
    if (!_hintClosed.isCompleted) _hintClosed.complete();
  }

  ActivityTracker? _round;

  double _playTime = 0;
  bool _timeUp = false;

  void _startRound() {
    _phase = _Phase.playing;
    _playTime = 0;
    _timeUp = false;
    _round = ActivityTracker(ActivityType.tetris,
        log: widget.activityLog ?? ActivityLogs.shared)
      ..start();
  }

  void _logRound({required bool finished}) => _round?.finish(
        finished: finished,
        done: _game.score,
        details: {
          ActivityDetails.lines: _game.lines,
          ActivityDetails.toppedOut: _game.isOver,
        },
      );
  Duration _lastTick = Duration.zero;
  double _clock = 0;

  TetrisMove? _lastMove;
  double _lastMoveAt = -99;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
    _hits = _voice.hits.listen(_onSyllable);
    _voice.onStopped = _onVoiceStopped;
    _boot();
  }

  Future<void> _boot() async {
    if (!isSpeechServiceConfigured) {
      debugLog('TETRIS', '沒有設定語音辨識服務,這局用手指');
      _voiceError = '請用手指按「怕踏卡啦」';
      await _hintClosed.future;
      if (!mounted) return;
      setState(_startRound);
      return;
    }
    final clock = Stopwatch()..start();
    unawaited(warmUpSpeechService());
    var micOk = await _openMic();
    if (!mounted) return;
    if (_micDenied) {
      await _hintClosed.future;
      if (!mounted) return;
      if (await _askForMic()) micOk = await _openMic();
    }
    if (!mounted) return;
    await _hintClosed.future;
    if (!mounted) return;
    final hintMs = clock.elapsedMilliseconds;
    if (micOk) await _startVoice();
    if (!mounted) return;
    if (micOk) {
      debugLog(
          'TIMING',
          '俄羅斯方塊 正在準備語音辨識:提示關掉後連線 ${clock.elapsedMilliseconds - hintMs}ms'
              '(${_voiceError == null ? '連上' : '連不上,改手指'}),進頁面到這裡共 ${clock.elapsedMilliseconds}ms');
    }
    setState(_startRound);
  }

  Future<bool> _openMic() async {
    _voiceError = null;
    _micDenied = false;
    final mic = MicStream();
    _mic = mic;
    var micStarted = false;
    var threw = false;
    try {
      micStarted = await mic.start(onChunk: _voice.feed);
    } catch (e) {
      debugLog('TETRIS', '麥克風開不起來:$e');
      threw = true;
    }
    if (!mounted || !identical(_mic, mic)) return false;
    if (!micStarted) {
      _micDenied = !threw;
      _voiceError = '麥克風沒有打開，請用手指按「怕踏卡啦」';
      _stopVoice();
    }
    return micStarted;
  }

  Future<bool> _askForMic() => showMicPermissionGuide(
    context,
    reason: '沒有麥克風，也可以用手指玩。',
    fallbackLabel: '先用手指玩',
  );

  Future<void> _startVoice() async {
    final mic = _mic;
    final speechStarted = await _voice.start(exerciseId: 'patakala');
    if (!mounted || !identical(_mic, mic) || speechStarted) return;
    debugLog('TETRIS', '語音辨識連不上:${_voice.error}');
    _voiceError = '語音辨識連不上，請用手指按「怕踏卡啦」';
    _stopVoice();
  }

  void _stopVoice() {
    unawaited(_voice.stop());
    _mic?.dispose();
    _mic = null;
  }

  void _onVoiceStopped(String reason) {
    if (!mounted) return;
    _stopVoice();
    setState(() => _voiceError = '語音辨識停了，請用手指按「怕踏卡啦」');
  }

  @override
  void dispose() {
    if (_phase == _Phase.playing) _logRound(finished: false);
    _ticker.dispose();
    _hits?.cancel();
    _voice.dispose();
    _mic?.dispose();
    _mic = null;
    super.dispose();
  }

  void _onSyllable(SyllableHit hit) {
    final move = _moveBySyllable[hit.syllable];
    if (move != null) _apply(move);
  }

  void _apply(TetrisMove move) {
    if (_phase != _Phase.playing || _game.isOver) return;
    switch (move) {
      case TetrisMove.left:
        _game.moveLeft();
      case TetrisMove.right:
        _game.moveRight();
      case TetrisMove.down:
        _game.moveDown();
      case TetrisMove.rotate:
        _game.rotate();
    }
    _lastMove = move;
    _lastMoveAt = _clock;
  }

  void _onTick(Duration elapsed) {
    final deltaSeconds = ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastTick = elapsed;
    _clock += deltaSeconds;

    if (_phase == _Phase.playing) {
      _game.update(deltaSeconds);
      _playTime += deltaSeconds;
      final limit = widget.limitSeconds;
      if (_game.isOver) {
        _endRound();
      } else if (limit != null && _playTime >= limit) {
        _timeUp = true;
        _endRound();
      }
    }
    if (mounted) setState(() {});
  }

  void _endRound() {
    _phase = _Phase.finished;
    _logRound(finished: true);
    _stopVoice();
  }

  void _finish() => setState(_endRound);

  double? get _secondsLeft {
    final limit = widget.limitSeconds;
    if (limit == null) return null;
    return switch (_phase) {
      _Phase.loading => limit.toDouble(),
      _Phase.playing => (limit - _playTime).clamp(0, double.infinity),
      _Phase.finished => 0,
    };
  }

  static String _clockText(double seconds) {
    final whole = seconds.ceil();
    return '${whole ~/ 60}:${(whole % 60).toString().padLeft(2, '0')}';
  }

  Future<void> _restart() async {
    setState(() {
      _game = _newGame();
      _phase = _Phase.loading;
    });
    await _boot();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBackground,
      body: SafeArea(
        child: Stack(
          children: [
            _stage(),
            if (_phase == _Phase.loading)
              _overlay(child: const PreparingView(detail: '正在準備語音辨識')),
            RotateHint(onClosed: _closeHint),
            if (_phase == _Phase.finished) _resultView(),
          ],
        ),
      ),
    );
  }

  Widget _stage() {
    final recent = _clock - _lastMoveAt < 0.8;
    final heard = recent ? _lastMove : null;
    final layout = ScreenLayout.of(context);
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;

    final score = ScorePill(
        prefix: '分數', value: '${_game.score}', valueColor: kAccentGreen);
    final lines = ScorePill(
        prefix: '消掉', value: '${_game.lines}', suffix: '列');
    final left = _secondsLeft;
    final hurry = left != null && left <= 10;
    final time = left == null
        ? null
        : ScorePill(
            icon: Icons.schedule,
            prefix: '還剩',
            value: _clockText(left),
            valueColor: hurry ? kAlertRed : kInk,
            unitColor: hurry ? kAlertRed : kInkSoft,
          );

    return GameStage(
      boardAspect: _game.columns / _game.rows,
      board: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: TetrisPainter(game: _game),
        ),
      ),
      end: PillButton.close(onPressed: () => Navigator.pop(context)),
      stats: [score, if (layout.isTablet || landscape) lines, ?time],
      statsStacked: false,
      trailing: widget.limitSeconds == null
          ? PillButton.primary(
              label: '結算',
              icon: Icons.sports_score,
              onPressed: _phase == _Phase.playing ? _finish : null,
            )
          : null,
      cross: VoiceCross(
        keys: [
          for (final move in TetrisMove.values)
            VoiceKey(
              slot: _slotOf(move),
              word: move.word,
              label: move.label,
              icon: _iconOf(move),
            ),
        ],
        heard: heard == null ? null : _slotOf(heard),
        onKey: (key) => _apply(
            TetrisMove.values.firstWhere((move) => move.word == key.word)),
      ),
      caption: '念出來，方塊就往那邊動；「啦」是旋轉',
      footer: _voiceError == null
          ? null
          : PhraseText(_voiceError!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: kCautionInk, fontSize: 17, fontWeight: FontWeight.w800)),
    );
  }

  static CrossSlot _slotOf(TetrisMove move) => switch (move) {
        TetrisMove.left => CrossSlot.left,
        TetrisMove.right => CrossSlot.right,
        TetrisMove.down => CrossSlot.down,
        TetrisMove.rotate => CrossSlot.up,
      };

  static IconData _iconOf(TetrisMove move) => switch (move) {
        TetrisMove.left => Icons.arrow_back,
        TetrisMove.right => Icons.arrow_forward,
        TetrisMove.down => Icons.arrow_downward,
        TetrisMove.rotate => Icons.rotate_right,
      };

  Widget _overlay({required Widget child}) => Positioned.fill(
        child: ColoredBox(
          color: kPageBackground.withValues(alpha: 0.95),
          child: Center(child: child),
        ),
      );

  Widget _resultView() {
    return Positioned.fill(
      child: GameResultView(
        title: _game.isOver
            ? '堆到頂了！'
            : _timeUp
                ? '時間到！'
                : '這局結束',
        lead: '念得很清楚，方塊排得真好。',
        medalValue: '${_game.score}',
        medalCaption: '分',
        extra: Text('消掉 ${_game.lines} 列', style: AppType.of(context).body),
        onReplay: _restart,
        onBack: () => Navigator.pop(context),
      ),
    );
  }
}
