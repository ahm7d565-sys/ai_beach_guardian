package com.example.ai_beach_guardian

import android.content.pm.ActivityInfo
import android.graphics.Bitmap
import android.media.MediaExtractor
import android.media.MediaCodec
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    /** Decoding is slow, so it runs off the main thread, one call at a time. */
    private val worker = Executors.newSingleThreadExecutor()

    /** Apart from [worker], so that an alert never waits for a video frame. */
    private val imageWorker = Executors.newSingleThreadExecutor()

    /** Only touched on [worker]. */
    private var retriever: MediaMetadataRetriever? = null

    /** The fast way to the frames; null when this video needs the retriever. */
    private var reader: FrameReader? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // While monitoring, the screen follows the phone's physical orientation
        // even when the system rotation lock is on: the camera plugin rotates
        // frames by the screen's orientation, so a phone held sideways under a
        // locked portrait screen would feed the models sideways frames.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ai_beach_guardian/orientation")
            .setMethodCallHandler { call, result ->
                if (call.method != "followSensor") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                requestedOrientation = if (call.arguments == true) {
                    ActivityInfo.SCREEN_ORIENTATION_FULL_SENSOR
                } else {
                    ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
                }
                result.success(null)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ai_beach_guardian/image")
            .setMethodCallHandler { call, result ->
                if (call.method != "jpeg") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                imageWorker.execute {
                    try {
                        val value = jpeg(call)
                        runOnUiThread { result.success(value) }
                    } catch (error: Throwable) {
                        runOnUiThread { result.error("image", error.toString(), null) }
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ai_beach_guardian/video")
            .setMethodCallHandler { call, result ->
                if (call.method !in setOf("open", "frame", "close")) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                worker.execute {
                    try {
                        val value = handle(call)
                        runOnUiThread { result.success(value) }
                    } catch (error: Throwable) {
                        runOnUiThread { result.error("video", error.toString(), null) }
                    }
                }
            }
    }

    override fun onDestroy() {
        worker.execute { closeVideo() }
        worker.shutdown()
        imageWorker.shutdown()
        super.onDestroy()
    }

    /** Tightly packed RGBA pixels as JPEG. */
    private fun jpeg(call: MethodCall): ByteArray {
        val bitmap = Bitmap.createBitmap(
            call.argument<Int>("width")!!,
            call.argument<Int>("height")!!,
            Bitmap.Config.ARGB_8888,
        )
        bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(call.argument<ByteArray>("bytes")!!))
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 80, out)
        bitmap.recycle()
        return out.toByteArray()
    }

    private fun handle(call: MethodCall): Any? = when (call.method) {
        "open" -> open(call.argument<String>("path")!!)
        "frame" -> frame(
            call.argument<Number>("timeMs")!!.toLong(),
            call.argument<Number>("maxSide")!!.toInt(),
        )
        else -> {
            closeVideo()
            null
        }
    }

    /** Returns the duration in milliseconds. */
    private fun open(path: String): Long {
        closeVideo()
        val opened = MediaMetadataRetriever()
        opened.setDataSource(path)
        retriever = opened
        reader = try {
            FrameReader(path)
        } catch (error: Throwable) {
            Log.w("FrameReader", "Falling back to the slow decoder", error)
            null
        }
        val declared =
            opened.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
                ?: 0L
        if (declared > 0) return declared
        // A fragmented MP4 (common for web and stock clips) declares no
        // duration, and seeking in it always returns the first frame. Its
        // samples are copied, without decoding, into a normal MP4.
        val copy = try {
            remux(path)
        } catch (error: Exception) {
            null
        }
        if (copy != null) {
            opened.release()
            val indexed = MediaMetadataRetriever()
            indexed.setDataSource(copy)
            retriever = indexed
            val length =
                indexed.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                    ?.toLongOrNull() ?: 0L
            if (length > 0) return length
        }
        return measuredDuration(path)
    }

    /** The video track of [path] rewritten as an indexed MP4 in the cache. */
    private fun remux(path: String): String? {
        val extractor = MediaExtractor()
        val out = File(cacheDir, "test_video_indexed.mp4")
        out.delete()
        var muxer: MediaMuxer? = null
        try {
            extractor.setDataSource(path)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)
                    ?.startsWith("video/") == true
            } ?: return null
            val format = extractor.getTrackFormat(track)
            extractor.selectTrack(track)
            val writer = MediaMuxer(out.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer = writer
            if (format.containsKey(MediaFormat.KEY_ROTATION)) {
                writer.setOrientationHint(format.getInteger(MediaFormat.KEY_ROTATION))
            }
            val target = writer.addTrack(format)
            writer.start()
            val capacity =
                if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                    format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
                } else {
                    8 shl 20
                }
            val buffer = ByteBuffer.allocate(max(capacity, 1 shl 20))
            val info = MediaCodec.BufferInfo()
            while (true) {
                val size = extractor.readSampleData(buffer, 0)
                if (size < 0) break
                val keyFrame = extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0
                info.set(
                    0,
                    size,
                    extractor.sampleTime,
                    if (keyFrame) MediaCodec.BUFFER_FLAG_KEY_FRAME else 0,
                )
                writer.writeSampleData(target, buffer, info)
                if (!extractor.advance()) break
            }
            writer.stop()
            return out.path
        } finally {
            muxer?.release()
            extractor.release()
        }
    }

    /** Time of the last video sample, in milliseconds; reads no pixels. */
    private fun measuredDuration(path: String): Long {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(path)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)
                    ?.startsWith("video/") == true
            } ?: return 0L
            val format = extractor.getTrackFormat(track)
            if (format.containsKey(MediaFormat.KEY_DURATION)) {
                val micros = format.getLong(MediaFormat.KEY_DURATION)
                if (micros > 0) return micros / 1000
            }
            extractor.selectTrack(track)
            var last = 0L
            while (true) {
                val time = extractor.sampleTime
                if (time < 0) break
                last = max(last, time)
                if (!extractor.advance()) break
            }
            return last / 1000
        } finally {
            extractor.release()
        }
    }

    /** Tightly packed RGBA pixels of one frame, already rotated upright. */
    private fun frame(timeMs: Long, maxSide: Int): Map<String, Any>? {
        val source = retriever ?: throw IllegalStateException("No video is open.")
        reader?.let { fast ->
            try {
                fast.frameAt(timeMs, maxSide)?.let { return it }
            } catch (error: Throwable) {
                Log.w("FrameReader", "Falling back to the slow decoder", error)
            }
            fast.close()
            reader = null
        }
        var bitmap = source.getFrameAtTime(timeMs * 1000, MediaMetadataRetriever.OPTION_CLOSEST)
            ?: return null

        val longest = max(bitmap.width, bitmap.height)
        if (longest > maxSide) {
            val scale = maxSide.toDouble() / longest
            bitmap = Bitmap.createScaledBitmap(
                bitmap,
                (bitmap.width * scale).roundToInt(),
                (bitmap.height * scale).roundToInt(),
                true,
            )
        }
        // ARGB_8888 is stored as R, G, B, A in memory.
        if (bitmap.config != Bitmap.Config.ARGB_8888) {
            bitmap = bitmap.copy(Bitmap.Config.ARGB_8888, false)
        }

        val buffer = ByteBuffer.allocate(bitmap.byteCount)
        bitmap.copyPixelsToBuffer(buffer)
        var bytes = buffer.array()
        val rowLength = bitmap.width * 4
        if (bitmap.rowBytes != rowLength) {
            val packed = ByteArray(rowLength * bitmap.height)
            for (row in 0 until bitmap.height) {
                System.arraycopy(bytes, row * bitmap.rowBytes, packed, row * rowLength, rowLength)
            }
            bytes = packed
        }
        return mapOf("bytes" to bytes, "width" to bitmap.width, "height" to bitmap.height)
    }

    private fun closeVideo() {
        reader?.close()
        reader = null
        retriever?.release()
        retriever = null
    }
}
