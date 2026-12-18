package com.littledrivers.game

import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sign
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Arcade car physics tuned for small children: gentle top speed, quick
 * steering, and bumps bounce you back instead of stopping you dead.
 * Heading 0 faces +Z; forward = (sin h, 0, cos h).
 */
class Car {
    var x = 0f
    var z = 0f
    var heading = 0f
    var speed = 0f
    private var smoothSteer = 0f
    /** Direction the car is actually travelling (differs from heading while drifting). */
    private var moveHeading = 0f
    var drifting = false
        private set
    /** Angle between where the car points and where it slides (radians). */
    var driftAngle = 0f
        private set
    var steerAngle = 0f   // visual front wheel angle (radians)
    var wheelSpin = 0f    // visual wheel rotation (radians)
    /** Radius of the current car's wheels (for the spin animation). */
    var wheelR = 0.56f
    /** Set by the gearbox: less push while changing gear. */
    var accelScale = 1f
    /** Seconds of speed boost left (from a booster pad). */
    var boostTime = 0f
    val boostFactor get() = if (boostTime > 0f) BOOST else 1f
    var wobble = 0f       // 0..1 squash after a bump, decays
    var bumpCooldown = 0f
    var hop = 0f          // height of the little cartoon jump after a bump
    private var hopVel = 0f

    /** +1 driving forwards, -1 in reverse. Changes only once the car has braked to a stop. */
    var gear = 1
        private set
    /** True while the car is braking (brake lights on). */
    var braking = false
        private set
    private var stoppedFor = 0f
    /** Set for one update when the brakes go on hard at speed (for the squeak sound). */
    var brakeSqueal = false
        private set
    /** Set for one update when the gear changes. */
    var gearChanged = false
        private set

    val reversing get() = gear < 0

