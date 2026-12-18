extends SceneTree
## Close-ups of each fun thing on the map.
var main
var f := 0
var step := 0
var plan := []

func _init():
	DirAccess.make_dir_recursive_absolute("/tmp/fshots")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)

func _near(p: Vector2, along := Vector2(0, -7)) -> Array:
	return [p + along, atan2(-along.x, -along.y)]

func _setup_plan():
	var ex = main.extras
	var w = main.world
	var s0 = ex.stars[0].pos
	plan.append(["star", _near(s0)])
	plan.append(["heart", _near(ex.hearts[0].pos)])
	plan.append(["balloon", _near(ex.balloons[0].pos)])
	var b = w.boosters[0]
	plan.append(["booster", _near(Vector2(b.x, b.z), Vector2(-b.dx, -b.dz) * 7)])
	var p = w.puddles[0]
	plan.append(["puddle", _near(Vector2(p.x, p.z), Vector2(-p.dx if p.has("dx") else 0, -12))])
	var cw = w.car_wash
	plan.append(["carwash", _near(Vector2(cw.x, cw.z), Vector2(-cw.dx, -cw.dz) * 9)])
	var ap = w.animal_paths[0]
	plan.append(["crossing", _near((ap.a + ap.b) * 0.5, Vector2(0, -7))])
	var wd = ex.wanderers[0]
	plan.append(["zoo", _near(wd.pos, Vector2(0, -7))])
	plan.append(["robber", null])
	var r = w.ramps[0]
	plan.append(["ramp", _near(Vector2(r.x, r.z), Vector2(-r.dx, -r.dz) * 9)])

func _process(_d):
	f += 1
	if f == 3:
		_setup_plan()
	if f < 5:
		return false
	if step >= plan.size():
		quit()
		return true
	var p = plan[step]
	if f == 5 and p[0] == "robber":
		main._set_police(true)
		main.visual.lights_on = true
		var rp = main.extras.robber_lane_pos()
		var h = main.extras.robber.heading
		p[1] = [rp - Vector2(sin(h), cos(h)) * 12.0, h]
	if f == 5:
		main.car.x = p[1][0].x
		main.car.z = p[1][0].y
		main.car.heading = p[1][1]
		main.car.move_heading = p[1][1]
		main.car.speed = 0.0
		main._cam_heading = p[1][1]
		main.settings.zoom = 0.8
		main.test_input = Vector2(0, 0.7) if p[0] == "robber" else Vector2(0, 0)
		main._update_camera(1.0, true)
	if f == 5 + 12:
		root.get_viewport().get_texture().get_image().save_png("/tmp/fshots/%02d_%s.png" % [step, p[0]])
		step += 1
		f = 4
	return false
