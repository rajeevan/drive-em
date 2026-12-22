package com.littledrivers.game

import java.util.Random
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.pow
import kotlin.math.sin

/**
 * A tiny tracker that renders one short looping tune per zone at start-up.
 * Each tune is 4 bars of eighth notes: a melody, a bass line and drums, with
 * an instrument that suits the zone. Notes that ring past the end wrap round
 * to the start, so the loop is seamless.
 */
object Music {
    private const val RATE = Synth.RATE

    private class Tune(
        val bpm: Int, val melody: String, val bass: String, val drums: String,
        val lead: (Double, Float) -> Float, val leadDecay: Float, val leadVol: Float,
    )

    private val tunes = mapOf(
        Zone.TOWN to Tune(120,
            "C5 E5 G5 E5 F5 A5 G5 . E5 G5 C6 B5 A5 G5 F5 . D5 F5 A5 F5 E5 G5 C6 . B4 D5 G5 F5 E5 D5 C5 .",
            "C3 . G2 . F2 . G2 . C3 . E3 . F2 . G2 . D3 . A2 . C3 . G2 . G2 . B2 . C3 . G2 .",
            "k.h.s.h.k.h.s.h.k.h.s.h.k.h.s.hh",
            lead = { p, _ -> (square(p) * 0.5f + sine(p) * 0.5f) }, leadDecay = 5f, leadVol = 0.35f),
        Zone.CANDY to Tune(132,
            "F5 A5 C6 A5 F5 A5 C6 . G5 A#5 D6 A#5 G5 A#5 D6 . A5 C6 F6 C6 A5 G5 F5 E5 F5 - C5 - F5 - . .",
            "F3 . C3 . F3 . C3 . G3 . D3 . G3 . D3 . F3 . C3 . F3 . A2 . C3 . C3 . F3 . . .",
            "k...h.h.k...h.h.k...h.h.k.h.h.hh",
            lead = { p, t -> sine(p) + 0.4f * sine(p * 2.0) * exp(-t * 8f) + 0.2f * sine(p * 3.0) * exp(-t * 12f) }, leadDecay = 7f, leadVol = 0.4f),
        Zone.DINO to Tune(100,
            "D4 . F4 . A4 - G4 F4 E4 . G4 . A4 - - . D4 . F4 . A4 - C5 A4 G4 . E4 . D4 - - .",
            "D2 D2 . D2 A1 . C2 . D2 D2 . D2 A1 . C2 . A#1 A#1 . A#1 F1 . A1 . D2 D2 . A1 D2 . . .",
            "t.t.k.tTt.t.k.tTt.t.k.tTt.tTk.TT",
            lead = { p, t -> sine(p) + 0.5f * sine(p * 4.0) * exp(-t * 25f) }, leadDecay = 9f, leadVol = 0.45f),
        Zone.FARM to Tune(116,
            "G4 B4 D5 B4 G4 B4 D5 B4 C5 E5 G5 E5 C5 E5 G5 E5 D5 F#5 A5 F#5 D5 C5 B4 A4 G4 B4 D5 G5 - . . .",
            "G2 . D3 . G2 . D3 . C3 . G2 . C3 . G2 . D3 . A2 . D3 . A2 . G2 . D3 . G2 . . .",
            "k.s.k.s.k.s.k.s.k.s.k.s.k.s.kss",
            lead = { p, t -> pluck(p, t) }, leadDecay = 6f, leadVol = 0.45f),
        Zone.BEACH to Tune(110,
            "E5 . G5 E5 . C5 D5 . E5 . G5 E5 . D5 C5 . F5 . A5 F5 . D5 E5 . G5 F5 E5 D5 C5 - . .",
            "C3 . . C3 G2 . . G2 F2 . . F2 C3 . . C3 F2 . . F2 G2 . . G2 C3 . G2 . C3 . . .",
            "k.hhs.hhk.hhs.hhk.hhs.hhk.hhs.hs",
            lead = { p, t -> sine(p) + 0.5f * sine(p * 2.0) * exp(-t * 6f) + 0.25f * sine(p * 3.0) * exp(-t * 10f) }, leadDecay = 4.5f, leadVol = 0.4f),
    )

