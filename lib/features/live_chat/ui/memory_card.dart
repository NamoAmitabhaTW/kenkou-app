import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/ui/app_theme.dart';
import '../domain/memory_activity.dart';
import '../domain/pingan_pose.dart';

abstract final class MemoryCard {
  static const width = 1080.0;
  static const height = 1350.0;

  static const _paper = Color(0xFFFFF8E7);
  static const _gold = Color(0xFFD4A947);
  static const _ink = Color(0xFF2B2B2B);
  static const _gray = Color(0xFF6B6B6B);

  static const _side = 110.0;
  static const _pictureSize = 520.0;
  static const _storyFontSize = 40.0;
  static const _storyLineHeight = 1.5;

  static const _footerTop = 1070.0;
  static const _blessing = '祝福大家平平安安！';

  static Future<Uint8List> render({
    required MemoryCardText text,
    required DateTime at,
    required List<String> names,
    Uint8List? illustration,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, width, height));
    _drawBackground(canvas);

    var cursorY = 100.0;
    cursorY = _center(canvas, '我們的好時光', cursorY,
            const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: kBrandGreen, letterSpacing: 10)) +
        14;
    cursorY = (text.hasTitle
            ? _center(canvas, text.title, cursorY,
                const TextStyle(fontSize: 68, fontWeight: FontWeight.w900, color: _ink, height: 1.25),
                maxLines: 2)
            : _center(canvas, '（請大家幫今天的故事取名字）', cursorY + 12,
                const TextStyle(fontSize: 48, fontWeight: FontWeight.w700, color: _gray))) +
        10;
    cursorY = _center(canvas, '${at.year} 年 ${at.month} 月 ${at.day} 日', cursorY,
            const TextStyle(fontSize: 32, fontWeight: FontWeight.w600, color: _gray)) +
        30;

    if (illustration != null) {
      final codec = await ui.instantiateImageCodec(illustration);
      final frame = await codec.getNextFrame();
      final rect = Rect.fromLTWH((width - _pictureSize) / 2, cursorY, _pictureSize, _pictureSize);
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(28)));
      paintImage(canvas: canvas, rect: rect, image: frame.image, fit: BoxFit.cover);
      canvas.restore();
      frame.image.dispose();
      codec.dispose();
      cursorY += _pictureSize + 36;
    }

    final lineHeight = _storyFontSize * _storyLineHeight;
    final maxLines = ((_footerTop - 20 - cursorY) / lineHeight).floor().clamp(1, 12);
    final story = TextPainter(
      text: TextSpan(
        text: text.story,
        style: const TextStyle(fontSize: _storyFontSize, height: _storyLineHeight, color: _ink),
      ),
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: width - _side * 2);
    story.paint(canvas, Offset(_side, cursorY));

    canvas.drawLine(
      const Offset(_side, _footerTop),
      const Offset(width - 260, _footerTop),
      Paint()
        ..color = _gold
        ..strokeWidth = 3,
    );
    final pinganLeft = await _drawPingan(canvas);
    final people = TextPainter(
      text: TextSpan(
        text: '一起回憶：${names.join('、')}',
        style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: kSuccessGreen),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: pinganLeft - 20 - _side);
    people.paint(canvas, const Offset(_side, _footerTop + 110));

    final image = await recorder.endRecording().toImage(width.toInt(), height.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  static Future<double> _drawPingan(Canvas canvas) async {
    const figureHeight = 210.0;
    const figureWidth = figureHeight * PinganPose.assetAspectRatio;
    const figure = Rect.fromLTWH(width - 80 - figureWidth, height - 70 - figureHeight, figureWidth, figureHeight);
    final data = await rootBundle.load(PinganPose.wave.asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    paintImage(canvas: canvas, rect: figure, image: frame.image, fit: BoxFit.contain);
    frame.image.dispose();
    codec.dispose();

    final text = TextPainter(
      text: const TextSpan(
        text: _blessing,
        style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: _ink),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final bubble = Rect.fromLTWH(
        figure.left - 28 - text.width - 48, figure.top + 6, text.width + 48, text.height + 28);
    final rrect = RRect.fromRectAndRadius(bubble, const Radius.circular(22));
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = _gold;
    final tail = Path()
      ..moveTo(bubble.right - 6, bubble.center.dy - 12)
      ..lineTo(bubble.right + 26, bubble.center.dy + 8)
      ..lineTo(bubble.right - 6, bubble.center.dy + 12)
      ..close();
    canvas.drawPath(tail, border);
    canvas.drawRRect(rrect, Paint()..color = Colors.white);
    canvas.drawRRect(rrect, border);
    canvas.drawPath(tail, Paint()..color = Colors.white);
    text.paint(canvas, Offset(bubble.left + 24, bubble.top + 14));
    return figure.left;
  }

  static void _drawBackground(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, width, height), Paint()..color = _paper);
    const outer = Rect.fromLTWH(40, 40, width - 80, height - 80);
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, const Radius.circular(24)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..color = kBrandGreen,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer.deflate(20), const Radius.circular(12)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = _gold,
    );
  }

  static double _center(Canvas canvas, String text, double top, TextStyle style, {int? maxLines}) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: maxLines,
      ellipsis: maxLines == null ? null : '…',
    )..layout(maxWidth: width - _side * 2);
    painter.paint(canvas, Offset((width - painter.width) / 2, top));
    return top + painter.height;
  }
}
