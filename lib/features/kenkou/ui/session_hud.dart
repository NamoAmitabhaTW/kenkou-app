import 'dart:math' as math;

import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/kit/buttons.dart';
import '../../../core/ui/kit/progress.dart';
import '../domain/demo_images.dart';
import '../domain/exercise_program.dart';
import '../domain/face_geometry.dart';
import '../domain/mouth_shape.dart';
import '../domain/session_runner.dart';
import '../domain/settings.dart';
import '../domain/stage_text.dart';
import 'demo_card.dart';
import '../domain/feedback.dart';
import 'feedback_badge.dart';

class SessionHud extends StatelessWidget {
  const SessionHud({
    super.key,
    required this.session,
    required this.settings,
    required this.step,
    required this.frame,
    required this.classifier,
    required this.lips,
    required this.targetScore,
    required this.voiceReady,
    required this.feedback,
    required this.countdown,
    required this.lastHeard,
    required this.lastHeardDebug,
    required this.onExit,
    required this.onPause,
    required this.onSkip,
    required this.onCountManually,
  });

  final KenkouSession session;
  final KenkouSettings settings;

  final ExerciseStep? step;

  final FaceFrame frame;
  final MouthShapeClassifier classifier;
  final LipsClosedDetector lips;
  final double targetScore;

  final bool voiceReady;

  final FeedbackMessage? feedback;

  final int countdown;

  final String? lastHeard;
  final String lastHeardDebug;

  final VoidCallback onExit;

  final VoidCallback onPause;
  final VoidCallback onSkip;
  final VoidCallback onCountManually;

  static const _showSecondsFrom = Duration(seconds: 5);

