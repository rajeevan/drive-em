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
	if OS.get_environment("SEED") != "":
		main.force_seed = int(OS.get_environment("SEED"))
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
		["star", "star", 0.0, Vector2(0, 0.0), 30],
		["fuel", "fuel", 0.0, Vector2(0, 0.3), 40],
		["lowfuel", Vector2(0, -4), 0.0, Vector2(0, 0.0), 40],
		["maths", Vector2(0, -4), 0.0, Vector2(0, 0.0), 40],
		["maths_far", Vector2(0, -4), 0.0, Vector2(0, 0.0), 40, 2.5],
		["maths_wrong", Vector2(0, -4), 0.0, Vector2(0, 0.0), 40],
		["park", "park", 0.0, Vector2(0, 0.0), 30, 2.6],
		["ride", "park", 0.0, Vector2(0, 0.0), 420],
		["ride2", "park", 0.0, Vector2(0, 0.0), 260],
		["night", Vector2(0, 20), 0.0, Vector2(0, 0.6), 60],
		["rain", Vector2(0, 20), 0.0, Vector2(0, 0.6), 60],
		["snow", Vector2(0, 20), 0.0, Vector2(0, 0.6), 120],
		["garage", Vector2(0, -4), PI * 0.75, Vector2(0, 0.0), 30, 0.6],
		["delivery", Vector2(0, -4), 0.0, Vector2(0, 0.0), 30, 1.8],
		["picker", null, 0.0, Vector2(0, 0), 20],
		["settings2", null, 0.0, Vector2(0, 0), 20],
		["wpark", "wpark", 0.0, Vector2(0, 0.0), 30, 2.4],
		["wride1", "wpark", 0.0, Vector2(0, 0.0), 260],
		["wride2", "wpark", 0.0, Vector2(0, 0.0), 560],
		["wride3", "wpark", 0.0, Vector2(0, 0.0), 760],
		["wride4", "wpark", 0.0, Vector2(0, 0.0), 900],
		["settings_home", null, 0.0, Vector2(0, 0), 20],
		["settings_view", null, 0.0, Vector2(0, 0), 20],
		["zoom_screen", null, 0.0, Vector2(0, 0), 20],
		["gamepad", null, 0.0, Vector2(0, 0), 20],
		["settings_sound", null, 0.0, Vector2(0, 0), 20],
		["parental_pin", null, 0.0, Vector2(0, 0), 20],
		["parental_panel", null, 0.0, Vector2(0, 0), 20],
		["parental_lock", null, 0.0, Vector2(0, 0), 20],
		["grownups", null, 0.0, Vector2(0, 0), 20],
		["net_menu", null, 0.0, Vector2(0, 0), 20],
		["net_code", null, 0.0, Vector2(0, 0), 20],
		["net_host", null, 0.0, Vector2(0, 0), 20],
		["pause", null, 0.0, Vector2(0, 0), 20],
		["hill", "hill", 0.0, Vector2(0, 0.0), 30],
		["hill_drive", "hill", 0.0, Vector2(0, 1.0), 110],
		["pothole", "pothole", 0.0, Vector2(0, 0.0), 30],
		["roads_high", Vector2(-80, -40), 0.0, Vector2(0, 0.0), 30, 3.0],
	]
	if main.force_map == "seaside":
		plan.append(["preview_sea", Vector2(240, -30), PI * 0.5, Vector2(0, 0.0), 40, 2.2])
	if main.force_map == "dunes":
		plan.append(["preview_dunes", Vector2(-200, 120), PI * 0.25, Vector2(0, 0.0), 40, 2.2])
	if main.force_map == "ghost":
		plan = [
			["ghost_start", Vector2(0, -4), 0.0, Vector2(0, 0.0), 40],
			["ghost_drive", Vector2(0, -4), 0.0, Vector2(0, 1.0), 150],
			["ghost_star", "star", 0.0, Vector2(0, 0.0), 30],
			["ghost_pick", "star", 0.0, Vector2(0, 1.0), 40],
			["ghost_village", Vector2(-80, -40), 0.0, Vector2(0, 0.0), 30, 2.6],
			["ghost_overview", Vector2(0, -4), 0.0, Vector2(0, 0.0), 30, 6.0],
			["ghost_rider", Vector2(0, 20), 0.0, Vector2(0, 0.6), 60],
			["ghost_preview", "star", 0.0, Vector2(0, 0.0), 30, 1.25],
			["ghost_car", Vector2(0, 20), 0.0, Vector2(0, 0.5), 40, 0.6],
			["preview", Vector2(0, 20), 0.0, Vector2(0, 0.5), 40, 2.2],
			["picker", null, 0.0, Vector2(0, 0), 20],
			["settings", null, 0.0, Vector2(0, 0), 20],
		]
	if main.force_map == "sea":
		plan = [
			["sea_start", Vector2(0, -4), 0.0, Vector2(0, 0.0), 40],
			["sea_drive", Vector2(0, -4), 0.0, Vector2(0.3, 1.0), 150],
			["sea_gate", "gate", 0.0, Vector2(0, 0.0), 30],
			["sea_gate_ride", "gate", 0.0, Vector2(0, 1.0), 100],
			["sea_ramp", "ramp", 0.0, Vector2(0, 1.0), 75],
			["sea_overview", Vector2(0, -4), 0.0, Vector2(0, 0.0), 30, 6.0],
			["preview", Vector2(0, 20), 0.0, Vector2(0, 0.5), 60, 2.2],
			["picker", null, 0.0, Vector2(0, 0), 20],
			["picker_boat", null, 0.0, Vector2(0, 0), 20],
			["settings", null, 0.0, Vector2(0, 0), 20],
			["preview_ride", Vector2(0, -4), 0.0, Vector2(0.15, 1.0), 120, 0.55],
		]
	if main.force_map == "wetland":
		plan = [
			["wet_start", Vector2(0, -4), 0.0, Vector2(0, 0.0), 40],
			["wet_drive", Vector2(0, -4), 0.0, Vector2(0.0, 1.0), 110],
			["wet_side", Vector2(0, -4), PI * 0.5, Vector2(0, 0.0), 20, 0.5],
			["wet_side_run", Vector2(0, -4), PI * 0.5, Vector2(0, 1.0), 60, 0.5],
			["preview_side", Vector2(0, -4), PI * 0.5, Vector2(0, 0.0), 20, 0.42],
			["preview_pond", "pond", 0.0, Vector2(0, 0.0), 30, 1.5],
			["wet_hurdles", Vector2(0, 14), 0.0, Vector2(0, 1.0), 20],
			["wet_jump", Vector2(0, 14), 0.0, Vector2(0, 1.0), 38],
			["wet_overview", Vector2(0, -4), 0.0, Vector2(0, 0.0), 30, 6.0],
			["wet_cottage", "cottage", 0.0, Vector2(0, 0.0), 30, 1.6],
			["wet_pond", "pond", 0.0, Vector2(0, 0.0), 30, 1.6],
			["wet_rider", "cottage", 0.0, Vector2(0, 0.0), 30],
			["picker", null, 0.0, Vector2(0, 0), 20],
			["picker_horse", null, 0.0, Vector2(0, 0), 20],
			["preview", Vector2(0, 20), 0.0, Vector2(0, 0.5), 60, 2.2],
			["preview_ride", Vector2(0, -4), 0.0, Vector2(0, 1.0), 120, 0.55],
		]
	if main.force_map in ["safari", "jungle"]:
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
			["fuel", "fuel", 0.0, Vector2(0, 0.3), 40],
			["maths", "start", 0.0, Vector2(0, 0.0), 40],
		]
	if main.force_map == "race":
		plan = [
			["race_count", "race:count", 0.0, Vector2(0, 0.0), 40],
			["race_go", "race:go", 0.0, Vector2(0, 1.0), 150],
			["race_side", "race:go", 0.0, Vector2(0.8, 1.0), 120],
			["race_slide", "race:go", 0.0, Vector2(1.0, 1.0), 14],
			["race_kart", "race:kart:40", 0.0, Vector2(0.6, 1.0), 40],
			["race_loop", "race:loop:-22", 0.0, Vector2(0, 1.0), 50],
			["race_loop2", "race:loop:-22", 0.0, Vector2(0, 1.0), 80],
			["race_jump", "race:jump:6", 0.0, Vector2(0, 1.0), 40],
			["race_spiral", "race:spiral:80", 0.0, Vector2(-0.3, 1.0), 40],
			["race_drop", "race:drop:0", 0.0, Vector2(0, 1.0), 40],
			["race_water", "race:water:8", 0.0, Vector2(0, 1.0), 12],
			["race_tunnel", "race:tunnel:6", 0.0, Vector2(0, 1.0), 30],
			["race_boost", "race:boost", 0.0, Vector2(0, 1.0), 70],
			["race_finish", "race:finish", 0.0, Vector2(0, 1.0), 120],
			["race_results", "race:finish", 0.0, Vector2(0, 1.0), 330],
			["picker_track", null, 0.0, Vector2(0, 0), 20],
			["picker_driver", null, 0.0, Vector2(0, 0), 20],
			["preview", "race:preview", 0.0, Vector2(0, 1.0), 60],
		]
	if only != "":
		var keep := []
		for p in plan:
			if only.split(",").has(p[0]):
				keep.append(p)
		plan = keep

