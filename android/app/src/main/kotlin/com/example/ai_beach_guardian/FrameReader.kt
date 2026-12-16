package com.example.ai_beach_guardian

import android.graphics.ImageFormat
import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Decodes a video front to back, so that each frame costs only the frames since
 * the last one. MediaMetadataRetriever starts over from the previous key frame
 * on every call, which takes a second or more in clips with few of them.
 *
 * Throws on anything it cannot handle; the caller then uses the retriever.
 */
class FrameReader(path: String) {
    private val extractor = MediaExtractor()
    private val codec: MediaCodec
    private val rotation: Int
    private val info = MediaCodec.BufferInfo()
    private var inputDone = false
    private var outputDone = false

    /** The latest frame read, and the time of the latest one decoded. */
    private var last: Map<String, Any>? = null
    private var lastUs = -1L

    init {
        var created: MediaCodec? = null
        try {
            extractor.setDataSource(path)
            val track = (0 until extractor.trackCount).first {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)
                    ?.startsWith("video/") == true
            }
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            rotation = format.intOr(MediaFormat.KEY_ROTATION, 0)
            format.setInteger(
                MediaFormat.KEY_COLOR_FORMAT,
                MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible,
            )
            val decoder = MediaCodec.createDecoderByType(
                format.getString(MediaFormat.KEY_MIME)!!,
            )
            created = decoder
            decoder.configure(format, null, null, 0)
            decoder.start()
            codec = decoder
        } catch (error: Throwable) {
            created?.release()
            extractor.release()
            throw error
        }
    }

    /** The frame shown at [timeMs], upright, its longest side at most [maxSide]. */
    fun frameAt(timeMs: Long, maxSide: Int): Map<String, Any>? {
        val target = timeMs * 1000
        if (target < lastUs) {
            extractor.seekTo(0, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            codec.flush()
            inputDone = false
            outputDone = false
            lastUs = -1
        }
        val deadline = System.nanoTime() + 5_000_000_000
        while (!outputDone && lastUs < target) {
            if (System.nanoTime() > deadline) throw IllegalStateException("The decoder stalled.")
            feed()
            val index = codec.dequeueOutputBuffer(info, 10_000)
            if (index < 0) continue
            try {
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                if (info.size > 0) {
                    lastUs = info.presentationTimeUs
                    // Frames on the way there are decoded but not converted.
                    if (lastUs >= target) {
                        val image = codec.getOutputImage(index)
                            ?: throw IllegalStateException("No readable picture.")
                        last = image.use { convert(it, maxSide) }
                    }
                }
            } finally {
                codec.releaseOutputBuffer(index, false)
            }
        }
        return last
    }

    private fun feed() {
        while (!inputDone) {
            val index = codec.dequeueInputBuffer(0)
            if (index < 0) return
            val size = extractor.readSampleData(codec.getInputBuffer(index)!!, 0)
            if (size < 0) {
                codec.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                inputDone = true
            } else {
                codec.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
                extractor.advance()
            }
        }
    }

    private fun bytesOf(plane: Image.Plane): ByteArray =
        ByteArray(plane.buffer.remaining()).also { plane.buffer.get(it) }

    /** Scaled, rotated upright, and packed as RGBA. */
    private fun convert(image: Image, maxSide: Int): Map<String, Any> {
        if (image.format != ImageFormat.YUV_420_888) {
            throw IllegalStateException("Unsupported picture format ${image.format}.")
        }
        val crop = image.cropRect
        val scale = min(1.0, maxSide.toDouble() / max(crop.width(), crop.height()))
        val width = max(1, (crop.width() * scale).roundToInt())
        val height = max(1, (crop.height() * scale).roundToInt())

        val (yPlane, uPlane, vPlane) = image.planes
        val ys = bytesOf(yPlane)
        val us = bytesOf(uPlane)
        val vs = bytesOf(vPlane)

        val format = codec.outputFormat
        val full = format.intOr(MediaFormat.KEY_COLOR_RANGE, MediaFormat.COLOR_RANGE_LIMITED) ==
            MediaFormat.COLOR_RANGE_FULL
        val hd = when (format.intOr(MediaFormat.KEY_COLOR_STANDARD, 0)) {
            MediaFormat.COLOR_STANDARD_BT601_PAL, MediaFormat.COLOR_STANDARD_BT601_NTSC -> false
            MediaFormat.COLOR_STANDARD_BT709, MediaFormat.COLOR_STANDARD_BT2020 -> true
            else -> max(crop.width(), crop.height()) >= 1280
        }
        // YCbCr to RGB in 1/1024 steps.
        val chroma = if (full) 1.0 else 255.0 / 224.0
        val yScale = ((if (full) 1.0 else 255.0 / 219.0) * 1024).roundToInt()
        val yBase = if (full) 0 else 16
        val rv = ((if (hd) 1.5748 else 1.402) * chroma * 1024).roundToInt()
        val gu = ((if (hd) 0.1873 else 0.3441) * chroma * 1024).roundToInt()
        val gv = ((if (hd) 0.4681 else 0.7141) * chroma * 1024).roundToInt()
        val bu = ((if (hd) 1.8556 else 1.772) * chroma * 1024).roundToInt()

        val swap = rotation == 90 || rotation == 270
        val outWidth = if (swap) height else width
        val outHeight = if (swap) width else height
        val out = ByteArray(4 * outWidth * outHeight)

        // Four source samples per pixel, averaged, so that scaling down does
        // not alias.
        fun source(start: Int, size: Int, at: Double) =
            start + min(size - 1, (at / scale).toInt())
        val x0 = IntArray(width) { source(crop.left, crop.width(), it + 0.25) }
        val x1 = IntArray(width) { source(crop.left, crop.width(), it + 0.75) }
        for (row in 0 until height) {
            val top = source(crop.top, crop.height(), row + 0.25)
            val yTop = top * yPlane.rowStride
            val yBottom = source(crop.top, crop.height(), row + 0.75) * yPlane.rowStride
            val uRow = (top shr 1) * uPlane.rowStride
            val vRow = (top shr 1) * vPlane.rowStride
            for (col in 0 until width) {
                val a = x0[col] * yPlane.pixelStride
                val b = x1[col] * yPlane.pixelStride
                val luma = ((ys[yTop + a].toInt() and 255) + (ys[yTop + b].toInt() and 255) +
                    (ys[yBottom + a].toInt() and 255) + (ys[yBottom + b].toInt() and 255)) shr 2
                val half = x0[col] shr 1
                val cb = (us[uRow + half * uPlane.pixelStride].toInt() and 255) - 128
                val cr = (vs[vRow + half * vPlane.pixelStride].toInt() and 255) - 128
                val y = (luma - yBase) * yScale + 512

                val at = 4 * when (rotation) {
                    90 -> col * outWidth + (outWidth - 1 - row)
                    180 -> (outHeight - 1 - row) * outWidth + (outWidth - 1 - col)
                    270 -> (outHeight - 1 - col) * outWidth + row
                    else -> row * outWidth + col
                }
                out[at] = ((y + rv * cr) shr 10).coerceIn(0, 255).toByte()
                out[at + 1] = ((y - gu * cb - gv * cr) shr 10).coerceIn(0, 255).toByte()
                out[at + 2] = ((y + bu * cb) shr 10).coerceIn(0, 255).toByte()
                out[at + 3] = -1
            }
        }
        return mapOf("bytes" to out, "width" to outWidth, "height" to outHeight)
    }

    fun close() {
        codec.release()
        extractor.release()
    }

    private fun MediaFormat.intOr(key: String, default: Int): Int =
        if (containsKey(key)) getInteger(key) else default
}
