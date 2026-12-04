package com.altloo.altloo_edu

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Shader
import android.graphics.SurfaceTexture
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import java.io.File
import java.nio.ByteBuffer

/**
 * بيبني فيديو mp4 من صور الطالب على الموبايل نفسه: عنوان + حركة زووم/بان + انتقالات + موسيقى.
 * مش بيستخدم أي API أو إنترنت.
 */
class SlideshowEncoder(
    private val context: Context,
    private val imagePaths: List<String>,
    private val outFile: File,
    private val title: String,
    private val subtitle: String,
    private val totalSeconds: Int,
    private val size: Int = 720,
    private val fps: Int = 24
) {
    private val width = size
    private val height = size

    private var codec: MediaCodec? = null
    private var muxer: MediaMuxer? = null
    private var videoTrack = -1
    private var audioTrack = -1
    private var muxerStarted = false
    private var videoFormat: MediaFormat? = null
    private val bufferInfo = MediaCodec.BufferInfo()

    private var extractor: MediaExtractor? = null
    private var audioSamples: MutableList<Pair<ByteArray, Long>> = mutableListOf()
    private var audioCursor = 0

    private var bitmaps: List<Bitmap> = emptyList()
    private val titlePaint = TextPaint(Paint.ANTI_ALIAS_FLAG)
    private val subPaint = TextPaint(Paint.ANTI_ALIAS_FLAG)
    private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val imgPaint = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)

    private val titleSec = 2.6f
    private val fadeSec = 0.7f

    fun encode(): String {
        prepareBitmaps()
        prepareAudio()
        try {
            startEncoder()
            render()
            finish()
        } finally {
            releaseAll()
        }
        return outFile.absolutePath
    }

    // ---------- تحضير الصور ----------
    private fun prepareBitmaps() {
        val list = ArrayList<Bitmap>()
        for (p in imagePaths) {
            val f = File(p)
            if (!f.exists()) continue
            val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(p, opts)
            var sample = 1
            val maxSide = maxOf(opts.outWidth, opts.outHeight)
            while (maxSide / sample > size * 2) sample *= 2
            val o2 = BitmapFactory.Options().apply { inSampleSize = sample }
            val bmp = BitmapFactory.decodeFile(p, o2) ?: continue
            list.add(bmp)
        }
        if (list.isEmpty()) throw IllegalStateException("no images")
        bitmaps = list
    }

    // ---------- تحضير الموسيقى (AAC جاهز من assets) ----------
    private fun prepareAudio() {
        try {
            val music = File(context.cacheDir, "altloo_music.m4a")
            if (!music.exists() || music.length() < 1000L) {
                context.assets.open("flutter_assets/assets/music.m4a").use { input ->
                    music.outputStream().use { out -> input.copyTo(out) }
                }
            }
            val ex = MediaExtractor()
            ex.setDataSource(music.absolutePath)
            var track = -1
            for (i in 0 until ex.trackCount) {
                val f = ex.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    track = i
                    break
                }
            }
            if (track < 0) return
            ex.selectTrack(track)
            extractor = ex
            storedAudioFormat = ex.getTrackFormat(track)
            val bufSize = 64 * 1024
            val buf = ByteBuffer.allocate(bufSize)
            var loopOffset = 0L
            var lastPts = 0L
            val targetUs = totalSeconds * 1_000_000L
            var guard = 0
            while (lastPts < targetUs && guard < 200000) {
                guard++
                buf.clear()
                val sz = ex.readSampleData(buf, 0)
                if (sz < 0) {
                    // لفّ الملف من الأول
                    ex.seekTo(0, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                    loopOffset = lastPts + 1
                    continue
                }
                val pts = ex.sampleTime
                if (pts < 0) {
                    ex.advance(); continue
                }
                val data = ByteArray(sz)
                buf.position(0)
                buf.get(data, 0, sz)
                val realPts = loopOffset + pts
                audioSamples.add(Pair(data, realPts))
                lastPts = realPts
                ex.advance()
            }
        } catch (_: Throwable) {
            audioSamples = mutableListOf()
        }
    }

    // ---------- المشفّر ----------
    private fun startEncoder() {
        val format = MediaFormat.createVideoFormat("video/avc", width, height)
        format.setInteger(MediaFormat.KEY_COLOR_FORMAT,
            MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
        format.setInteger(MediaFormat.KEY_BIT_RATE, 4_000_000)
        format.setInteger(MediaFormat.KEY_FRAME_RATE, fps)
        format.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        val c = MediaCodec.createEncoderByType("video/avc")
        c.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        codec = c
        val m = MediaMuxer(outFile.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        muxer = m
        c.start()
    }

    private fun addTracksAndStart(fmt: MediaFormat) {
        val m = muxer ?: return
        videoFormat = fmt
        videoTrack = m.addTrack(fmt)
        if (audioSamples.isNotEmpty()) {
            val a = MediaFormat.createAudioFormat("audio/mp4a-latm", 44100, 1)
            a.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 64 * 1024)
            // بنستخدم فورمات الصوت من الملف الأصلي لو متاح
            audioTrack = try {
                m.addTrack(storedAudioFormat ?: a)
            } catch (_: Throwable) {
                -1
            }
        }
        m.start()
        muxerStarted = true
    }

    private var storedAudioFormat: MediaFormat? = null

    private fun drainVideo(endOfStream: Boolean) {
        val c = codec ?: return
        while (true) {
            val idx = c.dequeueOutputBuffer(bufferInfo, if (endOfStream) 10000 else 0)
            when {
                idx == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                    if (!endOfStream) return
                }
                idx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    addTracksAndStart(c.outputFormat)
                }
                idx == MediaCodec.INFO_OUTPUT_BUFFERS_CHANGED -> {
                    // مش محتاجين نعمل حاجة
                }
                idx >= 0 -> {
                    val buf = c.getOutputBuffer(idx)
                    if (buf != null && bufferInfo.size > 0 && muxerStarted && videoTrack >= 0) {
                        buf.position(bufferInfo.offset)
                        buf.limit(bufferInfo.offset + bufferInfo.size)
                        if (bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                            muxer?.writeSampleData(videoTrack, buf, bufferInfo)
                        }
                    }
                    c.releaseOutputBuffer(idx, false)
                    if (bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }
            }
        }
    }

    private fun writeAudioUpTo(ptsUs: Long) {
        val m = muxer ?: return
        if (!muxerStarted || audioTrack < 0) return
        while (audioCursor < audioSamples.size) {
            val (data, pts) = audioSamples[audioCursor]
            if (pts > ptsUs) return
            val bb = ByteBuffer.wrap(data)
            val info = MediaCodec.BufferInfo()
            info.set(0, data.size, pts, MediaCodec.BUFFER_FLAG_KEY_FRAME)
            try {
                m.writeSampleData(audioTrack, bb, info)
            } catch (_: Throwable) {
                return
            }
            audioCursor++
        }
    }

    // ---------- الرسم ----------
    private fun render() {
        val c = codec ?: return
        val surface = c.createInputSurface()
        val n = bitmaps.size
        val totalFrames = (totalSeconds * fps).coerceIn(fps * 3, fps * 120)
        val titleFrames = (titleSec * fps).toInt()
        val restFrames = (totalFrames - titleFrames).coerceAtLeast(fps)
        val perImage = (restFrames / n).coerceAtLeast(1)
        val fadeFrames = (fadeSec * fps).toInt().coerceAtMost(perImage / 3)
        val startNs = System.nanoTime()
        for (frame in 0 until totalFrames) {
            val target = startNs + (frame.toLong() * 1_000_000_000L / fps)
            var canvas: Canvas? = null
            try {
                canvas = surface.lockCanvas(null)
            } catch (_: Throwable) {
                canvas = null
            }
            if (canvas == null) {
                try {
                    canvas = surface.lockHardwareCanvas()
                } catch (_: Throwable) {
                    canvas = null
                }
            }
            if (canvas != null) {
                if (frame < titleFrames) {
                    drawTitle(canvas, frame.toFloat() / titleFrames)
                } else {
                    val idx = ((frame - titleFrames) / perImage).coerceIn(0, n - 1)
                    val local = (frame - titleFrames) - idx * perImage
                    val p = local.toFloat() / perImage
                    drawImage(canvas, idx, p)
                    if (idx < n - 1 && local >= perImage - fadeFrames && fadeFrames > 0) {
                        val a = (local - (perImage - fadeFrames)).toFloat() / fadeFrames
                        drawImage(canvas, idx + 1, 0f, alpha = a, clear = false)
                    }
                }
                surface.unlockCanvasAndPost(canvas)
            }
            drainVideo(false)
            writeAudioUpTo((frame.toLong() * 1_000_000L) / fps)
            val now = System.nanoTime()
            val sleepNs = target - now
            if (sleepNs > 1_000_000L) {
                try {
                    Thread.sleep(sleepNs / 1_000_000L)
                } catch (_: InterruptedException) {
                }
            }
        }
        surface.release()
        c.signalEndOfInputStream()
        drainVideo(true)
        writeAudioUpTo(Long.MAX_VALUE)
    }

    private fun drawTitle(canvas: Canvas, p: Float) {
        bgPaint.shader = LinearGradient(0f, 0f, width.toFloat(), height.toFloat(),
            Color.parseColor("#FFF9EC"), Color.parseColor("#EFD9A0"), Shader.TileMode.CLAMP)
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), bgPaint)
        var alpha = 1f
        if (p < 0.18f) alpha = p / 0.18f
        if (p > 0.88f) alpha = (1f - p) / 0.12f
        val a = (alpha.coerceIn(0f, 1f) * 255).toInt()

        titlePaint.color = Color.parseColor("#7A5A0E")
        titlePaint.alpha = a
        titlePaint.textSize = size * 0.095f
        titlePaint.isFakeBoldText = true
        titlePaint.textAlign = Paint.Align.CENTER

        val tLayout = layoutOf(title.ifBlank { "منصة التلو" }, titlePaint, (width * 0.86f).toInt())
        val tTop = (height / 2f - tLayout.height)
        canvas.save()
        canvas.translate((width - tLayout.width) / 2f, tTop)
        tLayout.draw(canvas)
        canvas.restore()

        if (subtitle.isNotBlank()) {
            subPaint.color = Color.parseColor("#5A4512")
            subPaint.alpha = (a * 0.9f).toInt()
            subPaint.textSize = size * 0.048f
            val sLayout = layoutOf(subtitle, subPaint, (width * 0.8f).toInt())
            canvas.save()
            canvas.translate((width - sLayout.width) / 2f, tTop + tLayout.height + size * 0.03f)
            sLayout.draw(canvas)
            canvas.restore()
        }
    }

    private fun layoutOf(text: String, paint: TextPaint, w: Int): StaticLayout {
        return StaticLayout.Builder.obtain(text, 0, text.length, paint, w)
            .setAlignment(Layout.Alignment.ALIGN_CENTER)
            .setTextDirection(TextDirectionHeuristics.RTL)
            .setLineSpacing(0f, 1.15f)
            .setIncludePad(false)
            .build()
    }

    private fun drawImage(canvas: Canvas, idx: Int, p: Float, alpha: Float = 1f, clear: Boolean = true) {
        val bmp = bitmaps[idx]
        if (clear) canvas.drawColor(Color.parseColor("#111111"))
        val zoomIn = idx % 2 == 0
        val z0 = if (zoomIn) 1.0f else 1.12f
        val z1 = if (zoomIn) 1.12f else 1.0f
        val zoom = z0 + (z1 - z0) * p
        val sw = (bmp.width / zoom)
        val sh = (bmp.height / zoom)
        // تأكد إن النسبة تغطي المربع
        val ratio = width.toFloat() / height
        var cw = sw
        var ch = sh
        if (cw / ch > ratio) cw = ch * ratio else ch = cw / ratio
        // حركة بسيطة
        val dx = (bmp.width - cw) * (0.3f + 0.4f * p)
        val dy = (bmp.height - ch) / 2f
        val src = Rect(
            dx.toInt().coerceIn(0, (bmp.width - cw).toInt().coerceAtLeast(0)),
            dy.toInt().coerceIn(0, (bmp.height - ch).toInt().coerceAtLeast(0)),
            0, 0
        )
        val srcRect = Rect(src.left, src.top,
            (src.left + cw).toInt().coerceAtMost(bmp.width),
            (src.top + ch).toInt().coerceAtMost(bmp.height))
        val dst = Rect(0, 0, width, height)
        imgPaint.alpha = (alpha.coerceIn(0f, 1f) * 255).toInt()
        canvas.drawBitmap(bmp, srcRect, dst, imgPaint)
        imgPaint.alpha = 255
    }

    private fun finish() {
        try {
            codec?.stop()
        } catch (_: Throwable) {
        }
        try {
            if (muxerStarted) muxer?.stop()
        } catch (_: Throwable) {
        }
    }

    private fun releaseAll() {
        try {
            codec?.release()
        } catch (_: Throwable) {
        }
        codec = null
        try {
            muxer?.release()
        } catch (_: Throwable) {
        }
        muxer = null
        try {
            extractor?.release()
        } catch (_: Throwable) {
        }
        extractor = null
        for (b in bitmaps) {
            try {
                b.recycle()
            } catch (_: Throwable) {
            }
        }
        bitmaps = emptyList()
    }
}
