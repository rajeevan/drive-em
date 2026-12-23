class_name WetlandWorld
extends RefCounted
## Builds the Wetland map: a soft, storybook marsh to ride a horse through.
## Wooden boardwalks wind from the start to thatched cottages, shallow ponds
## are full of lily pads and frogs, reeds and cattails grow thick around
## them, and low jumps (hurdles, hay bales, crates, fences) wait in the
## meadows for the jump button. Colours are muted and warm.

const START_CLEAR := 14.0
const PLANK_LEN := 3.2

var world: World
var rng: RandomNumberGenerator
var _cottages: Array = []   # {p: Vector2, yaw, door: Vector2}
var _mats := {}
var _pads := []
var _pad_cols := []
var _blooms := []
var _bloom_cols := []

func build(w: World) -> void:
	world = w
	rng = w.rng
	_ground()
	_pick_cottages()
	_boardwalks()
	_ponds()
	for c in _cottages:
		_cottage(c)
	_lilies()
	_trees_and_rocks()
	_reeds()
	_jumps()
	_boosters()
	_flowers()
	for r in world.recorded:
		world._place(r[0], r[1], r[2])
	world._build_pickup_spots()
	world.start_pos = Vector2(0, -4)
	world.start_dir = Vector2(0, 1)

# ------------------------------------------------------------------ helpers

func _m(c: Color, rough := 1.0) -> StandardMaterial3D:
	var key := "%s|%s" % [c.to_html(), rough]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic_specular = 0.15
		_mats[key] = m
	return _mats[key]

