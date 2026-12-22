package com.littledrivers.game

/**
 * Pretend four-speed gearbox, only for the engine sound (and a short lull in
 * acceleration while shifting). Revs climb in each gear; at the top it lifts
 * off the throttle for a moment, the revs dip, then it pulls again in the
 * next gear, like a real car changing up. Slowing down changes back down.
 */
class Gearbox {
    var gear = 0          // 0..4 forwards
        private set
    var rpm = 0f          // 0 = idle .. 1 = red line
        private set
    var load = 0f         // 0..1 how hard the engine is working
        private set
    var shifting = false
        private set
    /** Car acceleration multiplier: the car surges less while the clutch is in. */
    val accelFactor get() = if (shifting) 0.35f else 1f

    private var shiftTimer = 0f

    private fun gearRpm(g: Int, speed01: Float) = IDLE + (1f - IDLE) * (speed01 * RATIOS[g]).coerceIn(0f, 1f)

    fun update(dt: Float, speed: Float, maxSpeed: Float, throttle: Float, reversing: Boolean, braking: Boolean) {
        val v = kotlin.math.abs(speed) / maxSpeed
        val wantsPower = kotlin.math.abs(throttle) > 0.1f && !braking
        var target: Float
        if (reversing) {
            gear = 0
            shiftTimer = 0f
            target = IDLE + v * 1.9f
        } else {
            if (shiftTimer > 0f) {
                shiftTimer -= dt
                if (shiftTimer <= 0f) shifting = false
            }
            target = gearRpm(gear, v)
            if (!shifting && wantsPower && target > UPSHIFT && gear < RATIOS.size - 1) {
                gear++
                shifting = true
                shiftTimer = SHIFT_TIME
            } else if (!shifting && gear > 0 && gearRpm(gear, v) < DOWNSHIFT) {
                gear-- // change down as the car slows (revs go up a little)
            }
            target = gearRpm(gear, v)
        }
        // while shifting the throttle is lifted: revs fall towards the new gear's revs
        load = if (wantsPower && !shifting) 1f else 0f
        if (!wantsPower) target = minOf(target, IDLE + (target - IDLE) * 0.85f)
        val rate = if (shifting) 7f else 10f
        rpm += (target + load * 0.04f - rpm) * (dt * rate).coerceAtMost(1f)
        rpm = rpm.coerceIn(0f, 1f)
    }

    companion object {
        const val IDLE = 0.06f
        const val UPSHIFT = 0.86f
        const val DOWNSHIFT = 0.3f
        const val SHIFT_TIME = 0.3f
        /** Gear ratios relative to top speed. Wide first gear, closer ratios above it. */
        val RATIOS = floatArrayOf(2.3f, 1.55f, 1.18f, 0.95f)
    }
}
