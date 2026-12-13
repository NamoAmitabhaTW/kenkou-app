import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'fit_page.dart';

enum ScreenLayout {
  phonePortrait,
  phoneLandscape,
  tabletPortrait,
  tabletLandscape;

  static ScreenLayout from(Size size) {
    final tablet = size.shortestSide >= kTabletMinShortSide;
    final landscape = size.width > size.height;
    return switch ((tablet, landscape)) {
      (false, false) => phonePortrait,
      (false, true) => phoneLandscape,
      (true, false) => tabletPortrait,
      (true, true) => tabletLandscape,
    };
  }

  static ScreenLayout of(BuildContext context) =>
      from(MediaQuery.sizeOf(context));

  bool get isTablet => this == tabletPortrait || this == tabletLandscape;
  bool get isLandscape => this == phoneLandscape || this == tabletLandscape;

  double get scale => isTablet ? kTabletScale : 1.0;
}

const kTabletMinShortSide = 600.0;

const kTabletScale = 1.4;

const kContentMaxWidth = 600.0;

class TabletTextScale extends StatelessWidget {
  const TabletTextScale({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (!ScreenLayout.from(media.size).isTablet) return child;
    return MediaQuery(
      data: media.copyWith(
        textScaler: _AtLeastTextScaler(media.textScaler, kTabletScale),
      ),
      child: child,
    );
  }
}

class _AtLeastTextScaler extends TextScaler {
  const _AtLeastTextScaler(this.base, this.minScale);

  final TextScaler base;
  final double minScale;

  @override
  double scale(double fontSize) =>
      math.max(base.scale(fontSize), fontSize * minScale);

  @Deprecated('跟 TextScaler 一樣:改用 scale')
  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _AtLeastTextScaler &&
      other.base == base &&
      other.minScale == minScale;

  @override
  int get hashCode => Object.hash(base, minScale);
}

class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    this.maxWidth = kContentMaxWidth,
    required this.child,
  });

  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      );
}

EdgeInsets centeredListPadding(
  double width, {
  double maxWidth = 760,
  double padding = 16,
}) {
  final side = math.max(padding, (width - maxWidth) / 2);
  return EdgeInsets.symmetric(horizontal: side, vertical: padding);
}

class HeroLayout extends StatelessWidget {
  const HeroLayout({
    super.key,
    required this.header,
    required this.actions,
    this.gap = 48,
    this.padding = const EdgeInsets.all(28),
  });

  final Widget header;

  final Widget actions;

  final double gap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return LayoutBuilder(
      builder: (context, box) {
        final landscape = box.maxWidth > box.maxHeight && box.maxWidth >= 560;
        final content = landscape
            ? ConstrainedBox(
                constraints: BoxConstraints(maxWidth: kContentMaxWidth * 2 * scale),
                child: Row(
                  children: [
                    Expanded(child: header),
                    SizedBox(width: 40 * scale),
                    Expanded(child: actions),
                  ],
                ),
              )
            : ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 520 * scale),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [header, FitGap(gap * scale), actions],
                ),
              );
        return FitPage(
          padding: padding * scale,
          alignment: Alignment.center,
          child: Center(child: content),
        );
      },
    );
  }
}

class CornerSettingsButton extends StatelessWidget {
  const CornerSettingsButton({
    super.key,
    required this.onPressed,
    this.label = '設定',
  });

  final VoidCallback? onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    if (!ScreenLayout.of(context).isTablet) {
      return IconButton(
        onPressed: onPressed,
        iconSize: 34,
        tooltip: label,
        icon: const Icon(Icons.settings),
      );
    }
    return Tooltip(
      message: label,
      child: TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: kInk,
          minimumSize: const Size(64, 64),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        icon: const Icon(Icons.settings, size: 40),
        label: Text(
          label,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
