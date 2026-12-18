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

    /** Returns the bump strength (0 when nothing was hit) so the game can play a sound. */
    fun update(dt: Float, input: GameInput, world: World): Float {
        val throttle = input.throttle
        val steer = input.steer

        // --- speed
        when {
            throttle > 0f -> speed += (if (speed < 0f) BRAKE else ACCEL) * throttle * dt
            throttle < 0f -> speed += (if (speed > 0f) -BRAKE else -ACCEL * 0.7f) * -throttle * dt
            else -> { // roll to a stop
                val f = ROLL * dt
                speed = if (abs(speed) <= f) 0f else speed - f * sign(speed)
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
        const val TURN_RATE = 1.9f
        const val RADIUS = 1.7f
        const val WHEEL_R = 0.55f

        /** Cartoon car body (no wheels), local space: +Z forward, ground at y = 0. */
        fun buildBody(paint: Rgb): FloatArray {
            val m = MeshBuilder()
            val dark = Rgb.hex(0x222831)
            val glass = Rgb.hex(0xBDE0FE)
            // chassis
            m.box(-1.05f, 0.35f, -2.0f, 1.05f, 1.15f, 2.0f, paint)
            // rounded-ish bonnet and boot
            m.box(-0.95f, 1.15f, 0.9f, 0.95f, 1.25f, 1.9f, paint.shade(1.05f))
            // cabin
            m.box(-0.9f, 1.15f, -1.4f, 0.9f, 2.05f, 0.7f, paint.shade(1.1f))
            // windows (slightly proud of the cabin)
            m.box(-0.8f, 1.3f, 0.7f, 0.8f, 1.9f, 0.76f, glass)     // windscreen
            m.box(-0.8f, 1.3f, -1.46f, 0.8f, 1.9f, -1.4f, glass)   // rear
            m.box(0.9f, 1.3f, -1.25f, 0.96f, 1.9f, 0.55f, glass)
            m.box(-0.96f, 1.3f, -1.25f, -0.9f, 1.9f, 0.55f, glass)
            // roof light (little yellow taxi-style bump for fun)
            m.box(-0.3f, 2.05f, -0.5f, 0.3f, 2.3f, -0.1f, Rgb.hex(0xFFD60A))
            // bumpers
            m.box(-1.1f, 0.3f, 1.95f, 1.1f, 0.65f, 2.2f, dark)
            m.box(-1.1f, 0.3f, -2.2f, 1.1f, 0.65f, -1.95f, dark)
            // headlights + tail lights
            m.box(-0.85f, 0.75f, 2.0f, -0.45f, 1.0f, 2.06f, Rgb.hex(0xFFF9C4))
            m.box(0.45f, 0.75f, 2.0f, 0.85f, 1.0f, 2.06f, Rgb.hex(0xFFF9C4))
            m.box(-0.85f, 0.75f, -2.06f, -0.5f, 1.0f, -2.0f, Rgb.hex(0xFF4D4D))
            m.box(0.5f, 0.75f, -2.06f, 0.85f, 1.0f, -2.0f, Rgb.hex(0xFF4D4D))
            // smiley eyes on the windscreen? keep simple: a little grille smile
            m.box(-0.4f, 0.55f, 2.0f, 0.4f, 0.62f, 2.04f, dark)
            return m.toArray()
        }

        fun buildWheel(): FloatArray {
            val m = MeshBuilder()
            m.wheelAlongX(WHEEL_R, 0.45f, 12, Rgb.hex(0x2B2D42), Rgb.hex(0xEDF2F4))
            return m.toArray()
        }

        fun buildShadow(): FloatArray {
            val m = MeshBuilder()
            val c = Rgb.hex(0x3D4A44)
            val seg = 16
            for (i in 0 until seg) {
                val a0 = i * 2 * Math.PI / seg; val a1 = (i + 1) * 2 * Math.PI / seg
                m.tri(0f, 0.12f, 0f,
                    1.4f * cos(a0).toFloat(), 0.12f, 2.4f * sin(a0).toFloat(),
                    1.4f * cos(a1).toFloat(), 0.12f, 2.4f * sin(a1).toFloat(), c, 0f, -1f, 0f)
            }
            return m.toArray()
        }

        /** Wheel positions (x, y, z) in car space; first two are the front wheels. */
        val WHEELS = arrayOf(
            floatArrayOf(-1.05f, WHEEL_R, 1.3f), floatArrayOf(1.05f, WHEEL_R, 1.3f),
            floatArrayOf(-1.05f, WHEEL_R, -1.3f), floatArrayOf(1.05f, WHEEL_R, -1.3f),
        )
    }
}
