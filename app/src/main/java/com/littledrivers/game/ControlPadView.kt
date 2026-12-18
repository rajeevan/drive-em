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
import kotlin.math.sin

/**
 * Transparent overlay with the big on-screen control pad, the star counter
 * and a mini-map. Multi-touch: steer with the left thumb, drive with the right.
 */
class ControlPadView(
    context: Context,
    private val input: GameInput,
    private val state: GameState,
) : View(context) {

    private class Button(val id: Int) {
        var cx = 0f; var cy = 0f; var r = 0f
        var pressed = false
        fun hit(x: Float, y: Float) = hypot(x - cx, y - cy) < r * 1.25f
    }

    private val left = Button(0)
    private val right = Button(1)
    private val go = Button(2)
    private val back = Button(3)
    private val horn = Button(4)
    private val buttons = listOf(left, right, go, back, horn)

    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE; textAlign = Paint.Align.CENTER; isFakeBoldText = true
    }
    private val path = Path()
    private val rect = RectF()

    /** Set by the activity: called on the UI thread when the horn is tapped. */
    var onHorn: (() -> Unit)? = null

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        val u = min(w, h) / 100f
        val r = 11f * u
        val y = h - r - 6f * u
        left.apply { cx = 8f * u + r; cy = y; this.r = r }
        right.apply { cx = left.cx + 2.3f * r; cy = y; this.r = r }
        go.apply { cx = w - 8f * u - r; cy = y - 1.25f * r; this.r = r * 1.1f }
        back.apply { cx = w - 8f * u - r - 2.3f * r; cy = y + 0.1f * r; this.r = r * 0.85f }
        horn.apply { cx = w / 2f; cy = h - 9f * u; this.r = 7.5f * u }
    }

    override fun onTouchEvent(e: MotionEvent): Boolean {
        val wasHorn = horn.pressed
        buttons.forEach { it.pressed = false }
        val upIndex = when (e.actionMasked) {
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> e.actionIndex
            else -> -1
        }
        if (e.actionMasked != MotionEvent.ACTION_CANCEL) {
            for (i in 0 until e.pointerCount) {
                if (i == upIndex) continue
                val x = e.getX(i); val y = e.getY(i)
                // nearest button wins, so fingers between buttons still do something
                buttons.filter { it.hit(x, y) }
                    .minByOrNull { hypot(x - it.cx, y - it.cy) / it.r }
                    ?.pressed = true
            }
        }
        input.steer = (if (right.pressed) 1f else 0f) - (if (left.pressed) 1f else 0f)
        input.throttle = (if (go.pressed) 1f else 0f) - (if (back.pressed) 1f else 0f)
        if (horn.pressed && !wasHorn) onHorn?.invoke()
        return true
    }

    // ------------------------------------------------------------------ drawing
    override fun onDraw(canvas: Canvas) {
        drawPad(canvas)
        drawStarCounter(canvas)
        drawMiniMap(canvas)
        drawCelebration(canvas)
        postInvalidateOnAnimation()
    }

    private fun circleButton(c: Canvas, b: Button, color: Int) {
        val lift = if (b.pressed) 0f else b.r * 0.08f
        fill.color = darken(color, 0.65f); fill.alpha = 200
        c.drawCircle(b.cx, b.cy + lift, b.r, fill)
        fill.color = if (b.pressed) darken(color, 0.85f) else color; fill.alpha = 215
        c.drawCircle(b.cx, b.cy - (if (b.pressed) 0f else lift), b.r, fill)
        stroke.color = Color.WHITE; stroke.strokeWidth = b.r * 0.07f; stroke.alpha = 230
        c.drawCircle(b.cx, b.cy - (if (b.pressed) 0f else lift), b.r, stroke)
    }

    private fun arrow(c: Canvas, cx: Float, cy: Float, s: Float, angleDeg: Float) {
        // triangle pointing right, rotated
        c.save()
        c.rotate(angleDeg, cx, cy)
        path.reset()
        path.moveTo(cx + s * 0.55f, cy)
        path.lineTo(cx - s * 0.35f, cy - s * 0.5f)
        path.lineTo(cx - s * 0.35f, cy + s * 0.5f)
        path.close()
        fill.color = Color.WHITE; fill.alpha = 255
        c.drawPath(path, fill)
        c.restore()
    }

    private fun drawPad(c: Canvas) {
        circleButton(c, left, 0xFF3A86FF.toInt())
        arrow(c, left.cx, left.cy, left.r, 180f)
        circleButton(c, right, 0xFF3A86FF.toInt())
        arrow(c, right.cx, right.cy, right.r, 0f)

        circleButton(c, go, 0xFF2DC653.toInt())
        arrow(c, go.cx, go.cy - go.r * 0.18f, go.r * 0.75f, -90f)
        text.textSize = go.r * 0.32f
        c.drawText("GO", go.cx, go.cy + go.r * 0.6f, text)

        circleButton(c, back, 0xFFFF7B00.toInt())
        arrow(c, back.cx, back.cy - back.r * 0.12f, back.r * 0.7f, 90f)
        text.textSize = back.r * 0.3f
        c.drawText("BACK", back.cx, back.cy - back.r * 0.45f, text)

        circleButton(c, horn, 0xFFFFC300.toInt())
        // little horn icon: a cone and a bulb
        val s = horn.r
        path.reset()
        path.moveTo(horn.cx - s * 0.45f, horn.cy - s * 0.15f)
        path.lineTo(horn.cx + s * 0.4f, horn.cy - s * 0.45f)
        path.lineTo(horn.cx + s * 0.4f, horn.cy + s * 0.45f)
        path.lineTo(horn.cx - s * 0.45f, horn.cy + s * 0.15f)
        path.close()
        fill.color = Color.WHITE; fill.alpha = 255
        c.drawPath(path, fill)
        fill.color = 0xFFE63946.toInt()
        c.drawCircle(horn.cx - s * 0.5f, horn.cy, s * 0.25f, fill)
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

    private fun darken(color: Int, f: Float) = Color.rgb(
        (Color.red(color) * f).toInt(), (Color.green(color) * f).toInt(), (Color.blue(color) * f).toInt(),
    )
}
