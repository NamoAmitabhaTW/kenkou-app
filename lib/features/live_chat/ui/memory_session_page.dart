import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../core/history/activity_details.dart';
import '../../../core/history/activity_record.dart';
import '../../../core/debug_log.dart';
import '../../../core/live/live_cost.dart';
import '../../../core/live/live_session.dart';
import '../../../core/media/album_queue.dart';
import '../../../core/ui/album_notice.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/result_pieces.dart';
import '../data/draw_service.dart';
import '../domain/memory_activity.dart';
import '../domain/pingan_pose.dart';
import 'live_activity_controller.dart';
import 'live_activity_widgets.dart';
import 'memory_card.dart';
import 'pingan_figure.dart';

class MemorySessionPage extends StatefulWidget {
  const MemorySessionPage({
    super.key,
    required this.elderName,
    required this.familyNames,
    required this.photo,
    required this.plan,
  });

  final String elderName;
  final List<String> familyNames;
  final Uint8List photo;
  final MemoryPlan plan;

  @override
  State<MemorySessionPage> createState() => _MemorySessionPageState();
}

class _MemorySessionPageState extends State<MemorySessionPage> {
  final _drawService = DrawService();
  final _album = AlbumQueue.shared;
  late final LiveActivityController _live;

  bool _asked = false;
  bool _answeredAfterAsk = false;

  Uint8List? _card;

  AlbumFailure? _albumSkipped;

  String? _albumFile;

  Future<void> _albumWrites = Future.value();

  bool _leaving = false;

  MemoryCardText? _cardText;
  Uint8List? _illustration;

  String _suggestedTitle = '';
  bool _titleSettled = false;

  bool _showPhoto = false;

  @override
  void initState() {
    super.initState();
    _live = LiveActivityController(
      activity: MemoryActivity.id,
      elderName: widget.elderName,
      familyNames: widget.familyNames,
      extra: {'photo': widget.plan.toJson()},
      startMessage: MemoryActivity.start,
      wrapUpMessage: MemoryActivity.wrapUp,
      wrapUpAt: MemoryActivity.wrapUpAt,
      giveUpAt: MemoryActivity.giveUpAt,
      finishTimeout: MemoryActivity.finishTimeout,
      prompts: [
        TimedPrompt(
          at: MemoryActivity.makeCardAt,
          until: MemoryActivity.twoMinutesLeftAt,
          when: () => _card == null,
          text: () => MemoryActivity.canMakeCard,
        ),
        TimedPrompt(
          at: MemoryActivity.twoMinutesLeftAt,
          text: () => _card == null
              ? MemoryActivity.twoMinutesLeftNoCard
              : MemoryActivity.twoMinutesLeft,
        ),
      ],
      quietAfter: MemoryActivity.quietAfter,
      quietMessage: MemoryActivity.quiet,
      onToolCall: _onToolCall,
      activityType: ActivityType.aiMemory,
      describeActivity: () => (
            done: _card == null ? 0 : 1,
            total: 1,
            details: {
              if (_suggestedTitle.isNotEmpty) ActivityDetails.title: _suggestedTitle,
            },
          ),
      onTurnText: (subtitle) {
        if (subtitle.contains(MemoryActivity.askPhrase)) {
          _asked = true;
          _answeredAfterAsk = false;
          debugLog('MEMORY', '平安問了要不要做好時光卡片');
        }
      },
      onVoiceStart: () {
        if (_asked) _answeredAfterAsk = true;
      },
      logTag: 'MEMORY',
    )..addListener(_rebuild);
    _prepare();
  }

  Future<void> _prepare() async {
    final skipped = await _album.canProduce();
    if (!mounted) return;
    _albumSkipped = skipped;
    if (skipped != null) {
      await AlbumSkipNotice.showIfNeeded(context, skipped);
      if (!mounted) return;
    }
    await _live.start();
  }

  void _rebuild() {
    final text = _cardText;
    if (_live.phase == LivePhase.ended &&
        !_titleSettled &&
        !_leaving &&
        text != null) {
      _titleSettled = true;
      _albumWrites = _albumWrites.then((_) async {
        if (!text.hasTitle) {
          await _renderCard(text.withTitle(
              _suggestedTitle.isEmpty ? MemoryActivity.title : _suggestedTitle));
        }
        await _holdCard();
      });
    }
    if (mounted) setState(() {});
  }

  Future<void> _holdCard() async {
    final card = _card;
    final recordId = _live.recordId;
    if (card == null || recordId == null || _albumSkipped != null) return;
    try {
      _albumFile = await _album.addBytes(card,
          recordId: recordId, extension: 'png', kind: AlbumKind.card, hold: true);
      if (mounted) setState(() {});
    } catch (e) {
      debugLog('MEMORY', '卡片放不進待存區:$e');
    }
  }

