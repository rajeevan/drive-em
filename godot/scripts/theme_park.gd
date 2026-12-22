class_name ThemePark
extends Node3D
## The theme park in Candy Land: a rollercoaster you can ride. Drive in through
## the gate and you hop into the front car for one big lap, then you're back on
## the road outside the gate.

signal event(kind: String)   # start / drop / end

const CAR_GAP := 4.8        # metres between coaster cars
const LIFT_SPEED := 5.5
const STATION_SPEED := 4.0
const GATE_R := 4.0

var world: World
var info := {}
var pts := PackedVector3Array()    # the track, densely sampled (world space)
var dist := PackedFloat32Array()   # distance along the track at each point
var total := 0.0
var top_y := 0.0
var _lift_end := 0.0
var _station_end := 0.0
var _station_start := 0.0
var _train: Array = []
var _s := 0.0                      # where the front car is
var _v := 0.0
var riding := false
var _ride_left := 0.0
var _cooldown := 0.0
var _dropping := false
var _clack := 0.0
var _laps := 0
const LAPS := 2

func setup(w: World) -> void:
	world = w
	info = w.theme_park
	if info.is_empty():
		return
	_make_track()
	_build_track()
	_build_station()
	_build_gate()
	_build_train()
	_s = _station_start + 2.0

## Control points in park space (x across, z from the gate (-) to the back (+)).
func _control() -> Array:
	return [
		Vector3(-10, 1.6, -20), Vector3(2, 1.6, -20), Vector3(12, 2.5, -19),   # station
		Vector3(21, 9, -12), Vector3(24, 15, -2), Vector3(23, 15.5, 6),        # lift hill
		Vector3(19, 3, 15), Vector3(9, 9, 22), Vector3(-2, 3, 24),             # drop + hill
		Vector3(-13, 8.5, 21), Vector3(-23, 5, 11), Vector3(-25, 9, -1),       # turn
		Vector3(-23, 3.5, -11), Vector3(-17, 1.8, -18),                         # back in
	]

func _to_world(p: Vector3) -> Vector3:
	# park space -> world: the gate side (-z) faces info.front
	# laid out on the town grid, then bent like the rest of the world
	var c: Vector2 = info.get("plain_center", info.center)
	var f: Vector2 = info.get("plain_front", info.front)
	var back := -f
	var side := Vector2(back.y, -back.x)
	var q := world.warp(c + side * p.x + back * p.z)
	return Vector3(q.x, p.y, q.y)

func _make_track() -> void:
	var cp := _control()
	var n := cp.size()
	pts.clear()
	for i in n:
		var p0: Vector3 = cp[(i - 1 + n) % n]
		var p1: Vector3 = cp[i]
		var p2: Vector3 = cp[(i + 1) % n]
		var p3: Vector3 = cp[(i + 2) % n]
		var steps := int(maxf(8.0, p1.distance_to(p2) / 0.6))
		for k in steps:
			var t := float(k) / steps
			# Catmull-Rom
			var t2 := t * t
			var t3 := t2 * t
			var p := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			pts.append(_to_world(p))
	dist.resize(pts.size())
	total = 0.0
	top_y = 0.0
	for i in pts.size():
		if i > 0:
			total += pts[i].distance_to(pts[i - 1])
		dist[i] = total
		top_y = maxf(top_y, pts[i].y)
	total += pts[pts.size() - 1].distance_to(pts[0])
	# sections: station = from the start to the second point, lift = up to the top
	_station_start = 0.0
	_station_end = _dist_near(_to_world(cp[1]))
	_lift_end = _dist_near(_to_world(cp[5]))

func _dist_near(p: Vector3) -> float:
	var best := 0
	for i in pts.size():
		if pts[i].distance_squared_to(p) < pts[best].distance_squared_to(p):
			best = i
	return dist[best]

