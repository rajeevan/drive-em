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

## Effects that make no particles (they need a running scene tree).
class QuietEffects extends Effects:
	func sparkle(_pos: Vector3, _colour := Color.WHITE) -> void:
		pass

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
	test_friendly_bumps()
	test_stones()
	test_push()
	test_fuel()
	test_maths()
	test_theme_park()
	test_water_park()
	test_delivery()
	test_new_maps()
	test_new_town()
	test_ghost_town()
	test_sea()
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)

func test_start_free():
	print("start position")
	check(not world.blocked(world.start_pos.x, world.start_pos.y, CarPhysics.RADIUS + 0.5), "start is free")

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
		var sp := world.warp(Vector2(rr, rng.randf_range(-230, 230)))
		car.x = sp.x
		car.z = sp.y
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
	var ok := true
	for c in GameData.CARS:
		var v := CarVisual.new()
		root.add_child(v)
		v.build(c, 0)
		if v.length < 2.0 or v.length > 7.5 or v.width < 1.0:
			ok = false
			print("    odd size: ", c.id, " ", v.length, " x ", v.width)
		v.free()
	check(ok, "every car builds at a sensible size")

func test_friendly_bumps():
	print("friendly bumps")
	# find a building wall facing a road and drive along it, nose turned in a little
	var house: Collider = null
	for c in world.colliders:
		if c.kind == "house" and c.r == 0.0 and absf(c.cx()) < 70 and absf(c.cz()) < 70 and c.x1 - c.x0 > 6.0:
			house = c
			break
	check(house != null, "found a building")
	if house == null:
		return
	var car := CarPhysics.new()
	car.x = house.x0 + 1.0
	car.z = house.z0 - car.half_w - 0.6
	car.heading = PI * 0.5 + 0.25   # along +x, turned a bit towards the wall (+z)
	car.move_heading = car.heading
	car.speed = 10.0
	var bumped := 0.0
	for i in 60:
		bumped = maxf(bumped, car.update(1.0 / 60.0, 0.0, 1.0, world))
	check(bumped == 0.0, "brushing a wall: no bounce")
	check(car.speed > 6.0, "brushing a wall: keeps going (%.1f)" % car.speed)
	check(car.x > house.x0 + 8.0, "brushing a wall: slides along it")
	# straight into the wall fast: a cartoon bounce
	var c2 := CarPhysics.new()
	c2.x = house.cx()
	c2.z = house.z0 - car.half_len - 3.0
	c2.heading = 0.0
	c2.move_heading = 0.0
	c2.speed = 15.0
	var b2 := 0.0
	for i in 60:
		b2 = maxf(b2, c2.update(1.0 / 60.0, 0.0, 0.0, world))
	check(b2 > 0.0 and c2.speed <= 0.0, "head-on at speed: boing and bounce back")
	# slowly into the wall: just stops, no bounce
	var c3 := CarPhysics.new()
	c3.x = house.cx()
	c3.z = house.z0 - car.half_len - 2.0
	c3.speed = 4.0
	var b3 := 0.0
	for i in 90:
		b3 = maxf(b3, c3.update(1.0 / 60.0, 0.0, 0.4, world))
	check(b3 == 0.0, "slow into a wall: no bounce")
	# driving past a tree close by doesn't touch it
	var tree: Collider = null
	for c in world.colliders:
		if c.kind == "tree" and not world.blocked(c.cx() - 2.2, c.cz(), 1.2) and absf(c.cx()) < 200 and absf(c.cz()) < 200:
			var clear := true
			for k in range(-12, 13, 2):
				if world.blocked(c.cx() - 2.2, c.cz() + k, 1.05):
					clear = false
			if clear:
				tree = c
				break
	if tree != null:
		var c4 := CarPhysics.new()
		c4.x = tree.cx() - 2.2
		c4.z = tree.cz() - 10.0
		c4.speed = 10.0
		for i in 120:
			c4.update(1.0 / 60.0, 0.0, 1.0, world)
		check(c4.speed > 9.0 and absf(c4.x - (tree.cx() - 2.2)) < 0.05, "passing 2 m from a tree: no touch")

