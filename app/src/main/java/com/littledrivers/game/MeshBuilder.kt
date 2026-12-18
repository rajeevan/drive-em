package com.littledrivers.game

import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

/** Simple RGB colour, components 0..1. */
data class Rgb(val r: Float, val g: Float, val b: Float) {
    fun shade(f: Float) = Rgb((r * f).coerceIn(0f, 1f), (g * f).coerceIn(0f, 1f), (b * f).coerceIn(0f, 1f))

    companion object {
        fun hex(v: Int) = Rgb(((v shr 16) and 0xFF) / 255f, ((v shr 8) and 0xFF) / 255f, (v and 0xFF) / 255f)
    }
}

/**
 * Collects flat-shaded, vertex-coloured triangles.
 * Vertex layout: position(3) normal(3) colour(3) = 9 floats.
 */
class MeshBuilder {
    private var data = FloatArray(9 * 3 * 1024)
    private var size = 0

    val vertexCount get() = size / FLOATS_PER_VERTEX

    fun toArray(): FloatArray = data.copyOf(size)

    private fun ensure(extra: Int) {
        if (size + extra > data.size) data = data.copyOf(maxOf(data.size * 2, size + extra))
    }

    private fun put(x: Float, y: Float, z: Float, nx: Float, ny: Float, nz: Float, c: Rgb) {
        val d = data
        d[size++] = x; d[size++] = y; d[size++] = z
        d[size++] = nx; d[size++] = ny; d[size++] = nz
        d[size++] = c.r; d[size++] = c.g; d[size++] = c.b
    }

    /**
     * Adds one triangle. The face normal is computed and flipped, if needed,
     * so it points away from (hx, hy, hz): a point inside the solid.
     */
    fun tri(
        ax: Float, ay: Float, az: Float,
        bx: Float, by: Float, bz: Float,
        cx: Float, cy: Float, cz: Float,
        color: Rgb, hx: Float, hy: Float, hz: Float,
    ) {
        val ux = bx - ax; val uy = by - ay; val uz = bz - az
        val vx = cx - ax; val vy = cy - ay; val vz = cz - az
        var nx = uy * vz - uz * vy
        var ny = uz * vx - ux * vz
        var nz = ux * vy - uy * vx
        val len = sqrt(nx * nx + ny * ny + nz * nz)
        if (len < 1e-9f) return
        nx /= len; ny /= len; nz /= len
        val mx = (ax + bx + cx) / 3f - hx
        val my = (ay + by + cy) / 3f - hy
        val mz = (az + bz + cz) / 3f - hz
        if (nx * mx + ny * my + nz * mz < 0f) { nx = -nx; ny = -ny; nz = -nz }
        ensure(27)
        put(ax, ay, az, nx, ny, nz, color)
        put(bx, by, bz, nx, ny, nz, color)
        put(cx, cy, cz, nx, ny, nz, color)
    }

    /** Flat rectangle on the ground plane at height y, facing up. */
    fun groundRect(x0: Float, z0: Float, x1: Float, z1: Float, y: Float, color: Rgb) {
        ensure(54)
        put(x0, y, z0, 0f, 1f, 0f, color); put(x1, y, z0, 0f, 1f, 0f, color); put(x1, y, z1, 0f, 1f, 0f, color)
        put(x0, y, z0, 0f, 1f, 0f, color); put(x1, y, z1, 0f, 1f, 0f, color); put(x0, y, z1, 0f, 1f, 0f, color)
    }

