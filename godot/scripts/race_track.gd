class_name RaceTrack
extends RefCounted
## The toy race track map: a long orange plastic track on little legs, with a
## loop-the-loop, a jump over a gap, a tunnel, banked turns and boost pads. The
## track is one closed 3D line (sampled every metre) with an "up" for every
## point, so cars can ride round the loop. Racing itself is in race_game.gd.

const W := 11.0           # track width
const LIP := 0.55         # height of the raised edges
const THICK := 0.35
const STEP := 1.0
const LOOP_R := 9.0
const LOOP_SHIFT := 12.5  # the loop's way out sits beside its way in
const ORANGE := Color("ff7a1a")
const ORANGE_DARK := Color("d95f0e")
const UNDER := Color("b44f12")

## Track centre line (x, height, z). Closed, driven in this order.
const CTRL := [
	Vector3(-150, 1, -60), Vector3(-150, 1, 20), Vector3(-148, 1, 80),
	Vector3(-130, 1.5, 135), Vector3(-80, 2, 160), Vector3(-30, 1.5, 140),
	Vector3(10, 1, 100), Vector3(50, 1, 95), Vector3(95, 2, 130),
	Vector3(150, 5, 145), Vector3(192, 8, 105), Vector3(202, 10, 40),
	Vector3(202, 10, -15), Vector3(196, 9, -75), Vector3(170, 6, -130),
	Vector3(120, 3, -165), Vector3(60, 1, -178), Vector3(0, 1, -180),
	Vector3(-60, 1, -176), Vector3(-115, 1, -158), Vector3(-146, 1, -118),
]
const FINISH_AT := Vector2(-150, -40)
const LOOP_AT := Vector2(25, -179)
const JUMP_AT := Vector2(202, 30)
const TUNNEL_AT := Vector2(30, 97)

var world: World
var pts := PackedVector3Array()
var ups := PackedVector3Array()
var fwds := PackedVector3Array()
var rights := PackedVector3Array()
var total := 0.0
var gaps: Array = []       # [s0, s1]: no track here (a jump)
var jumps: Array = []      # [s0, s1]: the whole hump
var tunnels: Array = []    # [s0, s1]
var loop_range := Vector2.ZERO
var boosts: Array = []     # s of each boost pad
var map_line := PackedVector2Array()
var star_rows: Array = []  # [s, u] of each star

# ------------------------------------------------------------------ the line

func build(w: World) -> void:
	world = w
	w.race_track = self
	_make_line()
	_choose_features()
	_build_track_mesh()
	_build_tunnels()
	_build_boost_pads()
	_build_legs()
	_build_finish()
	_scenery()
	var p0 := sample(-12.0)
	w.start_pos = Vector2(p0[0].x, p0[0].z)
	w.start_dir = Vector2(p0[1].x, p0[1].z).normalized()

static func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

