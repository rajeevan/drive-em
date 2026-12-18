# Little Drivers

An open-world driving game for young kids, native Android (Kotlin + OpenGL ES 3.0, no engine).

Drive a cartoon car around a bright toy town, collect stars, honk funny horns.
Nothing to fail: bumping into things just bounces you back with a "boing".

## Controls
- Left thumb: ◀ ▶ steer
- Right thumb: green GO, orange BACK
- Yellow button (bottom middle): random funny horn (beep, quack, moo, trumpet)
- Keyboard/gamepad also work: arrows or WASD, space for the horn

## Build
Needs JDK 17+ and the Android SDK (platform 35).

    ./gradlew assembleRelease      # app/build/outputs/apk/release/app-release.apk
    ./gradlew testReleaseUnitTest  # world + physics tests

The release build is signed with the debug key so it can be sideloaded for testing.

## Code map
- `World.kt`: map generation (roads, houses, towers, parks, ponds, lake, farm, stones), colliders, stars
- `Car.kt`: arcade physics, cartoon bounce/hop/wobble, car meshes
- `GameRenderer.kt`: game loop, camera (`CAM_HEIGHT`, `CAM_BACK`), drawing, confetti
- `ControlPadView.kt`: on-screen pad, star counter, mini-map
- `Sounds.kt`: all sounds synthesised at start-up (no audio files)
