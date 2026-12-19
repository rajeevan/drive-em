class_name World
extends Node2D
## The open world in 2D: a toy town in the middle and four themed lands around
## it (Candy Land, Safari Park, Happy Farm, Sunny Beach) on a grid of roads.
## The layout comes from the same generator as the 3D version (baked into
## assets/baked/layout.json). Static models are merged into a few big meshes
## per map chunk and drawn with the stack shader so they look 3D.
##
## 2D world coordinates are the 3D (x, z) ground coordinates.

const HALF := 300.0
const ROAD_W := 10.0
const CELL := 16.0
const CHUNK := 80.0
const ROADS := [-240.0, -160.0, -80.0, 0.0, 80.0, 160.0, 240.0]
const RAMP_LEN := 9.0
const RAMP_H := 1.3

# draw order (z_index), low to high
const Z_GROUND := -30
const Z_WATER := -28
const Z_ROAD := -26
const Z_DECAL := -24
const Z_SHADOW := -20
const Z_DYN_SHADOW := -19
const Z_LOW := 0
const Z_DYN := 5
const Z_MID := 10
const Z_HIGH := 15
const Z_FLOAT := 20
const Z_FX := 25

const ROAD_BAND := 10
const DECAL_BAND := 11

## Loose things the car pushes around: key -> [radius factor, weight]
const PUSH_KINDS := {
	"car/cone": 1.0, "city-roads/construction-cone": 1.0, "city-roads/construction-barrier": 1.6,
	"furniture/trashcan": 1.2, "furniture/bench": 1.8, "furniture/loungeChair": 1.5,
	"furniture/cardboardBoxClosed": 1.0, "furniture/pottedPlant": 1.0, "pirate/crate": 1.3,
	"pirate/barrel": 1.3, "graveyard/bench": 1.8, "holiday/bench": 1.8, "platformer/crate": 1.3,
	"mini-market/shopping-cart": 1.2, "graveyard/hay-bale": 2.0, "graveyard/hay-bale-bundled": 2.0,
	"city-commercial/detail-parasol-a": 1.2, "city-commercial/detail-parasol-b": 1.2,
}

var rng := RandomNumberGenerator.new()
var colliders: Array = []
var grid := {}
var bumps: Array = []        # small stones you can drive over: {p: Vector2, r}
var bump_grid := {}
var ramps: Array = []
var boosters: Array = []
var puddles: Array = []
var animal_paths: Array = []
var heart_spots: Array = []
var balloon_spots: Array = []
var wanderers: Array = []
var car_wash := {}
var water_areas: Array = []  # Rect2 or {c, r}
var pushables: Array = []    # {key, pos, rot, s}
var static_quads := 0

var _chunks := {}            # Vector2i -> {band -> {page -> MeshQuads}}
## All shadows draw into this group, so where two overlap it doesn't get darker.
static var shadows: CanvasGroup
var _material: ShaderMaterial

## Which map: "town" (open world), "safari" or "jungle" (tracks with branches).
var map_id := "town"
var title := "Toy Town"
## Run maps: the drivable paths (polylines), how wide they are, and fun things on them.
var paths: Array = []        # PackedVector2Array each
var track_w := 12.0
var splash_puddles: Array = []   # {p, r, mud}
var leaf_piles: Array = []       # {p, r}
var finish := {}                 # {p: Vector2, dir: Vector2}
var run_loop := PackedVector2Array()
var run_branches: Array = []     # {pts, from, to, kind}
var run_zone := GameData.Zone.SAFARI
var _segs: Array = []            # [a, b]
var _seg_grid := {}

const MAPS := ["town", "safari", "jungle"]
const MAP_TITLES := {"town": "Toy Town", "safari": "Safari Run", "jungle": "Jungle Run"}

