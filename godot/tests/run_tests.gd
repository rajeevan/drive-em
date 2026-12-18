extends SceneTree
## Headless tests: godot --headless --path . --script tests/run_tests.gd
var failures := 0
var world: World

func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		failures += 1

func _init():
	world = World.new()
	root.add_child(world)
	world.generate(7)
	test_start_free()
	test_stars()
	test_brakes_before_reversing()
	test_reverse_when_stopped()
	test_gearbox()
	test_steering()
	test_never_stuck()
	test_cars_build()
	test_ramps_on_roads()
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)

func test_start_free():
	print("start position")
	check(not world.blocked(0.0, -4.0, CarPhysics.RADIUS + 0.5), "start is free")

func test_stars():
	print("stars")
	var fx := Effects.new()
	root.add_child(fx)
	var ex := Extras.new()
	root.add_child(ex)
	ex.setup(world, fx)
	check(ex.stars.size() == Extras.STAR_COUNT, "%d stars spawned" % ex.stars.size())
	var bad := 0
	for s in ex.stars:
		if world.blocked(s.pos.x, s.pos.y, 2.0) or absf(s.pos.x) > World.HALF - 3 or absf(s.pos.y) > World.HALF - 3:
			bad += 1
	check(bad == 0, "every star is reachable (%d blocked)" % bad)
	var hb := 0
	for h in world.heart_spots:
		if world.blocked(h.x, h.y, 2.0): hb += 1
	check(hb == 0 and world.heart_spots.size() == 20, "hearts reachable")
	ex.free()
	fx.free()

func test_brakes_before_reversing():
	print("brake before reverse")
	var car := CarPhysics.new()
	car.x = 0; car.z = -4
	for i in 120: car.update(1.0 / 60.0, 0.0, 1.0, null)
	check(car.speed > 5.0, "drives forward (%.1f)" % car.speed)
	var braked := false
	var reversed_while_moving := false
	for i in 200:
		car.update(1.0 / 60.0, 0.0, -1.0, null)
		if car.braking: braked = true
		if car.reversing() and car.speed > 0.31: reversed_while_moving = true
	check(braked, "brake lights came on")
	check(not reversed_while_moving, "did not reverse while still rolling forward")
	check(car.reversing() and car.speed < -0.5, "then reverses (%.1f)" % car.speed)

func test_reverse_when_stopped():
	print("reverse straight away when stopped")
	var car := CarPhysics.new()
	car.update(1.0 / 60.0, 0.0, -1.0, null)
	check(car.reversing() and not car.braking, "gear changes at once, no braking")

func test_steering():
	print("steering")
	var car := CarPhysics.new()
	for i in 60: car.update(1.0 / 60.0, 0.0, 0.5, null)   # crawl
	var h0 := car.heading
	for i in 30: car.update(1.0 / 60.0, 0.4, 0.5, null)   # small turn for half a second at low speed
	check(absf(car.heading - h0) > 0.08, "answers a small turn at low speed (%.2f rad)" % absf(car.heading - h0))
	var fast := CarPhysics.new()
	for i in 300: fast.update(1.0 / 60.0, 0.0, 1.0, null)
	for i in 60: fast.update(1.0 / 60.0, 1.0, 1.0, null)
	var h1 := fast.heading
	for i in 30: fast.update(1.0 / 60.0, 0.0, 1.0, null)    # let go
	check(absf(fast.heading - h1) < 0.15, "stops turning soon after letting go (%.2f rad more)" % absf(fast.heading - h1))
	var rate := 0.0
	var c2 := CarPhysics.new()
	for i in 300: c2.update(1.0 / 60.0, 0.0, 1.0, null)
	var hh := c2.heading
	for i in 60: c2.update(1.0 / 60.0, 1.0, 1.0, null)
	rate = absf(c2.heading - hh)
	check(rate > 0.5 and rate < 1.3, "full lock at top speed is calm (%.2f rad in 1 s)" % rate)

