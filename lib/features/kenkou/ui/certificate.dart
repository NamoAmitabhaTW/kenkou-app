import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';

class Certificate {
  static const _width = 1080.0;
  static const _height = 1350.0;

  static const aspectRatio = _width / _height;

  static const _paper = Color(0xFFFFF8E7);
  static const _gold = Color(0xFFD4A947);
  static const _ink = Color(0xFF2B2B2B);

  static Future<Uint8List> render({
    required int completed,
    required int total,
    required DateTime at,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, _width, _height));

    draw(canvas, completed: completed, total: total, at: at);

    final image = await recorder.endRecording().toImage(_width.toInt(), _height.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  static void draw(
    Canvas canvas, {
    required int completed,
    required int total,
    required DateTime at,
  }) {
    _drawBackground(canvas);
    _drawContent(canvas, completed: completed, total: total, at: at);
  }

  static void _drawBackground(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, _width, _height), Paint()..color = _paper);

    final outer = const Rect.fromLTWH(40, 40, _width - 80, _height - 80);
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, const Radius.circular(24)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..color = kSuccessGreen,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer.deflate(22), const Radius.circular(12)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = _gold,
    );

    for (final corner in [
      outer.topLeft + const Offset(48, 48),
      outer.topRight + const Offset(-48, 48),
      outer.bottomLeft + const Offset(48, -48),
      outer.bottomRight + const Offset(-48, -48),
    ]) {
      _drawFlourish(canvas, corner);
    }
  }

  static void _drawFlourish(Canvas canvas, Offset center) {
    final paint = Paint()..color = _gold;
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4;
      canvas.drawCircle(center + Offset(math.cos(angle), math.sin(angle)) * 14, 5, paint);
    }
    canvas.drawCircle(center, 7, Paint()..color = kSuccessGreen);
  }

  static void _drawContent(
    Canvas canvas, {
    required int completed,
    required int total,
    required DateTime at,
  }) {
    canvas.save();
    canvas.translate(0, 60);
    _text(canvas, '健口操', 120, const TextStyle(fontSize: 54, fontWeight: FontWeight.w800, color: kBrandGreen, letterSpacing: 12));
    _text(canvas, '完 成 證 書', 200, const TextStyle(fontSize: 96, fontWeight: FontWeight.w900, color: kSuccessGreen));

    canvas.drawLine(
      const Offset(240, 340),
      const Offset(_width - 240, 340),
      Paint()
        ..color = _gold
        ..strokeWidth = 4,
    );

    const medalCenter = Offset(_width / 2, 600);
    canvas.drawCircle(medalCenter, 190, Paint()..color = kSuccessGreen);
    canvas.drawCircle(
      medalCenter,
      170,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = _gold,
    );
    _text(canvas, '$completed', 500, const TextStyle(fontSize: 170, fontWeight: FontWeight.w900, color: Colors.white, height: 1));
    _text(canvas, '個動作', 690, const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: Colors.white));

    _text(canvas, '今天完成了 $completed / $total 個口腔體操動作', 850,
        const TextStyle(fontSize: 46, fontWeight: FontWeight.w800, color: _ink));
    _text(canvas, '嘴巴、舌頭、臉頰都動過了', 920, const TextStyle(fontSize: 36, color: Color(0xFF666666)));

    String two(int number) => number.toString().padLeft(2, '0');
    final date = '${at.year} 年 ${at.month} 月 ${at.day} 日  ${two(at.hour)}:${two(at.minute)}';
    _text(canvas, date, 1060, const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: _ink));
    canvas.restore();
  }

  static void _text(Canvas canvas, String text, double top, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: _width - 160);
    painter.paint(canvas, Offset((_width - painter.width) / 2, top));
  }
}

class CertificatePreview extends StatelessWidget {
  const CertificatePreview({
    super.key,
    required this.completed,
    required this.total,
    required this.at,
  });

  final int completed;
  final int total;
  final DateTime at;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: '健口操完成證書,完成 $completed / $total 個動作',
    child: AspectRatio(
      aspectRatio: Certificate.aspectRatio,
      child: CustomPaint(painter: _CertificatePainter(completed, total, at)),
    ),
  );
}

class _CertificatePainter extends CustomPainter {
  _CertificatePainter(this.completed, this.total, this.at);

  final int completed;
  final int total;
  final DateTime at;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / Certificate._width, size.height / Certificate._height);
    Certificate.draw(canvas, completed: completed, total: total, at: at);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CertificatePainter old) =>
      old.completed != completed || old.total != total || old.at != at;
}
