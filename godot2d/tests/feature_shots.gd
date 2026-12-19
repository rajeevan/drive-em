extends SceneTree
## Close-up screenshots of features (run under xvfb with opengl3).
var main
var f := 0
var step := 0
var out := "/tmp/fshots/"
var plan := []

func _init():
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	main.no_picker = true
	main.force_map = OS.get_environment("MAP") if OS.get_environment("MAP") != "" else "town"
	root.add_child(main)

func _setup_plan():
	var star: Vector2 = main.extras.stars[3].pos
	var cone := Vector2.ZERO
	for o in main.extras.loose:
		if String(o.key).contains("construction"):
			cone = o.pos
			break
	var ramp: Dictionary = main.world.ramps[0]
	var heart: Vector2 = main.world.heart_spots[0]
	var balloon: Vector2 = main.world.balloon_spots[0]
	plan = [
		["star", star - Vector2(0, 14), 0.0, Vector2(0, 0.0), 20],
		["cones_before", cone - Vector2(0, 12), 0.0, Vector2(0, 0.0), 10],
		["cones_after", null, 0.0, Vector2(0, 0.8), 70],
		["ramp", Vector2(ramp.x, ramp.z) - Vector2(ramp.dx, ramp.dz) * 30.0, atan2(ramp.dx, ramp.dz), Vector2(0, 1.0), 118],
		["heart", heart - Vector2(0, 10), 0.0, Vector2(0, 0.0), 20],
		["balloon", balloon - Vector2(0, 10), 0.0, Vector2(0, 0.0), 20],
		["turning", Vector2(80, 20), 0.6, Vector2(0.0, 0.0), 20],
		["settings", null, 0.0, Vector2(0, 0), 20],
	]

func _process(_d):
	f += 1
	if f < 5:
		return false
	if plan.is_empty():
		_setup_plan()
	if step >= plan.size():
		quit()
		return true
	var p = plan[step]
	var n: int = p[4]
	if f == 5:
		if p[1] != null:
			main.car.x = p[1].x
			main.car.z = p[1].y
			main.car.heading = p[2]
			main.car.move_heading = p[2]
			main.car.speed = 0.0
			main._cam_heading = p[2]
			main._update_camera(1.0, true)
		if p[0] == "settings":
			main._open_settings()
		main.test_input = p[3]
	if f == 5 + n:
		var img = root.get_viewport().get_texture().get_image()
		img.save_png(out + "%02d_%s.png" % [step, p[0]])
		print("shot ", p[0], " car=", Vector2(main.car.x, main.car.z), " hop=", main.car.hop, " fps=", Engine.get_frames_per_second())
		step += 1
		f = 4
	return false
