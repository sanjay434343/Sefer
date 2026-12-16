package com.example.sefer

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import java.util.concurrent.Executors
import kotlin.math.*
import kotlin.random.Random

class StampSynth(context: Context) {
    private val app = context.applicationContext
    private val pool = Executors.newCachedThreadPool()
    private val sampleRate = 44100

    private val vibrator: Vibrator? by lazy {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = app.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vm?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            app.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    fun vibrate(pattern: LongArray) {
        val vib = vibrator ?: return
        if (!vib.hasVibrator() || pattern.isEmpty()) return
        try {
            if (pattern.size == 1) {
                vib.vibrate(VibrationEffect.createOneShot(pattern[0].coerceAtLeast(1L), VibrationEffect.DEFAULT_AMPLITUDE))
            } else {
                // HTML navigator.vibrate([on, off, on, off...]) -> Android VibrationEffect starts with off delay 0
                val timings = LongArray(pattern.size + 1)
                timings[0] = 0L
                for (i in pattern.indices) timings[i + 1] = pattern[i].coerceAtLeast(1L)
                vib.vibrate(VibrationEffect.createWaveform(timings, -1))
            }
        } catch (_: Exception) {
        }
    }

    fun playShutter() = playAsync(0.24) { buf ->
        mixNoise(buf, 0.0, 0.05, 0.5, 2000.0, 2500.0, FilterType.HIGHPASS, 1.0)
        mixOsc(buf, OscType.SINE, 200.0, 50.0, 0.0, 0.14, 0.8, 0.003)
        mixNoise(buf, 0.07, 0.04, 0.4, 3500.0, 3000.0, FilterType.BANDPASS, 2.0)
        mixOsc(buf, OscType.SQUARE, 900.0, 300.0, 0.07, 0.03, 0.15, 0.003)
    }

    fun playZip() = playAsync(0.95) { buf ->
        mixOsc(buf, OscType.SAWTOOTH, 70.0, 330.0, 0.10, 0.80, 0.07, 0.05)
    }

    fun playTick(pitch: Double) = playAsync(0.05) { buf ->
        mixOsc(buf, OscType.SQUARE, pitch, pitch * 0.5, 0.0, 0.018, 0.11, 0.001)
        mixNoise(buf, 0.0, 0.012, 0.25, 5000.0, 3500.0, FilterType.BANDPASS, 3.0)
    }

    fun playRip() = playAsync(0.36) { buf ->
        mixNoise(buf, 0.0, 0.30, 0.7, 900.0, 5200.0, FilterType.BANDPASS, 1.4)
        for (i in 0 until 7) {
            mixNoise(buf, Random.nextDouble(0.0, 0.25), 0.012, 0.5, 3000.0, 3500.0, FilterType.HIGHPASS, 1.0)
        }
        mixOsc(buf, OscType.SAWTOOTH, 320.0, 60.0, 0.0, 0.25, 0.12, 0.003)
    }

    fun playThud(velocity: Double) = playAsync(0.24) { buf ->
        val k = min(0.9, velocity / 1400.0)
        mixOsc(buf, OscType.SINE, 150.0, 40.0, 0.0, 0.20, k, 0.003)
        mixNoise(buf, 0.0, 0.08, min(0.3, velocity / 3000.0), 900.0, 200.0, FilterType.LOWPASS, 1.0)
    }

    fun playDing() = playAsync(0.60) { buf ->
        val freqs = doubleArrayOf(880.0, 1175.0, 1568.0)
        for (i in freqs.indices) {
            val f = freqs[i]
            mixOsc(buf, OscType.TRIANGLE, f, f * 0.99, 0.12 + i * 0.07, 0.28, 0.16, 0.003)
        }
    }

    private enum class OscType { SINE, SQUARE, SAWTOOTH, TRIANGLE }
    private enum class FilterType { LOWPASS, HIGHPASS, BANDPASS }

    private fun playAsync(durationSec: Double, render: (DoubleArray) -> Unit) {
        pool.execute {
            try {
                val len = (sampleRate * durationSec).toInt().coerceAtLeast(1)
                val buf = DoubleArray(len)
                render(buf)
                val pcm = ShortArray(len)
                for (i in 0 until len) {
                    val s = tanh(buf[i] * 0.85)
                    pcm[i] = (s * 32767.0).toInt().coerceIn(-32768, 32767).toShort()
                }
                val track = AudioTrack.Builder()
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    )
                    .setAudioFormat(
                        AudioFormat.Builder()
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setSampleRate(sampleRate)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build()
                    )
                    .setBufferSizeInBytes(pcm.size * 2)
                    .setTransferMode(AudioTrack.MODE_STATIC)
                    .build()
                track.write(pcm, 0, pcm.size)
                track.setNotificationMarkerPosition(pcm.size)
                track.setPlaybackPositionUpdateListener(object : AudioTrack.OnPlaybackPositionUpdateListener {
                    override fun onMarkerReached(t: AudioTrack) {
                        t.release()
                    }
                    override fun onPeriodicNotification(t: AudioTrack) {}
                })
                track.play()
            } catch (_: Exception) {
            }
        }
    }

