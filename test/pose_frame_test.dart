import 'dart:typed_data';

import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<Object?, Object?> poseMap(int poseCount) {
  final landmarks = Float32List(poseCount * 33 * 4);
  for (var person = 0; person < poseCount; person++) {
    for (var point = 0; point < 33; point++) {
      final offset = (person * 33 + point) * 4;
      landmarks[offset] = person * 0.5 + point / 128;
      landmarks[offset + 1] = point / 64;
      landmarks[offset + 2] = 0.75;
      landmarks[offset + 3] = 0.5;
    }
  }
  return {
    'kind': 'pose',
    'poseCount': poseCount,
    'landmarks': landmarks,
    'imageWidth': 480,
    'imageHeight': 640,
    'timestampMs': 4294968530,
    'inferenceMs': 12.5,
  };
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const methodChannel = MethodChannel('face_mesh/method');
  const eventChannel = EventChannel('face_mesh/events');

  group('PoseFrame.fromMap', () {
    test('0 人仍保留影格尺寸與時間', () {
      final frame = PoseFrame.fromMap(poseMap(0));

      expect(frame.people, isEmpty);
      expect(frame.imageSize, const Size(480, 640));
      expect(frame.timestampMs, 4294968530);
      expect(frame.inferenceMs, 12.5);
    });

    for (final poseCount in [1, 2]) {
      test('$poseCount 人各有 33 點，依人與點的原始順序解碼', () {
        final frame = PoseFrame.fromMap(poseMap(poseCount));

        expect(frame.people, hasLength(poseCount));
        for (var person = 0; person < poseCount; person++) {
          expect(frame.people[person].landmarks, hasLength(33));
          for (var point = 0; point < 33; point++) {
            final landmark = frame.people[person][point];
            expect(landmark.x, person * 0.5 + point / 128);
            expect(landmark.y, point / 64);
            expect(landmark.visibility, 0.75);
            expect(landmark.presence, 0.5);
          }
        }
      });
    }

    test('沒有 visibility 或 presence 時保留 -1', () {
      final map = poseMap(1);
      final raw = map['landmarks'] as Float32List;
      raw[2] = -1;
      raw[3] = -1;

      final landmark = PoseFrame.fromMap(map).people.single[0];
      expect(landmark.visibility, -1);
      expect(landmark.presence, -1);
    });

    for (final (poseCount, length) in [
      (1, 0),
      (1, 131),
      (1, 133),
      (2, 132),
      (2, 263),
      (2, 265),
      (0, 4),
    ]) {
      test('$poseCount 人卻收到 $length 個浮點數時明確拒絕', () {
        final map = poseMap(poseCount)..['landmarks'] = Float32List(length);
        expect(() => PoseFrame.fromMap(map), throwsFormatException);
      });
    }

    test('人數必須是非負整數', () {
      for (final count in <Object?>[-1, 1.0, null]) {
        final map = poseMap(0)..['poseCount'] = count;
        expect(() => PoseFrame.fromMap(map), throwsFormatException);
      }
    });

    test('landmarks 必須使用 Float32List，即使 0 人也不能缺省', () {
      for (final raw in <Object?>[<double>[], Float64List(0), null]) {
        final map = poseMap(0)..['landmarks'] = raw;
        expect(() => PoseFrame.fromMap(map), throwsFormatException);
      }
    });
  });

  group('FaceMesh MethodChannel', () {
    late List<MethodCall> calls;

    setUp(() {
      calls = [];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(methodChannel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
    });

    tearDown(() {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        methodChannel,
        null,
      );
    });

    test('start 維持既有的 detect 參數與預設值', () async {
      await FaceMesh.start();
      await FaceMesh.start(detect: false);

      expect(calls.map((call) => call.method), ['start', 'start']);
      expect(calls.map((call) => call.arguments), [
        {'detect': true},
        {'detect': false},
      ]);
    });

    test('startPose 預設開啟 lite 模型、2 人偵測', () async {
      await FaceMesh.startPose();

      expect(calls.single.method, 'start');
      expect(calls.single.arguments, {
        'detect': true,
        'mode': 'pose',
        'poseModel': 'lite',
        'numPoses': 2,
      });
    });

    test('startPose 傳遞指定模型與人數', () async {
      await FaceMesh.startPose(model: PoseModel.full, numPoses: 1);

      expect(calls.single.method, 'start');
      expect(calls.single.arguments, {
        'detect': true,
        'mode': 'pose',
        'poseModel': 'full',
        'numPoses': 1,
      });
    });
  });

  group('FaceMesh EventChannel', () {
    tearDown(() async {
      await binding.defaultBinaryMessenger.platformMessagesFinished;
      binding.defaultBinaryMessenger.setMockStreamHandler(eventChannel, null);
      binding.defaultBinaryMessenger.setMessageHandler(eventChannel.name, null);
    });

    test('frames 濾掉 pose，Face 沒有 kind 仍照舊解析', () async {
      binding.defaultBinaryMessenger.setMockStreamHandler(
        eventChannel,
        MockStreamHandler.inline(
          onListen: (_, events) {
            events.success({
              'hasFace': true,
              'blendshapes': {'jawOpen': 0.5},
            });
            events.success(poseMap(1));
            events.success({'kind': 'pose'});
            events.success({'hasFace': false});
            events.endOfStream();
          },
        ),
      );

      final frames = await FaceMesh.frames.toList();
      expect(frames, hasLength(2));
      expect(frames.first.hasFace, isTrue);
      expect(frames.first['jawOpen'], 0.5);
      expect(frames.last.hasFace, isFalse);
    });

    test('poseFrames 只收 pose，也保留沒偵測到人的影格', () async {
      binding.defaultBinaryMessenger.setMockStreamHandler(
        eventChannel,
        MockStreamHandler.inline(
          onListen: (_, events) {
            events.success({'hasFace': true});
            events.success(poseMap(1));
            events.success({'kind': 'other'});
            events.success(poseMap(0));
            events.endOfStream();
          },
        ),
      );

      final frames = await FaceMesh.poseFrames.toList();
      expect(frames.map((frame) => frame.people.length), [1, 0]);
    });

    test('poseFrames 取消後重新存取並訂閱，仍收到新影格', () async {
      var listens = 0;
      var cancels = 0;
      binding.defaultBinaryMessenger.setMockStreamHandler(
        eventChannel,
        MockStreamHandler.inline(
          onListen: (_, events) {
            listens++;
            events.success(poseMap(0)..['timestampMs'] = listens);
          },
          onCancel: (_) => cancels++,
        ),
      );

      final first = await FaceMesh.poseFrames.first;
      await binding.defaultBinaryMessenger.platformMessagesFinished;
      final second = await FaceMesh.poseFrames.first;
      await binding.defaultBinaryMessenger.platformMessagesFinished;

      expect(first.timestampMs, 1);
      expect(second.timestampMs, 2);
      expect(listens, 2);
      expect(cancels, 2);
    });

    test('frames 取消後重新訂閱，仍收到 Face 影格', () async {
      var listens = 0;
      binding.defaultBinaryMessenger.setMockStreamHandler(
        eventChannel,
        MockStreamHandler.inline(
          onListen: (_, events) {
            listens++;
            events.success({'hasFace': listens == 2});
          },
        ),
      );

      final first = await FaceMesh.frames.first;
      await binding.defaultBinaryMessenger.platformMessagesFinished;
      final second = await FaceMesh.frames.first;
      await binding.defaultBinaryMessenger.platformMessagesFinished;

      expect(first.hasFace, isFalse);
      expect(second.hasFace, isTrue);
      expect(listens, 2);
    });
  });
}
