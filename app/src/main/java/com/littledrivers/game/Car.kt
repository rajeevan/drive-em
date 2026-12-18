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
    var steerAngle = 0f   // visual front wheel angle (radians)
    var wheelSpin = 0f    // visual wheel rotation (radians)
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
            val top = (if (gear > 0) MAX_SPEED else MAX_REVERSE) * abs(throttle).coerceIn(0.35f, 1f)
            val v = speed * gear // speed in the gear's direction
            when {
                v < top -> speed += gear * ACCEL * dt * (if (gear < 0) 0.7f else 1f)
                v > top + 0.5f -> speed -= gear * ROLL * dt
            }
            if ((speed * gear) > top && (speed * gear) - top < 0.5f) speed = top * gear
        } else {
            // asked for the other direction: brake first, wait a moment, then change gear
            if (abs(speed) > 0.05f) {
                braking = true
                if (!wasBraking && abs(speed) > 5f) brakeSqueal = true
                val f = BRAKE * dt
                speed = if (abs(speed) <= f) 0f else speed - f * sign(speed)
                stoppedFor = 0f
            } else {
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
        speed = speed.coerceIn(-MAX_REVERSE, MAX_SPEED)

        // --- steering (turn rate grows with speed so the car never spins on the spot)
        val targetSteer = -steer * 0.5f
        steerAngle += (targetSteer - steerAngle) * minOf(1f, dt * 10f)
        val speedFactor = (abs(speed) / 6f).coerceAtMost(1f)
        heading += -steer * TURN_RATE * speedFactor * sign(speed) * dt

        // --- move
        x += sin(heading) * speed * dt
        z += cos(heading) * speed * dt
        wheelSpin += speed * dt / WHEEL_R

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

    companion object {
        const val MAX_SPEED = 17f
        const val MAX_REVERSE = 7f
        const val ACCEL = 9f
        const val BRAKE = 22f
        const val ROLL = 5f
        const val GEAR_PAUSE = 0.35f
        const val TURN_RATE = 1.9f
        const val RADIUS = 1.7f
        const val WHEEL_R = CarModel.WHEEL_R

        fun buildBody(paint: Rgb) = CarModel.buildBody(paint)
        fun buildWheel() = CarModel.buildWheel()
        fun buildShadow() = CarModel.buildShadow()

        /** Wheel positions (x, y, z) in car space; first two are the front wheels. */
        val WHEELS = arrayOf(
            floatArrayOf(-CarModel.WHEEL_X, WHEEL_R, CarModel.WHEEL_Z_FRONT), floatArrayOf(CarModel.WHEEL_X, WHEEL_R, CarModel.WHEEL_Z_FRONT),
            floatArrayOf(-CarModel.WHEEL_X, WHEEL_R, CarModel.WHEEL_Z_REAR), floatArrayOf(CarModel.WHEEL_X, WHEEL_R, CarModel.WHEEL_Z_REAR),
        )
    }
}
