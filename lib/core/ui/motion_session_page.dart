import 'dart:async';
import 'dart:math' as math;

import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/material.dart';

import '../history/activity_details.dart';
import '../history/activity_record.dart';
import '../media/motion_session_controller.dart';
import '../motion/motion.dart';
import '../motion/motion_feedback.dart';
import 'adaptive_layout.dart';
import 'app_theme.dart';
import 'fit_page.dart';
import 'motion_safety.dart';
import 'permission_guide.dart';
import 'phrase_text.dart';
import 'pose_skeleton.dart';
import 'result_pieces.dart';

class MotionCompletionAction {
  const MotionCompletionAction({
    required this.label,
    required this.onPressed,
    this.secondary = false,
  });
  final String label;
  final VoidCallback onPressed;

  final bool secondary;
}

class MotionSessionPage extends StatefulWidget {
  const MotionSessionPage({
    super.key,
    required this.timeline,
    required this.title,
    required this.introduction,
    this.isWarmup = false,
    required this.completionActions,
    this.showSkeleton = true,
    this.activityType,
    this.debugController,
    this.debugPreview,
  });

  final SongTimeline timeline;
  final String title;
  final String introduction;
  final bool isWarmup;
  final List<MotionCompletionAction> completionActions;
  final bool showSkeleton;

  final ActivityType? activityType;

  @visibleForTesting
  final MotionSessionController? debugController;

  @visibleForTesting
  final Widget? debugPreview;

  @override
  State<MotionSessionPage> createState() => _MotionSessionPageState();
}

