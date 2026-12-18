package com.littledrivers.game

import java.util.Random
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin
import kotlin.math.sqrt

/** Something the car bounces off. Either a circle (r > 0) or an axis-aligned box. */
class Collider(val x0: Float, val z0: Float, val x1: Float, val z1: Float, val r: Float = 0f) {
    val cx get() = (x0 + x1) / 2f
    val cz get() = (z0 + z1) / 2f

    companion object {
        fun circle(x: Float, z: Float, r: Float) = Collider(x - r, z - r, x + r, z + r, r)
        fun box(x0: Float, z0: Float, x1: Float, z1: Float) = Collider(x0, z0, x1, z1)
    }
}

/** A point on a road with the road's direction (dx, dz) at that point. */
class RoadSpot(val x: Float, val z: Float, val dx: Float, val dz: Float)

/** A path an animal walks back and forth along, across a road. */
class AnimalPath(val x0: Float, val z0: Float, val x1: Float, val z1: Float, val duck: Boolean)

class Puddle(val x: Float, val z: Float, val colour: Int)

class Star(val x: Float, val z: Float) {
    var collected = false
    var collectedAt = 0f
}

/**
 * The open world: a bright toy town laid out on a road grid, with houses,
 * tall buildings, parks, a lake and a farm, ringed by hills.
 * Everything static is merged into one mesh.
 */
class World(seed: Long = 7L) {
    val staticMesh = MeshBuilder()
    private val colliders = ArrayList<Collider>()
    private val grid = HashMap<Int, ArrayList<Collider>>()
    val stars = ArrayList<Star>()
    val ramps = ArrayList<RoadSpot>()
    val boosters = ArrayList<RoadSpot>()
    val puddles = ArrayList<Puddle>()
    val animalPaths = ArrayList<AnimalPath>()
    val heartSpots = ArrayList<FloatArray>()
    val balloonSpots = ArrayList<FloatArray>()
    lateinit var carWash: RoadSpot
        private set
    private val rnd = Random(seed)

    /** Road centre lines (same for X and Z). */
    val roads = floatArrayOf(-240f, -160f, -80f, 0f, 80f, 160f, 240f)

    // ---------------------------------------------------------------- palette
    private val houseWalls = intArrayOf(0xFFD166, 0xFF8FAB, 0x9BE7FF, 0xB8F2A6, 0xFFB86B, 0xD7B8FF, 0xFFFFFF, 0xFFE3A3)
        .map { Rgb.hex(it) }
    private val roofs = intArrayOf(0xE63946, 0x3A86FF, 0x8338EC, 0xFB5607, 0x2A9D8F, 0xFF006E).map { Rgb.hex(it) }
    private val towerCols = intArrayOf(0x4CC9F0, 0xF72585, 0xFFBE0B, 0x80ED99, 0xB5179E, 0xFF9F1C, 0x7209B7).map { Rgb.hex(it) }
    private val leafCols = intArrayOf(0x52B788, 0x74C69D, 0x40916C, 0x95D5B2, 0x8AC926).map { Rgb.hex(it) }
    private val trunk = Rgb.hex(0x8B5A2B)
    private val grass = Rgb.hex(0x7BD389)
    private val road = Rgb.hex(0x5C6670)
    private val stripe = Rgb.hex(0xFFF3B0)
    private val window = Rgb.hex(0x2B4C7E)
    private val door = Rgb.hex(0x7A4A2A)

    private fun <T> List<T>.pick(): T = this[rnd.nextInt(size)]
    private fun range(a: Float, b: Float) = a + rnd.nextFloat() * (b - a)

    // ---------------------------------------------------------------- ground and roads
    private fun buildGround() {
        // Checker of two greens gives a sense of speed.
        val tile = 40f
        var i = 0
        var x = -HALF - 60f
        while (x < HALF + 60f) {
            var z = -HALF - 60f
            var j = 0
            while (z < HALF + 60f) {
                val base = Rgb.hex(Zone.at(x + tile / 2f, z + tile / 2f).ground)
                val c = if ((i + j) % 2 == 0) base else base.shade(0.94f)
                staticMesh.groundRect(x, z, x + tile, z + tile, 0f, c)
                z += tile; j++
            }
            x += tile; i++
        }
    }

    private fun buildRoads() {
        val h = ROAD_W / 2f
        val min = roads.first() - h
        val max = roads.last() + h
        for (r in roads) {
            staticMesh.groundRect(r - h, min, r + h, max, 0.05f, road)  // north-south
            staticMesh.groundRect(min, r - h, max, r + h, 0.06f, road)  // east-west
            // kerbs: little white and red edge lines
            staticMesh.groundRect(r - h - 0.6f, min, r - h, max, 0.04f, Rgb.hex(0xEDEDED))
            staticMesh.groundRect(r + h, min, r + h + 0.6f, max, 0.04f, Rgb.hex(0xEDEDED))
            staticMesh.groundRect(min, r - h - 0.6f, max, r - h, 0.045f, Rgb.hex(0xEDEDED))
            staticMesh.groundRect(min, r + h, max, r + h + 0.6f, 0.045f, Rgb.hex(0xEDEDED))
        }
        // dashed centre lines, skipping intersections
        for (r in roads) {
            var t = min
            while (t < max) {
                val nearCross = roads.any { abs(it - (t + 1.5f)) < h + 1f }
                if (!nearCross) {
                    staticMesh.groundRect(r - 0.25f, t, r + 0.25f, t + 3f, 0.1f, stripe)
                    staticMesh.groundRect(t, r - 0.25f, t + 3f, r + 0.25f, 0.1f, stripe)
                }
                t += 6f
            }
        }
    }

    // ---------------------------------------------------------------- blocks
    private enum class BlockType { HOUSES, TOWERS, PARK, LAKE, FARM, CANDY_PARK, DINO_PARK, VOLCANO, BEACH }