func test_stones():
	print("small stones")
	check(world.bumps.size() > 10, "%d small stones to drive over" % world.bumps.size())
	var b: Dictionary = world.bumps[0]
	for s in world.bumps:
		if not world.blocked(s.p.x, s.p.y - 6.0, 1.3) and not world.blocked(s.p.x, s.p.y, 1.3) and not world.blocked(s.p.x, s.p.y + 4.0, 1.3):
			b = s
			break
	var car := CarPhysics.new()
	car.x = b.p.x
	car.z = b.p.y - 6.0
	car.speed = 8.0
	var hopped := false
	for i in 60:
		car.update(1.0 / 60.0, 0.0, 0.6, world)
		if car.hop > 0.05: hopped = true
	check(hopped and car.speed > 6.0 and car.z > b.p.y + 2.0, "drives over a stone with a little hop")

func test_push():
	print("pushing loose things")
	var fx := Effects.new()
	root.add_child(fx)
	var ex := Extras.new()
	root.add_child(ex)
	ex.setup(world, fx)
	check(ex.loose.size() > 60, "%d loose things on the map" % ex.loose.size())
	var cone: Dictionary = {}
	for o in ex.loose:
		var clear := true
		for k in range(-8, 12):
			if world.blocked(o.pos.x, o.pos.y + k, 1.6):
				clear = false
		if String(o.key).contains("cone") and clear:
			cone = o
			break
	if cone.is_empty():
		cone = ex.loose[0]
	var start: Vector2 = cone.pos
	var car := CarPhysics.new()
	car.x = start.x
	car.z = start.y - 7.0
	car.speed = 9.0
	for i in 90:
		car.update(1.0 / 60.0, 0.0, 1.0, world)
		ex._update_loose(1.0 / 60.0, car)
	check((cone.pos as Vector2).distance_to(start) > 3.0, "the car shoves a %s away (%.1f m)" % [cone.key, (cone.pos as Vector2).distance_to(start)])
	check(car.speed > 5.0, "and keeps driving (%.1f)" % car.speed)
	ex.free()
	fx.free()

func test_ramps_on_roads():
	print("road features")
	var ok := true
	for r in world.ramps + world.boosters + world.puddles:
		if not world.on_road(r.x, r.z):
			ok = false
	check(ok and world.ramps.size() == 10 and world.boosters.size() == 16, "ramps, boosters and puddles sit on roads")

func test_fuel():
	print("fuel")
	check(world.fuel_stations.size() == 4, "4 fuel stations in town (%d)" % world.fuel_stations.size())
	var reach := 0
	for st in world.fuel_stations:
		if not world.blocked(st.p.x, st.p.y, CarPhysics.RADIUS + 0.5):
			reach += 1
	check(reach == world.fuel_stations.size(), "you can drive under every station")
	var f := Fuel.new()
	root.add_child(f)
	f.setup(world)
	var car := CarPhysics.new()
	var st: Dictionary = world.fuel_stations[0]
	car.x = st.p.x + 60.0
	car.z = st.p.y + 60.0
	f.update(0.016, car)
	for i in 1000:
		car.x += 3.0
		f.update(0.016, car)
	check(f.level < 0.0001, "the tank empties after a long drive")
	var k := f.update(0.016, car)
	check(k < 0.5 and k > 0.2, "empty tank: the car crawls (%.2f)" % k)
	check(f.needs_fuel(), "empty tank asks for fuel")
	car.x = st.p.x
	car.z = st.p.y
	f._last = Vector2(car.x, car.z)
	for i in 200:
		f.update(0.02, car)
	check(f.level >= 1.0, "a station fills the tank")
	check(f.update(0.016, car) == 1.0, "full speed again")
	var safari := World.new()
	root.add_child(safari)
	safari.generate(7, "safari")
	check(safari.fuel_stations.size() == 2, "2 fuel stations on Safari Run")
	for p in safari.fuel_stations:
		check(safari.distance_to_track(p.p) < 1.0, "station is over the track")

