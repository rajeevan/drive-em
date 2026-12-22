extends SceneTree
## Race track checks: the track is a closed line with a real loop, and a race
## always finishes, whether you drive flat out with boosts or slowly.
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1

func _init() -> void:
	var only := OS.get_environment("TRACK")
	for id in RaceTrack.TRACKS:
		if only != "" and id != only:
			continue
		_track(id)
	_settings()
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)

func _track(id: String) -> void:
	var w := World.new()
	root.add_child(w)
	w.generate(7, "race", id)
	var t: RaceTrack = w.race_track
	print("race track: " + id)
	check(t.id == id, "built the %s track" % id)
	check(t != null and t.total > 800.0, "the track is long (%.0f m)" % t.total)
	check(t.pts[0].distance_to(t.pts[t.pts.size() - 1]) < 1.6, "the track joins up")
	var top := -INF
	var upside_down := false
	for i in t.pts.size():
		if t.in_loop(i * RaceTrack.STEP):
			top = maxf(top, t.pts[i].y)
			upside_down = upside_down or t.ups[i].y < -0.9
	check(top > RaceTrack.LOOP_R * 1.8, "there is a loop-the-loop (%.1f m high)" % top)
	check(upside_down, "the loop goes upside down")
	check(not t.gaps.is_empty() and t.boosts.size() >= 6, "jumps and boost strips (%d)" % t.boosts.size())
	for b in t.boosts:
		if absf(b.u) + b.half > RaceTrack.W * 0.5 or b.half * 2.0 > RaceTrack.W * 0.6:
			check(false, "boost strip at %.0f only covers part of the track" % b.s)
	for i in t.boosts.size():
		for j in range(i + 1, t.boosts.size()):
			var d := absf(fposmod(t.boosts[i].s - t.boosts[j].s + t.total * 0.5, t.total) - t.total * 0.5)
			if d < 12.0:
				check(false, "boost strips %d and %d overlap" % [i, j])
	if id != "moon":
		check(t.helix_range.x >= 0.0, "a spiral climb")
		var hi := -INF
		for i in t.pts.size():
			hi = maxf(hi, t.pts[i].y)
		var after: float = t.sample(t.helix_range.y + float(t.cfg.helix.hold) + float(t.cfg.helix.drop) + 5.0)[0].y
		check(hi - after > 15.0, "a big drop after it (%.0f m)" % (hi - after))
	if id == "park":
		check(not t.tanks.is_empty(), "an underwater tube")
		check(not t.tunnels.is_empty(), "a tunnel")
	check(t.star_rows.size() > 30, "stars along the track (%d)" % t.star_rows.size())
	for i in t.pts.size():
		if not t.pts[i].is_finite() or not t.ups[i].is_finite():
			check(false, "track point %d is broken" % i)
			break
	_race(w, 1.0, true, "flat out with boosts")
	_race(w, 0.55, false, "gently, no boosts")
	w.free()

func _settings() -> void:
	# picking a map saves it and the game reloads: every map must survive that
	var gs := GameSettings.new()
	gs.load_settings()
	var keep := gs.map
	for m in World.MAPS:
		gs.map = m
		gs.save()
		var back := GameSettings.new()
		back.load_settings()
		check(back.map == m, "picking %s is remembered after the reload" % m)
	var kt := gs.race_track
	gs.race_track = "moon"
	gs.kart_animal = "sloth"
	gs.save()
	var back2 := GameSettings.new()
	back2.load_settings()
	check(back2.race_track == "moon" and back2.kart_animal == "sloth", "track and driver are remembered")
	gs.map = keep
	gs.race_track = kt
	gs.kart_animal = "dog"
	gs.save()