  @override
  void dispose() {
    unawaited(_albumWrites.whenComplete(() {
      if (_albumFile case final name?) _album.release(name);
    }));
    _live
      ..removeListener(_rebuild)
      ..dispose();
    super.dispose();
  }

  Future<void> _onToolCall(LiveFunctionCall call) async {
    if (call.name == 'set_card_title') {
      final text = _cardText;
      if (text != null && call.text('title').isNotEmpty) {
        debugLog('MEMORY', '卡片的標題:${call.text('title')}');
        await _renderCard(text.withTitle(call.text('title')));
      }
      _live.sendToolResponse(call, {'result': 'ok'});
      return;
    }
    if (call.name != 'make_memory_card') {
      _live.sendToolResponse(call, {'result': 'ok'});
      return;
    }
    if (_card != null) {
      _live.sendToolResponse(call, {'result': MemoryActivity.alreadyMade});
      return;
    }
    if (!(_asked && _answeredAfterAsk)) {
      debugLog('MEMORY', '還沒確認就要做卡片,先擋下來');
      _live.sendToolResponse(call, {'result': MemoryActivity.notConfirmed});
      return;
    }
    _asked = false;
    _live.busy = true;
    final text = MemoryCardText.fromTool('', call.text('story'));
    _suggestedTitle = MemoryCardText.clipTitle(call.text('title'));
    debugLog('MEMORY',
        '卡片做好了,等大家取名字(平安建議:$_suggestedTitle,故事 ${text.story.runes.length} 字)');
    Uint8List? illustration;
    try {
      illustration = (await _drawService.memory(call.text('scene'))).bytes;
      _live.addCost(LiveCost.image, '卡片的插畫 1 張');
    } on FirebaseFunctionsException catch (e) {
      debugLog('MEMORY', '插畫畫不出來:${e.code} ${e.message}');
    } catch (e) {
      debugLog('MEMORY', '插畫畫不出來:$e');
    }
    _illustration = illustration;
    await _renderCard(text);
    _live.sendToolResponse(call, {
      'result': illustration != null
          ? MemoryActivity.made
          : MemoryActivity.madeWithoutPicture,
    });
    _live.busy = false;
  }

  Future<void> _renderCard(MemoryCardText text) async {
    final png = await MemoryCard.render(
      text: text,
      at: DateTime.now(),
      names: [widget.elderName, ...widget.familyNames],
      illustration: _illustration,
    );
    _card = png;
    _cardText = text;
    if (!mounted) return;
    setState(() => _showPhoto = false);
  }

  Future<void> _editCard() async {
    final current = _cardText;
    if (current == null) return;
    final edited = await showDialog<MemoryCardText>(
      context: context,
      builder: (_) => _EditCardDialog(text: current),
    );
    if (edited == null) return;
    final done = _albumWrites.then((_) async {
      await _renderCard(edited);
      final name = _albumFile;
      final card = _card;
      if (name != null && card != null) await _album.replaceHeld(name, card);
    });
    _albumWrites = done;
    await done;
  }

  void _press(MemoryButton button) =>
      _live.press(button.message, finish: button == MemoryButton.finish);

  String? get _albumNote =>
      _albumSkipped == null ? '完成活動，好時光卡片才會存到相簿' : null;

  String get _statusText {
    if (_live.busy) return '平安正在做好時光卡片…';
    if (_live.speaking) return '平安在說話';
    if (_live.waitingForInput) return '平安在等大家說完';
    return '平安在聽';
  }

