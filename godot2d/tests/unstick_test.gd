extends SceneTree
## Point-to-drive gets itself out: the car faces the outer edge of the run map
## (where the soft wall is), the finger points along the track or back to it.
## The car must back up and then head where the finger points.
var main
var f := 0
var fails := 0
var case_i := 0
var t := 0
var start := Vector2.ZERO
var want := Vector2.ZERO
const CASES := ["along", "back"]

func _init():
	main = load("res://scenes/main.tscn").instantiate()
	main.no_picker = true
	main.force_map = "jungle"
	root.add_child(main)

func _setup(kind: String) -> void:
	var w = main.world
	var loop: PackedVector2Array = w.run_loop
	var i := int(loop.size() * 0.37)
	var p := loop[i]
	var along := (loop[i + 1] - loop[i]).normalized()
	var n := Vector2(-along.y, along.x)
	# pick the side with no other track nearby
	for side in [1.0, -1.0]:
		var q: Vector2 = p + n * side * (w.track_w * 0.5 + RunTrack.OFF_ROAD + 2.0)
		if w.distance_to_track(q) > w.track_w * 0.5 + RunTrack.OFF_ROAD:
			n *= side
			break
	var at: Vector2 = p + n * (w.track_w * 0.5 + RunTrack.OFF_ROAD - 2.6)
	main.car.x = at.x; main.car.z = at.y; main.car.speed = 0.0
	main.car.heading = atan2(n.x, n.y); main.car.move_heading = main.car.heading
	want = along if kind == "along" else -n
	start = at
	main.hud.point_dir = Vector2(-want.x, -want.y)
	main.hud.point_power = 1.0

func _process(_d):
	f += 1
	if f < 3:
		return false
	main.settings.turn_view = false
	if case_i >= CASES.size():
		print("FAILURES: ", fails)
		quit(1 if fails > 0 else 0)
		return true
	if t == 0:
		_setup(CASES[case_i])
	main.hud.point_dir = Vector2(-want.x, -want.y)
	main.hud.point_power = 1.0
	t += 1
	var moved := Vector2(main.car.x, main.car.z) - start
	if moved.dot(want) > 15.0 or t > 600:
		var ok := moved.dot(want) > 15.0
		print(("  ok   " if ok else "  FAIL ") + "%s: got going after %.1f s (moved %.0f m the right way)" % [CASES[case_i], t / 60.0, moved.dot(want)])
		if not ok:
			fails += 1
		case_i += 1
		t = 0
	return false
