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
    /** Wheel positions (x, y, z) in car space for a shape; first two are the front wheels. */
    fun wheels(s: CarShape) = arrayOf(
        floatArrayOf(-s.wheelX, s.wheelR, s.wheelZF), floatArrayOf(s.wheelX, s.wheelR, s.wheelZF),
        floatArrayOf(-s.wheelX, s.wheelR, s.wheelZR), floatArrayOf(s.wheelX, s.wheelR, s.wheelZR),
    )

    private fun smooth(t: Float): Float { val x = t.coerceIn(0f, 1f); return x * x * (3f - 2f * x) }

    /** Superellipse helper: |c|^(2/n) with the sign of c. */
    private fun se(c: Double, n: Double) = (sign(c) * abs(c).pow(2.0 / n)).toFloat()

    /** Height of the body's top line (bonnet, belt, boot) along the car. */
    private fun bodyTop(s: CarShape, z: Float): Float {
        val bonnet = s.top - s.bonnetDrop * smooth((z - s.cabinZ1) / (s.lenFront - s.cabinZ1)) // bonnet slopes to the nose
        val boot = s.top - s.bootDrop * smooth((s.cabinZ0 - z) / (s.cabinZ0 - s.lenRear))
        return if (z > 0f) bonnet else boot
    }

    /** 1 in the middle, closing to 0 at the nose and tail with a full, rounded plan shape. */
    private fun endScale(s: CarShape, z: Float): Float {
        val f0 = s.lenFront - 0.55f; val r0 = s.lenRear + 0.45f
        val t = when {
            z > f0 -> (z - f0) / (s.lenFront - f0)
            z < r0 -> (r0 - z) / (r0 - s.lenRear)
            else -> 0f
        }.coerceIn(0f, 1f)
        return (1f - t * t).coerceAtLeast(0f).pow(0.35f)
    }

    fun buildBody(s: CarShape, paint: Rgb): FloatArray {
        val sh = s
        val m = MeshBuilder()
        val sill = Rgb.hex(0x3A3D4A)
        val stripe = Rgb.hex(0xFFFFFF)
        val chromeTrim = Rgb.hex(0xE8EDF2)

        // ---- lower body: rounded box lofted along Z
        val rows = 72; val cols = 36
        val zs = FloatArray(rows) { i -> s.lenRear + (s.lenFront - s.lenRear) * i / (rows - 1) }
        val yc = FloatArray(rows)
        val bottomAt = FloatArray(rows)
        fun archEdge(i: Int) = bottomAt[i]
        val body = Array(rows) { i ->
            val z = zs[i]
            val e = endScale(s, z)
            val top = bodyTop(s, z)
            val c = (s.bottom + top) / 2f; yc[i] = c
            val hh = (top - s.bottom) / 2f
            // wheel arches: the lower outer edge of the body follows a circle around each wheel
            val arch = minOf(maxOf(archHeight(s, z, s.wheelZF), archHeight(s, z, s.wheelZR)), top - 0.22f)
            bottomAt[i] = maxOf(arch, s.bottom)
            Array(cols) { j ->
                val th = 2 * PI * j / cols
                val x = s.halfW * e * se(cos(th), 5.0)
                var y = c + hh * (0.35f + 0.65f * e) * se(sin(th), 4.0)
                if (sin(th) < 0.0 && arch > y) {
                    val k = smooth((abs(x) / s.halfW - 0.5f) / 0.3f)
                    y += (arch - y) * k
                }
                floatArrayOf(x, y, z)
            }
        }
        m.smoothGrid(body, true,
            inside = { i, _ -> floatArrayOf(0f, yc[i], zs[i].coerceIn(s.lenRear + 1f, s.lenFront - 1f)) },
            colorAt = { i, j ->
                val p = body[i][j]; val q = body[i + 1][j]
                val y = (p[1] + q[1]) / 2f; val z = (p[2] + q[2]) / 2f
                val lower = p[1] < yc[i] && q[1] < body[i + 1].let { yc[i + 1] }
                val nearBottom = lower && (p[1] - archEdge(i)) < 0.1f
                val topFace = p[1] > yc[i] + 0.2f
                val beltLine = abs(y - (bodyTop(s, z) - 0.16f)) < 0.025f && abs(p[0]) > s.halfW * 0.8f
                when {
                    nearBottom && abs(p[0]) > s.halfW * 0.6f -> sill
                    s.stripe && topFace && abs(p[0]) < 0.16f && abs(q[0]) < 0.16f -> stripe
                    beltLine -> chromeTrim
                    // deeper colour low down, brighter on top: looks rounder and glossier
                    else -> paint.shade(0.78f + 0.3f * ((y - s.bottom) / (s.top - s.bottom)).coerceIn(0f, 1f))
                }
            })

        // ---- cabin ("greenhouse"): glass with painted roof and pillars
        val cz0 = s.cabinZ0; val cz1 = s.cabinZ1; val cabinH = s.cabinH
        val crow = 48; val ccol = 24
        val czs = FloatArray(crow) { i -> cz0 + (cz1 - cz0) * i / (crow - 1) }
        val base = FloatArray(crow) { i -> bodyTop(s, czs[i]) - 0.04f }
        fun profile(z: Float): Float {
            val front = 1f - smooth((z - s.screenStart) / (cz1 - s.screenStart))       // sloped windscreen
            val rear = smooth((z - cz0) / 0.5f)                         // rear window
            return minOf(front, rear).coerceAtLeast(0f).pow(0.8f)
        }
        val cabin = Array(crow) { i ->
            val z = czs[i]; val p = profile(z)
            Array(ccol + 1) { j ->
                val th = PI * j / ccol                    // 0 = right side, PI = left side
                val hs = se(sin(th), 3.5)                 // 0..1 height fraction
                val w = sh.cabinW * (1f - 0.2f * hs * p)        // tumblehome: narrower at the top
                floatArrayOf(w * se(cos(th), 3.5), base[i] + cabinH * p * hs, z)
            }
        }
        val glass = Rgb.hex(0x1D3557)
        val glassHi = Rgb.hex(0x4F86B0)
        val bPillar = cz0 + (cz1 - cz0) * 0.47f
        m.smoothGrid(cabin, false,
            inside = { i, _ -> floatArrayOf(0f, base[i], czs[i].coerceIn(cz0 + 0.5f, cz1 - 0.6f)) },
            colorAt = { i, j ->
                val a = cabin[i][j]; val b = cabin[i + 1][j + 1]
                val h = ((a[1] - base[i]) + (b[1] - base[i + 1])) / 2f / cabinH
                val z = (a[2] + b[2]) / 2f
                val sideFace = abs((a[0] + b[0]) / 2f) > s.cabinW * 0.6f
                when {
                    h > 0.86f && profile(z) > 0.97f -> if (s.stripe && abs((a[0] + b[0]) / 2f) < 0.16f) stripe else paint // roof
                    h > 0.86f && sideFace -> paint                    // roof edge over side windows
                    h < 0.1f -> paint                                 // belt line
                    sideFace && abs(z - bPillar) < 0.07f -> paint       // B pillar
                    sideFace && z < cz0 + 0.33f -> paint               // C pillar
                    h > 0.6f -> glassHi   // sky reflection on the upper glass
                    else -> glass
                }
            })

        // ---- details (positions follow the shape)
        val chrome = Rgb.hex(0xDDE3EA)
        val dark = Rgb.hex(0x30343F)
        val nose = s.lenFront; val tail = s.lenRear
        val lampY = s.bottom + (bodyTop(s, nose - 0.3f) - s.bottom) * 0.55f
        val tailY = s.bottom + (bodyTop(s, tail + 0.3f) - s.bottom) * 0.65f
        val lampX = s.halfW * 0.57f
        for (sx in floatArrayOf(-1f, 1f)) {
            // headlights (big friendly round lamps) with chrome rings
            m.smoothBall(sx * lampX, lampY, nose - 0.25f, 0.27f, 0.2f, 0.2f, 14, 8, chrome)
            m.smoothBall(sx * lampX, lampY, nose - 0.2f, 0.22f, 0.16f, 0.18f, 14, 8, Rgb.hex(0xFFF7C2))
            // tail lights
            m.smoothBall(sx * s.halfW * 0.64f, tailY, tail + 0.18f, 0.24f, 0.13f, 0.14f, 12, 6, Rgb.hex(0xFF3B3B))
            // mirrors
            m.smoothBall(sx * (s.cabinW + 0.05f), bodyTop(s, s.cabinZ1 - 0.15f) + 0.08f, s.cabinZ1 - 0.15f, 0.13f, 0.08f, 0.07f, 10, 6, paint.shade(0.95f))
            // door handle
            m.smoothBall(sx * (s.halfW - 0.04f), s.top - 0.2f, (s.cabinZ0 + s.cabinZ1) / 2f, 0.03f, 0.04f, 0.14f, 8, 4, chrome)
        }
        // grille: a little dark smile between the lights
        m.smoothBall(0f, lampY - 0.24f, nose - 0.13f, 0.42f, 0.11f, 0.1f, 16, 6, dark)
        // bumpers
        m.smoothBall(0f, s.bottom + 0.1f, nose - 0.13f, s.halfW * 0.95f, 0.17f, 0.2f, 20, 8, chrome)
        m.smoothBall(0f, s.bottom + 0.12f, tail + 0.1f, s.halfW * 0.95f, 0.17f, 0.2f, 20, 8, chrome)
        // number plate
        m.box(-0.32f, tailY - 0.3f, tail - 0.0f, 0.32f, tailY - 0.1f, tail + 0.05f, Rgb.hex(0xFFE066))
        // exhaust
        m.smoothBall(0.55f, s.bottom + 0.02f, tail + 0.02f, 0.08f, 0.08f, 0.1f, 8, 4, dark)
        // jeep: spare wheel on the back
        if (s.spareWheel) {
            m.smoothBall(0f, (s.bottom + s.top) / 2f + 0.1f, tail - 0.12f, 0.5f, 0.5f, 0.18f, 18, 8, Rgb.hex(0x24262E))
            m.smoothBall(0f, (s.bottom + s.top) / 2f + 0.1f, tail - 0.28f, 0.26f, 0.26f, 0.06f, 14, 6, chrome)
        }
        return m.toArray()
    }

    /** Height of the arch edge over a wheel at wz, or 0 away from it. */
    private fun archHeight(s: CarShape, z: Float, wz: Float): Float {
        val r = s.wheelR + 0.1f; val dz = z - wz
        return if (abs(dz) >= r) 0f else s.wheelR + sqrt(r * r - dz * dz)
    }

    /** Lit brake lamps: drawn over the tail lights, glowing, only while braking. */
    private fun tailLampY(s: CarShape) = s.bottom + (bodyTop(s, s.lenRear + 0.3f) - s.bottom) * 0.65f

    fun buildBrakeLamps(s: CarShape): FloatArray {
        val m = MeshBuilder()
        for (sx in floatArrayOf(-1f, 1f)) m.smoothBall(sx * s.halfW * 0.64f, tailLampY(s), s.lenRear + 0.16f, 0.28f, 0.16f, 0.16f, 12, 6, Rgb.hex(0xFF2020))
        return m.toArray()
    }

    /** White reversing lamps, lit while in reverse. */
    fun buildReverseLamps(s: CarShape): FloatArray {
        val m = MeshBuilder()
        for (sx in floatArrayOf(-1f, 1f)) m.smoothBall(sx * s.halfW * 0.34f, tailLampY(s) - 0.02f, s.lenRear + 0.14f, 0.13f, 0.1f, 0.1f, 10, 6, Rgb.hex(0xFFFFFF))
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

    /** Rounded tyre with a spoked silver hub, centred at origin, axle along X. */
    fun buildWheel(s: CarShape): FloatArray {
        val m = MeshBuilder()
        val tyre = Rgb.hex(0x24262E)
        val wall = Rgb.hex(0x33363F)
        val seg = 24; val prof = 14
        val k = s.wheelR / 0.56f
        val rc = 0.43f * k; val hr = 0.13f * k; val hw = 0.26f * (0.5f + 0.5f * k)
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
        // rims: chrome with five dark gaps between spokes, and a coloured centre cap
        val chrome = Rgb.hex(0xEEF2F6)
        val gap = Rgb.hex(0x3A3F4B)
        val rimR = rc - hr * 0.55f
        for (side in floatArrayOf(-1f, 1f)) {
            val x = side * (hw * 0.82f)
            val n = 40
            for (i in 0 until n) {
                val a0 = 2 * PI * i / n; val a1 = 2 * PI * (i + 1) / n
                val inGap = ((i * 5) / n.toFloat() + 0.1f) % 1f < 0.38f
                // outer chrome ring
                m.tri(x, rimR * cos(a0).toFloat(), rimR * sin(a0).toFloat(), x, rimR * cos(a1).toFloat(), rimR * sin(a1).toFloat(),
                    x, rimR * 0.82f * cos(a1).toFloat(), rimR * 0.82f * sin(a1).toFloat(), chrome, x - side, 0f, 0f)
                m.tri(x, rimR * cos(a0).toFloat(), rimR * sin(a0).toFloat(), x, rimR * 0.82f * cos(a1).toFloat(), rimR * 0.82f * sin(a1).toFloat(),
                    x, rimR * 0.82f * cos(a0).toFloat(), rimR * 0.82f * sin(a0).toFloat(), chrome, x - side, 0f, 0f)
                // spokes / gaps
                val c = if (inGap) gap else chrome
                val xi = x + side * 0.01f
                m.tri(xi, 0f, 0f, xi, rimR * 0.82f * cos(a0).toFloat(), rimR * 0.82f * sin(a0).toFloat(),
                    xi, rimR * 0.82f * cos(a1).toFloat(), rimR * 0.82f * sin(a1).toFloat(), c, xi - side, 0f, 0f)
            }
            m.smoothBall(x + side * 0.02f, 0f, 0f, 0.05f, 0.1f * k, 0.1f * k, 12, 6, Rgb.hex(0xE63946))
        }
        return m.toArray()
    }

    /** Soft oval shadow: three stacked rings getting darker towards the middle. */
    fun buildShadow(shape: CarShape): FloatArray {
        val lx = shape.halfW * 1.37f; val lz = (shape.lenFront - shape.lenRear) / 2f * 1.13f
        val oz = (shape.lenFront + shape.lenRear) / 2f
        val m = MeshBuilder()
        val seg = 24
        val rings = listOf(Triple(1.0f, 0.115f, Rgb.hex(0x5FA86B)), Triple(0.82f, 0.12f, Rgb.hex(0x4E8E5A)), Triple(0.62f, 0.125f, Rgb.hex(0x3F6E4A)))
        for ((s, y, c) in rings) for (i in 0 until seg) {
            val a0 = i * 2 * PI / seg; val a1 = (i + 1) * 2 * PI / seg
            m.tri(0f, y, oz,
                lx * s * cos(a0).toFloat(), y, oz + lz * s * sin(a0).toFloat(),
                lx * s * cos(a1).toFloat(), y, oz + lz * s * sin(a1).toFloat(), c, 0f, -1f, 0f)
        }
        return m.toArray()
    }
}
