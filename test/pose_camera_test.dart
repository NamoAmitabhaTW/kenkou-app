import 'dart:async';
import 'dart:typed_data';

import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/media/pose_camera.dart';
import 'package:futuremode2026/core/motion/motion.dart';
import 'package:futuremode2026/core/ui/pose_skeleton.dart';

PoseFrame _frame({double inferenceMs = 10, int timestampMs = 1234}) =>
    PoseFrame(
      people: [
        for (final x in [0.25, 0.75])
          PosePerson(
            landmarks: [
              for (var index = 0; index < 33; index++)
                PoseLandmark(
                  x: x + (index == 11 ? 0.08 : (index == 12 ? -0.08 : 0)),
                  y: index <= 8 ? 0.2 : 0.5,
                  visibility: 0.9,
                  presence: 0.8,
                ),
            ],
          ),
      ],
      imageSize: const Size(480, 640),
      timestampMs: timestampMs,
      inferenceMs: inferenceMs,
    );

Map<Object?, Object?> _event(PoseFrame frame) => {
  'kind': 'pose',
  'poseCount': frame.people.length,
  'landmarks': Float32List.fromList([
    for (final person in frame.people)
      for (final point in person.landmarks) ...[
        point.x,
        point.y,
        point.visibility,
        point.presence,
      ],
  ]),
  'imageWidth': frame.imageSize.width,
  'imageHeight': frame.imageSize.height,
  'timestampMs': frame.timestampMs,
  'inferenceMs': frame.inferenceMs,
};

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const method = MethodChannel('face_mesh/method');
  const events = EventChannel('face_mesh/events');

  test('判斷座標調整 y 比例，繪圖與人物配對保留原始座標', () {
    final frame = PoseCameraFrame(
      rawFrame: _frame(),
      model: PoseModel.lite,
      fps: 20,
      averageInferenceMs: 10,
    );
    final people = PersonTracker().update(frame.poses, frame.timestampSeconds);

    expect(frame.poses.first[0].y, closeTo(0.2 * 640 / 480, 0.00001));
    expect(people[0]!.pose, same(frame.poses[1]));
    expect(
      frame.rawPersonFor(people[0]!.pose!),
      same(frame.rawFrame.people[1]),
    );
    expect(frame.rawPersonFor(BodyPose(frame.poses.first.points)), isNull);
    expect(() => frame.poses.clear(), throwsUnsupportedError);
    final head = poseHeadRect(frame, people[0]!.pose!, const Size(480, 640))!;
    expect(head.contains(const Offset(120, 128)), isTrue);
    expect(head.top, lessThan(128));
    final cropped = poseHeadRect(
      frame,
      people[0]!.pose!,
      const Size(320, 320),
    )!;
    expect(cropped.center.dx, closeTo(80, 0.00001));
  });

  test('頭部可信度不足時不畫標籤', () {
    final raw = _frame();
    final hidden = PoseFrame(
      people: [
        PosePerson(
          landmarks: [
            for (final point in raw.people.first.landmarks)
              PoseLandmark(
                x: point.x,
                y: point.y,
                visibility: 0.49,
                presence: 1,
              ),
          ],
        ),
      ],
      imageSize: raw.imageSize,
      timestampMs: raw.timestampMs,
      inferenceMs: raw.inferenceMs,
    );
    final frame = PoseCameraFrame(
      rawFrame: hidden,
      model: PoseModel.lite,
      fps: 1,
      averageInferenceMs: 10,
    );
    expect(
      poseHeadRect(frame, frame.poses.single, const Size(480, 640)),
      isNull,
    );
  });

  group('相機生命週期', () {
    late List<MethodCall> calls;
    late List<PoseCamera> cameras;
    late void Function(PoseFrame) send;
    Future<Object?> Function(MethodCall)? response;

    setUp(() {
      calls = [];
      cameras = [];
      response = null;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(method, (
        call,
      ) async {
        calls.add(call);
        return response == null ? null : await response!(call);
      });
      binding.defaultBinaryMessenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(
          onListen: (_, sink) {
            send = (frame) => sink.success(_event(frame));
          },
        ),
      );
    });

    tearDown(() async {
      for (final camera in cameras) {
        await camera.dispose();
      }
      await binding.defaultBinaryMessenger.platformMessagesFinished;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(method, null);
      binding.defaultBinaryMessenger.setMockStreamHandler(events, null);
      binding.defaultBinaryMessenger.setMessageHandler(events.name, null);
    });

    PoseCamera makeCamera({Duration Function()? clock}) {
      final camera = PoseCamera(clock: clock);
      cameras.add(camera);
      return camera;
    }

    test('單人模式、最近一秒格數及同視窗平均推論時間', () async {
      var now = Duration.zero;
      final camera = makeCamera(clock: () => now);
      await camera.start(model: PoseModel.full);
      expect(calls.single.arguments, {
        'detect': true,
        'mode': 'pose',
        'poseModel': 'full',
        'numPoses': 1,
      });
      Future<PoseCameraFrame> receive(double milliseconds) async {
        final next = camera.frames.first;
        send(_frame(inferenceMs: milliseconds));
        return next;
      }

      expect((await receive(10)).fps, 1);
      now = const Duration(milliseconds: 500);
      final second = await receive(30);
      expect(second.fps, 2);
      expect(second.averageInferenceMs, 20);
      now = const Duration(seconds: 1);
      final third = await receive(50);
      expect(third.fps, 2);
      expect(third.averageInferenceMs, 40);
      expect(third.model, PoseModel.full);
      await camera.stop();
      await camera.dispose();
      expect(calls.where((call) => call.method == 'stop'), hasLength(1));
    });

    test('新頁面取得相機後，舊實例 dispose 不停止新頁面的相機', () async {
      final first = makeCamera();
      final second = makeCamera();
      await first.start();
      await second.start();
      expect(first.ownsCamera, isFalse);
      expect(second.ownsCamera, isTrue);
      final before = calls.length;
      await first.dispose();
      expect(calls.length, before);
      expect(second.isRunning, isTrue);
    });

    test('等待相機啟動時仍可 stop，晚到的成功回覆不能恢復相機', () async {
      final pending = Completer<void>();
      final started = Completer<void>();
      response = (call) async {
        if (call.method == 'start') {
          started.complete();
          await pending.future;
        }
        return null;
      };
      final camera = makeCamera();
      final start = camera.start();
      await started.future;
      await camera.stop();
      expect(camera.ownsCamera, isFalse);
      expect(calls.map((call) => call.method), ['start', 'stop']);
      pending.complete();
      await start;
      expect(camera.isRunning, isFalse);
    });

    test('啟動失敗後釋放擁有權，dispose 不重複 stop', () async {
      response = (call) async {
        if (call.method == 'start') {
          throw PlatformException(code: 'camera_failed', message: '沒有權限');
        }
        return null;
      };
      final camera = makeCamera();
      await expectLater(camera.start(), throwsA(isA<PlatformException>()));
      expect(camera.ownsCamera, isFalse);
      await camera.dispose();
      expect(calls.where((call) => call.method == 'stop'), hasLength(1));
    });

    test('舊啟動晚回報失敗，不清掉新實例的相機', () async {
      final pending = Completer<void>();
      final started = Completer<void>();
      var starts = 0;
      response = (call) async {
        if (call.method == 'start' && ++starts == 1) {
          started.complete();
          await pending.future;
        }
        return null;
      };
      final first = makeCamera();
      final second = makeCamera();
      final oldStart = first.start();
      await started.future;
      await second.start(model: PoseModel.full);
      await first.dispose();
      pending.completeError(PlatformException(code: 'camera_failed'));
      await oldStart;
      expect(second.ownsCamera, isTrue);
      expect(second.isRunning, isTrue);
      expect(calls.map((call) => call.method), ['start', 'stop', 'start']);
    });

    test('立即離開尚未執行 start 的頁面不呼叫相機', () async {
      final camera = makeCamera();
      final start = camera.start();
      await camera.dispose();
      await start;
      expect(calls, isEmpty);
    });
  });
}
