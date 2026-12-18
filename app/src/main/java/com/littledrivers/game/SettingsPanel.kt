package com.littledrivers.game

import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.TextView

/**
 * Simple settings screen drawn over the game: dial side, volumes, zoom,
 * engine sound, car shape and colour. Every change applies at once and is saved.
 */
class SettingsPanel(context: Context, private val settings: Settings, private val onClose: () -> Unit) : FrameLayout(context) {
    private val dp = context.resources.displayMetrics.density
    private fun px(v: Float) = (v * dp).toInt()
    private val accent = 0xFF3A86FF.toInt()

    // groups of choice chips, so selection highlights can be refreshed
    private val refreshers = ArrayList<() -> Unit>()

    init {
        setBackgroundColor(0x99000000.toInt())
        isClickable = true // swallow touches so the game underneath doesn't get them
        visibility = GONE

        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(px(22f), px(18f), px(22f), px(18f))
            background = GradientDrawable().apply { setColor(Color.WHITE); cornerRadius = px(22f).toFloat() }
        }
        val scroll = ScrollView(context).apply {
            addView(card)
            isFillViewport = false
        }
        addView(scroll, LayoutParams(px(560f), LayoutParams.WRAP_CONTENT, Gravity.CENTER).apply {
            topMargin = px(16f); bottomMargin = px(16f)
        })

        // title row
        val title = LinearLayout(context).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        title.addView(TextView(context).apply {
            text = "Settings"; textSize = 26f; setTypeface(typeface, Typeface.BOLD); setTextColor(0xFF2B2D42.toInt())
        }, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        title.addView(chip("Done", accent, Color.WHITE) { close() })
        card.addView(title)

        section(card, "Driving dial")
        card.addView(choiceRow(listOf("Left", "Right"), { if (settings.padOnRight) 1 else 0 }) {
            settings.padOnRight = it == 1
        })

        section(card, "Engine volume")
        card.addView(slider(settings.engineVolume) { settings.engineVolume = it })
        section(card, "Sound effects volume")
        card.addView(slider(settings.effectsVolume) { settings.effectsVolume = it })

        section(card, "Zoom")
        val zoomRow = LinearLayout(context).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        zoomRow.addView(small("Close"))
        // slider 0..1 maps to zoom 0.6 (close) .. 1.6 (far)
        zoomRow.addView(slider((settings.zoom - 0.6f) / 1f) { settings.zoom = 0.6f + it },
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        zoomRow.addView(small("Far"))
        card.addView(zoomRow)

        section(card, "Engine sound")
        card.addView(choiceRow(EngineSound.entries.map { it.label }, { settings.engineSound.ordinal }) {
            settings.engineSound = EngineSound.entries[it]
        })

        section(card, "Car")
        card.addView(choiceRow(CarShape.entries.map { it.label }, { settings.carShape.ordinal }) {
            settings.carShape = CarShape.entries[it]
            settings.carVersion++
        })

        section(card, "Colour")
        card.addView(colourRow())
    }

    fun open() { refreshers.forEach { it() }; visibility = VISIBLE }

    fun close() {
        settings.save()
        visibility = GONE
        onClose()
    }

    val isOpen get() = visibility == VISIBLE

    private fun section(parent: LinearLayout, name: String) {
        parent.addView(TextView(context).apply {
            text = name; textSize = 17f; setTypeface(typeface, Typeface.BOLD); setTextColor(0xFF5C6670.toInt())
            setPadding(0, px(16f), 0, px(6f))
        })
    }

    private fun small(t: String) = TextView(context).apply { text = t; textSize = 14f; setTextColor(0xFF5C6670.toInt()) }

    private fun chip(label: String, bg: Int, fg: Int, onClick: () -> Unit) = TextView(context).apply {
        text = label; textSize = 17f; setTextColor(fg); gravity = Gravity.CENTER
        setTypeface(typeface, Typeface.BOLD)
        setPadding(px(16f), px(10f), px(16f), px(10f))
        background = GradientDrawable().apply { setColor(bg); cornerRadius = px(20f).toFloat() }
        setOnClickListener { onClick() }
    }

    /** A row of buttons where exactly one is selected. Wraps onto a second line if needed. */
    private fun choiceRow(labels: List<String>, selected: () -> Int, onPick: (Int) -> Unit): View {
        val wrap = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
        val chips = ArrayList<TextView>()
        var row: LinearLayout? = null
        labels.forEachIndexed { i, label ->
            if (i % 3 == 0) {
                row = LinearLayout(context).apply { orientation = LinearLayout.HORIZONTAL }
                wrap.addView(row)
            }
            val c = chip(label, 0xFFEDF2F7.toInt(), 0xFF2B2D42.toInt()) {}
            c.setOnClickListener { onPick(i); settings.save(); refreshers.forEach { it() } }
            row!!.addView(c, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                setMargins(px(4f), px(4f), px(4f), px(4f))
            })
            chips += c
        }
        // pad the last row so chips keep the same width
        val rem = labels.size % 3
        if (rem != 0 && labels.size > 3) repeat(3 - rem) {
            row!!.addView(View(context), LinearLayout.LayoutParams(0, 1, 1f).apply { setMargins(px(4f), 0, px(4f), 0) })
        }
        val refresh = {
            chips.forEachIndexed { i, c ->
                val on = i == selected()
                (c.background as GradientDrawable).setColor(if (on) accent else 0xFFEDF2F7.toInt())
                c.setTextColor(if (on) Color.WHITE else 0xFF2B2D42.toInt())
            }
        }
        refreshers += refresh
        refresh()
        return wrap
    }

    private fun slider(initial: Float, onChange: (Float) -> Unit) = SeekBar(context).apply {
        max = 100
        progress = (initial.coerceIn(0f, 1f) * 100).toInt()
        setPadding(px(18f), px(14f), px(18f), px(14f))
        setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(sb: SeekBar, p: Int, fromUser: Boolean) { if (fromUser) onChange(p / 100f) }
            override fun onStartTrackingTouch(sb: SeekBar) {}
            override fun onStopTrackingTouch(sb: SeekBar) { settings.save() }
        })
    }

    private fun colourRow(): View {
        val row = LinearLayout(context).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_HORIZONTAL }
        val dots = ArrayList<View>()
        for (c in CAR_COLOURS) {
            val dot = View(context).apply {
                background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(0xFF000000.toInt() or c) }
                setOnClickListener {
                    settings.carColour = c
                    settings.carVersion++
                    settings.save()
                    refreshers.forEach { it() }
                }
            }
            row.addView(dot, LinearLayout.LayoutParams(px(42f), px(42f)).apply { setMargins(px(4f), px(4f), px(4f), px(4f)) })
            dots += dot
        }
        refreshers += {
            dots.forEachIndexed { i, d ->
                (d.background as GradientDrawable).setStroke(px(if (CAR_COLOURS[i] == settings.carColour) 4f else 1f),
                    if (CAR_COLOURS[i] == settings.carColour) accent else 0xFFB0B8C4.toInt())
            }
        }
        return row
    }
}
