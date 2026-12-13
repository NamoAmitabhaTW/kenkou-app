import 'package:flutter/material.dart';

import 'adaptive_layout.dart';
import 'app_theme.dart';

class AppType {
  const AppType._(this.tablet);

  factory AppType.of(BuildContext context) =>
      AppType._(ScreenLayout.of(context).isTablet);

  final bool tablet;

  TextStyle get hello => TextStyle(
      fontSize: tablet ? 46 : 33, fontWeight: FontWeight.w900, color: kInk, height: 1.15);

  TextStyle get title => TextStyle(
      fontSize: tablet ? 37 : 30, fontWeight: FontWeight.w900, color: kInk, height: 1.2);

  TextStyle get heading => TextStyle(
      fontSize: tablet ? 29 : 24, fontWeight: FontWeight.w900, color: kInk, height: 1.25);

  TextStyle get subheading => TextStyle(
      fontSize: tablet ? 23 : 21, fontWeight: FontWeight.w800, color: kInk, height: 1.3);

  TextStyle get body => TextStyle(
      fontSize: tablet ? 21 : 19, fontWeight: FontWeight.w600, color: kInkSoft, height: 1.45);

  TextStyle get caption => const TextStyle(
      fontSize: 17, fontWeight: FontWeight.w700, color: kInkMuted, height: 1.35);

  TextStyle get button => TextStyle(
      fontSize: tablet ? 27 : 24, fontWeight: FontWeight.w900, height: 1.2, letterSpacing: 0.5);
}
