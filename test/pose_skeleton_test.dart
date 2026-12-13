import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/pose_skeleton.dart';

void main() {
  group('頭頂標籤不擋臉', () {
    const view = Size(400, 600);
    const label = Size(170, 46);
    final head = estimateHeadRect(const [
      Offset(180, 220),
      Offset(220, 220),
      Offset(200, 240),
    ], earDistance: 60)!;

    test('頭的範圍包住臉，頭頂在耳朵上方', () {
      expect(head.contains(const Offset(200, 230)), isTrue);
      expect(head.top, closeTo(220 - 66, 0.001));
    });

    test('上方有空間時放頭頂，不跟頭重疊', () {
      final place = placePersonLabel(
        head: head,
        label: label,
        view: view,
        preferLeft: true,
      );
      expect(place.overlaps(head), isFalse);
      expect(place.bottom, lessThanOrEqualTo(head.top));
    });

    test('上方不夠時放旁邊；兩邊都不夠才放下巴下面', () {
      final high = head.translate(0, -150);
      final beside = placePersonLabel(
        head: high,
        label: label,
        view: const Size(500, 600),
        preferLeft: false,
      );
      expect(beside.overlaps(high), isFalse);
      expect(beside.left, greaterThanOrEqualTo(high.right));

      final wide = Rect.fromLTRB(60, -20, 340, 120);
      final below = placePersonLabel(
        head: wide,
        label: label,
        view: view,
        preferLeft: true,
      );
      expect(below.overlaps(wide), isFalse);
      expect(below.top, greaterThanOrEqualTo(wide.bottom));
    });
  });
}
