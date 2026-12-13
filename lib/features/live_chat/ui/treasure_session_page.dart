import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../../core/history/activity_details.dart';
import '../../../core/history/activity_record.dart';
import '../../../core/debug_log.dart';
import '../../../core/live/live_session.dart';
import '../../../core/media/temporary_images.dart';
import '../../../core/ui/app_theme.dart';
import '../data/photo_service.dart';
import '../domain/pingan_pose.dart';
import '../domain/treasure_activity.dart';
import 'live_activity_controller.dart';
import 'live_activity_widgets.dart';
import 'pingan_figure.dart';

class TreasureSessionPage extends StatefulWidget {
  const TreasureSessionPage({
    super.key,
    required this.elderName,
    required this.familyNames,
    required this.treasures,
  });

  final String elderName;
  final List<String> familyNames;
  final List<TreasureChoice> treasures;

  @override
  State<TreasureSessionPage> createState() => _TreasureSessionPageState();
}

class _TreasureSessionPageState extends State<TreasureSessionPage> {
  static const _shotPreviewDuration = Duration(seconds: 4);

  late final LiveActivityController _live;

  List<CameraDescription> _cameras = const [];
  CameraController? _camera;
  String? _cameraProblem;
  bool _shooting = false;

  Uint8List? _lastShot;
  Timer? _shotTimer;

  Uint8List? _lastSent;

  final _found = <int>{};

  final _foundShots = <int, Uint8List>{};

