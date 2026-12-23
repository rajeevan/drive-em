# Little Drivers

An open-world driving game for young kids, made for Android tablets. Drive around a toy town,
collect stars, race animal go-karts and ride a jet ski. There is nothing to
fail: bumping into things just bounces you back with a "boing".

| | |
|---|---|
| ![Driving in Toy Town](docs/images/town.jpg) | ![Racing on the Race Track](docs/images/race.jpg) |
| ![Jet ski on the Open Sea](docs/images/sea.jpg) | ![Choosing a map](docs/images/maps.jpg) |

The game is a native Android app in 3D, made with [Godot 4.8](https://godotengine.org) and
GDScript. All of it is in [`godot/`](godot/README.md). It has no ads, purchases or accounts, and
only uses the network to play together on the same Wi-Fi.

- [Install on a tablet](#install-on-a-tablet)
- [How to play](#how-to-play)
- [For grown-ups](#for-grown-ups)
- [Run it on a computer](#run-it-on-a-computer)
- [Build the Android app](#build-the-android-app)
- [Tests](#tests)
- [What is in this repository](#what-is-in-this-repository)

## Install on a tablet

Needs Android 7.0 or newer with an ARM processor, which nearly every tablet has.

1. Get the APK: [build it yourself](#build-the-android-app), or download it from
   [Releases](https://github.com/rajeevan/little-drivers/releases) when one is published there.
2. Open the APK on the tablet. Android asks once to allow installing apps from that source.
3. To update, install the newer APK over the old one. Stars and settings are kept.

If Android refuses an update, the new APK was signed with a different key. Uninstalling the old
version first fixes that, but it also erases the stars and settings.

## How to play

### Controls

- **Driving dial:** the car drives where your finger points, and faster further from the centre.
- **Gamepad buttons (optional):** in Settings > View, choose "Gamepad buttons": steer left and right on the left, go and reverse on the right, plus the boost button.
- **Keyboard and gamepad (Linux and other computers):** see [Play on Linux](#play-on-linux) for the keys and buttons. They are also listed in Settings > View.
- **Zoom:** Settings > View > "Adjust zoom" hides the menu so you see only the game, with a tall zoom bar on the right and a big OK button that returns to Settings.
  To go the other way it brakes first, then turns or reverses.
- **Speedometer (top left):** the speed in km/h with ten blocks that grow taller and light up as you go faster. They turn cyan while boosting.
- **Top middle:** stars, trophies and (if fuel is on) the fuel gauge in one line. The settings gear is always in the top right corner, with the mini-map under it.
- **Rocket boost button:** on the Race Track, bottom right. The lap and your place show as a glowing strip at the bottom. It refills slowly, and faster with stars.
- **Green jump button:** on the Wetland map, the horse jumps over hurdles, hay bales, crates and fences.
- **Arrow near the car:** shows the way, for example to a delivery, the car you are chasing or, when
  the tank is low, a fuel station. With **Helper arrow** on in Settings > Camera, it floats above the car in every view and points to the target (the nearest star when nothing else).
- **Gear icon:** settings. The game pauses while they are open.
- **Android back button** (Esc or gamepad Start on a computer): closes what is open, or opens the pause menu, where you can exit.

### Maps

| Map | What you do there |
|---|---|
| Toy Town | Drive anywhere: the town, Candy Land (with a rollercoaster), Safari Park, Happy Farm and Sunny Beach (with a water park) |
| Seaside | Drive anywhere along beaches and the sea |
| Sand Dunes | Drive anywhere over big sand hills |
| Ghost Town | Ride the Bat-mobile through a dark, spooky town and knock down friendly floating ghosts instead of collecting stars |
| Safari Run | Race a rival round a dirt track through the savanna |
| Jungle Run | Race a rival round a twisty trail with puddles and leaf piles |
| Open Sea | Ride a jet ski or speed boat over ramps and through trails of gates |
| Race Track | Race three animal go-karts on Toy Park, Sky City, Moon or Space, with 11 animal drivers to pick from |
| Wetland | Ride a horse (chestnut, dapple grey or palomino) along boardwalks past ponds, lily pads, frogs, reeds and thatched cottages, and jump the hurdles. No fuel, police or deliveries here |

**New town** (or **New map**) in settings makes a fresh random layout of Toy Town, Seaside, Sand
Dunes, the Open Sea or the Wetland.

### Stars, cars and games

- **Cars:** 15 to choose from (the Bat-mobile comes with the Ghost Town). Three are ready at the start (the Bat-mobile is free too) and the rest unlock as you collect stars.
- **Garage:** spend stars on extras such as flames, a spoiler or gold wheels. Spending never locks
  a car again.
- **Police chase:** drive the police car, with lights and siren, and catch the cheeky red car.
- **Delivery jobs:** in Toy Town, pick up a parcel at the shop and follow the arrow to the house.
- **Fuel:** fill up by driving through a fuel station. An empty car still crawls along, and fuel
  can be switched off.
- **Weather and time of day:** sun, rain, snow, day and night.

### Play together

Two to four tablets on the same Wi-Fi can drive in the same world.

1. On one tablet, open settings > **Game** > **Play together with friends** > **Host a game**.
2. On the others, open the same screen and tap the game under **Games nearby**.
3. If it does not show up, tap **Join with a code** and type the code from the first tablet.

## For grown-ups

- **Play time limit:** settings > **Grown-ups** > **Play time limit and PIN**. Choose how long the
  game can be played in every 12 hours. When the time is up, the game stops until the 12 hours are
  over or you enter the PIN and give fresh time.
- **Forgot the PIN?** In Android Settings > Apps > Little Drivers > Storage, tap **Clear cache**.
  That removes the PIN and the limit, and keeps the stars.
- **Unlock all cars** is on the same tab.
- **If the game runs slowly:** Graphics on the same tab is on Auto, which lowers the detail by
  itself. Choose **Low** to force it.
- **If a turning map gives a headache:** settings > **View** > **Map stays still**, the default.
  **Chase Cam** is the low view behind the car shown in the pictures above.

## Play on Linux

Each release also has a Linux (64-bit) build next to the APK. It uses the GL Compatibility
renderer, so it needs a graphics driver with OpenGL 3.3 and runs on the GPU.

- **AppImage** (`Little_Drivers-vX.Y.Z-x86_64.AppImage`): works on most distributions without installing anything.
  Make it executable (`chmod +x Little_Drivers-*.AppImage`) and run it. If your system has no FUSE,
  run it with `--appimage-extract-and-run`.
- **Zip** (`little-drivers-vX.Y.Z-linux-x86_64.zip`): unpack it and run `./little-drivers.x86_64`. Keep the `.pck` file next to it.

There is no .deb or .rpm. Say so if you want one.

| | Keyboard | Gamepad |
|---|---|---|
| Drive, steer | Arrow keys or W A S D | Left stick or D-pad to steer, right trigger or A to go |
| Brake or reverse | Down arrow, S or Space | Left trigger or B |
| Boost (Race Track) | B or Shift | Y |
| Jump (Wetland horse) | J | Y |
| Siren and lights (police car) | E and L | Right and left bumper |
| Pause menu (settings, change map, exit) | Esc or P | Start |

The on-screen dial and buttons are hidden on a desktop computer (they show on phones and tablets). Turn them on or off in Settings > Controls; with them on, the mouse works like a finger.
The menus are used with the mouse. The mapping is made in `godot/scripts/controls.gd`.

## Run it on a computer

1. Download the [Godot 4.8 editor](https://github.com/godotengine/godot/releases/tag/4.8-stable)
   (the standard version, not .NET).
2. Clone this repository and import `godot/project.godot` in Godot.
3. Press F5. Drive with the arrow keys, WASD or a gamepad (see [Play on Linux](#play-on-linux)), and use the mouse as a finger.

The commands below run from the top folder of the repository and expect Godot to be on your `PATH`
as `godot`. After a fresh clone, let Godot import the models and sounds once:

    godot --headless --path godot --import

## Build the Android app

You need:

- Godot 4.8 and its export templates (Editor > Manage Export Templates)
- JDK 17 or newer
- the Android SDK with these packages:

      sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.1.0"

Then:

1. In Godot, open Editor Settings > Export > Android and fill in the Java SDK and Android SDK paths.
2. Choose the signing key. `godot/export_presets.cfg` points to a path from the original build
   machine, so set these to your own keystore:

       export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$HOME/.android/debug.keystore"
       export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey
       export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android

   If you have no keystore yet, make one:

       mkdir -p ~/.android
       keytool -genkeypair -keystore ~/.android/debug.keystore -storepass android \
         -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug"

3. Build:

       mkdir -p build
       godot --headless --path godot --export-release Android ../build/LittleDrivers.apk

4. Install over USB, with USB debugging on:

       adb install -r build/LittleDrivers.apk

Keep the keystore safe and out of the repository. Updates only install over the old version when
they are signed with the same key.

Releases take their version from the release tag. For an APK you build yourself, set `version/name`
and `version/code` in `godot/export_presets.cfg` and `config/version` in `godot/project.godot`. The
code follows from the name: 0.17.0 is 1700, and 1.2.3 is 10203.

Publishing a release on GitHub builds the APK and attaches it to that release. See
[docs/releasing.md](docs/releasing.md) for the steps and the one-time signing setup.

## Tests

    godot --headless --path godot --script tests/run_tests.gd

This checks the maps, the car physics and that every car loads. It ends with `FAILURES: 0` when all
is well. The tests for racing, Wi-Fi play and the rest are listed in
[`godot/README.md`](godot/README.md#tests).

## What is in this repository

| Folder | What it is |
|---|---|
| [`godot/`](godot/README.md) | **The game (3D, version 0.6 and up). All new work happens here.** |
| [`godot2d/`](godot2d/README.md) | The earlier 2D version with a 3D look (0.5), kept for reference |
| `app/` and the Gradle files | The first Kotlin and OpenGL version (0.1 to 0.3), kept for reference |
| `docs/` | Pictures for this page, and [how to make a release](docs/releasing.md) |

## Licence and credits

The code is under the [GNU GPL v3](LICENSE). The models and sounds have their own licences: CC0, and
CC BY 4.0 for the Oculus sounds and the Stunt Rally engine recordings. See
[`godot/CREDITS.md`](godot/CREDITS.md).