  @override
  Widget build(BuildContext context) {
    final step = this.step;
    final feedback = this.feedback;
    final scale = ScreenLayout.of(context).scale;
    final demo = step == null ? null : demoImageOf(session);
    Widget body(DemoImage? inlineDemo) => Column(
          children: [
            if (step != null) _stepCard(step, scale),
            if (step != null && (feedback != null || inlineDemo != null))
              Expanded(child: _feedbackRow(feedback, inlineDemo, scale))
            else
              const Spacer(),
            if (settings.showDebug && step != null) _debugPanel(),
            if (step != null) _actionBar(step, ScreenLayout.of(context)),
          ],
        );
    return Column(
      children: [
        _topBar(scale),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            if (scale == 1) return body(demo);
            if (box.maxWidth > box.maxHeight) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: math.max(
                        math.min(box.maxWidth * 0.45, 640.0),
                        math.min(box.maxWidth * 0.55, 440.0),
                      ),
                      child: body(null),
                    ),
                  ),
                  if (demo != null)
                    Positioned(
                      top: 8,
                      right: 16,
                      child: DemoCard(demo: demo, compact: false),
                    ),
                ],
              );
            }
            return ContentWidth(maxWidth: 760, child: body(demo));
          }),
        ),
      ],
    );
  }

  Widget _feedbackRow(FeedbackMessage? feedback, DemoImage? demo, double scale) {
    final phone = scale == 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: LayoutBuilder(builder: (context, box) {
        final showDemo = demo != null && box.maxHeight >= _minDemoHeight;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: feedback == null
                  ? const SizedBox.shrink()
                  : Align(
                      alignment: demo == null
                          ? Alignment.topCenter
                          : Alignment.topLeft,
                      child: FeedbackBadge(
                        message: feedback,
                        seconds: _holdSeconds(feedback),
                        compact: demo != null && phone,
                      ),
                    ),
            ),
            if (showDemo) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: box.maxHeight),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topRight,
                  child: DemoCard(demo: demo, compact: phone),
                ),
              ),
            ],
          ],
        );
      }),
    );
  }

  static const _minDemoHeight = 90.0;

  Widget _topBar(double scale) {
    final step = this.step;
    return Padding(
      padding: EdgeInsets.fromLTRB(12 * scale, 8 * scale, 12 * scale, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PillButton.close(onPressed: onExit),
          SizedBox(width: 10 * scale),
          Expanded(
            child: step == null ? const SizedBox.shrink() : Center(child: _stageChip(step, scale)),
          ),
        ],
      ),
    );
  }

  Widget _stageChip(ExerciseStep step, double scale) {
    final steps = session.steps;
    final stages = [
      for (final stage in KenkouStage.values)
        if (steps.where((step) => stageOf(step) == stage).length case final stepCount when stepCount > 0)
          (stage: stage, steps: stepCount),
    ];
    final stage = stageOf(step);
    final current = stages.indexWhere((item) => item.stage == stage);
    final inStage = [for (final step in steps) if (stageOf(step) == stage) step];
    final left = steps.length - session.index - 1;
    return Container(
      constraints: BoxConstraints(maxWidth: 520 * scale),
      padding: EdgeInsets.fromLTRB(16 * scale, 8 * scale, 16 * scale, 10 * scale),
      decoration: BoxDecoration(
        color: kCameraCard,
        borderRadius: BorderRadius.circular(20 * scale),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: StageText.title(stage)),
                TextSpan(
                  text: left == 0 ? '　最後一個' : '　還剩 $left 個',
                  style: const TextStyle(
                      color: kInkSoft, fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ]),
              style: const TextStyle(
                  color: kInk, fontSize: 19, fontWeight: FontWeight.w900),
            ),
          ),
          SizedBox(height: 6 * scale),
          SegmentBar(
            weights: [for (final item in stages) item.steps],
            current: current,
            currentFraction: inStage.indexOf(step) / inStage.length,
          ),
        ],
      ),
    );
  }

  Widget _stepCard(ExerciseStep step, double scale) {
    final detail = step.detail;
    final caution = step.caution;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
      decoration: BoxDecoration(
        color: kCameraCard,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(step, scale),
          const SizedBox(height: 6),
          _action(step),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(
              detail,
              style: const TextStyle(
                  color: kInk, fontSize: 22, height: 1.35),
            ),
          ],
          if (_showsHoldBar(step)) ...[
            const SizedBox(height: 12),
            _holdBar(),
          ],
          if (caution != null) ...[
            const SizedBox(height: 12),
            _caution(caution),
          ],
        ],
      ),
    );
  }

  Widget _header(ExerciseStep step, double scale) {
    final round = _round(step);
    final ring = _ring(step, scale);
    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              step.section,
              style: const TextStyle(
                  color: kInkSoft,
                  fontSize: 22,
                  fontWeight: FontWeight.w700),
            ),
          ),
        ),
        if (round != null) ...[
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 132 * scale),
            child: FittedBox(fit: BoxFit.scaleDown, child: round),
          ),
        ],
        if (ring != null) ...[const SizedBox(width: 12), ring],
      ],
    );
  }

  Widget? _round(ExerciseStep step) {
    switch (step.mode) {
      case StepMode.speech:
        return _count('', session.reps, ' / ${step.reps} 次');
      case StepMode.face:
        final unit = step.shapes.length > 1 ? '組' : '次';
        return _count('第 ', session.currentRound, ' / ${step.reps} $unit');
      case StepMode.guided:
        if (step.reps <= 1) return null;
        return _count('第 ', session.currentRound, ' / ${step.reps} 組');
    }
  }

  Widget _count(String prefix, int value, String suffix) {
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: prefix),
        TextSpan(
          text: '$value',
          style: const TextStyle(
              color: kAccentGreen, fontSize: 36, fontWeight: FontWeight.w900),
        ),
        TextSpan(text: suffix),
      ]),
      style: const TextStyle(
          color: kInkSoft, fontSize: 22, fontWeight: FontWeight.w700),
    );
  }

  Widget? _ring(ExerciseStep step, double scale) {
    if (step.mode == StepMode.guided) {
      return _countdownRing(countdown, session.currentCue?.seconds ?? 0, scale);
    }
    return null;
  }

  int? _holdSeconds(FeedbackMessage feedback) {
    final tracker = session.tracker;
    if (feedback.tone != FeedbackTone.hold ||
        tracker == null ||
        tracker.requiredHold < _showSecondsFrom) {
      return null;
    }
    return (tracker.remaining.inMilliseconds / 1000).ceil();
  }

  Widget _action(ExerciseStep step) {
    if (step.mode == StepMode.speech) return _speechAction(step);

    final shape = session.targetShape;
    final (String prompt, String? sound) = switch (step.mode) {
      StepMode.face => (shape?.prompt ?? '', shape?.sound),
      _ => (session.currentCue?.text ?? '', null),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(prompt, style: _promptStyle),
        if (sound != null)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              sound,
              style: const TextStyle(
                  color: kInk,
                  fontSize: 76,
                  fontWeight: FontWeight.w900,
                  height: 1.1),
            ),
          ),
      ],
    );
  }

  Widget _speechAction(ExerciseStep step) {
    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(voiceReady ? '大聲說' : '說一次,再按 +1',
                style: _promptStyle),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          step.syllable!.label,
          style: const TextStyle(
              color: kInk,
              fontSize: 112,
              fontWeight: FontWeight.w900,
              height: 1.05),
        ),
      ],
    );
  }

  static const _promptStyle = TextStyle(
      color: kInk,
      fontSize: 40,
      fontWeight: FontWeight.w900,
      height: 1.2);

  bool _showsHoldBar(ExerciseStep step) =>
      step.mode == StepMode.face &&
      (session.tracker?.requiredHold ?? Duration.zero) < _showSecondsFrom;

  Widget _holdBar() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(
        value: session.holdProgress,
        minHeight: 12,
        backgroundColor: kBorder,
        valueColor: AlwaysStoppedAnimation(
            session.isHolding ? kAccentGreen : kBorderStrong),
      ),
    );
  }

  Widget _countdownRing(int remaining, int total, double scale) {
    return SizedBox(
      width: 68 * scale,
      height: 68 * scale,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 64 * scale,
            height: 64 * scale,
            child: CircularProgressIndicator(
              value: total == 0 ? 0 : remaining / total,
              strokeWidth: 6 * scale,
              backgroundColor: kBorder,
              valueColor: const AlwaysStoppedAnimation(kAccentGreen),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(12 * scale),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('$remaining',
                  style: const TextStyle(
                      color: kInk,
                      fontSize: 28,
                      fontWeight: FontWeight.w900)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _caution(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(Icons.warning_amber_rounded,
              color: kCautionInk, size: 24),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
                color: kCautionInk,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                height: 1.3),
          ),
        ),
      ],
    );
  }

  Widget _actionBar(ExerciseStep step, ScreenLayout layout) {
    final scale = layout.scale;
    final manual = step.mode == StepMode.speech && !voiceReady;
    final narrow = manual && (!layout.isTablet || layout.isLandscape);
    final gap = SizedBox(width: 12 * scale);
    final plus = AppButton(
      label: '+1',
      size: AppButtonSize.small,
      fontSize: layout.isTablet ? 36 : 32,
      onPressed: session.stepComplete ? null : onCountManually,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Row(
        children: [
          Expanded(
            child: AppButton(
              label: '休息一下',
              icon: narrow ? null : Icons.pause_rounded,
              tone: AppButtonTone.secondary,
              size: AppButtonSize.small,
              onPressed: onPause,
            ),
          ),
          gap,
          Expanded(
            child: AppButton(
              label: '跳過這個動作',
              icon: narrow ? null : Icons.skip_next_rounded,
              tone: AppButtonTone.secondary,
              size: AppButtonSize.small,
              onPressed: session.stepComplete ? null : onSkip,
            ),
          ),
          if (manual) ...[
            gap,
            if (narrow)
              SizedBox(width: layout.isTablet ? 130 : 86, child: plus)
            else
              Expanded(child: plus),
          ],
        ],
      ),
    );
  }

  Widget _debugPanel() {
    final detected = classifier.classify(frame);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: kCameraCard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '判定 ${detected.shape.label} '
        '${detected.confidence.toStringAsFixed(2)}   '
        '目標分數 ${targetScore.toStringAsFixed(2)} / 門檻 ${settings.enterThreshold}\n'
        'width ${frame.mouthWidthRatio.toStringAsFixed(3)}  '
        'open ${frame.mouthOpenRatio.toStringAsFixed(3)}  '
        'yaw ${frame.yaw.toStringAsFixed(2)}  roll ${frame.rollDegrees.toStringAsFixed(0)}°  '
        '閉唇門檻 ${lips.threshold.toStringAsFixed(3)}'
        '${frame.hasExtendedContour ? '' : '\n(原生端沒送臉頰座標)'}'
        '${lastHeard == null ? '' : '\n聽到 $lastHeard   $lastHeardDebug'}',
        style: const TextStyle(color: kInkSoft, fontSize: 11, height: 1.5),
      ),
    );
  }
}