func test_gearbox():
	print("gearbox")
	var car := CarPhysics.new()
	var gb := Gearbox.new()
	var shifts := 0
	var dips := 0
	var last_rpm := 0.0
	for i in 60 * 12:
		car.accel_scale = gb.accel_factor()
		car.update(1.0 / 60.0, 0.0, 1.0, null)
		gb.update(1.0 / 60.0, car.speed, CarPhysics.MAX_SPEED, 1.0, false, false)
		if gb.just_shifted: shifts += 1
		if gb.shifting and gb.rpm < last_rpm - 0.002: dips += 1
		last_rpm = gb.rpm
	check(shifts == 3, "three upshifts to top gear (%d)" % shifts)
	check(dips > 5, "revs dip while shifting")
	check(gb.gear == 3, "ends in 4th gear")

func test_never_stuck():
	print("never stuck (random driving all over the map)")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var stuck := 0
	var runs := 24
	for r in runs:
		var car := CarPhysics.new()
		# random start on a road
		var rr: float = World.ROADS[rng.randi() % World.ROADS.size()]
		car.x = rr
		car.z = rng.randf_range(-230, 230)
		car.heading = rng.randf() * TAU
		car.move_heading = car.heading
		var steer := 0.0
		var throttle := 1.0
		var window_start := Vector2(car.x, car.z)
		var window_t := 0.0
		for i in 60 * 60:
			if i % 90 == 0:
				steer = rng.randf_range(-1, 1)
				throttle = 1.0 if rng.randf() < 0.8 else -1.0
			car.update(1.0 / 60.0, steer, throttle, world)
			window_t += 1.0 / 60.0
			if window_t >= 6.0:
				var moved := Vector2(car.x, car.z).distance_to(window_start)
				if moved < 1.0 and not can_escape(car):
					stuck += 1
					print("    stuck at ", Vector2(car.x, car.z))
					break
				window_start = Vector2(car.x, car.z)
				window_t = 0.0
			# never inside anything
			if world.blocked(car.x, car.z, CarPhysics.RADIUS - 0.25):
				stuck += 1
				print("    inside a collider at ", Vector2(car.x, car.z))
				break
	check(stuck == 0, "%d runs x 60 s, none stuck" % runs)

## What a child would do when wedged: back up with the wheel turned, then drive off.
func can_escape(src: CarPhysics) -> bool:
	for steer in [-1.0, 1.0, 0.0]:
		var c := CarPhysics.new()
		c.x = src.x; c.z = src.z; c.heading = src.heading; c.move_heading = src.heading
		var start := Vector2(c.x, c.z)
		for i in 150: c.update(1.0 / 60.0, steer, -1.0, world)
		for i in 180: c.update(1.0 / 60.0, -steer, 1.0, world)
		if Vector2(c.x, c.z).distance_to(start) > 3.0:
			return true
	return false

func test_cars_build():
	print("all cars build")
	var all_ok := true
	for c in GameData.CARS:
		var v := CarVisual.new()
		root.add_child(v)
		v.build(c, 0)
		var wheels := v.front_wheels.size() + v.back_wheels.size()
		if wheels != 4:
			all_ok = false
			print("    ", c.id, " has ", wheels, " wheels")
		if c.get("paint", false) and v.paint_mats.is_empty():
			all_ok = false
			print("    ", c.id, " has no paint")
		v.free()
	var pv := CarVisual.new()
	root.add_child(pv)
	pv.build(GameData.CARS[0], 0, true)
	check(pv.light_bar_l != null, "police car has a light bar")
	pv.free()
	check(all_ok, "every car has 4 wheels and paint where wanted")

func test_ramps_on_roads():
	print("road features")
	var ok := true
	for r in world.ramps + world.boosters + world.puddles:
		if not world.on_road(r.x, r.z):
			ok = false
	check(ok and world.ramps.size() == 10 and world.boosters.size() == 16, "ramps, boosters and puddles sit on roads")
