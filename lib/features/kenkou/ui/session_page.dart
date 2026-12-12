import 'dart:async';

import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/material.dart';

import '../../../core/history/activity_log.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/overlays.dart';
import '../../../core/ui/permission_guide.dart';
import '../data/session_devices.dart';
import '../domain/exercise_program.dart';
import '../domain/settings.dart';
import 'exit_dialog.dart';
import 'face_markers.dart';
import 'lip_overlay.dart';
import 'pause_overlay.dart';
import 'session_controller.dart';
import 'session_hud.dart';
import 'session_result_view.dart';
import 'stage_break_view.dart';

class KenkouSessionPage extends StatefulWidget {
  const KenkouSessionPage({
    super.key,
    required this.settings,
    this.devices,
    this.preview = const FaceMeshPreview(),
    this.log,
    this.now,
    this.shareCertificate,
  });

  final KenkouSettings settings;

  final KenkouDevices? devices;

  final Widget preview;

  final ActivityLog? log;

  final DateTime Function()? now;

  final ShareCertificate? shareCertificate;

  @override
  State<KenkouSessionPage> createState() => _KenkouSessionPageState();
}

class _KenkouSessionPageState extends State<KenkouSessionPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final KenkouSessionController _controller = KenkouSessionController(
    settings: widget.settings,
    devices: widget.devices,
    log: widget.log,
    now: widget.now,
  );

  late final AnimationController _pulse;
  int _pulseEpoch = -1;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1600));
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onChanged);
    _controller.boot();
  }

  void _onChanged() {
    if (_controller.markerEpoch != _pulseEpoch) {
      _pulseEpoch = _controller.markerEpoch;
      _syncPulse();
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _controller.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onChanged);
    _controller.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _syncPulse() {
    final marker = _controller.currentStep == null
        ? FaceMarker.none
        : _controller.session.currentMarker;
    if (marker == FaceMarker.none) {
      _pulse.stop();
      return;
    }
    _pulse.duration = _pulsePeriodFor(marker);
    _pulse.repeat();
  }

  static Duration _pulsePeriodFor(FaceMarker marker) => switch (marker) {
        FaceMarker.tongueCircleClockwise ||
        FaceMarker.tongueCircleCounterclockwise =>
          const Duration(seconds: 5),
        _ => const Duration(milliseconds: 1600),
      };

  static const _calibrationHeadline = '嘴巴閉起來\n放鬆';

  void _endEarly() {
    if (!_controller.endEarly() && mounted) Navigator.pop(context);
  }

  Future<void> _confirmExit() async {
    final controller = _controller;
    final choice = await showExitDialog(
      context,
      completedSteps: controller.session.completedSteps,
      canRest: controller.phase == SessionPhase.running || controller.phase == SessionPhase.calibrating,
    );
    if (!mounted) return;
    switch (choice) {
      case ExitChoice.rest:
        controller.pause();
      case ExitChoice.end:
        _endEarly();
      case ExitChoice.keepGoing || null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final session = controller.session;
    if (controller.phase == SessionPhase.done) {
      return Scaffold(
        backgroundColor: kPageBackground,
        body: SafeArea(
          child: SessionResultView(
            completed: session.completedSteps,
            total: controller.steps.length,
            at: controller.finishedAt ?? controller.now(),
            recordId: controller.recordId,
            shareCertificate: widget.shareCertificate,
          ),
        ),
      );
    }

    final step = controller.currentStep;

    return Scaffold(
      backgroundColor: kPageBackground,
      body: Stack(
        fit: StackFit.expand,
        children: [
          widget.preview,
          const ScrimGradient(),
          if (step?.mode == StepMode.face)
            Positioned.fill(
              child: CustomPaint(
                painter: LipOverlayPainter(
                    frame: controller.frame, matched: session.isHolding),
              ),
            ),
          if (step != null && session.currentMarker != FaceMarker.none)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (context, _) => CustomPaint(
                  painter: FaceMarkerPainter(
                    frame: controller.frame,
                    marker: session.currentMarker,
                    side: step.side,
                    matched: step.usesFaceScore && session.isHolding,
                    pulse: _pulse.value,
                  ),
                ),
              ),
            ),
          SafeArea(
            child: SessionHud(
              session: session,
              settings: widget.settings,
              step: step,
              frame: controller.frame,
              classifier: controller.classifier,
              lips: controller.lips,
              targetScore: controller.targetScore,
              voiceReady: controller.voiceReady,
              feedback: controller.feedback,
              countdown: controller.countdown,
              lastHeard: controller.lastHeard,
              lastHeardDebug: controller.lastHeardDebug,
              onExit: _confirmExit,
              onPause: controller.pause,
              onSkip: controller.skip,
              onCountManually: controller.countManually,
            ),
          ),
          if (controller.thumbText != null) ThumbOverlay(text: controller.thumbText!),
          if (controller.phase == SessionPhase.preparing)
            const ColoredBox(color: kPageBackground, child: PreparingView()),
          if (controller.phase == SessionPhase.calibrating)
            CalibrationOverlay(
              headline: _calibrationHeadline,
              progress: controller.calibrationProgress,
              hasFace: controller.calibrationHasFace,
            ),
          if (controller.cameraDenied)
            CameraPermissionGuide(
              onRetry: () => unawaited(controller.retryCamera()),
              onExit: () => Navigator.pop(context),
            )
          else if (controller.cameraError != null)
            CameraErrorOverlay(message: controller.cameraError!),
          if (controller.stageBreak case final stageBreak?)
            StageBreakView(
              stageBreak: stageBreak,
              countdown: controller.countdown,
              onExit: _confirmExit,
              onRest: controller.pause,
              onContinue: controller.continueAfterBreak,
            ),
          if (controller.pausedAt case final pausedAt?)
            BlockSemantics(
              child: PauseOverlay(
                pausedAt: pausedAt,
                now: controller.now,
                resumeText: controller.resumeText,
                onResume: controller.resume,
                onEnd: _endEarly,
              ),
            ),
        ],
      ),
    );
  }
}