    /** Axis-aligned box. `bottom = false` skips the (never seen) underside. */
    fun box(
        x0: Float, y0: Float, z0: Float, x1: Float, y1: Float, z1: Float,
        color: Rgb, bottom: Boolean = false,
    ) {
        fun quad(
            ax: Float, ay: Float, az: Float, bx: Float, by: Float, bz: Float,
            cx: Float, cy: Float, cz: Float, dx: Float, dy: Float, dz: Float,
            nx: Float, ny: Float, nz: Float,
        ) {
            ensure(54)
            put(ax, ay, az, nx, ny, nz, color); put(bx, by, bz, nx, ny, nz, color); put(cx, cy, cz, nx, ny, nz, color)
            put(ax, ay, az, nx, ny, nz, color); put(cx, cy, cz, nx, ny, nz, color); put(dx, dy, dz, nx, ny, nz, color)
        }
        quad(x0, y1, z0, x1, y1, z0, x1, y1, z1, x0, y1, z1, 0f, 1f, 0f)          // top
        if (bottom) quad(x0, y0, z0, x1, y0, z0, x1, y0, z1, x0, y0, z1, 0f, -1f, 0f)
        quad(x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1, 0f, 0f, 1f)          // +z
        quad(x0, y0, z0, x1, y0, z0, x1, y1, z0, x0, y1, z0, 0f, 0f, -1f)         // -z
        quad(x1, y0, z0, x1, y0, z1, x1, y1, z1, x1, y1, z0, 1f, 0f, 0f)          // +x
        quad(x0, y0, z0, x0, y0, z1, x0, y1, z1, x0, y1, z0, -1f, 0f, 0f)         // -x
    }

    /** Box given by centre and half sizes. */
    fun boxC(cx: Float, cy: Float, cz: Float, hx: Float, hy: Float, hz: Float, color: Rgb, bottom: Boolean = false) =
        box(cx - hx, cy - hy, cz - hz, cx + hx, cy + hy, cz + hz, color, bottom)

    /** Gable roof: ridge runs along X when alongX, else along Z. */
    fun gableRoof(x0: Float, z0: Float, x1: Float, z1: Float, yBase: Float, yPeak: Float, color: Rgb, alongX: Boolean) {
        val hx = (x0 + x1) / 2f; val hz = (z0 + z1) / 2f; val hy = yBase
        val side = color.shade(0.85f)
        if (alongX) {
            val zm = hz
            // slopes
            tri(x0, yBase, z0, x1, yBase, z0, x1, yPeak, zm, color, hx, hy, hz)
            tri(x0, yBase, z0, x1, yPeak, zm, x0, yPeak, zm, color, hx, hy, hz)
            tri(x0, yBase, z1, x1, yBase, z1, x1, yPeak, zm, color, hx, hy, hz)
            tri(x0, yBase, z1, x1, yPeak, zm, x0, yPeak, zm, color, hx, hy, hz)
            // gables
            tri(x0, yBase, z0, x0, yBase, z1, x0, yPeak, zm, side, hx, hy, hz)
            tri(x1, yBase, z0, x1, yBase, z1, x1, yPeak, zm, side, hx, hy, hz)
        } else {
            val xm = hx
            tri(x0, yBase, z0, x0, yBase, z1, xm, yPeak, z1, color, hx, hy, hz)
            tri(x0, yBase, z0, xm, yPeak, z1, xm, yPeak, z0, color, hx, hy, hz)
            tri(x1, yBase, z0, x1, yBase, z1, xm, yPeak, z1, color, hx, hy, hz)
            tri(x1, yBase, z0, xm, yPeak, z1, xm, yPeak, z0, color, hx, hy, hz)
            tri(x0, yBase, z0, x1, yBase, z0, xm, yPeak, z0, side, hx, hy, hz)
            tri(x0, yBase, z1, x1, yBase, z1, xm, yPeak, z1, side, hx, hy, hz)
        }
    }

    /** Vertical cylinder (no bottom cap). */
    fun cylinder(cx: Float, y0: Float, cz: Float, r: Float, h: Float, seg: Int, color: Rgb) {
        val y1 = y0 + h
        val hy = y0 + h / 2f
        for (i in 0 until seg) {
            val a0 = (i * 2.0 * Math.PI / seg); val a1 = ((i + 1) * 2.0 * Math.PI / seg)
            val x0 = cx + r * cos(a0).toFloat(); val z0 = cz + r * sin(a0).toFloat()
            val x1 = cx + r * cos(a1).toFloat(); val z1 = cz + r * sin(a1).toFloat()
            tri(x0, y0, z0, x1, y0, z1, x1, y1, z1, color, cx, hy, cz)
            tri(x0, y0, z0, x1, y1, z1, x0, y1, z0, color, cx, hy, cz)
            tri(x0, y1, z0, x1, y1, z1, cx, y1, cz, color, cx, hy, cz)
        }
    }