  IconData get _statusIcon {
    if (_live.busy) return Icons.brush;
    if (_live.speaking) return Icons.record_voice_over;
    return Icons.hearing;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _live.phase != LivePhase.live,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final note = _albumNote;
        if (await confirmLeave(context, MemoryActivity.title,
            note: note == null ? null : '$note。現在離開，卡片不會留下來。')) {
          _leaving = true;
          await _live.finish();
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text(MemoryActivity.title)),
        body: SafeArea(
          child: switch (_live.phase) {
            LivePhase.connecting => ActivityMessage(
                pose: PinganPose.wave,
                text: '正在請平安過來…',
                note: _albumNote,
                busy: true,
              ),
            LivePhase.failed => ActivityMessage(
                icon: Icons.cloud_off,
                text: _live.error ?? '平安暫時沒辦法連線,請稍後再試',
              ),
            LivePhase.live || LivePhase.ended => _buildActivity(context),
          },
        ),
      ),
    );
  }

  Widget _buildActivity(BuildContext context) {
    final ended = _live.phase == LivePhase.ended;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!ended)
            LiveStatusBar(
              icon: _statusIcon,
              text: _statusText,
              elapsed: _live.elapsed,
              wrapUpAt: MemoryActivity.wrapUpAt,
            ),
          const SizedBox(height: 12),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final subtitleHeight = math.max(96.0, box.maxHeight * 0.3);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _pictureWithPingan()),
                  if (!ended) ...[
                    const SizedBox(height: 10),
                    AnimatedOpacity(
                      opacity: _live.speaking || _live.busy ? 0 : 1,
                      duration: const Duration(milliseconds: 300),
                      child: const ListeningHint(lines: [
                        '平安喜歡聽大家說故事～',
                        '想找它，就叫一聲「平安」',
                      ]),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: subtitleHeight,
                      child: SubtitleBox(text: _live.subtitle),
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
        final card = _card;
        final showCard = card != null && !_showPhoto;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Container(
                decoration: panelDecoration(radius: 16),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Column(
                      children: [
                        Expanded(
                          child: Image.memory(
                            showCard ? card : widget.photo,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                              8, 6, 8 + PinganFigure.widthOf(figureHeight), 8),
                          child: Row(
                            children: [
                              if (card != null) ...[
                                FilledButton.tonal(
                                  onPressed: () =>
                                      setState(() => _showPhoto = !_showPhoto),
                                  child: Text(_showPhoto ? '看卡片' : '看照片',
                                      style: const TextStyle(fontSize: 18)),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                child: Text(
                                  showCard ? '好時光卡片' : '今天的照片',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 22, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (_live.busy)
                      Container(
                        color: kPageBackground.withValues(alpha: 0.9),
                        child: const ActivityMessage(
                            icon: Icons.brush,
                            text: '平安正在做好時光卡片,大家等一下喔',
                            busy: true),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: -8,
              child: PinganFigure(
                  pose: _live.pose(drawing: _live.busy), height: figureHeight),
            ),
          ],
        );
      });

  List<Widget> _familyButtons() {
    final enabled = !_live.busy;
    VoidCallback? on(MemoryButton button) => enabled ? () => _press(button) : null;
    return [
      Row(
        children: [
          Expanded(
            child: BigButton(
                label: MemoryButton.rephrase.label,
                onPressed: on(MemoryButton.rephrase)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: BigButton(
                label: MemoryButton.story.label,
                onPressed: _card == null ? on(MemoryButton.story) : null),
          ),
        ],
      ),
      const SizedBox(height: 12),
      BigButton(
          label: MemoryButton.finish.label,
          tonal: true,
          onPressed: on(MemoryButton.finish)),
    ];
  }

  List<Widget> _endButtons() => [
        if (_card != null) ...[
          AlbumFileStatus(
              label: '卡片', fileName: _albumFile, skipped: _albumSkipped),
          const SizedBox(height: 12),
          BigButton(
            label: '改卡片的字',
            icon: Icons.edit,
            tonal: true,
            onPressed: _editCard,
          ),
          const SizedBox(height: 12),
        ],
        BigButton(
          label: '完成',
          tonal: true,
          onPressed: () => Navigator.pop(context),
        ),
      ];
}

class _EditCardDialog extends StatefulWidget {
  const _EditCardDialog({required this.text});

  final MemoryCardText text;

  @override
  State<_EditCardDialog> createState() => _EditCardDialogState();
}

class _EditCardDialogState extends State<_EditCardDialog> {
  late final _title = TextEditingController(text: widget.text.title);
  late final _story = TextEditingController(text: widget.text.story);
  String? _problem;

  @override
  void dispose() {
    _title.dispose();
    _story.dispose();
    super.dispose();
  }

  void _save() {
    final text =
        MemoryCardText(title: _title.text.trim(), story: _story.text.trim());
    final problem = text.problem;
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('改卡片的字'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _title,
                maxLength: MemoryCardText.titleLimit,
                style: const TextStyle(fontSize: 22),
                decoration: const InputDecoration(
                    labelText: '標題', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _story,
                maxLength: MemoryCardText.storyLimit,
                minLines: 4,
                maxLines: null,
                style: const TextStyle(fontSize: 20),
                decoration: InputDecoration(
                  labelText: '今天的故事',
                  errorText: _problem,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消', style: TextStyle(fontSize: 18)),
          ),
          FilledButton(
            onPressed: _save,
            child: const Text('改好了', style: TextStyle(fontSize: 18)),
          ),
        ],
      );
}
