package com.littledrivers.game

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.view.MotionEvent
import android.view.View
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/**
 * Transparent overlay with the big on-screen control pad, the star counter
 * and a mini-map. Multi-touch: steer with the left thumb, drive with the right.
 */
class ControlPadView(
    context: Context,
    private val input: GameInput,
    private val state: GameState,
    private val settings: Settings,
) : View(context) {

    private class Button {
        var cx = 0f; var cy = 0f; var r = 0f
        var pressed = false
        fun hit(x: Float, y: Float) = hypot(x - cx, y - cy) < r * 1.25f
    }

    /** The driving dial: put a finger on it and the car drives the way the finger points. */
    private var dialX = 0f
    private var dialY = 0f
    private var dialR = 0f
    private var dialPointer = -1
    private var knobDx = 0f   // finger offset from the dial centre, -1..1 of the radius
    private var knobDy = 0f

    private val horn = Button()
    private val gear = Button()
    private var laidOutRight: Boolean? = null
    private var barX = 0f
    private var barW = 0f
    private var barTop = 0f
    private var barBottom = 0f

    /** Set by the activity: opens the settings screen. */
    var onSettings: (() -> Unit)? = null

    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE; textAlign = Paint.Align.CENTER; isFakeBoldText = true
    }
    private val path = Path()
    private val rect = RectF()

    /** Set by the activity: called on the UI thread when the horn is tapped. */
    var onHorn: (() -> Unit)? = null

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) = layoutControls()

    /** Places the dial on the left or right (from settings) and the horn on the other side. */
    private fun layoutControls() {
        val w = width; val h = height
        if (w == 0 || h == 0) return
        val u = min(w, h) / 100f
        val right = settings.padOnRight
        laidOutRight = right
        dialR = 20f * u
        dialX = if (right) w - 7f * u - dialR else 7f * u + dialR
        dialY = h - 7f * u - dialR
        // the other side: a vertical speed bar at the edge with the gear under it, horn next to it
        barW = 7f * u
        barX = if (right) 6f * u else w - 6f * u - barW
        barTop = 26f * u
        barBottom = h - 24f * u
        horn.apply { r = 9f * u; cx = if (right) barX + barW + 6f * u + r else barX - 6f * u - r; cy = h - 9f * u - r }
        // gear icon: top middle, small, away from the driving controls
        gear.apply { r = 5f * u; cx = w / 2f; cy = 4f * u + r }
    }

    override fun onTouchEvent(e: MotionEvent): Boolean {
        val wasHorn = horn.pressed
        when (e.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                val i = e.actionIndex
                val x = e.getX(i); val y = e.getY(i)
                if (dialPointer == -1 && hypot(x - dialX, y - dialY) < dialR * 1.5f) {
                    dialPointer = e.getPointerId(i)
                    moveKnob(x, y)
                } else if (horn.hit(x, y)) {
                    horn.pressed = true
                } else if (gear.hit(x, y)) {
                    releaseKnob()
                    onSettings?.invoke()
                }
            }
            MotionEvent.ACTION_MOVE -> {
                val i = e.findPointerIndex(dialPointer)
                if (i >= 0) moveKnob(e.getX(i), e.getY(i))
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> {
                val id = e.getPointerId(e.actionIndex)
                if (id == dialPointer) releaseKnob()
                if (e.actionMasked == MotionEvent.ACTION_UP) { releaseKnob(); horn.pressed = false }
                else if (id != dialPointer) horn.pressed = false
            }
            MotionEvent.ACTION_CANCEL -> { releaseKnob(); horn.pressed = false }
        }
        if (horn.pressed && !wasHorn) onHorn?.invoke()
        return true
    }

    private fun releaseKnob() {
        dialPointer = -1
        knobDx = 0f; knobDy = 0f
        input.steer = 0f; input.throttle = 0f
    }

    /**
     * Turns the finger position on the dial into steering and throttle.
     * Up = forwards, down = backwards, sideways = turn that way while rolling forwards.
     * The further from the centre, the faster.
     */
    private fun moveKnob(x: Float, y: Float) {
        var dx = (x - dialX) / dialR
        var dy = (y - dialY) / dialR
        val len = hypot(dx, dy)
        if (len > 1f) { dx /= len; dy /= len }
        knobDx = dx; knobDy = dy
        val mag = min(len, 1f)
        if (mag < DEAD_ZONE) { input.steer = 0f; input.throttle = 0f; return }
        val power = ((mag - DEAD_ZONE) / (1f - DEAD_ZONE)).coerceIn(0f, 1f)
        // angle from straight up, clockwise, in degrees (-180..180)
        val ang = Math.toDegrees(kotlin.math.atan2(dx.toDouble(), -dy.toDouble())).toFloat()
        val side = kotlin.math.sin(Math.toRadians(ang.toDouble())).toFloat()
        // gentle near the centre line, full lock only when pointing well to the side
        val sideways = kotlin.math.sign(side) * kotlin.math.abs(side).pow(1.6f)
        if (kotlin.math.abs(ang) <= 125f) {
            input.throttle = power.coerceAtLeast(0.35f)
            input.steer = sideways.coerceIn(-1f, 1f)
        } else {
            input.throttle = -power.coerceAtLeast(0.35f)
            input.steer = sideways.coerceIn(-1f, 1f)
        }
    }

    // ------------------------------------------------------------------ drawing
    override fun onDraw(canvas: Canvas) {
        if (laidOutRight != settings.padOnRight) layoutControls()
        drawGear(canvas)
        drawSpeedBar(canvas)
        drawPad(canvas)
        drawStarCounter(canvas)
        drawMiniMap(canvas)
        drawCelebration(canvas)
        postInvalidateOnAnimation()
    }

    companion object {
        private const val DEAD_ZONE = 0.18f
    }

    private fun drawPad(c: Canvas) {
        val r = dialR
        // base: a big soft ring with a coloured rim
        fill.color = Color.BLACK; fill.alpha = 60
        c.drawCircle(dialX, dialY + r * 0.05f, r * 1.05f, fill)
        fill.color = 0xFF3A86FF.toInt(); fill.alpha = 150
        c.drawCircle(dialX, dialY, r, fill)
        fill.color = Color.WHITE; fill.alpha = 60
        c.drawCircle(dialX, dialY, r * 0.62f, fill)
        stroke.color = Color.WHITE; stroke.alpha = 230; stroke.strokeWidth = r * 0.05f
        c.drawCircle(dialX, dialY, r, stroke)
        // direction marks: green forwards, orange backwards, white sideways
        markArrow(c, 0f, 0xFF2DC653.toInt())
        markArrow(c, 180f, 0xFFFF7B00.toInt())
        markArrow(c, 90f, Color.WHITE)
        markArrow(c, -90f, Color.WHITE)
        // knob follows the finger
        val kx = dialX + knobDx * r * 0.78f
        val ky = dialY + knobDy * r * 0.78f
        val active = dialPointer != -1
        fill.color = Color.BLACK; fill.alpha = 70
        c.drawCircle(kx, ky + r * 0.06f, r * 0.36f, fill)
        fill.color = if (input.throttle < 0f) 0xFFFF7B00.toInt() else if (active) 0xFF2DC653.toInt() else 0xFFFFFFFF.toInt()
        fill.alpha = 255
        c.drawCircle(kx, ky, r * 0.34f, fill)
        fill.color = Color.WHITE; fill.alpha = 120
        c.drawCircle(kx - r * 0.1f, ky - r * 0.1f, r * 0.12f, fill)
        stroke.color = Color.WHITE; stroke.alpha = 255; stroke.strokeWidth = r * 0.04f
        c.drawCircle(kx, ky, r * 0.34f, stroke)

        // horn
        val hl = if (horn.pressed) 0f else horn.r * 0.08f
        fill.color = 0xFFB38800.toInt(); fill.alpha = 220
        c.drawCircle(horn.cx, horn.cy + hl, horn.r, fill)
        fill.color = 0xFFFFC300.toInt(); fill.alpha = 230
        c.drawCircle(horn.cx, horn.cy - hl, horn.r, fill)
        stroke.color = Color.WHITE; stroke.strokeWidth = horn.r * 0.07f
        c.drawCircle(horn.cx, horn.cy - hl, horn.r, stroke)
        val s = horn.r; val hy = horn.cy - hl
        path.reset()
        path.moveTo(horn.cx - s * 0.45f, hy - s * 0.15f)
        path.lineTo(horn.cx + s * 0.4f, hy - s * 0.45f)
        path.lineTo(horn.cx + s * 0.4f, hy + s * 0.45f)
        path.lineTo(horn.cx - s * 0.45f, hy + s * 0.15f)
        path.close()
        fill.color = Color.WHITE; fill.alpha = 255
        c.drawPath(path, fill)
        fill.color = 0xFFE63946.toInt()
        c.drawCircle(horn.cx - s * 0.5f, hy, s * 0.25f, fill)
    }

    /** Vertical speed bar (green, yellow, red as it fills; rainbow-ish when boosting) with the gear below. */
    private fun drawSpeedBar(c: Canvas) {
        val u = min(width, height) / 100f
        rect.set(barX, barTop, barX + barW, barBottom)
        fill.color = Color.BLACK; fill.alpha = 80
        c.drawRoundRect(rect, barW / 2f, barW / 2f, fill)
        val shown = (state.speed01 / (if (state.boosting) 1.6f else 1f)).coerceIn(0f, 1f)
        val inset = barW * 0.15f
        val top = barBottom - inset - (barBottom - barTop - 2 * inset) * shown
        rect.set(barX + inset, top, barX + barW - inset, barBottom - inset)
        fill.color = when {
            state.boosting -> 0xFF00D4FF.toInt()
            shown < 0.5f -> 0xFF2DC653.toInt()
            shown < 0.8f -> 0xFFFFC300.toInt()
            else -> 0xFFFF4D4D.toInt()
        }
        fill.alpha = 255
        if (shown > 0.01f) c.drawRoundRect(rect, barW / 3f, barW / 3f, fill)
        stroke.color = Color.WHITE; stroke.alpha = 230; stroke.strokeWidth = 0.5f * u
        rect.set(barX, barTop, barX + barW, barBottom)
        c.drawRoundRect(rect, barW / 2f, barW / 2f, stroke)
        // tick marks
        stroke.alpha = 120
        for (k in 1..4) {
            val y = barBottom - (barBottom - barTop) * k / 5f
            c.drawLine(barX + barW * 0.2f, y, barX + barW * 0.8f, y, stroke)
        }
        stroke.alpha = 255
        // gear badge
        val gy = barBottom + 8f * u
        val gx = barX + barW / 2f
        fill.color = if (state.gearLabel == "R") 0xFFFF7B00.toInt() else 0xFF2B2D42.toInt(); fill.alpha = 220
        c.drawCircle(gx, gy, 6f * u, fill)
        stroke.color = Color.WHITE; stroke.strokeWidth = 0.5f * u
        c.drawCircle(gx, gy, 6f * u, stroke)
        text.textSize = 7.5f * u; text.color = Color.WHITE; text.alpha = 255
        c.drawText(state.gearLabel, gx, gy + 2.7f * u, text)
    }

    private fun drawGear(c: Canvas) {
        val r = gear.r
        fill.color = Color.BLACK; fill.alpha = 70
        c.drawCircle(gear.cx, gear.cy, r * 1.05f, fill)
        fill.color = Color.WHITE; fill.alpha = 235
        // cog: 8 teeth around a ring
        for (i in 0 until 8) {
            c.save()
            c.rotate(i * 45f, gear.cx, gear.cy)
            rect.set(gear.cx - r * 0.16f, gear.cy - r * 0.82f, gear.cx + r * 0.16f, gear.cy - r * 0.45f)
            c.drawRoundRect(rect, r * 0.05f, r * 0.05f, fill)
            c.restore()
        }
        c.drawCircle(gear.cx, gear.cy, r * 0.55f, fill)
        fill.color = Color.BLACK; fill.alpha = 120
        c.drawCircle(gear.cx, gear.cy, r * 0.24f, fill)
    }

    /** Small triangle on the dial rim; angle 0 = up, clockwise. */
    private fun markArrow(c: Canvas, angleDeg: Float, color: Int) {
        val r = dialR
        c.save()
        c.rotate(angleDeg, dialX, dialY)
        path.reset()
        val tipY = dialY - r * 0.93f
        path.moveTo(dialX, tipY)
        path.lineTo(dialX - r * 0.13f, tipY + r * 0.16f)
        path.lineTo(dialX + r * 0.13f, tipY + r * 0.16f)
        path.close()
        fill.color = color; fill.alpha = 255
        c.drawPath(path, fill)
        c.restore()
    }

    private fun starPath(cx: Float, cy: Float, r: Float): Path {
        path.reset()
        for (i in 0 until 10) {
            val rr = if (i % 2 == 0) r else r * 0.45f
            val a = -Math.PI / 2 + i * Math.PI / 5
            val x = cx + rr * cos(a).toFloat(); val y = cy + rr * sin(a).toFloat()
            if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
        }
        path.close()
        return path
    }

    private fun drawStarCounter(c: Canvas) {
        val u = min(width, height) / 100f
        val pop = (1f - (System.currentTimeMillis() - state.lastStarMillis) / 400f).coerceIn(0f, 1f)
        val r = 6f * u * (1f + 0.35f * pop)
        val cx = 5f * u + 6f * u; val cy = 5f * u + 6f * u
        rect.set(4f * u, 4f * u, 4f * u + 34f * u, 4f * u + 14f * u)
        fill.color = Color.BLACK; fill.alpha = 70
        c.drawRoundRect(rect, 7f * u, 7f * u, fill)
        fill.color = 0xFFFFD60A.toInt(); fill.alpha = 255
        c.drawPath(starPath(cx, cy, r), fill)
        stroke.color = 0xFFFF9500.toInt(); stroke.strokeWidth = 0.8f * u; stroke.alpha = 255
        c.drawPath(starPath(cx, cy, r), stroke)
        text.textSize = 8.5f * u * (1f + 0.2f * pop)
        text.textAlign = Paint.Align.LEFT
        text.setShadowLayer(0.6f * u, 0f, 0.4f * u, Color.BLACK)
        c.drawText("${state.starsCollected}", cx + 9f * u, cy + 3f * u, text)
        text.clearShadowLayer()
        text.textAlign = Paint.Align.CENTER
    }

    private fun drawMiniMap(c: Canvas) {
        val u = min(width, height) / 100f
        val size = 30f * u
        val left0 = width - size - 4f * u; val top0 = 4f * u
        val scale = size / (World.HALF * 2f)
        // Seen from above with +Z (north) up, +X points left in this right-handed world.
        fun mx(x: Float) = left0 + (World.HALF - x) * scale
        fun mz(z: Float) = top0 + (World.HALF - z) * scale  // +Z is "north" (up on the map)
        rect.set(left0, top0, left0 + size, top0 + size)
        fill.color = 0xFF7BD389.toInt(); fill.alpha = 200
        c.drawRoundRect(rect, 3f * u, 3f * u, fill)
        stroke.color = Color.WHITE; stroke.strokeWidth = 0.6f * u; stroke.alpha = 255
        c.drawRoundRect(rect, 3f * u, 3f * u, stroke)
        stroke.color = 0xFF5C6670.toInt(); stroke.strokeWidth = World.ROAD_W * scale
        val roads = floatArrayOf(-240f, -160f, -80f, 0f, 80f, 160f, 240f)
        for (r in roads) {
            c.drawLine(mx(r), mz(roads.first()), mx(r), mz(roads.last()), stroke)
            c.drawLine(mx(roads.first()), mz(r), mx(roads.last()), mz(r), stroke)
        }
        fill.color = 0xFFFFD60A.toInt()
        val sp = state.starPositions
        var i = 0
        while (i + 1 < sp.size) { c.drawCircle(mx(sp[i]), mz(sp[i + 1]), 0.9f * u, fill); i += 2 }
        // car arrow
        val cx = mx(state.carX); val cy = mz(state.carZ)
        c.save()
        // heading 0 = +Z = up on the map; heading grows towards +X, which is left on the map
        c.rotate(-Math.toDegrees(state.heading.toDouble()).toFloat(), cx, cy)
        path.reset()
        path.moveTo(cx, cy - 2.2f * u); path.lineTo(cx + 1.5f * u, cy + 1.5f * u); path.lineTo(cx - 1.5f * u, cy + 1.5f * u); path.close()
        fill.color = 0xFFE63946.toInt()
        c.drawPath(path, fill)
        stroke.color = Color.WHITE; stroke.strokeWidth = 0.4f * u
        c.drawPath(path, stroke)
        c.restore()
    }

    private fun drawCelebration(c: Canvas) {
        val t = (System.currentTimeMillis() - state.celebrateMillis) / 1000f
        if (t > 2.5f) return
        val u = min(width, height) / 100f
        val scale = if (t < 0.3f) t / 0.3f * 1.2f else 1f + 0.05f * sin(t * 12f)
        val alpha = if (t > 2f) ((2.5f - t) / 0.5f) else 1f
        text.textSize = 16f * u * scale
        text.alpha = (alpha * 255).toInt()
        text.setShadowLayer(1.5f * u, 0f, 0.8f * u, Color.argb((alpha * 160).toInt(), 0, 0, 0))
        val msg = if (state.starsLeft == World.STAR_COUNT) "ALL STARS! HOORAY!" else "SUPER!"
        text.color = 0xFFFFD60A.toInt(); text.alpha = (alpha * 255).toInt()
        c.drawText(msg, width / 2f, height * 0.35f, text)
        text.clearShadowLayer()
        text.color = Color.WHITE
        text.alpha = 255
    }

}