    private fun buildBlocks() {
        for (ix in 0 until roads.size - 1) for (iz in 0 until roads.size - 1) {
            val x0 = roads[ix] + ROAD_W / 2f + 3f
            val x1 = roads[ix + 1] - ROAD_W / 2f - 3f
            val z0 = roads[iz] + ROAD_W / 2f + 3f
            val z1 = roads[iz + 1] - ROAD_W / 2f - 3f
            val zone = Zone.at((x0 + x1) / 2f, (z0 + z1) / 2f)
            currentZone = zone
            val r = rnd.nextFloat()
            val type = when {
                ix == 4 && iz == 1 -> BlockType.LAKE
                ix == 1 && iz == 4 -> BlockType.VOLCANO
                zone == Zone.TOWN -> if (r < 0.7f) BlockType.TOWERS else BlockType.PARK
                zone == Zone.CANDY -> if (r < 0.35f) BlockType.CANDY_PARK else BlockType.HOUSES
                zone == Zone.DINO -> if (r < 0.7f) BlockType.DINO_PARK else BlockType.PARK
                zone == Zone.FARM -> if (r < 0.6f) BlockType.FARM else BlockType.HOUSES
                else -> if (r < 0.5f) BlockType.BEACH else BlockType.HOUSES
            }
            when (type) {
                BlockType.HOUSES -> houseBlock(x0, z0, x1, z1)
                BlockType.TOWERS -> towerBlock(x0, z0, x1, z1)
                BlockType.PARK -> parkBlock(x0, z0, x1, z1)
                BlockType.LAKE -> lakeBlock(x0, z0, x1, z1)
                BlockType.FARM -> farmBlock(x0, z0, x1, z1)
                BlockType.CANDY_PARK -> candyPark(x0, z0, x1, z1)
                BlockType.DINO_PARK -> dinoPark(x0, z0, x1, z1)
                BlockType.VOLCANO -> volcanoBlock(x0, z0, x1, z1)
                BlockType.BEACH -> beachBlock(x0, z0, x1, z1)
            }
            currentZone = null
        }
    }

    private fun house(cx: Float, cz: Float, w: Float, d: Float, facing: Int) {
        val h = range(4f, 6f)
        val wall = if (currentZone == Zone.CANDY) candyCols.pick() else houseWalls.pick()
        val x0 = cx - w / 2; val x1 = cx + w / 2; val z0 = cz - d / 2; val z1 = cz + d / 2
        staticMesh.box(x0, 0f, z0, x1, h, z1, wall)
        val roof = if (currentZone == Zone.CANDY) Rgb.hex(0xFFF5FA) else roofs.pick() // candy: white icing roofs
        staticMesh.gableRoof(x0 - 0.6f, z0 - 0.6f, x1 + 0.6f, z1 + 0.6f, h, h + range(2.5f, 4f), roof, w > d)
        if (currentZone == Zone.CANDY) { // sprinkles on the icing
            for (k in 0 until 6) staticMesh.boxC(range(x0, x1), h + 0.3f, range(z0, z1), 0.25f, 0.12f, 0.12f, candyCols.pick())
        }
        // door + windows on the side facing the road. facing: 0=-z 1=+z 2=-x 3=+x
        val t = 0.15f
        when (facing) {
            0, 1 -> {
                val z = if (facing == 0) z0 - t else z1
                staticMesh.box(cx - 0.8f, 0f, z, cx + 0.8f, 2.4f, z + t, door)
                staticMesh.box(cx - w / 2 + 1f, 1.6f, z, cx - w / 2 + 2.6f, 3f, z + t, window)
                staticMesh.box(cx + w / 2 - 2.6f, 1.6f, z, cx + w / 2 - 1f, 3f, z + t, window)
            }
            else -> {
                val x = if (facing == 2) x0 - t else x1
                staticMesh.box(x, 0f, cz - 0.8f, x + t, 2.4f, cz + 0.8f, door)
                staticMesh.box(x, 1.6f, cz - d / 2 + 1f, x + t, 3f, cz - d / 2 + 2.6f, window)
                staticMesh.box(x, 1.6f, cz + d / 2 - 2.6f, x + t, 3f, cz + d / 2 - 1f, window)
            }
        }
        colliders += Collider.box(x0, z0, x1, z1)
    }

    private fun houseBlock(x0: Float, z0: Float, x1: Float, z1: Float) {
        // two rows of houses facing the north and south roads, garden trees in the middle
        val n = 3
        val span = (x1 - x0) / n
        for (i in 0 until n) {
            val cx = x0 + span * (i + 0.5f)
            val w = range(8f, span - 4f); val d = range(8f, 11f)
            house(cx, z0 + d / 2 + 1f, w, d, 0)
            val w2 = range(8f, span - 4f); val d2 = range(8f, 11f)
            house(cx, z1 - d2 / 2 - 1f, w2, d2, 1)
        }
        for (k in 0 until 5) tree(range(x0 + 4, x1 - 4), range(z0 + 24f, z1 - 24f))
        if (rnd.nextBoolean()) rock(range(x0 + 4, x1 - 4), range(z0 + 24f, z1 - 24f), range(0.8f, 1.4f))
    }

    private fun towerBlock(x0: Float, z0: Float, x1: Float, z1: Float) {
        val cells = 2
        val sx = (x1 - x0) / cells; val sz = (z1 - z0) / cells
        for (i in 0 until cells) for (j in 0 until cells) {
            val cx = x0 + sx * (i + 0.5f); val cz = z0 + sz * (j + 0.5f)
            val hw = range(9f, sx / 2 - 3f); val hd = range(9f, sz / 2 - 3f)
            val h = range(16f, 40f)
            val col = towerCols.pick()
            val bx0 = cx - hw; val bx1 = cx + hw; val bz0 = cz - hd; val bz1 = cz + hd
            staticMesh.box(bx0, 0f, bz0, bx1, h, bz1, col)
            // window bands
            var y = 3f
            while (y < h - 2f) {
                staticMesh.box(bx0 - 0.1f, y, bz0 - 0.1f, bx1 + 0.1f, y + 1.4f, bz1 + 0.1f, Rgb.hex(0x2B4C7E).shade(1.2f))
                y += 4f
            }
            staticMesh.box(bx0 - 0.4f, h, bz0 - 0.4f, bx1 + 0.4f, h + 0.8f, bz1 + 0.4f, col.shade(0.8f))
            colliders += Collider.box(bx0 - 0.1f, bz0 - 0.1f, bx1 + 0.1f, bz1 + 0.1f)
        }
    }