func _glow(c: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m

func _node(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, parent: Node = null, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else world).add_child(mi)
	return mi

func _box_mesh(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

func _cyl_mesh(top: float, bottom: float, h: float, seg := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	return c

## Lots of copies of one mesh: transforms (and optional colours) for each.
func _multi(mesh: Mesh, mat: Material, xf: Array, cols: Array = [], shadow := false) -> void:
	if xf.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		if not cols.is_empty():
			mm.set_instance_color(i, cols[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)

func _vcol_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	return m

func _free(p: Vector2, clear: float) -> bool:
	if p.length() < START_CLEAR + clear:
		return false
	if absf(p.x) > World.HALF - 14.0 or absf(p.y) > World.HALF - 14.0:
		return false
	return not world._blocked_raw(p.x, p.y, clear) and world.pond_at(p.x, p.y, clear) == -1 and dist_to_boardwalk(p) > 3.0 + clear * 0.5

func dist_to_boardwalk(p: Vector2) -> float:
	var best := INF
	for bw in world.boardwalks:
		var pts: PackedVector2Array = bw
		var i := 0
		while i < pts.size():
			best = minf(best, p.distance_to(pts[i]))
			i += 3
	return best

# ------------------------------------------------------------------ ground

func _ground() -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(World.HALF * 2.0 + 260.0, World.HALF * 2.0 + 260.0)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	g.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/wetland_ground.gdshader")
	g.material_override = mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(g)
	# a soft ring of misty hills and trees far away
	for i in 30:
		var a := i * TAU / 30.0 + world.range_f(-0.06, 0.06)
		var rr := World.HALF * 1.75 + world.range_f(0.0, 90.0)
		var hill := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r := world.range_f(45.0, 90.0)
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 16
		sm.rings = 8
		hill.mesh = sm
		hill.scale = Vector3(1.0, world.range_f(0.25, 0.5), 1.0)
		hill.position = Vector3(cos(a) * rr, -4.0, sin(a) * rr)
		hill.material_override = _m(world.pick([Color("8c9a6a"), Color("9aa57a"), Color("7f8f62")]))
		hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(hill)
	# the land's own edge: a fence and a close row of hills along the organic outline
	world._build_outline_edge([Color("8c9a6a"), Color("9aa57a"), Color("7f8f62")])

# ------------------------------------------------------------------ cottages and boardwalks

func _pick_cottages() -> void:
	var dirs := [world.range_f(-2.6, -1.9), world.range_f(0.4, 1.0), world.range_f(2.1, 2.9)]   # angles from +z
	var dists := [world.range_f(120.0, 160.0), world.range_f(150.0, 200.0), world.range_f(110.0, 170.0)]
	for i in 3:
		var a: float = dirs[i]
		var p := Vector2(sin(a), cos(a)) * float(dists[i])
		var to_start := (Vector2(0, 8) - p).normalized()
		_cottages.append({"p": p, "yaw": atan2(to_start.x, to_start.y), "door": p + to_start * 4.2})

func _bezier(a: Vector2, b: Vector2, c: Vector2, d: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t

## A smooth path through control points, resampled every `step` metres.
func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, step := 0.55) -> PackedVector2Array:
	var dense := PackedVector2Array()
	for i in 401:
		dense.append(_bezier(a, b, c, d, i / 400.0))
	var out := PackedVector2Array([dense[0]])
	var acc := 0.0
	for i in range(1, dense.size()):
		acc += dense[i].distance_to(dense[i - 1])
		if acc >= step:
			out.append(dense[i])
			acc = 0.0
	return out

func _boardwalks() -> void:
	var start := Vector2(0, 10)
	for i in _cottages.size():
		var c: Dictionary = _cottages[i]
		var door: Vector2 = c.door
		var side := Vector2(-(door - start).y, (door - start).x).normalized() * world.range_f(-45.0, 45.0)
		var c1 := start + (door - start) * 0.3 + side
		var c2 := start + (door - start) * 0.7 - side * 0.6
		world.boardwalks.append(_curve(start, c1, c2, door))
	# one more walk linking two cottages, so there is a loop to ride round
	var d0: Vector2 = _cottages[0].door
	var d1: Vector2 = _cottages[1].door
	var side2 := Vector2(-(d1 - d0).y, (d1 - d0).x).normalized() * 40.0
	var farp := (d0 + d1) * 0.5 + (d0 + d1).normalized() * 70.0
	world.boardwalks.append(_curve(d0, d0 + (farp - d0) * 0.6 + side2, d1 + (farp - d1) * 0.6 - side2, d1))
	var planks := []
	var cols := []
	var posts := []
	var lantern_pos := []
	var plank_mesh := _box_mesh(Vector3(PLANK_LEN, 0.1, 0.42))
	var wood_cols := [Color("a58a63"), Color("97805b"), Color("b09670"), Color("8d7653")]
	for bw in world.boardwalks:
		var pts: PackedVector2Array = bw
		for i in pts.size() - 1:
			var p := pts[i]
			var d := (pts[i + 1] - p).normalized()
			var yaw := atan2(d.x, d.y)
			var jitter := world.range_f(-0.03, 0.03)
			planks.append(Transform3D(Basis(Vector3.UP, yaw + jitter), Vector3(p.x, 0.04, p.y)))
			cols.append(world.pick(wood_cols))
			# a post on each side every 4 m (sometimes with a lantern)
			if i % 8 == 4 and p.length() > START_CLEAR:
				var n := Vector2(d.y, -d.x)
				for sd in [-1.0, 1.0]:
					var q: Vector2 = p + n * (PLANK_LEN * 0.5 + 0.1) * sd
					posts.append(Vector3(q.x, 0.0, q.y))
					if i % 24 == 4 and sd > 0.0:
						lantern_pos.append(Vector3(q.x, 0.0, q.y))
	_multi(plank_mesh, _vcol_mat(), planks, cols, true)
	# posts: round, weathered wood (rope between them is just a thin rail)
	var post_xf := []
	for pp in posts:
		post_xf.append(Transform3D(Basis.IDENTITY, Vector3(pp.x, 0.55, pp.z)))
		world.circle(pp.x, pp.z, 0.22, "pole")
	_multi(_cyl_mesh(0.09, 0.11, 1.1), _m(Color("7d6a4e")), post_xf, [], true)
	var rope_xf := []
	for bw in world.boardwalks:
		var pts: PackedVector2Array = bw
		var i := 4
		while i + 8 < pts.size():
			var a := pts[i]
			var b := pts[i + 8]
			if a.length() > START_CLEAR:
				var d := b - a
				var n := Vector2(d.y, -d.x).normalized()
				for sd in [-1.0, 1.0]:
					var m: Vector2 = (a + b) * 0.5 + n * (PLANK_LEN * 0.5 + 0.1) * sd
					rope_xf.append(Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(m.x, 0.88, m.y)).scaled_local(Vector3(1, d.length() / 1.0, 1)))
			i += 8
	_multi(_cyl_mesh(0.02, 0.02, 1.0, 5), _m(Color("b8a47a")), rope_xf)
	for lp in lantern_pos:
		_lantern(Vector3(lp.x, 0.0, lp.z))

## A tall post with a glowing paper lantern on top.
func _lantern(p: Vector3) -> void:
	_node(_cyl_mesh(0.07, 0.09, 1.9), _m(Color("6f5c42")), Vector3(p.x, 0.95, p.z))
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.46
	sm.radial_segments = 12
	sm.rings = 6
	_node(sm, _glow(Color("ffcf7a"), 1.6), Vector3(p.x, 1.95, p.z), Vector3.ZERO, null, false)
	_node(_cyl_mesh(0.0, 0.26, 0.14, 8), _m(Color("5e4b36")), Vector3(p.x, 2.22, p.z))
	world.lamps.append(Vector3(p.x, 1.95, p.z))

# ------------------------------------------------------------------ ponds

func _ponds() -> void:
	var water := ShaderMaterial.new()
	water.shader = load("res://shaders/water.gdshader")
	water.set_shader_parameter("deep", Color(0.34, 0.5, 0.5))
	water.set_shader_parameter("shallow", Color(0.52, 0.68, 0.58))
	var mud := _m(Color("85785a"))
	var tries := 0
	var want: int = [10, 14, 18][clampi(world.quality, 0, 2)]
	while world.ponds.size() < want and tries < 800:
		tries += 1
		var r := world.range_f(9.0, 26.0)
		var c := Vector2(world.range_f(-World.HALF + 40, World.HALF - 40), world.range_f(-World.HALF + 40, World.HALF - 40))
		if c.length() < START_CLEAR + r * 1.3 + 6.0 or world.edge_out(c, r + 8.0):
			continue
		var ok := true
		for cot in _cottages:
			if c.distance_to(cot.p) < r * 1.3 + 12.0:
				ok = false
		for q in world.ponds:
			if c.distance_to(q.c) < (r + q.r) * 1.35 + 6.0:
				ok = false
		if not ok:
			continue
		var pond := {"c": c, "r": r, "a": rng.randf() * TAU, "b": rng.randf() * TAU}
		world.ponds.append(pond)
		_pond_mesh(pond, 1.0, 0.07, water)
		_pond_mesh(pond, 1.12, 0.03, mud)
		# lily pads (flat green discs, a few with a pale flower) with the odd frog
		var pads := int(r * 1.6)
		for k in pads:
			var ang := rng.randf() * TAU
			var rad := sqrt(rng.randf()) * pond_radius(pond, ang) * 0.88
			var p: Vector2 = c + Vector2(cos(ang), sin(ang)) * rad
			if dist_to_boardwalk(p) < 2.6:
				continue
			var sc := world.range_f(0.8, 1.7)
			_pads.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(sc, 1, sc)), Vector3(p.x, 0.11, p.y)))
			_pad_cols.append(world.pick([Color("6f9456"), Color("7fa062"), Color("5f8650"), Color("8aa56a")]))
			if rng.randf() < 0.18:
				_blooms.append(Transform3D(Basis.IDENTITY, Vector3(p.x + 0.1, 0.2, p.y)))
				_bloom_cols.append(world.pick([Color("f0dcdc"), Color("f4e6b8"), Color("e8bcc4")]))
		if rng.randf() < 0.75 or world.frog_spots.size() < 4:
			var ang := rng.randf() * TAU
			var rad := pond_radius(pond, ang) * world.range_f(0.4, 0.75)
			world.frog_spots.append(c + Vector2(cos(ang), sin(ang)) * rad)
		if world.firefly_spots.size() < 5:
			world.firefly_spots.append(c)

