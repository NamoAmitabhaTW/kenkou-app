import 'dart:async';
import 'dart:collection';

import 'package:face_mesh/face_mesh.dart';

import '../debug_log.dart';
import '../motion/body_pose.dart';

class PoseCameraFrame {
  PoseCameraFrame({
    required this.rawFrame,
    required this.model,
    required this.fps,
    required this.averageInferenceMs,
  }) : poses = List.unmodifiable([
         for (final person in rawFrame.people)
           BodyPose.fromNormalized(
             x: [for (final point in person.landmarks) point.x],
             y: [for (final point in person.landmarks) point.y],
             visibility: [
               for (final point in person.landmarks) point.visibility,
             ],
             imageWidth: rawFrame.imageSize.width,
             imageHeight: rawFrame.imageSize.height,
           ),
       ]);

  final PoseFrame rawFrame;
  final PoseModel model;
  final List<BodyPose> poses;
  final int fps;
  final double averageInferenceMs;

  double get timestampSeconds => rawFrame.timestampMs / 1000;

  PosePerson? rawPersonFor(BodyPose pose) {
    final index = poses.indexWhere((candidate) => identical(candidate, pose));
    return index < 0 ? null : rawFrame.people[index];
  }
}

class PoseCamera {
  PoseCamera({Duration Function()? clock}) : _clock = clock ?? _createClock();

  static PoseCamera? _owner;
  static Future<void> _operations = Future<void>.value();

  final Duration Function() _clock;
  final _frames = StreamController<PoseCameraFrame>.broadcast();
  final Queue<({Duration receivedAt, double inferenceMs})> _recent = Queue();
  StreamSubscription<PoseFrame>? _subscription;
  bool _ownsCamera = false;
  bool _isRunning = false;
  bool _disposed = false;
  int _generation = 0;
  Future<void>? _disposeFuture;

  Stream<PoseCameraFrame> get frames => _frames.stream;
  bool get ownsCamera => _ownsCamera;
  bool get isRunning => _isRunning;

  static Duration Function() _createClock() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsed;
  }

  static Future<void> _enqueue(Future<void> Function() operation) {
    final next = _operations.then((_) => operation());
    _operations = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return next;
  }

  bool _isCurrent(int generation) =>
      !_disposed && _generation == generation && identical(_owner, this);

  Future<void> start({PoseModel model = PoseModel.lite}) {
    if (_disposed) return Future.error(StateError('相機已經釋放'));
    final generation = ++_generation;
    final completed = Completer<void>();

    unawaited(
      _enqueue(() async {
        if (_disposed || generation != _generation) return;
        final previous = _owner;
        if (previous != null) {
          if (!identical(previous, this)) previous._generation++;
          await previous._release();
        }
        if (_disposed || generation != _generation) return;

        _owner = this;
        _ownsCamera = true;
        _recent.clear();
        _subscription = FaceMesh.poseFrames.listen(
          (frame) {
            if (!_isCurrent(generation)) return;
            try {
              final now = _clock();
              _recent.add((receivedAt: now, inferenceMs: frame.inferenceMs));
              while (_recent.isNotEmpty &&
                  now - _recent.first.receivedAt >=
                      const Duration(seconds: 1)) {
                _recent.removeFirst();
              }
              final inferenceTimes = _recent
                  .map((sample) => sample.inferenceMs)
                  .where((ms) => ms.isFinite && ms >= 0);
              final count = inferenceTimes.length;
              _frames.add(
                PoseCameraFrame(
                  rawFrame: frame,
                  model: model,
                  fps: _recent.length,
                  averageInferenceMs: count == 0
                      ? 0
                      : inferenceTimes.fold<double>(0, (sum, ms) => sum + ms) /
                            count,
                ),
              );
            } catch (error, stack) {
              _frames.addError(error, stack);
            }
          },
          onError: (Object error, StackTrace stack) {
            if (_isCurrent(generation)) _frames.addError(error, stack);
          },
        );

        debugLog('POSE', '開相機（${model.name}）');
        unawaited(
          FaceMesh.startPose(model: model, numPoses: 1).then<void>(
            (_) {
              debugLog('POSE', '相機已開始');
              if (_isCurrent(generation)) _isRunning = true;
              if (!completed.isCompleted) completed.complete();
            },
            onError: (Object error, StackTrace stack) async {
              debugLog('POSE', '開相機失敗：$error');
              if (!_isCurrent(generation)) {
                if (!completed.isCompleted) completed.complete();
                return;
              }
              try {
                await _enqueue(() async {
                  if (_isCurrent(generation)) await _release();
                });
              } catch (_) {
              }
              if (!completed.isCompleted) completed.completeError(error, stack);
            },
          ),
        );
      }).then<void>(
        (_) {
          if ((_disposed || generation != _generation) &&
              !completed.isCompleted) {
            completed.complete();
          }
        },
        onError: (Object error, StackTrace stack) {
          if (!completed.isCompleted) completed.completeError(error, stack);
        },
      ),
    );
    return completed.future;
  }

  Future<void> stop() {
    _generation++;
    _isRunning = false;
    return _enqueue(() async {
      if (identical(_owner, this)) await _release();
    });
  }

  Future<void> _release() async {
    final subscription = _subscription;
    _subscription = null;
    final shouldStop = _ownsCamera && identical(_owner, this);
    _ownsCamera = false;
    _isRunning = false;
    if (identical(_owner, this)) _owner = null;
    debugLog('POSE', '釋放相機（取消串流${shouldStop ? '、關相機' : ''}）');
    try {
      await subscription?.cancel();
    } finally {
      if (shouldStop) await FaceMesh.stop();
    }
  }

  Future<void> dispose() {
    if (_disposeFuture != null) return _disposeFuture!;
    _disposed = true;
    _disposeFuture = stop().whenComplete(_frames.close);
    return _disposeFuture!;
  }
}