    private fun sine(p: Double) = sin(2 * PI * p).toFloat()
    private fun square(p: Double) = if (p - Math.floor(p) < 0.5) 0.6f else -0.6f
    private fun tri(p: Double): Float { val f = p - Math.floor(p); return (4 * kotlin.math.abs(f - 0.5) - 1).toFloat() }
    /** Banjo-ish pluck: bright at first, mellowing quickly. */
    private fun pluck(p: Double, t: Float): Float {
        val bright = exp(-t * 14f)
        return sine(p) * 0.6f + (square(p) * 0.6f + sine(p * 3.0) * 0.4f) * bright
    }

    private fun freq(note: String): Double {
        val names = listOf("C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B")
        val name = note.dropLast(1); val oct = note.last().digitToInt()
        val midi = (oct + 1) * 12 + names.indexOf(name)
        return 440.0 * 2.0.pow((midi - 69) / 12.0)
    }

    /** Renders a zone's loop as 16-bit samples. */
    fun render(zone: Zone): ShortArray {
        val tune = tunes.getValue(zone)
        val step = 30.0 / tune.bpm // an eighth note in seconds
        val steps = 32
        val n = (steps * step * RATE).toInt()
        val out = FloatArray(n)
        fun add(i: Int, v: Float) { out[((i % n) + n) % n] += v }

        // melody and bass: "-" holds the previous note, "." is a rest
        fun voice(line: String, vol: Float, decay: Float, inst: (Double, Float) -> Float) {
            val tok = line.trim().split(Regex("\\s+"))
            var k = 0
            while (k < tok.size) {
                val t0 = tok[k]
                if (t0 == "." || t0 == "-") { k++; continue }
                var len = 1
                while (k + len < tok.size && tok[k + len] == "-") len++
                val f = freq(t0)
                val start = (k * step * RATE).toInt()
                val dur = (len * step * 0.95 + 0.25) // let it ring a little
                val count = (dur * RATE).toInt()
                for (i in 0 until count) {
                    val t = i / RATE.toFloat()
                    val held = t < len * step
                    val e = minOf(1f, t / 0.005f) * exp(-t * decay / (if (held) len.toFloat() else 1f)) * (if (held) 1f else exp(-(t - len * step).toFloat() * 30f))
                    add(start + i, inst(f * t, t) * e * vol)
                }
                k += len
            }
        }
        voice(tune.melody, tune.leadVol, tune.leadDecay, tune.lead)
        voice(tune.bass, 0.5f, 3f) { p, _ -> tri(p) }

        // drums: k = kick, s = snare, h = hat, t/T = low/high tom
        val r = Random(5)
        val sixteenth = step / 2
        for ((k, c) in tune.drums.withIndex()) {
            val start = (k * sixteenth * RATE).toInt()
            when (c) {
                'k' -> for (i in 0 until (0.25 * RATE).toInt()) { val t = i / RATE.toFloat(); add(start + i, sine((55.0 + 90 * exp(-t * 30.0)) * t) * exp(-t * 12f) * 0.6f) }
                's' -> for (i in 0 until (0.15 * RATE).toInt()) { val t = i / RATE.toFloat(); add(start + i, ((r.nextFloat() - 0.5f) * 0.5f + sine(190.0 * t) * 0.2f) * exp(-t * 25f)) }
                'h' -> for (i in 0 until (0.05 * RATE).toInt()) { val t = i / RATE.toFloat(); add(start + i, (r.nextFloat() - 0.5f) * 0.18f * exp(-t * 80f)) }
                't', 'T' -> { val f = if (c == 't') 110.0 else 165.0
                    for (i in 0 until (0.3 * RATE).toInt()) { val t = i / RATE.toFloat(); add(start + i, sine(f * (1 + 0.3 * exp(-t * 20.0)) * t) * exp(-t * 9f) * 0.5f) } }
            }
        }
        var peak = 1e-6f
        for (v in out) peak = maxOf(peak, kotlin.math.abs(v))
        return ShortArray(n) { ((out[it] / peak) * 0.7f * 32767f).toInt().toShort() }
    }
}