## A pond's wobbly outline: radius towards angle a.
func pond_radius(pond: Dictionary, a: float) -> float:
	return pond.r * (1.0 + 0.16 * sin(3.0 * a + pond.a) + 0.09 * sin(5.0 * a + pond.b))

func _pond_mesh(pond: Dictionary, k: float, y: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c: Vector2 = pond.c
	var n := 36
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := c + Vector2(cos(a0), sin(a0)) * pond_radius(pond, a0) * k
		var p1 := c + Vector2(cos(a1), sin(a1)) * pond_radius(pond, a1) * k
		# wound so the top faces up
		st.add_vertex(Vector3(c.x, y, c.y))
		st.add_vertex(Vector3(p0.x, y, p0.y))
		st.add_vertex(Vector3(p1.x, y, p1.y))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)

# ------------------------------------------------------------------ cottages

func _cottage(c: Dictionary) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(c.p.x, 0.0, c.p.y)
	holder.rotation.y = c.yaw
	world.add_child(holder)
	var wall := _m(Color("e2d6b9"))
	var thatch := _m(Color("a68d5c"))
	var wood := _m(Color("75624a"))
	_node(_box_mesh(Vector3(5.6, 0.35, 6.6)), _m(Color("8d8672")), Vector3(0, 0.17, 0), Vector3.ZERO, holder)
	_node(_box_mesh(Vector3(4.8, 2.4, 5.8)), wall, Vector3(0, 1.5, 0), Vector3.ZERO, holder)
	# a deep thatched roof: a fat triangular prism, ridge front to back
	var roof := PrismMesh.new()
	roof.size = Vector3(6.6, 2.5, 7.4)
	roof.left_to_right = 0.5
	_node(roof, thatch, Vector3(0, 3.95, 0), Vector3.ZERO, holder)
	var ridge := _cyl_mesh(0.22, 0.22, 7.6, 8)
	_node(ridge, _m(Color("8f7646")), Vector3(0, 5.2, 0), Vector3(PI * 0.5, 0, 0), holder)
	# chimney
	_node(_box_mesh(Vector3(0.8, 2.0, 0.8)), _m(Color("9b8f7d")), Vector3(1.4, 4.6, -1.6), Vector3.ZERO, holder)
	# door and windows
	_node(_box_mesh(Vector3(1.1, 1.9, 0.12)), wood, Vector3(0, 1.3, 2.93), Vector3.ZERO, holder)
	_node(_box_mesh(Vector3(1.5, 0.12, 0.7)), _m(Color("8d8672")), Vector3(0, 0.4, 3.3), Vector3.ZERO, holder)
	for sx in [-1.0, 1.0]:
		_node(_box_mesh(Vector3(0.12, 0.9, 1.1)), _glow(Color("ffd991"), 1.2), Vector3(sx * 2.43, 1.7, 0.4), Vector3.ZERO, holder, false)
		_node(_box_mesh(Vector3(0.1, 1.0, 1.25)), wood, Vector3(sx * 2.41, 1.7, 0.4), Vector3.ZERO, holder, false)
		_node(_box_mesh(Vector3(0.9, 0.7, 0.1)), _glow(Color("ffd991"), 1.2), Vector3(sx * 1.4, 1.7, 2.93), Vector3.ZERO, holder, false)
		# a flower box under each front window
		_node(_box_mesh(Vector3(1.0, 0.25, 0.3)), wood, Vector3(sx * 1.4, 1.2, 3.1), Vector3.ZERO, holder, false)
	# lantern by the door
	var lp: Vector3 = holder.to_global(Vector3(1.5, 0, 3.5))
	_lantern(lp)
	world.circle(c.p.x, c.p.y, 3.3, "house")
	var f := Vector2(sin(c.yaw), cos(c.yaw))
	world.circle(c.p.x + f.x * 2.0, c.p.y + f.y * 2.0, 2.2, "house")
	world.circle(c.p.x - f.x * 2.0, c.p.y - f.y * 2.0, 2.2, "house")
	world.houses.append({"p": c.p, "door": c.door, "top": 5.2})
	# garden: a bench, a barrel, flowers
	var side := Vector2(f.y, -f.x)
	world.put("furniture/bench", c.p.x + side.x * 5.2 + f.x * 2.5, c.p.y + side.y * 5.2 + f.y * 2.5, c.yaw, 1.4, 0.0)
	world.put("pirate/barrel", c.p.x - side.x * 4.0 + f.x * 3.0, c.p.y - side.y * 4.0 + f.y * 3.0, 0.0, 1.6, 0.0)

