import 'package:flutter/material.dart';

import 'adaptive_layout.dart';
import 'app_theme.dart';

class ScrimGradient extends StatelessWidget {
  const ScrimGradient({
    super.key,
    this.topAlpha = 0.35,
    this.bottomAlpha = 0.45,
    this.stops = const [0.0, 0.35, 0.75],
  });

  final double topAlpha;
  final double bottomAlpha;
  final List<double> stops;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: topAlpha),
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: bottomAlpha),
            ],
            stops: stops,
          ),
        ),
      ),
    );
  }
}

class PreparingView extends StatelessWidget {
  const PreparingView({super.key, this.detail});

  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: kAccentGreen),
          const SizedBox(height: 20),
          const Text(
            '準備中…',
            style: TextStyle(
                fontSize: 22, fontWeight: FontWeight.w700, color: kInk),
          ),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(detail!,
                style: const TextStyle(color: kInkSoft, fontSize: 17)),
          ],
        ],
      ),
    );
  }
}

class ThumbOverlay extends StatelessWidget {
  const ThumbOverlay({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: TweenAnimationBuilder<double>(
          key: ValueKey(text),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutBack,
          builder: (context, value, child) => Transform.scale(
            scale: 0.6 + 0.4 * value.clamp(0.0, 1.0),
            child: Opacity(opacity: value.clamp(0.0, 1.0), child: child),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            decoration: BoxDecoration(
              color: kSuccessGreen.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.thumb_up,
                    size: 88 * ScreenLayout.of(context).scale,
                    color: Colors.white),
                const SizedBox(height: 10),
                Text(text,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w900)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CalibrationOverlay extends StatelessWidget {
  const CalibrationOverlay({
    super.key,
    required this.headline,
    required this.progress,
    required this.hasFace,
  });

  final String headline;

  final double progress;

  final bool hasFace;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: kPageBackground,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(headline,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: kInk,
                        fontSize: 56,
                        fontWeight: FontWeight.w900,
                        height: 1.1)),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: 220 * ScreenLayout.of(context).scale,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 12,
                    backgroundColor: kBorder,
                    valueColor: const AlwaysStoppedAnimation(kAccentGreen),
                  ),
                ),
              ),
              if (!hasFace) ...[
                const SizedBox(height: 24),
                const Text('沒有偵測到臉,請面對手機',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: kAlertRed,
                        fontSize: 24,
                        fontWeight: FontWeight.w700)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class CameraErrorOverlay extends StatelessWidget {
  const CameraErrorOverlay({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: kPageBackground,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.videocam_off, color: kInkMuted, size: 56),
              const SizedBox(height: 16),
              Text(message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: kInkSoft, fontSize: 18)),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: kBigButtonStyle,
                child: const Text('回首頁', style: TextStyle(fontSize: 20)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
