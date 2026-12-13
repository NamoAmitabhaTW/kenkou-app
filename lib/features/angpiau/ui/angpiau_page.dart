import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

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
import '../../../core/ui/permission_guide.dart';
import '../../../core/ui/phrase_text.dart';
import '../../../core/voice/cloud_speech_stream.dart';
import '../../../core/voice/cloud_syllable_listener.dart';
import '../../../core/voice/speech_debug_audio.dart';
import '../../../core/voice/syllable.dart';
import '../domain/angpiau_game.dart';
import 'board_view.dart';
import 'players_dialog.dart';

enum _Phase { loading, order, ready, recording, counting, review, moving, finished }

const _flashDuration = Duration(milliseconds: 600);

const _pauseAfterHit = Duration(milliseconds: 1600);
const _pauseAfterMove = Duration(milliseconds: 600);

class AngpiauPage extends StatefulWidget {
  const AngpiauPage({super.key, required this.names, this.activityLog, this.random});

  final List<String> names;

  final ActivityLog? activityLog;

  final math.Random? random;

  @override
  State<AngpiauPage> createState() => _AngpiauPageState();
}

class _AngpiauPageState extends State<AngpiauPage> {
  late AngpiauGame _game = _newGame();

  final _voice = CloudSyllableListener(provider: kGameSpeechProvider, requireStable: true);

  final _debugAudio = kDebugMode ? SpeechDebugAudio('angpiau') : null;
  StreamSubscription<SyllableHit>? _hits;
  MicStream? _mic;

  String? _voiceError;

  bool _voiceOff = false;

  bool _voiceLive = false;

  bool _micOff = false;

  _Phase _phase = _Phase.loading;

  ActivityTracker? _round;

  bool _opening = false;

  Stopwatch? _finishClock;

  final _heard = <Syllable>[];
  Timer? _countdown;
  int _secondsLeft = kRecordSeconds;
  Syllable? _flash;
  Timer? _flashTimer;

  VoiceMove? _move;
  MovePlan? _plan;

  Player? _mover;
  Player? _covered;
  bool _landed = false;
  Duration _moveDuration = Duration.zero;
  Timer? _moveTimer;

  AngpiauGame _newGame() => AngpiauGame(names: widget.names, random: widget.random);

  bool get _voiceUnavailable => !isSpeechServiceConfigured;

  bool get _fingerOnly => _voiceError != null || _micOff || _voiceUnavailable;

  @override
  void initState() {
    super.initState();
    _hits = _voice.hits.listen(_onSyllable);
    _voice.onStopped = _onVoiceStopped;
    if (_voiceUnavailable) {
      debugLog('ANGPIAU', '沒有設定語音辨識服務,這場用手指');
    } else {
      unawaited(warmUpSpeechService());
    }
  }

  void _onVoiceStopped(String reason) {
    if (!mounted) return;
    _voiceLive = false;
    _closeMic();
    setState(() => _voiceError = '語音辨識停了，請用手指按「怕踏卡啦」');
  }

  void _closeMic() {
    _mic?.dispose();
    _mic = null;
  }

  @override
  void dispose() {
    if (_phase != _Phase.finished) _logRound(finished: false);
    _countdown?.cancel();
    _flashTimer?.cancel();
    _moveTimer?.cancel();
    _hits?.cancel();
    _voice.dispose();
    _debugAudio?.discard();
    _closeMic();
    super.dispose();
  }

  void _logRound({required bool finished}) {
    final playerCount = _game.players.length;
    _round?.finish(
      finished: finished,
      done: playerCount,
      total: playerCount,
      details: {if (finished) ActivityDetails.winner: _game.ranking.first.label},
    );
  }

  void _beginBattle() {
    _round = ActivityTracker(ActivityType.angpiau, log: widget.activityLog ?? ActivityLogs.shared)..start();
    setState(() => _phase = _Phase.ready);
  }