# ------------------------------------------------------------------ trees, rocks, reeds

func _lilies() -> void:
	var pad := _cyl_mesh(0.55, 0.55, 0.03, 14)
	_multi(pad, _vcol_mat(), _pads, _pad_cols)
	var bloom := SphereMesh.new()
	bloom.radius = 0.16
	bloom.height = 0.26
	bloom.radial_segments = 8
	bloom.rings = 4
	_multi(bloom, _vcol_mat(), _blooms, _bloom_cols)

func _trees_and_rocks() -> void:
	var n_trees: int = [60, 100, 150][clampi(world.quality, 0, 2)]
	var tries := 0
	var placed := 0
	var trees := ["nature/tree_default", "nature/tree_detailed", "nature/tree_fat", "nature/tree_default_dark"]
	while placed < n_trees and tries < n_trees * 12:
		tries += 1
		var p := Vector2(world.range_f(-World.HALF + 10, World.HALF - 10), world.range_f(-World.HALF + 10, World.HALF - 10))
		if not _free(p, 3.0):
			continue
		# trees gather in small groves
		if placed % 4 != 0 and world.trees_seen.size() > 0:
			var base: Vector2 = world.trees_seen[rng.randi() % world.trees_seen.size()]
			p = base + Vector2(world.range_f(-12, 12), world.range_f(-12, 12))
			if not _free(p, 3.0):
				continue
		world.trees_seen.append(p)
		world.put(world.pick(trees), p.x, p.y, rng.randf() * TAU, world.range_f(3.2, 4.8), 0.0)
		placed += 1
	for i in 40:
		var p := Vector2(world.range_f(-World.HALF + 10, World.HALF - 10), world.range_f(-World.HALF + 10, World.HALF - 10))
		if not _free(p, 2.0):
			continue
		world.put(world.pick(["nature/rock_largeA", "nature/rock_largeB", "nature/stone_largeA", "nature/rock_tallA"]), p.x, p.y, rng.randf() * TAU, world.range_f(2.0, 3.4), -0.2)
	for i in 14:
		var p := Vector2(world.range_f(-World.HALF + 10, World.HALF - 10), world.range_f(-World.HALF + 10, World.HALF - 10))
		if not _free(p, 1.5):
			continue
		world.put(world.pick(["nature/stump_round", "nature/stump_oldTall", "nature/mushroom_redGroup", "nature/mushroom_tanGroup"]), p.x, p.y, rng.randf() * TAU, 2.0, 0.0)