  final _photoService = PhotoService();

  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _live = LiveActivityController(
      activity: TreasureActivity.id,
      elderName: widget.elderName,
      familyNames: widget.familyNames,
      extra: {'treasures': [for (final treasure in widget.treasures) treasure.toJson()]},
      startMessage: TreasureActivity.start,
      wrapUpMessage: TreasureActivity.wrapUp,
      wrapUpAt: TreasureActivity.wrapUpAt,
      giveUpAt: TreasureActivity.giveUpAt,
      finishTimeout: TreasureActivity.finishTimeout,
      prompts: [
        TimedPrompt(
          at: TreasureActivity.twoMinutesLeftAt,
          text: () => TreasureActivity.twoMinutesLeft,
        ),
      ],
      quietAfter: TreasureActivity.quietAfter,
      quietMessage: TreasureActivity.quiet,
      onToolCall: _onToolCall,
      logTag: 'TREASURE',
      activityType: ActivityType.aiTreasure,
      describeActivity: () => (
            done: _found.length,
            total: widget.treasures.length,
            details: {
              ActivityDetails.found: [
                for (final (i, treasure) in widget.treasures.indexed)
                  if (_found.contains(i + 1)) treasure.name,
              ],
            },
          ),
    )..addListener(_rebuild);
    _live.start();
    _openCamera();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _shotTimer?.cancel();
    _camera?.dispose();
    _live
      ..removeListener(_rebuild)
      ..dispose();
    super.dispose();
  }

  Future<void> _openCamera({CameraLensDirection? lens}) async {
    try {
      if (_cameras.isEmpty) _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() => _cameraProblem = '找不到相機');
        return;
      }
      final want = lens ?? CameraLensDirection.back;
      final description = _cameras.firstWhere(
          (description) => description.lensDirection == want,
          orElse: () => _cameras.first);
      final previous = _camera;
      setState(() => _camera = null);
      await previous?.dispose();
      final controller = CameraController(
        description,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _camera = controller;
        _cameraProblem = null;
      });
    } on CameraException catch (e) {
      debugLog('TREASURE', '相機打不開:${e.code} ${e.description}');
      if (mounted) {
        setState(() => _cameraProblem = e.code == 'CameraAccessDenied'
            ? '需要相機權限,才能給平安看寶物'
            : '相機打不開');
      }
    }
  }

  void _switchCamera() {
    final current = _camera?.description.lensDirection;
    _openCamera(
        lens: current == CameraLensDirection.front
            ? CameraLensDirection.back
            : CameraLensDirection.front);
  }

  Future<void> _showPingan() async {
    final camera = _camera;
    if (camera == null || _shooting || _live.phase != LivePhase.live) return;
    setState(() => _shooting = true);
    try {
      final shot = await camera.takePicture();
      final jpeg = await readAndDeleteTemporaryImage(shot);
      debugLog('TREASURE', '給平安看:${jpeg.length} bytes');
      _live.sendImage(jpeg);
      _lastSent = jpeg;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      _live.sendText(TreasureButton.show.message);
      _shotTimer?.cancel();
      setState(() => _lastShot = jpeg);
      _shotTimer = Timer(_shotPreviewDuration, () {
        if (mounted) setState(() => _lastShot = null);
      });
    } on CameraException catch (e) {
      debugLog('TREASURE', '拍照失敗:${e.code} ${e.description}');
    } finally {
      if (mounted) setState(() => _shooting = false);
    }
  }

  Future<void> _onToolCall(LiveFunctionCall call) async {
    if (call.name != 'mark_found') {
      _live.sendToolResponse(call, {'result': 'ok'});
      return;
    }
    final number = (call.args['number'] as num?)?.toInt() ?? 0;
    final shot = _lastSent;
    debugLog('TREASURE', '平安說找到第 $number 個寶物:${call.text('seen')}');
    if (number < 1 || number > widget.treasures.length || shot == null) {
      _live.sendToolResponse(call, {'result': TreasureActivity.lookAgain});
      return;
    }
    _live.busy = true;
    setState(() => _checking = true);
    var confirmed = true;
    try {
      final check = await _photoService.checkTreasure(
          shot, widget.treasures[number - 1].name);
      confirmed = check.match;
      debugLog('TREASURE',
          '再確認一次:${check.match ? '是' : '不是'}「${check.seen}」');
    } catch (e) {
      debugLog('TREASURE', '再確認失敗,相信平安:$e');
    }
    if (mounted) {
      setState(() {
        _checking = false;
        if (confirmed) {
          _found.add(number);
          _foundShots[number] = shot;
        }
      });
    }
    _live.sendToolResponse(
        call, {'result': confirmed ? 'ok' : TreasureActivity.lookAgain});
    _live.busy = false;
  }

  void _press(TreasureButton button) {
    if (button == TreasureButton.show) {
      _showPingan();
      return;
    }
    _live.press(button.message, finish: button == TreasureButton.finish);
  }

  String get _statusText {
    if (_checking) return '平安在確認…';
    if (_shooting) return '拍照中…';
    if (_live.speaking) return '平安在說話';
    if (_live.waitingForInput) return '平安在等大家說完';
    return '平安在聽';
  }

  IconData get _statusIcon {
    if (_shooting) return Icons.photo_camera;
    if (_live.speaking) return Icons.record_voice_over;
    return Icons.hearing;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _live.phase != LivePhase.live,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirmLeave(context, TreasureActivity.title)) {
          await _live.finish();
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text(TreasureActivity.title)),
        body: SafeArea(
          child: switch (_live.phase) {
            LivePhase.connecting => const ActivityMessage(
                pose: PinganPose.wave,
                text: '正在請平安過來…',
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
              wrapUpAt: TreasureActivity.wrapUpAt,
            ),
          if (!ended) ...[
            const SizedBox(height: 10),
            _progress(),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final subtitleHeight = math.max(96.0, box.maxHeight * 0.28);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: ended ? _endSummary() : _cameraWithPingan()),
                  if (!ended) ...[
                    const SizedBox(height: 10),
                    AnimatedOpacity(
                      opacity: _live.speaking ? 0 : 1,
                      duration: const Duration(milliseconds: 300),
                      child: const ListeningHint(lines: [
                        '找到了，就按「拍照」',
                        '要提示，就叫一聲「平安」',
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
          if (ended)
            BigButton(
                label: '完成', tonal: true, onPressed: () => Navigator.pop(context))
          else ..._familyButtons(),
        ],
      ),
    );
  }

  Widget _progress() => Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          for (final (i, treasure) in widget.treasures.indexed)
            Chip(
              avatar: Icon(
                _found.contains(i + 1)
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                color: _found.contains(i + 1) ? kAccentGreen : null,
              ),
              label: Text('${i + 1}. ${treasure.name}',
                  style: const TextStyle(fontSize: 20)),
            ),
        ],
      );

  Widget _cameraWithPingan() => LayoutBuilder(builder: (context, box) {
        final figureHeight = PinganFigure.heightIn(box.biggest);
        final camera = _camera;
        final shot = _lastShot;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Container(
                decoration: panelDecoration(radius: 16),
                clipBehavior: Clip.antiAlias,
                child: camera != null && camera.value.isInitialized
                    ? FittedBox(
                        fit: BoxFit.contain,
                        clipBehavior: Clip.hardEdge,
                        child: SizedBox(
                          width: camera.value.previewSize?.height ?? 480,
                          height: camera.value.previewSize?.width ?? 640,
                          child: CameraPreview(camera),
                        ),
                      )
                    : ActivityMessage(
                        icon: Icons.videocam_off,
                        text: _cameraProblem ?? '正在打開相機…',
                        busy: _cameraProblem == null),
              ),
            ),
            if (shot != null)
              Positioned(
                left: 10,
                top: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: kSuccessGreen,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle, size: 22, color: Colors.white),
                      SizedBox(width: 6),
                      Text('平安看到這一張了',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.white)),
                    ],
                  ),
                ),
              ),
            if (_cameras.length > 1)
              Positioned(
                right: 10,
                top: 10,
                child: IconButton.filledTonal(
                  onPressed: _shooting ? null : _switchCamera,
                  iconSize: 32,
                  tooltip: '換鏡頭',
                  icon: const Icon(Icons.cameraswitch),
                ),
              ),
            if (shot != null)
              Positioned(
                left: 10,
                bottom: 10,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(shot,
                      width: box.maxWidth * 0.3, fit: BoxFit.cover),
                ),
              ),
            Positioned(
              right: 0,
              bottom: -8,
              child: PinganFigure(pose: _live.pose(), height: figureHeight),
            ),
          ],
        );
      });

  Widget _endSummary() {
    final count = _found.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: _Bubble(
                  lines: count == 0
                      ? const ['謝謝大家', '今天一起尋寶！']
                      : ['今天找到 $count 個寶物，', '謝謝大家一起尋寶！']),
            ),
            const SizedBox(width: 8),
            const PinganFigure(pose: PinganPose.wave, height: 130),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, treasure) in widget.treasures.indexed) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(
                  child: _TreasureCard(
                    number: i + 1,
                    name: treasure.name,
                    found: _found.contains(i + 1),
                    shot: _foundShots[i + 1],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _familyButtons() {
    final live = _live.phase == LivePhase.live;
    return [
      FilledButton.icon(
        onPressed: live && _camera != null && !_shooting
            ? () => _press(TreasureButton.show)
            : null,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(88),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          elevation: 4,
        ),
        icon: const Icon(Icons.photo_camera, size: 44),
        label: const Text('拍照',
            style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900)),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: BigButton(
                label: TreasureButton.next.label,
                tonal: true,
                onPressed: live ? () => _press(TreasureButton.next) : null),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: BigButton(
                label: TreasureButton.finish.label,
                tonal: true,
                onPressed: live ? () => _press(TreasureButton.finish) : null),
          ),
        ],
      ),
    ];
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFE9C2),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final line in lines)
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(line,
                    maxLines: 1,
                    style: const TextStyle(
                        color: kInk,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.35)),
              ),
          ],
        ),
      );
}

class _TreasureCard extends StatelessWidget {
  const _TreasureCard({
    required this.number,
    required this.name,
    required this.found,
    required this.shot,
  });

  final int number;
  final String name;
  final bool found;
  final Uint8List? shot;

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outline;
    final shot = this.shot;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: found ? kAccentGreen : kBorder, width: found ? 3 : 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: found && shot != null
                  ? Image.memory(shot, fit: BoxFit.cover)
                  : Container(
                      color: kSurfaceMuted,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(found ? Icons.check_circle : Icons.search,
                              size: 52,
                              color: found ? kAccentGreen : outline),
                          if (!found) ...[
                            const SizedBox(height: 8),
                            Text('下次再找',
                                style: TextStyle(fontSize: 18, color: outline)),
                          ],
                        ],
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(found ? Icons.check_circle : Icons.radio_button_unchecked,
                    size: 26, color: found ? kAccentGreen : outline),
                const SizedBox(width: 6),
                Text('$number. $name',
                    maxLines: 1,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
