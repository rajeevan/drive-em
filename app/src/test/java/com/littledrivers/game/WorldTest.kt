package com.littledrivers.game

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.DataOutputStream
import java.io.File
import java.util.Random
import kotlin.math.abs

class WorldTest {
    private val world = World()

    @Test
    fun starsAreSpawnedAndReachable() {
        assertEquals(World.STAR_COUNT, world.stars.size)
        for (s in world.stars) assertFalse("star inside an obstacle at ${s.x},${s.z}", world.blocked(s.x, s.z, 1.5f))
    }

    @Test
    fun startPositionIsFree() {
        assertFalse(world.blocked(0f, 0f, Car.RADIUS))
    }

    /** Drive around randomly for a long time: the car must never end up inside anything or outside the world. */
    @Test
    fun carNeverGetsStuck() {
        val car = Car()
        val input = GameInput()
        val rnd = Random(1)
        var bumps = 0
        var stuckFrames = 0
        var lastX = 0f; var lastZ = 0f
        for (frame in 0 until 60 * 60 * 10) {
            if (frame % 90 == 0) {
                input.steer = (rnd.nextInt(3) - 1).toFloat()
                input.throttle = if (rnd.nextFloat() < 0.8f) 1f else -1f
            }
            if (car.update(1f / 60f, input, world) > 0f) bumps++
            assertTrue(abs(car.x) <= World.HALF && abs(car.z) <= World.HALF)
            for (c in world.nearby(car.x, car.z)) {
                val p = world.penetration(c, car.x, car.z, Car.RADIUS * 0.8f)
                assertTrue("car inside obstacle at ${car.x},${car.z}", p == null)
            }
            if (frame % 600 == 599) {
                val moved = abs(car.x - lastX) + abs(car.z - lastZ)
                if (moved < 2f) stuckFrames++
                lastX = car.x; lastZ = car.z
            }
        }
        println("bumps=$bumps stuckWindows=$stuckFrames")
        assertTrue(bumps > 0)
    }

    /** Dumps meshes for the offline preview renderer (only when PREVIEW_DIR is set). */
    @Test
    fun dumpMeshes() {
        val dir = System.getenv("PREVIEW_DIR") ?: return
        fun dump(name: String, data: FloatArray) = DataOutputStream(File(dir, "$name.bin").outputStream().buffered()).use { o ->
            for (f in data) o.writeFloat(f)
        }
        dump("world", world.staticMesh.toArray())
        dump("car", Car.buildBody(Rgb.hex(0xE63946)))
        dump("wheel", Car.buildWheel())
        File(dir, "stars.txt").writeText(world.stars.joinToString("\n") { "${it.x} ${it.z}" })
    }
}