    private fun parkBlock(x0: Float, z0: Float, x1: Float, z1: Float) {
        // lighter grass, flower dots, trees around the edge and open space in the middle to drive in
        staticMesh.groundRect(x0, z0, x1, z1, 0.02f, Rgb.hex(0x95E3A0))
        val flowers = intArrayOf(0xFF5D8F, 0xFFD60A, 0xFFFFFF, 0xC77DFF).map { Rgb.hex(it) }
        for (k in 0 until 40) {
            val fx = range(x0, x1); val fz = range(z0, z1)
            staticMesh.groundRect(fx, fz, fx + 0.7f, fz + 0.7f, 0.08f, flowers.pick())
        }
        for (k in 0 until 14) {
            val edge = rnd.nextInt(4)
            val (tx, tz) = when (edge) {
                0 -> range(x0, x1) to range(z0, z0 + 8f)
                1 -> range(x0, x1) to range(z1 - 8f, z1)
                2 -> range(x0, x0 + 8f) to range(z0, z1)
                else -> range(x1 - 8f, x1) to range(z0, z1)
            }
            tree(tx, tz)
        }
        for (k in 0 until 4) rock(range(x0 + 4f, x1 - 4f), range(z0 + 4f, z1 - 4f), range(0.8f, 1.6f))
        val cx = (x0 + x1) / 2; val cz = (z0 + z1) / 2
        if (rnd.nextBoolean()) { pond(cx, cz, range(6f, 10f)); return }
        // a fountain in the middle
        staticMesh.cylinder(cx, 0f, cz, 4f, 0.8f, 16, Rgb.hex(0xE0E0E0))
        staticMesh.cylinder(cx, 0f, cz, 3.4f, 0.85f, 16, Rgb.hex(0x48CAE4))
        staticMesh.cylinder(cx, 0f, cz, 0.6f, 3f, 8, Rgb.hex(0xE0E0E0))
        staticMesh.ball(cx, 3.2f, cz, 1.2f, 0.8f, 1.2f, 8, 4, Rgb.hex(0x90E0EF))
        colliders += Collider.circle(cx, cz, 4f)
    }

    private fun lakeBlock(x0: Float, z0: Float, x1: Float, z1: Float) {
        val cx = (x0 + x1) / 2; val cz = (z0 + z1) / 2
        val r = (x1 - x0) / 2 - 6f
        // sandy shore then water, as a fan of triangles
        val seg = 28
        for (i in 0 until seg) {
            val a0 = i * 2 * Math.PI / seg; val a1 = (i + 1) * 2 * Math.PI / seg
            fun pt(a: Double, rr: Float) = floatArrayOf(cx + rr * cos(a).toFloat(), cz + rr * sin(a).toFloat())
            val s0 = pt(a0, r + 4f); val s1 = pt(a1, r + 4f)
            val w0 = pt(a0, r); val w1 = pt(a1, r)
            staticMesh.tri(cx, 0.03f, cz, s0[0], 0.03f, s0[1], s1[0], 0.03f, s1[1], Rgb.hex(0xF4E1A1), cx, -1f, cz)
            staticMesh.tri(cx, 0.07f, cz, w0[0], 0.07f, w0[1], w1[0], 0.07f, w1[1], Rgb.hex(0x4FC3F7), cx, -1f, cz)
        }
        // a little island with a palm-ish tree, plus a few lily pads
        staticMesh.cylinder(cx, 0f, cz, 3f, 0.4f, 12, Rgb.hex(0xF4E1A1))
        tree(cx, cz, addCollider = false)
        for (k in 0 until 6) {
            val a = rnd.nextDouble() * Math.PI * 2; val rr = range(6f, r - 3f)
            val lx = cx + rr * cos(a).toFloat(); val lz = cz + rr * sin(a).toFloat()
            staticMesh.cylinder(lx, 0f, lz, 1.2f, 0.12f, 8, Rgb.hex(0x52B788))
        }
        // water is a "soft wall": approximated by ring of circles so the car slides around it
        val n = 24
        for (i in 0 until n) {
            val a = i * 2 * Math.PI / n
            colliders += Collider.circle(cx + (r - 3f) * cos(a).toFloat(), cz + (r - 3f) * sin(a).toFloat(), 4f)
        }
        colliders += Collider.circle(cx, cz, r - 3f)
        for (k in 0 until 6) {
            val a = rnd.nextDouble() * Math.PI * 2
            tree(cx + (r + 7f) * cos(a).toFloat(), cz + (r + 7f) * sin(a).toFloat())
        }
    }

    private fun farmBlock(x0: Float, z0: Float, x1: Float, z1: Float) {
        // crop rows
        val rows = intArrayOf(0xC9A227, 0x8AC926)
        var z = z0 + 20f; var k = 0
        while (z < z1 - 2f) {
            staticMesh.groundRect(x0 + 2f, z, x1 - 22f, z + 1.4f, 0.03f + (k % 2) * 0.005f, Rgb.hex(rows[k % 2]))
            z += 2.4f; k++
        }
        // red barn + silo
        val bx0 = x1 - 18f; val bz0 = z0 + 2f
        staticMesh.box(bx0, 0f, bz0, bx0 + 14f, 7f, bz0 + 12f, Rgb.hex(0xD62828))
        staticMesh.gableRoof(bx0 - 0.6f, bz0 - 0.6f, bx0 + 14.6f, bz0 + 12.6f, 7f, 11f, Rgb.hex(0x6D4C41), false)
        staticMesh.box(bx0 + 4.5f, 0f, bz0 + 12f, bx0 + 9.5f, 5f, bz0 + 12.2f, Rgb.hex(0xFFFFFF))
        colliders += Collider.box(bx0, bz0, bx0 + 14f, bz0 + 12f)
        staticMesh.cylinder(x0 + 6f, 0f, z0 + 7f, 3.5f, 14f, 14, Rgb.hex(0xBFC0C0))
        staticMesh.ball(x0 + 6f, 14f, z0 + 7f, 3.5f, 2.5f, 3.5f, 14, 4, Rgb.hex(0x3A86FF))
        colliders += Collider.circle(x0 + 6f, z0 + 7f, 3.6f)
        // hay bales
        for (i in 0 until 5) {
            val hx = range(x0 + 14f, x1 - 24f); val hz = range(z0 + 4f, z0 + 16f)
            staticMesh.box(hx - 1.2f, 0f, hz - 0.8f, hx + 1.2f, 1.4f, hz + 0.8f, Rgb.hex(0xF2C14E))
            colliders += Collider.circle(hx, hz, 1.2f)
        }
        // white fence posts along the field
        var fx = x0 + 2f
        while (fx < x1 - 22f) {
            staticMesh.box(fx - 0.15f, 0f, z0 + 18.6f, fx + 0.15f, 1.2f, z0 + 18.9f, Rgb.hex(0xFFFFFF))
            fx += 2.5f
        }
        staticMesh.box(x0 + 2f, 0.8f, z0 + 18.65f, x1 - 22f, 1.05f, z0 + 18.85f, Rgb.hex(0xFFFFFF))
    }

