class_name RunTrack
extends RefCounted
## Builds the Safari Run and Jungle Run maps: a winding dirt track round the
## map with branches (short cuts and detours) to race along, puddles that
## splash, piles of fallen leaves, logs to bump over, animals by the side and
## plenty of scenery. Cars may leave the track onto the grass for a while (slower);
## further out a soft wall turns them back.

## How far past the edge of the track you can drive, in metres.
const OFF_ROAD := 10.0

const LOOP_POINTS := 16
const SCALES := {
	"nature/tree_plateau": 6.0, "nature/tree_plateau_fall": 6.0, "nature/tree_palmDetailedTall": 5.0,
	"nature/tree_palmDetailedShort": 5.0, "nature/cactus_tall": 5.0, "nature/cactus_short": 5.0,
	"nature/grass_large": 5.0, "nature/grass_leafsLarge": 5.0, "nature/rock_largeC": 5.0, "nature/rock_tallA": 4.0,
	"nature/rock_tallC": 4.0, "nature/tent_detailedOpen": 5.0, "nature/campfire_logs": 4.0, "nature/log_large": 4.0,
	"nature/log": 4.0, "nature/stump_round": 5.0, "nature/stump_oldTall": 5.0, "nature/tree_detailed_dark": 6.0,
	"nature/tree_fat_darkh": 6.0, "nature/tree_default_dark": 6.0, "nature/tree_tall_dark": 6.0,
	"nature/crops_bambooStageB": 6.0, "nature/plant_bushLargeTriangle": 5.0, "nature/plant_bushDetailed": 5.0,
	"nature/plant_flatTall": 5.0, "nature/mushroom_redGroup": 5.0, "nature/mushroom_tanGroup": 5.0,
	"nature/statue_head": 5.0, "nature/statue_columnDamaged": 5.0, "nature/statue_obelisk": 5.0,
	"nature/lily_large": 5.0, "nature/plant_bushLarge": 5.0, "nature/tree_palmTall": 5.0, "nature/tree_palmBend": 5.0,
	"nature/rock_largeA": 5.0, "nature/rock_largeB": 5.0, "nature/rock_smallA": 4.0, "nature/mushroom_red": 5.0,
}
const STEP := 3.0

var world: World
var rng: RandomNumberGenerator
var kind := "safari"
var loop: PackedVector2Array
var branches: Array = []     # {pts, from, to} (indices on the loop)

const SAFARI := {
	"ground": [Color("d9c27a"), Color("c9b25f"), Color("b9c870")],
	"dirt": Color("c8955c"), "verge": Color("a8a85a"), "rut": Color(0.55, 0.36, 0.2, 0.35),
	"trees": ["nature/tree_plateau", "nature/tree_plateau", "nature/tree_plateau_fall", "nature/tree_palmDetailedTall", "nature/tree_palmBend"],
	"bushes": ["nature/grass_large", "nature/grass_large", "nature/plant_bushLarge", "nature/cactus_short", "nature/cactus_tall"],
	"rocks": ["nature/rock_largeA", "nature/rock_largeC", "nature/rock_tallA", "nature/rock_tallC"],
	"specials": ["nature/tent_detailedOpen", "nature/campfire_logs", "nature/log_large", "nature/stump_round"],
	"animals": ["giraffe", "elephant", "lion", "tiger", "deer", "monkey", "parrot"],
	"crossers": ["deer", "bunny", "parrot"],
	"edge_density": 0.45, "fill": 260, "puddles": 10, "mud": 0.2, "leaves": 6,
}
const JUNGLE := {
	"ground": [Color("3f8f45"), Color("2f7a3c"), Color("4f9a3f")],
	"dirt": Color("8a5a35"), "verge": Color("2e6b33"), "rut": Color(0.3, 0.18, 0.1, 0.4),
	"trees": ["nature/tree_detailed_dark", "nature/tree_fat_darkh", "nature/tree_default_dark", "nature/tree_tall_dark",
		"nature/tree_palmDetailedShort", "nature/tree_palmTall", "nature/crops_bambooStageB"],
	"bushes": ["nature/plant_bushLargeTriangle", "nature/plant_bushDetailed", "nature/plant_flatTall", "nature/grass_leafsLarge",
		"nature/mushroom_redGroup", "nature/mushroom_tanGroup"],
	"rocks": ["nature/rock_largeB", "nature/statue_head", "nature/statue_columnDamaged", "nature/statue_obelisk"],
	"specials": ["nature/log_large", "nature/stump_oldTall", "nature/statue_head"],
	"animals": ["monkey", "parrot", "tiger", "panda", "koala", "elephant"],
	"crossers": ["monkey", "parrot", "bunny"],
	"edge_density": 0.7, "fill": 300, "puddles": 14, "mud": 0.5, "leaves": 14,
}