func test_maths():
	print("maths")
	var s := GameSettings.new()
	var m := MathsGame.new()
	root.add_child(m)
	m.setup(world, s)
	s.maths_add = true; s.maths_sub = true; s.maths_mul = false
	s.maths_min = 2; s.maths_max = 9
	var good := true
	for i in 300:
		var sum: Array = m.make_sum()
		var parts: PackedStringArray = str(sum[0]).split(" ")
		var a := int(parts[0]); var b := int(parts[2])
		if a < 2 or a > 9 or b < 2 or b > 9 or sum[1] < 0:
			good = false
		var w := m.wrong_answers(sum[1])
		if w.size() != 3 or w.has(sum[1]) or w.min() < 0:
			good = false
	check(good, "+ and - stay inside 2..9, never negative, 3 different wrong answers")
	s.maths_add = false; s.maths_sub = false; s.maths_mul = true
	s.maths_tables = [3, 7]
	good = true
	for i in 200:
		var sum: Array = m.make_sum()
		if int(sum[1]) % 3 != 0 and int(sum[1]) % 7 != 0:
			good = false
	check(good, "times only uses the chosen tables")
	m.start(world.start_pos)
	check(m.bubbles.size() == 4, "4 answers float on the map")
	var apart := true
	for b in m.bubbles:
		if world.blocked(b.pos.x, b.pos.y, 3.0):
			apart = false
	check(apart, "answers are in free places")
	# drive into a wrong one, then the right one
	var car := CarPhysics.new()
	var wrong = null
	for b in m.bubbles:
		if b.value != m.answer:
			wrong = b
	car.x = wrong.pos.x; car.z = wrong.pos.y
	m.update(0.016, car)
	check(m.hint and wrong.wrong, "wrong answer turns red and shows the way")
	var ap: Vector2 = m.answer_pos()
	car.x = ap.x; car.z = ap.y
	m.update(0.016, car)
	for i in 120:
		m.update(0.016, car)
	check(m.number == 2 and m.first_try == 0, "right answer moves on to sum 2")

func test_theme_park():
	print("theme park")
	check(not world.theme_park.is_empty(), "town has a theme park")
	var tp: Dictionary = world.theme_park
	check(not world.blocked(tp.entrance.x, tp.entrance.y, CarPhysics.RADIUS + 0.3), "the gate is open")
	check(not world.blocked(tp.road_point.x, tp.road_point.y, CarPhysics.RADIUS + 0.5), "you come out onto a free road")
	var park := ThemePark.new()
	root.add_child(park)
	park.setup(world)
	check(park.at_gate(tp.entrance), "driving into the gate starts a ride")
	park.start_ride()
	var t := 0.0
	var top := 0.0
	var ended := [false]
	park.event.connect(func(k): if k == "end": ended[0] = true)
	while t < 120.0 and not ended[0]:
		park.update(1.0 / 30.0)
		top = maxf(top, park._v)
		t += 1.0 / 30.0
	check(ended[0], "the ride comes back to the station (%.0f s)" % t)
	check(t > 15.0 and t < 70.0, "a ride lasts a good while but not too long")
	check(top > 12.0, "it gets fast on the drops (%.1f m/s)" % top)

func test_water_park():
	print("water park")
	check(not world.water_park.is_empty(), "town has a water park")
	var wp: Dictionary = world.water_park
	check(not world.blocked(wp.entrance.x, wp.entrance.y, CarPhysics.RADIUS + 0.3), "the water park gate is open")
	check(not world.blocked(wp.road_point.x, wp.road_point.y, CarPhysics.RADIUS + 0.5), "you leave the water park onto a free road")
	var fx := Effects.new()
	root.add_child(fx)
	var w := WaterPark.new()
	root.add_child(w)
	w.setup(world, fx)
	check(w.at_gate(wp.entrance), "driving into the water park gate starts a ride")
	var c := CarPhysics.new()
	w.start_ride()
	var t := 0.0
	var top := 0.0
	var high := 0.0
	var kinds := {}
	w.event.connect(func(k): kinds[k] = true)
	while t < 120.0 and not kinds.has("end"):
		w.update(1.0 / 30.0, c)
		top = maxf(top, w._v)
		high = maxf(high, c.hop)
		t += 1.0 / 30.0
	check(kinds.has("end"), "the water ride finishes (%.0f s)" % t)
	check(kinds.has("top") and kinds.has("splash"), "it goes up the tower and splashes into the pool")
	check(t > 20.0 and t < 70.0, "a water ride lasts a good while but not too long")
	check(top > 10.0, "it goes fast down the slide (%.1f m/s)" % top)
	check(high > 12.0, "the slide starts up high (%.1f m)" % high)
	check(not w.riding, "the car is let go after the ride")
	w.queue_free()
	fx.queue_free()

