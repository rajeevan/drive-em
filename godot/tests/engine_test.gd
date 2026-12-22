extends SceneTree
## Every engine kind loads its recordings and picks sensible loops at all revs;
## only cars follow the chosen sound.
var fails := 0
func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var e := EngineAudio.new()
	root.add_child(e)
	await process_frame
	for k in EngineAudio.KINDS:
		e.set_kind(k)
		e.start(false)
		check(e._players.size() == (EngineAudio.KINDS[k].rpms as Array).size(), "%s has %d loops" % [k, e._players.size()])
		var all_loaded := true
		for p in e._players:
			if (p as AudioStreamPlayer).stream == null:
				all_loaded = false
		check(all_loaded, "%s loops load" % k)
		var ok := true
		for i in 12:
			var rpm := i / 10.0
			e.update(0.016, rpm, 1.0, rpm)
			var on := 0
			for p in e._players:
				var pl: AudioStreamPlayer = p
				if pl.volume_db > -60.0:
					on += 1
					if pl.pitch_scale < 0.449 or pl.pitch_scale > 2.101:
						ok = false
						print("    rpm %.1f pitch %.3f" % [rpm, pl.pitch_scale])
			if on < 1 or on > 2:
				ok = false
				print("    rpm %.1f: %d on" % [rpm, on])
		check(ok, "%s: 1-2 loops on, pitch in range" % k)
	e.set_kind("car")
	check(e.kind == "family4", "old saved kind maps to a new one")
	var s := GameSettings.new()
	s.map = "town"
	s.engine_sound = "supercar"
	s.car_id = "sedan"
	check(s.engine_for_car() == "supercar", "a car plays the chosen sound")
	for id in ["tractor", "fire", "ambulance", "garbage", "icecream", "future"]:
		s.car_id = id
		check(s.engine_for_car() == GameData.car_by_id(id).engine, "%s keeps its own sound" % id)
	s.engine_sound = "auto"
	s.car_id = "race"
	check(s.engine_for_car() == "hotrod", "match car")
	check(GameData.car_by_id("bathtub").id == "sedan", "no bathtub any more")
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
