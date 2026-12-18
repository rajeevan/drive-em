package com.littledrivers.game

import android.content.Context

enum class EngineSound(val label: String) {
    FAMILY("Family car"), SPORTS("Sports car"), TRUCK("Big truck"), ELECTRIC("Electric"), PUTT("Putt-putt boat")
}

/** Car body styles. All sizes in metres, car space: +Z forward, ground at y = 0. */
enum class CarShape(
    val label: String,
    val lenFront: Float, val lenRear: Float, val halfW: Float,
    val bottom: Float, val top: Float, val bonnetDrop: Float, val bootDrop: Float,
    val cabinZ0: Float, val cabinZ1: Float, val cabinH: Float, val cabinW: Float, val screenStart: Float,
    val wheelR: Float, val wheelX: Float, val wheelZF: Float, val wheelZR: Float,
    val stripe: Boolean, val spareWheel: Boolean,
) {
    CLASSIC("Classic", 2.25f, -2.2f, 1.06f, 0.36f, 1.18f, 0.2f, 0.08f, -1.45f, 0.72f, 0.82f, 0.9f, 0.02f,
        0.62f, 1.0f, 1.38f, -1.32f, true, false),
    SPORTS("Sports", 2.45f, -2.25f, 1.1f, 0.3f, 0.98f, 0.16f, 0.04f, -1.25f, 0.5f, 0.6f, 0.84f, -0.25f,
        0.58f, 1.03f, 1.52f, -1.47f, true, false),
    JEEP("Jeep", 2.05f, -2.0f, 1.1f, 0.62f, 1.45f, 0.08f, 0.02f, -1.85f, 0.6f, 0.95f, 0.98f, 0.35f,
        0.78f, 1.06f, 1.25f, -1.25f, false, true),
    BUBBLE("Bubble", 1.6f, -1.5f, 0.95f, 0.34f, 1.05f, 0.12f, 0.06f, -1.15f, 0.6f, 0.95f, 0.85f, -0.1f,
        0.52f, 0.9f, 1.0f, -0.95f, false, false),
}

val CAR_COLOURS = intArrayOf(0xE63946, 0x3A86FF, 0xFFBE0B, 0x2DC653, 0xFF5DA2, 0x8338EC, 0xFB5607, 0xF1F1F1, 0x2B2D42)

/** Player options, saved in SharedPreferences. Read from both threads, so fields are volatile. */
class Settings(context: Context) {
    private val prefs = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

    @Volatile var padOnRight = prefs.getBoolean("padOnRight", false)
    @Volatile var engineVolume = prefs.getFloat("engineVolume", 0.8f)
    @Volatile var effectsVolume = prefs.getFloat("effectsVolume", 1f)
    @Volatile var musicVolume = prefs.getFloat("musicVolume", 0.6f)
    /** Free drive, or police chase. */
    @Volatile var policeMode = prefs.getBoolean("policeMode", false)
    /** All stars ever collected: unlocks more cars. */
    @Volatile var totalStars = prefs.getInt("totalStars", 0)
    @Volatile var engineSound = EngineSound.entries[prefs.getInt("engineSound", 0).coerceIn(0, EngineSound.entries.size - 1)]
    @Volatile var carShape = CarShape.entries[prefs.getInt("carShape", 0).coerceIn(0, CarShape.entries.size - 1)]
    @Volatile var carColour = prefs.getInt("carColour", CAR_COLOURS[0])
    /** Camera distance multiplier: 0.6 = close up, 1.6 = far away. */
    @Volatile var zoom = prefs.getFloat("zoom", 1f)

    /** Bumped whenever the car's look changes so the renderer rebuilds its meshes. */
    @Volatile var carVersion = 0

    fun save() {
        prefs.edit()
            .putBoolean("padOnRight", padOnRight)
            .putFloat("engineVolume", engineVolume)
            .putFloat("effectsVolume", effectsVolume)
            .putFloat("musicVolume", musicVolume)
            .putBoolean("policeMode", policeMode)
            .putInt("totalStars", totalStars)
            .putInt("engineSound", engineSound.ordinal)
            .putInt("carShape", carShape.ordinal)
            .putInt("carColour", carColour)
            .putFloat("zoom", zoom)
            .apply()
    }
}
