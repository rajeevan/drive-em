package com.littledrivers.game

import java.util.Random
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin

/** Something fun that happened this frame; the renderer turns it into sound and sparkle. */
class FunEvent(val type: Type, val x: Float, val z: Float, val colour: Int = 0) {
    enum class Type { BOOST, HEART, BALLOON, PAINT, WASH, RAMP_JUMP, LAND, ANIMAL_DUCK, ANIMAL_CHICKEN, CAUGHT, ZONE }
}

class Heart(val x: Float, val z: Float) { var gone = false; var back = 0f }
class Balloon(val x: Float, val z: Float, var colour: Int) { var popped = false; var back = 0f; var popAt = 0f }

class Animal(val path: AnimalPath) {
    var t = 0f            // 0..1 along the path
    var dir = 1
    var wait = 0f
    var hop = 0f; var hopV = 0f
    var shooCooldown = 0f
    var flee = 0f         // sideways push when the car comes close
    val duck get() = path.duck
    val x get() = path.x0 + (path.x1 - path.x0) * t + fleeX
    val z get() = path.z0 + (path.z1 - path.z0) * t + fleeZ
    var fleeX = 0f; var fleeZ = 0f
    val heading get() = atan2((path.x1 - path.x0) * dir, (path.z1 - path.z0) * dir)
    var waddle = 0f
}

/**
 * The cheeky car in police-chase mode. It drives along the road grid,
 * picks turns that take it away from the police car, and slows down when
 * it gets too far ahead so it can always be caught.
 */
class Robber(private val roads: FloatArray, private val rnd: Random) {
    var x = 0f; var z = 0f; var heading = 0f; var speed = 0f
    private var ix = 0; private var iz = 0         // the intersection we are driving towards
    private var fromIx = 0; private var fromIz = 0
    var wheelSpin = 0f

    fun placeFar(px: Float, pz: Float) {
        var best = 0 to 0; var bestD = -1f
        repeat(12) {
            val a = rnd.nextInt(roads.size); val b = rnd.nextInt(roads.size)
            val d = hypot(roads[a] - px, roads[b] - pz)
            if (d > bestD && d < 260f) { bestD = d; best = a to b }
        }
        fromIx = best.first; fromIz = best.second
        x = roads[fromIx]; z = roads[fromIz]
        pickNext(px, pz)
    }

    private fun pickNext(px: Float, pz: Float) {
        val options = listOf(1 to 0, -1 to 0, 0 to 1, 0 to -1)
            .map { (dx, dz) -> (fromIx + dx) to (fromIz + dz) }
            .filter { (a, b) -> a in roads.indices && b in roads.indices }
        val noUturn = options.filter { !(it.first == ix && it.second == iz) || options.size == 1 }
        val pick = if (rnd.nextFloat() < 0.65f) noUturn.maxByOrNull { hypot(roads[it.first] - px, roads[it.second] - pz) }!!
        else noUturn[rnd.nextInt(noUturn.size)]
        ix = pick.first; iz = pick.second
    }

    fun update(dt: Float, px: Float, pz: Float) {
        val d = hypot(x - px, z - pz)
        val target = when { d > 90f -> 6f; d > 45f -> 10f; d < 20f -> 15f; else -> 12.5f }
        speed += (target - speed) * minOf(1f, dt * 1.5f)
        val tx = roads[ix]; val tz = roads[iz]
        val dx = tx - x; val dz = tz - z
        val dist = hypot(dx, dz)
        if (dist < speed * dt + 0.01f) {
            x = tx; z = tz
            val oldIx = fromIx; val oldIz = fromIz
            fromIx = ix; fromIz = iz
            ix = oldIx; iz = oldIz // so pickNext avoids going straight back
            pickNext(px, pz)
            return
        }
        val want = atan2(dx, dz)
        var dh = want - heading
        while (dh > Math.PI) dh -= (2 * Math.PI).toFloat()
        while (dh < -Math.PI) dh += (2 * Math.PI).toFloat()
        heading += dh * minOf(1f, dt * 8f)
        // drive in the right-hand lane
        x += dx / dist * speed * dt; z += dz / dist * speed * dt
        wheelSpin += speed * dt / 0.58f
    }

    /** Position with a lane offset, for drawing and catching. */
    val laneX get() = x - cos(heading) * 2.5f
    val laneZ get() = z + sin(heading) * 2.5f
}

/**
 * All the extra fun on the map: booster pads, hearts, balloons, paint puddles,
 * the car wash, ramps, animals and (in police mode) the cheeky car.
 */
class Extras(val world: World, seed: Long = 11L) {
    private val rnd = Random(seed)
    val hearts = world.heartSpots.map { Heart(it[0], it[1]) }
    val balloons = world.balloonSpots.map { Balloon(it[0], it[1], CAR_COLOURS[rnd.nextInt(CAR_COLOURS.size)]) }
    val animals = world.animalPaths.map { Animal(it).apply { t = rnd.nextFloat(); wait = rnd.nextFloat() * 3f } }
    val robber = Robber(world.roads, rnd)
    private val boosterCooldown = FloatArray(world.boosters.size)
    private var inWash = false
    private var lastPuddle = -1
    private var airborne = false
    private var rampIndex = -1
    var zone = Zone.TOWN
        private set
    var caught = 0
        private set
    var police = false
        set(v) { if (v && !field) robber.placeFar(0f, 0f); field = v }
    var time = 0f
        private set

