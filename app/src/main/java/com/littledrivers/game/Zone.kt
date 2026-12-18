package com.littledrivers.game

/** The themed areas of the map. The town centre is in the middle; each corner has its own theme. */
enum class Zone(val label: String, val ground: Int) {
    TOWN("Toy Town", 0x7BD389),
    CANDY("Candy Town", 0xB8EBD0),
    DINO("Dino Park", 0x5FAE5F),
    FARM("Sunny Farm", 0x9BD36B),
    BEACH("Sandy Beach", 0xF2DFA0);

    companion object {
        const val TOWN_HALF = 80f

        fun at(x: Float, z: Float): Zone = when {
            kotlin.math.abs(x) < TOWN_HALF && kotlin.math.abs(z) < TOWN_HALF -> TOWN
            x >= 0f && z >= 0f -> CANDY
            x < 0f && z >= 0f -> DINO
            x < 0f -> FARM
            else -> BEACH
        }
    }
}