    private fun tree(x: Float, z: Float, addCollider: Boolean = true) {
        when (Zone.at(x, z)) {
            Zone.CANDY -> { if (rnd.nextBoolean()) lollipop(x, z) else candyCane(x, z); return }
            Zone.BEACH -> { palm(x, z); return }
            Zone.DINO -> { if (rnd.nextFloat() < 0.4f) { fern(x, z); return } }
            else -> {}
        }
        val kind = rnd.nextInt(3)
        val h = range(2f, 3.2f)
        staticMesh.cylinder(x, 0f, z, 0.45f, h, 6, trunk)
        val leaf = leafCols.pick()
        when (kind) {
            0 -> { // pine
                staticMesh.cone(x, h - 0.5f, z, 2.6f, 3.5f, 7, leaf.shade(0.85f), rnd.nextFloat())
                staticMesh.cone(x, h + 1.6f, z, 2f, 3f, 7, leaf.shade(0.85f), rnd.nextFloat())
            }
            1 -> staticMesh.ball(x, h + 1.8f, z, 2.6f, 2.4f, 2.6f, 7, 5, leaf, rnd)
            else -> { // lollipop tree in fun colours
                val fun_ = listOf(Rgb.hex(0xFF8FAB), Rgb.hex(0xFFD166), leaf).pick()
                staticMesh.ball(x, h + 1.4f, z, 2f, 2f, 2f, 7, 5, fun_, rnd)
            }
        }
        if (addCollider) colliders += Collider.circle(x, z, 0.7f)
    }

    // ---------------------------------------------------------------- themed decorations
    private var currentZone: Zone? = null
    private val candyCols = intArrayOf(0xFF8FC7, 0xFFC4E1, 0xB5F5EC, 0xFFE29A, 0xC9B6FF, 0xFFB3A7).map { Rgb.hex(it) }

    private fun lollipop(x: Float, z: Float) {
        val h = range(3f, 5f)
        staticMesh.cylinder(x, 0f, z, 0.18f, h, 6, Rgb.hex(0xFFFFFF))
        val r = range(1.3f, 2f)
        // a disc made of coloured rings, standing up
        val cols = listOf(candyCols.pick(), Rgb.hex(0xFFFFFF), candyCols.pick())
        for ((k, c) in cols.withIndex()) {
            val rr = r * (1f - k * 0.3f)
            staticMesh.ball(x, h + r, z, rr, rr, 0.35f + k * 0.02f, 12, 6, c)
        }
        colliders += Collider.circle(x, z, 0.5f)
    }

    private fun candyCane(x: Float, z: Float) {
        val h = range(3.5f, 5f)
        var y = 0f
        var k = 0
        while (y < h) { // red and white bands
            staticMesh.cylinder(x, y, z, 0.35f, 0.5f, 8, if (k % 2 == 0) Rgb.hex(0xE63946) else Rgb.hex(0xFFFFFF))
            y += 0.5f; k++
        }
        // the hook, as a few balls on an arc
        for (i in 0..6) {
            val a = Math.PI * i / 6
            staticMesh.ball(x + 0.8f - 0.8f * cos(a).toFloat(), h + 0.8f * sin(a).toFloat(), z, 0.38f, 0.38f, 0.38f, 8, 4,
                if (i % 2 == 0) Rgb.hex(0xE63946) else Rgb.hex(0xFFFFFF))
        }
        colliders += Collider.circle(x, z, 0.5f)
    }

    private fun gumdrop(x: Float, z: Float) {
        val r = range(1.2f, 2f)
        staticMesh.ball(x, 0f, z, r, r * 1.2f, r, 10, 6, candyCols.pick())
        colliders += Collider.circle(x, z, r * 0.9f)
    }

    private fun palm(x: Float, z: Float) {
        val h = range(5f, 7f)
        val lean = range(-0.8f, 0.8f)
        for (k in 0 until 6) { // trunk segments leaning a little
            val t = k / 6f
            staticMesh.cylinder(x + lean * t * t, h * t, z, 0.35f - 0.04f * k, h / 6f + 0.05f, 6, Rgb.hex(0x9C6B3F).shade(0.9f + 0.05f * (k % 2)))
        }
        val tx = x + lean; val ty = h
        for (i in 0 until 6) { // leaves: long flat ellipsoids drooping outwards
            val a = i * Math.PI / 3 + rnd.nextFloat() * 0.3
            val dx = cos(a).toFloat(); val dz = sin(a).toFloat()
            staticMesh.ball(tx + dx * 1.6f, ty - 0.3f, z + dz * 1.6f, 1.8f * abs(dx) + 0.35f, 0.18f, 1.8f * abs(dz) + 0.35f, 6, 3, Rgb.hex(0x2DC653))
        }
        for (i in 0 until 3) staticMesh.ball(tx + range(-0.3f, 0.3f), ty - 0.5f, z + range(-0.3f, 0.3f), 0.3f, 0.3f, 0.3f, 6, 4, Rgb.hex(0x7F5539))
        colliders += Collider.circle(x, z, 0.6f)
    }

    private fun fern(x: Float, z: Float) {
        val c = Rgb.hex(0x2D6A4F)
        for (i in 0 until 7) {
            val a = i * 2 * Math.PI / 7
            staticMesh.ball(x + cos(a).toFloat() * 1.3f, 0.9f, z + sin(a).toFloat() * 1.3f, 1.2f, 0.25f, 0.45f, 6, 3, c.shade(0.9f + 0.03f * i))
        }
        staticMesh.ball(x, 1.2f, z, 0.6f, 0.8f, 0.6f, 6, 4, c)
        colliders += Collider.circle(x, z, 0.8f)
    }