func generate(seed_value := 7, which := "town") -> void:
	rng.seed = seed_value
	map_id = which if MAPS.has(which) else "town"
	title = MAP_TITLES[map_id]
	Baked.ensure_loaded()
	_material = Baked.material()
	shadows = CanvasGroup.new()
	shadows.z_index = Z_SHADOW
	shadows.self_modulate = Color(1, 1, 1, 0.3)
	add_child(shadows)
	if map_id != "town":
		RunTrack.new().build(self, map_id)
		_flush()
		return
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Baked.DIR + "layout.json"))
	_build_ground()
	_load_features(layout)
	_build_water()
	for p in layout.placements:
		_place(p[0], float(p[1]), float(p[2]), float(p[3]), float(p[4]), float(p[5]))
	for s in layout.solid:
		var c := Collider.box(s[2], s[3], s[4], s[5], s[0]) if float(s[1]) <= 0.0 else Collider.circle((s[2] + s[4]) * 0.5, (s[3] + s[5]) * 0.5, s[1], s[0])
		colliders.append(c)
	for c in colliders:
		_add_to_grid(c)
	_build_outside()
	_place_pushables()
	_flush()

# ------------------------------------------------------------------ helpers

func range_f(a: float, b: float) -> float:
	return rng.randf_range(a, b)

func pick(arr: Array):
	return arr[rng.randi() % arr.size()]

static func xf_for(x: float, z: float, rot: float) -> Transform2D:
	return Transform2D(-rot, Vector2(x, z))

func circle(x: float, z: float, r: float, tag := "") -> Collider:
	var c := Collider.circle(x, z, r, tag)
	colliders.append(c)
	return c

func box(x0: float, z0: float, x1: float, z1: float, tag := "") -> Collider:
	var c := Collider.box(x0, z0, x1, z1, tag)
	colliders.append(c)
	return c

func on_road(x: float, z: float, margin := 0.0) -> bool:
	var h := ROAD_W * 0.5 + margin
	var lo: float = ROADS[0] - h
	var hi: float = ROADS[-1] + h
	for r in ROADS:
		if absf(x - r) < h and z > lo and z < hi:
			return true
		if absf(z - r) < h and x > lo and x < hi:
			return true
	return false

## Adds a model's quads to its map chunk.
func add_model(key: String, x: float, z: float, rot: float, s: float, y := 0.0, shadow := true, flat_band := -1) -> void:
	var m := Baked.info(key)
	if m.is_empty():
		return
	var ck := Vector2i(floori((x + HALF + 40.0) / CHUNK), floori((z + HALF + 40.0) / CHUNK))
	if not _chunks.has(ck):
		_chunks[ck] = {}
	Baked.add(_chunks[ck], key, xf_for(x, z, rot), s / float(m.scale), y, shadow, flat_band)

func _category(path: String, s: float) -> String:
	if path.begins_with("city-roads/road"):
		return "road"
	if PUSH_KINDS.has(path):
		return "push"
	for f in ["nature/flower", "platformer/flowers", "nature/mushroom"]:
		if path.begins_with(f):
			return "decal"
	if path.begins_with("nature/plant") or path.contains("rock_small") or path.contains("stone_small"):
		return "bump"
	if path.begins_with("nature/tree") or path.contains("/tree") or path.begins_with("pirate/palm"):
		return "tree"
	if path.begins_with("city-roads/light"):
		return "pole"
	if path.begins_with("pirate/ship"):
		return "boat"
	var m := Baked.info(path)
	if not m.is_empty() and m.kind == "box":
		return "house"
	var fp := Baked.footprint(path, s)
	if maxf(fp.size.x, fp.size.y) < 2.6 and Baked.height(path, s) < 1.1:
		return "bump"
	return "solid"