func _make_line() -> void:
	# 1. a dense closed curve through the control points
	var raw: Array = []
	var n := CTRL.size()
	for i in n:
		var a: Vector3 = CTRL[(i - 1 + n) % n]
		var b: Vector3 = CTRL[i]
		var c: Vector3 = CTRL[(i + 1) % n]
		var d: Vector3 = CTRL[(i + 2) % n]
		var steps := int(b.distance_to(c) * 4.0)
		for k in steps:
			raw.append(_catmull(a, b, c, d, float(k) / steps))
	# start the line at the finish
	var best := 0
	for i in raw.size():
		var q: Vector3 = raw[i]
		if Vector2(q.x, q.z).distance_to(FINISH_AT) < Vector2(raw[best].x, raw[best].z).distance_to(FINISH_AT):
			best = i
	raw = raw.slice(best) + raw.slice(0, best)
	var flat := _resample(raw, [], true)
	var fp: Array = flat[0]
	# 2. bank the turns a little and work out "up" everywhere
	var m := fp.size()
	var heads := []
	for i in m:
		var t: Vector3 = (fp[(i + 1) % m] - fp[(i - 1 + m) % m])
		heads.append(atan2(t.x, t.z))
	var bank := []
	for i in m:
		var turn := 0.0
		for k in range(-8, 9):
			var h0: float = heads[(i + k - 1 + m) % m]
			var h1: float = heads[(i + k + 1 + m) % m]
			turn += wrapf(h1 - h0, -PI, PI) * 0.5
		turn /= 17.0
		bank.append(clampf(-turn * 22.0, -0.42, 0.42))
	var up_list := []
	for i in m:
		var t: Vector3 = (fp[(i + 1) % m] - fp[(i - 1 + m) % m]).normalized()
		var u: Vector3 = (Vector3.UP - t * t.dot(Vector3.UP)).normalized()
		up_list.append(u.rotated(t, bank[i]))
	# 3. the loop-the-loop, spliced in on the long back straight
	var li := _nearest(fp, LOOP_AT)
	var lp: Vector3 = fp[li]
	var lf: Vector3 = (fp[li + 1] - fp[li - 1])
	lf.y = 0.0
	lf = lf.normalized()
	var lr: Vector3 = lf.cross(Vector3.UP).normalized()
	var blend := 34
	var pts_out := []
	var ups_out := []
	var loop_at_out := 0
	for i in m:
		var p: Vector3 = fp[i]
		var off := 0.0
		if i > li - blend and i <= li:
			off = -LOOP_SHIFT * 0.5 * smoothstep(float(li - blend), float(li), float(i))
		elif i > li and i < li + blend:
			off = LOOP_SHIFT * 0.5 * (1.0 - smoothstep(float(li), float(li + blend), float(i)))
		pts_out.append(p + lr * off)
		ups_out.append(up_list[i])
		if i == li:
			loop_at_out = pts_out.size() - 1
			var steps := int(TAU * LOOP_R * 4.0)
			var centre := p + Vector3.UP * LOOP_R
			for k in range(1, steps):
				var th := TAU * k / steps
				var side := LOOP_SHIFT * (float(k) / steps - 0.5)
				pts_out.append(centre + (lf * sin(th) - Vector3.UP * cos(th)) * LOOP_R + lr * side)
				ups_out.append((-lf * sin(th) + Vector3.UP * cos(th)).normalized())
	# 4. even one-metre steps, with a forward and a right for every point
	var res := _resample(pts_out, ups_out, true)
	var P: Array = res[0]
	var U: Array = res[1]
	var count := P.size()
	pts.resize(count)
	ups.resize(count)
	fwds.resize(count)
	rights.resize(count)
	for i in count:
		var f: Vector3 = (P[(i + 1) % count] - P[(i - 1 + count) % count]).normalized()
		var u: Vector3 = U[i]
		var r := f.cross(u).normalized()
		u = r.cross(f).normalized()
		pts[i] = P[i]
		fwds[i] = f
		ups[i] = u
		rights[i] = r
	total = count * STEP
	# where the loop ended up
	var ls := 0.0
	for i in loop_at_out:
		ls += (pts_out[i] as Vector3).distance_to(pts_out[i + 1])
	loop_range = Vector2(ls - 3.0, ls + TAU * LOOP_R + 3.0)
	for i in range(0, count, 3):
		map_line.append(Vector2(P[i].x, P[i].z))
	map_line.append(map_line[0])

func _nearest(arr: Array, q: Vector2) -> int:
	var best := 0
	var bd := INF
	for i in arr.size():
		var d := Vector2(arr[i].x, arr[i].z).distance_squared_to(q)
		if d < bd:
			bd = d
			best = i
	return best

## Points (and ups) at even STEP spacing along a closed line.
func _resample(src: Array, src_up: Array, closed: bool) -> Array:
	var out := []
	var out_up := []
	var n := src.size()
	var seg := n if closed else n - 1
	var carry := 0.0
	for i in seg:
		var a: Vector3 = src[i]
		var b: Vector3 = src[(i + 1) % n]
		var l := a.distance_to(b)
		var t := carry
		while t < l:
			var f := t / maxf(l, 1e-4)
			out.append(a.lerp(b, f))
			if not src_up.is_empty():
				out_up.append((src_up[i] as Vector3).slerp(src_up[(i + 1) % n], f).normalized())
			t += STEP
		carry = t - l
	return [out, out_up]

## [position, forward, up, right] at distance s (wraps round the lap).
func sample(s: float) -> Array:
	var count := pts.size()
	var x := fposmod(s, total) / STEP
	var i := int(x) % count
	var j := (i + 1) % count
	var f := x - floorf(x)
	var r: Vector3 = rights[i].lerp(rights[j], f).normalized()
	var u: Vector3 = ups[i].lerp(ups[j], f).normalized()
	return [pts[i].lerp(pts[j], f), fwds[i].lerp(fwds[j], f).normalized(), u, r]

