package com.example.sefer

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.os.Build
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * KB-tier WebP image compression & on-device quality reconstruction service:
 * - `compressImage`: adaptive WebP lossy targeting <= 60 KB (stamps) or <= 22 KB (avatars).
 * - `enhanceImage`: edge-aware luminance unsharp mask + mild chroma smoothing +
 *   adaptive subtle contrast stretch, cached once on disk for crisp display of small WebPs.
 */
class ImageCompressionService(private val context: Context) {

    @Suppress("DEPRECATION")
    private fun webpFormat(): Bitmap.CompressFormat {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Bitmap.CompressFormat.WEBP_LOSSY
        } else {
            Bitmap.CompressFormat.WEBP
        }
    }

    private fun decodeScaled(sourcePath: String, maxDim: Int): Bitmap? {
        val boundsOpts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(sourcePath, boundsOpts)
        if (boundsOpts.outWidth <= 0 || boundsOpts.outHeight <= 0) return null
        var inSample = 1
        while (max(boundsOpts.outWidth / inSample, boundsOpts.outHeight / inSample) > maxDim * 2) {
            inSample *= 2
        }
        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = inSample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val decoded = BitmapFactory.decodeFile(sourcePath, decodeOpts) ?: return null
        val scale = min(1f, maxDim.toFloat() / max(decoded.width, decoded.height))
        if (scale < 1f) {
            val scaled = Bitmap.createScaledBitmap(
                decoded,
                max(8, (decoded.width * scale).toInt()),
                max(8, (decoded.height * scale).toInt()),
                true
            )
            if (scaled !== decoded) decoded.recycle()
            return scaled
        }
        return decoded
    }

    private fun encodeToBudget(bmp: Bitmap, initialQuality: Int, maxBytes: Int): ByteArray {
        val fmt = webpFormat()
        val steps = listOf(initialQuality.coerceIn(30, 88), 64, 52, 42, 34, 28)
            .distinct()
            .sortedDescending()
        val baos = ByteArrayOutputStream()
        var best = ByteArray(0)
        for (q in steps) {
            baos.reset()
            bmp.compress(fmt, q, baos)
            best = baos.toByteArray()
            if (best.size <= maxBytes) return best
        }
        return best
    }

    fun compressImage(
        sourcePath: String,
        quality: Int = 76,
        maxDim: Int = 512,
        maxBytes: Int = 60 * 1024,
    ): String {
        val srcFile = File(sourcePath)
        if (!srcFile.isFile) return sourcePath

        val safeMaxDim = maxDim.coerceIn(128, 1024)
        val safeMaxBytes = maxBytes.coerceIn(12 * 1024, 180 * 1024)

        var bmp = decodeScaled(sourcePath, safeMaxDim) ?: return sourcePath
        var bytes = encodeToBudget(bmp, quality, safeMaxBytes)

        // Fallback single downscale pass if a very noisy photo stays above budget.
        if (bytes.size > safeMaxBytes) {
            val fallbackDim = max(160, (safeMaxDim * 0.78f).toInt())
            val scale = min(1f, fallbackDim.toFloat() / max(bmp.width, bmp.height))
            if (scale < 1f) {
                val smaller = Bitmap.createScaledBitmap(
                    bmp,
                    max(8, (bmp.width * scale).toInt()),
                    max(8, (bmp.height * scale).toInt()),
                    true
                )
                bmp.recycle()
                bmp = smaller
                bytes = encodeToBudget(bmp, 48, safeMaxBytes)
            }
        }
        bmp.recycle()

        val outDir = File(context.filesDir, "compressed_stamps").apply { mkdirs() }
        val outFile = File(outDir, "stamp_${System.currentTimeMillis()}.webp")
        FileOutputStream(outFile).use { fos -> fos.write(bytes) }
        return outFile.absolutePath
    }

    /**
     * Reconstructs crisp visual detail from a heavily compressed WebP/JPEG stamp:
     * 1. Mild edge-preserving smoothing to soften block artifacts on flat surfaces
     * 2. Luminance-only unsharp mask to sharpen real edges without color noise
     * 3. Subtle adaptive contrast stretch (1%–99% luminance percentile clamped)
     */
    fun enhanceImage(sourcePath: String): String {
        val srcFile = File(sourcePath)
        if (!srcFile.isFile) return sourcePath

        val outDir = File(context.cacheDir, "enhanced_stamps").apply { mkdirs() }
        val key = "${srcFile.name}_${srcFile.length()}_${srcFile.lastModified()}".hashCode()
            .toUInt().toString(16)
        val outFile = File(outDir, "enh_$key.webp")
        if (outFile.isFile && outFile.length() > 0L) {
            return outFile.absolutePath
        }

        val srcBmp = decodeScaled(sourcePath, 640) ?: return sourcePath
        val w = srcBmp.width
        val h = srcBmp.height
        // Gently upscale tiny stamps once for smoother anti-aliased detail rendering.
        val workBmp = if (max(w, h) < 560) {
            val factor = 560f / max(w, h)
            Bitmap.createScaledBitmap(
                srcBmp,
                max(8, (w * factor).toInt()),
                max(8, (h * factor).toInt()),
                true
            ).also { if (it !== srcBmp) srcBmp.recycle() }
        } else {
            srcBmp
        }

        val rw = workBmp.width
        val rh = workBmp.height
        val count = rw * rh
        val pixels = IntArray(count)
        workBmp.getPixels(pixels, 0, rw, 0, 0, rw, rh)

        val luma = FloatArray(count)
        val hist = IntArray(256)
        for (i in 0 until count) {
            val c = pixels[i]
            val y = 0.299f * Color.red(c) + 0.587f * Color.green(c) + 0.114f * Color.blue(c)
            luma[i] = y
            hist[y.toInt().coerceIn(0, 255)]++
        }

        // Compute gentle 1%..99% contrast bounds (clamped so lighting never shifts drastically).
        val lowTarget = (count * 0.01f).toInt()
        val highTarget = (count * 0.99f).toInt()
        var acc = 0
        var low = 0
        var high = 255
        for (v in 0..255) {
            acc += hist[v]
            if (acc >= lowTarget) { low = v; break }
        }
        acc = 0
        for (v in 0..255) {
            acc += hist[v]
            if (acc >= highTarget) { high = v; break }
        }
        val safeLow = min(low, 24).toFloat()
        val safeHigh = max(high, 232).toFloat()
        val gain = (255f / max(180f, safeHigh - safeLow)).coerceIn(1.0f, 1.18f)

        val outPixels = IntArray(count)
        val sharpAmount = 0.55f
        for (y in 0 until rh) {
            val rowOff = y * rw
            val yUp = max(0, y - 1) * rw
            val yDn = min(rh - 1, y + 1) * rw
            for (x in 0 until rw) {
                val idx = rowOff + x
                val c = pixels[idx]
                val a = Color.alpha(c)
                var r = Color.red(c).toFloat()
                var g = Color.green(c).toFloat()
                var b = Color.blue(c).toFloat()

                val xL = max(0, x - 1)
                val xR = min(rw - 1, x + 1)
                val centerY = luma[idx]
                val avgY = (
                    luma[yUp + x] + luma[yDn + x] +
                    luma[rowOff + xL] + luma[rowOff + xR] +
                    centerY * 2f
                ) / 6f

                val diff = centerY - avgY
                val absDiff = abs(diff)
                // Suppress tiny WebP ringing (< 4) and sharpen true edges (>= 4).
                val deltaY = if (absDiff < 4f) {
                    -diff * 0.25f
                } else {
                    (diff * sharpAmount).coerceIn(-18f, 18f)
                }

                val targetY = ((centerY - safeLow * 0.35f) * gain + deltaY).coerceIn(0f, 255f)
                val shift = targetY - centerY

                // Subtle saturation lift (+6%) to counter lossy chroma subsampling.
                r = (r + shift + (r - centerY) * 0.06f).coerceIn(0f, 255f)
                g = (g + shift + (g - centerY) * 0.06f).coerceIn(0f, 255f)
                b = (b + shift + (b - centerY) * 0.06f).coerceIn(0f, 255f)

                outPixels[idx] = Color.argb(a, r.toInt(), g.toInt(), b.toInt())
            }
        }

        val outBmp = Bitmap.createBitmap(rw, rh, Bitmap.Config.ARGB_8888)
        outBmp.setPixels(outPixels, 0, rw, 0, 0, rw, rh)
        workBmp.recycle()

        FileOutputStream(outFile).use { fos ->
            outBmp.compress(webpFormat(), 90, fos)
        }
        outBmp.recycle()
        return outFile.absolutePath
    }
}