func _place(path: String, x: float, z: float, rot: float, s: float, y: float) -> void:
	var cat := _category(path, s)
	match cat:
		"road":
			add_model(path, x, z, rot, s, 0.0, false, ROAD_BAND)
			return
		"push":
			pushables.append({"key": path, "pos": Vector2(x, z), "rot": rot, "s": s})
			return
		"decal":
			add_model(path, x, z, rot, s, 0.0, false, DECAL_BAND)
			return
	add_model(path, x, z, rot, s, y, cat != "boat")
	var fp := Baked.footprint(path, s)
	var xf := xf_for(x, z, rot)
	match cat:
		"bump":
			var b := {"p": Vector2(x, z), "r": clampf(maxf(fp.size.x, fp.size.y) * 0.4, 0.5, 1.4)}
			bumps.append(b)
			var k := Vector2i(floori(x / CELL), floori(z / CELL))
			if not bump_grid.has(k):
				bump_grid[k] = []
			bump_grid[k].append(b)
		"tree":
			circle(x, z, clampf(minf(fp.size.x, fp.size.y) * 0.09, 0.45, 0.85), "tree")
		"pole":
			circle(x, z, 0.35, "pole")
		"house":
			var pts := [xf * fp.position, xf * Vector2(fp.end.x, fp.position.y), xf * fp.end, xf * Vector2(fp.position.x, fp.end.y)]
			var lo: Vector2 = pts[0]
			var hi: Vector2 = pts[0]
			for p in pts:
				lo = lo.min(p)
				hi = hi.max(p)
			box(lo.x + 0.35, lo.y + 0.35, hi.x - 0.35, hi.y - 0.35, "house")
		"solid":
			var c := xf * fp.get_center()
			var tag := "candy" if path.begins_with("food") or path.begins_with("holiday/candy") else ("rock" if path.contains("rock") or path.contains("stone") else "house")
			circle(c.x, c.y, minf(fp.size.x, fp.size.y) * 0.42, tag)

func _flush() -> void:
	for ck in _chunks:
		var bands: Dictionary = _chunks[ck]
		for band in bands:
			for page in bands[band]:
				var q: MeshQuads = bands[band][page]
				if q.count() == 0:
					continue
				static_quads += q.count()
				var mi := MeshInstance2D.new()
				mi.mesh = q.build()
				mi.texture = Baked.pages[page]
				mi.material = _material
				mi.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				if band == Baked.Band.SHADOW:
					shadows.add_child(mi)
				else:
					mi.z_index = _band_z(band)
					add_child(mi)
				# things lean when drawn, so let them draw a little beyond their own outline
				var aabb := Rect2(Vector2(ck) * CHUNK - Vector2(HALF + 40.0, HALF + 40.0), Vector2(CHUNK, CHUNK)).grow(30.0)
				RenderingServer.canvas_item_set_custom_rect(mi.get_canvas_item(), true, aabb)
	_chunks.clear()

static func _band_z(band: int) -> int:
	match band:
		Baked.Band.SHADOW: return Z_SHADOW
		Baked.Band.LOW: return Z_LOW
		Baked.Band.MID: return Z_MID
		Baked.Band.HIGH: return Z_HIGH
		ROAD_BAND: return Z_ROAD
		DECAL_BAND: return Z_DECAL
	return Z_LOW

# ------------------------------------------------------------------ ground, water, edge

func _build_ground() -> void:
	var g := Polygon2D.new()
	var e := HALF + 500.0
	g.polygon = PackedVector2Array([Vector2(-e, -e), Vector2(e, -e), Vector2(e, e), Vector2(-e, e)])
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ground.gdshader")
	g.material = mat
	g.z_index = Z_GROUND
	add_child(g)

func _load_features(layout: Dictionary) -> void:
	ramps = layout.ramps
	boosters = layout.boosters
	puddles = layout.puddles
	car_wash = layout.car_wash
	for p in layout.animal_paths:
		animal_paths.append({"a": Vector2(p.a[0], p.a[1]), "b": Vector2(p.b[0], p.b[1]), "kind": p.kind})
	for p in layout.hearts:
		heart_spots.append(Vector2(p[0], p[1]))
	for p in layout.balloons:
		balloon_spots.append(Vector2(p[0], p[1]))
	for w in layout.wanderers:
		wanderers.append({"model": w.model, "home": Rect2(w.home[0], w.home[1], w.home[2], w.home[3]), "scale": w.scale})
	for w in layout.water:
		if w.has("rect"):
			water_areas.append(Rect2(w.rect[0], w.rect[1], w.rect[2], w.rect[3]))
		else:
			water_areas.append({"c": Vector2(w.c[0], w.c[1]), "r": float(w.r)})