func point(s: float, u: float) -> Vector3:
	var a := sample(s)
	return a[0] + (a[3] as Vector3) * u

func in_ranges(s: float, ranges: Array) -> bool:
	var q := fposmod(s, total)
	for r in ranges:
		if q >= r[0] and q <= r[1]:
			return true
	return false

func in_loop(s: float) -> bool:
	var q := fposmod(s, total)
	return q >= loop_range.x and q <= loop_range.y

func _s_near(q: Vector2) -> float:
	var best := 0
	var bd := INF
	for i in pts.size():
		if in_loop(i * STEP):
			continue
		var d := Vector2(pts[i].x, pts[i].z).distance_squared_to(q)
		if d < bd:
			bd = d
			best = i
	return best * STEP

# ------------------------------------------------------------------ features

func _choose_features() -> void:
	# a hump with a gap in the middle: the cars fly over it
	var js := _s_near(JUMP_AT) - 15.0
	var jl := 34.0
	jumps.append([js, js + jl])
	gaps.append([js + jl * 0.36, js + jl * 0.7])
	var i0 := int(js / STEP)
	var i1 := int((js + jl) / STEP)
	for i in range(i0, i1 + 1):
		var t := float(i - i0) / float(i1 - i0)
		pts[i] = pts[i] + Vector3.UP * 5.5 * sin(PI * t) * (1.0 - 0.25 * t)
	for i in range(i0 - 2, i1 + 3):
		var f: Vector3 = (pts[i + 1] - pts[i - 1]).normalized()
		var r: Vector3 = f.cross(Vector3.UP).normalized()
		fwds[i] = f
		rights[i] = r
		ups[i] = r.cross(f).normalized()
	var ts := _s_near(TUNNEL_AT)
	tunnels.append([ts - 26.0, ts + 26.0])
	# boost pads on the straights before the fun bits
	for q in [32.0, js - 45.0, loop_range.x - 40.0, _s_near(Vector2(-80, 160)), _s_near(Vector2(110, -170)) - 30.0]:
		boosts.append(fposmod(q, total))
	# rows of stars to steer through
	var rng := world.rng
	var s := 60.0
	while s < total - 30.0:
		if not in_loop(s) and not in_loop(s + 10.0) and not in_ranges(s, jumps) and not in_ranges(s + 10.0, jumps):
			var u := rng.randf_range(-3.2, 3.2)
			for k in 4:
				star_rows.append([s + k * 3.5, u])
		s += rng.randf_range(55.0, 80.0)

# ------------------------------------------------------------------ meshes

func _mat(vcol: bool, rough := 0.55) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = vcol
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## One triangle facing n (the winding is worked out here).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for v in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	_tri(st, a, b, c, n, col)
	_tri(st, a, c, d, n, col)

