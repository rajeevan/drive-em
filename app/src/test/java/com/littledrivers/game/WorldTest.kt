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

    /** Going from forwards to backwards must brake to a full stop, pause, then reverse. */
    @Test
    fun brakesBeforeReversing() {
        val open = World()
        val car = Car()
        car.x = 0f; car.z = -40f // straight road ahead, nothing in the way
        val input = GameInput()
        input.throttle = 1f
        repeat(120) { car.update(1f / 60f, input, open) }
        assertTrue(car.speed > 5f)
        input.throttle = -1f
        var sawStop = false
        var squealed = false
        var frames = 0
        while (car.gear > 0 && frames < 600) {
            car.update(1f / 60f, input, open)
            if (car.brakeSqueal) squealed = true
            assertTrue("never moves backwards before the gear changes", car.speed >= 0f)
            if (car.speed == 0f) sawStop = true
            assertTrue(car.braking || car.gear < 0)
            frames++
        }
        assertTrue(sawStop); assertTrue(squealed); assertTrue(car.reversing)
        repeat(60) { car.update(1f / 60f, input, open) }
        assertTrue(car.speed < -1f)
        // and back to forwards: brake again first
        input.throttle = 1f
        car.update(1f / 60f, input, open)
        assertTrue(car.braking)
        assertTrue(car.reversing)
    }

    /** Standing still and asking for reverse: no brakes, no waiting, just reverse. */
    @Test
    fun reversesStraightAwayWhenStopped() {
        val car = Car()
        val input = GameInput()
        input.throttle = -1f
        car.update(1f / 60f, input, World())
        assertTrue(car.reversing)
        assertFalse(car.braking)
    }

    /** Every car shape builds without errors and has a sensible size. */
    @Test
    fun allCarShapesBuild() {
        for (shape in CarShape.entries) {
            val body = CarModel.buildBody(shape, Rgb.hex(0x3A86FF))
            assertTrue(body.isNotEmpty())
            for (i in body.indices step MeshBuilder.FLOATS_PER_VERTEX) {
                assertFalse("NaN in ${shape.name}", body[i].isNaN() || body[i + 1].isNaN() || body[i + 2].isNaN() || body[i + 3].isNaN())
                assertTrue(body[i + 1] >= 0f && body[i + 1] < 3f)
            }
        }
    }

    /**
     * Records the engine while a car pulls away at full throttle on an open road,
     * changing up through the gears, then lifts off and coasts: the same path as in the game.
     */
    private fun driveRecording(kind: EngineSound): ShortArray {
        val rate = 22050
        val world = World()
        val car = Car(); car.z = -40f
        val input = GameInput()
        val gearbox = Gearbox()
        val model = EngineModel(kind, rate)
        val seconds = 11f
        val frame = 1f / 60f
        val perFrame = (rate * frame).toInt()
        val out = ShortArray((seconds / frame).toInt() * perFrame)
        val buf = FloatArray(perFrame)
        var o = 0
        var t = 0f
        while (o + perFrame <= out.size) {
            input.throttle = if (t in 1f..8f) 1f else 0f
            car.update(frame, input, world)
            gearbox.update(frame, car.speed, Car.MAX_SPEED, input.throttle, car.reversing, car.braking)
            car.accelScale = gearbox.accelFactor
            model.targetRpm01 = gearbox.rpm; model.targetLoad = gearbox.load; model.targetVolume = 0.9f
            model.render(buf, perFrame)
            for (i in 0 until perFrame) out[o + i] = (buf[i].coerceIn(-1f, 1f) * 32000f).toInt().toShort()
            o += perFrame; t += frame
        }
        return out
    }

    /** The gearbox changes up as the car speeds up, and the revs dip at each change. */
    @Test
    fun gearboxShiftsUpWithRevDips() {
        val world = World()
        val car = Car(); car.z = -40f
        val input = GameInput(); input.throttle = 1f
        val gb = Gearbox()
        var shifts = 0; var last = 0; var dipSeen = false; var prevRpm = 0f
        repeat(60 * 7) {
            car.update(1f / 60f, input, world)
            gb.update(1f / 60f, car.speed, Car.MAX_SPEED, input.throttle, car.reversing, car.braking)
            car.accelScale = gb.accelFactor
            if (gb.gear != last) { shifts++; last = gb.gear }
            if (gb.shifting && gb.rpm < prevRpm - 0.005f) dipSeen = true
            prevRpm = gb.rpm
        }
        assertTrue("expected several gear changes, got $shifts", shifts >= 3)
        assertTrue(dipSeen)
    }

    /** Dumps meshes for the offline preview renderer (only when PREVIEW_DIR is set). */
    @Test
    fun dumpMeshes() {
        val dir = System.getenv("PREVIEW_DIR") ?: return
        fun dump(name: String, data: FloatArray) = DataOutputStream(File(dir, "$name.bin").outputStream().buffered()).use { o ->
            for (f in data) o.writeFloat(f)
        }
        dump("world", world.staticMesh.toArray())
        dump("car", CarModel.buildBody(CarShape.CLASSIC, Rgb.hex(0xE63946)))
        dump("wheel", CarModel.buildWheel(CarShape.CLASSIC))
        for (e in EngineSound.entries) File(dir, "engine_${e.name.lowercase()}.wav").writeBytes(Synth.wav(driveRecording(e)))
        for ((n, pcm) in listOf("squeal" to Synth.brakeSqueal(), "reverse" to Synth.reverseBeep()))
            File(dir, "$n.wav").writeBytes(Synth.wav(pcm))
        for (shape in CarShape.entries) {
            dump("car_${shape.name.lowercase()}", CarModel.buildBody(shape, Rgb.hex(0xE63946)))
            dump("wheel_${shape.name.lowercase()}", CarModel.buildWheel(shape))
        }
        File(dir, "stars.txt").writeText(world.stars.joinToString("\n") { "${it.x} ${it.z}" })
    }
}
