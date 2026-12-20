extends SceneTree
## Race track checks: the track is a closed line with a real loop, and a race
## always finishes, whether you drive flat out with boosts or slowly.
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1

func _init() -> void:
	var w := World.new()
	root.add_child(w)
	w.generate(7, "race")
	var t: RaceTrack = w.race_track
	print("race track")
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
	check(not t.gaps.is_empty() and not t.tunnels.is_empty() and t.boosts.size() >= 4, "jump, tunnel and boost pads")
	check(t.star_rows.size() > 30, "stars along the track (%d)" % t.star_rows.size())
	for i in t.pts.size():
		if not t.pts[i].is_finite() or not t.ups[i].is_finite():
			check(false, "track point %d is broken" % i)
			break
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
	gs.map = keep
	gs.save()
	_race(w, 1.0, true, "flat out with boosts")
	_race(w, 0.55, false, "gently, no boosts")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)

func _race(w: World, throttle: float, boosts: bool, what: String) -> void:
	print("race: " + what)
	var fx := Effects.new()
	var car := CarPhysics.new()
	var rg := RaceGame.new()
	rg.setup(w, fx, car)
	var seen := {}
	var place := [0]
	rg.event.connect(func(k, d):
		seen[k] = seen.get(k, 0) + 1
		if k == "finish":
			place[0] = d)
	var time := 0.0
	var dt := 1.0 / 30.0
	while time < 400.0 and not seen.has("finish"):
		if boosts:
			rg.try_boost()
		rg.update(dt, 0.25 * sin(time * 0.4), throttle)
		time += dt
	check(seen.has("finish"), "the race finishes (%.0f s, came %d)" % [time, place[0]])
	check(time > 60.0 and time < 240.0, "a race takes a minute or a few")
	check(seen.get("count", 0) == 4, "3, 2, 1, go!")
	check(seen.get("lap", 0) == 2, "laps 2 and 3 are called out")
	check(seen.get("loop", 0) == 3 and seen.get("jump", 0) == 3, "loop and jump every lap")
	check(seen.get("pad", 0) >= 6, "boost pads work (%d)" % seen.get("pad", 0))
	check(seen.get("star", 0) > 0, "you pick up stars (%d)" % seen.get("star", 0))
	if boosts:
		check(seen.get("boost", 0) > 3, "the boost button refills (%d)" % seen.get("boost", 0))
		check(place[0] <= 2, "going flat out with boosts gets a top place")
	for r in rg.racers:
		check(r.s > rg.track.total * 2.0, "%s keeps racing" % r.name)
	rg.free()
	fx.free()
