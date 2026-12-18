package com.littledrivers.game

/** Control state, written by the touch pad (UI thread) and read by the game loop (GL thread). */
class GameInput {
    @Volatile var steer = 0f      // -1 = left, +1 = right
    @Volatile var throttle = 0f   // +1 = go, -1 = back
    @Volatile var hornPressed = false
}

/** Read-only snapshot the game loop publishes for the on-screen overlay. */
class GameState {
    @Volatile var carX = 0f
    @Volatile var carZ = 0f
    @Volatile var heading = 0f
    @Volatile var starsCollected = 0
    @Volatile var starsLeft = 0
    @Volatile var lastStarMillis = 0L
    @Volatile var celebrateMillis = 0L
    /** Star positions for the mini-map, as x,z pairs. Replaced, never mutated. */
    @Volatile var starPositions = FloatArray(0)
}