    /** A friendly long-neck or T-rex style dinosaur statue. */
    private fun dino(x: Float, z: Float, longNeck: Boolean, angle: Float) {
        val col = listOf(Rgb.hex(0x80ED99), Rgb.hex(0xFFB703), Rgb.hex(0x8ECAE6), Rgb.hex(0xC77DFF), Rgb.hex(0xFF8FAB)).pick()
        val ca = cos(angle); val sa = sin(angle)
        fun p(lx: Float, lz: Float) = floatArrayOf(x + lx * ca - lz * sa, z + lx * sa + lz * ca)
        if (longNeck) {
            val b = p(0f, 0f)
            staticMesh.ball(b[0], 3.2f, b[1], 2.6f, 1.9f, 3.6f, 12, 6, col)
            for (lz in floatArrayOf(-2f, 2f)) for (lx in floatArrayOf(-1.4f, 1.4f)) {
                val q = p(lx, lz); staticMesh.cylinder(q[0], 0f, q[1], 0.6f, 2.4f, 8, col.shade(0.9f))
            }
            for (k in 0 until 7) { // neck up and forwards
                val t = k / 6f
                val q = p(0f, 2.8f + 2.2f * t)
                staticMesh.ball(q[0], 4f + 4.5f * t, q[1], 0.75f - 0.2f * t, 0.75f - 0.2f * t, 0.75f - 0.2f * t, 8, 5, col)
            }
            val hd = p(0f, 5.6f)
            staticMesh.ball(hd[0], 8.8f, hd[1], 0.8f, 0.65f, 1.1f, 10, 6, col)
            for (k in 0 until 6) { // tail
                val t = k / 5f
                val q = p(0f, -3.2f - 3f * t)
                staticMesh.ball(q[0], 2.8f - 2f * t, q[1], 0.9f - 0.6f * t, 0.9f - 0.6f * t, 0.9f - 0.6f * t, 8, 4, col)
            }
            colliders += Collider.circle(b[0], b[1], 3f)
        } else {
            val b = p(0f, 0f)
            staticMesh.ball(b[0], 3.3f, b[1], 1.6f, 2f, 1.8f, 10, 6, col)
            for (lx in floatArrayOf(-0.9f, 0.9f)) { val q = p(lx, -0.3f); staticMesh.cylinder(q[0], 0f, q[1], 0.55f, 2f, 8, col.shade(0.9f)) }
            val hd = p(0f, 1.6f)
            staticMesh.ball(hd[0], 5.6f, hd[1], 1.1f, 1f, 1.5f, 10, 6, col)
            for (lx in floatArrayOf(-0.45f, 0.45f)) { // eyes
                val q = p(lx, 2.2f); staticMesh.ball(q[0], 6.1f, q[1], 0.25f, 0.25f, 0.25f, 6, 4, Rgb.hex(0xFFFFFF))
            }
            for (lx in floatArrayOf(-1.2f, 1.2f)) { val q = p(lx, 0.9f); staticMesh.ball(q[0], 4f, q[1], 0.25f, 0.6f, 0.25f, 6, 4, col) } // little arms
            for (k in 0 until 5) {
                val t = k / 4f
                val q = p(0f, -1.6f - 2.4f * t)
                staticMesh.ball(q[0], 2.6f - 1.6f * t, q[1], 0.9f - 0.6f * t, 0.9f - 0.6f * t, 0.9f - 0.6f * t, 8, 4, col)
            }
            colliders += Collider.circle(b[0], b[1], 2f)
        }
    }

    private fun candyPark(x0: Float, z0: Float, x1: Float, z1: Float) {
        staticMesh.groundRect(x0, z0, x1, z1, 0.02f, Rgb.hex(0xFFD6EC))
        for (k in 0 until 10) lollipop(range(x0 + 4, x1 - 4), range(z0 + 4, z1 - 4))
        for (k in 0 until 6) candyCane(range(x0 + 4, x1 - 4), range(z0 + 4, z1 - 4))
        for (k in 0 until 6) gumdrop(range(x0 + 4, x1 - 4), range(z0 + 4, z1 - 4))
        for (k in 0 until 40) { // sprinkles on the ground
            val fx = range(x0, x1); val fz = range(z0, z1)
            staticMesh.groundRect(fx, fz, fx + 0.8f, fz + 0.3f, 0.06f, candyCols.pick())
        }
    }

    private fun dinoPark(x0: Float, z0: Float, x1: Float, z1: Float) {
        val cx = (x0 + x1) / 2; val cz = (z0 + z1) / 2
        dino(cx + range(-8f, 8f), cz + range(-8f, 8f), rnd.nextBoolean(), range(0f, 6.28f))
        for (k in 0 until 8) fern(range(x0 + 3, x1 - 3), range(z0 + 3, z1 - 3))
        for (k in 0 until 3) rock(range(x0 + 3, x1 - 3), range(z0 + 3, z1 - 3), range(1f, 2f))
        // a dinosaur footprint trail
        for (k in 0 until 8) {
            val fx = x0 + 6f + k * (x1 - x0 - 12f) / 8f; val fz = z0 + 6f + (k % 2) * 2f
            staticMesh.groundRect(fx, fz, fx + 1.4f, fz + 1.8f, 0.04f, Rgb.hex(0x40916C))
        }
    }

    private fun volcanoBlock(x0: Float, z0: Float, x1: Float, z1: Float) {
        val cx = (x0 + x1) / 2; val cz = (z0 + z1) / 2
        staticMesh.cone(cx, 0f, cz, 24f, 16f, 16, Rgb.hex(0x8D6E63))
        staticMesh.cone(cx, 11f, cz, 7.5f, 5f, 16, Rgb.hex(0xFF6B35))   // glowing lava top
        staticMesh.ball(cx, 15.5f, cz, 3f, 1.5f, 3f, 10, 5, Rgb.hex(0xFFD166))
        for (k in 0 until 5) { // lava streams
            val a = k * 2 * Math.PI / 5
            staticMesh.ball(cx + 15f * cos(a).toFloat(), 5f, cz + 15f * sin(a).toFloat(), 1.2f, 4f, 1.2f, 6, 4, Rgb.hex(0xFF8C42))
        }
        colliders += Collider.circle(cx, cz, 22f)
        for (k in 0 until 6) {
            val a = rnd.nextDouble() * 2 * Math.PI
            fern(cx + 28f * cos(a).toFloat().coerceIn(-1f, 1f), cz + 28f * sin(a).toFloat())
        }
    }

    private fun beachBlock(x0: Float, z0: Float, x1: Float, z1: Float) {
        val cx = (x0 + x1) / 2; val cz = (z0 + z1) / 2
        staticMesh.groundRect(x0, z0, x1, z1, 0.02f, Rgb.hex(0xF7E7B4))
        // a pool of sea-blue water with little waves
        val r = 13f
        val seg = 24
        for (i in 0 until seg) {
            val a0 = i * 2 * Math.PI / seg; val a1 = (i + 1) * 2 * Math.PI / seg
            staticMesh.tri(cx, 0.07f, cz, cx + r * cos(a0).toFloat(), 0.07f, cz + r * 0.8f * sin(a0).toFloat(),
                cx + r * cos(a1).toFloat(), 0.07f, cz + r * 0.8f * sin(a1).toFloat(), Rgb.hex(0x48CAE4), cx, -1f, cz)
        }
        for (k in 0 until 6) staticMesh.groundRect(cx - 6f + range(-3f, 3f), cz + range(-7f, 7f), cx + range(0f, 6f), cz + 0f + range(-7f, 7f) + 0.4f, 0.09f, Rgb.hex(0xCAF0F8))
        colliders += Collider.circle(cx, cz, r * 0.8f)
        for (k in 0 until 5) palm(range(x0 + 3, x1 - 3), if (rnd.nextBoolean()) range(z0 + 2, z0 + 7) else range(z1 - 7, z1 - 2))
        for (k in 0 until 4) umbrella(range(x0 + 4, x1 - 4), if (rnd.nextBoolean()) range(z0 + 8, z0 + 12) else range(z1 - 12, z1 - 8))
    }

