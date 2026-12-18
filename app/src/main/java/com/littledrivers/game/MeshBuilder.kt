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

    /**
     * Returns the vertices with every triangle wound counter-clockwise when seen
     * from the side its normals point to. Consistent winding lets the renderer
     * cull faces, which the cartoon outline pass needs.
     */
    fun toArray(): FloatArray {
        val d = data.copyOf(size)
        val f = FLOATS_PER_VERTEX
        var t = 0
        while (t + 3 * f <= d.size) {
            val ax = d[t]; val ay = d[t + 1]; val az = d[t + 2]
            val ux = d[t + f] - ax; val uy = d[t + f + 1] - ay; val uz = d[t + f + 2] - az
            val vx = d[t + 2 * f] - ax; val vy = d[t + 2 * f + 1] - ay; val vz = d[t + 2 * f + 2] - az
            val gx = uy * vz - uz * vy; val gy = uz * vx - ux * vz; val gz = ux * vy - uy * vx
            val nx = d[t + 3] + d[t + f + 3] + d[t + 2 * f + 3]
            val ny = d[t + 4] + d[t + f + 4] + d[t + 2 * f + 4]
            val nz = d[t + 5] + d[t + f + 5] + d[t + 2 * f + 5]
            if (gx * nx + gy * ny + gz * nz < 0f) { // swap the 2nd and 3rd vertex
                for (k in 0 until f) { val tmp = d[t + f + k]; d[t + f + k] = d[t + 2 * f + k]; d[t + 2 * f + k] = tmp }
            }
            t += 3 * f
        }
        return d
    }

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

    /**
     * Smooth surface from a grid of points (rows x cols, xyz each), e.g. a lofted car body.
     * Normals are averaged across the grid so curves shade smoothly; each quad takes the
     * colour colorAt(row, col) so colour edges stay crisp. Normals point away from
     * inside(row, col): a point inside the solid near that vertex.
     */
    fun smoothGrid(
        pts: Array<Array<FloatArray>>, closedCols: Boolean,
        inside: (Int, Int) -> FloatArray, colorAt: (Int, Int) -> Rgb,
    ) {
        val rows = pts.size; val cols = pts[0].size
        val nrm = Array(rows) { Array(cols) { FloatArray(3) } }
        for (i in 0 until rows) for (j in 0 until cols) {
            val ip = pts[minOf(i + 1, rows - 1)][j]; val im = pts[maxOf(i - 1, 0)][j]
            val jp = pts[i][if (closedCols) (j + 1) % cols else minOf(j + 1, cols - 1)]
            val jm = pts[i][if (closedCols) (j - 1 + cols) % cols else maxOf(j - 1, 0)]
            val ax = ip[0] - im[0]; val ay = ip[1] - im[1]; val az = ip[2] - im[2]
            val bx = jp[0] - jm[0]; val by = jp[1] - jm[1]; val bz = jp[2] - jm[2]
            var nx = ay * bz - az * by; var ny = az * bx - ax * bz; var nz = ax * by - ay * bx
            var len = sqrt(nx * nx + ny * ny + nz * nz)
            val p = pts[i][j]
            val r = inside(i, j)
            if (len < 1e-6f) { // a pole where the surface closes: point away from the inside
                nx = p[0] - r[0]; ny = p[1] - r[1]; nz = p[2] - r[2]
                len = sqrt(nx * nx + ny * ny + nz * nz).coerceAtLeast(1e-6f)
            } else if (nx * (p[0] - r[0]) + ny * (p[1] - r[1]) + nz * (p[2] - r[2]) < 0f) {
                nx = -nx; ny = -ny; nz = -nz
            }
            nrm[i][j][0] = nx / len; nrm[i][j][1] = ny / len; nrm[i][j][2] = nz / len
        }
        val jEnd = if (closedCols) cols else cols - 1
        for (i in 0 until rows - 1) for (j in 0 until jEnd) {
            val j1 = (j + 1) % cols
            val c = colorAt(i, j)
            val a = pts[i][j]; val b = pts[i + 1][j]; val cc = pts[i + 1][j1]; val d = pts[i][j1]
            val na = nrm[i][j]; val nb = nrm[i + 1][j]; val nc = nrm[i + 1][j1]; val nd = nrm[i][j1]
            ensure(54)
            put(a[0], a[1], a[2], na[0], na[1], na[2], c); put(b[0], b[1], b[2], nb[0], nb[1], nb[2], c); put(cc[0], cc[1], cc[2], nc[0], nc[1], nc[2], c)
            put(a[0], a[1], a[2], na[0], na[1], na[2], c); put(cc[0], cc[1], cc[2], nc[0], nc[1], nc[2], c); put(d[0], d[1], d[2], nd[0], nd[1], nd[2], c)
        }
    }

    /** Smooth ellipsoid (used for lights, mirrors, bumpers). */
    fun smoothBall(cx: Float, cy: Float, cz: Float, rx: Float, ry: Float, rz: Float, seg: Int, rings: Int, color: Rgb) {
        ensure(seg * rings * 54)
        fun pn(i: Int, j: Int): FloatArray {
            val th = Math.PI * j / rings; val ph = 2.0 * Math.PI * i / seg
            val ux = (sin(th) * cos(ph)).toFloat(); val uy = cos(th).toFloat(); val uz = (sin(th) * sin(ph)).toFloat()
            var nx = ux / rx; var ny = uy / ry; var nz = uz / rz
            val l = sqrt(nx * nx + ny * ny + nz * nz); nx /= l; ny /= l; nz /= l
            return floatArrayOf(cx + rx * ux, cy + ry * uy, cz + rz * uz, nx, ny, nz)
        }
        for (j in 0 until rings) for (i in 0 until seg) {
            val a = pn(i, j); val b = pn(i + 1, j); val c = pn(i + 1, j + 1); val d = pn(i, j + 1)
            for (v in arrayOf(a, b, c, a, c, d)) put(v[0], v[1], v[2], v[3], v[4], v[5], color)
        }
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
