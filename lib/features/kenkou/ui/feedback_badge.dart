import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../core/ui/kit/common_widgets.dart';
import '../../../core/ui/pingan_image.dart';
import '../domain/feedback.dart';

class FeedbackBadge extends StatelessWidget {
  const FeedbackBadge(
      {super.key, required this.message, this.seconds, this.compact = false});

  final FeedbackMessage message;

  final int? seconds;

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final seconds = this.seconds;
    final (Color background, Color foreground) = switch (message.tone) {
      FeedbackTone.hold => (kSuccessGreen, Colors.white),
      FeedbackTone.nudge => (kCautionAmber, Colors.black87),
    };
    final pingan =
        !compact && message.tone == FeedbackTone.hold && seconds == null;
    final textStyle = TextStyle(
        color: foreground,
        fontSize: 38,
        fontWeight: FontWeight.w900,
        height: 1.15);

    final secondsText = seconds == null
        ? const <Widget>[]
        : [
            Text('$seconds',
                style: textStyle.copyWith(fontSize: 60, height: 1.0)),
            Text(' 秒', style: textStyle),
          ];

    return TweenAnimationBuilder<double>(
      key: ValueKey(message),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutBack,
      builder: (context, value, child) => Transform.scale(
        scale: 0.7 + 0.3 * value,
        child: Opacity(opacity: value.clamp(0.0, 1.0), child: child),
      ),
      child: Container(
        padding:
            EdgeInsets.symmetric(horizontal: compact ? 14 : 24, vertical: 10),
        decoration: BoxDecoration(
          color: background.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(40),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.2), blurRadius: 14),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: compact && seconds != null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(message.text, style: textStyle),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: secondsText,
                    ),
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    if (pingan) ...[
                      const PinganFace(size: 52, look: PinganLook.wave),
                      const SizedBox(width: 12),
                    ],
                    Text(message.text, style: textStyle),
                    if (seconds != null) ...[
                      const SizedBox(width: 14),
                      ...secondsText,
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}
