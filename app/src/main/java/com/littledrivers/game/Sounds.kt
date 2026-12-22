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
class Sounds(context: Context, private val settings: Settings) {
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
    private val enginePlayer = EnginePlayer(settings)
    private val squeal = load("squeal", Synth.brakeSqueal())
    private val whoosh = load("whoosh", Synth.whoosh())
    private val heartPop = load("heart", Synth.heartBurst())
    private val balloonPop = load("pop", Synth.balloonPop())
    private val splash = load("splash", Synth.splash())
    private val wash = load("wash", Synth.wash())
    private val wheee = load("wheee", Synth.slideWhistle())
    private val thud = load("thud", Synth.landThud())
    private val cluck = load("cluck", Synth.cluck())
    private val siren = load("siren", Synth.siren())
    private val caughtTune = load("caught", Synth.caughtFanfare())
    private val music = Zone.entries.associateWith { load("music_${it.name.lowercase()}", Music.render(it)) }
    private var musicStream = 0
    private var musicZone: Zone? = null
    private var musicLevel = 0f
    private val reverseBeep = load("reverse", Synth.reverseBeep())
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
        fx(horns[i], 1f, 2, 1f)
    }

    fun boing(strength: Float) {
        fx(boing, (0.5f + strength / 30f).coerceAtMost(1f), 1, 0.9f + rnd.nextFloat() * 0.25f)
    }

    fun star(combo: Int) {
        // pitch climbs a little with quick combos
        fx(ding, 0.9f, 1, (1f + 0.06f * (combo % 6)).coerceAtMost(2f))
    }

    fun jingle() { fx(jingle, 1f, 3, 1f) }

    private fun fx(id: Int, vol: Float, priority: Int, rate: Float) {
        val v = vol * settings.effectsVolume
        if (v > 0.001f) pool.play(id, v, v, priority, 0, rate)
    }

    fun boost() = fx(whoosh, 0.9f, 2, 1f)
    fun heart() = fx(heartPop, 1f, 2, 0.95f + rnd.nextFloat() * 0.1f)
    fun balloon() = fx(balloonPop, 0.9f, 2, 0.9f + rnd.nextFloat() * 0.25f)
    fun paint() = fx(splash, 0.9f, 2, 0.9f + rnd.nextFloat() * 0.2f)
    fun carWash() = fx(wash, 0.9f, 2, 1f)
    fun wheee() = fx(wheee, 0.9f, 2, 1f)
    fun land() = fx(thud, 0.8f, 1, 1f)
    fun duck() = fx(quack, 0.7f, 1, 1.1f + rnd.nextFloat() * 0.2f)
    fun chicken() = fx(cluck, 0.7f, 1, 0.95f + rnd.nextFloat() * 0.15f)
    fun siren() = fx(siren, 0.8f, 3, 1f)
    fun caught() = fx(caughtTune, 1f, 3, 1f)

    /** Starts (or switches to) the tune for a zone. Called often; cheap when nothing changes. */
    fun music(zone: Zone) {
        val level = 0.5f * settings.musicVolume
        if (zone != musicZone || musicStream == 0) {
            if (musicStream != 0) pool.stop(musicStream)
            musicStream = pool.play(music.getValue(zone), level, level, 0, -1, 1f)
            if (musicStream != 0) { musicZone = zone; musicLevel = level }
        } else if (level != musicLevel) {
            pool.setVolume(musicStream, level, level); musicLevel = level
        }
    }

    fun brakeSqueal() { fx(squeal, 0.55f, 1, 0.95f + rnd.nextFloat() * 0.1f) }
    fun reverseBeep() { fx(reverseBeep, 0.45f, 1, 1f) }

    /** Engine: rpm01 0 = idle .. 1 = red line; load01 = how hard the throttle is pressed. */
    fun engine(rpm01: Float, load01: Float) {
        enginePlayer.set(rpm01, load01, 0.9f * settings.engineVolume)
    }

    fun pause() {
        enginePlayer.stop()
        if (musicStream != 0) pool.stop(musicStream)
        musicStream = 0
        pool.autoPause()
    }
    fun resume() { pool.autoResume(); enginePlayer.start() }
    fun release() { enginePlayer.stop(); pool.release() }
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

    /** Car horn: two detuned buzzy notes through the horn's resonances, "honk honk". */
    fun beepBeep(): ShortArray {
        val out = buf(0.62f)
        var p1 = 0.0; var p2 = 0.0
        val r1 = Biquad.bandPass(RATE, 900.0, 2.0); val r2 = Biquad.bandPass(RATE, 2300.0, 3.0); val lp = Biquad.lowPass(RATE, 4000.0)
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val first = t < 0.24f
            val local = if (first) t else t - 0.33f
            val on = first || (local in 0f..0.27f)
            p1 += 392.0 / RATE; p2 += 494.0 / RATE
            val x = if (on) (saw(p1) + saw(p2)) * env(local, if (first) 0.24f else 0.27f, 0.015f, 0.04f) else 0f
            out[i] = lp.process(r1.process(x) * 1.0f + r2.process(x) * 0.6f + x * 0.15f)
        }
        return toPcm(out, 0.8f)
    }

    /** Duck quack: a nasal buzz gliding down, shaped by two formants. */
    fun quack(): ShortArray {
        val out = buf(0.62f)
        var p = 0.0
        val f1 = Biquad.bandPass(RATE, 1100.0, 4.0); val f2 = Biquad.bandPass(RATE, 2600.0, 5.0)
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val q = if (t < 0.25f) t else t - 0.32f
            val x = if (q < 0f || q > 0.25f) 0f else {
                p += (310.0 - 90.0 * (q / 0.25f)) / RATE
                saw(p) * env(q, 0.25f, 0.008f, 0.08f)
            }
            out[i] = f1.process(x) + f2.process(x) * 0.7f + x * 0.1f
        }
        return toPcm(out, 0.8f)
    }

    /** Cow moo: low buzz with a formant opening from "mmm" to "ooo". */
    fun moo(): ShortArray {
        val len = 1.3f
        val out = buf(len)
        var p = 0.0
        var lp = 0f
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val f = 105.0 + 25.0 * sin(PI * (t / len)) + 2.5 * sin(2 * PI * 5.0 * t)
            p += f / RATE
            val x = saw(p) * env(t, len, 0.2f, 0.35f)
            // the mouth opens: a one-pole low-pass whose cutoff sweeps up then down
            val open = (0.03f + 0.09f * sin(PI * minOf(1.0, t / (len * 0.8)).toDouble()).toFloat())
            lp += open * (x - lp)
            out[i] = lp
        }
        return toPcm(out, 0.85f)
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

    /** Star pickup: a sparkly little chime (bell-like, slightly inharmonic partials). */
    fun ding(): ShortArray {
        val notes = floatArrayOf(1318.5f, 1568f, 2093f)  // E6 G6 C7
        val len = 0.9f
        val out = buf(len)
        for ((n, f) in notes.withIndex()) {
            val st = n * 0.07f
            for (i in out.indices) {
                val t = i / RATE.toFloat() - st
                if (t < 0f) continue
                val e = exp(-5f * t)
                out[i] += (sine(f * 1.0 * t) + 0.4f * sine(f * 2.76 * t) * exp(-9f * t) + 0.2f * sine(f * 5.4 * t) * exp(-14f * t)) * e
            }
        }
        return toPcm(out, 0.65f)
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

    private fun noise(r: Random) = r.nextFloat() * 2f - 1f

    /** Rushing air for the speed booster. */
    fun whoosh(): ShortArray {
        val len = 0.9f; val out = buf(len); val r = Random(21)
        var bpF = 400.0
        var bp = Biquad.bandPass(RATE, bpF, 1.2)
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            if (i % 256 == 0) { bpF = 300.0 + 2200.0 * (t / len); bp = Biquad.bandPass(RATE, bpF, 1.5) }
            out[i] = bp.process(noise(r)) * sin(PI * t / len).toFloat()
        }
        return toPcm(out, 0.8f)
    }

    /** A soft pop followed by a magical upward sparkle. */
    fun heartBurst(): ShortArray {
        val len = 1.2f; val out = buf(len); val r = Random(4)
        for (i in 0 until (0.05f * RATE).toInt()) out[i] += noise(r) * exp(-i / (RATE * 0.01f)) * 0.8f
        val notes = floatArrayOf(784f, 988f, 1175f, 1568f, 1976f, 2349f) // G major sparkle
        for ((n, f) in notes.withIndex()) {
            val st = 0.04f + n * 0.06f
            for (i in out.indices) {
                val t = i / RATE.toFloat() - st
                if (t < 0f) continue
                out[i] += (sine(f.toDouble() * t) + 0.3f * sine(f * 2.0 * t)) * exp(-6f * t) * 0.6f
            }
        }
        return toPcm(out, 0.75f)
    }

    fun balloonPop(): ShortArray {
        val len = 0.25f; val out = buf(len); val r = Random(9)
        val lp = Biquad.lowPass(RATE, 3500.0)
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            out[i] = lp.process(noise(r)) * exp(-t * 40f) + sine(180.0 * t) * exp(-t * 30f) * 0.5f
        }
        return toPcm(out, 0.9f)
    }

    /** Wet splat for paint puddles. */
    fun splash(): ShortArray {
        val len = 0.6f; val out = buf(len); val r = Random(13)
        val bp = Biquad.bandPass(RATE, 1400.0, 1.0)
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val e = exp(-t * 7f) * (if (t < 0.01f) t / 0.01f else 1f)
            out[i] = bp.process(noise(r)) * e
            // a few bubbly blips
            for (k in 0 until 3) {
                val bt = t - 0.1f - k * 0.08f
                if (bt > 0f) out[i] += sine((500.0 + k * 230.0) * bt * (1 + bt * 4)) * exp(-bt * 30f) * 0.4f
            }
        }
        return toPcm(out, 0.8f)
    }

    /** Car wash: brushing swishes and bubbles. */
    fun wash(): ShortArray {
        val len = 1.6f; val out = buf(len); val r = Random(17)
        val bp = Biquad.bandPass(RATE, 2500.0, 0.8)
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val swish = 0.5f + 0.5f * sin(2 * PI * 3.0 * t).toFloat()
            out[i] = bp.process(noise(r)) * swish * env(t, len, 0.05f, 0.3f) * 0.6f
        }
        for (k in 0 until 14) { // bubbles
            val st = r.nextFloat() * (len - 0.2f); val f = 600.0 + r.nextFloat() * 900.0
            for (i in 0 until (0.08f * RATE).toInt()) {
                val idx = (st * RATE).toInt() + i
                if (idx >= out.size) break
                val t = i / RATE.toDouble()
                out[idx] += sine(f * t * (1 + t * 8)) * exp(-t.toFloat() * 40f) * 0.5f
            }
        }
        return toPcm(out, 0.8f)
    }

    /** Slide whistle going up: "wheeeee!" */
    fun slideWhistle(): ShortArray {
        val len = 0.9f; val out = buf(len)
        var p = 0.0
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val f = 500.0 + 1300.0 * (t / len).toDouble().let { it * it } + 15.0 * sin(2 * PI * 7.0 * t)
            p += f / RATE
            out[i] = (sine(p) + 0.15f * sine(2 * p)) * env(t, len, 0.03f, 0.15f)
        }
        return toPcm(out, 0.7f)
    }

    fun landThud(): ShortArray {
        val len = 0.4f; val out = buf(len); val r = Random(23)
        val lp = Biquad.lowPass(RATE, 600.0)
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            out[i] = sine((90.0 - 40.0 * t) * t) * exp(-t * 12f) + lp.process(noise(r)) * exp(-t * 25f) * 0.8f
        }
        return toPcm(out, 0.9f)
    }

    /** "Buk-buk-bukaak!" */
    fun cluck(): ShortArray {
        val len = 0.75f; val out = buf(len)
        val f1 = Biquad.bandPass(RATE, 1300.0, 3.0); val f2 = Biquad.bandPass(RATE, 2800.0, 4.0)
        val starts = floatArrayOf(0f, 0.14f, 0.3f); val lens = floatArrayOf(0.07f, 0.07f, 0.3f)
        var p = 0.0
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            var x = 0f
            for (k in starts.indices) {
                val lt = t - starts[k]
                if (lt in 0f..lens[k]) {
                    val f = if (k == 2) 700.0 + 500.0 * (lt / lens[k]) * (1 - lt / lens[k]) * 4 else 520.0
                    p += f / RATE
                    x = saw(p) * env(lt, lens[k], 0.005f, 0.03f)
                }
            }
            out[i] = f1.process(x) + f2.process(x) * 0.6f
        }
        return toPcm(out, 0.8f)
    }

    /** Short "wee-woo wee-woo" police siren. */
    fun siren(): ShortArray {
        val len = 2.0f; val out = buf(len)
        var p = 0.0
        val bp = Biquad.bandPass(RATE, 1200.0, 1.2)
        for (i in out.indices) {
            val t = i / RATE.toFloat()
            val hi = ((t * 2f).toInt() % 2 == 0)
            val f = if (hi) 960.0 else 720.0
            p += f / RATE
            val x = (sine(p) * 0.7f + saw(p) * 0.3f) * env(t, len, 0.02f, 0.15f)
            out[i] = bp.process(x) * 0.6f + x * 0.4f
        }
        return toPcm(out, 0.75f)
    }

    fun caughtFanfare(): ShortArray {
        val notes = floatArrayOf(523f, 523f, 523f, 659f, 784f, 659f, 784f, 1046f)
        val lens = floatArrayOf(0.1f, 0.1f, 0.1f, 0.2f, 0.15f, 0.1f, 0.15f, 0.6f)
        val out = buf(lens.sum() + 0.4f)
        var st = 0f
        for ((n, f) in notes.withIndex()) {
            for (i in out.indices) {
                val t = i / RATE.toFloat() - st
                if (t < 0f || t > lens[n] + 0.3f) continue
                val e = exp(-4f * t) * minOf(1f, t / 0.01f)
                out[i] += (saw(f.toDouble() * t) * 0.35f + sine(f.toDouble() * t)) * e
            }
            st += lens[n]
        }
        return toPcm(lowPass(out, 0.4f), 0.75f)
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
