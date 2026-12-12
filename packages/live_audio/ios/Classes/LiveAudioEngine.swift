import AVFoundation

final class LiveAudioEngine {

    private let micFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000,
                                          channels: 1, interleaved: true)!
    private let playFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24000,
                                           channels: 1, interleaved: false)!

    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var converter: AVAudioConverter?
    private var configObserver: NSObjectProtocol?
    private var routeObserver: NSObjectProtocol?
    private var reportedFirstPlayback = false

    private var generation = 0
    private var pending = 0

    var onMic: ((Data) -> Void)?
    var onPlaying: ((Bool) -> Void)?
    var onDiagnostic: ((String) -> Void)?

    var isRunning: Bool { engine != nil }

    func start(echoCancel: Bool) throws {
        if engine != nil { return }

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: echoCancel ? .voiceChat : .default,
                                options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let input = engine.inputNode
        try input.setVoiceProcessingEnabled(echoCancel)

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: playFormat)

        let inputFormat = input.outputFormat(forBus: 0)
        guard let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                       sampleRate: inputFormat.sampleRate,
                                       channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: mono, to: micFormat) else {
            throw NSError(domain: "live_audio", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "麥克風格式轉換失敗"])
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            self?.sendMic(buffer, mono: mono)
        }

        engine.prepare()
        try engine.start()
        player.play()
        forceSpeaker()
        report("啟動:輸出=\(routeName())、模式=\(session.mode.rawValue)、回音消除=\(echoCancel)")

        let warmupFrames = AVAudioFrameCount(playFormat.sampleRate * 0.3)
        if let warmup = AVAudioPCMBuffer(pcmFormat: playFormat, frameCapacity: warmupFrames),
           let channel = warmup.floatChannelData?[0] {
            warmup.frameLength = warmupFrames
            channel.update(repeating: 0, count: Int(warmupFrames))
            player.scheduleBuffer(warmup, completionHandler: nil)
        }

        self.engine = engine
        self.player = player
        self.converter = converter

        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.restartAfterConfigChange()
        }
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let self = self, self.engine != nil else { return }
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) ?? 0
            if self.routeName() == AVAudioSession.Port.builtInReceiver.rawValue {
                self.forceSpeaker()
            }
            self.report("路由變更(原因 \(reason)):輸出=\(self.routeName())")
        }
    }

    private func restartAfterConfigChange() {
        guard let engine = engine, let player = player else { return }
        player.stop()
        engine.stop()
        engine.connect(player, to: engine.mainMixerNode, format: playFormat)
        forceSpeaker()
        engine.prepare()
        do {
            try engine.start()
            player.play()
            report("引擎設定變更,重新啟動成功:輸出=\(routeName())")
        } catch {
            report("引擎設定變更,重新啟動失敗:\(error.localizedDescription)")
        }
        generation += 1
        if pending > 0 {
            pending = 0
            onPlaying?(false)
        }
    }

    private func ensureRunning() {
        guard let engine = engine, let player = player else { return }
        if !engine.isRunning {
            engine.prepare()
            do {
                try engine.start()
                report("播放時引擎沒有在跑,重新啟動")
            } catch {
                report("播放時引擎沒有在跑,重新啟動失敗:\(error.localizedDescription)")
            }
        }
        if !player.isPlaying {
            player.play()
            report("播放時播放器沒有在播,重新開始")
        }
    }

    private func forceSpeaker() {
        let session = AVAudioSession.sharedInstance()
        let outputs = session.currentRoute.outputs.map { $0.portType }
        guard outputs.allSatisfy({ $0 == .builtInReceiver || $0 == .builtInSpeaker }) else { return }
        do {
            try session.overrideOutputAudioPort(.speaker)
        } catch {
            report("指定喇叭失敗:\(error.localizedDescription)")
        }
    }

    private func routeName() -> String {
        AVAudioSession.sharedInstance().currentRoute.outputs
            .map { $0.portType.rawValue }.joined(separator: "+")
    }

    private func report(_ message: String) {
        DispatchQueue.main.async { [weak self] in self?.onDiagnostic?(message) }
    }

    func stop() {
        guard let engine = engine else { return }
        if let observer = configObserver {
            NotificationCenter.default.removeObserver(observer)
            configObserver = nil
        }
        if let observer = routeObserver {
            NotificationCenter.default.removeObserver(observer)
            routeObserver = nil
        }
        reportedFirstPlayback = false
        engine.inputNode.removeTap(onBus: 0)
        player?.stop()
        engine.stop()
        try? engine.inputNode.setVoiceProcessingEnabled(false)
        self.engine = nil
        player = nil
        converter = nil
        generation += 1
        if pending > 0 {
            pending = 0
            onPlaying?(false)
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func play(_ data: Data) {
        guard let player = player else { return }
        ensureRunning()
        let frames = data.count / 2
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: playFormat,
                                            frameCapacity: AVAudioFrameCount(frames)) else { return }
        buffer.frameLength = AVAudioFrameCount(frames)
        let out = buffer.floatChannelData![0]
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for i in 0..<frames {
                let sample = Int16(bitPattern: UInt16(raw[2 * i]) | UInt16(raw[2 * i + 1]) << 8)
                out[i] = Float(sample) / 32768
            }
        }

        let scheduledGeneration = generation
        pending += 1
        if pending == 1 { onPlaying?(true) }
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self = self, scheduledGeneration == self.generation else { return }
                if !self.reportedFirstPlayback {
                    self.reportedFirstPlayback = true
                    self.report("第一段聲音播完:輸出=\(self.routeName())")
                }
                self.pending -= 1
                if self.pending == 0 { self.onPlaying?(false) }
            }
        }
    }

    func flush() {
        guard let player = player else { return }
        generation += 1
        player.stop()
        player.play()
        if pending > 0 {
            pending = 0
            onPlaying?(false)
        }
    }

    private func sendMic(_ buffer: AVAudioPCMBuffer, mono: AVAudioFormat) {
        guard let converter = converter, let source = buffer.floatChannelData,
              let monoBuffer = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: buffer.frameLength)
        else { return }
        monoBuffer.frameLength = buffer.frameLength
        monoBuffer.floatChannelData![0].update(from: source[0], count: Int(buffer.frameLength))

        let ratio = micFormat.sampleRate / mono.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: micFormat, frameCapacity: capacity) else { return }
        var supplied = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if supplied {
                status.pointee = .noDataNow
                return nil
            }
            supplied = true
            status.pointee = .haveData
            return monoBuffer
        }
        guard error == nil, out.frameLength > 0, let samples = out.int16ChannelData else { return }
        let data = Data(bytes: samples[0], count: Int(out.frameLength) * 2)
        DispatchQueue.main.async { [weak self] in self?.onMic?(data) }
    }
}
