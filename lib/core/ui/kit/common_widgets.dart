import 'package:flutter/material.dart';

import '../adaptive_layout.dart';
import '../app_theme.dart';
import '../app_type.dart';
import '../phrase_text.dart';
import '../pingan_image.dart';

enum ChipTone { mint, neutral, warm, outline }

class InfoChip extends StatelessWidget {
  const InfoChip(this.text, {super.key, this.tone = ChipTone.mint, this.icon});

  final String text;
  final ChipTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final (Color background, Color foreground, Border? border) = switch (tone) {
      ChipTone.mint => (kBrandGreenSoft, kBrandGreen, null),
      ChipTone.neutral => (kSurfaceMuted, kInkSoft, null),
      ChipTone.warm => (kApricot, kRust, null),
      ChipTone.outline => (kSurface, kInkSoft, Border.all(color: kBorder, width: 1.5)),
    };
    return Container(
      constraints: BoxConstraints(minHeight: 36 * scale),
      padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 4 * scale),
      decoration: BoxDecoration(
        color: background,
        border: border,
        borderRadius: BorderRadius.circular(20 * scale),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20 * scale, color: foreground),
            SizedBox(width: 6 * scale),
          ],
          Flexible(
            child: Text(text,
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800, color: foreground)),
          ),
        ],
      ),
    );
  }
}

class PinganFace extends StatelessWidget {
  const PinganFace({super.key, required this.size, this.look = PinganLook.wave});

  final double size;
  final PinganLook look;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(color: kApricot, shape: BoxShape.circle),
      clipBehavior: Clip.antiAlias,
      child: FittedBox(
        fit: BoxFit.cover,
        child: Align(
          alignment: const Alignment(0, -0.95),
          widthFactor: 0.78,
          heightFactor: 0.56,
          child: Image.asset('assets/ai/pingan_${look.name}.png',
              width: 443, height: 600, excludeFromSemantics: true),
        ),
      ),
    );
  }
}

enum SayTone { good, nudge }

class PinganSay extends StatelessWidget {
  const PinganSay(this.text, {super.key, this.tone = SayTone.good, this.small});

  final String text;
  final SayTone tone;

  final String? small;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final border = tone == SayTone.good ? kBrandGreenLight : kPersimmon;
    return Container(
      padding: EdgeInsets.fromLTRB(6 * scale, 6 * scale, 20 * scale, 6 * scale),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border, width: 3 * scale),
        boxShadow: const [
          BoxShadow(color: Color(0x29281E0A), blurRadius: 18, offset: Offset(0, 6)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PinganFace(
              size: 44 * scale,
              look: tone == SayTone.good ? PinganLook.wave : PinganLook.talk),
          SizedBox(width: 10 * scale),
          Flexible(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: text),
                if (small != null)
                  TextSpan(
                      text: '  $small',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800, color: kInkSoft)),
              ]),
              style: const TextStyle(
                  fontSize: 24, fontWeight: FontWeight.w900, color: kInk, height: 1.2),
            ),
          ),
        ],
      ),
    );
  }
}

class SpeechBubble extends StatelessWidget {
  const SpeechBubble(String this.text, {super.key, this.tailRight = false}) : child = null;

  const SpeechBubble.child(Widget this.child, {super.key, this.tailRight = false})
      : text = null;

  final String? text;
  final Widget? child;
  final bool tailRight;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final tail = 14 * scale;
    return CustomPaint(
      painter: _BubbleTailPainter(tail: tail, right: tailRight),
      child: Container(
        margin: tailRight ? EdgeInsets.only(right: tail) : EdgeInsets.only(left: tail),
        padding: EdgeInsets.symmetric(horizontal: 18 * scale, vertical: 12 * scale),
        decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(20 * scale),
          boxShadow: kSoftShadow,
        ),
        child: child ??
            PhraseText(text!,
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w800, color: kInk, height: 1.45)),
      ),
    );
  }
}

class _BubbleTailPainter extends CustomPainter {
  _BubbleTailPainter({required this.tail, required this.right});

  final double tail;
  final bool right;

  @override
  void paint(Canvas canvas, Size size) {
    final top = size.height * 0.4;
    double flipX(double value) => right ? size.width - value : value;
    final path = Path()
      ..moveTo(flipX(tail + 1), top - tail * 0.7)
      ..lineTo(flipX(0), top)
      ..lineTo(flipX(tail + 1), top + tail * 0.7)
      ..close();
    canvas.drawPath(path, Paint()..color = kSurface);
  }

  @override
  bool shouldRepaint(_BubbleTailPainter old) => old.tail != tail || old.right != right;
}

class CircleIcon extends StatelessWidget {
  const CircleIcon(this.icon,
      {super.key, required this.size, this.background = kBrandGreenSoft, this.color = kBrandGreen});

  final IconData icon;
  final double size;
  final Color background;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        child: Icon(icon, size: size * 0.52, color: color),
      );
}

class SoftCard extends StatelessWidget {
  const SoftCard({super.key, required this.child, this.padding, this.color = kSurface});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Container(
      padding: padding ?? EdgeInsets.all(18 * scale),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(24 * scale),
        boxShadow: kSoftShadow,
      ),
      child: child,
    );
  }
}

class PageHeading extends StatelessWidget {
  const PageHeading(this.title, {super.key, this.subtitle, this.hello = false});

  final String title;
  final String? subtitle;

  final bool hello;

  @override
  Widget build(BuildContext context) {
    final type = AppType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: hello ? type.hello : type.title),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: type.caption.copyWith(color: kInkSoft, fontSize: 18)),
        ],
      ],
    );
  }
}
