class_name SeaWorld
extends RefCounted
## Builds the Open Sea map: open water to ride on with a jet ski or a speed
## boat, sandy islands with palm trees, rocks, big ships at anchor, ramps to
## jump off, booster pads, buoys to push around and trails of floating gates
## to ride through one after another.

var world: World
var rng: RandomNumberGenerator

func build(w: World) -> void:
	world = w
	rng = w.rng
	_ocean()
	_islands()
	_rocks_and_ships()
	_ramps_and_boosters()
	_gate_trails()
	_edge_buoys()
	world._build_pickup_spots()
	_buoys()
	# the spacing circles have done their job: drop them, then give every model its collider
	world.colliders = world.colliders.filter(func(c): return not c.kind in ["ship", "keep"])
	for r in world.recorded:
		world._place(r[0], r[1], r[2])
	world.start_pos = Vector2(0, -4)
	world.start_dir = Vector2(0, 1)

func _ocean() -> void:
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3200, 3200)
	sea.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sea.gdshader")
	sea.material_override = mat
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(sea)
	# far-off green islands on the horizon (scenery only)
	for i in 26:
		var a := i * TAU / 26.0 + world.range_f(-0.08, 0.08)
		var rr := World.HALF * 1.9 + world.range_f(0.0, 120.0)
		var hill := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r := world.range_f(40.0, 80.0)
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 16
		sm.rings = 8
		hill.mesh = sm
		hill.scale = Vector3(1.0, world.range_f(0.25, 0.5), 1.0)
		hill.position = Vector3(cos(a) * rr, -4.0, sin(a) * rr)
		hill.material_override = world._flat_mat(world.pick([Color("6f9a72"), Color("86a87e"), Color("74965a")]), 0.95)
		hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(hill)

## A free spot on the water: away from the start, islands and other things.
func _free_spot(clear: float, margin := 25.0) -> Variant:
	for t in 300:
		var p := Vector2(world.range_f(-World.HALF + margin, World.HALF - margin), world.range_f(-World.HALF + margin, World.HALF - margin))
		if p.length() < 30.0 + clear:
			continue
		if world._blocked_raw(p.x, p.y, clear):
			continue
		if _near_island(p, clear):
			continue
		return p
	return null

func _near_island(p: Vector2, clear: float) -> bool:
	for isl in world.islands:
		if p.distance_to(isl.c) < isl.r + clear:
			return true
	return false

func _islands() -> void:
	var sand := world._flat_mat(Color("ecd9a0"), 1.0)
	var foam := world._flat_mat(Color("e9f6fb"), 1.0)
	var grass := world._flat_mat(Color("8cbf6a"), 1.0)
	var tries := 0
	while world.islands.size() < 13 and tries < 600:
		tries += 1
		var r := world.range_f(9.0, 24.0)
		var c := Vector2(world.range_f(-240, 240), world.range_f(-240, 240))
		if c.length() < 45.0 + r or _near_island(c, r + 45.0) or world.edge_out(c, r + 12.0):
			continue
		world.islands.append({"c": c, "r": r})
		# a foam ring, the sandy beach and (on bigger ones) a grassy middle
		_disc(c, r + 2.2, 0.05, 0.03, foam)
		_disc(c, r, 0.9, 0.0, sand, r + 1.6)
		if r > 14.0:
			_disc(c, r * 0.6, 1.05, 0.0, grass, r * 0.6 + 1.0)
		world.circle(c.x, c.y, r + 0.6, "rock")
		# palms, rocks and a beach hut
		var n := int(r / 3.0) + 2
		for k in n:
			var a := rng.randf() * TAU
			var d := world.range_f(0.0, r * 0.75)
			var p := c + Vector2(cos(a), sin(a)) * d
			world.put(world.pick(["nature/tree_palmTall", "nature/tree_palmBend", "nature/tree_palmDetailedTall", "nature/tree_palmShort"]),
				p.x, p.y, world.range_f(0, TAU), 5.5 * world.range_f(0.85, 1.15), 0.9)
		for k in 3:
			var a := rng.randf() * TAU
			var p := c + Vector2(cos(a), sin(a)) * (r - 1.0)
			world.put(world.pick(["pirate/rocks-sand-a", "pirate/rocks-sand-b"]), p.x, p.y, world.range_f(0, TAU), 0.8, 0.5)
		if r > 13.0 and rng.randf() < 0.7:
			var a := rng.randf() * TAU
			var p := c + Vector2(cos(a), sin(a)) * (r + 3.0)
			world.put(world.pick(["watercraft/boat-house-a", "watercraft/boat-house-b", "watercraft/boat-house-c"]),
				p.x, p.y, atan2(-cos(a), -sin(a)), 3.0, 0.0)