func _race(w: World, throttle: float, boosts: bool, what: String) -> void:
	print("race: " + what)
	var fx := Effects.new()
	var car := CarPhysics.new()
	var rg := RaceGame.new()
	rg.setup(w, fx, car, "giraffe")
	var seen := {}
	var place := [0]
	rg.event.connect(func(k, d):
		seen[k] = seen.get(k, 0) + 1
		if k == "finish":
			place[0] = d)
	var time := 0.0
	var dt := 1.0 / 30.0
	var jumps_seen := 0
	var max_place_flips := 0
	var last_place := 0
	var flips := 0
	var max_cam_jump := 0.0
	var prev_cam := Vector3.ZERO
	var prev_pos := Vector3.ZERO
	var max_pos_jump := 0.0
	var n := 0
	var prev_vk := 0.0
	var prev_vc := 0.0
	while time < 500.0 and not seen.has("finish"):
		if boosts:
			rg.try_boost()
		# uneven frames, like a busy tablet
		var fdt := dt * (1.0 if n % 7 != 3 else 2.3)
		n += 1
		rg.update(fdt, 0.25 * sin(time * 0.4), throttle)
		var cam := rg.camera_xform(fdt, 1.0).origin
		var pos: Vector3 = car.rail_xform.origin
		var me: Dictionary = rg.racers[0]
		# camera and car move about as far as the car's speed says, never a jump
		if n > 5:
			# the on-screen speed of the kart and camera must not jump from one frame to the next
			var vk := pos.distance_to(prev_pos) / fdt
			var vc := cam.distance_to(prev_cam) / fdt
			if not rg.track.in_loop(me.s) and not rg.track.in_ranges(me.s, rg.track.jumps) and n > 300:
				var jk: float = absf(vk - prev_vk) / (me.v * 0.25 + 3.0)
				if jk > 1.0 and OS.get_environment("DEBUG") != "":
					print("  jerk %.2f s=%.1f vk=%.1f prev=%.1f v=%.1f fdt=%.3f u=%.2f push=%.2f boost=%.2f helix=%s fly=%.2f" % [jk, fposmod(me.s, rg.track.total), vk, prev_vk, me.v, fdt, me.u, me.push, me.boost, rg.track.in_helix(me.s), me.flying])
				max_pos_jump = maxf(max_pos_jump, jk)
				max_cam_jump = maxf(max_cam_jump, absf(vc - prev_vc) / (me.v * 0.25 + 3.0))
			prev_vk = vk
			prev_vc = vc
		prev_cam = cam
		prev_pos = pos
		if me.place != last_place:
			flips += 1
			last_place = me.place
		time += fdt
	check(seen.has("finish"), "the race finishes (%.0f s, came %d)" % [time, place[0]])
	check(time > 60.0 and time < 300.0, "a race takes a minute or a few")
	check(seen.get("count", 0) == 4, "3, 2, 1, go!")
	check(seen.get("lap", 0) == rg.laps - 1, "the next laps are called out")
	check(seen.get("loop", 0) == rg.laps * rg.track.loops.size(), "every loop, every lap (%d)" % seen.get("loop", 0))
	check(seen.get("jump", 0) == rg.laps * rg.track.jumps.size(), "every jump, every lap (%d)" % seen.get("jump", 0))
	check(seen.get("pad", 0) >= 2, "boost strips work (%d)" % seen.get("pad", 0))
	check(max_pos_jump < 1.25, "the kart moves smoothly (worst speed change %.2f)" % max_pos_jump)
	check(max_cam_jump < 1.25, "the camera moves smoothly (worst step %.2f)" % max_cam_jump)
	check(flips < 40, "your place doesn't flicker (%d changes)" % flips)
	var res := rg.results()
	check(res.size() == 4 and res[0][2] == 1, "results list everyone in order")
	check(seen.get("star", 0) > 0, "you pick up stars (%d)" % seen.get("star", 0))
	if boosts:
		check(seen.get("boost", 0) > 3, "the boost button refills (%d)" % seen.get("boost", 0))
		check(place[0] <= 2, "going flat out with boosts gets a top place")
	for r in rg.racers:
		check(r.s > rg.track.total * (rg.laps - 0.6), "%s keeps racing" % r.name)
	rg.free()
	fx.free()
