extends SceneTree
## Renders screenshots of the game for checking by eye (run under xvfb with opengl3).
var main
var f := 0
var step := 0
var out := "/tmp/shots/"
var plan := []

func _init():
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var only := OS.get_environment("SHOTS")
	plan = [
		["start", Vector2(0, -4), 0.0, Vector2(0, 0.0), 40],
		["drive", Vector2(0, -4), 0.0, Vector2(0.0, 1.0), 120],
		["turn", null, 0.0, Vector2(0.8, 1.0), 50],
		["candy", Vector2(120, 80), PI * 0.5, Vector2(0, 0.6), 50],
		["safari", Vector2(-160, 120), 0.0, Vector2(0, 0.6), 50],
		["farm", Vector2(-120, -160), PI * 0.5, Vector2(0, 0.6), 50],
		["beach", Vector2(160, -120), 0.0, Vector2(0, 0.6), 50],
		["lagoon", Vector2(160, -120), PI * 0.5, Vector2(0, 0.0), 30, 3.0],
		["overview", Vector2(0, -4), 0.0, Vector2(0, 0.0), 30, 6.0],
		["police", Vector2(0, 40), 0.0, Vector2(0, 0.8), 60],
		["settings", null, 0.0, Vector2(0, 0), 20],
	]
	if only != "":
		var keep := []
		for p in plan:
			if only.split(",").has(p[0]):
				keep.append(p)
		plan = keep

func _process(_d):
	f += 1
	if f < 5:
		return false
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
		if p[0] == "police":
			main._set_police(true)
			main.visual.lights_on = true
		if p[0] == "settings":
			main._open_settings()
		main.test_input = p[3]
		main.settings.zoom = p[5] if p.size() > 5 else 1.0
	if f == 5 + n:
		var img = root.get_viewport().get_texture().get_image()
		img.save_png(out + "%02d_%s.png" % [step, p[0]])
		print("shot ", p[0], " car=", Vector2(main.car.x, main.car.z), " speed=", main.car.speed, " fps=", Engine.get_frames_per_second())
		step += 1
		f = 4
	return false
