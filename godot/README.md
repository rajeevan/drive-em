# Little Drivers (Godot version)

Open-world driving game for young kids. Godot 4.8, GL Compatibility renderer, GDScript,
exported as a native Android app (landscape tablets).

Drive around Toy Town and the four lands around it (Candy Land, Safari Park, Happy Farm,
Sunny Beach), collect stars, honk funny horns. Nothing to fail: bumping into things just
bounces you back with a "boing".

## Playing
- Driving dial: the car drives the way your finger points. Up = forwards, the orange part at the
  bottom = backwards. Further from the centre = faster. Changing direction brakes to a stop
  first (brake lights and squeak), then reverses with white lights and beeps.
- Yellow button: a random funny horn. Animals nearby dance when you honk.
- Speed bar with the gear underneath, on the side without the dial.
- Gear icon: settings. Pick a car (more cars unlock with stars), colour, free driving or police
  chase, engine sound, dial side, volumes, zoom. Saved on the device.
- Police chase: catch the cheeky red car (red dot on the map). Lights button and WEE-OO siren.
- On the map: stars, booster pads, hearts, balloons, paint puddles, a car wash, ramps,
  chicks and penguins crossing the road, farm and safari animals.
- Keyboard works too (arrows or WASD) for testing on a computer.

## Build
1. Godot 4.8 editor and export templates (github.com/godotengine/godot-builds releases).
2. Android SDK with `platforms;android-36` and `build-tools;36.1.0`; set the SDK path in
   Editor Settings > Export > Android. JDK 17+.
3. `export_presets.cfg` signs with `~/.android/debug.keystore` (same key as the earlier
   Kotlin builds, so the APK installs as an update).

        godot --headless --path godot --export-release Android build/LittleDrivers.apk

Tests (world, car physics, gearbox, never-stuck driving, every car builds):

    godot --headless --path godot --script tests/run_tests.gd

Screenshots (needs a display, e.g. `xvfb-run`): `tests/shots.gd`, `tests/feature_shots.gd`.

## Code map
- `scripts/main.gd`: game loop, camera, sound and event wiring
- `scripts/world.gd`: map generation (roads, lands, buildings, trees, water), collision grid
- `scripts/car_physics.gd`, `gearbox.gd`: arcade driving, brake-before-reverse, drift, bounce
- `scripts/car_visual.gd`: car models, wheels, lamps, paint, smoke, police lights
- `scripts/extras.gd`, `effects.gd`: stars, pickups, animals, ramps, car wash, police chase
- `scripts/engine_audio.gd`, `sfx.gd`: recorded engine loops pitched by revs, sound effects
- `scripts/hud.gd`, `settings_panel.gd`: touch controls and settings
- `shaders/`: ground, water, booster pad and car paint

Credits: see `CREDITS.md`.
