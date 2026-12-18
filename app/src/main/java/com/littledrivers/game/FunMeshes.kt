package com.littledrivers.game

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** Meshes for the pickups, animals and other moving fun things. */
object FunMeshes {
    private fun heartOutline(n: Int = 32): List<FloatArray> = (0 until n).map { i ->
        val t = 2 * PI * i / n
        // classic heart curve, scaled to about 1 unit tall
        val x = 16 * sin(t).let { it * it * it }
        val y = 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)
        floatArrayOf((x / 17.0).toFloat(), (y / 17.0).toFloat())
    }

    /** A puffy heart standing upright, about 1 m tall, centred at the origin. */
    fun heart(colour: Rgb = Rgb.hex(0xFF3B6B), depth: Float = 0.35f): FloatArray {
        val m = MeshBuilder()
        val o = heartOutline()
        val n = o.size
        for (i in 0 until n) {
            val a = o[i]; val b = o[(i + 1) % n]
            // front and back faces bulge out in the middle (fan from a raised centre)
            m.tri(0f, 0.1f, depth, a[0], a[1], depth * 0.4f, b[0], b[1], depth * 0.4f, colour, 0f, 0f, -1f)
            m.tri(0f, 0.1f, -depth, a[0], a[1], -depth * 0.4f, b[0], b[1], -depth * 0.4f, colour.shade(0.92f), 0f, 0f, 1f)
            // sides
            m.tri(a[0], a[1], depth * 0.4f, b[0], b[1], depth * 0.4f, b[0], b[1], -depth * 0.4f, colour.shade(0.85f), 0f, 0.1f, 0f)
            m.tri(a[0], a[1], depth * 0.4f, b[0], b[1], -depth * 0.4f, a[0], a[1], -depth * 0.4f, colour.shade(0.85f), 0f, 0.1f, 0f)
        }
        // a white shine dot
        m.smoothBall(-0.35f, 0.45f, depth * 0.95f, 0.12f, 0.12f, 0.04f, 8, 4, Rgb.hex(0xFFFFFF))
        return m.toArray()
    }

    /** Glowing chevrons on the road, pointing along +Z, 5 m long. */
    fun boosterPad(): FloatArray {
        val m = MeshBuilder()
        val cols = listOf(Rgb.hex(0x00D4FF), Rgb.hex(0x7B2FF7), Rgb.hex(0x00D4FF))
        for ((k, c) in cols.withIndex()) {
            val z = -1.8f + k * 1.5f
            // a chevron ">" pointing forwards, made of two slanted bars
            for (side in floatArrayOf(-1f, 1f)) {
                val x0 = 0f; val x1 = side * 2.2f
                m.tri(x0, 0.13f, z + 1.0f, x1, 0.13f, z, x1, 0.13f, z - 0.6f, c, 0f, -1f, 0f)
                m.tri(x0, 0.13f, z + 1.0f, x1, 0.13f, z - 0.6f, x0, 0.13f, z + 0.4f, c, 0f, -1f, 0f)
            }
        }
        // base plate
        m.box(-2.6f, 0.05f, -2.6f, 2.6f, 0.11f, 2.6f, Rgb.hex(0x1B1F3B))
        return m.toArray()
    }

    /** A balloon (unit colour, tinted when drawn) with a knot and a string. */
    fun balloon(): FloatArray {
        val m = MeshBuilder()
        m.smoothBall(0f, 0f, 0f, 0.9f, 1.1f, 0.9f, 14, 10, Rgb(1f, 1f, 1f))
        m.cone(0f, -1.25f, 0f, 0.18f, 0.2f, 6, Rgb(0.85f, 0.85f, 0.85f))
        m.smoothBall(-0.3f, 0.45f, 0.62f, 0.16f, 0.22f, 0.08f, 6, 4, Rgb(1.6f, 1.6f, 1.6f)) // shine (brighter after tint)
        return m.toArray()
    }

    fun balloonString(): FloatArray {
        val m = MeshBuilder()
        m.box(-0.02f, -3.2f, -0.02f, 0.02f, -1.2f, 0.02f, Rgb.hex(0xFFFFFF))
        return m.toArray()
    }

    /** A round chicken (or duck) facing +Z, about 0.9 m tall. */
    fun animal(duck: Boolean): FloatArray {
        val m = MeshBuilder()
        val body = if (duck) Rgb.hex(0xFFD60A) else Rgb.hex(0xFFFFFF)
        val beak = Rgb.hex(0xFF8C1A)
        m.smoothBall(0f, 0.55f, 0f, 0.45f, 0.38f, 0.55f, 12, 8, body)                    // body
        m.smoothBall(0f, 0.6f, -0.5f, 0.2f, 0.25f, 0.18f, 8, 6, body.shade(0.95f))      // tail
        m.smoothBall(0f, 1.0f, 0.38f, 0.28f, 0.28f, 0.28f, 12, 8, body)                 // head
        if (duck) m.smoothBall(0f, 0.95f, 0.68f, 0.15f, 0.06f, 0.16f, 8, 4, beak)       // flat bill
        else {
            m.cone(0f, 0.95f, 0.66f, 0.07f, 0.2f, 6, beak)
            m.smoothBall(0f, 1.3f, 0.36f, 0.06f, 0.14f, 0.16f, 6, 4, Rgb.hex(0xE63946)) // comb
        }
        for (sx in floatArrayOf(-1f, 1f)) {
            m.smoothBall(sx * 0.15f, 1.07f, 0.6f, 0.05f, 0.05f, 0.05f, 6, 4, Rgb.hex(0x1B1B1B)) // eyes
            m.smoothBall(sx * 0.44f, 0.6f, 0f, 0.08f, 0.22f, 0.3f, 8, 4, body.shade(0.92f))    // wings
            m.box(sx * 0.15f - 0.03f, 0f, -0.03f, sx * 0.15f + 0.03f, 0.25f, 0.03f, beak)       // legs
            m.box(sx * 0.15f - 0.1f, 0f, -0.05f, sx * 0.15f + 0.1f, 0.04f, 0.15f, beak)         // feet
        }
        return m.toArray()
    }

    /** Police light bar for the roof: two halves (red and blue). y is the bar's base. */
    fun lightBar(y: Float, lit: Int): FloatArray {
        val m = MeshBuilder()
        val red = if (lit == 1) Rgb.hex(0xFF4040) else Rgb.hex(0x8A1C1C)
        val blue = if (lit == 2) Rgb.hex(0x3A8BFF) else Rgb.hex(0x1C2E7A)
        m.box(-0.7f, y, -0.18f, 0.7f, y + 0.08f, 0.18f, Rgb.hex(0x2B2D42))
        m.smoothBall(-0.35f, y + 0.16f, 0f, 0.34f, 0.13f, 0.17f, 12, 6, red)
        m.smoothBall(0.35f, y + 0.16f, 0f, 0.34f, 0.13f, 0.17f, 12, 6, blue)
        return m.toArray()
    }

    /** A small heart for the burst particles. */
    fun miniHeart(): FloatArray = heart(Rgb(1f, 1f, 1f), 0.2f)

    /** Robber's cheeky mask band, drawn as a dark strip around the windscreen line. */
    fun ring(r: Float, colour: Rgb): FloatArray {
        val m = MeshBuilder()
        val n = 24
        for (i in 0 until n) {
            val a0 = 2 * PI * i / n; val a1 = 2 * PI * (i + 1) / n
            m.tri(0f, 0.15f, 0f, r * cos(a0).toFloat(), 0.15f, r * sin(a0).toFloat(), r * cos(a1).toFloat(), 0.15f, r * sin(a1).toFloat(), colour, 0f, -1f, 0f)
        }
        return m.toArray()
    }
}
