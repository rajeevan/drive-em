extends SceneTree
## Safari and jungle runs: an autopilot drives the loop. Checks the car stays on the
## track, never gets stuck, finishes a lap, and the puddles, leaves and rival all work.
## Run: MAP=safari godot --headless --fixed-fps 60 --path . --script tests/run_map_test.gd
var main
var f := 0
var fails := 0
var events := {}
var max_off := 0.0
var stuck := 0.0
var max_stuck := 0.0
var rival_start := Vector2.ZERO
var rival_moved := 0.0
var speed_sum := 0.0
const FRAMES := 7800

func _init():
	main = load("res://scenes/main.tscn").instantiate()
	main.no_picker = true
	main.force_map = OS.get_environment("MAP") if OS.get_environment("MAP") != "" else "safari"
	root.add_child(main)

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1

func _process(_d):
	f += 1
	if f == 2:
		main.extras.fun.connect(func(k, _p, _x): events[k] = events.get(k, 0) + 1)
		_check(main.world.is_run(), "map is a run: " + main.world.title)
		_check(main.world.paths.size() >= 3, "%d paths (loop + branches)" % main.world.paths.size())
		_check(main.world.splash_puddles.size() > 0, "%d puddles" % main.world.splash_puddles.size())
		_check(main.world.leaf_piles.size() > 0, "%d leaf piles" % main.world.leaf_piles.size())
		var start := Vector2(main.car.x, main.car.z)
		_check(main.world.distance_to_track(start) < 1.0, "starts on the track")
		if not main.extras.rival.is_empty():
			rival_start = main.extras.rival.pos
	if f < 3:
		return false
	var loop: PackedVector2Array = main.world.run_loop
	var p := Vector2(main.car.x, main.car.z)
	var best := 0
	var bd := INF
	for i in loop.size():
		var d := p.distance_squared_to(loop[i])
		if d < bd:
			bd = d
			best = i
	var target := loop[(best + 6) % loop.size()]
	var w := (target - p).normalized()
	# drive like a child would: point the finger where to go (the car backs up by itself if stuck)
	main.settings.turn_view = false
	main.settings.chase_view = false
	main.test_input = null
	main.hud.point_dir = Vector2(-w.x, -w.y)
	main.hud.point_power = 1.0
	var off: float = main.world.distance_to_track(p) - main.world.track_w * 0.5
	max_off = maxf(max_off, off)
	speed_sum += absf(main.car.speed)
	if f > 120 and absf(main.car.speed) < 1.0:
		stuck += 1.0 / 60.0
		max_stuck = maxf(max_stuck, stuck)
		if absf(stuck - 3.0) < 0.01: print("  stuck at ", p, " in ", main.test_input, " sp ", main.car.speed, " gear ", main.car.gear, " hop ", main.car.hop, " bump ", main.world.bump_at(p.x, p.y, 1.0))
	else:
		stuck = 0.0
	if not main.extras.rival.is_empty():
		rival_moved = maxf(rival_moved, (main.extras.rival.pos as Vector2).distance_to(rival_start))
	if f >= FRAMES:
		print("  events: ", events)
		_check(max_off < RunTrack.OFF_ROAD + 0.5, "never past the off-road limit (max %.1f m past the edge)" % max_off)
		_check(max_stuck < 1.0, "never stuck (%.1f s)" % max_stuck)
		_check(speed_sum / f > 10.0, "keeps a good speed (avg %.1f)" % (speed_sum / f))
		_check(events.get("lap", 0) >= 1, "finished a lap")
		_check(events.get("puddle", 0) >= 1, "splashed through a puddle")
		_check(rival_moved > 50.0, "rival races along (%.0f m)" % rival_moved)
		print("  stars %d, leaves %d" % [events.get("star", 0), events.get("leaves", 0)])
		print("FAILURES: ", fails)
		quit(1 if fails > 0 else 0)
	return false