func _reeds() -> void:
	var xf := []
	var cols := []
	var head_xf := []
	var greens := [Color("8c9a5c"), Color("9aa468"), Color("a8a66e"), Color("7f8f58"), Color("b7ab7a")]
	var count: int = [800, 1700, 2800][clampi(world.quality, 0, 2)]   # stems
	var clumps: int = count / 4
	var made := 0
	var tries := 0
	while made < clumps and tries < clumps * 6:
		tries += 1
		var p: Vector2
		if rng.randf() < 0.65 and world.ponds.size() > 0:
			# round the water's edge
			var pond: Dictionary = world.pick(world.ponds)
			var a := rng.randf() * TAU
			p = pond.c + Vector2(cos(a), sin(a)) * pond_radius(pond, a) * world.range_f(0.9, 1.3)
		else:
			p = Vector2(world.range_f(-World.HALF + 10, World.HALF - 10), world.range_f(-World.HALF + 10, World.HALF - 10))
		if p.length() < START_CLEAR or absf(p.x) > World.HALF - 8.0 or absf(p.y) > World.HALF - 8.0 or world.edge_out(p, 8.0):
			continue
		if dist_to_boardwalk(p) < 2.8 or world._blocked_raw(p.x, p.y, 0.6):
			continue
		made += 1
		var tall := world.range_f(1.2, 2.1)
		for k in 11:
			var q := p + Vector2(world.range_f(-0.9, 0.9), world.range_f(-0.9, 0.9))
			var h := tall * world.range_f(0.7, 1.15)
			var axis := Vector3(world.range_f(-1, 1), 0, world.range_f(-1, 1))
			var tilt := Basis(axis.normalized() if axis.length() > 0.05 else Vector3.RIGHT, world.range_f(0.0, 0.2))
			var b := tilt * Basis.from_scale(Vector3(1, h, 1))
			xf.append(Transform3D(b, Vector3(q.x, 0.0, q.y) + tilt * Vector3(0, h * 0.5, 0)))
			cols.append(world.pick(greens))
			if rng.randf() < 0.4:
				head_xf.append(Transform3D(tilt, Vector3(q.x, 0.0, q.y) + tilt * Vector3(0, h + 0.02, 0)))
	_multi(_cyl_mesh(0.025, 0.07, 1.0, 5), _vcol_mat(), xf, cols)
	var cap := CapsuleMesh.new()
	cap.radius = 0.075
	cap.height = 0.4
	cap.radial_segments = 6
	cap.rings = 2
	_multi(cap, _m(Color("6a4a32")), head_xf)

