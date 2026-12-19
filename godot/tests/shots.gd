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
	main.no_picker = true
	main.force_map = OS.get_environment("MAP") if OS.get_environment("MAP") != "" else "town"
	if OS.get_environment("QUALITY") != "":
		main.force_quality = int(OS.get_environment("QUALITY"))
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
		["preview", Vector2(0, 20), 0.0, Vector2(0, 0.5), 40, 2.2],
	]
	if main.force_map != "town":
		plan = [
			["run_start", "start", 0.0, Vector2(0, 0.0), 40],
			["run_drive", "start", 0.0, Vector2(0, 1.0), 150],
			["run_puddle", "puddle", 0.0, Vector2(0, 0.7), 40],
			["run_leaves", "leaves", 0.0, Vector2(0, 0.7), 40],
			["run_branch", "branch", 0.0, Vector2(0, 0.0), 30],
			["run_far", "loop:0.45", 0.0, Vector2(0, 0.8), 60],
			["run_overview", "start", 0.0, Vector2(0, 0.0), 30, 4.0],
			["picker", null, 0.0, Vector2(0, 0), 20],
			["preview", "loop:0.6", 0.0, Vector2(0, 0.5), 40, 2.6],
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
		main.settings.rider_view = OS.get_environment("RIDER") == "1"
		if p[1] is String:
			var w = main.world
			var at := Vector2.ZERO
			var dir := Vector2(0, 1)
			var loop: PackedVector2Array = w.run_loop
			if p[1] == "start":
				at = Vector2(main.car.x, main.car.z)
				dir = w.finish.dir
				at = w.nearest_on_track(w.finish.p - dir * 6.0)[0]
			elif p[1] == "puddle" or p[1] == "leaves":
				var arr: Array = w.splash_puddles if p[1] == "puddle" else w.leaf_piles
				var target: Vector2 = arr[0].p
				var i := _nearest(loop, target)
				dir = (loop[(i + 1) % loop.size()] - loop[i]).normalized()
				at = target - dir * 9.0
			elif p[1] == "branch":
				var b: Dictionary = w.run_branches[0]
				var bp: PackedVector2Array = b.pts
				at = bp[0]
				dir = (bp[3] - bp[0]).normalized()
			else:
				var i := int(float(p[1].split(":")[1]) * loop.size())
				at = loop[i]
				dir = (loop[(i + 1) % loop.size()] - loop[i]).normalized()
			p[1] = at
			p[2] = atan2(dir.x, dir.y)
		if p[0] == "picker":
			main._open_picker()
		main.hud.visible = p[0] != "preview" and p[0] != "picker"
		if main.picker != null and p[0] != "picker":
			main.picker.queue_free()
			main.picker = null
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

func _nearest(loop: PackedVector2Array, t: Vector2) -> int:
	var best := 0
	for i in loop.size():
		if loop[i].distance_squared_to(t) < loop[best].distance_squared_to(t):
			best = i
	return best