    private fun umbrella(x: Float, z: Float) {
        staticMesh.cylinder(x, 0f, z, 0.12f, 3f, 6, Rgb.hex(0xFFFFFF))
        val cols = listOf(Rgb.hex(0xFF006E), Rgb.hex(0xFFFFFF))
        for (i in 0 until 8) {
            val a0 = i * Math.PI / 4; val a1 = (i + 1) * Math.PI / 4
            staticMesh.tri(x, 3.6f, z, x + 2.4f * cos(a0).toFloat(), 2.8f, z + 2.4f * sin(a0).toFloat(),
                x + 2.4f * cos(a1).toFloat(), 2.8f, z + 2.4f * sin(a1).toFloat(), cols[i % 2], x, 0f, z)
        }
        // towel and beach ball
        staticMesh.groundRect(x + 1f, z - 0.8f, x + 3f, z + 0.8f, 0.08f, listOf(Rgb.hex(0x3A86FF), Rgb.hex(0xFFBE0B)).pick())
        staticMesh.ball(x - 1.5f, 0.5f, z + 1f, 0.5f, 0.5f, 0.5f, 8, 6, Rgb.hex(0xFF5DA2), rnd)
        colliders += Collider.circle(x, z, 0.4f)
    }

    // ---------------------------------------------------------------- road features
    /** Chooses places on the roads for ramps, boosters, paint puddles, animal crossings and the car wash. */
    private fun buildRoadFeatures() {
        val slots = ArrayList<RoadSpot>()
        for (r in roads) for (k in 0 until roads.size - 1) {
            val a = roads[k]; val b = roads[k + 1]
            for (f in floatArrayOf(0.25f, 0.5f, 0.75f)) {
                val t = a + (b - a) * f
                slots += RoadSpot(r, t, 0f, 1f)   // on a north-south road
                slots += RoadSpot(t, r, 1f, 0f)   // on an east-west road
            }
        }
        java.util.Collections.shuffle(slots, rnd)
        // the car wash goes on a town road, near the start
        val wash = slots.first { abs(it.x) < 60f && abs(it.z) < 60f && abs(it.x) + abs(it.z) > 30f }
        slots.remove(wash)
        carWash = wash
        buildCarWash(wash)
        fun take(n: Int, use: (RoadSpot) -> Unit) {
            var made = 0
            val it = slots.iterator()
            while (it.hasNext() && made < n) {
                val sp = it.next()
                if (abs(sp.x) < 15f && abs(sp.z) < 15f) continue
                if (hypot(sp.x - wash.x, sp.z - wash.z) < 20f) continue
                it.remove(); use(sp); made++
            }
        }
        take(10) { sp ->
            val sgn = if (rnd.nextBoolean()) 1f else -1f
            ramps += RoadSpot(sp.x, sp.z, sp.dx * sgn, sp.dz * sgn); buildRamp(sp)
        }
        take(16) { sp -> boosters += sp }
        take(14) { sp ->
            val c = CAR_COLOURS[rnd.nextInt(CAR_COLOURS.size)]
            puddles += Puddle(sp.x, sp.z, c); buildPuddle(sp.x, sp.z, Rgb.hex(c))
        }
        take(18) { sp ->
            // walk across the road, from kerb to kerb and a bit beyond
            val px = sp.dz; val pz = sp.dx // perpendicular to the road
            val h = ROAD_W / 2f + 3f
            animalPaths += AnimalPath(sp.x - px * h, sp.z - pz * h, sp.x + px * h, sp.z + pz * h, rnd.nextBoolean())
        }
    }

    /** A hump ramp: up one side, down the other, so it works from both directions. */
    private fun buildRamp(sp: RoadSpot) {
        val half = RAMP_LEN / 2f; val w = ROAD_W / 2f - 0.5f
        val px = sp.dz; val pz = sp.dx
        fun pt(along: Float, across: Float, y: Float) = floatArrayOf(sp.x + sp.dx * along + px * across, y, sp.z + sp.dz * along + pz * across)
        val steps = 8
        for (k in 0 until steps) {
            val a0 = -half + RAMP_LEN * k / steps; val a1 = -half + RAMP_LEN * (k + 1) / steps
            val y0 = rampHeight(a0); val y1 = rampHeight(a1)
            val col = if (k % 2 == 0) Rgb.hex(0xFFBE0B) else Rgb.hex(0x2B2D42)
            val p0 = pt(a0, -w, y0); val p1 = pt(a1, -w, y1); val p2 = pt(a1, w, y1); val p3 = pt(a0, w, y0)
            staticMesh.tri(p0[0], p0[1], p0[2], p1[0], p1[1], p1[2], p2[0], p2[1], p2[2], col, sp.x, -5f, sp.z)
            staticMesh.tri(p0[0], p0[1], p0[2], p2[0], p2[1], p2[2], p3[0], p3[1], p3[2], col, sp.x, -5f, sp.z)
            for (side in floatArrayOf(-w, w)) { // side walls
                val q0 = pt(a0, side, 0.05f); val q1 = pt(a1, side, 0.05f); val q2 = pt(a1, side, y1); val q3 = pt(a0, side, y0)
                val hx = sp.x; val hz = sp.z
                staticMesh.tri(q0[0], q0[1], q0[2], q1[0], q1[1], q1[2], q2[0], q2[1], q2[2], Rgb.hex(0xE85D04), hx, 0.3f, hz)
                staticMesh.tri(q0[0], q0[1], q0[2], q2[0], q2[1], q2[2], q3[0], q3[1], q3[2], Rgb.hex(0xE85D04), hx, 0.3f, hz)
            }
        }
    }