func build(w: World, which: String) -> void:
	world = w
	rng = w.rng
	kind = which
	var cfg: Dictionary = SAFARI if kind == "safari" else JUNGLE
	world.run_zone = GameData.Zone.SAFARI if kind == "safari" else GameData.Zone.FARM
	world.track_w = 12.0
	rng.seed = 21 if kind == "safari" else 33
	_make_loop()
	_make_branches()
	world.add_path(loop)
	world.run_loop = loop
	world.run_fuel_stations()
	world.run_branches = branches
	for b in branches:
		world.add_path(b.pts)
	_draw_ground(cfg)
	_draw_track(cfg)
	_finish_line()
	_scenery(cfg)
	_features(cfg)

# ------------------------------------------------------------------ layout

func _catmull(ctrl: Array, closed: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := ctrl.size()
	var segs := n if closed else n - 1
	for i in segs:
		var p0: Vector2 = ctrl[(i - 1 + n) % n] if closed or i > 0 else ctrl[0]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[(i + 1) % n]
		var p3: Vector2 = ctrl[(i + 2) % n] if closed or i + 2 < n else ctrl[n - 1]
		var len := p1.distance_to(p2)
		var steps := maxi(2, ceili(len / STEP))
		for k in steps:
			var t := float(k) / steps
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	if not closed:
		out.append(ctrl[n - 1])
	else:
		out.append(ctrl[0])
	return out

func _make_loop() -> void:
	var ctrl := []
	if kind == "safari":
		# the savanna: a wide, flowing oval with long fast straights and one S-bend
		var n := 14
		for i in n:
			var a := TAU * i / n
			var rx := 255.0
			var rz := 150.0 + 35.0 * sin(a * 2.0 + 0.6)
			var p := Vector2(cos(a) * rx, sin(a) * rz)
			# squash the ends towards a stadium shape: long straight sides
			p.x = signf(p.x) * pow(absf(p.x) / rx, 0.6) * rx
			p.y += 28.0 * sin(a * 3.0)
			ctrl.append(p + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6)))
	else:
		# the jungle: a twisty, winding trail with four big hairpin lobes
		var n := 32
		for i in n:
			var a := TAU * i / n
			var r := 185.0 + 62.0 * sin(a * 4.0 + 0.4) + 12.0 * sin(a * 9.0)
			ctrl.append(Vector2(cos(a) * r, sin(a) * r) + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4)))
	loop = _catmull(ctrl, true)

