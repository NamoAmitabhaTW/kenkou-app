package tw.aarontsai.live_audio

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

class LiveAudioEngine(
    context: Context,
    private val onMic: (ByteArray) -> Unit,
    private val onPlaying: (Boolean) -> Unit,
) {
    companion object {
        private const val IN_RATE = 16000
        private const val OUT_RATE = 24000
        private const val MIC_CHUNK_BYTES = IN_RATE * 2 * 20 / 1000
    }

    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val queue = LinkedBlockingQueue<ByteArray>()

    private var record: AudioRecord? = null
    private var track: AudioTrack? = null
    private var echoCanceler: AcousticEchoCanceler? = null
    private var noiseSuppressor: NoiseSuppressor? = null
    private var micThread: Thread? = null
    private var playThread: Thread? = null
    private var previousMode = AudioManager.MODE_NORMAL

    @Volatile private var running = false
    @Volatile private var generation = 0

    @SuppressLint("MissingPermission")
    fun start(echoCancel: Boolean) {
        if (running) return

        previousMode = audioManager.mode
        audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
        routeToSpeaker(true)

        val source = if (echoCancel) {
            MediaRecorder.AudioSource.VOICE_COMMUNICATION
        } else {
            MediaRecorder.AudioSource.MIC
        }
        val inMin = AudioRecord.getMinBufferSize(
            IN_RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val rec = AudioRecord(source, IN_RATE, AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT, maxOf(inMin, IN_RATE * 2 / 5))
        if (rec.state != AudioRecord.STATE_INITIALIZED) {
            rec.release()
            restoreRouting()
            throw IllegalStateException("麥克風開不起來")
        }
        if (echoCancel && AcousticEchoCanceler.isAvailable()) {
            echoCanceler = AcousticEchoCanceler.create(rec.audioSessionId)?.apply { enabled = true }
        }
        if (NoiseSuppressor.isAvailable()) {
            noiseSuppressor = NoiseSuppressor.create(rec.audioSessionId)?.apply { enabled = true }
        }

        val outMin = AudioTrack.getMinBufferSize(
            OUT_RATE, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val trk = AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build())
            .setAudioFormat(AudioFormat.Builder()
                .setSampleRate(OUT_RATE)
                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .build())
            .setBufferSizeInBytes(maxOf(outMin, OUT_RATE * 2 / 5))
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()

        record = rec
        track = trk
        running = true
        rec.startRecording()
        trk.play()
        micThread = thread(name = "live-audio-mic") { readMic(rec) }
        playThread = thread(name = "live-audio-play") { playLoop(trk) }
    }

    fun stop() {
        if (!running) return
        running = false
        micThread?.join(500)
        playThread?.join(500)
        micThread = null
        playThread = null
        queue.clear()

        record?.run {
            stop()
            release()
        }
        record = null
        track?.run {
            pause()
            flush()
            stop()
            release()
        }
        track = null
        echoCanceler?.release()
        echoCanceler = null
        noiseSuppressor?.release()
        noiseSuppressor = null

        restoreRouting()
        onPlaying(false)
    }

    fun play(pcm: ByteArray) {
        if (running) queue.offer(pcm)
    }

    fun flush() {
        if (!running) return
        queue.clear()
        track?.run {
            pause()
            flush()
            play()
        }
        generation++
        onPlaying(false)
    }

    private fun readMic(rec: AudioRecord) {
        val buffer = ByteArray(MIC_CHUNK_BYTES)
        while (running) {
            val n = rec.read(buffer, 0, buffer.size)
            if (n > 0) onMic(buffer.copyOf(n))
        }
    }

    private fun playLoop(trk: AudioTrack) {
        var seen = generation
        var playing = false
        var writtenFrames = 0L
        var baseHead = headPosition(trk)
        while (running) {
            if (seen != generation) {
                seen = generation
                writtenFrames = 0L
                baseHead = headPosition(trk)
                playing = false
            }
            val chunk = queue.poll(30, TimeUnit.MILLISECONDS)
            if (chunk != null) {
                if (!playing) {
                    playing = true
                    onPlaying(true)
                }
                var offset = 0
                while (offset < chunk.size && running && seen == generation) {
                    val n = trk.write(chunk, offset, chunk.size - offset)
                    if (n <= 0) break
                    offset += n
                }
                writtenFrames += chunk.size / 2
            } else if (playing && headPosition(trk) - baseHead >= writtenFrames) {
                playing = false
                onPlaying(false)
            }
        }
    }

    private fun headPosition(trk: AudioTrack): Long =
        trk.playbackHeadPosition.toLong() and 0xffffffffL

    private fun routeToSpeaker(on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (on) {
                audioManager.availableCommunicationDevices
                    .firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                    ?.let { audioManager.setCommunicationDevice(it) }
            } else {
                audioManager.clearCommunicationDevice()
            }
        } else {
            @Suppress("DEPRECATION")
            audioManager.isSpeakerphoneOn = on
        }
    }

    private fun restoreRouting() {
        routeToSpeaker(false)
        audioManager.mode = previousMode
    }
}
