# Little Drivers

An open-world driving game for young kids, native Android (Kotlin + OpenGL ES 3.0, no engine).

Drive a cartoon car around a bright toy town, collect stars, honk funny horns.
Nothing to fail: bumping into things just bounces you back with a "boing".

## Controls
- Driving dial (bottom left): put a finger on it and the car drives the way the finger points.
  Up = forwards, down = backwards, sideways = turn. Further from the centre = faster.
  Changing between forwards and backwards always brakes to a stop first (brake lights, squeak),
  then reverses with white reversing lights and beeps.
- Yellow button (bottom right): random funny horn (beep, quack, moo, trumpet)
- Keyboard/gamepad also work: arrows or WASD, space for the horn

## Build
Needs JDK 17+ and the Android SDK (platform 35).

    ./gradlew assembleRelease      # app/build/outputs/apk/release/app-release.apk
    ./gradlew testReleaseUnitTest  # world + physics tests

The release build is signed with the debug key so it can be sideloaded for testing.

## Code map
- `World.kt`: map generation (roads, houses, towers, parks, ponds, lake, farm, stones), colliders, stars
- `Car.kt`: arcade physics, brake-before-reverse gears, cartoon bounce/hop/wobble
- `CarModel.kt`: the rounded car (lofted body with wheel arches, glass cabin, lamps, wheels)
- `GameRenderer.kt`: game loop, camera (`CAM_HEIGHT`, `CAM_BACK`), drawing, confetti
- `ControlPadView.kt`: on-screen pad, star counter, mini-map
- `Sounds.kt`: all sounds synthesised at start-up (no audio files)
