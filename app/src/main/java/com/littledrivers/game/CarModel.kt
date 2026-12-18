package com.littledrivers.game

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sign
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Builds a rounded, toy-like but realistic-looking car out of smooth lofted
 * surfaces: a curvy lower body with wheel arches, a glass cabin with a sloped
 * windscreen, and details (lights, grille, bumpers, mirrors, plates).
 * Local space: +Z forward, ground at y = 0, car about 4.5 m long.
 */
object CarModel {
    const val WHEEL_R = 0.56f
    const val WHEEL_X = 0.98f
    const val WHEEL_Z_FRONT = 1.35f
    const val WHEEL_Z_REAR = -1.3f

    private const val LEN_FRONT = 2.25f
    private const val LEN_REAR = -2.2f
    private const val HALF_W = 1.06f
    private const val BODY_BOTTOM = 0.36f

    private fun smooth(t: Float): Float { val x = t.coerceIn(0f, 1f); return x * x * (3f - 2f * x) }

    /** Superellipse helper: |c|^(2/n) with the sign of c. */
    private fun se(c: Double, n: Double) = (sign(c) * abs(c).pow(2.0 / n)).toFloat()

    /** Height of the body's top line (bonnet, belt, boot) along the car. */
    private fun bodyTop(z: Float): Float {
        val bonnet = 1.18f - 0.2f * smooth((z - 0.75f) / 1.5f)   // bonnet slopes down to the nose
        val boot = 1.18f - 0.08f * smooth((-z - 1.5f) / 0.7f)
        return if (z > 0f) bonnet else boot
    }

    /** 1 in the middle, closing to 0 at the nose and tail with a full, rounded plan shape. */
    private fun endScale(z: Float): Float {
        val t = when {
            z > 1.7f -> (z - 1.7f) / (LEN_FRONT - 1.7f)
            z < -1.75f -> (-1.75f - z) / (-1.75f - LEN_REAR)
            else -> 0f
        }.coerceIn(0f, 1f)
        return (1f - t * t).coerceAtLeast(0f).pow(0.35f)
    }