func _process(_d):
	f += 1
	if f == 3 and OS.get_environment("HORSE") != "":
		main.settings.horse_id = OS.get_environment("HORSE")
		main._build_car()
	if f < 5:
		return false
	if step >= plan.size():
		quit()
		return true
	var p = plan[step]
	var n: int = p[4]
	if f == 5:
		if p[1] is Vector2 and not main.world.is_run() and main.world.map_id != "sea" and main.world.map_id != "wetland":
			# plan spots are on the town grid: bend them like the world
			var d0: Vector2 = main.world.warp_dir(p[1], Vector2(sin(p[2]), cos(p[2])))
			p[1] = main.world.warp(p[1])
			p[2] = atan2(d0.x, d0.y)
		if p[1] is String and p[1].begins_with("race:"):
			var rg = main.race
			var tr = main.world.race_track
			var bits: PackedStringArray = p[1].split(":")
			rg.reset_race()
			main._count_t = 0.0
			main.hud.race_count = ""
			var base := 0.0
			match bits[1]:
				"loop": base = tr.loops[0].x
				"jump": base = tr.jumps[0][0]
				"tunnel": base = tr.tunnels[0][0] if not tr.tunnels.is_empty() else 500.0
				"spiral": base = tr.helix_range.x if tr.helix_range.x >= 0.0 else 600.0
				"drop": base = tr.helix_range.y + float(tr.cfg.helix.hold) if tr.helix_range.x >= 0.0 else 700.0
				"water": base = tr.tanks[0][0] if not tr.tanks.is_empty() else 800.0
				"boost": base = tr.boosts[1].s - 30.0
				"kart": base = 200.0
				"finish": base = tr.total * rg.laps - 40.0
				"preview": base = 120.0
			if bits.size() > 2:
				base += float(bits[2])
			if bits[1] != "count":
				rg.state = "race"
				if bits[1] != "go":
					for i in rg.racers.size():
						var r = rg.racers[i]
						r.s = base + [0.0, 9.0, 16.0, -8.0][i]
						r.u = [0.0, -3.6, 3.6, 3.2][i]
						r.ps = r.s
						r.pu = r.u
						r.v = 26.0
						r.lap = floori(r.s / tr.total)
			if bits[1] == "boost":
				rg.racers[0].u = rg.track.boosts[1].u
				rg.racers[0].pu = rg.racers[0].u
			if bits[1] == "kart":
				main.settings.zoom = 0.6
			if bits[1] == "finish":
				rg.racers[0].s += 20.0
			if bits[1] == "preview":
				main.settings.zoom = 1.3
			p[1] = null
		if p[1] is String and (p[1] == "gate" or p[1] == "ramp"):
			var w2 = main.world
			var at2: Vector2
			var dir2: Vector2
			if p[1] == "gate":
				var g: Dictionary = w2.gate_trails[0][0]
				dir2 = g.dir
				at2 = g.p - dir2 * 22.0
			else:
				var rp: Dictionary = w2.ramps[0]
				dir2 = Vector2(rp.dx, rp.dz)
				at2 = Vector2(rp.x, rp.z) - dir2 * 30.0
			p[1] = at2
			p[2] = atan2(dir2.x, dir2.y)
		if p[1] is String and (p[1] == "hill" or p[1] == "pothole"):
			var w = main.world
			var at: Vector2
			var dir: Vector2
			if p[1] == "hill":
				var hl: Dictionary = w.hills[0]
				var a: float = hl.a - 14.0
				var q := Vector2(hl.r - 2.5, a) if hl.v else Vector2(a, hl.r + 2.5)
				var dd := Vector2(0, 1) if hl.v else Vector2(1, 0)
				at = w.warp(q)
				dir = w.warp_dir(q, dd)
			else:
				var q2: Vector2 = w.unwarp(w.potholes[1])
				var dd2 := Vector2(1, 0)
				for r in World.ROADS:
					if absf(q2.x - r) < 5.0:
						dd2 = Vector2(0, 1)
				at = w.warp(q2 - dd2 * 10.0)
				dir = w.warp_dir(q2, dd2)
			p[1] = at
			p[2] = atan2(dir.x, dir.y)
		main.settings.rider_view = OS.get_environment("RIDER") == "1"
		if OS.get_environment("BOAT") != "" and main.settings.boat_id != OS.get_environment("BOAT"):
			main.settings.boat_id = OS.get_environment("BOAT")
			main._build_car()
		if main.force_map == "ghost" and main.settings.car_id != "batmobile":
			main.settings.car_id = "batmobile"
			main._build_car()
		main.fuel.level = 0.1 if p[0] == "lowfuel" else 1.0
		if main.park.riding and not p[0].begins_with("ride"):
			main.park.riding = false
			main.visual.visible = true
		main.settings.daytime = "night" if p[0] == "night" or OS.get_environment("NIGHT") == "1" else "day"
		main.settings.weather = p[0] if p[0] in ["rain", "snow"] else (OS.get_environment("WEATHER") if OS.get_environment("WEATHER") != "" else "sunny")
		main.sky.settings_changed()
		main.sky.night = 1.0 if main.settings.daytime == "night" else 0.0
		if p[0] in ["rain", "snow"]:
			main.sky.rain = 1.0 if p[0] == "rain" else 0.0
			main.sky.snow = 1.0 if p[0] == "snow" else 0.0
		if p[0] == "garage":
			main.settings.garage_owned = ["roof_star", "number", "spoiler", "flames", "gold_wheels", "neon"]
			main.settings.garage_on = main.settings.garage_owned.duplicate()
			main._build_car()
		if p[0] == "delivery":
			main.settings.delivery_mode = true
			main._apply_delivery()
		if p[1] is String and p[1] == "wpark":
			var wp: Dictionary = main.world.water_park
			p[1] = wp.road_point + Vector2(0, -6)
			p[2] = 0.0
			if p[0].begins_with("wride"):
				main.wpark.start_ride()
		if p[1] is String and p[1] == "park":
			var tp: Dictionary = main.world.theme_park
			p[1] = tp.road_point + Vector2(0, 8)
			p[2] = 0.0
			if p[0] == "ride" or p[0] == "ride2":
				main._start_ride()
		if p[1] is String and p[1] == "cottage":
			var cd: Dictionary = main.world.houses[0]
			p[1] = (cd.door as Vector2) + (cd.door - cd.p).normalized() * 9.0
			p[2] = atan2(-(cd.door - cd.p).x, -(cd.door - cd.p).y)
		if p[1] is String and p[1] == "pond":
			var pd: Dictionary = main.world.ponds[0]
			p[1] = (pd.c as Vector2) + Vector2(pd.r + 4.0, 0)
			p[2] = -PI * 0.5
		if p[0].begins_with("maths") and not main.maths.active:
			main.settings.maths_on = true
			main._apply_maths()
		if p[1] is String and (p[1] == "star" or p[1] == "fuel"):
			var at: Vector2
			var dir := Vector2(0, 1)
			if p[1] == "star":
				at = main.extras.stars[0].pos - Vector2(0, 6)
			else:
				var st: Dictionary = main.world.fuel_stations[0]
				dir = st.dir
				at = st.p - dir * 16.0
			p[1] = at
			p[2] = atan2(dir.x, dir.y)
		if p[0] == "maths_wrong":
			for b in main.maths.bubbles:
				if b.value != main.maths.answer:
					main.car.x = b.pos.x; main.car.z = b.pos.y
					main.maths.update(0.016, main.car)
					break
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
		if p[0] == "wet_jump":
			main._on_jump()
		if p[0] == "picker" or p[0] == "picker_boat" or p[0] == "picker_horse":
			main._open_picker()
			if p[0] == "picker_horse":
				main.picker._build.call_deferred("horse")
			if p[0] == "picker_boat":
				main.picker._build.call_deferred("boat")
		if p[0] == "picker_track" or p[0] == "picker_driver":
			if main.picker != null:
				main.picker.free()
				main.picker = null
			main._open_picker(p[0].substr(7))
		main.hud.visible = not p[0].begins_with("preview") and not p[0].begins_with("picker")
		if main.results_box != null and p[0] != "race_results":
			main._close_results()
		main._results_t = 0.0 if p[0] != "race_results" else main._results_t
		if main.picker != null and not p[0].begins_with("picker"):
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
		if p[0] == "settings_view":
			main._open_settings()
			main.panel._show_tab("Camera")
		if p[0] == "settings_home":
			main._open_settings()
		if p[0] == "zoom_screen":
			main._open_settings()
			main.panel._show_tab("Camera")
			main.panel.begin_zoom()
		main.settings.gamepad = p[0] == "gamepad"
		if p[0] == "pause":
			main._open_pause()
		if p[0].begins_with("net_"):
			main._open_net_ui()
			if p[0] == "net_code":
				main.net_ui.mode = "code"
				main.net_ui._entry = "1-37"
				main.net_ui._rebuild()
			elif p[0] == "net_host":
				main.net.host(main.world.title)
				main.net.code = "1-37"
				main.net_ui._rebuild()
			else:
				main.net.found["192.168.1.52"] = {"code": "1-52", "map": "Seaside", "players": 2, "seen": Time.get_ticks_msec() + 100000}
				main.net_ui._rebuild()
		if p[0] == "settings_sound":
			main._open_settings()
			main.panel._show_tab("Sound")
		if p[0] == "grownups":
			main._open_settings()
			main.panel._show_tab("Grown-ups")
		if p[0].begins_with("parental"):
			main.parental.path = "user://parental_shot.cfg"
			main.parental.set_pin("1234")
			main.parental.set_limit(30)
			if p[0] == "parental_pin":
				main._open_parental("panel")
			elif p[0] == "parental_panel":
				main.parental.used = 12 * 60.0
				main._open_parental("panel")
				main.parental_ui._show("panel")
			else:
				main.parental.used = 30 * 60.0
				main._open_parental("lock")
		if p[0] == "settings" or p[0] == "settings2":
			main._open_settings()
		if p[0] == "settings2":
			for sc in main.panel.find_children("*", "ScrollContainer", true, false):
				sc.scroll_vertical = 900
		main.hud.zone_time = 0.0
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
