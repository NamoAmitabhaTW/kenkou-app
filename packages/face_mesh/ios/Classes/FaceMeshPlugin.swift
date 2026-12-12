import Flutter
import UIKit
import AVFoundation

public class FaceMeshPlugin: NSObject, FlutterPlugin {

    private var eventSink: FlutterEventSink?
    private var service: FaceLandmarkerService?
    private var poseService: PoseLandmarkerService?
    private var running = false
    private var configuration: StartConfiguration?
    private var generation = 0
    private var pendingStartResults: [FlutterResult] = []
    private var previousIdleTimerDisabled: Bool?

    private struct StartConfiguration: Equatable {
        let detect: Bool
        let mode: String
        let poseModel: String
        let numPoses: Int

        init(arguments: [String: Any]?) {
            detect = arguments?["detect"] as? Bool ?? true
            mode = arguments?["mode"] as? String ?? "face"
            poseModel = arguments?["poseModel"] as? String ?? "lite"
            numPoses = arguments?["numPoses"] as? Int ?? 2
        }

        var isValid: Bool {
            (mode == "face" || mode == "pose") &&
                (poseModel == "lite" || poseModel == "full") && numPoses > 0
        }

        var modelName: String {
            mode == "pose" ? "pose_landmarker_\(poseModel)" : "face_landmarker"
        }
    }

