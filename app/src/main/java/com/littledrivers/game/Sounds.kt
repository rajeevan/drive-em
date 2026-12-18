package com.littledrivers.game

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Random
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin

/**
 * All sounds are synthesised at start-up (no audio files to ship), written as
 * small WAVs to the cache folder and played through a SoundPool.
 */
class Sounds(context: Context) {
    private val pool = SoundPool.Builder()
        .setMaxStreams(8)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        ).build()
    private val dir = File(context.cacheDir, "sfx").apply { mkdirs() }
    private val rnd = Random()

    private val beep = load("beep", Synth.beepBeep())
    private val quack = load("quack", Synth.quack())
    private val moo = load("moo", Synth.moo())
    private val trumpet = load("trumpet", Synth.trumpet())
    private val boing = load("boing", Synth.boing())
    private val ding = load("ding", Synth.ding())
    private val jingle = load("jingle", Synth.jingle())
    private val engine = load("engine", Synth.engineLoop())
    private val squeal = load("squeal", Synth.brakeSqueal())
    private val reverseBeep = load("reverse", Synth.reverseBeep())
    private var engineStream = 0
    private val horns = intArrayOf(beep, quack, moo, trumpet)
    private var lastHorn = -1

    private fun load(name: String, pcm: ShortArray): Int {
        val f = File(dir, "$name.wav")
        FileOutputStream(f).use { it.write(Synth.wav(pcm)) }
        return pool.load(f.absolutePath, 1)
    }

    /** Random funny horn, never the same one twice in a row. */
    fun horn() {
        var i: Int
        do { i = rnd.nextInt(horns.size) } while (i == lastHorn)
        lastHorn = i
        pool.play(horns[i], 1f, 1f, 2, 0, 1f)
    }

    fun boing(strength: Float) {
        val v = (0.5f + strength / 30f).coerceAtMost(1f)
        pool.play(boing, v, v, 1, 0, 0.9f + rnd.nextFloat() * 0.25f)
    }

    fun star(combo: Int) {
        // pitch climbs a little with quick combos
        pool.play(ding, 0.9f, 0.9f, 1, 0, (1f + 0.06f * (combo % 6)).coerceAtMost(2f))
    }

    fun jingle() { pool.play(jingle, 1f, 1f, 3, 0, 1f) }

    fun brakeSqueal() { pool.play(squeal, 0.55f, 0.55f, 1, 0, 0.95f + rnd.nextFloat() * 0.1f) }
    fun reverseBeep() { pool.play(reverseBeep, 0.45f, 0.45f, 1, 0, 1f) }

    /**
     * Engine note. rpm01: 0 = idle .. 1 = red line; load01 makes it a bit louder
     * when accelerating. SoundPool rate is limited to 0.5..2.
     */
    fun engine(rpm01: Float, load01: Float) {
        if (engineStream == 0) {
            engineStream = pool.play(engine, 0.3f, 0.3f, 0, -1, 0.75f)
            if (engineStream == 0) return
        }
        pool.setRate(engineStream, (0.75f + rpm01 * 1.1f).coerceIn(0.5f, 2f))
        val v = 0.22f + rpm01 * 0.12f + load01 * 0.1f
        pool.setVolume(engineStream, v, v)
    }

    fun pause() {
        if (engineStream != 0) pool.stop(engineStream)
        engineStream = 0
        pool.autoPause()
    }
    fun resume() { pool.autoResume() }
    fun release() { pool.release() }
}

/** Tiny sound synthesiser. All output is 22.05 kHz mono 16-bit. */
object Synth {
    const val RATE = 22050

    private fun buf(seconds: Float) = FloatArray((seconds * RATE).toInt())

    private fun saw(phase: Double) = (2.0 * (phase - Math.floor(phase + 0.5))).toFloat()
    private fun square(phase: Double) = if ((phase - Math.floor(phase)) < 0.5) 1f else -1f
    private fun sine(phase: Double) = sin(2 * PI * phase).toFloat()

    private fun toPcm(f: FloatArray, gain: Float = 0.8f): ShortArray {
        var peak = 1e-6f
        for (v in f) peak = maxOf(peak, kotlin.math.abs(v))
        return ShortArray(f.size) { ((f[it] / peak) * gain * 32767f).toInt().toShort() }
    }