func _flowers() -> void:
	var n: int = [40, 90, 160][clampi(world.quality, 0, 2)]
	var tries := 0
	while n > 0 and tries < 600:
		tries += 1
		var p := Vector2(world.range_f(-World.HALF + 10, World.HALF - 10), world.range_f(-World.HALF + 10, World.HALF - 10))
		if not _free(p, 0.8):
			continue
		n -= 1
		for k in 3:
			var q := p + Vector2(world.range_f(-1.2, 1.2), world.range_f(-1.2, 1.2))
			world.put(world.pick(["nature/flower_purpleA", "nature/flower_redA", "nature/flower_yellowA"]), q.x, q.y, rng.randf() * TAU, 2.2, 0.0)

# ------------------------------------------------------------------ jumps and boosters

func _jumps() -> void:
	# a first row of hurdles straight ahead of the start, so the jump button is easy to find
	for i in 3:
		_hurdle(Vector2(0, 26.0 + i * 15.0), 0.0)
	var tries := 0
	var courses := 0
	while courses < 9 and tries < 400:
		tries += 1
		var p := Vector2(world.range_f(-World.HALF + 40, World.HALF - 40), world.range_f(-World.HALF + 40, World.HALF - 40))
		if world.edge_out(p, 40.0):
			continue
		var horizontal := rng.randf() < 0.5
		var step := Vector2(0, 14.0) if not horizontal else Vector2(14.0, 0)
		var ok := true
		for k in 3:
			if not _free(p + step * k, 4.0):
				ok = false
		if not ok:
			continue
		courses += 1
		for k in 3:
			_hurdle(p + step * k, 0.0 if not horizontal else PI * 0.5)
	# single low things dotted about: hay bales, crate blocks, fences
	for i in 36:
		var p := Vector2(world.range_f(-World.HALF + 20, World.HALF - 20), world.range_f(-World.HALF + 20, World.HALF - 20))
		if not _free(p, 3.0):
			continue
		match i % 3:
			0: _hay(p)
			1: _crates(p)
			2: _fence(p, rng.randf() < 0.5)