func _commit(st: SurfaceTool, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	world.add_child(mi)
	return mi

func _build_track_mesh() -> void:
	var count := pts.size()
	# a few pieces, so each can be culled when off screen
	var chunk := 80
	var hw := W * 0.5
	for c0 in range(0, count, chunk):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(c0, mini(c0 + chunk, count)):
			var j := (i + 1) % count
			var s := i * STEP
			if in_ranges(s, gaps) or in_ranges(s + STEP, gaps):
				continue
			var pa: Vector3 = pts[i]
			var pb: Vector3 = pts[j]
			var ua: Vector3 = ups[i]
			var ub: Vector3 = ups[j]
			var ra: Vector3 = rights[i]
			var rb: Vector3 = rights[j]
			var n := ua.lerp(ub, 0.5).normalized()
			# toy track pieces clip together every 6 m: a thin darker joint
			var joint := fmod(s, 6.0) < STEP * 0.9
			var top := ORANGE_DARK if joint else ORANGE
			if in_ranges(s, jumps):
				# the jump ramps are striped yellow and red
				top = Color("ffd23f") if int(s / 2.0) % 2 == 0 else Color("ff4d4d")
			_quad(st, pa - ra * hw, pa + ra * hw, pb + rb * hw, pb - rb * hw, n, top)
			# dashed white line down the middle
			if fmod(s, 8.0) < 4.0:
				var lift := 0.03
				_quad(st, pa - ra * 0.18 + ua * lift, pa + ra * 0.18 + ua * lift, pb + rb * 0.18 + ub * lift, pb - rb * 0.18 + ub * lift, n, Color(1, 0.93, 0.8))
			# underneath
			_quad(st, pa - ra * hw - ua * THICK, pa + ra * hw - ua * THICK, pb + rb * hw - ub * THICK, pb - rb * hw - ub * THICK, -n, UNDER)
			# raised edges: inner face, top, outer face (down to the underside)
			for side in [-1.0, 1.0]:
				var ea: Vector3 = pa + ra * hw * side
				var eb: Vector3 = pb + rb * hw * side
				var wa: Vector3 = ra * 0.35 * side
				var wb: Vector3 = rb * 0.35 * side
				var lip_col := Color("2e7bff") if int(s / 6.0) % 2 == 0 else Color("f4f4f4")
				var nr: Vector3 = ra * side
				_quad(st, ea, eb, eb + ub * LIP, ea + ua * LIP, -nr, ORANGE_DARK)
				_quad(st, ea + ua * LIP, eb + ub * LIP, eb + ub * LIP + wb, ea + ua * LIP + wa, n, lip_col)
				_quad(st, ea + wa + ua * LIP, eb + wb + ub * LIP, eb + wb - ub * THICK, ea + wa - ua * THICK, nr, ORANGE_DARK)
		_commit(st, _mat(true))
	# end caps at the jump so the edges look solid
	var cap := SurfaceTool.new()
	cap.begin(Mesh.PRIMITIVE_TRIANGLES)
	for g in gaps:
		for k in 2:
			var s: float = (floorf(g[0] / STEP) - 0.0) * STEP if k == 0 else (ceilf(g[1] / STEP) + 1.0) * STEP
			var i := int(s / STEP) % count
			if k == 0:
				i = (i - 1 + count) % count
			var p: Vector3 = pts[i]
			var r: Vector3 = rights[i]
			var u: Vector3 = ups[i]
			var f: Vector3 = fwds[i] * (1.0 if k == 0 else -1.0)
			_quad(cap, p - r * (hw + 0.35) - u * THICK, p + r * (hw + 0.35) - u * THICK, p + r * (hw + 0.35) + u * 0.02, p - r * (hw + 0.35) + u * 0.02, f, UNDER)
	_commit(cap, _mat(true))

func _build_tunnels() -> void:
	var count := pts.size()
	var R := W * 0.5 + 1.4
	var seg := 14
	for t in tunnels:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var i0 := int(t[0] / STEP)
		var i1 := int(t[1] / STEP)
		for i in range(i0, i1):
			var a := i % count
			var b := (i + 1) % count
			var stripe := Color("3a86ff") if (i / 4) % 2 == 0 else Color("ffbe0b")
			for k in seg:
				var a0 := PI * k / seg
				var a1 := PI * (k + 1) / seg
				var va := []
				for pair in [[a, a0], [b, a0], [b, a1], [a, a1]]:
					var ii: int = pair[0]
					var ang: float = pair[1]
					va.append(pts[ii] - ups[ii] * 0.2 + rights[ii] * cos(ang) * R + ups[ii] * sin(ang) * R * 0.85)
				var mid: Vector3 = (va[0] + va[2]) * 0.5
				var centre: Vector3 = pts[a] + ups[a] * 1.0
				var out: Vector3 = (mid - centre).normalized()
				_quad(st, va[0], va[1], va[2], va[3], out, stripe)
				# inside: darker, with a strip of lights along the top
				var inner := Color(0.16, 0.18, 0.25)
				if k == seg / 2 and i % 3 == 0:
					inner = Color(1.0, 0.95, 0.7)
				var shrink := []
				for v in va:
					shrink.append(centre + (v - centre) * 0.97)
				_quad(st, shrink[0], shrink[1], shrink[2], shrink[3], -out, inner)
		var mi := _commit(st, _mat(true, 0.8))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# a sign over each end
		for k in 2:
			var s: float = t[0] if k == 0 else t[1]
			var a := sample(s)
			var lbl := Label3D.new()
			lbl.text = "TUNNEL" if k == 0 else "WOOHOO!"
			lbl.font_size = 120
			lbl.outline_size = 26
			lbl.pixel_size = 0.014
			lbl.modulate = Color(1, 0.95, 0.4)
			lbl.outline_modulate = Color(0.1, 0.15, 0.4)
			lbl.position = a[0] + (a[2] as Vector3) * (R * 0.85 + 1.2)
			var f: Vector3 = a[1]
			lbl.rotation.y = atan2(f.x, f.z) + (PI if k == 0 else 0.0)
			world.add_child(lbl)

func _build_boost_pads() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in boosts:
		for k in 3:
			var s: float = b + k * 1.8
			var a := sample(s)
			var c := sample(s + 1.4)
			var p: Vector3 = a[0] + (a[2] as Vector3) * 0.05
			var q: Vector3 = c[0] + (c[2] as Vector3) * 0.05
			var r: Vector3 = a[3]
			var n: Vector3 = a[2]
			var col := Color(1.0, 0.9, 0.1) if k % 2 == 0 else Color(1.0, 0.25, 0.3)
			# a chevron pointing forwards
			for side in [-1.0, 1.0]:
				var o: Vector3 = r * side
				_quad(st, p + o * 3.6, p + o * 2.6, q + o * 0.5, q + o * 1.5, n, col)
				_tri(st, q + o * 1.5, q + o * 0.5, q, n, col)
				_tri(st, q + o * 0.5, q - o * 0.0 + (q - p).normalized() * 0.6, q, n, col)
	var mi := _commit(st, _mat(true, 0.4))
	var m := mi.material_override as StandardMaterial3D
	m.emission_enabled = true
	m.emission = Color(0.6, 0.45, 0.1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Little legs under the track (and tall ones under the high parts).
func _build_legs() -> void:
	var xf := []
	var count := pts.size()
	for i in range(0, count, 7):
		var s := i * STEP
		if in_loop(s) or in_ranges(s, gaps):
			continue
		var u: Vector3 = ups[i]
		if u.y < 0.8:
			continue
		for side in [-1.0, 1.0]:
			var top: Vector3 = pts[i] + rights[i] * side * (W * 0.5 - 0.6) - u * THICK
			var h := top.y
			if h < 0.2:
				continue
			xf.append(Transform3D(Basis.from_scale(Vector3(1, h, 1)), Vector3(top.x, h * 0.5, top.z)))
	# the loop stands on two big feet
	var la := sample(loop_range.x + 3.0)
	var lc: Vector3 = la[0] + (la[3] as Vector3) * LOOP_SHIFT * 0.5
	for side in [-1.0, 1.0]:
		for k in 3:
			var p: Vector3 = lc + (la[3] as Vector3) * side * (LOOP_SHIFT * 0.5 + W * 0.5 + 1.0) + (la[1] as Vector3) * (k - 1) * LOOP_R * 0.9
			var h := LOOP_R * (1.0 + 0.9 * (1.0 if k == 1 else 0.45))
			xf.append(Transform3D(Basis.from_scale(Vector3(1.6, h, 1.6)), Vector3(p.x, h * 0.5, p.z)))
	var cm := CylinderMesh.new()
	cm.top_radius = 0.22
	cm.bottom_radius = 0.3
	cm.height = 1.0
	cm.radial_segments = 8
	cm.rings = 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cm
	mm.instance_count = xf.size()
	for k in xf.size():
		mm.set_instance_transform(k, xf[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("2e7bff")
	m.roughness = 0.6
	mmi.material_override = m
	world.add_child(mmi)
	# loop braces: a bar across the loop's feet
	for k in [0, 2]:
		var p: Vector3 = lc + (la[1] as Vector3) * (k - 1) * LOOP_R * 0.9
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(LOOP_SHIFT + W + 2.0, 0.5, 0.5)
		bar.mesh = bm
		bar.material_override = m
		bar.position = p + Vector3.UP * (LOOP_R * 1.4)
		bar.rotation.y = atan2(la[1].x, la[1].z)
		world.add_child(bar)

func _build_finish() -> void:
	var a := sample(0.0)
	var p: Vector3 = a[0]
	var f: Vector3 = a[1]
	var r: Vector3 = a[3]
	var u: Vector3 = a[2]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := 12
	var cw := W / cells
	for row in 3:
		for k in cells:
			var o0 := -W * 0.5 + k * cw
			var b0 := p + r * o0 + f * (row - 1.5) * cw + u * 0.04
			var col := Color.WHITE if (k + row) % 2 == 0 else Color(0.1, 0.1, 0.12)
			_quad(st, b0, b0 + r * cw, b0 + r * cw + f * cw, b0 + f * cw, u, col)
	var mi := _commit(st, _mat(true, 0.7))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g: Node3D = world.scene("toy-car/gate-finish").instantiate()
	var sc := (W + 2.4) / 1.55
	g.scale = Vector3.ONE * sc
	g.position = p - u * 0.2
	g.rotation.y = atan2(f.x, f.z)
	world.add_child(g)

# ------------------------------------------------------------------ scenery

func _clear_of_track(q: Vector2, d: float) -> bool:
	var dd := d * d
	for i in map_line.size() - 1:
		if Geometry2D.get_closest_point_to_segment(q, map_line[i], map_line[i + 1]).distance_squared_to(q) < dd:
			return false
	return true

func _put(path: String, q: Vector2, yaw: float, sc: float) -> void:
	var n: Node3D = world.scene(path).instantiate()
	n.scale = Vector3.ONE * sc
	n.position = Vector3(q.x, 0.0, q.y)
	n.rotation.y = yaw
	world.add_child(n)

func _scenery() -> void:
	var rng := world.rng
	# grandstands and flags along the start straight
	var a := sample(-20.0)
	for k in 4:
		var s := -45.0 + k * 22.0
		var b := sample(s)
		var side: Vector3 = b[3]
		var q3: Vector3 = b[0] - side * (W * 0.5 + 9.0)
		var face := atan2(side.x, side.z)
		_put("racing/grandStandCovered", Vector2(q3.x, q3.z), face + PI * 0.5, 9.0)
	for k in 6:
		var b := sample(-60.0 + k * 20.0)
		var side: Vector3 = b[3]
		var q3: Vector3 = b[0] + side * (W * 0.5 + 3.0)
		_put("racing/bannerTowerRed" if k % 2 == 0 else "racing/bannerTowerGreen", Vector2(q3.x, q3.z), atan2(side.x, side.z), 5.0)
	# pit tents on the inside of the start
	for k in 3:
		var b := sample(-100.0 + k * 16.0)
		var side: Vector3 = b[3]
		var q3: Vector3 = b[0] + side * (W * 0.5 + 14.0)
		_put("racing/tentLong", Vector2(q3.x, q3.z), atan2(side.x, side.z) + PI, 7.0)
	# big toy blocks, cones and trees scattered about
	var block_cols := [Color("ff595e"), Color("ffca3a"), Color("8ac926"), Color("1982c4"), Color("6a4c93"), Color("ff924c")]
	var placed := 0
	var tries := 0
	while placed < 70 and tries < 2000:
		tries += 1
		var q := Vector2(rng.randf_range(-250, 250), rng.randf_range(-230, 230))
		if not _clear_of_track(q, W * 0.5 + 7.0):
			continue
		var kind := rng.randi() % 5
		if kind <= 1:
			var box := MeshInstance3D.new()
			var bm := BoxMesh.new()
			var sz := rng.randf_range(3.0, 6.0)
			bm.size = Vector3(sz, sz, sz)
			box.mesh = bm
			var m := StandardMaterial3D.new()
			m.albedo_color = block_cols[rng.randi() % block_cols.size()]
			m.roughness = 0.6
			box.material_override = m
			box.position = Vector3(q.x, sz * 0.5, q.y)
			box.rotation.y = rng.randf() * TAU
			world.add_child(box)
			# stack another on some
			if rng.randf() < 0.4:
				var top := box.duplicate() as MeshInstance3D
				var m2 := m.duplicate() as StandardMaterial3D
				m2.albedo_color = block_cols[rng.randi() % block_cols.size()]
				top.material_override = m2
				top.scale = Vector3.ONE * 0.6
				top.position = Vector3(q.x, sz + sz * 0.3, q.y)
				top.rotation.y = rng.randf() * TAU
				world.add_child(top)
		elif kind == 2:
			_put("toy-car/item-cone", q, rng.randf() * TAU, 5.0)
		else:
			_put("toy-car/tree" if rng.randf() < 0.5 else "toy-car/tree-pine", q, rng.randf() * TAU, rng.randf_range(7.0, 11.0))
		placed += 1
	# a couple of floodlights
	for q in [Vector2(-175, 40), Vector2(-120, -60), Vector2(160, 0), Vector2(0, -150)]:
		if _clear_of_track(q, W * 0.5 + 4.0):
			_put("racing/lightPostLarge", q, 0.0, 6.0)
