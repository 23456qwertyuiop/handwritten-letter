package com.handwrittenletter.handwritten_letter

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors

/**
 * Native Android H.264 MP4 encoder backed by MediaCodec + MediaMuxer.
 */
class VideoEncoderHandler : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "com.handwrittenletter/video_encoder"
        private const val MIME_TYPE = MediaFormat.MIMETYPE_VIDEO_AVC
        private const val TIMEOUT_US = 10_000L

        fun register(messenger: BinaryMessenger) {
            val channel = MethodChannel(messenger, CHANNEL_NAME)
            channel.setMethodCallHandler(VideoEncoderHandler())
        }
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var codec: MediaCodec? = null
    private var muxer: MediaMuxer? = null
    private var trackIndex = -1
    private var muxerStarted = false
    private var width = 0
    private var height = 0
    private var fps = 30
    private var outputPath: String? = null
    private var usePlanar = false

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                val w = call.argument<Int>("width")
                val h = call.argument<Int>("height")
                val f = call.argument<Int>("fps")
                val path = call.argument<String>("outputPath")
                if (w == null || h == null || f == null || path == null) {
                    result.error("INVALID_ARGS", "Missing start arguments", null)
                    return
                }
                executor.execute { startEncoder(w, h, f, path, result) }
            }

            "appendFrame" -> {
                val rgba = call.argument<ByteArray>("rgba")
                val frameIndex = call.argument<Int>("frameIndex")
                if (rgba == null || frameIndex == null) {
                    result.error("INVALID_ARGS", "Missing frame arguments", null)
                    return
                }
                executor.execute { appendFrame(rgba, frameIndex, result) }
            }

            "finish" -> {
                executor.execute { finishEncoder(result) }
            }

            "cancel" -> {
                executor.execute {
                    releaseResources()
                    mainHandler.post { result.success(null) }
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun startEncoder(
        w: Int,
        h: Int,
        f: Int,
        path: String,
        result: MethodChannel.Result
    ) {
        releaseResources()
        try {
            val outFile = File(path)
            if (outFile.exists()) outFile.delete()

            val encoder = MediaCodec.createEncoderByType(MIME_TYPE)
            val colorFormat = selectColorFormat(encoder)
            usePlanar = (colorFormat == MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Planar)

            val format = MediaFormat.createVideoFormat(MIME_TYPE, w, h).apply {
                setInteger(MediaFormat.KEY_COLOR_FORMAT, colorFormat)
                setInteger(MediaFormat.KEY_BIT_RATE, w * h * 6)
                setInteger(MediaFormat.KEY_FRAME_RATE, f)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
            }

            encoder.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            encoder.start()

            val mediaMuxer = MediaMuxer(path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

            codec = encoder
            muxer = mediaMuxer
            width = w
            height = h
            fps = f
            outputPath = path
            trackIndex = -1
            muxerStarted = false

            mainHandler.post { result.success(null) }
        } catch (e: Exception) {
            releaseResources()
            mainHandler.post { result.error("ENCODER_START", e.message, null) }
        }
    }

    private fun selectColorFormat(encoder: MediaCodec): Int {
        val caps = encoder.codecInfo.getCapabilitiesForType(MIME_TYPE)
        val formats = caps.colorFormats
        return when {
            formats.contains(MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420SemiPlanar) ->
                MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420SemiPlanar
            formats.contains(MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Planar) ->
                MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Planar
            else -> MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible
        }
    }

    private fun appendFrame(rgba: ByteArray, frameIndex: Int, result: MethodChannel.Result) {
        val encoder = codec
        if (encoder == null) {
            mainHandler.post { result.error("NOT_STARTED", "Encoder not started", null) }
            return
        }
        try {
            val yuv = rgbaToYuv420(rgba, width, height, usePlanar)
            var inputIndex = -1
            while (inputIndex < 0) {
                inputIndex = encoder.dequeueInputBuffer(TIMEOUT_US)
                if (inputIndex < 0) {
                    drainEncoder(encoder, endOfStream = false)
                }
            }

            val inputBuffer: ByteBuffer? = encoder.getInputBuffer(inputIndex)
            inputBuffer?.clear()
            inputBuffer?.put(yuv)

            val ptsUs = frameIndex.toLong() * 1_000_000L / fps.toLong()
            encoder.queueInputBuffer(inputIndex, 0, yuv.size, ptsUs, 0)
            drainEncoder(encoder, endOfStream = false)

            mainHandler.post { result.success(null) }
        } catch (e: Exception) {
            mainHandler.post { result.error("APPEND_FAILED", e.message, null) }
        }
    }

    private fun finishEncoder(result: MethodChannel.Result) {
        val encoder = codec
        val path = outputPath
        if (encoder == null || path == null) {
            mainHandler.post { result.error("NOT_STARTED", "Encoder not started", null) }
            return
        }
        try {
            var inputIndex = -1
            while (inputIndex < 0) {
                inputIndex = encoder.dequeueInputBuffer(TIMEOUT_US)
                if (inputIndex < 0) {
                    drainEncoder(encoder, endOfStream = false)
                }
            }
            encoder.queueInputBuffer(
                inputIndex,
                0,
                0,
                0,
                MediaCodec.BUFFER_FLAG_END_OF_STREAM
            )
            drainEncoder(encoder, endOfStream = true)
            releaseResources()
            mainHandler.post { result.success(path) }
        } catch (e: Exception) {
            releaseResources()
            mainHandler.post { result.error("FINISH_FAILED", e.message, null) }
        }
    }

    private fun drainEncoder(encoder: MediaCodec, endOfStream: Boolean) {
        val bufferInfo = MediaCodec.BufferInfo()
        val mediaMuxer = muxer ?: return

        while (true) {
            val outputIndex = encoder.dequeueOutputBuffer(bufferInfo, TIMEOUT_US)
            when {
                outputIndex == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                    if (!endOfStream) break
                }

                outputIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    if (!muxerStarted) {
                        trackIndex = mediaMuxer.addTrack(encoder.outputFormat)
                        mediaMuxer.start()
                        muxerStarted = true
                    }
                }

                outputIndex >= 0 -> {
                    val encodedData = encoder.getOutputBuffer(outputIndex)
                    if (encodedData != null &&
                        (bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 &&
                        bufferInfo.size > 0 &&
                        muxerStarted
                    ) {
                        encodedData.position(bufferInfo.offset)
                        encodedData.limit(bufferInfo.offset + bufferInfo.size)
                        mediaMuxer.writeSampleData(trackIndex, encodedData, bufferInfo)
                    }
                    encoder.releaseOutputBuffer(outputIndex, false)
                    if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                        break
                    }
                }
            }
        }
    }

    private fun rgbaToYuv420(rgba: ByteArray, w: Int, h: Int, planar: Boolean): ByteArray {
        val frameSize = w * h
        val yuv = ByteArray(frameSize * 3 / 2)
        var yIndex = 0
        var uvIndex = frameSize
        var uIndex = frameSize
        var vIndex = frameSize + frameSize / 4

        for (j in 0 until h) {
            for (i in 0 until w) {
                val idx = (j * w + i) * 4
                val r = rgba[idx].toInt() and 0xFF
                val g = rgba[idx + 1].toInt() and 0xFF
                val b = rgba[idx + 2].toInt() and 0xFF

                val y = ((66 * r + 129 * g + 25 * b + 128) shr 8) + 16
                yuv[yIndex++] = y.coerceIn(0, 255).toByte()

                if ((j and 1) == 0 && (i and 1) == 0) {
                    val u = ((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128
                    val v = ((112 * r - 94 * g - 18 * b + 128) shr 8) + 128
                    val uByte = u.coerceIn(0, 255).toByte()
                    val vByte = v.coerceIn(0, 255).toByte()
                    if (planar) {
                        yuv[uIndex++] = uByte
                        yuv[vIndex++] = vByte
                    } else {
                        yuv[uvIndex++] = uByte
                        yuv[uvIndex++] = vByte
                    }
                }
            }
        }
        return yuv
    }

    private fun releaseResources() {
        try {
            codec?.stop()
        } catch (_: Exception) {
        }
        try {
            codec?.release()
        } catch (_: Exception) {
        }
        try {
            if (muxerStarted) {
                muxer?.stop()
            }
        } catch (_: Exception) {
        }
        try {
            muxer?.release()
        } catch (_: Exception) {
        }
        codec = null
        muxer = null
        muxerStarted = false
        trackIndex = -1
    }
}
