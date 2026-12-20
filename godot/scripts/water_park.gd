class_name WaterPark
extends Node3D
## The water park at Sunny Beach. Drive in through the gate and your own car
## rides a conveyor up the slide tower, whooshes down a twisty water slide,
## splashes into the big pool and zooms round it like a jet ski, then comes
## back out onto the road.

signal event(kind: String)   # start / top / splash / end

const GATE_R := 4.5
const SLIDE_R := 2.1          # radius of the slide's half-pipe

var world: World
var info := {}
var pts := PackedVector3Array()
var dist := PackedFloat32Array()
var total := 0.0
var top_y := 0.0
var _lift_start := 0.0
var _slide_start := 0.0
var _pool_start := 0.0
var _exit_start := 0.0
var riding := false
var _s := 0.0
var _v := 0.0
var _cooldown := 0.0
var _t := 0.0
var _said_top := false
var _said_splash := false
var _splash_cd := 0.0
var effects: Effects

## Control points in park space: x across, y up, z from the gate (-) to the back (+).
## Index 1-5 lift, 5-15 slide, 15-20 pool, then out.
func _control() -> Array:
	return [
		Vector3(-2, 0.1, -29), Vector3(8, 0.2, -24),                                  # in through the gate
		Vector3(15, 1.5, -18), Vector3(21, 6.0, -9), Vector3(23, 11.0, 1), Vector3(21, 15.0, 10),   # up the tower
		Vector3(13, 14.2, 17), Vector3(3, 12.6, 21), Vector3(-7, 10.8, 18), Vector3(-10, 9.0, 10),
		Vector3(-4, 7.6, 4), Vector3(6, 6.2, 7), Vector3(8, 4.8, 15), Vector3(-1, 3.4, 23),
		Vector3(-13, 2.0, 19), Vector3(-19, 0.25, 6),                                  # down the slide
		Vector3(-25, 0.2, -4), Vector3(-19, 0.2, -15), Vector3(-8, 0.2, -12), Vector3(-7, 0.2, -2),
		Vector3(-15, 0.2, 0),                                                          # round the pool
		Vector3(-12, 0.2, -10), Vector3(-6, 0.1, -22), Vector3(-2, 0.1, -30),         # and out
	]

func setup(w: World, fx: Effects) -> void:
	world = w
	effects = fx
	info = w.water_park
	if info.is_empty():
		return
	_make_path()
	_build_lift()
	_build_slide()
	_build_tower()
	_build_pool()
	_build_gate()

func _to_world(p: Vector3) -> Vector3:
	var c: Vector2 = info.get("plain_center", info.center)
	var f: Vector2 = info.get("plain_front", info.front)
	var back := -f
	var side := Vector2(back.y, -back.x)
	var q := world.warp(c + side * p.x + back * p.z)
	return Vector3(q.x, p.y, q.y)

func _make_path() -> void:
	var cp := _control()
	var n := cp.size()
	var marks := {}
	for i in n - 1:
		var p0: Vector3 = cp[maxi(i - 1, 0)]
		var p1: Vector3 = cp[i]
		var p2: Vector3 = cp[i + 1]
		var p3: Vector3 = cp[mini(i + 2, n - 1)]
		marks[i] = pts.size()
		var steps := int(maxf(6.0, p1.distance_to(p2) / 0.5))
		for k in steps:
			var t := float(k) / steps
			var t2 := t * t
			var t3 := t2 * t
			var p := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			pts.append(_to_world(p))
	pts.append(_to_world(cp[n - 1]))
	marks[n - 1] = pts.size() - 1
	dist.resize(pts.size())
	total = 0.0
	for i in pts.size():
		if i > 0:
			total += pts[i].distance_to(pts[i - 1])
		dist[i] = total
		top_y = maxf(top_y, pts[i].y)
	_lift_start = dist[marks[1]]
	_slide_start = dist[marks[5]]
	_pool_start = dist[marks[15]]
	_exit_start = dist[marks[20]]