func test_delivery():
	print("delivery")
	check(not world.depot.is_empty(), "town has a pizza & parcel shop")
	check(world.houses.size() > 20, "lots of houses to deliver to (%d)" % world.houses.size())
	var bad := 0
	for h in world.houses:
		if world.blocked(h.door.x, h.door.y, CarPhysics.RADIUS):
			bad += 1
	check(bad < world.houses.size() / 10, "house doors are on free road (%d blocked)" % bad)
	var d := Delivery.new()
	root.add_child(d)
	d.setup(world)
	d.start()
	var car := CarPhysics.new()
	car.x = world.depot.p.x
	car.z = world.depot.p.y
	d.update(0.016, car)
	check(d.state == "to_house" and d.kind != "", "the shop gives you a parcel")
	car.x = d.house.door.x
	car.z = d.house.door.y
	d.update(0.016, car)
	check(d.done == 1 and d.state == "to_shop", "driving to the door delivers it")

func test_new_maps():
	for m in ["seaside", "dunes", "ghost"]:
		print(m)
		var w := World.new()
		root.add_child(w)
		w.generate(7, m)
		check(not w.is_run(), "%s is an open world" % m)
		check(not w.blocked(w.start_pos.x, w.start_pos.y, CarPhysics.RADIUS + 0.5), "start is free")
		check(w.fuel_stations.size() == 4, "4 fuel stations")
		check(w.houses.size() > 5, "houses for deliveries (%d)" % w.houses.size())
		var fx := Effects.new()
		root.add_child(fx)
		var ex := Extras.new()
		root.add_child(ex)
		ex.setup(w, fx)
		var blocked := 0
		for st in ex.stars:
			if w.blocked(st.pos.x, st.pos.y, 1.5):
				blocked += 1
		check(blocked == 0, "every star is reachable")


## "New town": other layout numbers must still give a sound map.
func test_new_town():
	for sd in [12345, 777, 424242]:
		print("new town layout ", sd)
		var w := World.new()
		root.add_child(w)
		w.generate(sd, "town")
		check(not w.blocked(w.start_pos.x, w.start_pos.y, CarPhysics.RADIUS + 0.5), "start is free")
		check(w.fuel_stations.size() == 4, "4 fuel stations")
		var bad := 0
		for r in w.ramps + w.boosters:
			if not w.on_road(r.x, r.z):
				bad += 1
		check(bad == 0, "ramps and boosters on roads")
		var doors := 0
		for h in w.houses:
			if w.blocked(h.door.x, h.door.y, 1.0):
				doors += 1
		check(doors == 0, "house doors on free road (%d houses)" % w.houses.size())
		var on_road_blocked := 0
		for line in w.road_lines:
			for q in line:
				if w.blocked(q.x, q.y, 1.0) and not w.under_fuel_canopy(q, 2.0):
					on_road_blocked += 1
		check(on_road_blocked == 0, "roads are clear (%d blocked)" % on_road_blocked)
		var steep := 0.0
		for hl in w.hills:
			steep = maxf(steep, hl.h * PI * hl.n / (hl.b - hl.a))
		check(steep < 0.25, "hills are gentle (steepest %.2f)" % steep)
		check(not w.theme_park.is_empty(), "theme park is there")
		w.queue_free()

