extends SceneTree
## Point-to-drive with the map standing still: the car goes where the finger points on screen.
var main
var f := 0
var fails := 0
var phase := 0
var start := Vector2.ZERO
const CASES := [[Vector2(1, 0), Vector2(-1, 0)], [Vector2(0, -1), Vector2(0, 1)], [Vector2(-1, 0), Vector2(1, 0)], [Vector2(0, 1), Vector2(0, -1)]]

func _init():
	main = load("res://scenes/main.tscn").instantiate()
	main.no_picker = true
	main.force_map = OS.get_environment("MAP") if OS.get_environment("MAP") != "" else "town"
	root.add_child(main)

func _process(_d):
	f += 1
	if f < 3:
		return false
	main.settings.turn_view = false
	if phase >= CASES.size():
		print("FAILURES: ", fails)
		quit(1 if fails > 0 else 0)
		return true
	if f == 3:
		start = main.world.warp(Vector2.ZERO)
		main.car.x = start.x; main.car.z = start.y; main.car.speed = 0.0
		main.car.heading = 0.0; main.car.move_heading = 0.0
	main.hud.point_dir = CASES[phase][0]
	main.hud.point_power = 1.0
	if f == 3 + (260 if phase == 3 else 150):
		var moved := Vector2(main.car.x, main.car.z) - start
		var want: Vector2 = CASES[phase][1]
		# it got going and now heads where the finger points (it may have had to
		# swing round a corner on the curvy roads to get there)
		var facing := Vector2(sin(main.car.heading), cos(main.car.heading))
		var ok := moved.length() > 8.0 and (moved.normalized().dot(want) > 0.6 or facing.dot(want) > 0.9)
		print("  ", "ok  " if ok else "FAIL", " finger ", CASES[phase][0], " -> moved ", moved.round())
		if not ok: fails += 1
		phase += 1
		f = 2
	return false
