class_name World
extends Node3D
## The open world: a toy town in the middle and four themed lands around it
## (Candy Land, Safari Park, Happy Farm, Sunny Beach) on a grid of roads,
## ringed by trees, ponds and hills. Static models are batched into
## MultiMeshes per map chunk so the tablet only draws what is near.

const HALF := 300.0
const ROAD_W := 10.0
const CELL := 16.0
const CHUNK := 80.0
## Things further than this from the camera are not drawn (fog hides the edge).
const VIEW_RANGE := 210.0
const ROADS := [-240.0, -160.0, -80.0, 0.0, 80.0, 160.0, 240.0]
const RAMP_LEN := 9.0
const RAMP_H := 1.3
const K := "res://assets/kenney/"
## Kenney buildings have their front door on +Z.
const FRONT := 1.0
## How far flat-bottomed models are lifted off the ground to stop z-fighting.
const GROUND_LIFT := 0.04
## Flat or tiny things that don't need to cast shadows.
const NO_SHADOW := ["city-roads/road", "nature/flower", "platformer/flowers", "nature/mushroom", "nature/plant", "nature/rock_small"]

var rng := RandomNumberGenerator.new()
var colliders: Array = []
var grid := {}
var ramps: Array = []        # {x, z, dx, dz}
var boosters: Array = []     # {x, z, dx, dz}
var puddles: Array = []      # {x, z, colour}
var animal_paths: Array = [] # {a: Vector2, b: Vector2, kind}
var heart_spots: Array = []
var balloon_spots: Array = []
var wanderers: Array = []    # {model, home: Rect2, scale}
var car_wash := {}
var lamps: Array = []         # Vector3: where street lamps glow at night
var houses: Array = []        # {p: Vector2, door: Vector2}: delivery addresses
var theme_park := {}         # {rect, center, front, entrance, road_point, road_dir}
var depot := {}              # {p, dir}: where delivery jobs start (town only)
var fuel_stations: Array = []  # {p: Vector2, dir: Vector2 (along the road)}
var water_areas: Array = []  # Rect2 or {c, r}

var _batches := {}           # "path|chunk" -> {path, xforms: []}
## Every static model placed, as [path, Transform3D, flat] (used by the 2D baker).
var recorded: Array = []
var bumps: Array = []        # small stones you can drive over: {p: Vector2, r}
var bump_grid := {}
var pushables: Array = []    # {key, pos, rot, s}
## Loose things the car pushes around: key -> weight
const PUSH_KINDS := {
	"car/cone": 1.0, "city-roads/construction-cone": 1.0, "city-roads/construction-barrier": 1.6,
	"furniture/trashcan": 1.2, "furniture/bench": 1.8, "furniture/loungeChair": 1.5,
	"furniture/cardboardBoxClosed": 1.0, "furniture/pottedPlant": 1.0, "pirate/crate": 1.3,
	"pirate/barrel": 1.3, "graveyard/bench": 1.8, "holiday/bench": 1.8, "platformer/crate": 1.3,
	"mini-market/shopping-cart": 1.2, "graveyard/hay-bale": 2.0, "graveyard/hay-bale-bundled": 2.0,
	"city-commercial/detail-parasol-a": 1.2, "city-commercial/detail-parasol-b": 1.2,
}
## Size of loose things added around the map.
const PUSH_SCALE := {
	"car/cone": 1.75, "city-roads/construction-cone": 8.0, "city-roads/construction-barrier": 8.5,
	"furniture/trashcan": 4.0, "furniture/bench": 5.5, "furniture/loungeChair": 4.3,
	"furniture/cardboardBoxClosed": 4.6, "furniture/pottedPlant": 3.9, "pirate/crate": 1.1,
	"pirate/barrel": 0.9, "graveyard/bench": 2.9, "holiday/bench": 2.2, "platformer/crate": 2.2,
	"mini-market/shopping-cart": 2.8, "graveyard/hay-bale": 5.0, "graveyard/hay-bale-bundled": 5.0,
	"city-commercial/detail-parasol-a": 12.0, "city-commercial/detail-parasol-b": 12.0,
}
## How far scenery is drawn, by quality.
func view_range() -> float:
	return [130.0, 180.0, 240.0][clampi(quality, 0, 2)]

## Which map: "town" (open world), "safari" or "jungle" (tracks with branches).
var map_id := "town"
var title := "Toy Town"
var paths: Array = []        # PackedVector2Array each
var track_w := 12.0
var splash_puddles: Array = []   # {p, r, mud, dir}
var leaf_piles: Array = []       # {p, r}
var finish := {}                 # {p: Vector2, dir: Vector2}
var run_loop := PackedVector2Array()
var run_branches: Array = []     # {pts, from, to, kind}
var run_zone := GameData.Zone.SAFARI
var _segs: Array = []
var _seg_grid := {}
var _aabb_cache := {}
## Graphics quality 0 low, 1 medium, 2 high: how much small scenery there is
## and how far you can see (set before generate()).
var quality := 1
const MAPS := ["town", "seaside", "dunes", "safari", "jungle"]
const MAP_TITLES := {"town": "Toy Town", "seaside": "Seaside", "dunes": "Sand Dunes", "safari": "Safari Run", "jungle": "Jungle Run"}
var _parts_cache := {}
var _scene_cache := {}

func generate(seed_value := 7, which := "town") -> void:
	rng.seed = seed_value
	map_id = which if MAPS.has(which) else "town"
	title = MAP_TITLES[map_id]
	if is_run():
		RunTrack.new().build(self, map_id)
		_finish()
		return
	_build_ground()
	_build_roads()
	if map_id == "seaside":
		_build_sea()
	_build_blocks()
	match map_id:
		"seaside": _seaside_outer()
		"dunes": _dunes_outer()
		_: _build_outer_ring()
	_build_road_features()
	_build_pickup_spots()
	# the hand-made colliders were rough circles: keep only water and the car wash,
	# and give every model a snug one from its real shape instead
	var keep := []
	# clear models out from under the fuel station canopies
	if not fuel_stations.is_empty():
		recorded = recorded.filter(func(r):
			var t: Transform3D = r[1]
			return str(r[0]).contains("road") or not under_fuel_canopy(Vector2(t.origin.x, t.origin.z), 2.5))
	for c in colliders:
		if c.kind in ["water", "wash"]:
			keep.append(c)
	colliders = keep
	for r in recorded:
		_place(r[0], r[1], r[2])
	_scatter_details()
	_place_pushables()
	_finish()

func _finish() -> void:
	for c in colliders:
		_add_to_grid(c)
	_flush_batches()

# ------------------------------------------------------------------ helpers

func range_f(a: float, b: float) -> float:
	return rng.randf_range(a, b)

func pick(arr: Array):
	return arr[rng.randi() % arr.size()]

func scene(path: String) -> PackedScene:
	if not _scene_cache.has(path):
		_scene_cache[path] = load(K + path + ".glb")
	return _scene_cache[path]