## Ghost Town: floating ghosts instead of stars, the Bat-mobile, a night that never ends.
func test_ghost_town():
	print("ghost town")
	var w := World.new()
	root.add_child(w)
	w.generate(7, "ghost")
	check(World.tint != Color.WHITE, "houses and trees are tinted dusky")
	check(w.ghost_props.size() > 80, "pumpkins and gravestones (%d)" % w.ghost_props.size())
	check(w.lamps.size() > 10, "street lamps for the night (%d)" % w.lamps.size())
	var fx := QuietEffects.new()
	root.add_child(fx)
	var ex := Extras.new()
	root.add_child(ex)
	ex.setup(w, fx)
	check(ex.stars.size() == Extras.STAR_COUNT, "30 ghosts out")
	check(ex.stars[0].star.texture == FlatArt.ghost(), "the pickups are ghosts")
	check(ex._bats.size() > 5, "bats flutter about")
	# drive through a ghost: it is knocked down and collected
	var car := CarPhysics.new()
	var g: Dictionary = ex.stars[0]
	car.x = g.pos.x
	car.z = g.pos.y
	var got := [0]
	ex.fun.connect(func(kind, _p, _d): if kind == "star": got[0] += 1)
	ex.update(0.016, car)
	check(got[0] == 1 and g.gone, "driving into a ghost collects it")
	check(ex._falling.size() == 1, "and knocks it down")
	for i in 60:
		ex.update(0.016, car)
	check(ex._falling.is_empty(), "the knocked ghost fades away")
	var bat := GameData.car_by_id("batmobile")
	check(bat.get("extra", "") == "bat" and bat.stars == 0, "the Bat-mobile is there from the start")
	# the night is locked, whatever the time of day setting says
	var env := Environment.new()
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	var sun := DirectionalLight3D.new()
	var settings := GameSettings.new()
	settings.daytime = "day"
	var vis := CarVisual.new()
	root.add_child(vis)
	var sk := SkyWeather.new()
	root.add_child(sk)
	sk.setup(settings, w, env, sun, vis, 1)
	check(sk.night > 0.99, "it is always night")
	check(env.ambient_light_energy > 0.4, "but never pitch black (ambient %.2f)" % env.ambient_light_energy)
	var t := World.new()
	root.add_child(t)
	t.generate(7, "town")
	check(World.tint == Color.WHITE, "other maps are not tinted")

func test_sea():
	print("open sea")
	var w := World.new()
	root.add_child(w)
	w.generate(7, "sea")
	check(w.islands.size() >= 8, "islands (%d)" % w.islands.size())
	check(w.gate_trails.size() >= 5, "gate trails (%d)" % w.gate_trails.size())
	check(w.ramps.size() >= 10, "ramps to jump (%d)" % w.ramps.size())
	check(not w.blocked(w.start_pos.x, w.start_pos.y, CarPhysics.RADIUS + 1.0), "start is free")
	var gb := 0
	for tr in w.gate_trails:
		for g in tr:
			if w.blocked(g.p.x, g.p.y, 2.0):
				gb += 1
	check(gb == 0, "every gate is free to ride through")
	var fx := Effects.new()
	root.add_child(fx)
	var ex := Extras.new()
	root.add_child(ex)
	ex.setup(w, fx)
	var blocked := 0
	for st in ex.stars:
		if w.blocked(st.pos.x, st.pos.y, 1.5):
			blocked += 1
	check(blocked == 0, "every star is reachable")
	# ride a boat through the first gate trail
	var sf := SeaFun.new()
	root.add_child(sf)
	sf.setup(w)
	var car := CarPhysics.new()
	car.water = true
	var got := [0]
	sf.event.connect(func(k, _p, _d): if k == "gate" or k == "trail": got[0] += 1)
	var tr0: Array = w.gate_trails[0]
	for g in tr0:
		car.x = g.p.x - g.dir.x * 1.0
		car.z = g.p.y - g.dir.y * 1.0
		sf.update(0.1, car)
	check(got[0] == tr0.size(), "riding through all gates counts them (%d)" % got[0])