    /** Simple one-pole low-pass to soften harsh waves. */
    private fun lowPass(f: FloatArray, a: Float): FloatArray {
        var y = 0f
        for (i in f.indices) { y += a * (f[i] - y); f[i] = y }
        return f
    }

    private fun env(t: Float, len: Float, attack: Float = 0.01f, release: Float = 0.05f): Float = when {
        t < attack -> t / attack
        t > len - release -> ((len - t) / release).coerceAtLeast(0f)
        else -> 1f
    }

    fun beepBeep(): ShortArray {
        val out = buf(0.55f)
        var p1 = 0.0; var p2 = 0.0
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val on = (t < 0.2f) || (t > 0.28f && t < 0.5f)
            val local = if (t < 0.2f) t else t - 0.28f
            p1 += 415.0 / RATE; p2 += 523.0 / RATE
            out[i] = if (on) (square(p1) + square(p2)) * 0.5f * env(local, 0.2f, 0.01f, 0.03f) else 0f
        }
        return toPcm(lowPass(out, 0.35f))
    }

    fun quack(): ShortArray {
        val out = buf(0.5f)
        var p = 0.0
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val q = if (t < 0.22f) t else t - 0.25f
            if (q < 0f || q > 0.22f) { out[i] = 0f; continue }
            val f = 520.0 - 260.0 * (q / 0.22f)
            p += f / RATE
            // nasal: saw plus its octave, through a bright filter
            out[i] = (saw(p) * 0.7f + square(p * 2) * 0.3f) * env(q, 0.22f, 0.01f, 0.06f)
        }
        return toPcm(lowPass(out, 0.55f))
    }

    fun moo(): ShortArray {
        val len = 1.1f
        val out = buf(len)
        var p = 0.0
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val f = 120.0 + 35.0 * sin(PI * (t / len)) + 3.0 * sin(2 * PI * 5.5 * t)
            p += f / RATE
            out[i] = saw(p) * env(t, len, 0.15f, 0.3f)
        }
        // heavy low-pass + a little "mmm -> ooo" opening
        val soft = lowPass(out, 0.08f)
        return toPcm(soft)
    }

    fun trumpet(): ShortArray {
        val notes = floatArrayOf(392f, 392f, 523f)        // G G C : "ta-ta-taaa!"
        val lens = floatArrayOf(0.12f, 0.12f, 0.45f)
        val total = lens.sum() + 0.08f
        val out = buf(total)
        var idx = 0; var start = 0f; var p = 0.0
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            while (idx < notes.size - 1 && t > start + lens[idx] + 0.03f) { start += lens[idx] + 0.03f; idx++ }
            val local = t - start
            if (local > lens[idx]) { out[i] = 0f; continue }
            val vib = if (idx == 2) 1.0 + 0.01 * sin(2 * PI * 6 * local) else 1.0
            p += notes[idx] * vib / RATE
            out[i] = (saw(p) * 0.6f + square(p) * 0.4f) * env(local, lens[idx], 0.02f, 0.05f)
        }
        return toPcm(lowPass(out, 0.3f))
    }

    fun boing(): ShortArray {
        val len = 0.6f
        val out = buf(len)
        var p = 0.0
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val f = 140.0 + 260.0 * (t / len) + 60.0 * sin(2 * PI * 14 * t) * exp(-3.0 * t)
            p += f / RATE
            out[i] = sine(p) * exp(-4f * t) * env(t, len, 0.005f, 0.05f)
        }
        return toPcm(out)
    }

    fun ding(): ShortArray {
        val notes = floatArrayOf(1046.5f, 1318.5f, 1568f)  // C6 E6 G6
        val step = 0.06f
        val len = 0.6f
        val out = buf(len)
        for ((n, f) in notes.withIndex()) {
            val s = n * step
            for (i in out.indices) {
                val t = i / RATE.toFloat() - s
                if (t < 0f) continue
                val e = exp(-6f * t)
                out[i] += (sine(f.toDouble() * t) + 0.3f * sine(f * 2.0 * t)) * e
            }
        }
        return toPcm(out, 0.7f)
    }

    fun jingle(): ShortArray {
        // C E G C' G C'' : happy fanfare
        val notes = floatArrayOf(523f, 659f, 784f, 1046f, 784f, 1046f)
        val lens = floatArrayOf(0.12f, 0.12f, 0.12f, 0.24f, 0.12f, 0.5f)
        val out = buf(lens.sum() + 0.4f)
        var start = 0f
        for ((n, f) in notes.withIndex()) {
            for (i in out.indices) {
                val t = i / RATE.toFloat() - start
                if (t < 0f || t > lens[n] + 0.35f) continue
                val e = exp(-5f * t) * minOf(1f, t / 0.005f)
                out[i] += (square(f.toDouble() * t) * 0.3f + sine(f.toDouble() * t)) * e
            }
            start += lens[n]
        }
        return toPcm(lowPass(out, 0.5f), 0.7f)
    }

    /**
     * One second loop of a four-cylinder car engine at idle: a train of firing
     * pulses (each a short, damped low "thump" through two body resonances) with
     * slight per-pulse variation, a little intake noise, and heavy low-pass
     * filtering. 30 pulses per second; the loop length is a whole number of
     * pulses so it repeats without a click. Pitch is raised in the game with the
     * playback rate, which moves the firing rate and the resonances together,
     * like a real engine revving.
     */
    fun engineLoop(): ShortArray {
        val out = buf(1f)
        val n = out.size
        val pulses = 30
        val per = n / pulses
        val rnd = Random(3)
        val amp = FloatArray(pulses) { 0.8f + rnd.nextFloat() * 0.4f }
        for (k in 0 until pulses) {
            val start = k * per
            for (i in 0 until per * 2) { // pulses overlap their neighbour a little
                val idx = (start + i) % n
                val t = i / RATE.toFloat()
                val e = exp(-t * 55f)
                val v = (sin(2 * PI * 95.0 * t).toFloat() * 0.7f +
                        sin(2 * PI * 190.0 * t).toFloat() * 0.35f +
                        sin(2 * PI * 47.0 * t).toFloat() * 0.6f) * e * amp[k]
                out[idx] += v
            }
        }
        // intake / exhaust hiss: low-passed noise, then made loop-safe by cross-fading the ends
        val noise = FloatArray(n) { rnd.nextFloat() * 2f - 1f }
        lowPass(noise, 0.05f)
        for (i in 0 until n) out[i] += noise[i] * 0.6f
        val fade = 400
        for (i in 0 until fade) {
            val w = i / fade.toFloat()
            out[i] = out[i] * w + out[n - fade + i] * (1f - w)
        }
        val trimmed = out.copyOf(n - fade)
        val mean = trimmed.average().toFloat()
        for (i in trimmed.indices) trimmed[i] -= mean // no DC offset
        return toPcm(lowPass(trimmed, 0.18f), 0.75f)
    }

    /** Short rubbery tyre squeak. */
    fun brakeSqueal(): ShortArray {
        val len = 0.45f
        val out = buf(len)
        var p = 0.0
        val rnd = Random(5)
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val f = 1500.0 - 300.0 * (t / len) + 40.0 * sin(2 * PI * 23 * t)
            p += f / RATE
            out[i] = (sine(p) * 0.7f + (rnd.nextFloat() - 0.5f) * 0.25f) * env(t, len, 0.02f, 0.15f)
        }
        return toPcm(lowPass(out, 0.5f), 0.6f)
    }

    /** Truck-style reversing beep. */
    fun reverseBeep(): ShortArray {
        val len = 0.28f
        val out = buf(len)
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            out[i] = (sine(1050.0 * t) * 0.8f + square(1050.0 * t) * 0.2f) * env(t, len, 0.01f, 0.03f)
        }
        return toPcm(lowPass(out, 0.6f), 0.6f)
    }

    fun wav(pcm: ShortArray): ByteArray {
        val dataLen = pcm.size * 2
        val b = ByteBuffer.allocate(44 + dataLen).order(ByteOrder.LITTLE_ENDIAN)
        b.put("RIFF".toByteArray()); b.putInt(36 + dataLen); b.put("WAVE".toByteArray())
        b.put("fmt ".toByteArray()); b.putInt(16); b.putShort(1); b.putShort(1)
        b.putInt(RATE); b.putInt(RATE * 2); b.putShort(2); b.putShort(16)
        b.put("data".toByteArray()); b.putInt(dataLen)
        for (s in pcm) b.putShort(s)
        return b.array()
    }
}