## Mesh parts of a model with their transforms relative to the model root.
func parts(path: String) -> Array:
	if _parts_cache.has(path):
		return _parts_cache[path]
	var root: Node3D = scene(path).instantiate()
	var out := []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var p: Node = mi
		while p != root:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		out.append([_recolour((mi as MeshInstance3D).mesh), t])
	root.free()
	_parts_cache[path] = out
	return out

## The Kenney nature kit comes out very cyan here: give leaves, grass and bark warmer colours.
const RECOLOUR := {"leafsGreen": Color("6aa85a"), "grass": Color("7fb36a"), "woodBark": Color("8a6448"),
	"dirt": Color("b89a7c"), "colorRed": Color("d9535c"), "leafsDark": Color("4a8a52")}
static var _mat_cache := {}

## Every model gets a matte finish (no shine), and some colours are softened.
static func _recolour(mesh: Mesh) -> Mesh:
	var copy: Mesh = mesh.duplicate()
	for s in copy.get_surface_count():
		var m := copy.surface_get_material(s) as StandardMaterial3D
		if m == null:
			continue
		if not _mat_cache.has(m):
			var nm: StandardMaterial3D = m.duplicate()
			if RECOLOUR.has(m.resource_name):
				nm.albedo_color = RECOLOUR[m.resource_name]
			nm.roughness = 1.0
			nm.metallic = 0.0
			nm.metallic_specular = 0.2
			_mat_cache[m] = nm
		copy.surface_set_material(s, _mat_cache[m])
	return copy

## Places a static model (batched). Returns its transform.
func put(path: String, x: float, z: float, rot := 0.0, s := 1.0, y := 0.0, flat := false) -> Transform3D:
	var t := Transform3D(Basis(Vector3.UP, rot) * Basis.from_scale(Vector3(s, 1.0 if flat else s, s)), Vector3(x, y, z))
	recorded.append([path, t, flat])
	return t

func _batch(path: String, t: Transform3D) -> void:
	var key := "%s|%d|%d" % [path, floori((t.origin.x + HALF + 40.0) / CHUNK), floori((t.origin.z + HALF + 40.0) / CHUNK)]
	if not _batches.has(key):
		_batches[key] = {"path": path, "xforms": []}
	_batches[key].xforms.append(t)

func _flush_batches() -> void:
	for key in _batches:
		var b: Dictionary = _batches[key]
		# put each chunk's node at the chunk's middle, so far chunks can be skipped by distance
		var centre := Vector3.ZERO
		for t in b.xforms:
			centre += t.origin
		centre /= b.xforms.size()
		centre.y = 0.0
		for part in parts(b.path):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]
			mm.instance_count = b.xforms.size()
			for i in b.xforms.size():
				var t: Transform3D = b.xforms[i] * part[1]
				t.origin -= centre
				mm.set_instance_transform(i, t)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = centre
			mmi.visibility_range_end = view_range()
			mmi.visibility_range_end_margin = 20.0
			for flat in NO_SHADOW:
				if b.path.begins_with(flat):
					mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
	_batches.clear()

func add_collider(c: Collider) -> Collider:
	colliders.append(c)
	return c

func circle(x: float, z: float, r: float, tag := "") -> Collider:
	return add_collider(Collider.circle(x, z, r, tag))

func box(x0: float, z0: float, x1: float, z1: float, tag := "") -> Collider:
	return add_collider(Collider.box(x0, z0, x1, z1, tag))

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

func _blocked_raw(x: float, z: float, r: float) -> bool:
	for c in colliders:
		if c.penetration(x, z, r) != Vector2.ZERO:
			return true
	return false

# ------------------------------------------------------------------ ground

func _build_ground() -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(HALF * 2.0 + 260.0, HALF * 2.0 + 260.0)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	g.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ground.gdshader")
	mat.set_shader_parameter("map_mode", {"seaside": 1, "dunes": 2}.get(map_id, 0))
	g.material_override = mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)

	# rolling hills beyond the fence (visual only; the edge itself is a soft wall)
	var hill_cols := [Color("6f9a72"), Color("5e8a7a"), Color("86a87e"), Color("74965a")]
	if map_id == "dunes":
		hill_cols = [Color("d9bd86"), Color("cfae72"), Color("e3c993"), Color("c9a468")]
	var n := 44
	for i in n:
		var a := i * TAU / n + range_f(-0.05, 0.05)
		if map_id == "seaside" and cos(a) > 0.3:
			continue   # the sea is out that way
		var rr := HALF * 1.45 + range_f(0.0, 40.0)
		var hill := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radial_segments = 16
		sm.rings = 8
		var r := range_f(45.0, 75.0)
		sm.radius = r
		sm.height = r * 2.0
		hill.mesh = sm
		hill.scale = Vector3(1.0, range_f(0.35, 0.7), 1.0)
		hill.position = Vector3(cos(a) * rr, 0.0, sin(a) * rr)
		var hm := StandardMaterial3D.new()
		hm.albedo_color = pick(hill_cols)
		hm.roughness = 0.9
		hill.material_override = hm
		hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(hill)

	# low striped fence around the edge
	var e := HALF
	var red := _flat_mat(Color("e63946"))
	var white := _flat_mat(Color("ffffff"))
	var t := -e
	var k := 0
	while t < e:
		for side in 4:
			if side == 3 and map_id == "seaside":
				continue
			var bm := BoxMesh.new()
			var mi := MeshInstance3D.new()
			mi.mesh = bm
			mi.material_override = red if k % 2 == 0 else white
			match side:
				0: bm.size = Vector3(4.0, 1.0, 0.5); mi.position = Vector3(t + 2.0, 0.5, -e - 0.25)
				1: bm.size = Vector3(4.0, 1.0, 0.5); mi.position = Vector3(t + 2.0, 0.5, e + 0.25)
				2: bm.size = Vector3(0.5, 1.0, 4.0); mi.position = Vector3(-e - 0.25, 0.5, t + 2.0)
				3: bm.size = Vector3(0.5, 1.0, 4.0); mi.position = Vector3(e + 0.25, 0.5, t + 2.0)
			add_child(mi)
		t += 4.0
		k += 1

