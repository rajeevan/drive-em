# Little Drivers: the 3D game

The Godot project of the game: Godot 4.8, GL Compatibility renderer, GDScript, exported as a native
Android app for landscape tablets. How to play, install and build is in the
[main README](../README.md). This page is for working on the code.

## Tests

Run these from the top folder of the repository, after importing the project once with
`godot --headless --path godot --import`. Each prints `ok` or `FAIL` per check.

| Command | What it checks |
|---|---|
| `godot --headless --path godot --script tests/run_tests.gd` | Maps, car physics, gearbox, every car loads |
| `godot --headless --fixed-fps 60 --path godot --script tests/wetland_test.gd` | Wetland map is built; a hurdle stops the horse, a jump clears it |
| `godot --headless --path godot --script tests/race_test.gd` | All race tracks can be finished (`TRACK=moon` for just one) |
| `MAP=safari godot --headless --fixed-fps 60 --path godot --script tests/run_map_test.gd` | An autopilot drives a lap (`safari` or `jungle`) |
| `godot --headless --fixed-fps 60 --path godot --script tests/point_drive_test.gd` | The car goes where the finger points |
| `godot --headless --fixed-fps 60 --path godot --script tests/unstick_test.gd` | The car backs out when it is stuck |
| `godot --headless --fixed-fps 60 --path godot --script tests/keyboard_test.gd` | Keys and gamepad drive, steer, horn, boost, siren, lights, pause |
| `godot --headless --fixed-fps 60 --path godot --script tests/gamepad_test.gd` | Gamepad buttons drive and steer; zoom screen hides the menu |
| `godot --headless --path godot --script tests/engine_test.gd` | Every engine sound loads and blends |
| `godot --headless --path godot --script tests/parental_test.gd` | PIN, play time limit and the 12-hour reset |
| `sh godot/tests/net_test.sh` | Two copies find each other and share a map |
| `sh godot/tests/net_game_test.sh` | Two whole games play together (needs `xvfb-run`) |

Screenshots go to `/tmp/shots`. They need a display, or `xvfb-run` on a server:

    MAP=race TRACK=park SHOTS=race_loop xvfb-run -a -s "-screen 0 1280x800x24" \
      godot --rendering-driver opengl3 --path godot --fixed-fps 30 --script tests/shots.gd

`MAP` picks the map, `SHOTS` the scenes (listed in `tests/shots.gd`), `RIDER=1` the Chase Cam view, `TURN=1` the turning map, `GUIDE=1` the helper arrow
and `QUALITY` the graphics level (0 to 2).

## Code map

All in `scripts/`:

| Files | What they do |
|---|---|
| `main.gd` | Game loop, cameras, and wiring of sounds and events |
| `game_data.gd`, `game_settings.gd` | List of cars, boats and garage items; saved settings |
| `world.gd` | Generates the open maps: roads, hills, buildings, trees, collisions |
| `run_track.gd` | Safari Run and Jungle Run |
| `sea_world.gd`, `sea_fun.gd` | Open Sea and its gate trails |
| `wetland_world.gd`, `wetland_fun.gd` | Wetland: boardwalks, ponds, cottages, reeds, hurdles; frogs, fireflies and splashes |
| `horse_model.gd` | The horse and rider (built from simple shapes, three coats). `CarVisual._animate_horse` gallops the legs |
| `ghost_props.gd` | Pumpkins and gravestones of the Ghost Town (the rest is in `world.gd`, `sky_weather.gd`, `extras.gd`) |
| `race_track.gd`, `race_game.gd`, `race_results.gd` | Race tracks, racing and the results card |
| `kart_model.gd`, `animal_driver.gd` | Go-karts and their animal drivers |
| `theme_park.gd`, `water_park.gd` | Rollercoaster and water slide rides |
| `car_physics.gd`, `gearbox.gd`, `collider.gd` | Driving, gears and bumping |
| `car_visual.gd`, `effects.gd`, `flat_art.gd` | Car models, lamps, smoke, confetti and drawn textures |
| `extras.gd` | Stars, boosters, balloons, animals, car wash, police chase |
| `delivery.gd`, `fuel.gd`, `guide_arrow.gd` | Delivery jobs, fuel, arrow |
| `sky_weather.gd` | Day, night, rain and snow |
| `engine_audio.gd`, `sfx.gd` | Engine recordings blended by revs; sound effects |
| `hud.gd`, `map_picker.gd`, `settings_panel.gd` | Touch controls, map cards and settings |
| `net.gd`, `net_ui.gd` | Wi-Fi play (UDP ports 24680 and 24681) |
| `parental.gd`, `parental_ui.gd` | Play time limit and PIN |

Also: `shaders/` for ground, roads, water, paint and fur, `assets/` for models and sounds, and
`tools/` for the scripts that prepared some sounds and pictures.

## Good to know

- To add a car, add a line to `CARS` in `game_data.gd`.
- Graphics on Auto start at medium and step down when the game runs slowly.
- Keep flat layers on the ground at least 3 cm apart, or they flicker on tablets.
- `tests/` and `tools/` are left out of the APK.

Credits: see [`CREDITS.md`](CREDITS.md).
