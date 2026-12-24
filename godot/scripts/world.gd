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
var water_park := {}         # same shape as theme_park
var depot := {}              # {p, dir}: where delivery jobs start (town only)
var fuel_stations: Array = []  # {p: Vector2, dir: Vector2 (along the road)}
var water_areas: Array = []  # Rect2 or {c, r}
var islands: Array = []      # Open Sea: {c, r}
## Wetland: shallow ponds {c, r, a, b}, boardwalk paths, frog and firefly spots, scattered trees
var ponds: Array = []
var boardwalks: Array = []   # PackedVector2Array each
var frog_spots: Array = []
var firefly_spots: Array = []
var trees_seen: Array = []
var gate_trails: Array = []  # Open Sea: each an Array of {p, dir} gates to ride through in order
var hills: Array = []        # road hills, in grid space: {r, v, a, b, n, h}
var potholes: Array = []     # Vector2 (bent)
var speed_bumps: Array = []  # {p, dir} (bent)
var road_lines: Array = []   # PackedVector2Array per road, for the map
var start_pos := Vector2(0, -4)
var start_dir := Vector2(0, 1)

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
	"watercraft/buoy": 1.0,
}
## Size of loose things added around the map.
const PUSH_SCALE := {
	"car/cone": 1.75, "city-roads/construction-cone": 8.0, "city-roads/construction-barrier": 8.5,
	"furniture/trashcan": 4.0, "furniture/bench": 5.5, "furniture/loungeChair": 4.3,
	"furniture/cardboardBoxClosed": 4.6, "furniture/pottedPlant": 3.9, "pirate/crate": 1.1,
	"pirate/barrel": 0.9, "graveyard/bench": 2.9, "holiday/bench": 2.2, "platformer/crate": 2.2,
	"mini-market/shopping-cart": 2.8, "graveyard/hay-bale": 5.0, "graveyard/hay-bale-bundled": 5.0,
	"city-commercial/detail-parasol-a": 12.0, "city-commercial/detail-parasol-b": 12.0,
	"watercraft/buoy": 2.0,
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
var race_track: RaceTrack = null   # the toy race track map
var race_track_id := "park"        # which race track (its ground and sky)
var _segs: Array = []
var _seg_grid := {}
var _aabb_cache := {}
## Graphics quality 0 low, 1 medium, 2 high: how much small scenery there is
## and how far you can see (set before generate()).
var quality := 1
const MAPS := ["town", "seaside", "dunes", "ghost", "safari", "jungle", "sea", "race", "wetland"]
const MAP_TITLES := {"town": "Toy Town", "seaside": "Seaside", "dunes": "Sand Dunes", "ghost": "Ghost Town", "safari": "Safari Run", "jungle": "Jungle Run", "sea": "Open Sea", "race": "Race Track", "wetland": "Wetland"}
var _parts_cache := {}
var _scene_cache := {}

func generate(seed_value := 7, which := "town", track_id := "park") -> void:
	rng.seed = seed_value
	outline_on = false
	map_id = which if MAPS.has(which) else "town"
	var want_tint := GHOST_TINT if map_id == "ghost" else Color.WHITE
	if want_tint != tint:
		tint = want_tint
		_mat_cache.clear()
	title = MAP_TITLES[map_id]
	if is_run():
		RunTrack.new().build(self, map_id)
		_finish()
		return
	if map_id == "sea":
		_set_outline(seed_value)
		SeaWorld.new().build(self)
		_finish()
		return
	if map_id == "wetland":
		run_zone = GameData.Zone.FARM
		_set_outline(seed_value)
		WetlandWorld.new().build(self)
		_finish()
		return
	if map_id == "race":
		run_zone = GameData.Zone.TOWN
		race_track_id = track_id if RaceTrack.TRACKS.has(track_id) else "park"
		_build_ground()
		RaceTrack.new().build(self, track_id)
		_finish()
		return
	# everything is laid out on a square grid first, then bent (see warp())
	warp_on = true
	_set_warp(seed_value)
	_set_outline(seed_value)
	_build_ground()
	_child_mark = get_child_count()
	_choose_hills()
	_build_roads()
	if map_id == "seaside":
		_build_sea()
	_build_blocks()
	match map_id:
		"seaside": _seaside_outer()
		"dunes": _dunes_outer()
		"ghost": _ghost_outer()
		_: _build_outer_ring()
	_build_road_features()
	_build_pickup_spots()
	_choose_potholes()
	if map_id == "ghost":
		_ghost_crook()
	# the hand-made colliders were rough circles: keep only water and the car wash,
	# and give every model a snug one from its real shape instead
	_bend_world()
	_trim_to_outline()
	# clear models out from under the fuel station canopies
	if not fuel_stations.is_empty():
		recorded = recorded.filter(func(r):
			var t: Transform3D = r[1]
			return str(r[0]).contains("road") or not under_fuel_canopy(Vector2(t.origin.x, t.origin.z), 2.5))
	for r in recorded:
		_place(r[0], r[1], r[2])
	houses = houses.filter(func(h): return not edge_out(h.door, 6.0))
	_build_road_surfaces()
	_build_potholes()
	_scatter_details()
	_place_pushables()
	if map_id == "ghost":
		_build_ghost_props()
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
## Multiplies every model's colour (the Ghost Town is dusky purple). White = no change.
static var tint := Color.WHITE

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
			nm.albedo_color *= tint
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
	if map_id == "sea" or map_id == "wetland":
		return true   # the whole sea (or marsh) is for riding on
	if _warp_ready:
		var q := unwarp(Vector2(x, z))
		x = q.x
		z = q.y
	var h := ROAD_W * 0.5 + margin
	var lo: float = ROADS[0] - h
	var hi: float = ROADS[-1] + h
	for r in ROADS:
		if absf(x - r) < h and z > lo and z < hi:
			return true
		if absf(z - r) < h and x > lo and x < hi:
			return true
	return false

## Which pond (index) is under (x, z), widened by r; -1 if none.
func pond_at(x: float, z: float, r := 0.0) -> int:
	for i in ponds.size():
		var pd: Dictionary = ponds[i]
		var d := Vector2(x, z) - (pd.c as Vector2)
		var a := atan2(d.y, d.x)
		var rr: float = pd.r * (1.0 + 0.16 * sin(3.0 * a + pd.a) + 0.09 * sin(5.0 * a + pd.b))
		if d.length() < rr * 1.16 + r:
			return i
	return -1

func _blocked_raw(x: float, z: float, r: float) -> bool:
	if outline_on and edge_out(Vector2(x, z), r + 10.0):
		return true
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
	var mode: int = {"seaside": 1, "dunes": 2, "ghost": 6, "race": 3}.get(map_id, 0)
	if map_id == "race":
		mode = {"park": 3, "city": 4, "moon": 5, "space": 3}[race_track_id]
	mat.set_shader_parameter("map_mode", mode)
	mat.set_shader_parameter("warp_a", WARP_A if warp_on else 0.0)
	mat.set_shader_parameter("warp_ph", Vector4(_wp[0], _wp[1], _wp[2], _wp[3]))
	mat.set_shader_parameter("warp_k", Vector2(_wp[4], _wp[5]))
	mat.set_shader_parameter("ol_on", outline_on)
	mat.set_shader_parameter("ol_a", Vector4(_ol[0], _ol[1], _ol[2], _ol[3]))
	mat.set_shader_parameter("ol_b", Vector4(_ol[4], 1.0 if map_id == "seaside" else 0.0, 0, 0))
	var oc := Color("6f9a72")
	if map_id == "dunes":
		oc = Color("cfae72")
	elif map_id == "ghost":
		oc = Color("2f2646")
	mat.set_shader_parameter("out_col", Vector3(oc.r, oc.g, oc.b))
	_ground_mat = mat
	g.material_override = mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if map_id == "race" and race_track_id == "space":
		g.free()   # out in space there is no ground at all
		return
	add_child(g)
	if map_id == "race" and race_track_id != "park":
		return     # no grassy hills or fence in the city, on the moon

	# rolling hills beyond the fence (visual only; the edge itself is a soft wall)
	var hill_cols := [Color("6f9a72"), Color("5e8a7a"), Color("86a87e"), Color("74965a")]
	if map_id == "dunes":
		hill_cols = [Color("d9bd86"), Color("cfae72"), Color("e3c993"), Color("c9a468")]
	elif map_id == "ghost":
		hill_cols = [Color("3a2d52"), Color("2f2646"), Color("453562"), Color("35294d")]
	if outline_on:
		_build_outline_edge(hill_cols)
		return
	var n := 44
	for i in n:
		var a := i * TAU / n + range_f(-0.05, 0.05)
		if map_id == "seaside" and cos(a) > 0.3:
			continue   # the sea is out that way
		var rr := HALF * 1.45 + range_f(0.0, 40.0)
		_hill(Vector3(cos(a) * rr, 0.0, sin(a) * rr), range_f(45.0, 75.0), pick(hill_cols))

	# low striped fence around the edge
	var e := HALF
	var red := _flat_mat(Color("e63946"))
	var white := _flat_mat(Color("ffffff"))
	if map_id == "ghost":   # a spooky fence: black and purple railings
		red = _flat_mat(Color("221a30"))
		white = _flat_mat(Color("5a3f86"))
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

func _hill(pos: Vector3, r: float, col: Color) -> void:
	var hill := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radial_segments = 16
	sm.rings = 8
	sm.radius = r
	sm.height = r * 2.0
	hill.mesh = sm
	hill.scale = Vector3(1.0, range_f(0.35, 0.7), 1.0)
	hill.position = pos
	var hm := StandardMaterial3D.new()
	hm.albedo_color = col
	hm.roughness = 0.9
	hill.material_override = hm
	hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hill)

