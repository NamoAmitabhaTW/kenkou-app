import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../adaptive_layout.dart';
import '../app_theme.dart';
import '../pingan_image.dart';
import 'common_widgets.dart';

enum CrossSlot { up, left, right, down }

class CrossLayout extends InheritedWidget {
  const CrossLayout({
    super.key,
    required this.landscape,
    this.short = false,
    required super.child,
  });

  final bool landscape;

  final bool short;

  static bool of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<CrossLayout>();
    if (scope != null) return scope.landscape;
    final size = MediaQuery.sizeOf(context);
    return size.width > size.height;
  }

  static bool shortOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CrossLayout>()?.short ?? false;

  @override
  bool updateShouldNotify(CrossLayout old) =>
      landscape != old.landscape || short != old.short;
}

class VoiceKey {
  const VoiceKey({
    required this.slot,
    required this.word,
    required this.label,
    required this.icon,
  });

  final CrossSlot slot;
  final String word;
  final String label;
  final IconData icon;
}

class VoiceCross extends StatelessWidget {
  const VoiceCross({
    super.key,
    required this.keys,
    this.heard,
    this.onKey,
    this.center,
  });

  final List<VoiceKey> keys;

  final CrossSlot? heard;
  final ValueChanged<VoiceKey>? onKey;

  final Widget? center;

  static const heardFill = Color(0xFFFFF3C4);
  static const heardEdge = Color(0xFFE2A900);

  static double _cap(ScreenLayout layout, bool landscape) =>
      landscape ? (layout.isTablet ? 190 : 110) : (layout.isTablet ? 176 : 107);

  @override
  Widget build(BuildContext context) {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    final landscape = CrossLayout.of(context);
    final short = CrossLayout.shortOf(context);
    final gap = 8.5 * scale;
    final cap = _cap(layout, landscape);
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth.isFinite ? box.maxWidth : cap * 3 + gap * 2;
        final cellWidth = math.min(cap, (width - gap * 2) / 3);
        final cellHeight = cellWidth * (landscape ? 0.9 : (short ? 0.45 : 0.68));

        Widget cell(CrossSlot? slot) {
          final key = keys.where((k) => k.slot == slot).firstOrNull;
          return SizedBox(
            width: cellWidth,
            height: cellHeight,
            child: key == null
                ? null
                : _KeyCell(
                    voiceKey: key,
                    heard: heard == slot,
                    cellHeight: cellHeight,
                    sideBySide: short,
                    onTap: onKey == null ? null : () => onKey!(key),
                  ),
          );
        }

        final middle = SizedBox(
          width: cellWidth,
          height: cellHeight,
          child: Center(
            child:
                center ??
                PinganFace(size: cellHeight * 0.62, look: PinganLook.listen),
          ),
        );
        Widget row(Widget leftCell, Widget centerCell, Widget rightCell) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leftCell,
            SizedBox(width: gap),
            centerCell,
            SizedBox(width: gap),
            rightCell,
          ],
        );
        return Center(
          child: Padding(
            padding: EdgeInsets.only(top: 13 * scale),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                row(cell(null), cell(CrossSlot.up), cell(null)),
                SizedBox(height: gap),
                row(cell(CrossSlot.left), middle, cell(CrossSlot.right)),
                SizedBox(height: gap),
                row(cell(null), cell(CrossSlot.down), cell(null)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _KeyCell extends StatelessWidget {
  const _KeyCell({
    required this.voiceKey,
    required this.heard,
    required this.cellHeight,
    required this.onTap,
    this.sideBySide = false,
  });

  final VoiceKey voiceKey;
  final bool heard;
  final double cellHeight;
  final VoidCallback? onTap;

  final bool sideBySide;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final word = Text(
      voiceKey.word,
      softWrap: false,
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: cellHeight * (sideBySide ? 0.6 : 0.45),
        fontWeight: FontWeight.w900,
        height: 1,
        color: kInk,
      ),
    );
    final label = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(voiceKey.icon, size: 21 * scale, color: kBrandGreen),
          SizedBox(width: 4 * scale),
          Text(
            voiceKey.label,
            softWrap: false,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: kInkSoft,
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: onTap != null,
      label: '${voiceKey.word}，${voiceKey.label}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: EdgeInsets.all(6 * scale),
                decoration: BoxDecoration(
                  color: heard ? VoiceCross.heardFill : kSurface,
                  borderRadius: BorderRadius.circular(20 * scale),
                  border: Border.all(
                    color: heard ? VoiceCross.heardEdge : Colors.transparent,
                    width: 2.2 * scale,
                  ),
                  boxShadow: kSoftShadow,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: sideBySide
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [word, SizedBox(width: 10 * scale), label],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            word,
                            SizedBox(height: 2 * scale),
                            label,
                          ],
                        ),
                ),
              ),
            ),
            if (heard)
              Positioned(
                top: -13 * scale,
                right: 10 * scale,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.4,
                  child: Container(
                    constraints: BoxConstraints(minHeight: 27 * scale),
                    padding: EdgeInsets.symmetric(
                      horizontal: 10 * scale,
                      vertical: 1 * scale,
                    ),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: kCautionInk,
                      borderRadius: BorderRadius.circular(14 * scale),
                    ),
                    child: const Text(
                      '聽到了',
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