func sample(s: float) -> Array:
	s = clampf(s, 0.0, total)
	var lo := 0
	var hi := pts.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if dist[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	var a := pts[lo]
	var b := pts[mini(lo + 1, pts.size() - 1)]
	var seg := dist[mini(lo + 1, pts.size() - 1)] - dist[lo]
	var t := clampf((s - dist[lo]) / maxf(seg, 0.001), 0.0, 1.0)
	var d := (b - a).normalized() if b != a else (pts[lo] - pts[maxi(lo - 1, 0)]).normalized()
	return [a.lerp(b, t), d]

func _speed_at(s: float, y: float) -> float:
	if s < _lift_start:
		return 5.0
	if s < _slide_start:
		return 4.5
	if s < _pool_start:
		return clampf(sqrt(maxf(0.0, 2.0 * 9.8 * (top_y + 0.5 - y))) * 0.8, 5.0, 15.0)
	if s < _exit_start:
		return 9.0
	return 5.0

func _mat(c: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

## The frame at a path point: [right, up] (up tilts with the slope).
func _frame(i: int) -> Array:
	var a := pts[maxi(i - 1, 0)]
	var b := pts[mini(i + 1, pts.size() - 1)]
	var t := (b - a).normalized()
	var right := t.cross(Vector3.UP).normalized()
	var up := right.cross(t).normalized()
	return [right, up]

func _range_idx(s0: float, s1: float) -> Array:
	var out := []
	for i in pts.size():
		if dist[i] >= s0 - 0.01 and dist[i] <= s1 + 0.01:
			out.append(i)
	return out

## A dark belt with yellow side rails, on posts.
func _build_lift() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx := _range_idx(_lift_start - 2.0, _slide_start + 1.0)
	var posts := []
	var next_post := 0.0
	for k in idx.size() - 1:
		var i: int = idx[k]
		var j: int = idx[k + 1]
		var fi := _frame(i)
		var fj := _frame(j)
		for part in [[-1.6, 1.6, 0.0, Color("4a4e57")], [-1.8, -1.5, 0.45, Color("ffbe0b")], [1.5, 1.8, 0.45, Color("ffbe0b")]]:
			var a0: Vector3 = pts[i] + fi[0] * part[0] + fi[1] * part[2]
			var a1: Vector3 = pts[i] + fi[0] * part[1] + fi[1] * part[2]
			var b0: Vector3 = pts[j] + fj[0] * part[0] + fj[1] * part[2]
			var b1: Vector3 = pts[j] + fj[0] * part[1] + fj[1] * part[2]
			for v in [a0, b0, b1, a0, b1, a1]:
				st.set_color(part[3])
				st.add_vertex(v)
		if dist[i] >= next_post and pts[i].y > 1.0:
			next_post = dist[i] + 4.0
			posts.append(pts[i])
	st.generate_normals()
	_add_mesh(st, true)
	_posts(posts)

## The twisty water slide: a striped half-pipe with water running down it.
func _build_slide() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx := _range_idx(_slide_start - 1.0, _pool_start + 2.0)
	var seg := 12
	var posts := []
	var next_post := 0.0
	var cols := [Color("2f9bff"), Color("ffd23f")]
	for k in idx.size() - 1:
		var i: int = idx[k]
		var j: int = idx[k + 1]
		var fi := _frame(i)
		var fj := _frame(j)
		var col: Color = cols[int(dist[i] / 3.0) % 2]
		for q in seg:
			var a0 := -1.9 + 3.8 * q / seg
			var a1 := -1.9 + 3.8 * (q + 1) / seg
			var pa := [_ring(i, fi, a0), _ring(i, fi, a1), _ring(j, fj, a1), _ring(j, fj, a0)]
			for v in [pa[0], pa[3], pa[2], pa[0], pa[2], pa[1]]:
				st.set_color(col)
				st.add_vertex(v)
		# a strip of water along the bottom
		var w0: Vector3 = pts[i] + fi[1] * 0.12
		var w1: Vector3 = pts[j] + fj[1] * 0.12
		for v in [w0 - fi[0] * 0.9, w1 - fj[0] * 0.9, w1 + fj[0] * 0.9, w0 - fi[0] * 0.9, w1 + fj[0] * 0.9, w0 + fi[0] * 0.9]:
			water.set_color(Color(0.6, 0.85, 1.0))
			water.add_vertex(v)
		if dist[i] >= next_post and pts[i].y > 1.0:
			next_post = dist[i] + 4.5
			posts.append(pts[i])
	st.generate_normals()
	_add_mesh(st, true)
	water.generate_normals()
	var wm := _add_mesh(water, true)
	var m := wm.material_override as StandardMaterial3D
	m.emission_enabled = true
	m.emission = Color(0.25, 0.45, 0.6)
	_posts(posts)

func _ring(i: int, f: Array, a: float) -> Vector3:
	var right: Vector3 = f[0]
	var up: Vector3 = f[1]
	var centre: Vector3 = pts[i] + up * SLIDE_R
	return centre + (right * sin(a) - up * cos(a)) * SLIDE_R

func _add_mesh(st: SurfaceTool, vcol: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := _mat(Color.WHITE, 0.6)
	m.vertex_color_use_as_albedo = vcol
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)
	return mi

func _posts(at: Array) -> void:
	var xf := []
	for p in at:
		var h: float = p.y
		xf.append(Transform3D(Basis.from_scale(Vector3(1, h, 1)), Vector3(p.x, h * 0.5, p.z)))
	if xf.is_empty():
		return
	var cm := CylinderMesh.new()
	cm.top_radius = 0.18
	cm.bottom_radius = 0.22
	cm.height = 1.0
	cm.radial_segments = 8
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cm
	mm.instance_count = xf.size()
	for k in xf.size():
		mm.set_instance_transform(k, xf[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat(Color("eeeae2"))
	add_child(mmi)

## The tower at the top of the lift: four legs, a deck and a striped roof.
func _build_tower() -> void:
	var top: Vector3 = sample(_slide_start)[0]
	var root := Node3D.new()
	root.position = Vector3(top.x, 0, top.z)
	add_child(root)
	var deck := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(6.5, 0.5, 6.5)
	deck.mesh = bm
	deck.material_override = _mat(Color("f4a261"))
	deck.position = Vector3(0, top.y - 0.3, 0)
	root.add_child(deck)
	for sx in [-2.8, 2.8]:
		for sz in [-2.8, 2.8]:
			var leg := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.5, top.y, 0.5)
			leg.mesh = lm
			leg.material_override = _mat(Color("eeeae2"))
			leg.position = Vector3(sx, top.y * 0.5, sz)
			root.add_child(leg)
	var roof := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.2
	rm.bottom_radius = 4.6
	rm.height = 2.4
	rm.radial_segments = 12
	roof.mesh = rm
	roof.material_override = _mat(Color("e63946"))
	roof.position = Vector3(0, top.y + 4.4, 0)
	root.add_child(roof)
	for k in 4:
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.1; pm.bottom_radius = 0.1; pm.height = 3.2
		pole.mesh = pm
		pole.material_override = _mat(Color.WHITE)
		pole.position = Vector3(2.6 if k % 2 == 0 else -2.6, top.y + 1.6, 2.6 if k < 2 else -2.6)
		root.add_child(pole)

func _build_pool() -> void:
	var c := _to_world(Vector3(World.WP_POOL.x, 0, World.WP_POOL.z))
	var w := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = World.WP_POOL_R
	cm.bottom_radius = World.WP_POOL_R
	cm.height = 0.1
	cm.radial_segments = 40
	w.mesh = cm
	w.position = Vector3(c.x, 0.14, c.z)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	mat.set_shader_parameter("deep", Color(0.2, 0.62, 0.85))
	mat.set_shader_parameter("shallow", Color(0.45, 0.85, 0.95))
	w.material_override = mat
	add_child(w)
	var rim := MeshInstance3D.new()
	var rmesh := CylinderMesh.new()
	rmesh.top_radius = World.WP_POOL_R + 1.6
	rmesh.bottom_radius = World.WP_POOL_R + 1.8
	rmesh.height = 0.1
	rmesh.radial_segments = 40
	rim.mesh = rmesh
	rim.position = Vector3(c.x, 0.07, c.z)
	rim.material_override = _mat(Color("f1f1ec"))
	add_child(rim)
	# a lifebuoy floating about
	for k in 3:
		var a := k * TAU / 3.0
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.35
		tm.outer_radius = 0.7
		ring.mesh = tm
		ring.material_override = _mat(Color("ff595e") if k % 2 == 0 else Color("ffca3a"))
		ring.position = Vector3(c.x + cos(a) * 6.0, 0.25, c.z + sin(a) * 6.0)
		add_child(ring)

func _build_gate() -> void:
	var e: Vector2 = info.entrance
	var f: Vector2 = info.front
	# a friendly arch across the way in: two striped pillars and a wavy blue band
	var g := Node3D.new()
	g.position = Vector3(e.x, 0.0, e.y)
	g.rotation.y = atan2(f.x, f.y)
	add_child(g)
	for side in [-1.0, 1.0]:
		for k in 4:
			var cm := CylinderMesh.new()
			cm.top_radius = 0.55
			cm.bottom_radius = 0.6
			cm.height = 1.6
			var post := MeshInstance3D.new()
			post.mesh = cm
			post.material_override = _mat(Color(0.95, 0.95, 0.97) if k % 2 == 0 else Color(0.25, 0.6, 0.95))
			post.position = Vector3(side * 4.6, 0.8 + k * 1.6, 0)
			g.add_child(post)
		var ball := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.8
		sm.height = 1.6
		ball.mesh = sm
		ball.material_override = _mat(Color(1.0, 0.8, 0.2))
		ball.position = Vector3(side * 4.6, 7.0, 0)
		g.add_child(ball)
	var band := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(10.4, 1.3, 0.7)
	band.mesh = bm
	band.material_override = _mat(Color(0.2, 0.55, 0.92))
	band.position = Vector3(0, 6.2, 0)
	g.add_child(band)
	var lbl := Label3D.new()
	lbl.text = "WATER PARK"
	lbl.font_size = 140
	lbl.outline_size = 30
	lbl.modulate = Color(0.55, 0.9, 1.0)
	lbl.outline_modulate = Color(0.05, 0.2, 0.45)
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	lbl.position = Vector3(e.x, 8.6, e.y)
	add_child(lbl)

func at_gate(car: Vector2) -> bool:
	return not info.is_empty() and not riding and _cooldown <= 0.0 and car.distance_to(info.entrance) < GATE_R

func start_ride() -> void:
	riding = true
	_s = 0.0
	_v = 4.0
	_said_top = false
	_said_splash = false
	event.emit("start")

## Moves the car along the ride (the car's own position, heading and height).
func update(dt: float, car: CarPhysics) -> void:
	_t += dt
	_cooldown = maxf(0.0, _cooldown - dt)
	if not riding:
		return
	var a: Array = sample(_s)
	var p: Vector3 = a[0]
	var d: Vector3 = a[1]
	var want := _speed_at(_s, p.y)
	_v = move_toward(_v, want, dt * (9.0 if want > _v else 5.0))
	_s += _v * dt
	a = sample(_s)
	p = a[0]
	d = a[1]
	var flat := Vector2(d.x, d.z)
	car.x = p.x
	car.z = p.z
	if flat.length() > 0.05:
		car.heading = atan2(flat.x, flat.y)
		car.move_heading = car.heading
	car.ground_slope = d.y / maxf(flat.length(), 0.2)
	car.speed = _v
	car.hop = p.y
	car.ground_h = p.y
	car.wheel_spin += _v * dt / 0.48
	if _s >= _slide_start and not _said_top:
		_said_top = true
		event.emit("top")
	var in_pool := _s >= _pool_start and _s < _exit_start + 4.0
	if in_pool:
		car.hop = p.y + 0.12 * sin(_t * 5.0)
		car.ground_slope = 0.04 * sin(_t * 3.0)
		_splash_cd -= dt
		if _splash_cd <= 0.0 and effects and effects.is_inside_tree():
			_splash_cd = 0.12
			effects.splash(Vector3(p.x, 0.2, p.z) - Vector3(d.x, 0, d.z) * 2.0, Color(0.85, 0.95, 1.0))
	if _s >= _pool_start and not _said_splash:
		_said_splash = true
		if effects and effects.is_inside_tree():
			effects.splash(Vector3(p.x, 0.3, p.z), Color(0.8, 0.95, 1.0))
			effects.splash(Vector3(p.x + 1.5, 0.3, p.z), Color(0.8, 0.95, 1.0))
		event.emit("splash")
	if _s >= total - 0.05:
		riding = false
		_cooldown = 4.0
		car.hop = 0.0
		car.ground_h = 0.0
		car.ground_slope = 0.0
		event.emit("end")

## Behind and above the car, looking where it's going.
func ride_camera(car: CarPhysics) -> Transform3D:
	var a: Array = sample(_s)
	var d: Vector3 = a[1]
	var flat := Vector3(d.x, 0, d.z)
	if flat.length() < 0.05:
		flat = Vector3(sin(car.heading), 0, cos(car.heading))
	flat = flat.normalized()
	var p := Vector3(car.x, car.hop, car.z)
	var ahead: Vector3 = sample(_s + 7.0)[0]
	var eye := p - flat * 8.5 + Vector3.UP * 4.5
	return Transform3D(Basis(), eye).looking_at(ahead.lerp(p, 0.4) + Vector3.UP * 1.0, Vector3.UP)