    private fun buildPuddle(x: Float, z: Float, c: Rgb) {
        // a splat: one big blob and a few drops
        staticMesh.ball(x, 0.02f, z, 2.6f, 0.08f, 2.2f, 12, 3, c)
        for (k in 0 until 6) {
            val a = rnd.nextDouble() * 2 * Math.PI; val d = range(2.6f, 3.6f)
            staticMesh.ball(x + d * cos(a).toFloat(), 0.02f, z + d * sin(a).toFloat(), range(0.3f, 0.6f), 0.06f, range(0.3f, 0.6f), 8, 2, c)
        }
    }

    /** An arch over the road with spinning-brush posts and a striped roof. */
    private fun buildCarWash(sp: RoadSpot) {
        val px = sp.dz; val pz = sp.dx
        val half = ROAD_W / 2f + 1f
        for (side in floatArrayOf(-half, half)) {
            val cx = sp.x + px * side; val cz = sp.z + pz * side
            staticMesh.boxC(cx, 2.5f, cz, 0.6f + abs(sp.dx) * 2.4f, 2.5f, 0.6f + abs(sp.dz) * 2.4f, Rgb.hex(0x3A86FF))
            colliders += Collider.box(cx - 0.6f - abs(sp.dx) * 2.4f, cz - 0.6f - abs(sp.dz) * 2.4f, cx + 0.6f + abs(sp.dx) * 2.4f, cz + 0.6f + abs(sp.dz) * 2.4f)
        }
        // roof with candy stripes
        for (k in 0 until 6) {
            val a = -3f + k
            val c = if (k % 2 == 0) Rgb.hex(0xFFFFFF) else Rgb.hex(0x00B4D8)
            val x0 = sp.x + sp.dx * a - px * (half + 0.6f); val z0 = sp.z + sp.dz * a - pz * (half + 0.6f)
            val x1 = sp.x + sp.dx * (a + 1f) + px * (half + 0.6f); val z1 = sp.z + sp.dz * (a + 1f) + pz * (half + 0.6f)
            staticMesh.box(minOf(x0, x1), 5f, minOf(z0, z1), maxOf(x0, x1), 5.8f, maxOf(z0, z1), c)
        }
        // soap bubbles on the roof
        for (k in 0 until 8) staticMesh.ball(sp.x + range(-4f, 4f), 6.2f, sp.z + range(-4f, 4f), 0.7f, 0.7f, 0.7f, 8, 5, Rgb.hex(0xE0FBFC))
        // hanging soft brushes (visual only)
        for (side in floatArrayOf(-2.5f, 2.5f)) {
            val cx = sp.x + px * side; val cz = sp.z + pz * side
            staticMesh.cylinder(cx, 2.2f, cz, 0.9f, 2.8f, 10, Rgb.hex(0xFF5DA2))
        }
    }

    /** Ramp surface height at a distance along it (from its centre). */
    fun rampHeight(along: Float): Float {
        val t = 1f - abs(along) / (RAMP_LEN / 2f)
        return (t.coerceIn(0f, 1f) * RAMP_H)
    }

    // ---------------------------------------------------------------- pickup spots
    private fun buildPickupSpots() {
        var tries = 0
        while (heartSpots.size < 20 && tries++ < 4000) {
            val x = range(-HALF + 15f, HALF - 15f); val z = range(-HALF + 15f, HALF - 15f)
            if (!blockedRaw(x, z, 3f) && heartSpots.none { hypot(it[0] - x, it[1] - z) < 35f }) heartSpots += floatArrayOf(x, z)
        }
        tries = 0
        while (balloonSpots.size < 28 && tries++ < 4000) {
            val x = range(-HALF + 10f, HALF - 10f); val z = range(-HALF + 10f, HALF - 10f)
            if (!blockedRaw(x, z, 2.5f) && balloonSpots.none { hypot(it[0] - x, it[1] - z) < 20f }) balloonSpots += floatArrayOf(x, z)
        }
    }

    private val rockCols = intArrayOf(0xADB5BD, 0x9AA5B1, 0xC9CED6, 0xB8A99A).map { Rgb.hex(it) }

    /** A chunky cartoon stone. */
    private fun rock(x: Float, z: Float, size: Float) {
        staticMesh.ball(x, size * 0.25f, z, size, size * 0.8f, size * 0.9f, 6, 4, rockCols.pick(), rnd)
        colliders += Collider.circle(x, z, size * 0.85f)
    }

    /** A small round pond with a sandy edge, a duck-yellow float and reeds. */
    private fun pond(cx: Float, cz: Float, r: Float) {
        val seg = 18
        for (i in 0 until seg) {
            val a0 = i * 2 * Math.PI / seg; val a1 = (i + 1) * 2 * Math.PI / seg
            val c0 = cos(a0).toFloat(); val s0 = sin(a0).toFloat(); val c1 = cos(a1).toFloat(); val s1 = sin(a1).toFloat()
            staticMesh.tri(cx, 0.03f, cz, cx + (r + 1.5f) * c0, 0.03f, cz + (r + 1.5f) * s0, cx + (r + 1.5f) * c1, 0.03f, cz + (r + 1.5f) * s1, Rgb.hex(0xF4E1A1), cx, -1f, cz)
            staticMesh.tri(cx, 0.08f, cz, cx + r * c0, 0.08f, cz + r * s0, cx + r * c1, 0.08f, cz + r * s1, Rgb.hex(0x4FC3F7), cx, -1f, cz)
        }
        for (k in 0 until 5) {
            val a = rnd.nextDouble() * Math.PI * 2
            val rx = cx + (r + 0.8f) * cos(a).toFloat(); val rz = cz + (r + 0.8f) * sin(a).toFloat()
            staticMesh.box(rx - 0.1f, 0f, rz - 0.1f, rx + 0.1f, 1.6f, rz + 0.1f, Rgb.hex(0x6A994E))
            staticMesh.box(rx - 0.15f, 1.2f, rz - 0.15f, rx + 0.15f, 1.7f, rz + 0.15f, Rgb.hex(0x7F5539))
        }
        // a rubber duck!
        staticMesh.ball(cx + r * 0.3f, 0.35f, cz, 0.6f, 0.45f, 0.75f, 8, 4, Rgb.hex(0xFFD60A))
        staticMesh.ball(cx + r * 0.3f, 0.95f, cz + 0.45f, 0.35f, 0.35f, 0.35f, 8, 4, Rgb.hex(0xFFD60A))
        staticMesh.boxC(cx + r * 0.3f, 0.9f, cz + 0.85f, 0.12f, 0.06f, 0.15f, Rgb.hex(0xFB5607))
        colliders += Collider.circle(cx, cz, r)
    }