## The organic edge: a striped fence along the outline, with a double row of
## hills behind it (and the corners of the old square filled with more hills).
func _build_outline_edge(hill_cols: Array) -> void:
	var poly := outline_polygon(240)
	var red := _flat_mat(Color("e63946"))
	var white := _flat_mat(Color("ffffff"))
	if map_id == "ghost":
		red = _flat_mat(Color("221a30"))
		white = _flat_mat(Color("5a3f86"))
	var n := poly.size()
	var k := 0
	for i in n:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		if map_id == "seaside" and (a.x > 200.0 or b.x > 200.0):
			continue
		var seg := b - a
		var len := seg.length()
		var mid := (a + b) * 0.5
		if len < 0.1:
			continue
		var pieces := maxi(1, int(round(len / 4.0)))
		for j in pieces:
			var c := a + seg * ((j + 0.5) / pieces)
			var bm := BoxMesh.new()
			bm.size = Vector3(len / pieces + 0.1, 1.0, 0.5)
			var mi := MeshInstance3D.new()
			mi.mesh = bm
			mi.material_override = red if k % 2 == 0 else white
			mi.position = Vector3(c.x, 0.5, c.y)
			mi.rotation.y = -atan2(seg.y, seg.x)
			add_child(mi)
			k += 1
	# hills: first a row hugging the outline, then fill outward to the old square
	var step := 8
	for i in range(0, n, step):
		var p: Vector2 = poly[i]
		if map_id == "seaside" and p.x > 200.0:
			continue
		var out := p.normalized()
		for row in 2:
			var rr := range_f(40.0, 70.0)
			var q := p + out * (rr * (0.8 + row * 1.0) + 6.0)
			if map_id == "seaside" and q.x > 230.0:
				continue
			_hill(Vector3(q.x, 0.0, q.y), rr, pick(hill_cols))