    fun update(dt: Float, car: Car, events: MutableList<FunEvent>) {
        time += dt
        val cx = car.x; val cz = car.z

        // zone changes
        val z = Zone.at(cx, cz)
        if (z != zone) { zone = z; events += FunEvent(FunEvent.Type.ZONE, cx, cz) }

        // boosters
        for ((i, b) in world.boosters.withIndex()) {
            if (boosterCooldown[i] > 0f) { boosterCooldown[i] -= dt; continue }
            if (hypot(b.x - cx, b.z - cz) < 4f && car.speed > 1f) {
                car.boostTime = BOOST_TIME
                boosterCooldown[i] = 1.5f
                events += FunEvent(FunEvent.Type.BOOST, cx, cz)
            }
        }

        // hearts
        for (h in hearts) {
            if (h.gone) { if (time > h.back) h.gone = false; continue }
            if (hypot(h.x - cx, h.z - cz) < 3.2f) {
                h.gone = true; h.back = time + 40f
                events += FunEvent(FunEvent.Type.HEART, h.x, h.z)
            }
        }

        // balloons
        for (b in balloons) {
            if (b.popped) { if (time > b.back) { b.popped = false; b.colour = CAR_COLOURS[rnd.nextInt(CAR_COLOURS.size)] }; continue }
            if (hypot(b.x - cx, b.z - cz) < 2.8f) {
                b.popped = true; b.popAt = time; b.back = time + 30f
                events += FunEvent(FunEvent.Type.BALLOON, b.x, b.z, b.colour)
            }
        }

        // paint puddles: drive through one to change colour
        var onPuddle = -1
        for ((i, p) in world.puddles.withIndex()) if (hypot(p.x - cx, p.z - cz) < 3f) onPuddle = i
        if (onPuddle >= 0 && onPuddle != lastPuddle && car.hop < 0.3f) {
            val p = world.puddles[onPuddle]
            events += FunEvent(FunEvent.Type.PAINT, cx, cz, p.colour)
        }
        lastPuddle = onPuddle

        // car wash: back to your own colour, all clean and sparkly
        val w = world.carWash
        val along = (cx - w.x) * w.dx + (cz - w.z) * w.dz
        val across = (cx - w.x) * w.dz + (cz - w.z) * w.dx
        val nowInWash = abs(along) < 3f && abs(across) < World.ROAD_W / 2f
        if (nowInWash && !inWash) events += FunEvent(FunEvent.Type.WASH, cx, cz)
        inWash = nowInWash

        // ramps: ride up the hump, fly off the top
        var onRamp = -1
        var rampY = 0f
        for ((i, r) in world.ramps.withIndex()) {
            val a = (cx - r.x) * r.dx + (cz - r.z) * r.dz
            val c = (cx - r.x) * r.dz + (cz - r.z) * r.dx
            if (abs(a) < World.RAMP_LEN / 2f && abs(c) < World.ROAD_W / 2f) {
                onRamp = i
                rampY = world.rampHeight(a)
                // launch when passing the peak with some speed
                val vAlong = car.speed * (kotlin.math.sin(car.heading) * r.dx + kotlin.math.cos(car.heading) * r.dz)
                val goingOut = (a > 0f && vAlong > 0f) || (a < 0f && vAlong < 0f)
                if (goingOut && abs(a) < 1.2f && abs(car.speed) > 6f && !airborne) {
                    car.launch(2.5f + abs(car.speed) * 0.42f)
                    airborne = true
                    events += FunEvent(FunEvent.Type.RAMP_JUMP, cx, cz)
                }
            }
        }
        if (onRamp >= 0 && !airborne && car.hop < rampY) car.rideOn(rampY)
        rampIndex = onRamp
        if (airborne && car.hop <= 0.01f && time > 0f) {
            airborne = false
            events += FunEvent(FunEvent.Type.LAND, cx, cz)
        }

        // animals: walk across the road, wait, walk back; hop out of the way of the car
        for (a in animals) {
            a.waddle += dt * 9f
            if (a.wait > 0f) a.wait -= dt else {
                a.t += a.dir * dt * 0.08f
                if (a.t > 1f) { a.t = 1f; a.dir = -1; a.wait = 2f + rnd.nextFloat() * 5f }
                if (a.t < 0f) { a.t = 0f; a.dir = 1; a.wait = 2f + rnd.nextFloat() * 5f }
            }
            if (a.shooCooldown > 0f) a.shooCooldown -= dt
            val d = hypot(a.x - cx, a.z - cz)
            if (d < 7f && abs(car.speed) > 2f && a.shooCooldown <= 0f) {
                a.hopV = 5f; a.shooCooldown = 2.5f
                events += FunEvent(if (a.duck) FunEvent.Type.ANIMAL_DUCK else FunEvent.Type.ANIMAL_CHICKEN, a.x, a.z)
            }
            if (d < 3.5f) { // scoot sideways, away from the car
                val ax = (a.x - cx) / maxOf(d, 0.1f); val az = (a.z - cz) / maxOf(d, 0.1f)
                a.fleeX += ax * dt * 9f; a.fleeZ += az * dt * 9f
            } else { a.fleeX *= (1f - dt * 0.5f); a.fleeZ *= (1f - dt * 0.5f) }
            if (a.hop > 0f || a.hopV > 0f) {
                a.hopV -= 20f * dt; a.hop += a.hopV * dt
                if (a.hop < 0f) { a.hop = 0f; a.hopV = 0f }
            }
        }

        // police chase
        if (police) {
            robber.update(dt, cx, cz)
            if (hypot(robber.laneX - cx, robber.laneZ - cz) < 4.5f) {
                caught++
                events += FunEvent(FunEvent.Type.CAUGHT, robber.laneX, robber.laneZ)
                robber.placeFar(cx, cz)
            }
        }
    }

    companion object {
        const val BOOST_TIME = 3f
    }
}
