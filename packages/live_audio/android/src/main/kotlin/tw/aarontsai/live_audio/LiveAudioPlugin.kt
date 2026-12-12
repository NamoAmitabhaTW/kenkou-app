package tw.aarontsai.live_audio

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class LiveAudioPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {

    private lateinit var channel: MethodChannel
    private lateinit var micChannel: EventChannel
    private lateinit var playbackChannel: EventChannel
    private lateinit var diagnosticChannel: EventChannel
    private lateinit var engine: LiveAudioEngine
    private val mainHandler = Handler(Looper.getMainLooper())

    private var micSink: EventChannel.EventSink? = null
    private var playbackSink: EventChannel.EventSink? = null
    private var diagnosticSink: EventChannel.EventSink? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        engine = LiveAudioEngine(
            binding.applicationContext,
            onMic = { pcm -> mainHandler.post { micSink?.success(pcm) } },
            onPlaying = { playing -> mainHandler.post { playbackSink?.success(playing) } },
        )
        channel = MethodChannel(binding.binaryMessenger, "live_audio/method")
        channel.setMethodCallHandler(this)
        micChannel = EventChannel(binding.binaryMessenger, "live_audio/mic")
        micChannel.setStreamHandler(sinkHandler { micSink = it })
        playbackChannel = EventChannel(binding.binaryMessenger, "live_audio/playback")
        playbackChannel.setStreamHandler(sinkHandler { playbackSink = it })
        diagnosticChannel = EventChannel(binding.binaryMessenger, "live_audio/diagnostics")
        diagnosticChannel.setStreamHandler(sinkHandler { diagnosticSink = it })
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        engine.stop()
        channel.setMethodCallHandler(null)
        micChannel.setStreamHandler(null)
        playbackChannel.setStreamHandler(null)
        diagnosticChannel.setStreamHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                try {
                    val echoCancel = call.argument<Boolean>("echoCancel") ?: true
                    engine.start(echoCancel)
                    diagnosticSink?.success("啟動:通話模式、喇叭、回音消除=$echoCancel")
                    result.success(null)
                } catch (e: Exception) {
                    result.error("start_failed", e.message, null)
                }
            }
            "play" -> {
                (call.arguments as? ByteArray)?.let { engine.play(it) }
                result.success(null)
            }
            "flush" -> {
                engine.flush()
                result.success(null)
            }
            "stop" -> {
                engine.stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun sinkHandler(set: (EventChannel.EventSink?) -> Unit) =
        object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) = set(events)
            override fun onCancel(arguments: Any?) = set(null)
        }
}
