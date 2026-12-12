import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/fit_page.dart';
import '../../../core/ui/pingan_image.dart';

class PauseOverlay extends StatefulWidget {
  const PauseOverlay({
    super.key,
    required this.pausedAt,
    required this.now,
    required this.resumeText,
    required this.onResume,
    required this.onEnd,
  });

  final DateTime pausedAt;

  final DateTime Function() now;

  final String? resumeText;

  final VoidCallback onResume;
  final VoidCallback onEnd;

  @override
  State<PauseOverlay> createState() => _PauseOverlayState();
}

class _PauseOverlayState extends State<PauseOverlay> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  String get _elapsed {
    final rested = widget.now().difference(widget.pausedAt);
    final minutes = rested.inMinutes;
    final seconds = rested.inSeconds % 60;
    return minutes == 0 ? '已經休息 $seconds 秒' : '已經休息 $minutes 分 $seconds 秒';
  }

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final resumeText = widget.resumeText;
    return ColoredBox(
      color: const Color(0x991E2320),
      child: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final showPingan = box.maxHeight >= 560 * scale;
          return FitPage(
            padding: EdgeInsets.all(20 * scale),
            alignment: Alignment.center,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 520 * scale),
                child: Container(
                  padding: EdgeInsets.fromLTRB(24 * scale, 24 * scale, 24 * scale, 20 * scale),
                  decoration: panelDecoration(radius: 28 * scale),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showPingan)
                        Center(
                          child: FitShrink(
                            child: PinganImage(
                                look: PinganLook.listen, height: 150 * scale),
                          ),
                        ),
                      const Text(
                        '休息一下',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: kInk, fontSize: 34, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '喝口水、動動肩膀，\n準備好了再繼續。',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: kInkSoft, fontSize: 22, height: 1.4),
                      ),
                      FitGap(14 * scale),
                      Center(child: _ElapsedChip(text: _elapsed)),
                      if (resumeText != null) ...[
                        FitGap(14 * scale),
                        _ResumeHint(text: resumeText),
                      ],
                      FitGap(18 * scale),
                      FilledButton.icon(
                        onPressed: widget.onResume,
                        style: kBigButtonStyle.copyWith(
                          minimumSize:
                              WidgetStatePropertyAll(Size.fromHeight(64 * scale)),
                        ),
                        icon: Icon(Icons.play_arrow, size: 34 * scale),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('繼續',
                              style: TextStyle(
                                  fontSize: 28, fontWeight: FontWeight.w900)),
                        ),
                      ),
                      FitGap(10 * scale),
                      OutlinedButton(
                        onPressed: widget.onEnd,
                        style: OutlinedButton.styleFrom(
                          minimumSize: Size.fromHeight(56 * scale),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('今天先到這裡',
                              style: TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _ElapsedChip extends StatelessWidget {
  const _ElapsedChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: kSurfaceMuted,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.schedule, size: 22, color: kInkSoft),
          const SizedBox(width: 6),
          Flexible(
            child: Text(text,
                style: const TextStyle(
                    color: kInkSoft, fontSize: 18, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _ResumeHint extends StatelessWidget {
  const _ResumeHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: kBrandGreenSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('繼續之後，從這一段開頭再做一次',
              style: TextStyle(
                  color: kInkSoft, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(text,
              style: const TextStyle(
                  color: kInk, fontSize: 24, fontWeight: FontWeight.w800, height: 1.3)),
        ],
      ),
    );
  }
}
