package com.littledrivers.game

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import java.util.Random
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.tanh

/** RBJ biquad filter (band-pass with 0 dB peak, low-pass or high-pass). */
class Biquad private constructor(private val b0: Float, private val b1: Float, private val b2: Float, private val a1: Float, private val a2: Float) {
    private var x1 = 0f; private var x2 = 0f; private var y1 = 0f; private var y2 = 0f

    fun process(x: Float): Float {
        val y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x; y2 = y1; y1 = y
        return y
    }

    companion object {
        private fun make(rate: Int, f: Double, q: Double, kind: Int): Biquad {
            val w = 2 * PI * f / rate
            val alpha = sin(w) / (2 * q)
            val c = cos(w)
            val a0 = 1 + alpha
            return when (kind) {
                0 -> Biquad((alpha / a0).toFloat(), 0f, (-alpha / a0).toFloat(), (-2 * c / a0).toFloat(), ((1 - alpha) / a0).toFloat())
                1 -> Biquad(((1 - c) / 2 / a0).toFloat(), ((1 - c) / a0).toFloat(), ((1 - c) / 2 / a0).toFloat(), (-2 * c / a0).toFloat(), ((1 - alpha) / a0).toFloat())
                else -> Biquad(((1 + c) / 2 / a0).toFloat(), (-(1 + c) / a0).toFloat(), ((1 + c) / 2 / a0).toFloat(), (-2 * c / a0).toFloat(), ((1 - alpha) / a0).toFloat())
            }
        }
        fun bandPass(rate: Int, f: Double, q: Double) = make(rate, f, q, 0)
        fun lowPass(rate: Int, f: Double, q: Double = 0.707) = make(rate, f, q, 1)
        fun highPass(rate: Int, f: Double, q: Double = 0.707) = make(rate, f, q, 2)
    }
}

/**
 * A small engine simulator. Instead of looping a recording, it fires each
 * cylinder in turn: every firing is a short pressure pulse that rings the
 * exhaust and body resonances (fixed band-pass filters), like a real engine.
 * As revs rise the pulses come faster but the resonances stay put, which is
 * what makes a real engine sound like it is revving rather than a tape
 * speeding up. Continuous, so there is no loop point and no click.
 */
class EngineModel(private val kind: EngineSound, private val rate: Int = 22050) {
    private class Profile(
        val idleRpm: Float, val maxRpm: Float, val firingsPerRev: Float,
        val pattern: FloatArray, val res: Array<DoubleArray>, // (freq, q, gain)
        val drive: Float, val clatter: Float, val intake: Float, val gain: Float,
    )

    private val profile = when (kind) {
        EngineSound.FAMILY -> Profile(850f, 6200f, 2f, floatArrayOf(1f, 0.92f, 0.97f, 0.9f),
            arrayOf(doubleArrayOf(95.0, 1.6, 1.0), doubleArrayOf(240.0, 2.5, 0.55), doubleArrayOf(620.0, 3.0, 0.22), doubleArrayOf(1500.0, 4.0, 0.06)),
            drive = 1.6f, clatter = 0f, intake = 0.05f, gain = 3.2f)
        EngineSound.SPORTS -> Profile(950f, 7400f, 4f, floatArrayOf(1f, 0.55f, 0.85f, 0.6f, 0.95f, 0.5f, 0.8f, 0.65f),
            arrayOf(doubleArrayOf(70.0, 1.4, 1.0), doubleArrayOf(160.0, 2.2, 0.7), doubleArrayOf(420.0, 3.0, 0.3), doubleArrayOf(1100.0, 4.0, 0.08)),
            drive = 2.6f, clatter = 0f, intake = 0.07f, gain = 2.2f)
        EngineSound.TRUCK -> Profile(600f, 2600f, 3f, floatArrayOf(1f, 0.85f, 0.95f, 0.8f, 0.9f, 0.88f),
            arrayOf(doubleArrayOf(60.0, 1.3, 1.0), doubleArrayOf(150.0, 2.0, 0.6), doubleArrayOf(900.0, 2.0, 0.25), doubleArrayOf(2400.0, 3.0, 0.12)),
            drive = 2.0f, clatter = 0.5f, intake = 0.04f, gain = 2.6f)
        EngineSound.PUTT -> Profile(500f, 2400f, 1f, floatArrayOf(1f, 0.8f),
            arrayOf(doubleArrayOf(130.0, 3.0, 1.0), doubleArrayOf(390.0, 4.0, 0.4)),
            drive = 1.2f, clatter = 0f, intake = 0.02f, gain = 7f)
        EngineSound.ELECTRIC -> Profile(0f, 1f, 1f, floatArrayOf(1f), arrayOf(), 1f, 0f, 0f, 1.2f)
    }

    private val res = profile.res.map { Biquad.bandPass(rate, it[0], it[1]) }
    private val resGain = profile.res.map { it[2].toFloat() }
    private val intakeBp = Biquad.bandPass(rate, 900.0, 0.9)
    private val clatterHp = Biquad.highPass(rate, 1800.0)
    private val outLp = Biquad.lowPass(rate, 3200.0)
    private val dcBlock = Biquad.highPass(rate, 25.0)
    private val rnd = Random(1)

