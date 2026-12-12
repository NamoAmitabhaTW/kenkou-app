import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:live_audio/live_audio.dart';
import 'package:record/record.dart';

import '../../../core/debug_log.dart';
import '../../../core/history/activity_details.dart';
import '../../../core/history/activity_log.dart';
import '../../../core/history/activity_record.dart';
import '../../../core/history/activity_tracker.dart';
import '../../../core/live/live_cost.dart';
import '../../../core/live/live_session.dart';
import '../../../core/media/album_queue.dart';
import '../../../core/storage/activity_logs.dart';
import '../../../core/ui/album_notice.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/result_pieces.dart';
import '../data/draw_service.dart';
import '../domain/draw_activity.dart';
import '../domain/pingan_pose.dart';
import 'pingan_figure.dart';

enum _Phase { connecting, live, ended, failed }

class DrawSessionPage extends StatefulWidget {
  const DrawSessionPage({
    super.key,
    required this.elderName,
    required this.familyNames,
    this.activityLog,
  });

  final String elderName;
  final List<String> familyNames;

  final ActivityLog? activityLog;

  @override
  State<DrawSessionPage> createState() => _DrawSessionPageState();
}

class _DrawSessionPageState extends State<DrawSessionPage> {
  static const _endingSoundWait = Duration(seconds: 3);

  final _drawService = DrawService();
  final _album = AlbumQueue.shared;
  final _elapsed = Stopwatch();

  late final _activity = ActivityTracker(ActivityType.aiDraw,
      log: widget.activityLog ?? ActivityLogs.shared);

  void _logActivity({required bool finished}) => _activity.finish(
        finished: finished,
        done: _picture == null ? 0 : 1,
        total: 1,
        details: {
          if (_pictureTitle.isNotEmpty) ActivityDetails.title: _pictureTitle,
          if (_albumFile case final file?) ActivityDetails.picture: file,
          ActivityDetails.images: _images,
        },
      );

  LiveSession? _session;
  StreamSubscription<LiveEvent>? _eventSub;
  StreamSubscription<Uint8List>? _micSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<String>? _diagSub;
  Timer? _clock;

  _Phase _phase = _Phase.connecting;
  String? _error;

  String _subtitle = '';
  bool _newTurn = true;
  bool _speaking = false;
  bool _waitingForInput = false;
  bool _drawing = false;

  bool _greeting = false;

  bool _ending = false;

  bool _spokeAfterWrapUp = false;
  bool _closingDone = false;
  bool _sentDrawReminder = false;
  bool _sentDeadlineNotice = false;
  bool _sentTwoMinutes = false;

  String _plan = '';
  bool _sentWrapUp = false;
  int _edits = 0;

  bool _askedToDraw = false;
  bool _answeredAfterAsk = false;
  bool _drawButtonPressed = false;
  bool _gotFirstAudio = false;

  DrawnImage? _picture;
  String _pictureTitle = '';

  AlbumFailure? _albumSkipped;

  String? _albumFile;

