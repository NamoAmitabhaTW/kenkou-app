import 'package:flutter/material.dart';

enum PinganLook { listen, talk, draw, wave }

class PinganImage extends StatelessWidget {
  const PinganImage({super.key, this.look = PinganLook.wave, required this.height});

  final PinganLook look;
  final double height;

  static const aspectRatio = 443 / 600;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/ai/pingan_${look.name}.png',
        height: height,
        width: height * aspectRatio,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      );
}