    // smoothed controls
    private var rpm01 = 0f; private var load = 0f; private var vol = 0f
    @Volatile var targetRpm01 = 0f
    @Volatile var targetLoad = 0f
    @Volatile var targetVolume = 0.5f

    private var phase = 0.0
    private var firing = 0
    private var pulse = 0f        // current pulse envelope
    private var clat = 0f
    private var whine = 0.0

    fun render(out: FloatArray, n: Int) {
        val p = profile
        val k = 1f - kotlin.math.exp(-1f / (rate * 0.06f)) // ~60 ms smoothing
        for (i in 0 until n) {
            rpm01 += (targetRpm01 - rpm01) * k
            load += (targetLoad - load) * k
            vol += (targetVolume - vol) * k
            var s: Float
            if (kind == EngineSound.ELECTRIC) {
                val f = 90.0 + rpm01 * 900.0
                whine += f / rate
                if (whine > 1e6) whine -= 1e6
                val w = 2 * PI * whine
                s = (sin(w) * 0.5 + sin(2 * w) * 0.22 + sin(3.01 * w) * 0.08).toFloat() * (0.35f + 0.65f * rpm01)
                s += (rnd.nextFloat() - 0.5f) * 0.02f
            } else {
                val rpm = p.idleRpm + (p.maxRpm - p.idleRpm) * rpm01
                val fire = rpm / 60.0 * p.firingsPerRev
                // a little irregularity at idle, like a real engine
                val jitter = 1.0 + (rnd.nextFloat() - 0.5) * 0.04 * (1f - rpm01)
                phase += fire * jitter / rate
                if (phase >= 1.0) {
                    phase -= 1.0
                    firing = (firing + 1) % p.pattern.size
                    pulse = p.pattern[firing] * (0.55f + 0.45f * load) * (0.92f + rnd.nextFloat() * 0.16f)
                    clat = p.clatter
                }
                // excitation: a sharp pulse with a bit of noise, decaying in ~1.5 ms
                val ex = pulse * (1f + (rnd.nextFloat() - 0.5f) * 0.6f)
                pulse *= 0.9f
                var r = 0f
                for (j in res.indices) r += res[j].process(ex) * resGain[j]
                // diesel clatter and intake roar
                val noise = rnd.nextFloat() * 2f - 1f
                r += clatterHp.process(noise * clat) * 0.6f
                clat *= 0.93f
                r += intakeBp.process(noise) * p.intake * (0.3f + load) * (0.4f + rpm01)
                s = tanh(r * p.drive) // exhaust saturation: warmer, punchier
            }
            s = dcBlock.process(outLp.process(s))
            out[i] = s * vol * p.gain
        }
    }
}

/** Streams an [EngineModel] to the speaker on its own thread. */
class EnginePlayer(private val settings: Settings) {
    private val rate = 22050
    @Volatile private var running = false
    private var thread: Thread? = null
    @Volatile private var rpm = 0f
    @Volatile private var load = 0f
    @Volatile private var volume = 0f

    fun set(rpm01: Float, load01: Float, vol: Float) { rpm = rpm01; load = load01; volume = vol }

    fun start() {
        if (running) return
        running = true
        thread = Thread({ loop() }, "engine").apply { priority = Thread.MAX_PRIORITY; start() }
    }

    fun stop() {
        running = false
        thread?.join(500)
        thread = null
    }

    private fun loop() {
        val minBuf = AudioTrack.getMinBufferSize(rate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val track = AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            .setAudioFormat(AudioFormat.Builder().setSampleRate(rate).setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
            .setBufferSizeInBytes(maxOf(minBuf, 4096))
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()
        val block = 512
        val f = FloatArray(block)
        val pcm = ShortArray(block)
        var kind = settings.engineSound
        var model = EngineModel(kind, rate)
        track.play()
        try {
            while (running) {
                if (settings.engineSound != kind) { kind = settings.engineSound; model = EngineModel(kind, rate) }
                model.targetRpm01 = rpm; model.targetLoad = load; model.targetVolume = volume
                model.render(f, block)
                for (i in 0 until block) pcm[i] = (f[i].coerceIn(-1f, 1f) * 32000f).toInt().toShort()
                track.write(pcm, 0, block)
            }
        } finally {
            track.stop()
            track.release()
        }
    }
}

/** Renders a few seconds of an engine revving up and down (for previews and tests). */
fun renderEngineDemo(kind: EngineSound, seconds: Float = 6f, rate: Int = 22050): FloatArray {
    val m = EngineModel(kind, rate)
    val n = (seconds * rate).toInt()
    val out = FloatArray(n)
    val block = 256
    var i = 0
    while (i < n) {
        val t = i / rate.toFloat() / seconds
        // idle, rev up through the gears, then ease off
        val rpm = when {
            t < 0.15f -> 0f
            t < 0.75f -> { val g = ((t - 0.15f) / 0.6f * 3f); (g - g.toInt()) * 0.7f + 0.25f * g.toInt() / 3f }
            else -> 0.3f * (1f - (t - 0.75f) / 0.25f)
        }
        m.targetRpm01 = rpm; m.targetLoad = if (t in 0.15f..0.75f) 1f else 0f; m.targetVolume = 0.8f
        val len = minOf(block, n - i)
        val tmp = FloatArray(len)
        m.render(tmp, len)
        System.arraycopy(tmp, 0, out, i, len)
        i += len
    }
    return out
}