    /** Vertical cone with base at y0. */
    fun cone(cx: Float, y0: Float, cz: Float, r: Float, h: Float, seg: Int, color: Rgb, phase: Float = 0f) {
        val hy = y0 + h / 4f
        for (i in 0 until seg) {
            val a0 = phase + (i * 2.0 * Math.PI / seg); val a1 = phase + ((i + 1) * 2.0 * Math.PI / seg)
            val x0 = cx + r * cos(a0).toFloat(); val z0 = cz + r * sin(a0).toFloat()
            val x1 = cx + r * cos(a1).toFloat(); val z1 = cz + r * sin(a1).toFloat()
            tri(x0, y0, z0, x1, y0, z1, cx, y0 + h, cz, color, cx, hy, cz)
        }
    }

    /** Low-poly ball (good for bushy trees and clouds). */
    fun ball(cx: Float, cy: Float, cz: Float, rx: Float, ry: Float, rz: Float, seg: Int, rings: Int, color: Rgb, jitter: java.util.Random? = null) {
        fun p(i: Int, j: Int): FloatArray {
            val th = Math.PI * j / rings
            val ph = 2.0 * Math.PI * i / seg
            return floatArrayOf(
                cx + rx * (sin(th) * cos(ph)).toFloat(),
                cy + ry * cos(th).toFloat(),
                cz + rz * (sin(th) * sin(ph)).toFloat(),
            )
        }
        for (j in 0 until rings) for (i in 0 until seg) {
            val a = p(i, j); val b = p(i + 1, j); val c = p(i + 1, j + 1); val d = p(i, j + 1)
            val col = if (jitter != null) color.shade(0.9f + jitter.nextFloat() * 0.2f) else color
            if (j != 0) tri(a[0], a[1], a[2], b[0], b[1], b[2], c[0], c[1], c[2], col, cx, cy, cz)
            if (j != rings - 1) tri(a[0], a[1], a[2], c[0], c[1], c[2], d[0], d[1], d[2], col, cx, cy, cz)
        }
    }

    /** Cylinder lying along the X axis (used for wheels), centred at origin. */
    fun wheelAlongX(r: Float, w: Float, seg: Int, tyre: Rgb, hub: Rgb) {
        val xa = -w / 2f; val xb = w / 2f
        for (i in 0 until seg) {
            val a0 = i * 2.0 * Math.PI / seg; val a1 = (i + 1) * 2.0 * Math.PI / seg
            val y0 = r * cos(a0).toFloat(); val z0 = r * sin(a0).toFloat()
            val y1 = r * cos(a1).toFloat(); val z1 = r * sin(a1).toFloat()
            // stripe every other segment so you can see the wheel turning
            val t = if (i % 2 == 0) tyre else tyre.shade(1.6f)
            tri(xa, y0, z0, xb, y0, z0, xb, y1, z1, t, 0f, 0f, 0f)
            tri(xa, y0, z0, xb, y1, z1, xa, y1, z1, t, 0f, 0f, 0f)
            val hy0 = y0 * 0.55f; val hz0 = z0 * 0.55f; val hy1 = y1 * 0.55f; val hz1 = z1 * 0.55f
            for (x in floatArrayOf(xa, xb)) {
                val hint = if (x < 0) 1f else -1f
                tri(x, y0, z0, x, y1, z1, x, hy1, hz1, tyre, x + hint, 0f, 0f)
                tri(x, y0, z0, x, hy1, hz1, x, hy0, hz0, tyre, x + hint, 0f, 0f)
                tri(x, hy0, hz0, x, hy1, hz1, x, 0f, 0f, hub, x + hint, 0f, 0f)
            }
        }
    }

    companion object {
        const val FLOATS_PER_VERTEX = 9
    }
}
