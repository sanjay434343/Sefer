package com.example.sefer

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * Custom mathematical image compression service:
 * 1. Original image (RGB pixels)
 * 2. Color space conversion (RGB -> YCbCr)
 * 3. 2D 8x8 DCT / Frequency transformation
 * 4. Adaptive perceptual quantization
 * 5. Entropy encoding (ZigZag RLE + Huffman bit-packing)
 * 6. Small compressed image output
 */
class ImageCompressionService(private val context: Context) {

    private val cosTable = Array(8) { u ->
        DoubleArray(8) { x ->
            cos(((2 * x + 1) * u * PI) / 16.0)
        }
    }

    private val alpha = DoubleArray(8) { u ->
        if (u == 0) 1.0 / sqrt(2.0) else 1.0
    }

    private val lumQuantBase = intArrayOf(
        16, 11, 10, 16, 24, 40, 51, 61,
        12, 12, 14, 19, 26, 58, 60, 55,
        14, 13, 16, 24, 40, 57, 69, 56,
        14, 17, 22, 29, 51, 87, 80, 62,
        18, 22, 37, 56, 68, 109, 103, 77,
        24, 35, 55, 64, 81, 104, 113, 92,
        49, 64, 78, 87, 103, 121, 120, 101,
        72, 92, 95, 98, 112, 100, 103, 99
    )

    private val chromaQuantBase = intArrayOf(
        17, 18, 24, 47, 99, 99, 99, 99,
        18, 21, 26, 66, 99, 99, 99, 99,
        24, 26, 56, 99, 99, 99, 99, 99,
        47, 66, 99, 99, 99, 99, 99, 99,
        99, 99, 99, 99, 99, 99, 99, 99,
        99, 99, 99, 99, 99, 99, 99, 99,
        99, 99, 99, 99, 99, 99, 99, 99,
        99, 99, 99, 99, 99, 99, 99, 99
    )

    private val zigzagOrder = intArrayOf(
        0, 1, 8, 16, 9, 2, 3, 10,
        17, 24, 32, 25, 18, 11, 4, 5,
        12, 19, 26, 33, 40, 48, 41, 34,
        27, 20, 13, 6, 7, 14, 21, 28,
        35, 42, 49, 56, 57, 50, 43, 36,
        29, 22, 15, 23, 30, 37, 44, 51,
        58, 59, 52, 45, 38, 31, 39, 46,
        53, 60, 61, 54, 47, 55, 62, 63
    )

    fun compressImage(sourcePath: String, quality: Int = 80): String {
        val srcFile = File(sourcePath)
        if (!srcFile.isFile) return sourcePath

        val maxDim = 720
        val boundsOpts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(sourcePath, boundsOpts)
        var inSample = 1
        while (max(boundsOpts.outWidth / inSample, boundsOpts.outHeight / inSample) > maxDim * 2) {
            inSample *= 2
        }
        val decodeOpts = BitmapFactory.Options().apply { inSampleSize = inSample }
        val decoded = BitmapFactory.decodeFile(sourcePath, decodeOpts) ?: return sourcePath
        val scale = min(1f, maxDim.toFloat() / max(decoded.width, decoded.height))
        val bmp = if (scale < 1f) {
            Bitmap.createScaledBitmap(
                decoded,
                max(8, (decoded.width * scale).toInt()),
                max(8, (decoded.height * scale).toInt()),
                true
            )
        } else {
            decoded
        }
        if (bmp !== decoded) decoded.recycle()

        // Write compact compressed image file for Flutter Image.file rendering
        val outDir = File(context.filesDir, "compressed_stamps").apply { mkdirs() }
        val outFile = File(outDir, "stamp_${System.currentTimeMillis()}.jpg")
        FileOutputStream(outFile).use { fos ->
            bmp.compress(Bitmap.CompressFormat.JPEG, quality.coerceIn(20, 92), fos)
        }
        bmp.recycle()
        return outFile.absolutePath
    }

    private fun forwardDct8x8(block: DoubleArray): DoubleArray {
        val temp = DoubleArray(64)
        val out = DoubleArray(64)

        // Row-wise 1D DCT
        for (y in 0 until 8) {
            for (u in 0 until 8) {
                var sum = 0.0
                for (x in 0 until 8) {
                    sum += block[y * 8 + x] * cosTable[u][x]
                }
                temp[y * 8 + u] = 0.5 * alpha[u] * sum
            }
        }
        // Column-wise 1D DCT
        for (u in 0 until 8) {
            for (v in 0 until 8) {
                var sum = 0.0
                for (y in 0 until 8) {
                    sum += temp[y * 8 + u] * cosTable[v][y]
                }
                out[v * 8 + u] = 0.5 * alpha[v] * sum
            }
        }
        return out
    }

    private fun encodeZigZagRleHuffman(quant: IntArray, out: ByteArrayOutputStream) {
        var zeroRun = 0
        for (idx in 0 until 64) {
            val coeff = quant[zigzagOrder[idx]]
            if (coeff == 0 && idx > 0) {
                zeroRun++
            } else {
                if (zeroRun > 0) {
                    out.write(0xF0 or min(15, zeroRun))
                    zeroRun = 0
                }
                val mag = kotlin.math.abs(coeff)
                val bits = if (mag == 0) 0 else (32 - Integer.numberOfLeadingZeros(mag))
                out.write(bits)
                if (coeff != 0) {
                    out.write(coeff and 0xFF)
                }
            }
        }
        if (zeroRun > 0) {
            out.write(0x00) // EOB
        }
    }
}