func _build_water() -> void:
	var wmat := ShaderMaterial.new()
	wmat.shader = load("res://shaders/water.gdshader")
	for w in water_areas:
		var rim := Polygon2D.new()
		var water := Polygon2D.new()
		if w is Rect2:
			var r: Rect2 = w
			rim.polygon = _rect_poly(r.grow(1.8))
			water.polygon = _rect_poly(r)
		else:
			rim.polygon = _circle_poly(w.c, w.r + 1.8, 40)
			water.polygon = _circle_poly(w.c, w.r, 40)
		rim.color = Color("f4e1a1")
		rim.z_index = Z_WATER - 1
		water.material = wmat
		water.z_index = Z_WATER
		add_child(rim)
		add_child(water)

static func _rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])

static func _circle_poly(c: Vector2, r: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts

## A striped fence round the edge, and woods outside it.
func _build_outside() -> void:
	var img := Image.create(8, 2, false, Image.FORMAT_RGBA8)
	for x in 8:
		for y in 2:
			img.set_pixel(x, y, Color("e63946") if (x / 2) % 2 == 0 else Color.WHITE)
	var tex := ImageTexture.create_from_image(img)
	var q := MeshQuads.new()
	var e := HALF
	var t := -e
	while t < e:
		var t1 := t + 8.0
		# walls face inwards; a rail on top so the near side still shows
		q.add_wall(Vector2(t1, -e), Vector2(t, -e), 0.0, 1.1, Vector2(0, 1), Rect2(0, 0, 1, 1))
		q.add_wall(Vector2(t, e), Vector2(t1, e), 0.0, 1.1, Vector2(0, -1), Rect2(0, 0, 1, 1))
		q.add_wall(Vector2(-e, t), Vector2(-e, t1), 0.0, 1.1, Vector2(1, 0), Rect2(0, 0, 1, 1))
		q.add_wall(Vector2(e, t1), Vector2(e, t), 0.0, 1.1, Vector2(-1, 0), Rect2(0, 0, 1, 1))
		for r in [Rect2(t, -e - 0.3, 8.0, 0.6), Rect2(t, e - 0.3, 8.0, 0.6), Rect2(-e - 0.3, t, 0.6, 8.0), Rect2(e - 0.3, t, 0.6, 8.0)]:
			q.add_flat(Transform2D.IDENTITY, r, 1.0, Rect2(0, 0, 1, 0.5), 1.1, 1.0)
		t = t1
	var mi := MeshInstance2D.new()
	mi.mesh = q.build()
	mi.texture = tex
	mi.material = _material
	mi.z_index = Z_LOW
	add_child(mi)
	# woods beyond the fence (no collision: you can't get there)
	var trees := ["nature/tree_oak", "nature/tree_default", "nature/tree_pineRoundA", "nature/tree_cone", "nature/tree_fat"]
	for i in 140:
		var side := rng.randi() % 4
		var along := range_f(-e - 20.0, e + 20.0)
		var out := range_f(5.0, 26.0)
		var p: Vector2
		match side:
			0: p = Vector2(along, -e - out)
			1: p = Vector2(along, e + out)
			2: p = Vector2(-e - out, along)
			_: p = Vector2(e + out, along)
		add_model(pick(trees), p.x, p.y, range_f(0, TAU), 5.5 * range_f(0.9, 1.3))

# ------------------------------------------------------------------ loose things

func _place_pushables() -> void:
	var town := ["furniture/trashcan", "furniture/bench", "holiday/bench", "furniture/pottedPlant", "furniture/cardboardBoxClosed",
		"mini-market/shopping-cart", "car/cone"]
	# along the town pavements
	for r in [-80.0, 0.0, 80.0]:
		var t := -74.0
		while t < 74.0:
			if absf(t) > 9.0 and absf(absf(t) - 80.0) > 9.0 and rng.randf() < 0.45:
				var off: float = (ROAD_W * 0.5 + 1.6) * (1.0 if rng.randf() < 0.5 else -1.0)
				if rng.randf() < 0.5:
					_try_push(pick(town), t + range_f(-2, 2), r + off)
				else:
					_try_push(pick(town), r + off, t + range_f(-2, 2))
			t += 9.0
	# little road works with cones and barriers
	for i in 10:
		var r: float = pick(ROADS)
		var t := range_f(ROADS[0] + 15.0, ROADS[-1] - 15.0)
		var along_x := rng.randf() < 0.5
		var side: float = (ROAD_W * 0.5 - 1.6) * (1.0 if rng.randf() < 0.5 else -1.0)
		for k in 4:
			var key := "city-roads/construction-barrier" if k == 1 else "city-roads/construction-cone"
			var a := t + k * 2.6
			if along_x:
				_try_push(key, a, r + side, 0.0)
			else:
				_try_push(key, r + side, a, PI * 0.5)
	# crates and barrels on the farm and in the safari park, chairs on the beach
	for i in 220:
		var p := Vector2(range_f(-HALF + 10, HALF - 10), range_f(-HALF + 10, HALF - 10))
		match GameData.zone_at(p.x, p.y):
			GameData.Zone.FARM:
				if i % 3 == 0: _try_push(pick(["pirate/crate", "pirate/barrel", "platformer/crate"]), p.x, p.y)
			GameData.Zone.SAFARI:
				if i % 4 == 0: _try_push(pick(["pirate/crate", "pirate/barrel"]), p.x, p.y)
			GameData.Zone.BEACH:
				if i % 3 == 0: _try_push("furniture/loungeChair", p.x, p.y)
			GameData.Zone.CANDY:
				if i % 5 == 0: _try_push("furniture/cardboardBoxClosed", p.x, p.y)

func _try_push(key: String, x: float, z: float, rot := -999.0) -> void:
	if not Baked.has(key):
		return
	if blocked(x, z, 1.6):
		return
	for p in pushables:
		if (p.pos as Vector2).distance_to(Vector2(x, z)) < 2.5:
			return
	if key != "city-roads/construction-cone" and key != "city-roads/construction-barrier" and on_road(x, z, -1.0):
		return
	pushables.append({"key": key, "pos": Vector2(x, z), "rot": range_f(0, TAU) if rot < -100.0 else rot,
		"s": float(Baked.info(key).scale)})

## Radius of a loose thing for bumping.
static func push_radius(key: String, s: float) -> float:
	var fp := Baked.footprint(key, s)
	return clampf((fp.size.x + fp.size.y) * 0.25, 0.4, 2.0)

func zone_at(x: float, z: float) -> int:
	return GameData.zone_at(x, z) if map_id == "town" else run_zone

func is_run() -> bool:
	return map_id != "town"

## Run maps: remembers a path for the "stay on the track" walls and the map.
func add_path(pts: PackedVector2Array) -> void:
	paths.append(pts)
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var idx := _segs.size()
		_segs.append([a, b])
		var lo := a.min(b) - Vector2.ONE * (track_w + 4.0)
		var hi := a.max(b) + Vector2.ONE * (track_w + 4.0)
		for gx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
			for gz in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
				var k := Vector2i(gx, gz)
				if not _seg_grid.has(k):
					_seg_grid[k] = []
				_seg_grid[k].append(idx)

## Nearest point on any path, and how far away it is.
func nearest_on_track(p: Vector2) -> Array:
	var best_d := INF
	var best := p
	var cand: Array = _seg_grid.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), _EMPTY)
	if cand.is_empty():
		cand = range(_segs.size())
	for i in cand:
		var a: Vector2 = _segs[i][0]
		var b: Vector2 = _segs[i][1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_squared_to(q)
		if d < best_d:
			best_d = d
			best = q
	return [best, sqrt(best_d)]

func distance_to_track(p: Vector2) -> float:
	return nearest_on_track(p)[1]

## Run maps: a soft wall at the edge of the track (the verge is still drivable).
func track_push(x: float, z: float, r: float) -> Vector2:
	if paths.is_empty():
		return Vector2.ZERO
	var p := Vector2(x, z)
	var nd: Array = nearest_on_track(p)
	var allowed := track_w * 0.5 + RunTrack.OFF_ROAD - r
	var d: float = nd[1]
	if d <= allowed:
		return Vector2.ZERO
	return ((nd[0] as Vector2) - p) / maxf(d, 0.001) * (d - allowed)

func add_bump(p: Vector2, r: float) -> void:
	var b := {"p": p, "r": r}
	bumps.append(b)
	var k := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	if not bump_grid.has(k):
		bump_grid[k] = []
	bump_grid[k].append(b)

# ------------------------------------------------------------------ stars

func _near_any(p: Vector2, arr: Array, d: float) -> bool:
	for q in arr:
		if p.distance_to(q) < d:
			return true
	return false

## A random free spot for a star: mostly on roads, sometimes off-road.
func random_star_spot(avoid: Array) -> Vector2:
	if is_run():
		for _i in 400:
			var path: PackedVector2Array = pick(paths)
			var p: Vector2 = path[rng.randi() % path.size()] + Vector2(range_f(-3, 3), range_f(-3, 3))
			if not _near_any(p, avoid, 25.0) and not blocked(p.x, p.y, 2.0):
				return p
		return paths[0][0]
	for _i in 400:
		var p: Vector2
		if rng.randf() < 0.7:
			var r: float = pick(ROADS)
			var t := range_f(ROADS[0], ROADS[-1])
			p = Vector2(r, t) if rng.randf() < 0.5 else Vector2(t, r)
		else:
			p = Vector2(range_f(-HALF + 10, HALF - 10), range_f(-HALF + 10, HALF - 10))
		if absf(p.x) < 15.0 and absf(p.y) < 15.0:
			continue
		if blocked(p.x, p.y, 3.0) or _near_any(p, avoid, 30.0):
			continue
		return p
	return Vector2(ROADS[1], range_f(-200, 200))

func ramp_height(along: float) -> float:
	var t := 1.0 - absf(along) / (RAMP_LEN * 0.5)
	return clampf(t, 0.0, 1.0) * RAMP_H

# ------------------------------------------------------------------ collision grid

func _key(gx: int, gz: int) -> int:
	return (gx + 1000) * 4096 + (gz + 1000)

func _add_to_grid(c: Collider) -> void:
	var gx0 := floori(c.x0 / CELL) - 1
	var gx1 := floori(c.x1 / CELL) + 1
	var gz0 := floori(c.z0 / CELL) - 1
	var gz1 := floori(c.z1 / CELL) + 1
	for gx in range(gx0, gx1 + 1):
		for gz in range(gz0, gz1 + 1):
			var k := _key(gx, gz)
			if not grid.has(k):
				grid[k] = []
			grid[k].append(c)

const _EMPTY: Array = []

func nearby(x: float, z: float) -> Array:
	return grid.get(_key(floori(x / CELL), floori(z / CELL)), _EMPTY)

func blocked(x: float, z: float, r: float) -> bool:
	for c in nearby(x, z):
		if c.penetration(x, z, r) != Vector2.ZERO:
			return true
	return false

## A small stone under (x, z), or an empty Dictionary.
func bump_at(x: float, z: float, r: float) -> Dictionary:
	var k := Vector2i(floori(x / CELL), floori(z / CELL))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for b in bump_grid.get(k + Vector2i(dx, dz), _EMPTY):
				if (b.p as Vector2).distance_to(Vector2(x, z)) < b.r + r:
					return b
	return {}
