# Little Drivers

An open-world driving game for young kids.

**Current version (0.5+): the 2D Godot project with a 3D look in [`godot2d/`](godot2d/README.md).**
The 3D Godot version (0.4) is in [`godot/`](godot/README.md) and also holds the baking tool for
the 2D pictures. The Kotlin + OpenGL version below (0.1 to 0.3) is kept for reference.

Drive a cartoon car around a bright toy town, collect stars, honk funny horns.
Nothing to fail: bumping into things just bounces you back with a "boing".

## Controls
- Driving dial (bottom left): put a finger on it and the car drives the way the finger points.
  Up = forwards, down = backwards, sideways = turn. Further from the centre = faster.
  Changing between forwards and backwards always brakes to a stop first (brake lights, squeak),
  then reverses with white reversing lights and beeps.
- Yellow button (opposite corner): random funny horn (beep, quack, moo, trumpet)
- Gear icon (top middle): settings. Dial on the left or right, engine and effects volume,
  zoom, engine sound (family car, sports car, big truck, electric, putt-putt boat),
  car shape (classic, sports, jeep, bubble) and colour. Saved on the device.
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
- `ControlPadView.kt`: driving dial, horn, gear icon, star counter, mini-map
- `Settings.kt` / `SettingsPanel.kt`: saved options and the settings screen
- `Sounds.kt`: all sounds synthesised at start-up (no audio files)
