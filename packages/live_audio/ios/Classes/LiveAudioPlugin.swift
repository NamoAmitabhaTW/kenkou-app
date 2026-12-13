import Flutter
import UIKit

public class LiveAudioPlugin: NSObject, FlutterPlugin {

    private let engine = LiveAudioEngine()
    private let micHandler = SinkHandler()
    private let playbackHandler = SinkHandler()
    private let diagnosticHandler = SinkHandler()

    public static func register(with registrar: FlutterPluginRegistrar) {
        let instance = LiveAudioPlugin()
        let channel = FlutterMethodChannel(name: "live_audio/method",
                                           binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(instance, channel: channel)
        FlutterEventChannel(name: "live_audio/mic", binaryMessenger: registrar.messenger())
            .setStreamHandler(instance.micHandler)
        FlutterEventChannel(name: "live_audio/playback", binaryMessenger: registrar.messenger())
            .setStreamHandler(instance.playbackHandler)
        FlutterEventChannel(name: "live_audio/diagnostics", binaryMessenger: registrar.messenger())
            .setStreamHandler(instance.diagnosticHandler)

        instance.engine.onMic = { [weak instance] data in
            instance?.micHandler.sink?(FlutterStandardTypedData(bytes: data))
        }
        instance.engine.onPlaying = { [weak instance] playing in
            instance?.playbackHandler.sink?(playing)
        }
        instance.engine.onDiagnostic = { [weak instance] message in
            instance?.diagnosticHandler.sink?(message)
        }
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "start":
            let args = call.arguments as? [String: Any]
            let echoCancel = (args?["echoCancel"] as? Bool) ?? true
            do {
                try engine.start(echoCancel: echoCancel)
                result(nil)
            } catch {
                result(FlutterError(code: "start_failed", message: error.localizedDescription,
                                    details: nil))
            }

        case "play":
            if let data = call.arguments as? FlutterStandardTypedData {
                engine.play(data.data)
            }
            result(nil)

        case "flush":
            engine.flush()
            result(nil)

        case "stop":
            engine.stop()
            result(nil)

        default:
            result(FlutterMethodNotImplemented)
        }
    }
}

private final class SinkHandler: NSObject, FlutterStreamHandler {
    var sink: FlutterEventSink?

    func onListen(withArguments arguments: Any?,
                  eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        sink = events
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        sink = nil
        return nil
    }
}
