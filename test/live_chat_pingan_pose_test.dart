import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/live_chat/domain/pingan_pose.dart';

PinganPose pose({
  bool drawing = false,
  bool speaking = false,
  bool greeting = false,
  bool closing = false,
  bool ended = false,
}) =>
    PinganPose.of(
      drawing: drawing,
      speaking: speaking,
      greeting: greeting,
      closing: closing,
      ended: ended,
    );

void main() {
  test('平常在聽,說話時換成說話的動作', () {
    expect(pose(), PinganPose.listen);
    expect(pose(speaking: true), PinganPose.talk);
  });

  test('畫圖最優先:畫圖時就算有聲音,也是畫畫的動作', () {
    expect(pose(drawing: true, speaking: true, greeting: true),
        PinganPose.draw);
  });

  test('開場打招呼、收尾時說話、活動結束,都是揮手', () {
    expect(pose(greeting: true, speaking: true), PinganPose.wave);
    expect(pose(closing: true, speaking: true), PinganPose.wave);
    expect(pose(closing: true), PinganPose.listen);
    expect(pose(ended: true), PinganPose.wave);
  });

  test('四個動作的圖都在,而且一樣大(換動作時位置不會跳)', () {
    final sizes = <String>{};
    for (final p in PinganPose.values) {
      final file = File(p.asset);
      expect(file.existsSync(), isTrue, reason: '缺 ${p.asset}');
      final header = ByteData.sublistView(file.readAsBytesSync(), 16, 24);
      final width = header.getUint32(0);
      final height = header.getUint32(4);
      sizes.add('${width}x$height');
      expect(width / height, closeTo(PinganPose.assetAspectRatio, 0.005),
          reason: '換了圖,記得更新 assetAspectRatio');
    }
    expect(sizes, hasLength(1), reason: '四張圖的大小不一樣:$sizes');
  });
}
