import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/live_chat/domain/memory_activity.dart';
import 'package:futuremode2026/features/live_chat/ui/memory_card.dart';

void main() {
  testWidgets('好時光卡片排得出一張 1080x1350 的 PNG(沒有插畫也可以)', (tester) async {
    await tester.runAsync(() async {
      final png = await MemoryCard.render(
        text: const MemoryCardText(
          title: '墾丁的夏天',
          story: '阿嬤說，那年夏天全家第一次去墾丁，小美在沙灘上撿了好多貝殼。',
        ),
        at: DateTime(2026, 10, 7),
        names: const ['阿嬤', '小美'],
      );
      expect(png.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      final codec = await ui.instantiateImageCodec(png);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 1080);
      expect(frame.image.height, 1350);
      frame.image.dispose();

      final withPicture = await MemoryCard.render(
        text: const MemoryCardText(title: '海邊', story: '大家一起看海。'),
        at: DateTime(2026, 10, 7),
        names: const ['阿嬤'],
        illustration: png,
      );
      expect(withPicture.length, greaterThan(0));

      final untitled = await MemoryCard.render(
        text: const MemoryCardText(title: '', story: '大家一起看海。'),
        at: DateTime(2026, 10, 7),
        names: const ['阿嬤'],
      );
      expect(untitled.length, greaterThan(0));
    });
  });
}
