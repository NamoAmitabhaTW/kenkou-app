import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/song_timeline.dart';
import 'package:futuremode2026/core/ui/motion_safety.dart';
import 'package:futuremode2026/core/ui/motion_session_page.dart';

Finder _phrase(String text) => find.byWidgetPredicate(
  (widget) => widget is Text && widget.data?.replaceAll('\n', '') == text,
);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const cameraChannel = MethodChannel('face_mesh/method');
  final cameraCalls = <String>[];

  setUp(() {
    cameraCalls.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(cameraChannel, (
      call,
    ) async {
      cameraCalls.add(call.method);
      return null;
    });
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      cameraChannel,
      null,
    );
  });

  for (final warmup in [false, true]) {
    testWidgets('${warmup ? '暖身' : '歌曲'}說明頁有安全提醒，尚未開相機', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: MotionSessionPage(
            timeline: SongTimeline(
              id: 'test',
              title: '測試歌',
              audio: 'test.m4a',
              cues: [],
            ),
            title: warmup ? '暖身動作' : '動一動①',
            introduction: '坐著跟著音樂，慢慢做動作。',
            isWarmup: warmup,
            completionActions: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('開始'), findsOneWidget);
      for (final text in MotionSafety.general) {
        expect(_phrase(text), findsOneWidget);
      }
      expect(
        _phrase(MotionSafety.warmup),
        warmup ? findsOneWidget : findsNothing,
      );
      expect(
        _phrase(MotionSafety.seat(tablet: false)),
        warmup ? findsOneWidget : findsNothing,
      );
      expect(find.byType(FaceMeshPreview), findsNothing);
      expect(cameraCalls, isEmpty);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(cameraCalls, isEmpty, reason: '未開相機的頁面 dispose 也不能停止別頁相機');
    });
  }
}
