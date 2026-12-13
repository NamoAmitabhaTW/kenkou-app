package tw.aarontsai.face_mesh

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Matrix
import android.os.SystemClock
import android.util.Log
import androidx.camera.core.ImageProxy
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.framework.image.MPImage
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarker
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarkerResult
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder

internal class PoseFrame(
    val poseCount: Int,
    val landmarks: FloatArray,
    val imageWidth: Int,
    val imageHeight: Int,
    val timestampMs: Long,
    val inferenceMs: Double,
)

internal class PoseLandmarkerService private constructor(
    private val landmarker: PoseLandmarker,
) {
    class ModelMissing(val filename: String) : Exception()

    @Volatile
    var onResult: ((PoseFrame) -> Unit)? = null

    @Volatile
    private var closed = false
    private var lastTimestampMs = -1L

    private val timingLock = Any()
    private val submittedAtNs = LinkedHashMap<Long, Long>()

    @Synchronized
    fun detect(image: ImageProxy) {
        if (closed) {
            image.close()
            return
        }

        val timestampMs = image.imageInfo.timestamp / 1_000_000
        if (timestampMs <= lastTimestampMs) {
            image.close()
            return
        }
        lastTimestampMs = timestampMs

        val rotation = image.imageInfo.rotationDegrees
        val raw = image.use { it.toBitmap() }
        try {
            val input = upright(raw, rotation)
            synchronized(timingLock) {
                if (submittedAtNs.size >= MAX_PENDING_TIMINGS) {
                    val oldest = submittedAtNs.entries.iterator()
                    oldest.next()
                    oldest.remove()
                }
                submittedAtNs[timestampMs] = SystemClock.elapsedRealtimeNanos()
            }
            landmarker.detectAsync(input, timestampMs)
        } catch (e: Exception) {
            synchronized(timingLock) { submittedAtNs.remove(timestampMs) }
            Log.w(TAG, "Pose detectAsync 失敗: $e")
        }
    }

    @Synchronized
    fun close() {
        if (closed) return
        closed = true
        onResult = null
        synchronized(timingLock) { submittedAtNs.clear() }
        landmarker.close()
    }

    private fun upright(bitmap: Bitmap, rotationDegrees: Int): MPImage {
        val rotated = if (rotationDegrees == 0) {
            bitmap
        } else {
            val matrix = Matrix().apply { postRotate(rotationDegrees.toFloat()) }
            Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
        }
        return BitmapImageBuilder(rotated).build()
    }

    private fun handle(result: PoseLandmarkerResult, input: MPImage) {
        val completedAtNs = SystemClock.elapsedRealtimeNanos()
        if (closed) return
        val timestampMs = result.timestampMs()
        val startedAtNs = synchronized(timingLock) {
            submittedAtNs.remove(timestampMs)
        } ?: return

        val people = result.landmarks()
        if (people.any { it.size != LANDMARKS_PER_PERSON }) {
            Log.w(TAG, "PoseLandmarker 回傳的關鍵點數量不是 33")
            return
        }

        val landmarks = FloatArray(people.size * LANDMARKS_PER_PERSON * 4)
        var offset = 0
        people.forEach { person ->
            person.forEach { point ->
                landmarks[offset++] = point.x()
                landmarks[offset++] = point.y()
                landmarks[offset++] = point.visibility().orElse(-1f)
                landmarks[offset++] = point.presence().orElse(-1f)
            }
        }

        if (closed) return
        onResult?.invoke(
            PoseFrame(
                poseCount = people.size,
                landmarks = landmarks,
                imageWidth = input.width,
                imageHeight = input.height,
                timestampMs = timestampMs,
                inferenceMs = (completedAtNs - startedAtNs) / 1_000_000.0,
            )
        )
    }

    companion object {
        private const val TAG = "face_mesh"
        private const val LANDMARKS_PER_PERSON = 33
        private const val MAX_PENDING_TIMINGS = 120

        fun create(context: Context, model: String, numPoses: Int): PoseLandmarkerService {
            val filename = "pose_landmarker_$model.task"
            val buffer = loadModel(context, filename) ?: throw ModelMissing(filename)

            lateinit var service: PoseLandmarkerService
            val options = PoseLandmarker.PoseLandmarkerOptions.builder()
                .setBaseOptions(BaseOptions.builder().setModelAssetBuffer(buffer).build())
                .setRunningMode(RunningMode.LIVE_STREAM)
                .setNumPoses(numPoses)
                .setMinPoseDetectionConfidence(0.5f)
                .setMinPosePresenceConfidence(0.5f)
                .setMinTrackingConfidence(0.5f)
                .setOutputSegmentationMasks(false)
                .setResultListener { result, input -> service.handle(result, input) }
                .setErrorListener { e -> Log.w(TAG, "PoseLandmarker 錯誤: $e") }
                .build()

            service = PoseLandmarkerService(PoseLandmarker.createFromOptions(context, options))
            return service
        }

        private fun loadModel(context: Context, filename: String): ByteBuffer? = try {
            context.assets.open(filename).use { input ->
                val bytes = input.readBytes()
                ByteBuffer.allocateDirect(bytes.size)
                    .order(ByteOrder.nativeOrder())
                    .put(bytes)
                    .apply { rewind() }
            }
        } catch (e: IOException) {
            null
        }
    }
}