    public static func register(with registrar: FlutterPluginRegistrar) {
        let instance = FaceMeshPlugin()

        let methodChannel = FlutterMethodChannel(name: "face_mesh/method",
                                                 binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(instance, channel: methodChannel)

        let eventChannel = FlutterEventChannel(name: "face_mesh/events",
                                               binaryMessenger: registrar.messenger())
        eventChannel.setStreamHandler(instance)

        registrar.register(PreviewViewFactory(), withId: "face_mesh/preview")
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "start":
            let configuration = StartConfiguration(arguments: call.arguments as? [String: Any])
            guard configuration.isValid else {
                result(FlutterError(code: "landmarker_failed",
                                    message: "mode 必須是 face 或 pose、poseModel 必須是 lite 或 full、numPoses 必須大於 0",
                                    details: nil))
                return
            }
            start(configuration: configuration, result: result)
        case "stop":
            stop()
            result(nil)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func start(configuration: StartConfiguration, result: @escaping FlutterResult) {
        if self.configuration == configuration {
            if running {
                result(nil)
            } else {
                pendingStartResults.append(result)
            }
            return
        }

        stop()
        self.configuration = configuration
        pendingStartResults = [result]
        let startGeneration = generation

        if configuration.detect {
            guard let modelPath = Self.modelPath(name: configuration.modelName) else {
                completeStart(error: FlutterError(code: "no_model",
                                                 message: "找不到 \(configuration.modelName).task,請確認 pod 資源有被打包進去",
                                                 details: nil))
                return
            }

            if configuration.mode == "pose" {
                guard let service = PoseLandmarkerService(modelPath: modelPath,
                                                          numPoses: configuration.numPoses) else {
                    completeStart(error: FlutterError(code: "landmarker_failed",
                                                     message: "MediaPipe PoseLandmarker 初始化失敗",
                                                     details: nil))
                    return
                }
                service.delegate = self
                poseService = service
                CameraSession.shared.onFrame = { [weak service] sampleBuffer in
                    let seconds = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
                    service?.detect(sampleBuffer: sampleBuffer, timestampMs: Int(seconds * 1000))
                }
            } else {
                guard let service = FaceLandmarkerService(modelPath: modelPath) else {
                    completeStart(error: FlutterError(code: "landmarker_failed",
                                                     message: "MediaPipe FaceLandmarker 初始化失敗",
                                                     details: nil))
                    return
                }
                service.delegate = self
                self.service = service
                CameraSession.shared.onFrame = { [weak service] sampleBuffer in
                    let seconds = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
                    service?.detect(sampleBuffer: sampleBuffer, timestampMs: Int(seconds * 1000))
                }
            }
        }

        CameraSession.shared.start { [weak self] error in
            guard let self = self, self.generation == startGeneration else { return }
            if let error = error {
                let code = error == CameraSession.permissionDenied ? "camera_denied" : "camera_failed"
                self.completeStart(error: FlutterError(code: code, message: error, details: nil))
            } else {
                self.completeStart(error: nil)
            }
        }
    }

    private func completeStart(error: FlutterError?) {
        let results = pendingStartResults
        pendingStartResults.removeAll()
        if error != nil {
            stop()
        } else {
            running = true
            if configuration?.mode == "pose" { setPoseKeepsScreenOn(true) }
        }
        for result in results { result(error) }
    }

    private func stop() {
        generation += 1
        running = false
        setPoseKeepsScreenOn(false)
        configuration = nil
        CameraSession.shared.onFrame = nil
        CameraSession.shared.stop()
        service?.close()
        service = nil
        poseService?.close()
        poseService = nil
        let results = pendingStartResults
        pendingStartResults.removeAll()
        for result in results {
            result(FlutterError(code: "camera_failed", message: "相機啟動已取消", details: nil))
        }
    }

    private func setPoseKeepsScreenOn(_ enabled: Bool) {
        precondition(Thread.isMainThread)
        if enabled {
            if previousIdleTimerDisabled == nil {
                previousIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled
            }
            UIApplication.shared.isIdleTimerDisabled = true
        } else if let previous = previousIdleTimerDisabled {
            UIApplication.shared.isIdleTimerDisabled = previous
            previousIdleTimerDisabled = nil
        }
    }

    private static func modelPath(name: String) -> String? {
        let container = Bundle(for: FaceMeshPlugin.self)

        if let bundleURL = container.url(forResource: "face_mesh_assets", withExtension: "bundle"),
           let assets = Bundle(url: bundleURL),
           let path = assets.path(forResource: name, ofType: "task") {
            return path
        }
        if let path = container.path(forResource: name, ofType: "task") {
            return path
        }
        return Bundle.main.path(forResource: name, ofType: "task")
    }
}

extension FaceMeshPlugin: FaceLandmarkerServiceDelegate {

    func faceLandmarkerService(_ service: FaceLandmarkerService, didProduce frame: FaceFrame?) {
        DispatchQueue.main.async {
            guard self.service === service, let sink = self.eventSink else { return }

            guard let frame = frame else {
                sink(["hasFace": false])
                return
            }

            let contourData = frame.contour.withUnsafeBufferPointer { Data(buffer: $0) }

            sink([
                "hasFace": true,
                "blendshapes": frame.blendshapes,
                "yaw": frame.yaw,
                "rollDegrees": frame.rollDegrees,
                "mouthOpenRatio": frame.mouthOpenRatio,
                "mouthWidthRatio": frame.mouthWidthRatio,
                "contour": FlutterStandardTypedData(float32: contourData),
                "imageWidth": frame.imageWidth,
                "imageHeight": frame.imageHeight
            ])
        }
    }
}

extension FaceMeshPlugin: PoseLandmarkerServiceDelegate {

    func poseLandmarkerService(_ service: PoseLandmarkerService, didProduce frame: PoseFrame) {
        DispatchQueue.main.async {
            guard self.poseService === service, let sink = self.eventSink else { return }
            let landmarksData = frame.landmarks.withUnsafeBufferPointer { Data(buffer: $0) }
            sink([
                "kind": "pose",
                "poseCount": frame.poseCount,
                "landmarks": FlutterStandardTypedData(float32: landmarksData),
                "imageWidth": frame.imageWidth,
                "imageHeight": frame.imageHeight,
                "timestampMs": frame.timestampMs,
                "inferenceMs": frame.inferenceMs
            ])
        }
    }
}

extension FaceMeshPlugin: FlutterStreamHandler {

    public func onListen(withArguments arguments: Any?,
                         eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        eventSink = events
        return nil
    }

    public func onCancel(withArguments arguments: Any?) -> FlutterError? {
        eventSink = nil
        return nil
    }
}