    private fun mixOsc(
        buf: DoubleArray,
        type: OscType,
        f1: Double,
        f2: Double,
        startSec: Double,
        decaySec: Double,
        vol: Double,
        attackSec: Double
    ) {
        val startIdx = (startSec * sampleRate).toInt()
        val totalSec = attackSec + decaySec
        val count = (totalSec * sampleRate).toInt()
        var phase = 0.0
        for (i in 0 until count) {
            val idx = startIdx + i
            if (idx >= buf.size) break
            val t = i.toDouble() / sampleRate
            val env = if (t < attackSec) {
                (t / attackSec).coerceIn(0.0, 1.0)
            } else {
                val u = (t - attackSec) / decaySec
                vol * 0.0002.pow(u)
            }
            val amp = if (t < attackSec) vol * (t / attackSec) else env
            val freq = f1 * (f2 / f1).pow((t / decaySec).coerceIn(0.0, 1.0))
            phase += freq / sampleRate
            val p = phase - floor(phase)
            val sample = when (type) {
                OscType.SINE -> sin(2.0 * PI * p)
                OscType.SQUARE -> if (p < 0.5) 1.0 else -1.0
                OscType.SAWTOOTH -> 2.0 * p - 1.0
                OscType.TRIANGLE -> 1.0 - 4.0 * abs(p - 0.5)
            }
            buf[idx] += sample * amp
        }
    }

    private fun mixNoise(
        buf: DoubleArray,
        startSec: Double,
        decaySec: Double,
        vol: Double,
        f1: Double,
        f2: Double,
        filterType: FilterType,
        q: Double
    ) {
        val attackSec = 0.004
        val startIdx = (startSec * sampleRate).toInt()
        val count = ((attackSec + decaySec) * sampleRate).toInt()
        var x1 = 0.0; var x2 = 0.0; var y1 = 0.0; var y2 = 0.0
        for (i in 0 until count) {
            val idx = startIdx + i
            if (idx >= buf.size) break
            val t = i.toDouble() / sampleRate
            val amp = if (t < attackSec) {
                vol * (t / attackSec)
            } else {
                val u = (t - attackSec) / decaySec
                vol * 0.0002.pow(u)
            }
            val freq = (f1 * (f2 / f1).pow((t / decaySec).coerceIn(0.0, 1.0))).coerceIn(40.0, sampleRate * 0.45)
            val w0 = 2.0 * PI * freq / sampleRate
            val alpha = sin(w0) / (2.0 * q)
            val cosW0 = cos(w0)
            val a0 = 1.0 + alpha
            val b0: Double; val b1: Double; val b2: Double
            when (filterType) {
                FilterType.LOWPASS -> {
                    b1 = (1.0 - cosW0) / a0; b0 = b1 * 0.5; b2 = b0
                }
                FilterType.HIGHPASS -> {
                    b1 = -(1.0 + cosW0) / a0; b0 = (1.0 + cosW0) * 0.5 / a0; b2 = b0
                }
                FilterType.BANDPASS -> {
                    b0 = alpha / a0; b1 = 0.0; b2 = -alpha / a0
                }
            }
            val a1 = (-2.0 * cosW0) / a0
            val a2 = (1.0 - alpha) / a0
            val x0 = Random.nextDouble(-1.0, 1.0)
            val y0 = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x0; y2 = y1; y1 = y0
            buf[idx] += y0 * amp
        }
    }

    fun close() {
        pool.shutdown()
    }
}