    private fun buildOuterRing() {
        // trees between the last road and the edge
        val inner = roads.last() + ROAD_W / 2f + 4f
        var placed = 0
        while (placed < 140) {
            val x = range(-HALF, HALF); val z = range(-HALF, HALF)
            if (abs(x) < inner && abs(z) < inner) continue
            tree(x, z); placed++
        }
        placed = 0
        while (placed < 50) {
            val x = range(-HALF + 5f, HALF - 5f); val z = range(-HALF + 5f, HALF - 5f)
            if (abs(x) < inner && abs(z) < inner) continue
            if (blockedRaw(x, z, 3f)) continue
            rock(x, z, range(0.8f, 2.2f)); placed++
        }
        placed = 0
        while (placed < 6) {
            val x = range(-HALF + 15f, HALF - 15f); val z = range(-HALF + 15f, HALF - 15f)
            if (abs(x) < inner + 6f && abs(z) < inner + 6f) continue
            if (blockedRaw(x, z, 12f)) continue
            pond(x, z, range(5f, 8f)); placed++
        }
        // rolling hills beyond the edge (visual only; the edge itself is a soft wall)
        val hillCols = listOf(Rgb.hex(0x57CC99), Rgb.hex(0x38A3A5), Rgb.hex(0x80ED99))
        val n = 48
        for (i in 0 until n) {
            val a = i * 2 * Math.PI / n
            val rr = HALF * 1.5f + range(0f, 30f)
            val hx = rr * cos(a).toFloat(); val hz = rr * sin(a).toFloat()
            val r = range(40f, 70f)
            staticMesh.ball(hx, 0f, hz, r, range(20f, 45f), r, 10, 6, hillCols.pick(), rnd)
        }
        // low striped fence around the world edge
        val e = HALF
        var t = -e
        var k = 0
        while (t < e) {
            val c = if (k % 2 == 0) Rgb.hex(0xFFFFFF) else Rgb.hex(0xE63946)
            staticMesh.box(t, 0f, -e - 0.5f, t + 4f, 1f, -e, c)
            staticMesh.box(t, 0f, e, t + 4f, 1f, e + 0.5f, c)
            staticMesh.box(-e - 0.5f, 0f, t, -e, 1f, t + 4f, c)
            staticMesh.box(e, 0f, t, e + 0.5f, 1f, t + 4f, c)
            t += 4f; k++
        }
    }

    // ---------------------------------------------------------------- stars
    private fun spawnStars() {
        stars.clear()
        var tries = 0
        while (stars.size < STAR_COUNT && tries < 5000) {
            tries++
            val onRoad = rnd.nextFloat() < 0.7f
            val (x, z) = if (onRoad) {
                val r = roads[rnd.nextInt(roads.size)]
                val t = range(roads.first(), roads.last())
                if (rnd.nextBoolean()) r to t else t to r
            } else {
                range(-HALF + 10f, HALF - 10f) to range(-HALF + 10f, HALF - 10f)
            }
            if (abs(x) < 15f && abs(z) < 15f) continue // not right at the start
            if (blocked(x, z, 3f)) continue
            if (stars.any { (it.x - x) * (it.x - x) + (it.z - z) * (it.z - z) < 30f * 30f }) continue
            stars += Star(x, z)
        }
    }

    fun respawnStars() = spawnStars()

    // ---------------------------------------------------------------- collision
    private fun key(cx: Int, cz: Int) = (cx + 1000) * 4096 + (cz + 1000)

    private fun addToGrid(c: Collider) {
        val gx0 = Math.floorDiv(c.x0.toInt(), CELL.toInt()) - 1; val gx1 = Math.floorDiv(c.x1.toInt(), CELL.toInt()) + 1
        val gz0 = Math.floorDiv(c.z0.toInt(), CELL.toInt()) - 1; val gz1 = Math.floorDiv(c.z1.toInt(), CELL.toInt()) + 1
        for (gx in gx0..gx1) for (gz in gz0..gz1) grid.getOrPut(key(gx, gz)) { ArrayList() }.add(c)
    }

    fun nearby(x: Float, z: Float): List<Collider> =
        grid[key(Math.floorDiv(x.toInt(), CELL.toInt()), Math.floorDiv(z.toInt(), CELL.toInt()))] ?: emptyList()

    /** Slow check used during generation, before the grid is built. */
    private fun blockedRaw(x: Float, z: Float, r: Float) = colliders.any { penetration(it, x, z, r) != null }

    fun blocked(x: Float, z: Float, r: Float): Boolean = nearby(x, z).any { penetration(it, x, z, r) != null }

    /**
     * If a circle (x, z, r) overlaps the collider, returns the push-out vector
     * (dx, dz) that separates them, else null.
     */
    fun penetration(c: Collider, x: Float, z: Float, r: Float): FloatArray? {
        if (c.r > 0f) {
            val dx = x - c.cx; val dz = z - c.cz
            val d = sqrt(dx * dx + dz * dz)
            val min = r + c.r
            if (d >= min) return null
            if (d < 1e-4f) return floatArrayOf(min, 0f)
            return floatArrayOf(dx / d * (min - d), dz / d * (min - d))
        }
        val px = x.coerceIn(c.x0, c.x1); val pz = z.coerceIn(c.z0, c.z1)
        val dx = x - px; val dz = z - pz
        val d2 = dx * dx + dz * dz
        if (d2 >= r * r) return null
        if (d2 > 1e-8f) {
            val d = sqrt(d2)
            return floatArrayOf(dx / d * (r - d), dz / d * (r - d))
        }
        // centre inside the box: push out along the shallowest side
        val l = x - c.x0 + r; val rr = c.x1 - x + r; val t = z - c.z0 + r; val b = c.z1 - z + r
        val m = minOf(minOf(l, rr), minOf(t, b))
        return when (m) {
            l -> floatArrayOf(-l, 0f)
            rr -> floatArrayOf(rr, 0f)
            t -> floatArrayOf(0f, -t)
            else -> floatArrayOf(0f, b)
        }
    }

    // Runs last so every property above (palettes etc.) is initialised first.
    init {
        buildGround()
        buildRoads()
        buildBlocks()
        buildOuterRing()
        buildRoadFeatures()
        buildPickupSpots()
        for (c in colliders) addToGrid(c)
        spawnStars()
    }

    companion object {
        const val HALF = 300f
        const val ROAD_W = 10f
        const val CELL = 16f
        const val STAR_COUNT = 30
        const val RAMP_LEN = 9f
        const val RAMP_H = 1.3f
    }
}