## A flat round layer: a cylinder from y0 (bottom) to y1, wider at the bottom.
func _disc(c: Vector2, r: float, top: float, bottom: float, m: Material, r_bottom := -1.0) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r if r_bottom < 0.0 else r_bottom
	cm.height = maxf(top - bottom, 0.02) + 0.6
	cm.radial_segments = 40
	mi.mesh = cm
	mi.position = Vector3(c.x, top - cm.height * 0.5, c.y)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)

func _rocks_and_ships() -> void:
	for i in 22:
		var p = _free_spot(6.0)
		if p == null:
			continue
		var s := world.range_f(4.0, 6.5)
		world.put(world.pick(["nature/rock_largeA", "nature/rock_largeB", "nature/rock_tallA", "nature/stone_largeA"]), p.x, p.y, world.range_f(0, TAU), s, -0.4)
		world.circle(p.x, p.y, s * 0.4, "rock")
	var ships := [["watercraft/ship-large", 5.0], ["watercraft/ship-ocean-liner", 5.0], ["watercraft/ship-cargo-a", 4.5],
		["watercraft/ship-cargo-b", 4.5], ["watercraft/boat-sail-a", 3.0], ["watercraft/boat-sail-b", 3.0],
		["watercraft/boat-fishing-small", 3.0], ["watercraft/boat-tug-a", 3.0], ["watercraft/ship-small", 4.0],
		["pirate/ship-pirate-small", 1.6], ["watercraft/boat-row-large", 3.0]]
	for sh in ships:
		var p = _free_spot(22.0, 40.0)
		if p == null:
			continue
		world.put(sh[0], p.x, p.y, world.range_f(0, TAU), sh[1], -0.3)
		world.circle(p.x, p.y, 16.0, "ship")   # keeps other things away (dropped later)

func _ramps_and_boosters() -> void:
	for i in 16:
		var p = _free_spot(14.0)
		if p == null:
			continue
		var a := rng.randf() * TAU
		world.ramps.append({"x": p.x, "z": p.y, "dx": sin(a), "dz": cos(a)})
		world.circle(p.x, p.y, 8.0, "keep")
		# a buoy on each side so it's easy to spot
		var side := Vector2(cos(a), -sin(a)) * (World.ROAD_W * 0.5 + 1.2)
		for sd in [-1.0, 1.0]:
			var q: Vector2 = p + side * sd
			world.put("watercraft/buoy-flag", q.x, q.y, world.range_f(0, TAU), 2.0, -0.2)
	for i in 14:
		var p = _free_spot(8.0)
		if p == null:
			continue
		var a := rng.randf() * TAU
		world.boosters.append({"x": p.x, "z": p.y, "dx": sin(a), "dz": cos(a)})
		world.circle(p.x, p.y, 5.0, "keep")

## Trails of 5 gates along a gentle curve: ride through them one by one.
func _gate_trails() -> void:
	var tries := 0
	while world.gate_trails.size() < 7 and tries < 400:
		tries += 1
		var p = _free_spot(12.0, 50.0)
		if p == null:
			continue
		var h := rng.randf() * TAU
		var bend := world.range_f(-0.35, 0.35)
		var gates := []
		var ok := true
		var q: Vector2 = p
		for k in 5:
			var dir := Vector2(sin(h), cos(h))
			if absf(q.x) > World.HALF - 20.0 or absf(q.y) > World.HALF - 20.0 or world._blocked_raw(q.x, q.y, 7.0) or _near_island(q, 8.0):
				ok = false
				break
			gates.append({"p": q, "dir": dir})
			q += dir * 22.0
			h += bend
		if not ok:
			continue
		world.gate_trails.append(gates)
		for g in gates:
			world.circle(g.p.x, g.p.y, 7.0, "keep")

## A ring of buoys marks the edge of the sea you can ride on.
func _edge_buoys() -> void:
	var poly := world.outline_polygon(360)
	var last := Vector2(INF, INF)
	for pt in poly:
		if pt.distance_to(last) < 20.0:
			continue
		last = pt
		world.put("watercraft/buoy-flag", pt.x, pt.y, 0.0, 2.2, -0.2)

## Loose buoys bobbing about that you can push.
func _buoys() -> void:
	for i in 40:
		var p = _free_spot(3.0)
		if p == null:
			continue
		world._try_push("watercraft/buoy", p.x, p.y)