func _flat_mat(c: Color, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

# ------------------------------------------------------------------ roads

func _build_roads() -> void:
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
			if map_id == "ghost":
				_ghost_block(rect, ix, iz, r)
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
					elif ix == 4 and iz == 2: _water_park(rect)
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

# ------------------------------------------------------------------ ghost town

## The Ghost Town's dusky colour (multiplies every model's colours).
const GHOST_TINT := Color(0.84, 0.74, 0.96)
var ghost_props: Array = []   # {k: "pumpkin" | "grave", p: Vector2 (grid space), rot, s}

const GHOST_HOUSES := ["city-suburban/building-type-a", "city-suburban/building-type-c", "city-suburban/building-type-e",
	"city-suburban/building-type-h", "city-suburban/building-type-i", "city-suburban/building-type-k",
	"city-suburban/building-type-l", "city-suburban/building-type-o", "city-suburban/building-type-p"]
const GHOST_TREES := ["nature/tree_tall_dark", "nature/tree_default_dark", "nature/tree_detailed_dark", "nature/tree_fat_darkh"]

func _ghost_prop(k: String, p: Vector2, s := 1.0) -> void:
	ghost_props.append({"k": k, "p": p, "rot": range_f(0, TAU), "s": s})

## The middle of town is a village of crooked houses; around it graveyards,
## gloomy woods and more houses.
func _ghost_block(rect: Rect2, ix: int, iz: int, r: float) -> void:
	var c := rect.get_center()
	var village := (ix == 2 or ix == 3) and (iz == 2 or iz == 3)
	if village or r < 0.3:
		_ring_of(rect, GHOST_HOUSES, Vector2(8.0, 9.5), 17.0, 8.0, 11.0)
		for i in 7:
			var x := c.x + range_f(-18, 18)
			var z := c.y + range_f(-18, 18)
			if _blocked_raw(x, z, 3.0):
				continue
			if i < 3:
				_tree(x, z, GHOST_TREES, 6.5)
			else:
				_ghost_prop("pumpkin", Vector2(x, z), range_f(0.9, 1.6))
		# pumpkins on the doorsteps
		for k in 10:
			var p := Vector2(range_f(rect.position.x + 2, rect.end.x - 2), range_f(rect.position.y + 2, rect.end.y - 2))
			if minf(minf(p.x - rect.position.x, rect.end.x - p.x), minf(p.y - rect.position.y, rect.end.y - p.y)) < 5.5:
				_ghost_prop("pumpkin", p, range_f(0.8, 1.3))
	elif r < 0.65:
		_graveyard(rect)
	else:
		_haunted_wood(rect)

func _graveyard(rect: Rect2) -> void:
	var c := rect.get_center()
	# rows of gravestones with a few dead trees and a bench
	var gx := rect.position.x + 8.0
	var row := 0
	while gx < rect.end.x - 8.0:
		var gz := rect.position.y + 8.0
		while gz < rect.end.y - 8.0:
			if absf(gx - c.x) > 5.0 or absf(gz - c.y) > 5.0:
				if rng.randf() < 0.75:
					_ghost_prop("grave", Vector2(gx + range_f(-0.8, 0.8), gz + range_f(-0.8, 0.8)), 1.0 + rng.randf() * 0.4)
			gz += 6.5
		gx += 7.0
		row += 1
	for k in 5:
		var a := rng.randf() * TAU
		var d := range_f(10.0, 26.0)
		var p := c + Vector2(cos(a), sin(a)) * d
		if rect.has_point(p) and not _blocked_raw(p.x, p.y, 3.0):
			_tree(p.x, p.y, GHOST_TREES, 7.0)
	put("graveyard/bench", c.x, c.y + 4.0, PI, 2.9)
	for k in 4:
		_ghost_prop("pumpkin", Vector2(c.x + range_f(-6, 6), c.y + range_f(-6, 6)), range_f(0.9, 1.4))

func _haunted_wood(rect: Rect2) -> void:
	for i in 16:
		var x := range_f(rect.position.x + 3, rect.end.x - 3)
		var z := range_f(rect.position.y + 3, rect.end.y - 3)
		if _blocked_raw(x, z, 3.0):
			continue
		if rng.randf() < 0.8:
			_tree(x, z, GHOST_TREES, range_f(6.0, 8.5))
		else:
			put(pick(["nature/stump_oldTall", "nature/log_large"]), x, z, range_f(0, TAU), 5.0)
			circle(x, z, 0.9, "tree")
	for i in 8:
		var p := Vector2(range_f(rect.position.x + 3, rect.end.x - 3), range_f(rect.position.y + 3, rect.end.y - 3))
		if not _blocked_raw(p.x, p.y, 2.0):
			_ghost_prop("pumpkin", p, range_f(0.8, 1.4))
	for i in 10:
		put("nature/mushroom_red", range_f(rect.position.x, rect.end.x), range_f(rect.position.y, rect.end.y), range_f(0, TAU), 5.0)

func _ghost_outer() -> void:
	var inner: float = ROADS[-1] + ROAD_W * 0.5 + 4.0
	var placed := 0
	var tries := 0
	while placed < 110 and tries < 3000:
		tries += 1
		var x := range_f(-HALF + 4.0, HALF - 4.0)
		var z := range_f(-HALF + 4.0, HALF - 4.0)
		if absf(x) < inner and absf(z) < inner:
			continue
		if _blocked_raw(x, z, 3.5):
			continue
		var q := rng.randf()
		if q < 0.7:
			_tree(x, z, GHOST_TREES, range_f(6.0, 9.0))
		elif q < 0.85:
			_ghost_prop("grave", Vector2(x, z), range_f(1.0, 1.5))
		else:
			_ghost_prop("pumpkin", Vector2(x, z), range_f(1.0, 1.8))
		placed += 1

## Crooked houses: every building leans a little, each a different way.
func _ghost_crook() -> void:
	for i in recorded.size():
		var path: String = recorded[i][0]
		if not (path.begins_with("city-suburban/building-type") or path.begins_with("city-commercial/building")):
			continue
		var t: Transform3D = recorded[i][1]
		t.basis = t.basis * Basis(Vector3.RIGHT, range_f(-0.09, 0.09)) * Basis(Vector3.BACK, range_f(-0.09, 0.09))
		recorded[i][1] = t

## Pumpkins and gravestones, built in the bent world (one MultiMesh per kind).
func _build_ghost_props() -> void:
	var by_kind := {}
	for gp in ghost_props:
		var q := warp(gp.p)
		if on_road(q.x, q.y, 2.0) or _blocked_raw(q.x, q.y, 1.0 * gp.s):
			continue
		var kind: String = gp.k
		if kind == "grave":
			kind = "grave%d" % (rng.randi() % 2)
		if not by_kind.has(kind):
			by_kind[kind] = []
		var s: float = gp.s
		by_kind[kind].append(Transform3D(Basis(Vector3.UP, gp.rot) * Basis.from_scale(Vector3.ONE * s), Vector3(q.x, GROUND_LIFT, q.y)))
		if gp.k == "grave":
			circle(q.x, q.y, 0.7 * s, "rock")
		else:
			add_bump(q, 0.9 * s)   # a pumpkin is small enough to drive over
	for kind in by_kind:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = GhostProps.pumpkin() if kind == "pumpkin" else GhostProps.grave(int(kind.substr(5)))
		var xs: Array = by_kind[kind]
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.custom_aabb = AABB(Vector3(-HALF - 40, -2, -HALF - 40), Vector3(HALF * 2 + 80, 6, HALF * 2 + 80))
		add_child(mmi)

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

## The water park (Sunny Beach): a fenced block with a gate facing town, a big
## pool and a slide tower. The ride itself (lift, slides, splash) is built by
## WaterPark; here go the solid bits and the palms and loungers round the edge.
## Park space: x across, z from the gate (-) to the back (+), as in ThemePark.
const WP_POOL := Vector3(-15.0, 0.0, -7.0)   # x, (unused), z and the pool radius below
const WP_POOL_R := 11.0
const WP_TOWER := Vector2(22.0, 10.0)

func _water_park(rect: Rect2) -> void:
	var c := rect.get_center()
	var front := Vector2(-1, 0)
	var entrance := Vector2(rect.position.x + 1.5, c.y)
	var road_x: float = rect.position.x - 3.0 - ROAD_W * 0.5
	water_park = {"rect": rect, "center": c, "front": front, "entrance": entrance,
		"road_point": Vector2(road_x + 2.5, c.y + 4.0), "road_dir": Vector2(0, 1)}
	var back := -front
	var side := Vector2(back.y, -back.x)
	var to_plain := func(px: float, pz: float) -> Vector2: return c + side * px + back * pz
	# the pool and the slide tower are solid (kept through the collider rebuild)
	var pc: Vector2 = to_plain.call(WP_POOL.x, WP_POOL.z)
	circle(pc.x, pc.y, WP_POOL_R + 0.5, "water")
	water_areas.append({"c": pc, "r": WP_POOL_R})
	var tc: Vector2 = to_plain.call(WP_TOWER.x, WP_TOWER.y)
	circle(tc.x, tc.y, 3.5, "park")
	# palms, parasols and loungers round the edge, leaving the middle for the rides
	for k in 22:
		var t := float(k) / 22.0
		var p: Vector2
		var e := 2.5
		match k % 4:
			0: p = Vector2(lerpf(rect.position.x + e, rect.end.x - e, t), rect.position.y + e)
			1: p = Vector2(lerpf(rect.position.x + e, rect.end.x - e, t), rect.end.y - e)
			2: p = Vector2(rect.end.x - e, lerpf(rect.position.y + e, rect.end.y - e, t))
			_: p = Vector2(rect.position.x + e, lerpf(rect.position.y + e, rect.end.y - e, t))
		if absf(p.y - c.y) < 9.0 and p.x < c.x - 20.0:
			continue   # keep the gate clear
		if k % 3 == 0:
			put(pick(["city-commercial/detail-parasol-a", "city-commercial/detail-parasol-b"]), p.x, p.y, range_f(0, TAU), 12.0)
		else:
			put(pick(["pirate/palm-straight", "pirate/palm-bend"]), p.x, p.y, range_f(0, TAU), 2.0)
			circle(p.x, p.y, 1.1, "tree")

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
	if rect.size.x < 200.0:
		pm.subdivide_width = int(rect.size.x / 6.0)
		pm.subdivide_depth = int(rect.size.y / 6.0)
	else:
		w.set_meta("no_warp", true)   # the open sea: far enough out not to bend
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
	var pond_tries := 0
	while placed < 7 and pond_tries < 400:
		pond_tries += 1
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
	# keep road features off the hills
	slots = slots.filter(func(sp): return not _on_hill_road(Vector2(sp.x, sp.z), 10.0))
	# keep them inside the organic outline, with room for the fuel stations' canopies
	slots = slots.filter(func(sp): return not edge_out(warp(Vector2(sp.x, sp.z)), 25.0))
	# keep the road in front of the theme park gate clear
	if not theme_park.is_empty():
		slots = slots.filter(func(sp): return Vector2(sp.x, sp.z).distance_to(theme_park.road_point) > 25.0)
	if not water_park.is_empty():
		slots = slots.filter(func(sp): return Vector2(sp.x, sp.z).distance_to(water_park.road_point) > 25.0)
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
	if map_id == "sea" or map_id == "wetland":
		for _i in 400:
			var p := Vector2(range_f(-HALF + 15, HALF - 15), range_f(-HALF + 15, HALF - 15))
			if p.length() < 15.0 or blocked(p.x, p.y, 3.0) or _near_any(p, avoid, 30.0):
				continue
			return p
		return Vector2(40, 40)
	for _i in 400:
		var p: Vector2
		if rng.randf() < 0.7:
			var r: float = pick(ROADS)
			var t := range_f(ROADS[0], ROADS[-1])
			p = Vector2(r, t) if rng.randf() < 0.5 else Vector2(t, r)
			if _hill_plain(p) > 0.0:
				continue
			p = warp(p)
		else:
			p = Vector2(range_f(-HALF + 10, HALF - 10), range_f(-HALF + 10, HALF - 10))
		if absf(p.x) < 15.0 and absf(p.y) < 15.0:
			continue
		if blocked(p.x, p.y, 3.0) or _near_any(p, avoid, 30.0):
			continue
		return p
	return warp(Vector2(ROADS[1], range_f(-200, 200)))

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
	if outline_on and edge_out(Vector2(x, z), r):
		return true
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
	if _warp_ready:
		return warp(_road_door_plain(unwarp(p)))
	return _road_door_plain(p)

func _road_door_plain(p: Vector2) -> Vector2:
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
	if path.begins_with("watercraft/ship") or path.begins_with("watercraft/boat"):
		return "ship"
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
		# the lamp hangs at the far end of the arm, at the very top of the pole (model units)
		var head := t * Vector3(lb.get_center().x, lb.end.y - 0.03, lb.position.z + 0.04)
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
		"ship":
			# a row of circles along the hull, so long ships are solid end to end
			var along_x := fp.size.x > fp.size.y
			var rad := minf(fp.size.x, fp.size.y) * 0.45
			var lo: float = (fp.position.x if along_x else fp.position.y) + rad
			var hi: float = (fp.end.x if along_x else fp.end.y) - rad
			var mid := fp.get_center()
			var u := lo
			while true:
				var local := Vector2(u, mid.y) if along_x else Vector2(mid.x, u)
				var c := xf * local
				circle(c.x, c.y, rad, "rock")
				if u >= hi:
					break
				u = minf(u + rad, hi)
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
				var q := Vector2(t + range_f(-2, 2), r + off) if rng.randf() < 0.5 else Vector2(r + off, t + range_f(-2, 2))
				q = warp(q)
				_try_push(pick(town), q.x, q.y)
			t += 9.0
	for i in 10:
		var r: float = pick(ROADS)
		var t := range_f(ROADS[0] + 15.0, ROADS[-1] - 15.0)
		var along_x := rng.randf() < 0.5
		var side: float = (ROAD_W * 0.5 - 1.6) * (1.0 if rng.randf() < 0.5 else -1.0)
		for k in 4:
			var key := "city-roads/construction-barrier" if k == 1 else "city-roads/construction-cone"
			var a := t + k * 2.6
			var q := Vector2(a, r + side) if along_x else Vector2(r + side, a)
			var d := warp_dir(q, Vector2(1, 0) if along_x else Vector2(0, 1))
			q = warp(q)
			_try_push(key, q.x, q.y, atan2(-d.y, d.x))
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
	if _blocked_raw(x, z, 1.6) or ground_y(x, z) > 0.05 or _near_pothole(Vector2(x, z), 2.5):
		return
	for p in pushables:
		if (p.pos as Vector2).distance_to(Vector2(x, z)) < 2.5:
			return
	if map_id != "sea" and key != "city-roads/construction-cone" and key != "city-roads/construction-barrier" and on_road(x, z, -1.0):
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
		"town":
			var q := unwarp(Vector2(x, z)) if _warp_ready else Vector2(x, z)
			return GameData.zone_at(q.x, q.y)
		"seaside", "sea": return GameData.Zone.BEACH
		"wetland": return GameData.Zone.FARM
		"dunes": return GameData.Zone.SAFARI
		"ghost": return GameData.Zone.TOWN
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
	if map_id == "ghost":
		small = ["nature/grass_large", "nature/grass_leafsLarge", "nature/mushroom_red", "nature/plant_bush", "nature/flower_purpleA"]
	var placed := 0
	var tries := 0
	while placed < n and tries < n * 6:
		tries += 1
		var p := Vector2(range_f(-HALF + 6, HALF - 6), range_f(-HALF + 6, HALF - 6))
		if on_road(p.x, p.y, 1.5) or _blocked_raw_grid(p.x, p.y, 1.5) or ground_y(p.x, p.y) > 0.0:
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

# ------------------------------------------------------------------ organic roads
## The open-world maps are laid out on a square grid, then everything (roads,
## houses, trees, ponds...) is bent by one smooth wobble, so the roads curve
## gently and no crossing is square. Run maps are not bent.
const WARP_A := 8.0
var warp_on := false
var _warp_ready := false     # true once bent: lookups like on_road() unbend first
var _warp_phase := 0.0
## Bend shape: four phases and two wavelength stretches.
var _wp := [0.0, 0.0, 0.0, 0.0, 1.0, 1.0]

## Seed 7 is the original layout; any other seed gives a fresh set of curves.
func _set_warp(seed_value: int) -> void:
	if seed_value == 7:
		var ph: float = {"town": 0.0, "seaside": 1.7, "dunes": 3.1, "ghost": 5.2}.get(map_id, 0.0)
		_wp = [ph, ph * 2.0, ph * 1.5, ph, 1.0, 1.0]
		return
	var r := RandomNumberGenerator.new()
	r.seed = seed_value * 31 + 1
	_wp = [r.randf() * TAU, r.randf() * TAU, r.randf() * TAU, r.randf() * TAU, r.randf_range(0.8, 1.2), r.randf_range(0.8, 1.2)]
var _child_mark := 0

# ------------------------------------------------------------------ organic outline
## The open maps used to end in a square fence. Now the playable land has a
## rounded, wobbly outline (a different one per map and per new layout): the
## fence, the hills, the ground colour, the car's edge-of-world wall and the
## mini-map all follow it. It is always inside the old square.
var outline_on := false
## n (squareness), amp (how deep the dents go), then three wobble phases
var _ol := [3.4, 0.1, 0.0, 0.0, 0.0]
var _ground_mat: ShaderMaterial

func _set_outline(seed_value: int) -> void:
	outline_on = true
	var r := RandomNumberGenerator.new()
	if seed_value == 7:
		r.seed = 9100 + map_id.hash() % 1000
	else:
		r.seed = seed_value * 57 + 13
	_ol = [r.randf_range(2.1, 3.3), r.randf_range(0.14, 0.3), r.randf() * TAU, r.randf() * TAU, r.randf() * TAU]

## How far p is towards the edge: 1.0 on the outline, below 1 inside.
func edge_f(x: float, z: float) -> float:
	if not outline_on:
		return maxf(absf(x), absf(z)) / HALF
	var ax := absf(x) / HALF
	var az := absf(z) / HALF
	if map_id == "seaside" and x > 0.0:
		ax *= 0.3   # the sea side is open water, not an edge
	var n: float = _ol[0]
	var d := pow(pow(ax, n) + pow(az, n), 1.0 / n)
	var a := atan2(z, x)
	var s := sin(2.0 * a + _ol[2]) * 0.4 + sin(3.0 * a + _ol[3]) * 0.4 + sin(5.0 * a + _ol[4]) * 0.2
	return d / (1.0 - float(_ol[1]) * (0.5 + 0.5 * s))

## True when p is beyond the outline, less a margin.
func edge_out(p: Vector2, margin := 0.0) -> bool:
	if not outline_on:
		return false
	if edge_f(p.x, p.y) <= 1.0 - margin / maxf(p.length(), 60.0):
		return false
	return true

## Pulls p back inside the outline, r short of it.
func clamp_to_edge(p: Vector2, r: float) -> Vector2:
	if not outline_on:
		var e := HALF - r
		return Vector2(clampf(p.x, -e, e), clampf(p.y, -e, e))
	if not edge_out(p, r):
		return p
	var f := edge_f(p.x, p.y)
	var target := 1.0 - r / maxf(p.length(), 60.0)
	return p * (target / f)

## The outline as a polygon (n points, counter-clockwise from +x), and the
## square corner beyond each of them. Used by the mini-map.
func outline_polygon(n := 96) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		var d := Vector2(cos(a), sin(a))
		var lo := 0.0
		var hi := HALF * 1.5
		for _k in 14:
			var mid := (lo + hi) * 0.5
			if edge_f(d.x * mid, d.y * mid) > 1.0:
				hi = mid
			else:
				lo = mid
		out.append(d * minf(lo, HALF / maxf(absf(d.x), absf(d.y))))
	return out


## How far the grid point p moves when the world is bent.
func warp_d(p: Vector2) -> Vector2:
	if not warp_on:
		return Vector2.ZERO
	var w := _wp
	var dx := 0.62 * sin(p.y * 0.026 * w[4] + 1.3 + w[0]) + 0.38 * sin(p.y * 0.049 * w[5] + p.x * 0.012 + 4.0 + w[1])
	var dz := 0.62 * sin(p.x * 0.029 * w[4] + 0.4 + w[2]) + 0.38 * sin(p.x * 0.044 * w[5] - p.y * 0.014 + 2.2 + w[3])
	# fade out at the edge, so the fence (and the sea shore) stay put
	var wx := clampf((HALF - 8.0 - absf(p.x)) / 45.0, 0.0, 1.0)
	var wz := clampf((HALF - 8.0 - absf(p.y)) / 45.0, 0.0, 1.0)
	if map_id == "seaside" and p.x > 0.0:
		wx = minf(wx, clampf((252.0 - p.x) / 16.0, 0.0, 1.0))
	return Vector2(dx * wx, dz * wz) * WARP_A

## Grid space -> the bent world.
func warp(p: Vector2) -> Vector2:
	return p + warp_d(p)

## The bent world -> grid space.
func unwarp(p: Vector2) -> Vector2:
	if not warp_on:
		return p
	var q := p
	for i in 6:
		q = p - warp_d(q)
	return q

## A direction d at grid point p, after bending.
func warp_dir(p: Vector2, d: Vector2) -> Vector2:
	d = d.normalized()
	return (warp(p + d) - warp(p - d)).normalized()

func _warp_xform(t: Transform3D) -> Transform3D:
	var p := Vector2(t.origin.x, t.origin.z)
	var xa := Vector2(t.basis.x.x, t.basis.x.z)
	if xa.length() < 1e-4:
		xa = Vector2(1, 0)
	var nd := warp_dir(p, xa)
	var delta := atan2(-nd.y, nd.x) - atan2(-xa.y, xa.x)
	var q := warp(p)
	return Transform3D(Basis(Vector3.UP, delta) * t.basis, Vector3(q.x, t.origin.y, q.y))

func _warp_spot(sp: Dictionary) -> void:
	var p := Vector2(sp.x, sp.z)
	var q := warp(p)
	sp.x = q.x
	sp.z = q.y
	if sp.has("dx"):
		var d := warp_dir(p, Vector2(sp.dx, sp.dz))
		sp.dx = d.x
		sp.dz = d.y

## A mesh placed in grid space, rebuilt vertex by vertex in the bent world.
func _warp_mesh_instance(mi: MeshInstance3D) -> void:
	var src: Mesh = mi.mesh
	if src == null:
		return
	var xf := mi.transform
	var nb := xf.basis.inverse().transposed()
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			var v: Vector3 = xf * verts[i]
			var w := warp(Vector2(v.x, v.z))
			verts[i] = Vector3(w.x, v.y, w.y)
		arr[Mesh.ARRAY_VERTEX] = verts
		var norms = arr[Mesh.ARRAY_NORMAL]
		if norms is PackedVector3Array:
			var nn: PackedVector3Array = norms
			for i in nn.size():
				nn[i] = (nb * nn[i]).normalized()
			arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mi.mesh = out
	mi.transform = Transform3D.IDENTITY

## Bends everything that was laid out on the grid.
func _bend_world() -> void:
	for i in recorded.size():
		recorded[i][1] = _warp_xform(recorded[i][1])
	var keep := []
	for c in colliders:
		if not c.kind in ["water", "wash", "park"]:
			continue
		var cc := warp(Vector2(c.cx(), c.cz()))
		var w: float = c.x1 - c.x0
		var h: float = c.z1 - c.z0
		if c.r > 0.0:
			keep.append(Collider.circle(cc.x, cc.y, c.r, c.kind))
		elif w > 14.0 and w < 200.0 and h > 14.0:
			# a big pond box: bent, it's no longer a box, so fill it with circles
			var x: float = c.x0 + 3.0
			while x <= c.x1 - 2.9:
				var z: float = c.z0 + 3.0
				while z <= c.z1 - 2.9:
					var q := warp(Vector2(x, z))
					keep.append(Collider.circle(q.x, q.y, 3.6, c.kind))
					z += 4.5
				x += 4.5
		else:
			var dd := cc - Vector2(c.cx(), c.cz())
			keep.append(Collider.box(c.x0 + dd.x, c.z0 + dd.y, c.x1 + dd.x, c.z1 + dd.y, c.kind))
	colliders = keep
	for sp in ramps: _warp_spot(sp)
	for sp in boosters: _warp_spot(sp)
	for sp in puddles: _warp_spot(sp)
	if not car_wash.is_empty():
		_warp_spot(car_wash)
	for ap in animal_paths:
		ap.a = warp(ap.a)
		ap.b = warp(ap.b)
	for i in heart_spots.size():
		heart_spots[i] = warp(heart_spots[i])
	for i in balloon_spots.size():
		balloon_spots[i] = warp(balloon_spots[i])
	for wd in wanderers:
		var home: Rect2 = wd.home
		home.position += warp_d(home.get_center())
		wd.home = home
	for tp in [theme_park, water_park]:
		if tp.is_empty():
			continue
		tp.plain_center = tp.center
		tp.plain_front = tp.front
		tp.road_dir = warp_dir(tp.road_point, tp.road_dir)
		tp.front = warp_dir(tp.entrance, tp.front)
		tp.center = warp(tp.center)
		tp.entrance = warp(tp.entrance)
		tp.road_point = warp(tp.road_point)
	if not depot.is_empty():
		depot.dir = warp_dir(depot.p, depot.dir)
		depot.p = warp(depot.p)
	for st in fuel_stations:
		st.dir = warp_dir(st.p, st.dir)
		st.p = warp(st.p)
	for i in water_areas.size():
		var wa = water_areas[i]
		if wa is Rect2:
			var r2: Rect2 = wa
			r2.position += warp_d(r2.get_center())
			water_areas[i] = r2
		else:
			wa.c = warp(wa.c)
	for i in range(_child_mark, get_child_count()):
		var ch := get_child(i)
		if ch is MeshInstance3D and not ch.has_meta("no_warp"):
			_warp_mesh_instance(ch)
	start_dir = warp_dir(Vector2(0, -4), Vector2(0, 1))
	start_pos = warp(Vector2(0, -4))
	_warp_ready = true

## Drops everything that ended up beyond the outline (after bending).
func _trim_to_outline() -> void:
	recorded = recorded.filter(func(r):
		var t: Transform3D = r[1]
		return not edge_out(Vector2(t.origin.x, t.origin.z), 1.0))
	ramps = ramps.filter(func(o): return not edge_out(Vector2(o.x, o.z), 6.0))
	boosters = boosters.filter(func(o): return not edge_out(Vector2(o.x, o.z), 6.0))
	puddles = puddles.filter(func(o): return not edge_out(Vector2(o.x, o.z), 6.0))
	animal_paths = animal_paths.filter(func(o): return not edge_out(o.a, 6.0) and not edge_out(o.b, 6.0))
	fuel_stations = fuel_stations.filter(func(o): return not edge_out(o.p, 8.0))
	wanderers = wanderers.filter(func(o): return not edge_out((o.home as Rect2).get_center(), 12.0))
	heart_spots = heart_spots.filter(func(p): return not edge_out(p, 6.0))
	balloon_spots = balloon_spots.filter(func(p): return not edge_out(p, 6.0))
	colliders = colliders.filter(func(c): return c.kind == "water" or not edge_out(Vector2(c.cx(), c.cz()), 0.0))

# ------------------------------------------------------------------ road hills & potholes

const HILL_SKIRT := 3.5      # the grassy slope beside a raised road
const WALK := 1.5            # pavement each side of the road

## Picks some road stretches outside town that rise and fall (in grid space).
func _choose_hills() -> void:
	var segs := []
	for r in ROADS:
		for k in ROADS.size() - 1:
			var a: float = ROADS[k]
			var b: float = ROADS[k + 1]
			if absf(r) <= 80.0 and absf(a) <= 80.0 and absf(b) <= 80.0:
				continue   # the town middle stays flat (street lamps, benches)
			for v in [false, true]:
				segs.append({"r": r, "v": v, "a": a, "b": b})
	for i in range(segs.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = segs[i]; segs[i] = segs[j]; segs[j] = tmp
	var used := {}
	for sg in segs:
		if hills.size() >= 10:
			break
		# not two hills on the same road next to each other
		var key := "%s|%d" % [sg.v, int(sg.r)]
		var near := false
		for o in used.get(key, []):
			if absf(o - sg.a) < 100.0:
				near = true
		if near:
			continue
		used[key] = used.get(key, []) + [sg.a]
		var a: float = sg.a + ROAD_W * 0.5 + 6.0
		var b: float = sg.b - ROAD_W * 0.5 - 6.0
		var hl := {"r": sg.r, "v": sg.v, "a": a, "b": b, "n": 1 if rng.randf() < 0.5 else 2,
			"h": range_f(1.4, 2.0)}
		hills.append(hl)
		# keep trees and things off the slopes (thrown away before the real colliders)
		var w := ROAD_W * 0.5 + WALK + HILL_SKIRT + 1.0
		if sg.v:
			box(sg.r - w, a, sg.r + w, b, "hill")
		else:
			box(a, sg.r - w, b, sg.r + w, "hill")

## Height of the ground at grid point q (road hills and their slopes).
func _hill_plain(q: Vector2) -> float:
	for hl in hills:
		var along: float = q.y if hl.v else q.x
		var across: float = absf((q.x if hl.v else q.y) - hl.r)
		if along <= hl.a or along >= hl.b:
			continue
		var top := ROAD_W * 0.5 + WALK
		if across > top + HILL_SKIRT:
			continue
		var t: float = (along - hl.a) / (hl.b - hl.a)
		var s := sin(PI * t * float(hl.n))
		var h: float = hl.h * s * s
		if across > top:
			var k := 1.0 - (across - top) / HILL_SKIRT
			h *= k * k * (3.0 - 2.0 * k)
		return h
	return 0.0

## Height of the ground under (x, z) in the world (0 except on road hills).
func ground_y(x: float, z: float) -> float:
	if hills.is_empty():
		return 0.0
	return _hill_plain(unwarp(Vector2(x, z)) if _warp_ready else Vector2(x, z))

## True when grid point q is on (or within margin of) a hilly stretch of road.
func _on_hill_road(q: Vector2, margin: float) -> bool:
	for hl in hills:
		var along: float = q.y if hl.v else q.x
		var across: float = absf((q.x if hl.v else q.y) - hl.r)
		if along > hl.a - margin and along < hl.b + margin and across < ROAD_W * 0.5 + WALK + HILL_SKIRT:
			return true
	return false

## Potholes (and a few speed bumps in town) on flat bits of road, in grid space.
var _plain_potholes: Array = []
var _plain_bumps: Array = []

func _choose_potholes() -> void:
	var tries := 0
	while _plain_potholes.size() < 26 and tries < 2000:
		tries += 1
		var r: float = pick(ROADS)
		var k := rng.randi() % (ROADS.size() - 1)
		var a: float = ROADS[k]
		# between the feature spots (a quarter, half and three quarters along)
		var f: float = pick([0.13, 0.37, 0.63, 0.87]) + range_f(-0.03, 0.03)
		var along: float = a + 80.0 * f
		var across := range_f(1.2, 3.2) * (1.0 if rng.randf() < 0.5 else -1.0)
		var v := rng.randf() < 0.5
		var q := Vector2(r + across, along) if v else Vector2(along, r + across)
		if _on_hill_road(q, 4.0) or absf(q.x) < 20.0 and absf(q.y) < 20.0:
			continue
		var close := false
		for o in _plain_potholes:
			if (o as Vector2).distance_to(q) < 30.0:
				close = true
		if close:
			continue
		_plain_potholes.append(q)
	# speed bumps on the town roads
	for r in [-80.0, 0.0, 80.0]:
		for along in [-40.0 + 10.0, 40.0 - 10.0]:
			if rng.randf() < 0.55:
				var v := rng.randf() < 0.5
				_plain_bumps.append({"p": Vector2(r, along) if v else Vector2(along, r), "v": v})

func _near_pothole(p: Vector2, d: float) -> bool:
	for q in potholes:
		if (q as Vector2).distance_to(p) < d:
			return true
	return false

## Dark patches with a crumbly rim; driving over one gives a little bump.
func _build_potholes() -> void:
	if _plain_potholes.is_empty() and _plain_bumps.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color("3b3a3f")
	var rim := Color("8d8a86")
	for q in _plain_potholes:
		var c := warp(q)
		potholes.append(c)
		var n := 11
		var radii := []
		for i in n:
			radii.append(range_f(0.75, 1.25))
		var sx := range_f(1.0, 1.5)
		var rot := range_f(0, TAU)
		for i in n:
			var a0 := rot + i * TAU / n
			var a1 := rot + (i + 1) * TAU / n
			var r0: float = radii[i]
			var r1: float = radii[(i + 1) % n]
			var p0 := c + Vector2(cos(a0) * sx, sin(a0)) * r0
			var p1 := c + Vector2(cos(a1) * sx, sin(a1)) * r1
			var o0 := c + Vector2(cos(a0) * sx, sin(a0)) * (r0 + 0.28)
			var o1 := c + Vector2(cos(a1) * sx, sin(a1)) * (r1 + 0.28)
			_tri(st, Vector3(c.x, 0.12, c.y), Vector3(p1.x, 0.12, p1.y), Vector3(p0.x, 0.12, p0.y), dark)
			_tri(st, Vector3(p0.x, 0.115, p0.y), Vector3(p1.x, 0.115, p1.y), Vector3(o1.x, 0.115, o1.y), rim)
			_tri(st, Vector3(p0.x, 0.115, p0.y), Vector3(o1.x, 0.115, o1.y), Vector3(o0.x, 0.115, o0.y), rim)
		add_bump(c, 1.1)
	# speed bumps: striped humps right across the road
	var yel := Color("f2c14e")
	var blk := Color("2f2f36")
	for sb in _plain_bumps:
		var q: Vector2 = sb.p
		var along := Vector2(0, 1) if sb.v else Vector2(1, 0)
		var across := Vector2(1, 0) if sb.v else Vector2(0, 1)
		var c := warp(q)
		var dir := warp_dir(q, along)
		speed_bumps.append({"p": c, "dir": dir})
		var steps := 10
		for k in steps:
			var w0 := -ROAD_W * 0.5 + ROAD_W * k / steps
			var w1 := -ROAD_W * 0.5 + ROAD_W * (k + 1) / steps
			var col := yel if k % 2 == 0 else blk
			# a rounded hump: 5 slats from front to back
			for j in 5:
				var u0 := -0.7 + 1.4 * j / 5.0
				var u1 := -0.7 + 1.4 * (j + 1) / 5.0
				var y0 := 0.1 + 0.16 * cos(u0 / 0.7 * PI * 0.5)
				var y1 := 0.1 + 0.16 * cos(u1 / 0.7 * PI * 0.5)
				var a := warp(q + across * w0 + along * u0)
				var b := warp(q + across * w1 + along * u0)
				var cc := warp(q + across * w1 + along * u1)
				var d := warp(q + across * w0 + along * u1)
				_quad_up(st, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(cc.x, y1, cc.y), Vector3(d.x, y1, d.y), col)
		for k in 5:
			var pp := warp(q + across * (-ROAD_W * 0.4 + ROAD_W * 0.8 * k / 4.0))
			add_bump(pp, 1.0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## A triangle whose face points up (vertices in any order).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).y > 0.0:
		var t := b; b = c; c = t
	for v in [a, b, c]:
		st.set_color(col)
		st.add_vertex(v)

func _quad_up(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)

# ------------------------------------------------------------------ road surfaces

## Asphalt, pavements, painted lines and the slopes beside road hills, all built
## along the bent grid (so they follow the same curves as everything else).
func _build_road_surfaces() -> void:
	var lo: float = ROADS[0]
	var hi: float = ROADS[-1]
	var hw := ROAD_W * 0.5
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walk := SurfaceTool.new()
	walk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slope := SurfaceTool.new()
	slope.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(0.95, 0.95, 0.92)
	for r in ROADS:
		for v in [false, true]:
			_strip(road, r, v, lo - hw, hi + hw, -hw, hw, 0.06, Color.WHITE)
			_strip(walk, r, v, lo - hw - WALK, hi + hw + WALK, -hw - WALK, hw + WALK, 0.03, Color.WHITE)
			var line := PackedVector2Array()
			var t := lo
			while t <= hi + 0.1:
				var wq := warp(Vector2(r, t) if v else Vector2(t, r))
				if edge_out(wq, 1.0):
					if line.size() > 1:
						road_lines.append(line)
					line = PackedVector2Array()
				else:
					line.append(wq)
				t += 8.0
			if line.size() > 1:
				road_lines.append(line)
			# painted lines, left out at the crossings
			var k := 0
			for seg in ROADS.size() - 1:
				var a: float = ROADS[seg] + hw + 2.0
				var b: float = ROADS[seg + 1] - hw - 2.0
				var d := a
				while d < b - 0.5:
					var e := minf(d + 3.0, b)
					_strip(paint, r, v, d, e, -0.13, 0.13, 0.09, white)
					d += 6.0
				for side in [-1.0, 1.0]:
					_strip(paint, r, v, a, b, side * (hw - 0.55) - 0.1, side * (hw - 0.55) + 0.1, 0.09, white)
				k += 1
	for hl in hills:
		for side in [-1.0, 1.0]:
			var i0: float = side * (hw + WALK)
			var i1: float = side * (hw + WALK + HILL_SKIRT)
			_strip(slope, hl.r, hl.v, hl.a, hl.b, minf(i0, i1), maxf(i0, i1), 0.03, Color.WHITE, 3, true)
	var walk_col := Color("d8c9a6") if map_id == "dunes" else (Color("8d849f") if map_id == "ghost" else Color("cfcac0"))
	_add_surface(walk, _surface_mat(walk_col, 0.03))
	_add_surface(road, _surface_mat(Color("7a7a86") if map_id == "ghost" else Color("6e6f78"), 0.18))
	_add_surface(paint, _surface_mat(Color.WHITE, 0.0, true))
	_add_surface(slope, _surface_mat(Color.WHITE, 0.0, true))

## Roughly the grass colour at grid point q (same lands as ground.gdshader).
func _ground_col(q: Vector2) -> Color:
	var c: Color
	match map_id:
		"dunes":
			c = Color(0.86, 0.75, 0.53)
		"ghost":
			c = Color(0.16, 0.15, 0.23)
		"seaside":
			c = Color(0.50, 0.68, 0.44).lerp(Color(0.89, 0.81, 0.62), smoothstep(150.0, 235.0, q.x))
		_:
			match GameData.zone_at(q.x, q.y):
				GameData.Zone.TOWN: c = Color(0.50, 0.68, 0.46)
				GameData.Zone.CANDY: c = Color(0.86, 0.66, 0.73)
				GameData.Zone.SAFARI: c = Color(0.74, 0.72, 0.47)
				GameData.Zone.FARM: c = Color(0.54, 0.68, 0.40)
				_: c = Color(0.88, 0.79, 0.60)
			c = c.srgb_to_linear()   # the town lands are sRGB colours in the shader
	return c * 0.97

## A strip along road r (v: runs along z), from along a to b and across c0 to c1,
## at height y above the ground (road hills lift it).
func _strip(st: SurfaceTool, r: float, v: bool, a: float, b: float, c0: float, c1: float, y: float, col: Color, across_steps := 1, ground := false) -> void:
	var step := 2.0
	var n := maxi(1, ceili((b - a) / step))
	var rows := []
	for i in n + 1:
		var t := lerpf(a, b, float(i) / n)
		var row := []
		for j in across_steps + 1:
			var c := lerpf(c0, c1, float(j) / across_steps)
			var q := Vector2(r + c, t) if v else Vector2(t, r + c)
			var w := warp(q)
			row.append([Vector3(w.x, y + _hill_plain(q), w.y), _ground_col(q) if ground else col])
		rows.append(row)
	for i in n:
		for j in across_steps:
			var p00: Vector3 = rows[i][j][0]
			var p01: Vector3 = rows[i][j + 1][0]
			var p10: Vector3 = rows[i + 1][j][0]
			var p11: Vector3 = rows[i + 1][j + 1][0]
			if outline_on and (edge_out(Vector2(p00.x, p00.z), 1.0) or edge_out(Vector2(p11.x, p11.z), 1.0) or edge_out(Vector2(p01.x, p01.z), 1.0) or edge_out(Vector2(p10.x, p10.z), 1.0)):
				continue
			if ground:
				# per-corner colours (the grass changes from land to land)
				var cs := [rows[i][j][1], rows[i][j + 1][1], rows[i + 1][j + 1][1], rows[i + 1][j][1]]
				var ps := [p00, p01, p11, p10]
				for tri in [[0, 1, 2], [0, 2, 3]]:
					var a3: Vector3 = ps[tri[0]]
					var b3: Vector3 = ps[tri[1]]
					var c3: Vector3 = ps[tri[2]]
					var order: Array = tri if (b3 - a3).cross(c3 - a3).y <= 0.0 else [tri[0], tri[2], tri[1]]
					for k in order:
						st.set_color(cs[k])
						st.add_vertex(ps[k])
			else:
				_quad_up(st, p00, p01, p11, p10, col)

func _surface_mat(col: Color, wet_k: float, vcol := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/road.gdshader")
	m.set_shader_parameter("base", col)
	m.set_shader_parameter("grain", wet_k)
	m.set_shader_parameter("use_vcol", vcol)
	return m

func _add_surface(st: SurfaceTool, m: Material) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