  double _liveUsd = 0;
  int _turns = 0;
  int _images = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    if (_phase != _Phase.ended) _logActivity(finished: false);
    _clock?.cancel();
    _teardown();
    super.dispose();
  }

  Future<void> _start() async {
    final skipped = await _album.canProduce();
    if (!mounted) return;
    _albumSkipped = skipped;
    if (skipped != null) {
      await AlbumSkipNotice.showIfNeeded(context, skipped);
      if (!mounted) return;
    }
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
        activity: DrawActivity.id,
        elderName: widget.elderName,
        familyNames: widget.familyNames,
      );
      if (!mounted) {
        await session.close();
        await LiveAudio.stop();
        return;
      }
      _session = session;
      _eventSub = session.events.listen(_onEvent);
      _playingSub = LiveAudio.playing.listen(_onPlaying);
      _micSub = LiveAudio.mic.listen(_onMic);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!mounted || _session == null) return;
      session.sendText(DrawActivity.start);
      _elapsed.start();
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      _activity.start();
      setState(() => _phase = _Phase.live);
    } on FirebaseFunctionsException catch (e) {
      debugLog('DRAW', '領權杖失敗:${e.code} ${e.message}');
      _fail(e.code == 'unauthenticated'
          ? (kDebugMode
              ? 'App Check 沒有通過。\n開發時請用\nflutter run --dart-define-from-file=dart_defines.json'
              : '這支手機沒有通過驗證,暫時不能和平安玩')
          : e.message ?? '平安暫時沒辦法連線,請稍後再試');
    } catch (e) {
      debugLog('DRAW', '連線失敗:$e');
      _fail('平安暫時沒辦法連線,請稍後再試');
    }
  }

  void _onMic(Uint8List pcm) {
    final session = _session;
    if (session == null || _phase != _Phase.live) return;
    if (_drawing || _speaking) {
      session.sendAudio(Uint8List(pcm.length));
    } else {
      session.sendAudio(pcm);
    }
  }

  void _onPlaying(bool playing) {
    debugLog('DRAW', playing ? '開始播平安的聲音' : '平安的聲音播完了');
    _speaking = playing;
    if (!playing && (_ending || _closingDone)) {
      _finish();
      return;
    }
    if (mounted) setState(() {});
  }

  void _onEvent(LiveEvent event) {
    switch (event) {
      case LiveAudioOut(:final pcm):
        if (!_gotFirstAudio) {
          _gotFirstAudio = true;
          debugLog('DRAW', '收到平安的第一段聲音');
          setState(() => _greeting = true);
          Future.delayed(PinganPose.greetingTime, () {
            if (mounted) setState(() => _greeting = false);
          });
        }
        _waitingForInput = false;
        if (_sentWrapUp) _spokeAfterWrapUp = true;
        LiveAudio.play(pcm);
      case LiveTranscript(:final text):
        final shown = Subtitles.clean(text);
        if (shown.isEmpty) return;
        setState(() {
          if (_newTurn) {
            _subtitle = '';
            _newTurn = false;
          }
          _subtitle += shown;
        });
      case LiveTurnComplete():
        if (_subtitle.contains('還需要修改')) {
          setState(() => _plan = DrawActivity.planOf(_subtitle));
        }
        if (_subtitle.contains('要開始畫')) {
          _askedToDraw = true;
          _answeredAfterAsk = false;
          debugLog('DRAW', '平安問了要不要開始畫');
        }
        _newTurn = true;
        if (_sentWrapUp && _spokeAfterWrapUp && !_closingDone) {
          _closingDone = true;
          debugLog('DRAW', '平安說完結尾');
          if (!_speaking) _finish();
        }
      case LiveInterrupted():
        debugLog('DRAW', '平安被打斷');
        LiveAudio.flush();
        _newTurn = true;
      case LiveVoiceActivity(:final started):
        if (started && _askedToDraw) _answeredAfterAsk = true;
      case LiveWaitingForInput():
        setState(() => _waitingForInput = true);
      case LiveToolCall(:final calls):
        for (final call in calls) {
          _onToolCall(call);
        }
      case LiveUsage(:final usage):
        final turn = LiveCost.turnUsd(usage);
        _liveUsd += turn;
        _turns++;
        debugLog(
            'DRAW',
            '第 $_turns 輪用量 ${usage['totalTokenCount']} token,'
                '這輪約 US\$${turn.toStringAsFixed(4)},'
                'Live 累計約 US\$${_liveUsd.toStringAsFixed(3)}');
      case LiveClosed(:final code, :final reason):
        debugLog('DRAW', '連線關閉 $code $reason');
        if (_phase == _Phase.live) _finish();
    }
  }

  Future<void> _onToolCall(LiveFunctionCall call) async {
    final session = _session;
    if (session == null) return;
    switch (call.name) {
      case 'end_activity':
        session.sendToolResponse(call, {'result': 'ok'});
        _ending = true;
        Future.delayed(_endingSoundWait, () {
          if (_ending && !_speaking) _finish();
        });
      case 'draw_picture':
        final confirmed =
            _drawButtonPressed || (_askedToDraw && _answeredAfterAsk);
        if (!confirmed) {
          debugLog('DRAW', '還沒確認就要畫圖,先擋下來');
          session.sendToolResponse(call, {'result': '還沒確認'});
          return;
        }
        _drawButtonPressed = false;
        _askedToDraw = false;
        _answeredAfterAsk = false;
        final title = call.text('title');
        await _draw(call, () => _drawService.draw(call.text('prompt')));
        if (title.isNotEmpty && mounted) setState(() => _pictureTitle = title);
      case 'edit_picture':
        final previous = _picture;
        if (previous == null) {
          session.sendToolResponse(call, {'result': '畫不出來'});
        } else if (_edits >= DrawActivity.maxEdits) {
          session.sendToolResponse(
              call, {'result': DrawActivity.editLimitReached});
        } else {
          _edits++;
          await _draw(
              call, () => _drawService.edit(call.text('instruction'), previous));
        }
      default:
        session.sendToolResponse(call, {'result': 'ok'});
    }
  }

  Future<void> _draw(
      LiveFunctionCall call, Future<DrawnImage> Function() request) async {
    setState(() => _drawing = true);
    Map<String, Object?> response;
    try {
      final image = await request();
      response = {'result': call.name == 'draw_picture' ? '畫好了' : '改好了'};
      _images++;
      debugLog('DRAW', '第 $_images 張圖,約 US\$${LiveCost.image}');
      if (mounted) {
        setState(() => _picture = image);
      }
    } on FirebaseFunctionsException catch (e) {
      debugLog('DRAW', '畫圖失敗:${e.code} ${e.message}');
      response = {'result': '畫不出來'};
    } catch (e) {
      debugLog('DRAW', '畫圖失敗:$e');
      response = {'result': '畫不出來'};
    }
    _session?.sendToolResponse(call, response);
    if (mounted) setState(() => _drawing = false);
    _tick();
  }

  void _tick() {
    final session = _session;
    if (session == null || _phase != _Phase.live) return;
    final elapsed = _elapsed.elapsed;
    if (elapsed >= DrawActivity.giveUpAt) {
      _finish();
      return;
    }
    if (!_drawing && !_speaking) {
      final noPicture = _picture == null;
      if (noPicture &&
          !_sentDrawReminder &&
          elapsed >= DrawActivity.drawReminderAt &&
          elapsed < DrawActivity.deadlineNoticeAt) {
        _sentDrawReminder = true;
        session.sendText(DrawActivity.noPictureYet);
      } else if (noPicture &&
          !_sentDeadlineNotice &&
          elapsed >= DrawActivity.deadlineNoticeAt &&
          elapsed < DrawActivity.twoMinutesLeftAt) {
        _sentDeadlineNotice = true;
        session.sendText(DrawActivity.threeMinutesLeftNoPicture);
      } else if (!_sentTwoMinutes && elapsed >= DrawActivity.twoMinutesLeftAt) {
        _sentTwoMinutes = true;
        session.sendText(noPicture
            ? DrawActivity.twoMinutesLeftNoPicture
            : DrawActivity.twoMinutesLeft);
      } else if (!_sentWrapUp && elapsed >= DrawActivity.wrapUpAt) {
        _sentWrapUp = true;
        session.sendText(DrawActivity.wrapUp);
      }
    }
    if (mounted) setState(() {});
  }

  void _press(FamilyButton button) {
    final session = _session;
    if (session == null || _drawing || _phase != _Phase.live) return;
    session.sendText(button.message);
    if (button == FamilyButton.draw) _drawButtonPressed = true;
    if (button == FamilyButton.finish) {
      _sentWrapUp = true;
      Future.delayed(DrawActivity.finishTimeout, () {
        if (_phase == _Phase.live) _finish();
      });
    }
  }

  Future<void> _finish({bool leaving = false}) async {
    if (_phase == _Phase.ended || _phase == _Phase.failed) return;
    _clock?.cancel();
    final imagesUsd = _images * LiveCost.image;
    final totalUsd = _liveUsd + imagesUsd;
    debugLog(
        'DRAW',
        '這一場估算:Live $_turns 輪 US\$${_liveUsd.toStringAsFixed(3)}'
            ' + 畫圖 $_images 張 US\$${imagesUsd.toStringAsFixed(3)}'
            ' = US\$${totalUsd.toStringAsFixed(3)}'
            '(約 NT\$${(totalUsd * LiveCost.twdPerUsd).toStringAsFixed(1)})');
    if (mounted) setState(() => _phase = _Phase.ended);
    final teardown = _teardown();
    if (!leaving) await _keepPicture();
    _logActivity(finished: true);
    await teardown;
  }

  Future<void> _keepPicture() async {
    final picture = _picture;
    final recordId = _activity.recordId;
    if (picture == null || recordId == null || _albumSkipped != null) return;
    try {
      final name = await _album.addBytes(picture.bytes,
          recordId: recordId,
          extension: picture.mimeType == 'image/png' ? 'png' : 'jpg',
          kind: AlbumKind.picture);
      _albumFile = name;
      if (mounted) setState(() {});
    } catch (e) {
      debugLog('DRAW', '圖放不進待存區:$e');
    }
  }

  void _fail(String message) {
    _clock?.cancel();
    _teardown();
    _logActivity(finished: false);
    if (mounted) {
      setState(() {
        _phase = _Phase.failed;
        _error = message;
      });
    }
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

  String? get _albumNote =>
      _albumSkipped == null ? '完成活動，平安畫的圖才會存到相簿' : null;

  Future<bool> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('要結束一起說畫嗎?'),
        content: _albumNote == null
            ? null
            : Text('$_albumNote。現在離開，圖不會留下來。',
                style: const TextStyle(fontSize: 20, height: 1.4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('繼續玩'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('結束'),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  String get _statusText {
    if (_drawing) return '平安正在畫…';
    if (_speaking) return '平安在說話';
    if (_waitingForInput) return '平安在等大家說完';
    return '平安在聽';
  }

  IconData get _statusIcon {
    if (_drawing) return Icons.brush;
    if (_speaking) return Icons.record_voice_over;
    return Icons.hearing;
  }

  PinganPose get _pose => PinganPose.of(
        drawing: _drawing,
        speaking: _speaking,
        greeting: _greeting,
        closing: _sentWrapUp || _ending,
        ended: _phase == _Phase.ended,
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _phase != _Phase.live,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave()) {
          await _finish(leaving: true);
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text(DrawActivity.title)),
        body: SafeArea(
          child: switch (_phase) {
            _Phase.connecting => _Message(
                pose: PinganPose.wave,
                text: '正在請平安過來…',
                note: _albumNote,
                busy: true,
              ),
            _Phase.failed => _Message(
                icon: Icons.cloud_off,
                text: _error ?? '平安暫時沒辦法連線,請稍後再試',
              ),
            _Phase.live || _Phase.ended => _buildActivity(context),
          },
        ),
      ),
    );
  }

  Widget _buildActivity(BuildContext context) {
    final ended = _phase == _Phase.ended;
    final endingSoon = DrawActivity.isEndingSoon(_elapsed.elapsed);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!ended)
            Row(
              children: [
                Icon(_statusIcon, size: 30, color: kAccentGreen),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _statusText,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  DrawActivity.timeLeftLabel(_elapsed.elapsed),
                  style: endingSoon
                      ? const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: kCautionInk)
                      : TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.outline),
                ),
              ],
            ),
          const SizedBox(height: 12),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final subtitleHeight = math.max(
                  96.0, box.maxHeight * (_picture == null ? 0.5 : 0.3));
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _pictureWithPingan()),
                  if (!ended) ...[
                    const SizedBox(height: 12),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      curve: Curves.easeInOut,
                      height: subtitleHeight,
                      child: _subtitleBox(context),
                    ),
                  ],
                ],
              );
            }),
          ),
          const SizedBox(height: 12),
          if (ended) ..._endButtons() else ..._familyButtons(),
        ],
      ),
    );
  }

  Widget _pictureWithPingan() => LayoutBuilder(builder: (context, box) {
        final figureHeight = PinganFigure.heightIn(box.biggest);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: _PictureArea(
                picture: _picture,
                title: _pictureTitle,
                plan: _plan,
                note: _albumNote,
                drawing: _drawing,
                rightInset: PinganFigure.widthOf(figureHeight),
              ),
            ),
            Positioned(
              right: 0,
              bottom: -8,
              child: PinganFigure(pose: _pose, height: figureHeight),
            ),
          ],
        );
      });

  Widget _subtitleBox(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: panelDecoration(radius: 14),
        child: SingleChildScrollView(
          reverse: true,
          child: Text(
            _subtitle.isEmpty ? '平安說的話會出現在這裡' : _subtitle,
            style: TextStyle(
              fontSize: 24,
              height: 1.35,
              color: _subtitle.isEmpty
                  ? Theme.of(context).colorScheme.outline
                  : null,
            ),
          ),
        ),
      );

  List<Widget> _familyButtons() {
    final enabled = !_drawing;
    Widget button(FamilyButton button, {bool tonal = false}) {
      final child = Text(button.label,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800));
      final onPressed = enabled ? () => _press(button) : null;
      return tonal
          ? FilledButton.tonal(
              onPressed: onPressed, style: kBigButtonStyle, child: child)
          : FilledButton(
              onPressed: onPressed, style: kBigButtonStyle, child: child);
    }

    return [
      Row(
        children: [
          Expanded(child: button(FamilyButton.summarize)),
          const SizedBox(width: 12),
          Expanded(child: button(FamilyButton.draw)),
        ],
      ),
      const SizedBox(height: 12),
      button(FamilyButton.finish, tonal: true),
    ];
  }

  List<Widget> _endButtons() => [
        if (_picture != null) ...[
          AlbumFileStatus(
              label: '平安畫的圖', fileName: _albumFile, skipped: _albumSkipped),
          const SizedBox(height: 12),
        ],
        FilledButton.tonal(
          onPressed: () => Navigator.pop(context),
          style: kBigButtonStyle,
          child: const Text('完成',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        ),
      ];
}