func _flat_mat(c: Color, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

# ------------------------------------------------------------------ roads

func _build_roads() -> void:
	var lo: float = ROADS[0]
	var hi: float = ROADS[-1]
	var s := ROAD_W
	for ri in ROADS.size():
		var r: float = ROADS[ri]
		var t := lo
		while t <= hi + 0.1:
			var is_cross := false
			for q in ROADS:
				if absf(q - t) < 0.1:
					is_cross = true
			if not is_cross:
				put("city-roads/road-straight", t, r, 0.0, s, 0.01, true)        # east-west
				put("city-roads/road-straight", r, t, PI * 0.5, s, 0.01, true)   # north-south
			t += s
	for ix in ROADS.size():
		for iz in ROADS.size():
			var x: float = ROADS[ix]
			var z: float = ROADS[iz]
			var ex := ix == 0 or ix == ROADS.size() - 1
			var ez := iz == 0 or iz == ROADS.size() - 1
			if ex and ez:
				var rot := 0.0
				if x < 0 and z < 0: rot = PI * 0.5
				elif x < 0 and z > 0: rot = PI
				elif x > 0 and z > 0: rot = -PI * 0.5
				put("city-roads/road-bend", x, z, rot, s, 0.012, true)
			elif ez:
				put("city-roads/road-intersection", x, z, 0.0 if z < 0 else PI, s, 0.012, true)
			elif ex:
				put("city-roads/road-intersection", x, z, PI * 0.5 if x < 0 else -PI * 0.5, s, 0.012, true)
			else:
				put("city-roads/road-crossroad", x, z, 0.0, s, 0.012, true)
	# street lights along the town roads
	for r in [-80.0, 0.0, 80.0]:
		var t := -75.0
		while t < 80.0:
			if absf(t) > 8.0 and absf(absf(t) - 80.0) > 8.0:
				_street_light(t, r - ROAD_W * 0.5 - 1.2, 0.0)
				_street_light(r + ROAD_W * 0.5 + 1.2, t, PI * 0.5)
			t += 25.0

func _street_light(x: float, z: float, rot: float) -> void:
	put("city-roads/light-square", x, z, rot, 9.0)
	circle(x, z, 0.5, "pole")

# ------------------------------------------------------------------ blocks

func _build_blocks() -> void:
	for ix in ROADS.size() - 1:
		for iz in ROADS.size() - 1:
			var x0: float = ROADS[ix] + ROAD_W * 0.5 + 3.0
			var x1: float = ROADS[ix + 1] - ROAD_W * 0.5 - 3.0
			var z0: float = ROADS[iz] + ROAD_W * 0.5 + 3.0
			var z1: float = ROADS[iz + 1] - ROAD_W * 0.5 - 3.0
			var rect := Rect2(x0, z0, x1 - x0, z1 - z0)
			var zone := GameData.zone_at(rect.get_center().x, rect.get_center().y)
			var r := rng.randf()
			if map_id == "seaside":
				_seaside_block(rect, ix, iz, r)
				continue
			if map_id == "dunes":
				_dunes_block(rect, ix, iz, r)
				continue
			match zone:
				GameData.Zone.TOWN:
					if ix == 3 and iz == 3:
						_town_park(rect)
					else:
						_town_block(rect)
				GameData.Zone.CANDY:
					if ix == 4 and iz == 4: _theme_park(rect)
					elif r < 0.4: _candy_park(rect)
					else: _house_block(rect, true)
				GameData.Zone.SAFARI:
					_safari_block(rect)
				GameData.Zone.FARM:
					if r < 0.65: _farm_block(rect)
					else: _house_block(rect, false)
				GameData.Zone.BEACH:
					if ix == 4 and iz == 1: _lagoon(rect)
					elif r < 0.55: _beach_block(rect)
					else: _house_block(rect, false)

# ------------------------------------------------------------------ seaside & dunes

## Seaside: the sea along the east side, beaches beside it, beach houses, a
## harbour lagoon with boats and a little town in the middle.
func _seaside_block(rect: Rect2, ix: int, iz: int, r: float) -> void:
	if ix == 5:
		_beach_block(rect)
	elif ix == 4 and (iz == 1 or iz == 4):
		_lagoon(rect)
	elif ix == 4:
		_house_block(rect, true)
	elif (ix == 2 or ix == 3) and (iz == 2 or iz == 3):
		if r < 0.6:
			_town_block(rect)
		else:
			_palm_park(rect)
	elif r < 0.45:
		_house_block(rect, false)
	elif r < 0.75:
		_palm_park(rect)
	else:
		_beach_block(rect)

func _palm_park(rect: Rect2) -> void:
	for i in 18:
		var x := range_f(rect.position.x + 3, rect.end.x - 3)
		var z := range_f(rect.position.y + 3, rect.end.y - 3)
		if _blocked_raw(x, z, 3.5):
			continue
		_tree(x, z, ["nature/tree_palmTall", "nature/tree_palmBend", "nature/tree_palmDetailedTall", "nature/tree_palmShort"])
	for i in 20:
		put(pick(["nature/flower_redA", "nature/flower_yellowA", "nature/flower_purpleA"]),
			range_f(rect.position.x, rect.end.x), range_f(rect.position.y, rect.end.y), range_f(0, TAU), 6.0)

## The open sea past the last road on the east, running out to the horizon.
func _build_sea() -> void:
	var x0: float = ROADS[-1] + ROAD_W * 0.5 + 6.0
	var sea := Rect2(x0, -HALF - 400.0, 900.0, HALF * 2.0 + 800.0)
	_water(sea)
	box(x0 + 1.5, -HALF - 10.0, HALF + 50.0, HALF + 10.0, "water")
	water_areas.append(Rect2(x0, -HALF, HALF - x0, HALF * 2.0))
	# a sandy strip and palms along the shore
	for k in 28:
		var z := range_f(-HALF + 5.0, HALF - 5.0)
		var x := x0 - range_f(1.5, 4.0)
		if on_road(x, z, 1.0) or _blocked_raw(x, z, 2.0):
			continue
		put(pick(["pirate/palm-straight", "pirate/palm-bend"]), x, z, range_f(0, TAU), 2.0)
		circle(x, z, 1.1, "tree")
	for k in 4:
		put(pick(["pirate/ship-small", "pirate/ship-pirate-small"]), x0 + range_f(25.0, 50.0), range_f(-220.0, 220.0), range_f(0, TAU), 1.2, -0.6)

## Sand Dunes: rolling dunes, cacti, rocks, an oasis or two and a desert village.
func _dunes_block(rect: Rect2, ix: int, iz: int, r: float) -> void:
	if (ix == 3 and iz == 2) or (ix == 1 and iz == 4):
		_house_block(rect, false)   # a little desert village
		return
	if r < 0.18:
		var c := rect.get_center()
		_pond(c.x, c.y, range_f(9.0, 12.0))
		for k in 9:
			var a := k * TAU / 9.0 + range_f(-0.2, 0.2)
			var p := c + Vector2(cos(a), sin(a)) * range_f(15.0, 20.0)
			if not _blocked_raw(p.x, p.y, 2.5):
				_tree(p.x, p.y, ["nature/tree_palmTall", "nature/tree_palmBend", "nature/tree_palmDetailedTall"])
		return
	# two or three big dunes, then cacti and rocks around them
	for k in rng.randi_range(2, 3):
		var p := Vector2(range_f(rect.position.x + 12, rect.end.x - 12), range_f(rect.position.y + 12, rect.end.y - 12))
		if _blocked_raw(p.x, p.y, 9.0):
			continue
		_dune(p, range_f(8.0, 12.0))
	for i in 12:
		var x := range_f(rect.position.x + 3, rect.end.x - 3)
		var z := range_f(rect.position.y + 3, rect.end.y - 3)
		if _blocked_raw(x, z, 3.0):
			continue
		var q := rng.randf()
		if q < 0.55:
			put(pick(["nature/cactus_tall", "nature/cactus_short"]), x, z, range_f(0, TAU), range_f(8.0, 11.0))
		elif q < 0.85:
			put(pick(["nature/rock_tallA", "nature/rock_tallC", "nature/rock_largeC"]), x, z, range_f(0, TAU), range_f(4.0, 6.0))
		else:
			put("nature/plant_bush", x, z, range_f(0, TAU), 3.0)

var _dune_mat: StandardMaterial3D

## A smooth sand dune (a squashed half sphere). It's solid, like a big rock.
func _dune(p: Vector2, r: float) -> void:
	if _dune_mat == null:
		_dune_mat = StandardMaterial3D.new()
		_dune_mat.albedo_color = Color("cfae74")
		_dune_mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 20
	sm.rings = 10
	mi.mesh = sm
	mi.material_override = _dune_mat
	mi.scale = Vector3(1.3, range_f(0.28, 0.4), 0.9)
	mi.rotation.y = range_f(0, TAU)
	mi.position = Vector3(p.x, -0.3, p.y)
	add_child(mi)
	circle(p.x, p.y, r * 0.95, "rock")

func _dunes_outer() -> void:
	var inner: float = ROADS[-1] + ROAD_W * 0.5 + 4.0
	var placed := 0
	var tries := 0
	while placed < 90 and tries < 3000:
		tries += 1
		var x := range_f(-HALF + 6.0, HALF - 6.0)
		var z := range_f(-HALF + 6.0, HALF - 6.0)
		if absf(x) < inner and absf(z) < inner:
			continue
		if _blocked_raw(x, z, 4.0):
			continue
		if rng.randf() < 0.3:
			_dune(Vector2(x, z), range_f(8.0, 13.0))
		else:
			put(pick(["nature/cactus_tall", "nature/cactus_short", "nature/rock_tallA", "nature/rock_largeC"]), x, z, range_f(0, TAU), range_f(7.0, 10.0))
		placed += 1

func _seaside_outer() -> void:
	var inner: float = ROADS[-1] + ROAD_W * 0.5 + 4.0
	var placed := 0
	var tries := 0
	while placed < 90 and tries < 3000:
		tries += 1
		var x := range_f(-HALF + 4.0, inner)
		var z := range_f(-HALF + 4.0, HALF - 4.0)
		if absf(x) < inner and absf(z) < inner:
			continue
		if _blocked_raw(x, z, 3.0):
			continue
		_tree(x, z, ["nature/tree_palmTall", "nature/tree_palmBend", "nature/tree_oak", "nature/tree_default"])
		placed += 1

## The theme park: a fenced block with a gate facing town. The rollercoaster
## itself is built by ThemePark; here go the fence, stalls and trees.
func _theme_park(rect: Rect2) -> void:
	var c := rect.get_center()
	var front := Vector2(-1, 0)   # the gate faces the road towards town
	var entrance := Vector2(rect.position.x + 1.5, c.y)
	var road_x: float = rect.position.x - 3.0 - ROAD_W * 0.5
	theme_park = {"rect": rect, "center": c, "front": front, "entrance": entrance,
		"road_point": Vector2(road_x + 2.5, c.y - 4.0), "road_dir": Vector2(0, -1)}
	# fence with a gap for the gate
	var x0 := rect.position.x
	var x1 := rect.end.x
	var z0 := rect.position.y
	var z1 := rect.end.y
	box(x1 - 0.4, z0, x1, z1, "house")
	box(x0, z0, x1, z0 + 0.4, "house")
	box(x0, z1 - 0.4, x1, z1, "house")
	box(x0, z0, x0 + 0.4, c.y - 5.0, "house")
	box(x0, c.y + 5.0, x0 + 0.4, z1, "house")
	# stalls and trees just inside the gate
	put("coaster/stall-food", x0 + 6.0, c.y - 10.0, PI * 0.5, 3.0)
	put("coaster/stall-drinks", x0 + 6.0, c.y + 10.0, PI * 0.5, 3.0)
	put("coaster/stall-information", x0 + 6.0, c.y + 16.0, PI * 0.5, 3.0)
	for k in 6:
		put("coaster/tree-large", x0 + 2.5, z0 + 4.0 + k * 4.0 if k < 3 else z1 - 4.0 - (k - 3) * 4.0, 0.0, 3.2)
	for k in 4:
		put("coaster/bench", x0 + 4.0, c.y + (-18.0 if k < 2 else 18.0) + (k % 2) * 3.0, PI * 0.5, 3.0)

## Buildings along each side of a block, facing the road.
func _ring_of(rect: Rect2, models: Array, scale_range: Vector2, spacing: float, inset: float, depth: float) -> void:
	var sides := [
		[Vector2(rect.position.x, rect.position.y + inset), Vector2(1, 0), Vector2(0, -1)],      # south side faces -Z
		[Vector2(rect.position.x, rect.end.y - inset), Vector2(1, 0), Vector2(0, 1)],            # north side faces +Z
		[Vector2(rect.position.x + inset, rect.position.y), Vector2(0, 1), Vector2(-1, 0)],      # west faces -X
		[Vector2(rect.end.x - inset, rect.position.y), Vector2(0, 1), Vector2(1, 0)],            # east faces +X
	]
	for sd in sides:
		var start: Vector2 = sd[0]
		var along: Vector2 = sd[1]
		var facing: Vector2 = sd[2]
		var length := rect.size.x if along.x != 0 else rect.size.y
		var t := spacing * 0.5 + depth * 0.6
		while t < length - depth * 0.6:
			var p := start + along * t
			var m: String = pick(models)
			var s := range_f(scale_range.x, scale_range.y)
			var rot := atan2(facing.x * FRONT, facing.y * FRONT)
			put(m, p.x, p.y, rot, s)
			var half := depth * 0.5
			box(p.x - half, p.y - half, p.x + half, p.y + half, "house")
			t += spacing

func _town_block(rect: Rect2) -> void:
	var shops := ["city-commercial/building-a", "city-commercial/building-b", "city-commercial/building-c",
		"city-commercial/building-d", "city-commercial/building-e", "city-commercial/building-h"]
	_ring_of(rect, shops, Vector2(9.0, 10.0), 15.0, 7.0, 10.0)
	# a little square in the middle with trees and a fountain
	var c := rect.get_center()
	put("fantasy-town/fountain-round", c.x, c.y, 0.0, 5.0)
	circle(c.x, c.y, 5.0, "fountain")
	for k in 6:
		var a := k * TAU / 6.0
		_tree(c.x + cos(a) * 13.0, c.y + sin(a) * 13.0, ["city-suburban/tree-large"], 10.0)

func _town_park(rect: Rect2) -> void:
	var c := rect.get_center()
	put("fantasy-town/fountain-round", c.x, c.y, 0.0, 7.0)
	circle(c.x, c.y, 7.0, "fountain")
	for i in 26:
		var x := range_f(rect.position.x + 3, rect.end.x - 3)
		var z := range_f(rect.position.y + 3, rect.end.y - 3)
		if Vector2(x, z).distance_to(c) < 12.0 or _blocked_raw(x, z, 3.0):
			continue
		_tree(x, z, ["nature/tree_oak", "nature/tree_default", "nature/tree_fat", "fantasy-town/tree-high-round"])
	for i in 30:
		put(pick(["nature/flower_redA", "nature/flower_yellowA", "nature/flower_purpleA"]),
			range_f(rect.position.x, rect.end.x), range_f(rect.position.y, rect.end.y), range_f(0, TAU), 6.0)

func _house_block(rect: Rect2, pastel: bool) -> void:
	var houses := ["city-suburban/building-type-a", "city-suburban/building-type-c", "city-suburban/building-type-e",
		"city-suburban/building-type-h", "city-suburban/building-type-i", "city-suburban/building-type-k",
		"city-suburban/building-type-l", "city-suburban/building-type-o", "city-suburban/building-type-p"]
	_ring_of(rect, houses, Vector2(8.0, 9.0), 17.0, 8.0, 11.0)
	var c := rect.get_center()
	for i in 10:
		var x := c.x + range_f(-18, 18)
		var z := c.y + range_f(-18, 18)
		if _blocked_raw(x, z, 3.0):
			continue
		if pastel:
			_candy_thing(x, z)
		else:
			_tree(x, z, ["city-suburban/tree-large", "nature/tree_oak", "nature/tree_default"])

func _tree(x: float, z: float, models: Array, s := 0.0) -> void:
	var m: String = pick(models)
	var sc := s
	if sc == 0.0:
		sc = 5.5 if m.begins_with("nature/") else (3.0 if m.begins_with("fantasy") else 10.0)
	put(m, x, z, range_f(0, TAU), sc * range_f(0.85, 1.15))
	circle(x, z, 1.1, "tree")

# ---------------- Candy Land

func _candy_thing(x: float, z: float) -> void:
	var r := rng.randf()
	if r < 0.25:
		put("food/lollypop", x, z, range_f(0, TAU), 24.0)
		circle(x, z, 1.0, "candy")
	elif r < 0.45:
		put(pick(["holiday/candy-cane-red", "holiday/candy-cane-green"]), x, z, range_f(0, TAU), 16.0)
		circle(x, z, 1.2, "candy")
	elif r < 0.6:
		put("food/cupcake", x, z, range_f(0, TAU), 14.0)
		circle(x, z, 2.4, "candy")
	elif r < 0.75:
		put("food/ice-cream", x, z, range_f(0, TAU), 15.0)
		circle(x, z, 1.8, "candy")
	elif r < 0.9:
		put(pick(["food/donut-sprinkles", "food/donut-chocolate"]), x, z, range_f(0, TAU), 24.0)
		circle(x, z, 2.8, "candy")
	else:
		put("food/cake-birthday", x, z, range_f(0, TAU), 13.0)
		circle(x, z, 4.0, "candy")

func _candy_park(rect: Rect2) -> void:
	var c := rect.get_center()
	put("food/cake-birthday", c.x, c.y, 0.0, 22.0)
	circle(c.x, c.y, 6.8, "candy")
	for i in 30:
		var x := range_f(rect.position.x + 3, rect.end.x - 3)
		var z := range_f(rect.position.y + 3, rect.end.y - 3)
		if _blocked_raw(x, z, 4.5):
			continue
		_candy_thing(x, z)

# ---------------- Safari Park

func _safari_block(rect: Rect2) -> void:
	for i in 16:
		var x := range_f(rect.position.x + 3, rect.end.x - 3)
		var z := range_f(rect.position.y + 3, rect.end.y - 3)
		if _blocked_raw(x, z, 4.0):
			continue
		if rng.randf() < 0.7:
			_tree(x, z, ["nature/tree_palmTall", "nature/tree_palmBend", "nature/tree_fat", "nature/tree_detailed"])
		else:
			put(pick(["nature/rock_largeA", "nature/rock_largeB"]), x, z, range_f(0, TAU), 5.0)
			circle(x, z, 2.2, "rock")
	var animals := ["cube-pets/animal-giraffe", "cube-pets/animal-elephant", "cube-pets/animal-lion",
		"cube-pets/animal-monkey", "cube-pets/animal-panda", "cube-pets/animal-tiger", "cube-pets/animal-koala",
		"cube-pets/animal-deer", "cube-pets/animal-parrot"]
	for i in 3:
		wanderers.append({"model": pick(animals), "home": rect.grow(-6.0), "scale": 2.4})

# ---------------- Happy Farm

func _farm_block(rect: Rect2) -> void:
	var c := rect.get_center()
	# windmill or barn-house in the middle
	if rng.randf() < 0.5:
		put("minigolf/windmill", c.x, c.y, range_f(0, TAU), 7.0)
		circle(c.x, c.y, 4.0, "house")
	else:
		put(pick(["city-suburban/building-type-b", "city-suburban/building-type-d"]), c.x, c.y, range_f(0, TAU), 8.0)
		circle(c.x, c.y, 7.0, "house")
	# crop rows
	var x := rect.position.x + 6.0
	var row_z0 := rect.position.y + 6.0
	var crop: String = pick(["nature/plant_bush", "nature/plant_bushLarge", "nature/flower_yellowA"])
	while x < rect.position.x + 20.0:
		var z := row_z0
		while z < rect.end.y - 6.0:
			put(crop, x, z, range_f(0, TAU), 5.0)
			z += 3.0
		x += 4.0
	# hay bales
	for i in 5:
		var hx := range_f(c.x + 8, rect.end.x - 5)
		var hz := range_f(rect.position.y + 5, rect.end.y - 5)
		if _blocked_raw(hx, hz, 2.5):
			continue
		put(pick(["graveyard/hay-bale", "graveyard/hay-bale-bundled"]), hx, hz, range_f(0, TAU), 5.0)
		circle(hx, hz, 1.6, "hay")
	for i in 3:
		_tree(range_f(rect.position.x + 3, rect.end.x - 3), rect.end.y - 3.0, ["nature/tree_oak", "nature/tree_default"])
	var farm_animals := ["cube-pets/animal-cow", "cube-pets/animal-pig", "cube-pets/animal-chick",
		"cube-pets/animal-bunny", "cube-pets/animal-dog"]
	var home := Rect2(c.x + 6.0, rect.position.y + 6.0, rect.end.x - c.x - 12.0, rect.size.y - 12.0)
	for i in 3:
		wanderers.append({"model": pick(farm_animals), "home": home, "scale": 2.0})

# ---------------- Sunny Beach

func _beach_block(rect: Rect2) -> void:
	for i in 14:
		var x := range_f(rect.position.x + 3, rect.end.x - 3)
		var z := range_f(rect.position.y + 3, rect.end.y - 3)
		if _blocked_raw(x, z, 4.0):
			continue
		var r := rng.randf()
		if r < 0.5:
			put(pick(["pirate/palm-straight", "pirate/palm-bend"]), x, z, range_f(0, TAU), 2.0)
			circle(x, z, 1.1, "tree")
		elif r < 0.8:
			put(pick(["city-commercial/detail-parasol-a", "city-commercial/detail-parasol-b"]), x, z, range_f(0, TAU), 12.0)
			circle(x, z, 0.6, "pole")
		else:
			put(pick(["pirate/rocks-sand-a", "pirate/rocks-sand-b"]), x, z, range_f(0, TAU), 0.8)
			circle(x, z, 2.0, "rock")
	wanderers.append({"model": "cube-pets/animal-crab", "home": rect.grow(-8.0), "scale": 1.8})
	wanderers.append({"model": "cube-pets/animal-penguin", "home": rect.grow(-8.0), "scale": 1.8})

func _lagoon(rect: Rect2) -> void:
	var inner := rect.grow(-6.0)
	_water(inner)
	box(inner.position.x + 1.0, inner.position.y + 1.0, inner.end.x - 1.0, inner.end.y - 1.0, "water")
	water_areas.append(inner)
	put("pirate/ship-pirate-small", inner.get_center().x - 10.0, inner.get_center().y, 0.6, 1.3, -0.6)
	put("pirate/ship-small", inner.get_center().x + 12.0, inner.get_center().y + 8.0, -1.9, 1.1, -0.6)
	for k in 10:
		var a := k * TAU / 10.0
		var p := rect.get_center() + Vector2(cos(a), sin(a)) * (rect.size.x * 0.5 - 2.5)
		if _blocked_raw(p.x, p.y, 1.5):
			continue
		put(pick(["pirate/palm-straight", "pirate/palm-bend"]), p.x, p.y, range_f(0, TAU), 1.8)

func _water(rect: Rect2) -> void:
	var w := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = rect.size
	w.mesh = pm
	w.position = Vector3(rect.get_center().x, 0.08, rect.get_center().y)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	w.material_override = mat
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(w)

func _pond(cx: float, cz: float, r: float) -> void:
	var w := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 0.1
	cm.radial_segments = 32
	w.mesh = cm
	w.position = Vector3(cx, 0.06, cz)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	w.material_override = mat
	add_child(w)
	var rim := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = r + 1.6
	rm.bottom_radius = r + 1.8
	rm.height = 0.08
	rm.radial_segments = 32
	rim.mesh = rm
	rim.position = Vector3(cx, 0.03, cz)
	rim.material_override = _flat_mat(Color("f4e1a1"))
	add_child(rim)
	for k in 7:
		var a := rng.randf() * TAU
		put("nature/rock_smallA", cx + cos(a) * (r + 1.0), cz + sin(a) * (r + 1.0), range_f(0, TAU), 4.0)
	circle(cx, cz, r, "water")
	water_areas.append({"c": Vector2(cx, cz), "r": r})

# ------------------------------------------------------------------ outer ring

func _build_outer_ring() -> void:
	var inner: float = ROADS[-1] + ROAD_W * 0.5 + 4.0
	var placed := 0
	while placed < 7:
		var x := range_f(-HALF + 15.0, HALF - 15.0)
		var z := range_f(-HALF + 15.0, HALF - 15.0)
		if absf(x) < inner + 8.0 and absf(z) < inner + 8.0:
			continue
		if _blocked_raw(x, z, 12.0):
			continue
		_pond(x, z, range_f(5.0, 8.0))
		placed += 1
	placed = 0
	var tries := 0
	while placed < 120 and tries < 3000:
		tries += 1
		var x := range_f(-HALF + 2.0, HALF - 2.0)
		var z := range_f(-HALF + 2.0, HALF - 2.0)
		if absf(x) < inner and absf(z) < inner:
			continue
		if _blocked_raw(x, z, 2.5):
			continue
		match GameData.zone_at(x, z):
			GameData.Zone.CANDY: _candy_thing(x, z)
			GameData.Zone.SAFARI: _tree(x, z, ["nature/tree_palmTall", "nature/tree_fat", "nature/tree_detailed"])
			GameData.Zone.BEACH:
				put(pick(["pirate/palm-straight", "pirate/palm-bend"]), x, z, range_f(0, TAU), 2.0)
				circle(x, z, 1.1, "tree")
			_: _tree(x, z, ["nature/tree_oak", "nature/tree_default", "nature/tree_pineRoundA", "nature/tree_cone", "nature/tree_fat"])
		placed += 1
	placed = 0
	tries = 0
	while placed < 45 and tries < 2000:
		tries += 1
		var x := range_f(-HALF + 5.0, HALF - 5.0)
		var z := range_f(-HALF + 5.0, HALF - 5.0)
		if absf(x) < inner and absf(z) < inner:
			continue
		if _blocked_raw(x, z, 3.0):
			continue
		var s := range_f(3.0, 5.0)
		put(pick(["nature/rock_largeA", "nature/rock_largeB", "nature/stone_largeA"]), x, z, range_f(0, TAU), s)
		circle(x, z, s * 0.42, "rock")
		placed += 1
	# flowers and mushrooms for colour (no collision)
	for i in 120:
		var x := range_f(-HALF, HALF)
		var z := range_f(-HALF, HALF)
		if on_road(x, z, 1.0) or _blocked_raw(x, z, 1.0):
			continue
		var zone := GameData.zone_at(x, z)
		if zone == GameData.Zone.BEACH or zone == GameData.Zone.TOWN:
			continue
		put(pick(["nature/flower_redA", "nature/flower_yellowA", "nature/flower_purpleA", "nature/mushroom_red", "platformer/flowers"]),
			x, z, range_f(0, TAU), 5.0)

# ------------------------------------------------------------------ road features

func _build_road_features() -> void:
	var slots := []
	for r in ROADS:
		for k in ROADS.size() - 1:
			var a: float = ROADS[k]
			var b: float = ROADS[k + 1]
			for f in [0.25, 0.5, 0.75]:
				var t: float = a + (b - a) * f
				slots.append({"x": r, "z": t, "dx": 0.0, "dz": 1.0})
				slots.append({"x": t, "z": r, "dx": 1.0, "dz": 0.0})
	# shuffle with our rng so the map is the same every time
	for i in range(slots.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = slots[i]; slots[i] = slots[j]; slots[j] = tmp
	# keep the road in front of the theme park gate clear
	if not theme_park.is_empty():
		slots = slots.filter(func(sp): return Vector2(sp.x, sp.z).distance_to(theme_park.road_point) > 25.0)
	for sp in slots:
		if absf(sp.x) < 60.0 and absf(sp.z) < 60.0 and absf(sp.x) + absf(sp.z) > 30.0:
			car_wash = sp
			break
	slots.erase(car_wash)
	var wash_pos := Vector2(car_wash.x, car_wash.z)
	var px: float = car_wash.dz
	var pz: float = car_wash.dx
	var half := ROAD_W * 0.5 + 1.0
	for side in [-half, half]:
		var cx: float = car_wash.x + px * side
		var cz: float = car_wash.z + pz * side
		var hx := 0.6 + absf(car_wash.dx) * 2.4
		var hz := 0.6 + absf(car_wash.dz) * 2.4
		box(cx - hx, cz - hz, cx + hx, cz + hz, "wash")

	var take := func(n: int) -> Array:
		var out := []
		var i := 0
		while i < slots.size() and out.size() < n:
			var sp: Dictionary = slots[i]
			if (absf(sp.x) < 15.0 and absf(sp.z) < 15.0) or Vector2(sp.x, sp.z).distance_to(wash_pos) < 20.0:
				i += 1
				continue
			slots.remove_at(i)
			out.append(sp)
		return out
	for sp in take.call(10):
		var sgn := 1.0 if rng.randf() < 0.5 else -1.0
		ramps.append({"x": sp.x, "z": sp.z, "dx": sp.dx * sgn, "dz": sp.dz * sgn})
	boosters = take.call(16)
	for sp in take.call(14):
		puddles.append({"x": sp.x, "z": sp.z, "colour": rng.randi() % GameData.COLOURS.size()})
	for sp in take.call(18):
		var ppx: float = sp.dz
		var ppz: float = sp.dx
		var h := ROAD_W * 0.5 + 3.0
		animal_paths.append({"a": Vector2(sp.x - ppx * h, sp.z - ppz * h), "b": Vector2(sp.x + ppx * h, sp.z + ppz * h),
			"kind": "chick" if rng.randf() < 0.5 else "penguin"})
	# fuel stations: one in each quarter of the map, built over the road
	var quarters := {}
	for sp in slots:
		var q := Vector2i(signi(int(signf(sp.x))), signi(int(signf(sp.z))))
		if quarters.has(q) or q.x == 0 or q.y == 0:
			continue
		var p := Vector2(sp.x, sp.z)
		if p.length() < 50.0 or p.distance_to(wash_pos) < 30.0:
			continue
		quarters[q] = true
		_add_fuel_station(p, Vector2(sp.dx, sp.dz))
		if quarters.size() == 4:
			break
	# the pizza & parcel shop: a road spot near the middle of town
	for sp in slots:
		var p := Vector2(sp.x, sp.z)
		if p.length() < 35.0 or p.length() > 110.0 or p.distance_to(wash_pos) < 30.0 or under_fuel_canopy(p, 25.0):
			continue
		depot = {"p": p, "dir": Vector2(sp.dx, sp.dz)}
		break

## A drive-through fuel station over the road at p; dir runs along the road.
## Only the pumps and posts beside the road are solid.
func _add_fuel_station(p: Vector2, dir: Vector2) -> void:
	dir = dir.normalized()
	var side := Vector2(dir.y, -dir.x)
	fuel_stations.append({"p": p, "dir": dir})
	var half := FUEL_HALF_W
	for sx in [-half, half]:
		var q: Vector2 = p + side * float(sx)
		circle(q.x, q.y, 0.9, "wash")
		for sz in [-FUEL_HALF_L, FUEL_HALF_L]:
			var c: Vector2 = q + dir * float(sz)
			circle(c.x, c.y, 0.35, "wash")

const FUEL_HALF_W := 7.2   # from the road centre to the pumps
const FUEL_HALF_L := 3.2   # half the canopy length along the road

## The closest fuel station to p (or null if the map has none).
func nearest_fuel(p: Vector2):
	var best = null
	var bd := INF
	for st in fuel_stations:
		var d: float = p.distance_squared_to(st.p)
		if d < bd:
			bd = d
			best = st
	return best

## Run maps: two stations over the track, a third and two thirds of the way round.
func run_fuel_stations() -> void:
	var n := run_loop.size()
	if n < 4:
		return
	for f in [0.3, 0.72]:
		var i := int(n * f)
		var a := run_loop[(i - 2 + n) % n]
		var b := run_loop[(i + 2) % n]
		_add_fuel_station(run_loop[i], (b - a).normalized())

func ramp_height(along: float) -> float:
	var t := 1.0 - absf(along) / (RAMP_LEN * 0.5)
	return clampf(t, 0.0, 1.0) * RAMP_H

func _build_pickup_spots() -> void:
	var tries := 0
	while heart_spots.size() < 20 and tries < 4000:
		tries += 1
		var p := Vector2(range_f(-HALF + 15, HALF - 15), range_f(-HALF + 15, HALF - 15))
		if _blocked_raw(p.x, p.y, 3.0) or _near_any(p, heart_spots, 35.0):
			continue
		heart_spots.append(p)
	tries = 0
	while balloon_spots.size() < 28 and tries < 4000:
		tries += 1
		var p := Vector2(range_f(-HALF + 10, HALF - 10), range_f(-HALF + 10, HALF - 10))
		if _blocked_raw(p.x, p.y, 2.5) or _near_any(p, balloon_spots, 20.0):
			continue
		balloon_spots.append(p)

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

# ------------------------------------------------------------------ model shapes

## The model's bounds in its own space (unscaled).
func model_aabb(path: String) -> AABB:
	if _aabb_cache.has(path):
		return _aabb_cache[path]
	var bb := AABB()
	var first := true
	for part in parts(path):
		var b: AABB = (part[1] as Transform3D) * (part[0] as Mesh).get_aabb()
		bb = b if first else bb.merge(b)
		first = false
	_aabb_cache[path] = bb
	return bb

## Footprint on the ground (x, z) at scale s, before rotation.
func footprint(path: String, s: float) -> Rect2:
	var bb := model_aabb(path)
	return Rect2(bb.position.x * s, bb.position.z * s, bb.size.x * s, bb.size.z * s)

## Places a model for good, with a snug collider (run maps use this too).
func add_model(key: String, x: float, z: float, rot: float, s: float, y := 0.0, _shadow := true, _flat_band := -1) -> void:
	if under_fuel_canopy(Vector2(x, z), 3.0):
		return
	var t := Transform3D(Basis(Vector3.UP, rot) * Basis.from_scale(Vector3.ONE * s), Vector3(x, y, z))
	_place(key, t, false)

## The spot on the nearest town road, on the side nearest to p (where you stop to
## deliver to a house).
func road_door(p: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var bd := INF
	for r in ROADS:
		var lo: float = ROADS[0]
		var hi: float = ROADS[-1]
		var a := Vector2(r, clampf(p.y, lo, hi))
		var b := Vector2(clampf(p.x, lo, hi), r)
		for q in [a, b]:
			var d: float = p.distance_to(q)
			if d < bd:
				bd = d
				best = q
	# move over to the house's side of the road
	var side := (p - best)
	if absf(side.x) > absf(side.y):
		best.x += signf(side.x) * (ROAD_W * 0.5 - 1.8)
	else:
		best.y += signf(side.y) * (ROAD_W * 0.5 - 1.8)
	return best

## True when p is under (or within margin of) a fuel station.
func under_fuel_canopy(p: Vector2, margin := 0.0) -> bool:
	for st in fuel_stations:
		var d: Vector2 = p - st.p
		if absf(d.dot(st.dir)) < FUEL_HALF_L + margin and absf(d.dot(Vector2(st.dir.y, -st.dir.x))) < FUEL_HALF_W + margin:
			return true
	return false

func _category(path: String, s: float) -> String:
	if path.begins_with("city-roads/road"):
		return "road"
	if PUSH_KINDS.has(path):
		return "push"
	for f in ["nature/flower", "platformer/flowers", "nature/mushroom", "nature/lily"]:
		if path.begins_with(f):
			return "decal"
	if path.begins_with("nature/log"):
		return "bump"   # logs across the track: bumpy, but you drive over them
	if path.begins_with("nature/plant") or path.contains("rock_small") or path.contains("stone_small") or path.begins_with("nature/grass"):
		return "bump"
	if path.begins_with("nature/tree") or path.contains("/tree") or path.begins_with("pirate/palm") or path.contains("bamboo"):
		return "tree"
	if path.begins_with("city-roads/light"):
		return "pole"
	if path.begins_with("pirate/ship"):
		return "boat"
	if path.begins_with("city-commercial/building") or path.begins_with("city-suburban/building-type"):
		return "house"
	var fp := footprint(path, s)
	if maxf(fp.size.x, fp.size.y) < 2.6 and model_aabb(path).end.y * s < 1.1:
		return "bump"
	return "solid"

func _place(path: String, t: Transform3D, flat: bool) -> void:
	var s := t.basis.x.length()
	var x := t.origin.x
	var z := t.origin.z
	var rot := atan2(-t.basis.x.z, t.basis.x.x)
	var cat := "road" if flat else _category(path, s)
	if cat == "push":
		pushables.append({"key": path, "pos": Vector2(x, z), "rot": rot, "s": s})
		return
	# low quality: skip the smallest bits of scenery
	if quality == 0 and (cat == "decal" or (cat == "bump" and rng.randf() < 0.5)):
		return
	# models whose base sits exactly on the ground (house lots, paths, fountain bases)
	# would fight the ground for the same pixels and flicker: lift them a touch
	if not flat and t.origin.y < 0.05:
		var bb := model_aabb(path)
		if bb.position.y * t.basis.y.length() > -0.02:
			t.origin.y += GROUND_LIFT
	_batch(path, t)
	if path.begins_with("city-roads/light"):
		var lb := model_aabb(path)
		var head := t * Vector3(lb.get_center().x, lb.end.y - 0.25, lb.get_center().z + lb.size.z * 0.3)
		lamps.append(head)
	var fp := footprint(path, s)
	var xf := Transform2D(-rot, Vector2(x, z))
	match cat:
		"bump":
			add_bump(Vector2(x, z), clampf(maxf(fp.size.x, fp.size.y) * 0.4, 0.5, 1.4))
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
			if not is_run():
				var hc := (lo + hi) * 0.5
				houses.append({"p": hc, "door": road_door(hc), "top": model_aabb(path).end.y * s})
		"solid":
			var c := xf * fp.get_center()
			var tag := "candy" if path.begins_with("food") or path.begins_with("holiday/candy") else ("rock" if path.contains("rock") or path.contains("stone") or path.contains("statue") else "house")
			circle(c.x, c.y, minf(fp.size.x, fp.size.y) * 0.42, tag)

func add_bump(p: Vector2, r: float) -> void:
	var b := {"p": p, "r": r}
	bumps.append(b)
	var k := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	if not bump_grid.has(k):
		bump_grid[k] = []
	bump_grid[k].append(b)

## A small stone under (x, z), or an empty Dictionary.
func bump_at(x: float, z: float, r: float) -> Dictionary:
	var k := Vector2i(floori(x / CELL), floori(z / CELL))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for b in bump_grid.get(k + Vector2i(dx, dz), _EMPTY):
				if (b.p as Vector2).distance_to(Vector2(x, z)) < b.r + r:
					return b
	return {}

# ------------------------------------------------------------------ loose things

func _place_pushables() -> void:
	var town := ["furniture/trashcan", "furniture/bench", "holiday/bench", "furniture/pottedPlant", "furniture/cardboardBoxClosed",
		"mini-market/shopping-cart", "car/cone"]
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
	if _blocked_raw(x, z, 1.6):
		return
	for p in pushables:
		if (p.pos as Vector2).distance_to(Vector2(x, z)) < 2.5:
			return
	if key != "city-roads/construction-cone" and key != "city-roads/construction-barrier" and on_road(x, z, -1.0):
		return
	pushables.append({"key": key, "pos": Vector2(x, z), "rot": range_f(0, TAU) if rot < -100.0 else rot,
		"s": float(PUSH_SCALE.get(key, 1.0))})

## Radius of a loose thing for bumping.
func push_radius(key: String, s: float) -> float:
	var fp := footprint(key, s)
	return clampf((fp.size.x + fp.size.y) * 0.25, 0.4, 2.0)

# ------------------------------------------------------------------ run maps

func zone_at(x: float, z: float) -> int:
	match map_id:
		"town": return GameData.zone_at(x, z)
		"seaside": return GameData.Zone.BEACH
		"dunes": return GameData.Zone.SAFARI
	return run_zone

## Safari Run and Jungle Run are tracks; the others are open worlds with roads.
func is_run() -> bool:
	return map_id == "safari" or map_id == "jungle"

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

## Run maps: a soft wall well past the edge of the track (the grass is drivable).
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

## Medium and High quality: extra little details on the grass (flowers, tufts, bushes).
func _scatter_details() -> void:
	var n: int = [0, 350, 900][clampi(quality, 0, 2)]
	var small := ["nature/flower_purpleA", "nature/flower_redA", "nature/flower_yellowA", "nature/grass_large",
		"nature/grass_leafsLarge", "nature/plant_bush", "nature/mushroom_red"]
	var placed := 0
	var tries := 0
	while placed < n and tries < n * 6:
		tries += 1
		var p := Vector2(range_f(-HALF + 6, HALF - 6), range_f(-HALF + 6, HALF - 6))
		if on_road(p.x, p.y, 1.5) or _blocked_raw_grid(p.x, p.y, 1.5):
			continue
		var key: String = pick(small)
		var t := Transform3D(Basis(Vector3.UP, range_f(0, TAU)) * Basis.from_scale(Vector3.ONE * range_f(2.2, 3.4)), Vector3(p.x, 0, p.y))
		_place(key, t, false)
		placed += 1

func _blocked_raw_grid(x: float, z: float, r: float) -> bool:
	for c in colliders:
		if absf(c.cx() - x) < 40.0 and absf(c.cz() - z) < 40.0 and c.penetration(x, z, r) != Vector2.ZERO:
			return true
	return false
