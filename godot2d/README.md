# Little Drivers (2D with a 3D look)

The same kids' driving game as `../godot/`, but drawn in 2D so it runs light
on any tablet. Godot 4.8, GL Compatibility renderer, GDScript.

## How the 3D look works
- `../godot/tools/bake2d.gd` renders every free Kenney model into flat pictures:
  trees, cars, animals and props as horizontal cut-away slices; buildings as a
  roof plus four walls; the star and heart as one picture each. It also writes
  the map layout from the 3D world generator. Run it with
  `xvfb-run -a godot --path ../godot --rendering-driver opengl3 --script tools/bake2d.gd`,
  then `python3 tools/trim_slices.py assets/baked` (drops the hidden insides of
  slices so the tablet draws less).
- `shaders/stack.gdshader` lifts each slice by its height: tall things lean
  towards the top of the screen and away from the middle, so the stacks and
  walls look solid and turn with the camera. Shadows fall along a fixed sun.
- Static models are merged into a few meshes per 80 m map chunk.

## Driving feel
- The car is two round ends, so it fits past trees and lamp posts.
- Touching a wall at an angle slides along it; only driving straight into
  something fast gives a cartoon bounce.
- Small stones, plants and flowers can be driven over (a little hop).
- Cones, bins, benches, crates, chairs, hay bales and parasols get shoved away.

## Tests
- `godot --headless --path . --script tests/run_tests.gd`
- Screenshots: `xvfb-run -a -s "-screen 0 1280x800x24" godot --path . --rendering-driver opengl3 --script tests/shots.gd`
  (and `tests/feature_shots.gd`)