func _make_branches() -> void:
	var n := loop.size()
	# a short cut across the middle, two inner detours and an outer one
	var plans := [[0.05, 0.52, "cross"], [0.28, 0.40, "outer"], [0.66, 0.84, "inner"]]
	if kind == "jungle":
		# shortcuts across the necks of three of the four lobes
		plans = [[0.172, 0.42, "cut"], [0.44, 0.655, "cut"], [0.672, 0.92, "cut"]]
	for pl in plans:
		var ia := int(n * pl[0])
		var ib := int(n * pl[1])
		var a: Vector2 = loop[ia]
		var b: Vector2 = loop[ib]
		var ctrl := [a]
		var ta := (loop[(ia + 2) % n] - loop[ia]).normalized()
		var tb := (loop[ib] - loop[(ib - 2 + n) % n]).normalized()
		match pl[2]:
			"cross":
				ctrl.append(a + ta * 25.0 - a.normalized() * 35.0)
				ctrl.append(a * 0.35 + Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30)))
				ctrl.append(Vector2(rng.randf_range(-25, 25), rng.randf_range(-25, 25)))
				ctrl.append(b * 0.35 + Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30)))
				ctrl.append(b - tb * 25.0 - b.normalized() * 35.0)
			"inner":
				var mid := (a + b) * 0.5
				ctrl.append(a + ta * 18.0 - a.normalized() * 25.0)
				ctrl.append(mid * 0.62 + mid.orthogonal().normalized() * rng.randf_range(-20, 20))
				ctrl.append(b - tb * 18.0 - b.normalized() * 25.0)
			"cut":
				ctrl.append((a + b) * 0.5 * 0.92)
			"outer":
				var mid := (a + b) * 0.5
				var out_to := mid.normalized() * minf(mid.length() + 45.0, World.HALF - 25.0)
				ctrl.append(a + ta * 15.0 + a.normalized() * 22.0)
				ctrl.append(out_to)
				ctrl.append(b - tb * 15.0 + b.normalized() * 22.0)
		ctrl.append(b)
		var pts := _catmull(ctrl, false)
		for i in pts.size():
			pts[i] = pts[i].clamp(Vector2(-World.HALF + 15, -World.HALF + 15), Vector2(World.HALF - 15, World.HALF - 15))
		branches.append({"pts": pts, "from": ia, "to": ib, "kind": pl[2]})

# ------------------------------------------------------------------ drawing

func _draw_ground(cfg: Dictionary) -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(World.HALF * 2.0 + 600.0, World.HALF * 2.0 + 600.0)
	pm.subdivide_width = 4
	pm.subdivide_depth = 4
	g.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/run_ground.gdshader")
	mat.set_shader_parameter("c_a", cfg.ground[0])
	mat.set_shader_parameter("c_b", cfg.ground[1])
	mat.set_shader_parameter("c_c", cfg.ground[2])
	g.material_override = mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(g)

