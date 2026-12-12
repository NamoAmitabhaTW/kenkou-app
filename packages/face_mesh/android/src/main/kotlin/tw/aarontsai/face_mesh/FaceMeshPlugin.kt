package tw.aarontsai.face_mesh

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.view.Window
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

class FaceMeshPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {

    private lateinit var methodChannel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private val mainHandler = Handler(Looper.getMainLooper())

    private var eventSink: EventChannel.EventSink? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var service: FaceLandmarkerService? = null
    private var poseService: PoseLandmarkerService? = null
    private var running = false
    private var poseScreenWindow: Window? = null
    private var previousKeepScreenOn = false

    private data class StartConfiguration(
        val detect: Boolean = true,
        val mode: String = "face",
        val poseModel: String = "lite",
        val numPoses: Int = 2,
    )

    private var configuration: StartConfiguration? = null
    private var generation = 0L
    private val pendingStarts = mutableListOf<MethodChannel.Result>()

    private var pendingPermission: ((Boolean) -> Unit)? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel = MethodChannel(binding.binaryMessenger, "face_mesh/method")
        methodChannel.setMethodCallHandler(this)

        eventChannel = EventChannel(binding.binaryMessenger, "face_mesh/events")
        eventChannel.setStreamHandler(this)

        binding.platformViewRegistry.registerViewFactory("face_mesh/preview", PreviewViewFactory())
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        stop()
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                val configuration = StartConfiguration(
                    detect = call.argument<Boolean>("detect") ?: true,
                    mode = call.argument<String>("mode") ?: "face",
                    poseModel = call.argument<String>("poseModel") ?: "lite",
                    numPoses = call.argument<Int>("numPoses") ?: 2,
                )
                if (configuration.mode !in setOf("face", "pose") ||
                    configuration.poseModel !in setOf("lite", "full") ||
                    configuration.numPoses <= 0
                ) {
                    result.error("landmarker_failed", "mode、poseModel 或 numPoses 設定無效", null)
                    return
                }
                start(configuration, result)
            }
            "stop" -> {
                stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun start(configuration: StartConfiguration, result: MethodChannel.Result) {
        if (this.configuration == configuration) {
            if (running) result.success(null) else pendingStarts.add(result)
            return
        }
        if (this.configuration != null) stop()

        val activity = activityBinding?.activity
        val owner = activity as? LifecycleOwner
        if (activity == null || owner == null) {
            result.error("camera_failed", "找不到可以綁定相機的畫面", null)
            return
        }

        this.configuration = configuration
        pendingStarts.add(result)
        val token = ++generation
        requestCameraPermission(activity) { granted ->
            if (token != generation) return@requestCameraPermission
            if (!granted) {
                failStart("camera_denied", "使用者未授權相機權限")
                return@requestCameraPermission
            }

            if (configuration.detect) {
                try {
                    if (configuration.mode == "pose") {
                        val service = PoseLandmarkerService.create(
                            activity, configuration.poseModel, configuration.numPoses,
                        )
                        service.onResult = { frame -> emitPose(frame, token) }
                        poseService = service
                        CameraSession.onFrame = service::detect
                    } else {
                        val service = FaceLandmarkerService.create(activity)
                        service.onResult = { frame -> emit(frame, token) }
                        this.service = service
                        CameraSession.onFrame = service::detect
                    }
                } catch (e: PoseLandmarkerService.ModelMissing) {
                    failStart("no_model", "找不到 ${e.filename},請確認 assets 有被打包進去")
                    return@requestCameraPermission
                } catch (e: FaceLandmarkerService.ModelMissing) {
                    failStart("no_model", "找不到 face_landmarker.task,請確認 assets 有被打包進去")
                    return@requestCameraPermission
                } catch (e: Exception) {
                    val name = if (configuration.mode == "pose") "PoseLandmarker" else "FaceLandmarker"
                    failStart("landmarker_failed", "MediaPipe $name 初始化失敗", e.message)
                    return@requestCameraPermission
                }
            } else {
                CameraSession.onFrame = null
            }

            CameraSession.start(activity, owner, analyze = configuration.detect) cameraCompletion@{ error ->
                if (token != generation) return@cameraCompletion
                if (error != null) {
                    failStart("camera_failed", error)
                } else {
                    running = true
                    if (configuration.mode == "pose") setPoseKeepsScreenOn(true)
                    val results = pendingStarts.toList()
                    pendingStarts.clear()
                    results.forEach { it.success(null) }
                }
            }
        }
    }

    private fun failStart(code: String, message: String, details: Any? = null) {
        val results = pendingStarts.toList()
        pendingStarts.clear()
        stop()
        results.forEach { it.error(code, message, details) }
    }

    private fun stop() {
        generation++
        running = false
        setPoseKeepsScreenOn(false)
        configuration = null
        CameraSession.onFrame = null
        CameraSession.stop()
        service?.close()
        service = null
        poseService?.close()
        poseService = null
        val results = pendingStarts.toList()
        pendingStarts.clear()
        results.forEach { it.error("camera_failed", "相機啟動已取消", null) }
    }

    private fun setPoseKeepsScreenOn(enabled: Boolean) {
        check(Looper.myLooper() == Looper.getMainLooper())
        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (enabled) {
            val window = activityBinding?.activity?.window ?: return
            if (poseScreenWindow == null) {
                poseScreenWindow = window
                previousKeepScreenOn = window.attributes.flags and flag != 0
            }
            window.addFlags(flag)
        } else {
            val window = poseScreenWindow ?: return
            if (previousKeepScreenOn) window.addFlags(flag) else window.clearFlags(flag)
            poseScreenWindow = null
        }
    }

    private fun requestCameraPermission(activity: Activity, completion: (Boolean) -> Unit) {
        val permission = Manifest.permission.CAMERA
        if (ContextCompat.checkSelfPermission(activity, permission) == PackageManager.PERMISSION_GRANTED) {
            completion(true)
            return
        }
        if (pendingPermission != null) {
            pendingPermission = completion
            return
        }
        pendingPermission = completion
        ActivityCompat.requestPermissions(activity, arrayOf(permission), CAMERA_REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != CAMERA_REQUEST_CODE) return false
        val completion = pendingPermission ?: return true
        pendingPermission = null
        completion(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        return true
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        stop()
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        pendingPermission = null
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    private fun emit(frame: FaceFrame?, token: Long) {
        mainHandler.post {
            if (token != generation) return@post
            val sink = eventSink ?: return@post

            if (frame == null) {
                sink.success(mapOf("hasFace" to false))
                return@post
            }

            sink.success(
                mapOf(
                    "hasFace" to true,
                    "blendshapes" to frame.blendshapes,
                    "yaw" to frame.yaw,
                    "rollDegrees" to frame.rollDegrees,
                    "mouthOpenRatio" to frame.mouthOpenRatio,
                    "mouthWidthRatio" to frame.mouthWidthRatio,
                    "contour" to frame.contour,
                    "imageWidth" to frame.imageWidth,
                    "imageHeight" to frame.imageHeight,
                )
            )
        }
    }

    private fun emitPose(frame: PoseFrame, token: Long) {
        mainHandler.post {
            if (token != generation) return@post
            val sink = eventSink ?: return@post
            sink.success(
                mapOf(
                    "kind" to "pose",
                    "poseCount" to frame.poseCount,
                    "landmarks" to frame.landmarks,
                    "imageWidth" to frame.imageWidth,
                    "imageHeight" to frame.imageHeight,
                    "timestampMs" to frame.timestampMs,
                    "inferenceMs" to frame.inferenceMs,
                )
            )
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private companion object {
        const val CAMERA_REQUEST_CODE = 0xFACE
    }
}
