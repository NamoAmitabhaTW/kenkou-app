import Foundation
import AVFoundation
import MediaPipeTasksVision

struct PoseFrame {
    var poseCount: Int
    var landmarks: [Float]
    var imageWidth: Int
    var imageHeight: Int
    var timestampMs: Int
    var inferenceMs: Double
}

protocol PoseLandmarkerServiceDelegate: AnyObject {
    func poseLandmarkerService(_ service: PoseLandmarkerService, didProduce frame: PoseFrame)
}

final class PoseLandmarkerService: NSObject {

    weak var delegate: PoseLandmarkerServiceDelegate?
    private var landmarker: PoseLandmarker?
    private var lastTimestampMs = -1
    private let detectionLock = NSLock()
    private let pendingLock = NSLock()

    private struct PendingFrame {
        let submittedAtNs: UInt64
        let imageWidth: Int
        let imageHeight: Int
    }

    private static let pendingLimit = 120
    private var pendingFrames: [Int: PendingFrame] = [:]
    private var pendingTimestamps: [Int] = []

    init?(modelPath: String, numPoses: Int) {
        super.init()

        let options = PoseLandmarkerOptions()
        options.baseOptions.modelAssetPath = modelPath
        options.runningMode = .liveStream
        options.numPoses = numPoses
        options.minPoseDetectionConfidence = 0.5
        options.minPosePresenceConfidence = 0.5
        options.minTrackingConfidence = 0.5
        options.shouldOutputSegmentationMasks = false
        options.poseLandmarkerLiveStreamDelegate = self

        do {
            landmarker = try PoseLandmarker(options: options)
        } catch {
            NSLog("[face_mesh] PoseLandmarker 建立失敗: \(error)")
            return nil
        }
    }

    func detect(sampleBuffer: CMSampleBuffer, timestampMs: Int) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let image = try? MPImage(sampleBuffer: sampleBuffer) else { return }

        detectionLock.lock()
        defer { detectionLock.unlock() }
        guard let landmarker = landmarker, timestampMs > lastTimestampMs else { return }

        let timestamp = timestampMs
        lastTimestampMs = timestamp
        let pending = PendingFrame(submittedAtNs: DispatchTime.now().uptimeNanoseconds,
                                   imageWidth: CVPixelBufferGetWidth(pixelBuffer),
                                   imageHeight: CVPixelBufferGetHeight(pixelBuffer))
        pendingLock.lock()
        pendingFrames[timestamp] = pending
        pendingTimestamps.append(timestamp)
        if pendingTimestamps.count > Self.pendingLimit {
            pendingFrames.removeValue(forKey: pendingTimestamps.removeFirst())
        }
        pendingLock.unlock()

        do {
            try landmarker.detectAsync(image: image, timestampInMilliseconds: timestamp)
        } catch {
            _ = takePendingFrame(timestampMs: timestamp)
            NSLog("[face_mesh] PoseLandmarker 送檢失敗: \(error)")
        }
    }

    func close() {
        detectionLock.lock()
        let retired = landmarker
        landmarker = nil
        pendingLock.lock()
        pendingFrames.removeAll()
        pendingTimestamps.removeAll()
        pendingLock.unlock()
        detectionLock.unlock()
        LandmarkerRelease.later(retired)
    }

    private func takePendingFrame(timestampMs: Int) -> PendingFrame? {
        pendingLock.lock()
        defer { pendingLock.unlock() }
        pendingTimestamps.removeAll { $0 == timestampMs }
        return pendingFrames.removeValue(forKey: timestampMs)
    }
}

extension PoseLandmarkerService: PoseLandmarkerLiveStreamDelegate {

    func poseLandmarker(_ poseLandmarker: PoseLandmarker,
                        didFinishDetection result: PoseLandmarkerResult?,
                        timestampInMilliseconds: Int,
                        error: Error?) {
        let completedAtNs = DispatchTime.now().uptimeNanoseconds
        guard let pending = takePendingFrame(timestampMs: timestampInMilliseconds),
              error == nil,
              let result = result,
              result.landmarks.allSatisfy({ $0.count == 33 }) else { return }

        var landmarks: [Float] = []
        landmarks.reserveCapacity(result.landmarks.count * 33 * 4)
        for person in result.landmarks {
            for landmark in person {
                landmarks.append(landmark.x)
                landmarks.append(landmark.y)
                landmarks.append(landmark.visibility?.floatValue ?? -1)
                landmarks.append(landmark.presence?.floatValue ?? -1)
            }
        }

        let frame = PoseFrame(poseCount: result.landmarks.count,
                              landmarks: landmarks,
                              imageWidth: pending.imageWidth,
                              imageHeight: pending.imageHeight,
                              timestampMs: timestampInMilliseconds,
                              inferenceMs: Double(completedAtNs - pending.submittedAtNs) / 1_000_000)
        delegate?.poseLandmarkerService(self, didProduce: frame)
    }
}

enum LandmarkerRelease {
    private static let queue = DispatchQueue(label: "face_mesh.landmarker_release")
    private static let delay: DispatchTimeInterval = .seconds(1)

    static func later(_ landmarker: AnyObject?) {
        guard let landmarker = landmarker else { return }
        queue.asyncAfter(deadline: .now() + delay) {
            withExtendedLifetime(landmarker) {}
        }
    }
}