    fun buildBody(paint: Rgb): FloatArray {
        val m = MeshBuilder()
        val sill = Rgb.hex(0x3A3D4A)
        val stripe = Rgb.hex(0xFFFFFF)

        // ---- lower body: rounded box lofted along Z
        val rows = 72; val cols = 36
        val zs = FloatArray(rows) { i -> LEN_REAR + (LEN_FRONT - LEN_REAR) * i / (rows - 1) }
        val yc = FloatArray(rows)
        val bottomAt = FloatArray(rows)
        fun archEdge(i: Int) = bottomAt[i]
        val body = Array(rows) { i ->
            val z = zs[i]
            val e = endScale(z)
            val top = bodyTop(z)
            val c = (BODY_BOTTOM + top) / 2f; yc[i] = c
            val hh = (top - BODY_BOTTOM) / 2f
            // wheel arches: the lower outer edge of the body follows a circle around each wheel
            val arch = minOf(maxOf(archHeight(z, WHEEL_Z_FRONT), archHeight(z, WHEEL_Z_REAR)), top - 0.22f)
            bottomAt[i] = maxOf(arch, BODY_BOTTOM)
            Array(cols) { j ->
                val th = 2 * PI * j / cols
                val x = HALF_W * e * se(cos(th), 5.0)
                var y = c + hh * (0.35f + 0.65f * e) * se(sin(th), 4.0)
                if (sin(th) < 0.0 && arch > y) {
                    val k = smooth((abs(x) / HALF_W - 0.5f) / 0.3f)
                    y += (arch - y) * k
                }
                floatArrayOf(x, y, z)
            }
        }
        m.smoothGrid(body, true,
            inside = { i, _ -> floatArrayOf(0f, yc[i], zs[i].coerceIn(-1.2f, 1.2f)) },
            colorAt = { i, j ->
                val p = body[i][j]; val q = body[i + 1][j]
                val y = (p[1] + q[1]) / 2f; val z = (p[2] + q[2]) / 2f
                val lower = p[1] < yc[i] && q[1] < body[i + 1].let { yc[i + 1] }
                val nearBottom = lower && (p[1] - archEdge(i)) < 0.1f
                val topFace = p[1] > yc[i] + 0.2f
                when {
                    nearBottom && abs(p[0]) > HALF_W * 0.6f -> sill
                    topFace && abs(p[0]) < 0.16f && abs(q[0]) < 0.16f -> stripe
                    else -> paint
                }
            })

        // ---- cabin ("greenhouse"): glass with painted roof and pillars
        val cz0 = -1.45f; val cz1 = 0.72f; val cabinH = 0.82f
        val crow = 48; val ccol = 24
        val czs = FloatArray(crow) { i -> cz0 + (cz1 - cz0) * i / (crow - 1) }
        val base = FloatArray(crow) { i -> bodyTop(czs[i]) - 0.04f }
        fun profile(z: Float): Float {
            val front = 1f - smooth((z - 0.02f) / (cz1 - 0.02f))       // sloped windscreen
            val rear = smooth((z - cz0) / 0.5f)                         // rear window
            return minOf(front, rear).coerceAtLeast(0f).pow(0.8f)
        }
        val cabin = Array(crow) { i ->
            val z = czs[i]; val p = profile(z)
            Array(ccol + 1) { j ->
                val th = PI * j / ccol                    // 0 = right side, PI = left side
                val s = se(sin(th), 3.5)                  // 0..1 height fraction
                val w = 0.9f * (1f - 0.2f * s * p)        // tumblehome: narrower at the top
                floatArrayOf(w * se(cos(th), 3.5), base[i] + cabinH * p * s, z)
            }
        }
        val glass = Rgb.hex(0x9FD3F5)
        m.smoothGrid(cabin, false,
            inside = { i, _ -> floatArrayOf(0f, base[i], czs[i].coerceIn(cz0 + 0.5f, cz1 - 0.6f)) },
            colorAt = { i, j ->
                val a = cabin[i][j]; val b = cabin[i + 1][j + 1]
                val h = ((a[1] - base[i]) + (b[1] - base[i + 1])) / 2f / cabinH
                val z = (a[2] + b[2]) / 2f
                val sideFace = abs((a[0] + b[0]) / 2f) > 0.55f
                when {
                    h > 0.86f && profile(z) > 0.97f -> if (abs((a[0] + b[0]) / 2f) < 0.16f) stripe else paint // roof
                    h > 0.86f && sideFace -> paint                    // roof edge over side windows
                    h < 0.1f -> paint                                 // belt line
                    sideFace && z > -0.48f && z < -0.33f -> paint     // B pillar
                    sideFace && z < -1.12f -> paint                   // C pillar
                    else -> glass
                }
            })

        // ---- details
        val chrome = Rgb.hex(0xDDE3EA)
        val dark = Rgb.hex(0x30343F)
        // headlights (big friendly round lamps) with chrome rings
        for (sx in floatArrayOf(-1f, 1f)) {
            m.smoothBall(sx * 0.6f, 0.86f, 2.0f, 0.27f, 0.2f, 0.2f, 14, 8, chrome)
            m.smoothBall(sx * 0.6f, 0.86f, 2.05f, 0.22f, 0.16f, 0.18f, 14, 8, Rgb.hex(0xFFF7C2))
            // tail lights
            m.smoothBall(sx * 0.68f, 0.92f, -2.02f, 0.24f, 0.13f, 0.14f, 12, 6, Rgb.hex(0xFF3B3B))
            // mirrors
            m.smoothBall(sx * 0.95f, 1.25f, 0.55f, 0.13f, 0.08f, 0.07f, 10, 6, paint.shade(0.95f))
            // door handle
            m.smoothBall(sx * 1.02f, 0.98f, -0.25f, 0.03f, 0.04f, 0.14f, 8, 4, chrome)
        }
        // grille: a little dark smile between the lights
        m.smoothBall(0f, 0.62f, 2.12f, 0.42f, 0.11f, 0.1f, 16, 6, dark)
        // bumpers
        m.smoothBall(0f, 0.46f, 2.12f, 1.0f, 0.17f, 0.2f, 20, 8, chrome)
        m.smoothBall(0f, 0.48f, -2.1f, 1.0f, 0.17f, 0.2f, 20, 8, chrome)
        // number plates
        m.box(-0.32f, 0.62f, -2.2f, 0.32f, 0.82f, -2.15f, Rgb.hex(0xFFE066))
        // exhaust
        m.smoothBall(0.55f, 0.38f, -2.18f, 0.08f, 0.08f, 0.1f, 8, 4, dark)
        return m.toArray()
    }

    /** Height of the arch edge over a wheel at wz, or 0 away from it. */
    private fun archHeight(z: Float, wz: Float): Float {
        val r = 0.66f; val dz = z - wz
        return if (abs(dz) >= r) 0f else WHEEL_R + sqrt(r * r - dz * dz)
    }