class _PictureArea extends StatelessWidget {
  const _PictureArea({
    required this.picture,
    required this.title,
    required this.plan,
    required this.note,
    required this.drawing,
    required this.rightInset,
  });

  final DrawnImage? picture;
  final String title;

  final String? note;

  final String plan;
  final bool drawing;

  final double rightInset;

  @override
  Widget build(BuildContext context) {
    final image = picture;
    return Container(
      decoration: panelDecoration(radius: 16),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (image == null && plan.isEmpty)
            Padding(
              padding: EdgeInsets.only(right: rightInset),
              child: _Message(icon: Icons.palette, text: '說說看,要畫什麼?', note: note),
            )
          else if (image == null)
            Padding(
              padding: EdgeInsets.fromLTRB(18, 18, 18 + rightInset, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('目前要畫的內容',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: kAccentGreen)),
                  const SizedBox(height: 10),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Text(plan,
                          style: const TextStyle(fontSize: 22, height: 1.4)),
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              children: [
                Expanded(
                  child: Image.memory(image.bytes,
                      fit: BoxFit.contain, gaplessPlayback: true),
                ),
                if (title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 24, fontWeight: FontWeight.w800)),
                  ),
              ],
            ),
          if (drawing)
            Container(
              color: kPageBackground.withValues(alpha: 0.9),
              child: const _Message(
                  icon: Icons.brush, text: '平安正在畫,大家等一下喔', busy: true),
            ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(
      {this.icon, this.pose, required this.text, this.note, this.busy = false});

  final IconData? icon;
  final PinganPose? pose;
  final String text;

  final String? note;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final pose = this.pose;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pose != null)
              PinganFigure(pose: pose, height: 150)
            else
              Icon(icon, size: 64, color: kAccentGreen),
            const SizedBox(height: 16),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            if (note case final note?) ...[
              const SizedBox(height: 10),
              Text(note,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, color: kInkSoft)),
            ],
            if (busy) ...[
              const SizedBox(height: 20),
              const CircularProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }
}