## Position and direction on the track at distance s.
func sample(s: float) -> Array:
	s = fposmod(s, total)
	var lo := 0
	var hi := pts.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if dist[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	var a := pts[lo]
	var b := pts[(lo + 1) % pts.size()]
	var seg := (total - dist[lo]) if lo == pts.size() - 1 else dist[lo + 1] - dist[lo]
	var t := clampf((s - dist[lo]) / maxf(seg, 0.001), 0.0, 1.0)
	return [a.lerp(b, t), (b - a).normalized()]

func _speed_at(s: float, y: float) -> float:
	s = fposmod(s, total)
	if s < _station_end:
		return STATION_SPEED
	if s < _lift_end:
		return LIFT_SPEED
	return clampf(sqrt(maxf(0.0, 2.0 * 9.8 * (top_y + 0.6 - y))), 6.0, 19.0)

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m

## Two tube rails, sleepers and white supports, all built in code.
func _build_track() -> void:
	var rails := SurfaceTool.new()
	rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	for side in [-0.7, 0.7]:
		for i in n:
			var a := pts[i]
			var b := pts[(i + 1) % n]
			var an := pts[(i + 2) % n]
			var t0 := (b - a).normalized()
			var t1 := (an - b).normalized()
			var r0 := t0.cross(Vector3.UP).normalized()
			var r1 := t1.cross(Vector3.UP).normalized()
			var c0: Vector3 = a + r0 * side + Vector3.UP * 0.25
			var c1: Vector3 = b + r1 * side + Vector3.UP * 0.25
			# a square tube: 4 sides
			var h := 0.11
			var corners0 := [c0 + Vector3.UP * h + r0 * h, c0 + Vector3.UP * h - r0 * h, c0 - Vector3.UP * h - r0 * h, c0 - Vector3.UP * h + r0 * h]
			var corners1 := [c1 + Vector3.UP * h + r1 * h, c1 + Vector3.UP * h - r1 * h, c1 - Vector3.UP * h - r1 * h, c1 - Vector3.UP * h + r1 * h]
			for k in 4:
				var p00: Vector3 = corners0[k]
				var p01: Vector3 = corners0[(k + 1) % 4]
				var p10: Vector3 = corners1[k]
				var p11: Vector3 = corners1[(k + 1) % 4]
				for v in [p00, p10, p01, p01, p10, p11]:
					rails.add_vertex(v)
	rails.generate_normals()
	var rmi := MeshInstance3D.new()
	rmi.mesh = rails.commit()
	var rm := _mat(Color("d1495b"))
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmi.material_override = rm
	add_child(rmi)
	# sleepers and supports as MultiMeshes
	var sleepers: Array = []
	var supports: Array = []
	var next_sleeper := 0.0
	var next_support := 0.0
	for i in n:
		var d := dist[i]
		var a := pts[i]
		var t := (pts[(i + 1) % n] - a).normalized()
		if d >= next_sleeper:
			next_sleeper = d + 1.1
			var basis := Basis.looking_at(Vector3(t.x, 0, t.z).normalized() if absf(t.y) < 0.99 else Vector3.FORWARD, Vector3.UP)
			sleepers.append(Transform3D(basis, a + Vector3.UP * 0.12))
		if d >= next_support and a.y > 1.2:
			next_support = d + 4.5
			for side in [-0.7, 0.7]:
				var r := t.cross(Vector3.UP).normalized()
				var foot: Vector3 = a + r * side
				var h := a.y + 0.1
				supports.append(Transform3D(Basis.from_scale(Vector3(1, h, 1)), Vector3(foot.x, h * 0.5, foot.z)))
	var sm := BoxMesh.new()
	sm.size = Vector3(1.9, 0.12, 0.3)
	_multi(sm, sleepers, _mat(Color("4a4e57")))
	var cm := CylinderMesh.new()
	cm.top_radius = 0.13
	cm.bottom_radius = 0.16
	cm.height = 1.0
	cm.radial_segments = 8
	_multi(cm, supports, _mat(Color("eeeae2")))

func _multi(mesh: Mesh, xforms: Array, m: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = m
	add_child(mmi)

## A platform with a striped roof beside the station part of the track.
func _build_station() -> void:
	var a: Array = sample(_station_end * 0.45)
	var p: Vector3 = a[0]
	var t: Vector3 = a[1]
	var root := Node3D.new()
	root.position = Vector3(p.x, 0, p.z)
	root.rotation.y = atan2(t.x, t.z)
	add_child(root)
	var plat := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.0, 1.3, 12.0)
	plat.mesh = bm
	plat.material_override = _mat(Color("c8b89a"))
	plat.position = Vector3(-2.7, 0.65, 0)
	root.add_child(plat)
	for k in 6:
		var stripe := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(6.4, 0.3, 2.0)
		stripe.mesh = sb
		stripe.material_override = _mat(Color("d1495b") if k % 2 == 0 else Color("f4efe6"))
		stripe.position = Vector3(-1.2, 5.2, -5.0 + k * 2.0)
		root.add_child(stripe)
	for z in [-5.5, 5.5]:
		for x in [-4.0, 1.6]:
			var post := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.15
			pm.bottom_radius = 0.15
			pm.height = 5.1
			post.mesh = pm
			post.material_override = _mat(Color("eeeae2"))
			post.position = Vector3(x, 2.55, z)
			root.add_child(post)
	var lbl := Label3D.new()
	lbl.text = "ROLLERCOASTER"
	lbl.font_size = 120
	lbl.outline_size = 28
	lbl.modulate = Color(1.0, 0.8, 0.35)
	lbl.outline_modulate = Color(0.5, 0.15, 0.2)
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	lbl.position = Vector3(-1.2, 7.0, 0)
	root.add_child(lbl)

func _build_gate() -> void:
	var g: Node3D = world.scene("coaster/park-entrance").instantiate()
	g.scale = Vector3.ONE * 3.0
	var e: Vector2 = info.entrance
	g.position = Vector3(e.x, 0.04, e.y)
	var f: Vector2 = info.front
	g.rotation.y = atan2(f.x, f.y)
	add_child(g)
	var lbl := Label3D.new()
	lbl.text = "THEME PARK"
	lbl.font_size = 140
	lbl.outline_size = 30
	lbl.modulate = Color(1.0, 0.55, 0.75)
	lbl.outline_modulate = Color(0.35, 0.1, 0.3)
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	lbl.position = Vector3(e.x, 9.5, e.y)
	add_child(lbl)

func _build_train() -> void:
	for i in 3:
		var holder := Node3D.new()
		var m: Node3D = world.scene("coaster/coaster-train-front" if i == 0 else "coaster/coaster-train").instantiate()
		m.scale = Vector3.ONE * 3.0
		holder.add_child(m)
		add_child(holder)
		_train.append(holder)

func _place_train() -> void:
	for i in _train.size():
		var a: Array = sample(_s - i * CAR_GAP)
		var p: Vector3 = a[0]
		var t: Vector3 = a[1]
		var h: Node3D = _train[i]
		h.position = p + Vector3.UP * 0.3
		var up := Vector3.UP
		if absf(t.dot(up)) > 0.98:
			up = Vector3.BACK
		# the Kenney coaster cars face +Z
		h.basis = Basis.looking_at(-t, up)

## True when the car has just driven in through the gate.
func at_gate(car: Vector2) -> bool:
	return not info.is_empty() and not riding and _cooldown <= 0.0 and car.distance_to(info.entrance) < GATE_R

func start_ride() -> void:
	riding = true
	_s = _station_start + 1.0
	_v = STATION_SPEED
	_dropping = false
	_laps = 0
	event.emit("start")

func update(dt: float) -> void:
	if info.is_empty():
		return
	_cooldown = maxf(0.0, _cooldown - dt)
	var y: float = sample(_s)[0].y
	var want := _speed_at(_s, y)
	_v = move_toward(_v, want, dt * (14.0 if want > _v else 6.0))
	if not riding and fposmod(_s, total) < _station_end and fposmod(_s, total) > _station_end * 0.4:
		# waiting at the station for riders
		_v = 0.0
	var before := fposmod(_s, total)
	_s += _v * dt
	var after := fposmod(_s, total)
	if riding:
		if after > _lift_end and not _dropping and _v > 9.0:
			_dropping = true
			event.emit("drop")
		if after < _lift_end:
			_clack -= dt
			if _clack <= 0.0 and after > _station_end:
				_clack = 0.22
				event.emit("clack")
		if _v < 10.0:
			_dropping = false
		# two full laps, then stop in the station
		if after < before:
			_laps += 1
		if after < before and _laps >= LAPS:
			riding = false
			_cooldown = 3.0
			_s = _station_end * 0.5
			event.emit("end")
	_place_train()

## The camera while riding: sitting in the front car, looking down the track.
func ride_camera() -> Transform3D:
	var a: Array = sample(_s)
	var p: Vector3 = a[0]
	var ahead: Vector3 = sample(_s + 9.0)[0]
	var eye := p + Vector3.UP * 2.7
	var xf := Transform3D(Basis(), eye)
	return xf.looking_at(ahead + Vector3.UP * 0.8, Vector3.UP)