## A show-jumping hurdle: two white posts and two painted poles. Jump it!
func _hurdle(p: Vector2, yaw: float) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(p.x, 0, p.y)
	holder.rotation.y = yaw
	world.add_child(holder)
	var white := _m(Color("ece4d2"))
	for sx in [-1.0, 1.0]:
		_node(_cyl_mesh(0.1, 0.12, 1.5), white, Vector3(sx * 2.0, 0.75, 0), Vector3.ZERO, holder)
		_node(_cyl_mesh(0.13, 0.13, 0.06, 8), _m(Color("c9705a")), Vector3(sx * 2.0, 1.52, 0), Vector3.ZERO, holder)
	var cols := [Color("cf7560"), Color("ece4d2"), Color("cf7560")]
	for k in 3:
		var seg := _cyl_mesh(0.07, 0.07, 1.33, 8)
		_node(seg, _m(cols[k] if k != 1 else Color("5e8a8c")), Vector3(-1.33 + k * 1.33, 0.9 if k != 1 else 0.9, 0), Vector3(0, 0, PI * 0.5), holder)
	_node(_cyl_mesh(0.06, 0.06, 4.0, 8), _m(Color("ece4d2")), Vector3(0, 0.5, 0), Vector3(0, 0, PI * 0.5), holder)
	var horizontal := absf(sin(yaw)) > 0.5
	if horizontal:
		world.box(p.x - 0.4, p.y - 2.1, p.x + 0.4, p.y + 2.1, "low")
	else:
		world.box(p.x - 2.1, p.y - 0.4, p.x + 2.1, p.y + 0.4, "low")

func _hay(p: Vector2) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(p.x, 0, p.y)
	world.add_child(holder)
	var straw := _m(Color("c9ae6a"))
	_node(_cyl_mesh(0.6, 0.6, 1.3, 14), straw, Vector3(0, 0.6, 0), Vector3(0, 0, PI * 0.5), holder)
	if rng.randf() < 0.4:
		_node(_cyl_mesh(0.6, 0.6, 1.3, 14), _m(Color("bfa25d")), Vector3(0, 1.45, 0), Vector3(PI * 0.5, 0, 0), holder)
	world.box(p.x - 0.7, p.y - 0.65, p.x + 0.7, p.y + 0.65, "low")

func _crates(p: Vector2) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(p.x, 0, p.y)
	world.add_child(holder)
	var wood := _m(Color("a38558"))
	var trim := _m(Color("7c6540"))
	for pos in [Vector3(0, 0.5, 0), Vector3(1.05, 0.5, 0.1), Vector3(0.5, 1.5, 0.05)]:
		_node(_box_mesh(Vector3(1.0, 1.0, 1.0)), wood, pos, Vector3(0, world.range_f(-0.15, 0.15), 0), holder)
		_node(_box_mesh(Vector3(1.04, 0.1, 1.04)), trim, pos + Vector3(0, 0.0, 0), Vector3.ZERO, holder)
	world.box(p.x - 0.65, p.y - 0.65, p.x + 1.65, p.y + 0.65, "low")

func _fence(p: Vector2, along_x: bool) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(p.x, 0, p.y)
	holder.rotation.y = PI * 0.5 if along_x else 0.0
	world.add_child(holder)
	var wood := _m(Color("8d7653"))
	for i in 4:
		_node(_cyl_mesh(0.08, 0.1, 1.15), wood, Vector3(-3.0 + i * 2.0, 0.57, 0), Vector3.ZERO, holder)
	for y in [0.45, 0.85]:
		_node(_box_mesh(Vector3(6.2, 0.12, 0.08)), _m(Color("a58a63")), Vector3(0, y, 0), Vector3.ZERO, holder)
	if along_x:
		world.box(p.x - 0.3, p.y - 3.1, p.x + 0.3, p.y + 3.1, "low")
	else:
		world.box(p.x - 3.1, p.y - 0.3, p.x + 3.1, p.y + 0.3, "low")

## Golden gallop pads: ride over one for a burst of speed.
func _boosters() -> void:
	var tries := 0
	while world.boosters.size() < 9 and tries < 400:
		tries += 1
		var p := Vector2(world.range_f(-World.HALF + 30, World.HALF - 30), world.range_f(-World.HALF + 30, World.HALF - 30))
		if not _free(p, 6.0):
			continue
		var a := rng.randf() * TAU
		world.boosters.append({"x": p.x, "z": p.y, "dx": sin(a), "dz": cos(a)})
		world.circle(p.x, p.y, 4.5, "keep")
	world.colliders = world.colliders.filter(func(c): return c.kind != "keep")