    /** Returns the bump strength (0 when nothing was hit) so the game can play a sound. */
    fun update(dt: Float, input: GameInput, world: World): Float {
        val throttle = input.throttle
        val steer = input.steer
        brakeSqueal = false
        gearChanged = false

        // --- speed: you must brake to a stop before changing between forwards and reverse
        val want = if (abs(throttle) < 0.1f) 0 else sign(throttle).toInt()
        val wasBraking = braking
        braking = false
        if (want == 0) {
            stoppedFor = 0f
            val f = ROLL * dt
            speed = if (abs(speed) <= f) 0f else speed - f * sign(speed)
        } else if (want == gear) {
            stoppedFor = 0f
            val top = (if (gear > 0) MAX_SPEED * boostFactor else MAX_REVERSE) * abs(throttle).coerceIn(0.35f, 1f)
            val v = speed * gear // speed in the gear's direction
            when {
                v < top -> speed += gear * ACCEL * dt * (if (gear < 0) 0.7f else accelScale * boostFactor * (1f - 0.6f * (v / (MAX_SPEED * boostFactor)).coerceIn(0f, 1f)))
                v > top + 0.5f -> speed -= gear * ROLL * dt
            }
            if ((speed * gear) > top && (speed * gear) - top < 0.5f) speed = top * gear
        } else {
            // asked for the other direction: brake first, wait a moment, then change gear
            if (abs(speed) > 0.3f) {
                braking = true
                if (!wasBraking && abs(speed) > 5f) brakeSqueal = true
                val f = BRAKE * dt
                speed = if (abs(speed) <= f) 0f else speed - f * sign(speed)
                stoppedFor = 0f
            } else if (!wasBraking) {
                // already standing still: change gear straight away, no brakes needed
                speed = 0f
                gear = want
                gearChanged = true
                stoppedFor = 0f
            } else {
                // just braked to a stop: hold the brakes a moment, then change gear
                speed = 0f
                braking = true
                stoppedFor += dt
                if (stoppedFor > GEAR_PAUSE) {
                    gear = want
                    gearChanged = true
                    stoppedFor = 0f
                    braking = false
                }
            }
        }
        speed = speed.coerceIn(-MAX_REVERSE, MAX_SPEED * boostFactor)
        if (boostTime > 0f) boostTime -= dt

        // --- steering, relative to speed like a real car: the car turns along a circle,
        // so it turns slowly when crawling, and the circle gets wider at high speed
        // so fast driving stays smooth instead of twitchy. No turning when stopped.
        // The steering wheel turns at a limited rate, so a quick finger flick on the
        // dial eases in instead of throwing the car around. No steering in the air.
        val maxRate = STEER_RATE * dt
        smoothSteer += (steer - smoothSteer).coerceIn(-maxRate, maxRate)
        val v = abs(speed)
        val airborne = hop > 0.25f
        val wheelLock = 0.5f / (1f + v / 8f)             // front wheels turn less when going fast
        steerAngle += (-smoothSteer * wheelLock - steerAngle) * minOf(1f, dt * 8f)
        val turnRadius = MIN_TURN_RADIUS + v * TURN_RADIUS_PER_SPEED
        if (!airborne) heading += -smoothSteer * (v / turnRadius) * sign(speed) * dt

        // --- drift: turning hard at speed, the tyres lose a little grip. The car
        // keeps sliding the old way for a moment while its nose swings round.
        drifting = !airborne && speed > DRIFT_SPEED && abs(smoothSteer) > 0.45f
        if (drifting) heading += -smoothSteer * (v / turnRadius) * 0.35f * dt // a touch of oversteer
        val grip = if (drifting) 3.2f else 14f
        var d = heading - moveHeading
        while (d > PI_F) d -= 2 * PI_F
        while (d < -PI_F) d += 2 * PI_F
        moveHeading += d * minOf(1f, dt * grip)
        driftAngle = d
        if (drifting) speed *= (1f - 0.12f * dt) // sliding scrubs off a little speed

        // --- move
        x += sin(moveHeading) * speed * dt
        z += cos(moveHeading) * speed * dt
        wheelSpin += speed * dt / wheelR

        // --- collisions
        var bump = 0f
        for (iter in 0 until 3) {
            var hit = false
            for (c in world.nearby(x, z)) {
                val p = world.penetration(c, x, z, RADIUS) ?: continue
                x += p[0]; z += p[1]
                val len = sqrt(p[0] * p[0] + p[1] * p[1]).coerceAtLeast(1e-4f)
                // how head-on was it?
                val fx = sin(heading); val fz = cos(heading)
                val headOn = -(fx * p[0] + fz * p[1]) / len * sign(speed)
                if (headOn > 0.3f) {
                    bump = maxOf(bump, abs(speed))
                    speed = -speed * 0.45f // bounce back
                } else {
                    speed *= 0.97f // glancing: slide along
                }
                hit = true
            }
            if (!hit) break
        }
        // soft world edge
        val e = World.HALF - RADIUS - 0.6f
        if (abs(x) > e || abs(z) > e) {
            if (abs(speed) > 3f) bump = maxOf(bump, abs(speed))
            x = x.coerceIn(-e, e); z = z.coerceIn(-e, e)
            speed = -speed * 0.45f
        }

        if (hop > 0f || hopVel > 0f) {
            hopVel -= 30f * dt
            hop += hopVel * dt
            if (hop <= 0f) { hop = 0f; hopVel = if (hopVel < -4f) -hopVel * 0.35f else 0f }
        }
        if (bumpCooldown > 0f) bumpCooldown -= dt
        wobble = maxOf(0f, wobble - dt * 1.6f)
        if (bump > 2.5f && bumpCooldown <= 0f) {
            wobble = 1f
            hopVel = (3f + bump * 0.35f).coerceAtMost(8f)
            bumpCooldown = 0.35f
            return bump
        }
        return 0f
    }

    /** Throws the car up in the air (from a ramp). */
    fun launch(upSpeed: Float) { hopVel = upSpeed; if (hop < 0.05f) hop = 0.05f }

    /** Keeps the car on top of a ramp surface at this height. */
    fun rideOn(height: Float) { hop = height; hopVel = 0f }

    val airborneHigh get() = hop > 0.25f

    companion object {
        const val MAX_SPEED = 17f
        const val MAX_REVERSE = 7f
        const val ACCEL = 7.5f
        const val BRAKE = 22f
        const val ROLL = 5f
        const val GEAR_PAUSE = 0.35f
        const val BOOST = 1.6f
        const val DRIFT_SPEED = 11f
        private const val PI_F = Math.PI.toFloat()
        const val MIN_TURN_RADIUS = 7f
        const val TURN_RADIUS_PER_SPEED = 0.75f
        /** How fast the steering can move from centre to full lock, per second. */
        const val STEER_RATE = 2.2f
        const val RADIUS = 1.7f

    }
}