static func offset_line(pts: PackedVector2Array, off: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size():
		var a: Vector2 = pts[maxi(i - 1, 0)]
		var b: Vector2 = pts[mini(i + 1, pts.size() - 1)]
		var t := (b - a).normalized()
		out.append(pts[i] + Vector2(-t.y, t.x) * off)
	return out

## A flat ribbon along a path, lying just above the ground (with round ends).
func _ribbon(pts: PackedVector2Array, width: float, y: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var closed := pts.size() > 2 and pts[0].distance_to(pts[pts.size() - 1]) < width
	if closed:
		# run a little past the start so the loop has no seam
		pts = pts.duplicate()
		pts.append(pts[1])
		pts.append(pts[2])
	var l := offset_line(pts, -hw)
	var r := offset_line(pts, hw)
	for i in pts.size() - 1:
		var a0 := Vector3(l[i].x, y, l[i].y)
		var a1 := Vector3(r[i].x, y, r[i].y)
		var b0 := Vector3(l[i + 1].x, y, l[i + 1].y)
		var b1 := Vector3(r[i + 1].x, y, r[i + 1].y)
		st.set_normal(Vector3.UP)
		for v in [a0, b0, a1, a1, b0, b1]:
			st.add_vertex(v)
	# round caps so joins between the loop and branches look smooth. They must wind
	# the same way as the strip: a cap facing down is lit from below (dark) and
	# fights the strip it overlaps, which flickered. A closed loop needs none.
	if not closed:
		var a0 := Vector3(l[0].x, y, l[0].y)
		var up_sign := signf((Vector3(l[1].x, y, l[1].y) - a0).cross(Vector3(r[0].x, y, r[0].y) - a0).y)
		for e in [pts[0], pts[pts.size() - 1]]:
			for k in 16:
				var a1 := TAU * k / 16.0
				var a2 := TAU * (k + 1) / 16.0
				var c := Vector3(e.x, y, e.y)
				var p1 := Vector3(e.x + cos(a1) * hw, y, e.y + sin(a1) * hw)
				var p2 := Vector3(e.x + cos(a2) * hw, y, e.y + sin(a2) * hw)
				if signf((p1 - c).cross(p2 - c).y) != up_sign:
					var tmp := p1; p1 = p2; p2 = tmp
				st.set_normal(Vector3.UP)
				st.add_vertex(c)
				st.add_vertex(p1)
				st.add_vertex(p2)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)

func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _draw_track(cfg: Dictionary) -> void:
	var dirt := ShaderMaterial.new()
	dirt.shader = load("res://shaders/dirt.gdshader")
	dirt.set_shader_parameter("base", cfg.dirt)
	var all := [loop]
	for b in branches:
		all.append(b.pts)
	var verge := _flat_mat(cfg.verge)
	var rut := _flat_mat(cfg.rut)
	for pts in all:
		_ribbon(pts, world.track_w + 5.0, 0.02, verge)
	for pts in all:
		_ribbon(pts, world.track_w, 0.04, dirt)
	for pts in all:
		for off in [-2.4, 2.4]:
			_ribbon(offset_line(pts, off), 0.9, 0.05, rut)

## A chequered start/finish line with a banner over it.
func _finish_line() -> void:
	var p: Vector2 = loop[2]
	var t := (loop[4] - loop[0]).normalized()
	world.finish = {"p": p, "dir": t}
	var n := Vector2(-t.y, t.x)
	var img := Image.create(8, 2, false, Image.FORMAT_RGBA8)
	for x in 8:
		for y in 2:
			img.set_pixel(x, y, Color.WHITE if (x + y) % 2 == 0 else Color(0.1, 0.1, 0.12))
	var tex := ImageTexture.create_from_image(img)
	var hw := world.track_w * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := [p - n * hw - t * 1.2, p + n * hw - t * 1.2, p + n * hw + t * 1.2, p - n * hw + t * 1.2]
	var uv := [Vector2(0, 0), Vector2(8, 0), Vector2(8, 2), Vector2(0, 2)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.set_uv(uv[i])
		st.add_vertex(Vector3(c[i].x, 0.07, c[i].y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	world.add_child(mi)
	# a banner on two poles over the line
	var pole_m := _flat_mat(Color("e9e4da"))
	for side in [-1.0, 1.0]:
		var q: Vector2 = p + n * side * (hw + 1.0)
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18
		cm.bottom_radius = 0.18
		cm.height = 5.2
		pole.mesh = cm
		pole.material_override = pole_m
		pole.position = Vector3(q.x, 2.6, q.y)
		world.add_child(pole)
		world.circle(q.x, q.y, 0.3, "pole")
	var banner := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(world.track_w + 2.4, 1.1, 0.12)
	banner.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_texture = tex
	bmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	bmat.uv1_scale = Vector3(3, 1, 1)
	bmat.roughness = 1.0
	banner.material_override = bmat
	banner.position = Vector3(p.x, 5.0, p.y)
	banner.rotation.y = atan2(n.x, n.y) - PI * 0.5
	world.add_child(banner)

# ------------------------------------------------------------------ scenery

func _ok_spot(p: Vector2, min_track: float) -> bool:
	if absf(p.x) > World.HALF - 4.0 or absf(p.y) > World.HALF - 4.0:
		return false
	return world.distance_to_track(p) > min_track

func _scenery(cfg: Dictionary) -> void:
	var all := [loop]
	for b in branches:
		all.append(b.pts)
	var edge := world.track_w * 0.5 + 3.0
	var placed := []
	# trees and bushes lining the track
	for pts in all:
		var i := 0
		while i < pts.size():
			var p: Vector2 = pts[i]
			var pa: Vector2 = pts[mini(i + 1, pts.size() - 1)]
			var pb: Vector2 = pts[maxi(i - 1, 0)]
			var t := (pa - pb).normalized()
			var n := Vector2(-t.y, t.x)
			for side in [-1.0, 1.0]:
				if rng.randf() > float(cfg.edge_density):
					continue
				var q: Vector2 = p + n * side * rng.randf_range(edge, edge + 6.0)
				if not _ok_spot(q, edge - 0.5):
					continue
				if rng.randf() < 0.45:
					# trees stand back a bit, so there's grass to drive on beside the track
					q = p + n * side * rng.randf_range(OFF_ROAD + 2.0, OFF_ROAD + 7.0) + n * side * world.track_w * 0.5
					if _ok_spot(q, world.track_w * 0.5 + OFF_ROAD + 1.5):
						_tree(cfg, q)
				else:
					world.add_model(world.pick(cfg.bushes), q.x, q.y, rng.randf_range(0, TAU), _scale(world.pick(cfg.bushes)) * rng.randf_range(0.8, 1.2))
			i += 2
	# the land between the tracks
	var tries := 0
	var n_fill := 0
	var fill_n := int(float(cfg.fill) * [0.5, 0.8, 1.0][clampi(world.quality, 0, 2)])
	while n_fill < fill_n and tries < 6000:
		tries += 1
		var q := Vector2(rng.randf_range(-World.HALF, World.HALF), rng.randf_range(-World.HALF, World.HALF))
		if not _ok_spot(q, world.track_w * 0.5 + OFF_ROAD + 2.0):
			continue
		var r := rng.randf()
		if r < 0.55:
			_tree(cfg, q)
		elif r < 0.85:
			var key: String = world.pick(cfg.bushes)
			world.add_model(key, q.x, q.y, rng.randf_range(0, TAU), _scale(key) * rng.randf_range(0.8, 1.3))
		else:
			var key: String = world.pick(cfg.rocks)
			world.add_model(key, q.x, q.y, rng.randf_range(0, TAU), _scale(key) * rng.randf_range(0.8, 1.3))
		n_fill += 1
	# special spots near the track: a camp, ruins, logs
	for k in 10:
		var pts: PackedVector2Array = world.pick(all)
		var p: Vector2 = pts[rng.randi() % pts.size()]
		var q := p + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * (world.track_w * 0.5 + OFF_ROAD + 4.0)
		if _ok_spot(q, world.track_w * 0.5 + OFF_ROAD + 1.5):
			var key: String = world.pick(cfg.specials)
			world.add_model(key, q.x, q.y, rng.randf_range(0, TAU), _scale(key))
	# trees outside the edge of the map
	for i in 160:
		var side := rng.randi() % 4
		var along := rng.randf_range(-World.HALF - 20.0, World.HALF + 20.0)
		var out := rng.randf_range(3.0, 24.0)
		var q: Vector2
		match side:
			0: q = Vector2(along, -World.HALF - out)
			1: q = Vector2(along, World.HALF + out)
			2: q = Vector2(-World.HALF - out, along)
			_: q = Vector2(World.HALF + out, along)
		_tree(cfg, q)

func _scale(key: String) -> float:
	return float(SCALES.get(key, 5.0))

func _tree(cfg: Dictionary, q: Vector2) -> void:
	var key: String = world.pick(cfg.trees)
	world.add_model(key, q.x, q.y, rng.randf_range(0, TAU), _scale(key) * rng.randf_range(0.85, 1.25))

# ------------------------------------------------------------------ fun things

func _point_on(pts: PackedVector2Array, lateral := 0.0) -> Array:
	var i := rng.randi_range(2, pts.size() - 3)
	var t := (pts[i + 1] - pts[i - 1]).normalized()
	return [pts[i] + Vector2(-t.y, t.x) * lateral, t]

func _far_from(p: Vector2, arr: Array, d: float, key := "") -> bool:
	for q in arr:
		var qq: Vector2 = q if key == "" else q[key]
		if qq.distance_to(p) < d:
			return false
	return true

func _features(cfg: Dictionary) -> void:
	var all := [loop]
	for b in branches:
		all.append(b.pts)
	var fp: Vector2 = world.finish.p
	var used := [fp]
	# puddles of water (and mud in the jungle)
	var tries := 0
	while world.splash_puddles.size() < int(cfg.puddles) and tries < 500:
		tries += 1
		var pt := _point_on(world.pick(all), rng.randf_range(-2.0, 2.0))
		var p: Vector2 = pt[0]
		if not _far_from(p, used, 22.0):
			continue
		used.append(p)
		world.splash_puddles.append({"p": p, "r": rng.randf_range(2.6, 3.8), "mud": rng.randf() < float(cfg.mud), "dir": pt[1]})
	# piles of fallen leaves
	tries = 0
	while world.leaf_piles.size() < int(cfg.leaves) and tries < 500:
		tries += 1
		var pt := _point_on(world.pick(all), rng.randf_range(-3.0, 3.0))
		var p: Vector2 = pt[0]
		if not _far_from(p, used, 18.0):
			continue
		used.append(p)
		world.leaf_piles.append({"p": p, "r": 2.8})
	# a ramp on the short cut, logs to bump over on the detours
	for b in branches:
		var pts: PackedVector2Array = b.pts
		if b.kind == "cross" or (kind == "jungle" and b == branches[1]):
			for f in [0.35, 0.7]:
				var i := int(pts.size() * f)
				var t := (pts[i + 1] - pts[i - 1]).normalized()
				world.ramps.append({"x": pts[i].x, "z": pts[i].y, "dx": t.x, "dz": t.y})
				used.append(pts[i])
		else:
			var i := int(pts.size() * 0.5)
			var t := (pts[i + 1] - pts[i - 1]).normalized()
			var n := Vector2(-t.y, t.x)
			if _far_from(pts[i], used, 10.0):
				world.add_model("nature/log_large" if kind == "jungle" else "nature/log", pts[i].x, pts[i].y, atan2(n.x, n.y) + PI * 0.5, 4.0, 0.0, true)
				for k in range(-2, 3):
					world.add_bump(pts[i] + n * k * 2.2, 1.0)
				used.append(pts[i])
	# booster pads on the main loop
	tries = 0
	while world.boosters.size() < 6 and tries < 300:
		tries += 1
		var pt := _point_on(loop)
		var p: Vector2 = pt[0]
		if not _far_from(p, used, 30.0):
			continue
		used.append(p)
		world.boosters.append({"x": p.x, "z": p.y, "dx": pt[1].x, "dz": pt[1].y})
	# hearts and balloons beside the track
	for k in 12:
		var pt := _point_on(world.pick(all), rng.randf_range(-3.5, 3.5))
		if _far_from(pt[0], used, 15.0):
			world.heart_spots.append(pt[0])
			used.append(pt[0])
	for k in 16:
		var pt := _point_on(world.pick(all), (1.0 if rng.randf() < 0.5 else -1.0) * (world.track_w * 0.5 + 1.0))
		if _far_from(pt[0], used, 12.0):
			world.balloon_spots.append(pt[0])
	# animals that cross the track, and animals grazing beside it
	for k in 10:
		var pt := _point_on(world.pick(all))
		var p: Vector2 = pt[0]
		if not _far_from(p, used, 15.0):
			continue
		var n := Vector2(-pt[1].y, pt[1].x)
		var h := world.track_w * 0.5 + 2.0
		world.animal_paths.append({"a": p - n * h, "b": p + n * h, "kind": world.pick(cfg.crossers)})
	for k in 16:
		var pt := _point_on(world.pick(all))
		var n := Vector2(-pt[1].y, pt[1].x)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var c: Vector2 = pt[0] + n * side * (world.track_w * 0.5 + OFF_ROAD + 9.0)
		var home := Rect2(c - Vector2(6, 6), Vector2(12, 12))
		if not _ok_spot(c, world.track_w * 0.5 + 6.0):
			continue
		world.wanderers.append({"model": "cube-pets/animal-" + world.pick(cfg.animals), "home": home, "scale": 2.4})