class _MotionSessionPageState extends State<MotionSessionPage>
    with WidgetsBindingObserver {
  late MotionSessionController _session;

  @override
  void initState() {
    super.initState();
    _session = (widget.debugController ?? _newSession())..addListener(_refresh);
    WidgetsBinding.instance.addObserver(this);
  }

  MotionSessionController _newSession() => MotionSessionController(
    timeline: widget.timeline,
    activityType: widget.activityType,
    activityDetails: {ActivityDetails.title: widget.title},
  );

  void _retryAfterCameraDenied() {
    if (widget.debugController != null || !_session.cameraDenied) return;
    _session
      ..removeListener(_refresh)
      ..dispose();
    setState(() => _session = _newSession()..addListener(_refresh));
    unawaited(_session.start());
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _session.setBackground(state != AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_refresh);
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final phase = _session.phase;
    final showTitle =
        phase != MotionSessionPhase.introduction &&
        phase != MotionSessionPhase.completed;
    return Scaffold(
      appBar: AppBar(
        title: showTitle ? Text(widget.title) : null,
      ),
      body: SafeArea(
        child: switch (phase) {
          MotionSessionPhase.introduction => _introduction(),
          MotionSessionPhase.preparing => _waiting('準備中…'),
          MotionSessionPhase.closing => _waiting('完成了，整理結果中…'),
          MotionSessionPhase.completed => _completed(),
          MotionSessionPhase.error when _session.cameraDenied => CameraPermissionGuide(
            onRetry: _retryAfterCameraDenied,
            onExit: () => Navigator.pop(context),
            exitLabel: '返回',
            exitIcon: Icons.arrow_back,
          ),
          MotionSessionPhase.error => _error(),
          _ => _camera(),
        },
      ),
    );
  }

  Widget _introduction() {
    final scale = ScreenLayout.of(context).scale;
    return HeroLayout(
      gap: 28,
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      header: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PhraseText(
            widget.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: kInk,
              fontSize: 40,
              fontWeight: FontWeight.w900,
            ),
          ),
          FitGap(16 * scale),
          PhraseText(
            widget.introduction,
            textAlign: TextAlign.center,
            style: const TextStyle(color: kInkSoft, fontSize: 24, height: 1.4),
          ),
          FitGap(24 * scale),
          MotionSafetyCard(isWarmup: widget.isWarmup),
        ],
      ),
      actions: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: _session.start,
            style: kBigButtonStyle.copyWith(
              minimumSize: WidgetStatePropertyAll(Size.fromHeight(84 * scale)),
            ),
            icon: Icon(Icons.play_arrow, size: 36 * scale),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '開始',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _waiting(String message) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: kAccentGreen),
          const SizedBox(height: 20),
          PhraseText(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: kInk,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _error() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.info_outline, color: kInkMuted, size: 56),
          const SizedBox(height: 16),
          PhraseText(
            _session.errorMessage ?? '無法開始',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: kInk,
              fontSize: 28,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: kBigButtonStyle,
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('返回', style: TextStyle(fontSize: 26)),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _camera() {
    final scale = ScreenLayout.of(context).scale;
    final preview = ClipRRect(
      borderRadius: BorderRadius.circular(18 * scale),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          return Stack(
            fit: StackFit.expand,
            children: [
              widget.debugPreview ?? const FaceMeshPreview(),
              if (widget.showSkeleton)
                PoseSkeleton(frame: _session.frame, people: _session.people),
              ..._personLabels(size, scale),
            ],
          );
        },
      ),
    );
    final controls = _controls(scale);
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth > box.maxHeight) {
          return Padding(
            padding: EdgeInsets.all(16 * scale),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: preview),
                SizedBox(width: 16 * scale),
                SizedBox(
                  width: math.min(box.maxWidth * 0.4, 560.0 * scale),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: SingleChildScrollView(child: _instruction()),
                      ),
                      SizedBox(height: 16 * scale),
                      controls,
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16 * scale, 4, 16 * scale, 12 * scale),
              child: ContentWidth(maxWidth: 840, child: _instruction()),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16 * scale),
                child: preview,
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16 * scale, 12 * scale, 16 * scale, 16 * scale),
              child: ContentWidth(child: controls),
            ),
          ],
        );
      },
    );
  }

  Widget _controls(double scale) {
    if (_session.paused) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _session.resume,
          style: kBigButtonStyle.copyWith(
            minimumSize: WidgetStatePropertyAll(Size.fromHeight(72 * scale)),
          ),
          icon: Icon(Icons.play_arrow, size: 32 * scale),
          label: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '繼續',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      width: double.infinity,
      child: FilledButton.tonalIcon(
        onPressed: _session.pause,
        style: kBigButtonStyle.copyWith(
          minimumSize: WidgetStatePropertyAll(Size.fromHeight(56 * scale)),
        ),
        icon: Icon(Icons.pause, size: 28 * scale),
        label: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '暫停',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  Widget _card(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
    decoration: panelDecoration(radius: 20),
    child: child,
  );

  Widget _instruction() {
    if (_session.phase == MotionSessionPhase.calibrating) {
      final person = _session.people.values
          .where((person) => person.isVisible)
          .firstOrNull;
      return _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PhraseText(
              '請坐好，肩膀和雙手放進畫面',
              minScale: 0.5,
              style: TextStyle(
                color: kInk,
                fontSize: 32,
                fontWeight: FontWeight.w900,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 12),
            if (person == null) ...[
              _progressBar(0),
              const SizedBox(height: 8),
              const PhraseText(
                '看不到肩膀，請坐遠一點',
                style: TextStyle(
                  color: kInk,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ] else ...[
              _progressBar(
                person.baselineCollector.progress.clamp(0.0, 1.0).toDouble(),
              ),
              const SizedBox(height: 6),
              PhraseText(
                person.baselineCollector.issue?.message ?? '坐好了',
                style: const TextStyle(
                  color: kInk,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
            ],
            const SizedBox(height: 2),
            _caution(MotionSafety.chair),
          ],
        ),
      );
    }
    final cue = _session.cue;
    final progress = _progressLabel();
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (progress != null) progress,
          PhraseText(
            widget.timeline.instructionAt(_session.songSeconds) ??
                '輕鬆坐好，跟著音樂',
            minScale: 0.5,
            style: const TextStyle(
              color: kInk,
              fontSize: 38,
              fontWeight: FontWeight.w900,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          if (_session.paused)
            const PhraseText(
              '休息一下，準備好再按繼續',
              style: TextStyle(
                color: kInkSoft,
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
            )
          else
            PhraseText(
              _feedback(cue?.move),
              style: const TextStyle(
                color: kBrandGreen,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
        ],
      ),
    );
  }

  Widget? _progressLabel() {
    final cues = widget.timeline.cues;
    if (cues.isEmpty) return null;
    final seconds = _session.songSeconds;
    final started = cues.where((cue) => cue.start <= seconds).length;
    if (started == 0) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: '第 '),
              TextSpan(
                text: '$started',
                style: const TextStyle(
                  color: kAccentGreen,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                ),
              ),
              TextSpan(text: ' / ${cues.length} 個動作'),
            ],
          ),
          style: const TextStyle(
            color: kInkSoft,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _progressBar(double value) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: LinearProgressIndicator(
      value: value,
      minHeight: 12,
      backgroundColor: kBorder,
      valueColor: const AlwaysStoppedAnimation(kAccentGreen),
    ),
  );

  Widget _caution(String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.only(top: 2),
        child: Icon(Icons.warning_amber_rounded, color: kCautionInk, size: 24),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: PhraseText(
          text,
          style: const TextStyle(
            color: kCautionInk,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );

  String _feedback(BodyMove? move) => motionFeedbackMessage(
    hasCue: move != null,
    people: [
      for (final person in _session.people.values)
        if (person.isVisible && person.baseline != null)
          MotionFeedbackObservation(
            result: person.result?.moves[move],
            shouldersVisible:
                person.pose != null &&
                person.pose!.isReliable(BodyLandmark.leftShoulder) &&
                person.pose!.isReliable(BodyLandmark.rightShoulder),
          ),
    ],
  );

  List<Widget> _personLabels(Size size, double scale) {
    final frame = _session.frame;
    if (frame == null || _session.paused) return [];
    return [
      for (final person in _session.people.values)
        if (person.isVisible && person.pose != null)
          _personLabel(person, size, scale),
    ];
  }

  Widget _personLabel(TrackedPerson person, Size size, double scale) {
    final head = poseHeadRect(_session.frame!, person.pose!, size);
    if (head == null) return const SizedBox.shrink();
    final label = Size(math.min(170.0 * scale, size.width), 46 * scale);
    final place = placePersonLabel(
      head: head,
      label: label,
      view: size,
      preferLeft: head.center.dx < size.width / 2,
    );
    final count = _session.displayedAchieved;
    final pulse = _session.achievementPulse;
    return Positioned(
      left: place.left,
      top: place.top,
      width: place.width,
      height: place.height,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: personColor(person.id),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: kInk.withValues(alpha: 0.3), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 10,
            ),
          ],
        ),
        child: person.baseline == null
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '坐好 ${(person.baselineCollector.progress * 3).floor()} / 3 秒',
                  style: const TextStyle(
                    color: kInk,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (pulse > 0)
                    TweenAnimationBuilder<double>(
                      key: ValueKey(pulse),
                      tween: Tween(begin: 0.0, end: 1.0),
                      duration: const Duration(milliseconds: 550),
                      curve: Curves.elasticOut,
                      builder: (_, value, child) =>
                          Transform.scale(scale: value, child: child),
                      child: Icon(
                        Icons.check_circle,
                        color: kInk,
                        size: 26 * scale,
                      ),
                    ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '做到 $count 個',
                        style: const TextStyle(
                          color: kInk,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _completed() {
    final primary = [
      for (final action in widget.completionActions)
        if (!action.secondary) action,
    ];
    final secondary = [
      for (final action in widget.completionActions)
        if (action.secondary) action,
    ];
    final scale = ScreenLayout.of(context).scale;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(28 * scale, 8, 28 * scale, 24 * scale),
        child: ContentWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.celebration, color: kAccentGreen, size: 72 * scale),
              const SizedBox(height: 16),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '做得真好！',
                  style: TextStyle(
                    color: kInk,
                    fontSize: 44,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Center(
                  child: ScoreHeadline(
                    prefix: '你做到 ',
                    value: _session.achieved,
                    suffix: ' 個動作',
                  ),
                ),
              ),
              const SizedBox(height: 28),
              for (final action in primary) ...[
                FilledButton(
                  onPressed: action.onPressed,
                  style: kBigButtonStyle.copyWith(
                    minimumSize: WidgetStatePropertyAll(
                      Size.fromHeight(72 * scale),
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      action.label,
                      style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              for (final action in secondary)
                TextButton(
                  onPressed: action.onPressed,
                  style: TextButton.styleFrom(
                    minimumSize: Size.fromHeight(64 * scale),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      action.label,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