    /** Lit brake lamps: drawn over the tail lights, glowing, only while braking. */
    fun buildBrakeLamps(): FloatArray {
        val m = MeshBuilder()
        for (sx in floatArrayOf(-1f, 1f)) m.smoothBall(sx * 0.68f, 0.92f, -2.04f, 0.28f, 0.16f, 0.16f, 12, 6, Rgb.hex(0xFF2020))
        return m.toArray()
    }

    /** White reversing lamps, lit while in reverse. */
    fun buildReverseLamps(): FloatArray {
        val m = MeshBuilder()
        for (sx in floatArrayOf(-1f, 1f)) m.smoothBall(sx * 0.36f, 0.9f, -2.06f, 0.13f, 0.1f, 0.1f, 10, 6, Rgb.hex(0xFFFFFF))
        return m.toArray()
    }

    /** Soft light pool on the ground behind the car (drawn with blending, coloured by the caller). */
    fun buildGlow(): FloatArray {
        val m = MeshBuilder()
        val seg = 20
        for (i in 0 until seg) {
            val a0 = i * 2 * PI / seg; val a1 = (i + 1) * 2 * PI / seg
            m.tri(0f, 0.14f, 0f, 1.6f * cos(a0).toFloat(), 0.14f, 1.1f * sin(a0).toFloat(),
                1.6f * cos(a1).toFloat(), 0.14f, 1.1f * sin(a1).toFloat(), Rgb(1f, 1f, 1f), 0f, -1f, 0f)
        }
        return m.toArray()
    }

    private fun dist(z: Float, y: Float, wz: Float, wy: Float): Float {
        val dz = z - wz; val dy = y - wy
        return sqrt(dz * dz + dy * dy)
    }

    /** Rounded tyre with a spoked silver hub, centred at origin, axle along X. */
    fun buildWheel(): FloatArray {
        val m = MeshBuilder()
        val tyre = Rgb.hex(0x24262E)
        val wall = Rgb.hex(0x33363F)
        val seg = 24; val prof = 14
        val rc = 0.44f; val hr = 0.12f; val hw = 0.2f
        // torus with a rounded-square cross-section
        val pts = Array(seg + 1) { i ->
            val a = 2 * PI * i / seg
            Array(prof) { j ->
                val t = 2 * PI * j / prof
                val r = rc + hr * se(cos(t), 4.0)
                val x = hw * se(sin(t), 4.0)
                floatArrayOf(x, r * cos(a).toFloat(), r * sin(a).toFloat())
            }
        }
        m.smoothGrid(pts, true,
            inside = { i, _ -> val a = 2 * PI * i / seg; floatArrayOf(0f, rc * cos(a).toFloat(), rc * sin(a).toFloat()) },
            colorAt = { i, j -> if (abs(pts[i][j][0]) > hw * 0.8f) wall else if (i % 4 < 2) tyre else tyre.shade(1.15f) })
        // hubs: sectors alternate so the spin is visible
        val silver = Rgb.hex(0xE5E9EF)
        val spoke = Rgb.hex(0x9AA3AF)
        for (side in floatArrayOf(-1f, 1f)) {
            val x = side * (hw * 0.85f)
            for (i in 0 until seg) {
                val a0 = 2 * PI * i / seg; val a1 = 2 * PI * (i + 1) / seg
                val r = rc - hr * 0.6f
                val col = if ((i / 2) % 2 == 0) silver else spoke
                m.tri(x, 0f, 0f, x, r * cos(a0).toFloat(), r * sin(a0).toFloat(), x, r * cos(a1).toFloat(), r * sin(a1).toFloat(),
                    col, x - side, 0f, 0f)
            }
            m.smoothBall(x, 0f, 0f, 0.06f, 0.11f, 0.11f, 10, 6, Rgb.hex(0xE63946))
        }
        return m.toArray()
    }

    /** Soft oval shadow: three stacked rings getting darker towards the middle. */
    fun buildShadow(): FloatArray {
        val m = MeshBuilder()
        val seg = 24
        val rings = listOf(Triple(1.0f, 0.115f, Rgb.hex(0x5FA86B)), Triple(0.82f, 0.12f, Rgb.hex(0x4E8E5A)), Triple(0.62f, 0.125f, Rgb.hex(0x3F6E4A)))
        for ((s, y, c) in rings) for (i in 0 until seg) {
            val a0 = i * 2 * PI / seg; val a1 = (i + 1) * 2 * PI / seg
            m.tri(0f, y, 0f,
                1.45f * s * cos(a0).toFloat(), y, 2.55f * s * sin(a0).toFloat(),
                1.45f * s * cos(a1).toFloat(), y, 2.55f * s * sin(a1).toFloat(), c, 0f, -1f, 0f)
        }
        return m.toArray()
    }
}