  Future<void> _startRecording() async {
    if (_opening || (_phase != _Phase.ready && _phase != _Phase.review)) return;
    _opening = true;
    final clock = Stopwatch()..start();
    final tryVoice = !_micOff && !_voiceOff && !_voiceUnavailable;
    if (tryVoice) {
      setState(() {});
      await _openVoice();
    }
    _opening = false;
    if (!mounted) return;
    if (tryVoice) {
      debugLog('TIMING',
          '尪仔標 按開始到開始計時 ${clock.elapsedMilliseconds}ms(${_voiceLive ? '語音' : '連不上,改手指'})');
    }
    _heard.clear();
    _flash = null;
    _move = null;
    _plan = null;
    _secondsLeft = kRecordSeconds;
    _countdown?.cancel();
    _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      if (--_secondsLeft <= 0) {
        _finishRecording();
      } else {
        setState(() {});
      }
    });
    setState(() => _phase = _Phase.recording);
  }

  Future<void> _openVoice() async {
    _voiceError = null;
    var result = await _openMic();
    if (!mounted) return;
    if (result == _MicResult.denied) {
      final granted = await showMicPermissionGuide(
        context,
        reason: '沒有麥克風，也可以用手指按「怕踏卡啦」。',
        fallbackLabel: '先用手指按',
      );
      if (!mounted) return;
      result = granted ? await _openMic() : _MicResult.denied;
      if (!mounted) return;
    }
    if (result != _MicResult.open) {
      setState(() => _micOff = true);
      return;
    }
    final started = await _voice.start(exerciseId: 'patakala');
    if (!mounted) return;
    if (!started) {
      debugLog('ANGPIAU', '語音辨識連不上:${_voice.error}');
      _closeMic();
      setState(() {
        _voiceOff = true;
        _voiceError = '語音辨識連不上，請用手指按「怕踏卡啦」';
      });
      return;
    }
    _debugAudio?.begin();
    _voiceLive = true;
  }

  Future<_MicResult> _openMic() async {
    final mic = MicStream();
    _mic = mic;
    try {
      if (await mic.start(onChunk: _onChunk)) return _MicResult.open;
      _closeMic();
      return _MicResult.denied;
    } catch (e) {
      debugLog('ANGPIAU', '麥克風開不起來:$e');
      _closeMic();
      return _MicResult.failed;
    }
  }

  void _onChunk(Uint8List pcm) {
    if (!_voiceLive) return;
    _debugAudio?.add(pcm);
    _voice.feed(pcm);
  }

  void _onSyllable(SyllableHit hit) {
    if (_phase != _Phase.recording && _phase != _Phase.counting) return;
    _hear(hit.syllable);
  }

  void _hear(Syllable syllable) {
    final wait = _finishClock;
    if (_phase == _Phase.counting && wait != null) {
      debugLog('TIMING', '尪仔標 錄完後 ${wait.elapsedMilliseconds}ms 才收到「${syllable.label}」(不等定稿會漏掉)');
    }
    _heard.add(syllable);
    _flashTimer?.cancel();
    _flashTimer = Timer(_flashDuration, () {
      if (mounted) setState(() => _flash = null);
    });
    setState(() => _flash = syllable);
  }

  Future<void> _finishRecording() async {
    if (_phase != _Phase.recording) return;
    _countdown?.cancel();
    setState(() => _phase = _Phase.counting);
    final mic = _mic;
    _mic = null;
    if (mic != null) {
      final clock = _finishClock = Stopwatch()..start();
      await mic.dispose();
      _voiceLive = false;
      final file = _debugAudio?.save();
      if (file != null) debugLog('ANGPIAU', '錄音存成 $file');
      final done = await _voice.finish();
      _finishClock = null;
      debugLog('TIMING',
          '尪仔標 錄完到出結果 ${clock.elapsedMilliseconds}ms(${done ? '等到定稿' : '沒等到定稿'})');
      if (!mounted || _phase != _Phase.counting) return;
    } else {
      _voiceLive = false;
      _debugAudio?.discard();
      unawaited(_voice.stop());
    }
    final move = VoiceMove.of(_heard);
    String labels(List<Syllable> syllables) =>
        syllables.map((syllable) => syllable.label).join();
    debugLog(
        'ANGPIAU',
        '${_fingerOnly ? '按到' : '聽到'} ${_heard.length} 聲 ${labels(_heard)}'
        ' → 算前 ${move.heard.length} 聲 ${labels(move.heard)}'
        '(dx ${move.dx.toStringAsFixed(2)}、dy ${move.dy.toStringAsFixed(2)})');
    setState(() {
      _move = move;
      _plan = move.isEmpty ? null : _game.plan(move);
      _flash = null;
      _phase = _Phase.review;
    });
  }

  bool get _canMove => _phase == _Phase.review && _plan != null && !_plan!.stays;

  void _confirm() {
    final plan = _plan;
    if (!_canMove || plan == null) return;
    _mover = _game.current;
    _covered = plan.target;
    _landed = false;
    _moveDuration = slideDuration(plan.distance);
    _game.apply(plan);
    setState(() => _phase = _Phase.moving);
    _moveTimer = Timer(_moveDuration, () {
      if (!mounted) return;
      setState(() => _landed = true);
      _moveTimer = Timer(_covered == null ? _pauseAfterMove : _pauseAfterHit, _nextTurn);
    });
  }

  void _nextTurn() {
    if (!mounted) return;
    if (!_game.finished && !_micOff && !_voiceOff && !_voiceUnavailable) {
      unawaited(warmUpSpeechService());
    }
    setState(() {
      _mover = null;
      _covered = null;
      _landed = false;
      _moveDuration = Duration.zero;
      _move = null;
      _plan = null;
      if (_game.finished) {
        _phase = _Phase.finished;
        _logRound(finished: true);
      } else {
        _phase = _Phase.ready;
      }
    });
  }

  void _replay() {
    setState(() {
      _game = _newGame();
      _round = null;
      _micOff = false;
      _voiceOff = false;
      _voiceError = null;
      _phase = _Phase.order;
    });
  }

  Player get _turnPlayer => _mover ?? _game.current;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBackground,
      body: SafeArea(
        child: Stack(
          children: [
            _stage(),
            if (_phase == _Phase.loading) _overlay(_rulesCard(onDone: _readRules)),
            if (_phase == _Phase.order) _overlay(_orderCard()),
            if (_phase == _Phase.finished) Positioned.fill(child: _resultView()),
          ],
        ),
      ),
    );
  }

  Widget _overlay(Widget child) => Positioned.fill(
    child: ColoredBox(
      color: kPageBackground.withValues(alpha: 0.95),
      child: Center(child: child),
    ),
  );

  void _readRules() => setState(() => _phase = _Phase.order);

  void _showRules() {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: EdgeInsets.zero,
        child: _rulesCard(onDone: () => Navigator.pop(context)),
      ),
    );
  }

  Widget _stage() {
    final busy = _phase == _Phase.recording || _phase == _Phase.counting || _phase == _Phase.moving;
    return GameStage(
      boardAspect: 1,
      board: BoardView(
        game: _game,
        highlight: _phase == _Phase.finished ? null : _turnPlayer,
        covered: _covered,
        coveredDown: _landed,
        moveDuration: _moveDuration,
      ),
      end: PillButton.close(onPressed: () => Navigator.pop(context)),
      trailing: PillButton(label: '玩法', icon: Icons.menu_book_outlined, onPressed: busy ? null : _showRules),
      stats: [
        ScorePill(icon: Icons.groups_outlined, prefix: '還剩', value: '${_game.alive.length}', suffix: '人'),
      ],
      cross: _controls(),
      footer: _footer(),
    );
  }

  Widget _controls() {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    return Builder(
      builder: (context) {
        final landscape = CrossLayout.of(context);
        if (!landscape && layout.isTablet) {
          return Row(
            children: [
              Expanded(flex: 5, child: _cross()),
              SizedBox(width: 16 * scale),
              Expanded(
                flex: 6,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _turnRow(),
                    SizedBox(height: 12 * scale),
                    _messageBox(),
                    SizedBox(height: 12 * scale),
                    _buttons(),
                  ],
                ),
              ),
            ],
          );
        }
        Widget cross = _cross();
        if (!landscape) cross = CrossLayout(landscape: false, short: true, child: cross);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _turnRow(),
            SizedBox(height: 6 * scale),
            cross,
            SizedBox(height: 8 * scale),
            _messageBox(),
            SizedBox(height: 8 * scale),
            _buttons(),
          ],
        );
      },
    );
  }

  Widget _turnRow() {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    final player = _turnPlayer;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 6 * scale),
      decoration: BoxDecoration(
        color: kRose,
        borderRadius: BorderRadius.circular(16 * scale),
        border: Border.all(color: kAlertRed, width: 2),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TokenImage(number: player.number, size: (layout.isTablet ? 50 : 42) * scale),
              SizedBox(width: 10 * scale),
              Text(
                '輪到 ${player.label}',
                softWrap: false,
                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                style: TextStyle(
                  fontSize: layout.isTablet ? 30 : 25,
                  fontWeight: FontWeight.w900,
                  color: kRoseInk,
                  height: 1.2,
                ),
              ),
              SizedBox(width: 12 * scale),
              Text(
                _capturesText(player),
                softWrap: false,
                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                style: TextStyle(
                  fontSize: layout.isTablet ? 19 : 16,
                  fontWeight: FontWeight.w800,
                  color: kRoseInk,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cross() {
    final shown = _phase == _Phase.recording || _phase == _Phase.counting ? _flash : null;
    return VoiceCross(
      keys: [
        for (final heading in Heading.values)
          VoiceKey(slot: _slotOf(heading), word: heading.syllable.label, label: heading.label, icon: _iconOf(heading)),
      ],
      heard: shown == null ? null : _slotOf(Heading.of(shown)),
      onKey: _phase == _Phase.recording
          ? (key) => _hear(Heading.values.firstWhere((heading) => heading.syllable.label == key.word).syllable)
          : null,
      center: LayoutBuilder(
        builder: (context, box) => TokenImage(
          number: _turnPlayer.number,
          size: math.min(box.maxWidth, box.maxHeight) * 0.9,
        ),
      ),
    );
  }

  static CrossSlot _slotOf(Heading heading) => switch (heading) {
    Heading.up => CrossSlot.up,
    Heading.left => CrossSlot.left,
    Heading.right => CrossSlot.right,
    Heading.down => CrossSlot.down,
  };

  static IconData _iconOf(Heading heading) => switch (heading) {
    Heading.up => Icons.arrow_upward,
    Heading.left => Icons.arrow_back,
    Heading.right => Icons.arrow_forward,
    Heading.down => Icons.arrow_downward,
  };

  Widget _messageBox() {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    final tablet = layout.isTablet;
    final mainStyle = TextStyle(fontSize: tablet ? 21 : 18, fontWeight: FontWeight.w900, color: kInk, height: 1.3);
    final subStyle = TextStyle(fontSize: tablet ? 18 : 15, fontWeight: FontWeight.w700, color: kInkSoft, height: 1.3);
    final alertStyle = mainStyle.copyWith(color: kAlertRed);

    Widget line(String text, TextStyle style) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, softWrap: false, textAlign: TextAlign.center, style: style),
    );

    Widget busy(String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 22 * scale,
          child: const CircularProgressIndicator(strokeWidth: 3, color: kAccentGreen),
        ),
        SizedBox(width: 10 * scale),
        line(text, mainStyle),
      ],
    );

    final List<Widget> lines = switch (_phase) {
      _ when _opening => [busy('正在準備語音辨識…')],
      _Phase.recording => [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14 * scale,
              height: 14 * scale,
              decoration: const BoxDecoration(color: kAlertRed, shape: BoxShape.circle),
            ),
            SizedBox(width: 8 * scale),
            line(_fingerOnly ? '還剩 $_secondsLeft 秒' : '正在聽…還剩 $_secondsLeft 秒', mainStyle),
          ],
        ),
        line(
          _heard.isNotEmpty
              ? (_fingerOnly ? '按了：' : '聽到：') + _heard.map((heading) => heading.label).join()
              : '啦上、卡下、怕左、踏右',
          subStyle,
        ),
      ],
      _Phase.counting => [busy('正在整理聽到的字…')],
      _Phase.moving when _landed && _covered != null => [
        line('壓住了！', alertStyle),
        line('${_covered!.label} 出局', alertStyle),
      ],
      _Phase.review || _Phase.moving => _reviewLines(line, mainStyle, subStyle, alertStyle),
      _ => [
        line('按「開始」，$kRecordSeconds 秒內念「怕、踏、卡、啦」', mainStyle),
        line(_fingerOnly ? '按上下左右的格子，按越多下走越遠' : '念越多聲走越遠，可以混著念', subStyle),
      ],
    };

    return Container(
      height: (tablet ? 84 : 66) * scale,
      padding: EdgeInsets.symmetric(horizontal: 12 * scale, vertical: 6 * scale),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(16 * scale),
        border: Border.all(color: kBorder, width: 1.5),
      ),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: lines),
        ),
      ),
    );
  }

  List<Widget> _reviewLines(
    Widget Function(String, TextStyle) line,
    TextStyle mainStyle,
    TextStyle subStyle,
    TextStyle alertStyle,
  ) {
    final move = _move;
    final plan = _plan;
    if (move == null || move.isEmpty || plan == null) {
      return [
        line(_fingerOnly ? '沒有按到上下左右的格子' : '沒有聽到「怕、踏、卡、啦」', mainStyle),
        line('請重錄', subStyle),
      ];
    }
    final words = _heard.map((heading) => heading.label).join();
    final lead = _fingerOnly ? '按了：' : '聽到：';
    final heardLines = words.length <= 12
        ? [line('$lead$words', mainStyle)]
        : [
            line('$lead${words.substring(0, (words.length + 1) ~/ 2)}', mainStyle),
            line(words.substring((words.length + 1) ~/ 2), mainStyle),
          ];
    if (plan.stays) {
      final blocked = plan.blocked.map((heading) => heading.label).join('、');
      final problemLine = blocked.isEmpty ? '這樣會停在原地，請重錄' : '$blocked已經到邊了，請重錄';
      return [...heardLines, line(problemLine, subStyle.copyWith(color: kAlertRed))];
    }
    if (heardLines.length > 1) return heardLines;
    return [...heardLines, line('滿意按「確定」，不滿意按「重錄」', subStyle)];
  }

  Widget _buttons() {
    final scale = ScreenLayout.of(context).scale;
    switch (_phase) {
      case _Phase.review || _Phase.moving:
        final active = _phase == _Phase.review;
        return Row(
          children: [
            Expanded(
              child: AppButton(
                label: '重錄',
                icon: Icons.refresh,
                tone: AppButtonTone.secondary,
                size: AppButtonSize.small,
                onPressed: active ? _startRecording : null,
              ),
            ),
            SizedBox(width: 12 * scale),
            Expanded(
              child: AppButton(
                label: '確定',
                icon: Icons.check,
                size: AppButtonSize.small,
                onPressed: _canMove ? _confirm : null,
              ),
            ),
          ],
        );
      case _Phase.recording || _Phase.counting:
        return AppButton(
          label: '完成',
          icon: Icons.stop_rounded,
          size: AppButtonSize.small,
          onPressed: _phase == _Phase.recording ? _finishRecording : null,
        );
      case _:
        return AppButton(
          label: '開始',
          icon: Icons.mic_none_rounded,
          size: AppButtonSize.small,
          onPressed: _phase == _Phase.ready ? _startRecording : null,
        );
    }
  }

  Widget? _footer() {
    final text =
        _voiceError ??
        (_micOff
            ? '麥克風沒有打開，請用手指按「怕踏卡啦」'
            : _voiceUnavailable
                ? '請用手指按「怕踏卡啦」'
                : null);
    if (text == null) return null;
    return PhraseText(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: kCautionInk, fontSize: 17, fontWeight: FontWeight.w800),
    );
  }

  Widget _rulesCard({required VoidCallback onDone}) {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    final type = AppType.of(context);

    Widget title(String text) => Padding(
      padding: EdgeInsets.only(top: 12 * scale, bottom: 2 * scale),
      child: Text(text, style: type.subheading.copyWith(color: kBrandGreen, fontWeight: FontWeight.w900)),
    );
    Widget line(String text) => Padding(
      padding: EdgeInsets.only(top: 2 * scale),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(text, maxLines: 1, softWrap: false, style: type.body),
      ),
    );
    final bodySize = MediaQuery.textScalerOf(context).scale(type.body.fontSize ?? 20);
    Widget step(int number, String text) => Padding(
      padding: EdgeInsets.only(top: 4 * scale),
      child: Row(
        children: [
          Container(
            width: bodySize * 1.2,
            height: bodySize * 1.2,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: kBrandGreen, shape: BoxShape.circle),
            child: Text(
              '$number',
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontSize: bodySize * 0.75, fontWeight: FontWeight.w900, color: Colors.white, height: 1),
            ),
          ),
          SizedBox(width: 8 * scale),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(text, maxLines: 1, softWrap: false, style: type.body),
            ),
          ),
        ],
      ),
    );
    Widget tile(Heading heading) => Expanded(
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: 3 * scale),
        padding: EdgeInsets.symmetric(horizontal: 4 * scale, vertical: 8 * scale),
        decoration: BoxDecoration(color: kSurfaceMuted, borderRadius: BorderRadius.circular(14 * scale)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                heading.syllable.label,
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: kInk, height: 1.1),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_iconOf(heading), size: 20 * scale, color: kBrandGreen),
                  SizedBox(width: 2 * scale),
                  Text(heading.label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kInkSoft)),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    final side = (layout.isTablet ? 22 : 16) * scale;
    return Padding(
      padding: EdgeInsets.all(16 * scale),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560 * scale),
        child: Container(
          padding: EdgeInsets.fromLTRB(side, 22 * scale, side, 18 * scale),
          decoration: panelDecoration(radius: 26 * scale),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wantsLandscape(MediaQuery.sizeOf(context))) ...[
                const RotateHintLine(),
                SizedBox(height: 14 * scale),
              ],
              Text('尪仔標怎麼玩', textAlign: TextAlign.center, style: type.title),
              SizedBox(height: 2 * scale),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      title('怎麼玩'),
                      line('大家輪流，輪到的人念「怕、踏、卡、啦」'),
                      line('移動自己的尪仔標。'),
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 6 * scale),
                        child: Row(
                          children: [for (final heading in [Heading.up, Heading.down, Heading.left, Heading.right]) tile(heading)],
                        ),
                      ),
                      line('念越多聲走越遠，可以混著念。'),
                      title('怎麼贏'),
                      line('碰到別人的尪仔標，就壓住他，他就出局。'),
                      line('壓住最多人的是第一名。'),
                      line('一樣多的話，比較晚出局的排前面。'),
                      title('怎麼操作'),
                      step(1, '按「開始」後，$kRecordSeconds 秒內念完。'),
                      step(2, '按「完成」或等時間到，看看聽到的字。'),
                      step(3, '滿意按「確定」，不滿意按「重錄」。'),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 16 * scale),
              AppButton(
                label: '知道了',
                icon: Icons.check,
                size: AppButtonSize.big,
                onPressed: onDone,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _orderCard() {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    final type = AppType.of(context);
    return Padding(
      padding: EdgeInsets.all(16 * scale),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520 * scale),
        child: Container(
          padding: EdgeInsets.fromLTRB(20 * scale, 22 * scale, 20 * scale, 18 * scale),
          decoration: panelDecoration(radius: 26 * scale),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('順序抽好了', textAlign: TextAlign.center, style: type.title),
              SizedBox(height: 4 * scale),
              Text('照這個順序輪流', textAlign: TextAlign.center, style: type.caption),
              SizedBox(height: 12 * scale),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final (index, player) in _game.order.indexed)
                        _playerRow('第 ${index + 1} 位', player, scale, type),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 14 * scale),
              AppButton(
                label: '開始對戰',
                icon: Icons.play_arrow_rounded,
                size: AppButtonSize.big,
                onPressed: _beginBattle,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _capturesText(Player player) => '壓住 ${player.captures} 人';

  Widget _playerRow(String lead, Player player, double scale, AppType type, {String? note}) => Padding(
    padding: EdgeInsets.symmetric(vertical: 4 * scale),
    child: Row(
      children: [
        SizedBox(
          width: 84 * scale,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(lead, style: type.body.copyWith(color: kInkSoft, fontWeight: FontWeight.w800)),
          ),
        ),
        TokenImage(number: player.number, size: 48 * scale),
        SizedBox(width: 10 * scale),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(player.label, softWrap: false, style: type.subheading),
                if (note != null) ...[
                  SizedBox(width: 12 * scale),
                  Text(note, softWrap: false, style: type.body.copyWith(color: kInkSoft, fontWeight: FontWeight.w800)),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _resultView() {
    final scale = ScreenLayout.of(context).scale;
    final type = AppType.of(context);
    final ranking = _game.ranking;
    final winner = ranking.first;
    return GameResultView(
      title: '第一名：${winner.label}',
      lead: '大家都念得好清楚，再來一局吧！',
      medalValue: '${winner.number}號',
      medalCaption: '第一名',
      extra: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 420 * scale),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 16 * scale, vertical: 8 * scale),
          decoration: BoxDecoration(color: kSurfaceMuted, borderRadius: BorderRadius.circular(20 * scale)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, player) in ranking.indexed) _playerRow('第 ${index + 1} 名', player, scale, type, note: _capturesText(player)),
            ],
          ),
        ),
      ),
      onReplay: _replay,
      onBack: () => Navigator.pop(context),
    );
  }
}

enum _MicResult { open, denied, failed }
