import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EventChannel 共用一條原生訂閱', () {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    const channel = EventChannel('face_mesh/events');
    late List<String> calls;

    setUp(() {
      calls = [];
      binding.defaultBinaryMessenger.setMockStreamHandler(
        channel,
        MockStreamHandler.inline(
          onListen: (arguments, events) => calls.add('listen'),
          onCancel: (arguments) => calls.add('cancel'),
        ),
      );
    });

    tearDown(() {
      binding.defaultBinaryMessenger.setMockStreamHandler(channel, null);
    });

    test('兩個訂閱者只 listen 一次，最後一個取消才 cancel，之後可以再訂閱', () async {
      final first = FaceMesh.poseFrames.listen((_) {});
      final second = FaceMesh.frames.listen((_) {});
      await pumpEventQueue();
      expect(calls, ['listen']);

      await first.cancel();
      await pumpEventQueue();
      expect(calls, ['listen']);

      await second.cancel();
      await pumpEventQueue();
      expect(calls, ['listen', 'cancel']);

      final again = FaceMesh.frames.listen((_) {});
      await pumpEventQueue();
      expect(calls, ['listen', 'cancel', 'listen']);
      await again.cancel();
      await pumpEventQueue();
    });
  });
}
