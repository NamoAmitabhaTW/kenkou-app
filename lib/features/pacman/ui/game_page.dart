import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;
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
import '../domain/maze_game.dart';
import 'maze_painter.dart';
import '../../../core/game_settings.dart';

enum _Phase { loading, countdown, playing, finished }

const _countdownSeconds = 3;

class PacmanGamePage extends StatefulWidget {
  const PacmanGamePage({
    super.key,
    required this.settings,
    this.activityLog,
    this.random,
  });

  final GameSettings settings;

  final ActivityLog? activityLog;

  final math.Random? random;

  @override
  State<PacmanGamePage> createState() => _PacmanGamePageState();
}

class _PacmanGamePageState extends State<PacmanGamePage>
    with SingleTickerProviderStateMixin {
  late MazeGame _game;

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

  double _phaseTime = 0;

  double _clock = 0;

  Duration _lastTick = Duration.zero;

  MoveDirection? _lastDirection;
  double _lastDirectionAt = -99;

  MazeGame _newGame() => MazeGame(
        cellsPerSecond: widget.settings.cellsPerSecond,
        cellsPerCommand: widget.settings.cellsPerCommand,
        monsterCount: widget.settings.monsterCount,
        monsterSpeed: widget.settings.monsterSpeed,
        random: widget.random,
      );

  @override
  void initState() {
    super.initState();
    _game = _newGame();
    _ticker = createTicker(_onTick)..start();
    _hits = _voice.hits.listen(_onSyllable);
    _voice.onStopped = _onVoiceStopped;
    _boot();
  }

  Future<void> _boot() async {
    if (!isSpeechServiceConfigured) {
      debugLog('PACMAN', '沒有設定語音辨識服務,這局用手指');
      _voiceError = '請用手指滑動操控';
      await _hintClosed.future;
      if (!mounted) return;
      setState(() {
        _phase = _Phase.countdown;
        _phaseTime = 0;
      });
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
          '吃金幣 正在準備語音辨識:提示關掉後連線 ${clock.elapsedMilliseconds - hintMs}ms'
              '(${_voiceError == null ? '連上' : '連不上,改手指'}),進頁面到這裡共 ${clock.elapsedMilliseconds}ms');
    }
    setState(() {
      _phase = _Phase.countdown;
      _phaseTime = 0;
    });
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
      debugLog('PACMAN', '麥克風開不起來:$e');
      threw = true;
    }
    if (!mounted || !identical(_mic, mic)) return false;
    if (!micStarted) {
      _micDenied = !threw;
      _voiceError = '麥克風沒有打開，請用手指滑動操控';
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
    debugLog('PACMAN', '語音辨識連不上:${_voice.error}');
    setState(() => _voiceError = '語音辨識連不上，請用手指滑動操控');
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
    setState(() => _voiceError = '語音辨識停了，請用手指滑動操控');
  }

  void _logRound({required bool finished}) => _round?.finish(
        finished: finished,
        done: _game.score,
        details: {
          ActivityDetails.coins: _game.coinsEaten,
          ActivityDetails.cleared: _game.cleared,
        },
      );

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
    final direction = kDirectionBySyllable[hit.syllable];
    if (direction != null) _apply(direction);
  }

  void _apply(MoveDirection direction) {
    if (_phase != _Phase.playing) return;
    _game.turn(direction);
    _lastDirection = direction;
    _lastDirectionAt = _clock;
  }

  void _onSwipe(DragEndDetails details) {
    final velocity = details.velocity.pixelsPerSecond;
    if (velocity.distance < 120) return;
    _apply(velocity.dx.abs() > velocity.dy.abs()
        ? (velocity.dx > 0 ? MoveDirection.right : MoveDirection.left)
        : (velocity.dy > 0 ? MoveDirection.down : MoveDirection.up));
  }

  void _onTick(Duration elapsed) {
    final deltaSeconds =
        ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastTick = elapsed;
    _clock += deltaSeconds;

    switch (_phase) {
      case _Phase.loading:
      case _Phase.finished:
        break;
      case _Phase.countdown:
        _phaseTime += deltaSeconds;
        if (_phaseTime >= _countdownSeconds) _startPlaying();
      case _Phase.playing:
        _phaseTime += deltaSeconds;
        _game.update(deltaSeconds);
        if (_game.cleared ||
            _game.caught ||
            _phaseTime >= widget.settings.gameSeconds) {
          _phase = _Phase.finished;
          _logRound(finished: true);
          _stopVoice();
        }
    }

    if (mounted) setState(() {});
  }

  void _startPlaying() {
    _phase = _Phase.playing;
    _phaseTime = 0;
    _round = ActivityTracker(ActivityType.pacman,
        log: widget.activityLog ?? ActivityLogs.shared)
      ..start();
  }

  Future<void> _replay() async {
    _game = _newGame();
    _lastDirection = null;
    setState(() => _phase = _Phase.loading);
    await _boot();
  }

  double get _secondsLeft => switch (_phase) {
        _Phase.playing =>
          (widget.settings.gameSeconds - _phaseTime).clamp(0, double.infinity),
        _Phase.finished => 0,
        _Phase.loading || _Phase.countdown =>
          widget.settings.gameSeconds.toDouble(),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kMazeBackground,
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
    final left = _secondsLeft;
    final hurry = left <= 5;
    final recent = _clock - _lastDirectionAt < 0.8;
    final heard = recent ? _lastDirection : null;

    return GameStage(
      boardAspect: _game.width / _game.height,
      board: _board(),
      end: PillButton.close(onPressed: () => Navigator.pop(context)),
      stats: [
        ScorePill(
          icon: Icons.star_outline_rounded,
          iconColor: kCoinColor,
          value: '${_game.score}',
          suffix: '分',
          valueColor: kCoinInk,
        ),
        ScorePill(
          icon: Icons.schedule,
          prefix: '還剩',
          value: left.ceil().toString(),
          suffix: '秒',
          valueColor: hurry ? kAlertRed : kInk,
          unitColor: hurry ? kAlertRed : kInkSoft,
        ),
      ],
      cross: VoiceCross(
        keys: [
          for (final direction in MoveDirection.values)
            VoiceKey(
              slot: _slotOf(direction),
              word: direction.word,
              label: direction.short,
              icon: _iconOf(direction),
            ),
        ],
        heard: heard == null ? null : _slotOf(heard),
        onKey: (key) => _apply(
            MoveDirection.values.firstWhere((direction) => direction.word == key.word)),
      ),
      caption: '念出來，小精靈就往那邊走',
      footer: _footer(),
    );
  }

  static CrossSlot _slotOf(MoveDirection direction) => switch (direction) {
        MoveDirection.up => CrossSlot.up,
        MoveDirection.left => CrossSlot.left,
        MoveDirection.right => CrossSlot.right,
        MoveDirection.down => CrossSlot.down,
      };

  static IconData _iconOf(MoveDirection direction) => switch (direction) {
        MoveDirection.up => Icons.arrow_upward,
        MoveDirection.left => Icons.arrow_back,
        MoveDirection.right => Icons.arrow_forward,
        MoveDirection.down => Icons.arrow_downward,
      };

  Widget _board() {
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onPanEnd: _onSwipe,
          behavior: HitTestBehavior.opaque,
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: MazePainter(
                game: _game,
                mouth: _game.isMoving
                    ? 0.5 + 0.5 * math.sin(_clock * 13)
                    : 0.2,
                pulse: 0.5 + 0.5 * math.sin(_clock * 4),
                monsterStep: (_clock * 4).floor().isOdd,
              ),
            ),
          ),
        ),
        if (_phase == _Phase.countdown)
          ColoredBox(
            color: kPageBackground.withValues(alpha: 0.82),
            child: Center(
              child: FittedBox(fit: BoxFit.scaleDown, child: _countdownBody()),
            ),
          ),
      ],
    );
  }

  Widget? _footer() {
    final lines = <Widget>[
      if (_voiceError != null)
        PhraseText(_voiceError!,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: kCautionInk, fontSize: 17, fontWeight: FontWeight.w800)),
      if (kDebugMode && widget.settings.showDebug)
        Text(
          'heard: ${_voice.lastHeard.isEmpty ? '-' : _voice.lastHeard}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: kInkMuted, fontSize: 12),
        ),
    ];
    if (lines.isEmpty) return null;
    return Column(mainAxisSize: MainAxisSize.min, children: lines);
  }

  Widget _overlay({required Widget child}) => Positioned.fill(
        child: ColoredBox(
          color: kPageBackground.withValues(alpha: 0.95),
          child: Center(child: child),
        ),
      );

  Widget _countdownBody() {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    final type = AppType.of(context);
    final left = (_countdownSeconds - _phaseTime).ceil().clamp(1, _countdownSeconds);
    final size = (layout.isTablet ? 171 : 106) * scale;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: kBrandGreen,
            shape: BoxShape.circle,
            border: Border.all(color: kGold, width: 8 * scale),
          ),
          child: Text(
            '$left',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.62,
                fontWeight: FontWeight.w900,
                height: 1),
          ),
        ),
        SizedBox(height: 14 * scale),
        Text('要開始囉！',
            style: TextStyle(
                color: kInk,
                fontSize: layout.isTablet ? 46 : 31,
                fontWeight: FontWeight.w900)),
        SizedBox(height: 6 * scale),
        Text('念「怕、踏、卡、啦」，\n小精靈就會走',
            textAlign: TextAlign.center, style: type.body),
        if (_game.monsters.isNotEmpty) ...[
          SizedBox(height: 12 * scale),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 18 * scale, vertical: 8 * scale),
            decoration: BoxDecoration(
              color: kRose,
              borderRadius: BorderRadius.circular(16 * scale),
              border: Border.all(
                  color: kAlertRed.withValues(alpha: 0.35), width: 1.5 * scale),
            ),
            child: Text('小心不要被小怪獸抓到！',
                style: type.body.copyWith(
                    color: kAlertRed, fontWeight: FontWeight.w900)),
          ),
        ],
      ],
    );
  }

  Widget _resultView() {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    final type = AppType.of(context);

    Widget panel(String caption, String value, Color color) => Container(
          padding: EdgeInsets.symmetric(
              horizontal: (layout.isTablet ? 24 : 16) * scale,
              vertical: (layout.isTablet ? 16 : 11) * scale),
          decoration: BoxDecoration(
            color: kSurfaceMuted,
            borderRadius: BorderRadius.circular(23 * scale),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(caption, style: type.caption),
              Text(value,
                  softWrap: false,
                  style: TextStyle(
                      fontSize: layout.isTablet ? 46 : 34,
                      fontWeight: FontWeight.w900,
                      color: color,
                      height: 1.15)),
            ],
          ),
        );

    return Positioned.fill(
      child: GameResultView(
        title: _game.cleared
            ? '金幣全部吃完了！'
            : _game.caught
                ? '被小怪獸抓到了！'
                : '時間到！',
        lead: '念得好清楚，小精靈跑得好快。',
        medalValue: '${_game.coinsEaten}',
        medalCaption: '顆金幣',
        medalColor: kCoinInk,
        extra: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              panel('吃到金幣', '${_game.coinsEaten} 顆', kCoinInk),
              SizedBox(width: (layout.isTablet ? 29 : 14) * scale),
              panel('分數', '${_game.score} 分', kAccentGreen),
            ],
          ),
        ),
        onReplay: _replay,
        onBack: () => Navigator.pop(context),
      ),
    );
  }
}
