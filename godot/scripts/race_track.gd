class_name RaceTrack
extends RefCounted
## The race tracks: one long closed 3D line (sampled every metre, with an "up"
## for every point so cars can ride round loops and spirals) plus everything
## built along it: loop-the-loops, a spiral climb with a big drop after it,
## jumps over gaps, tunnels, an underwater tube, bridges where the track
## crosses itself, half-lane boost pads and rows of stars. Four themes:
## Toy Park, Sky City, Moon and Space. Racing itself is in race_game.gd.

const W := 16.0           # track width
const LIP := 0.6          # height of the raised edges
const THICK := 0.4
const STEP := 1.0
const LOOP_R := 10.0
const LOOP_SHIFT := 18.0  # a loop's way out sits beside its way in
const HELIX_R := 30.0

## Every track: control points (x, height, z), driven in order, and where things go.
const TRACKS := {
	"park": {
		"title": "Toy Park", "laps": 2,
		"ctrl": [
			Vector3(-210, 1, -80), Vector3(-210, 1, 0), Vector3(-210, 1, 80), Vector3(-195, 2, 140),
			Vector3(-150, 4, 178), Vector3(-95, 7, 172), Vector3(-55, 10, 128), Vector3(-25, 12, 55),
			Vector3(0, 12, 0), Vector3(28, 10, -55), Vector3(70, 7, -100), Vector3(125, 4, -138),
			Vector3(182, 2, -142), Vector3(226, 2, -100), Vector3(236, 2, -40), Vector3(230, 1, 20),
			Vector3(195, 1, 62), Vector3(135, 1, 95), Vector3(88, 1, 88), Vector3(45, 1, 45),
			Vector3(0, 1, 0), Vector3(-45, 1, -45), Vector3(-100, 1, -100), Vector3(-150, 1, -132),
			Vector3(-196, 1, -125)],
		"finish": Vector2(-210, -40), "loops": [Vector2(-210, 40)], "jumps": [Vector2(50, -78), Vector2(-40, 92)],
		"tunnels": [Vector2(-125, -120)], "tanks": [Vector2(70, 72)],
		"helix": {"at": Vector2(236, -45), "turns": 2, "rise": 24.0, "hold": 25, "drop": 120},
		"track": Color("ff7a1a"), "track2": Color("d95f0e"), "under": Color("b44f12"),
		"lip": Color("2e7bff"), "lip2": Color("f4f4f4"), "legs": Color("2e7bff"), "air": 6.0, "gravity": 1.0},
	"city": {
		"title": "Sky City", "laps": 2,
		"ctrl": [
			Vector3(-200, 24, -100), Vector3(-200, 24, 0), Vector3(-200, 26, 90), Vector3(-180, 28, 150),
			Vector3(-120, 32, 176), Vector3(-60, 32, 152), Vector3(-20, 30, 104), Vector3(22, 28, 112),
			Vector3(70, 30, 160), Vector3(130, 33, 172), Vector3(190, 34, 132), Vector3(212, 32, 70),
			Vector3(204, 30, 10), Vector3(192, 28, -50), Vector3(150, 26, -112), Vector3(90, 24, -150),
			Vector3(20, 22, -168), Vector3(-60, 22, -170), Vector3(-130, 22, -160), Vector3(-186, 23, -140)],
		"finish": Vector2(-200, -60), "loops": [Vector2(-200, 30)], "jumps": [Vector2(100, 167), Vector2(-20, -169)],
		"tunnels": [Vector2(-100, -166)], "tanks": [],
		"helix": {"at": Vector2(206, 25), "turns": 2, "rise": 22.0, "hold": 20, "drop": 140},
		"track": Color("3a86ff"), "track2": Color("2a6bd6"), "under": Color("27407a"),
		"lip": Color("ff3b3b"), "lip2": Color("f4f4f4"), "legs": Color("9aa3ad"), "air": 6.0, "gravity": 1.0},
	"moon": {
		"title": "Moon", "laps": 3,
		"ctrl": [
			Vector3(-200, 1, -60), Vector3(-200, 1, 40), Vector3(-190, 2, 120), Vector3(-140, 4, 170),
			Vector3(-70, 6, 162), Vector3(-20, 3, 110), Vector3(10, 1, 40), Vector3(60, 2, 0),
			Vector3(120, 5, 28), Vector3(180, 8, 80), Vector3(222, 6, 20), Vector3(216, 3, -60),
			Vector3(172, 1, -122), Vector3(100, 1, -152), Vector3(30, 4, -122), Vector3(-30, 8, -158),
			Vector3(-100, 4, -176), Vector3(-170, 1, -132)],
		"finish": Vector2(-200, -40), "loops": [Vector2(-200, 15)], "jumps": [Vector2(-105, 167), Vector2(150, 54), Vector2(65, -137)],
		"tunnels": [Vector2(40, 18)], "tanks": [],
		"helix": {},
		"track": Color("ff6fae"), "track2": Color("e2508f"), "under": Color("8a2d57"),
		"lip": Color("ffd166"), "lip2": Color("f4f4f4"), "legs": Color("c9ccd1"), "air": 14.0, "gravity": 0.35},
	"space": {
		"title": "Space", "laps": 2,
		"ctrl": [
			Vector3(-200, 10, -60), Vector3(-200, 10, 40), Vector3(-185, 14, 120), Vector3(-130, 24, 170),
			Vector3(-60, 36, 160), Vector3(-10, 40, 100), Vector3(30, 30, 40), Vector3(62, 14, 0),
			Vector3(112, 6, -20), Vector3(170, 10, 12), Vector3(212, 18, 62), Vector3(232, 22, 10),
			Vector3(226, 22, -50), Vector3(198, 18, -100), Vector3(140, 10, -140), Vector3(70, 4, -160),
			Vector3(0, 0, -132), Vector3(-60, 4, -160), Vector3(-130, 8, -152), Vector3(-185, 10, -112)],
		"finish": Vector2(-200, -40), "loops": [Vector2(-200, 15), Vector2(105, -150)], "jumps": [Vector2(-95, 167), Vector2(0, -134)],
		"tunnels": [Vector2(88, -10)], "tanks": [],
		"helix": {"at": Vector2(231, -20), "turns": 2, "rise": 24.0, "hold": 15, "drop": 130},
		"track": Color("8b5cf6"), "track2": Color("6d3fe0"), "under": Color("2b1a55"),
		"lip": Color("22d3ee"), "lip2": Color("f0abfc"), "legs": Color("6b7280"), "air": 8.0, "gravity": 0.8},
}

var id := "park"
var cfg: Dictionary
var world: World
var pts := PackedVector3Array()
var ups := PackedVector3Array()
var fwds := PackedVector3Array()
var rights := PackedVector3Array()
var total := 0.0
var gaps: Array = []       # [s0, s1]: no track here (cars fly)
var jumps: Array = []      # [s0, s1]: the whole hump
var tunnels: Array = []    # [s0, s1]
var tanks: Array = []      # [s0, s1]: under water
var loops: Array = []      # Vector2(s0, s1)
var helix_range := Vector2(-1, -1)
var boosts: Array = []     # {s, u, half}: a pad covers u +- half
var map_line := PackedVector2Array()
var star_rows: Array = []  # [s, u] of each star
var laps := 2

# ------------------------------------------------------------------ the line

func build(w: World, which: String) -> void:
	world = w
	id = which if TRACKS.has(which) else "park"
	cfg = TRACKS[id]
	laps = cfg.laps
	w.race_track = self
	_make_line()
	_choose_features()
	_build_track_mesh()
	_build_tunnels()
	_build_tanks()
	_build_boost_pads()
	_build_legs()
	_build_finish()
	match id:
		"park": _scenery_park()
		"city": _scenery_city()
		"moon": _scenery_moon()
		"space": _scenery_space()
	var p0 := sample(-12.0)
	w.start_pos = Vector2(p0[0].x, p0[0].z)
	w.start_dir = Vector2(p0[1].x, p0[1].z).normalized()

static func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

func _make_line() -> void:
	var ctrl: Array = cfg.ctrl
	# 1. a dense closed curve through the control points
	var raw: Array = []
	var n := ctrl.size()
	for i in n:
		var a: Vector3 = ctrl[(i - 1 + n) % n]
		var b: Vector3 = ctrl[i]
		var c: Vector3 = ctrl[(i + 1) % n]
		var d: Vector3 = ctrl[(i + 2) % n]
		var steps := int(b.distance_to(c) * 4.0)
		for k in steps:
			raw.append(_catmull(a, b, c, d, float(k) / steps))
	# start the line at the finish
	var best := _nearest(raw, cfg.finish, 1e9)
	raw = raw.slice(best) + raw.slice(0, best)
	var fp: Array = _resample(raw, [])[0]
	var m := fp.size()
	# 2. bank the turns a little
	var heads := []
	for i in m:
		var t: Vector3 = (fp[(i + 1) % m] - fp[(i - 1 + m) % m])
		heads.append(atan2(t.x, t.z))
	var up_list := []
	for i in m:
		var turn := 0.0
		for k in range(-8, 9):
			turn += wrapf(heads[(i + k + 1 + m) % m] - heads[(i + k - 1 + m) % m], -PI, PI) * 0.5
		turn /= 17.0
		var t: Vector3 = (fp[(i + 1) % m] - fp[(i - 1 + m) % m]).normalized()
		var u: Vector3 = (Vector3.UP - t * t.dot(Vector3.UP)).normalized()
		up_list.append(u.rotated(t, clampf(-turn * 22.0, -0.42, 0.42)))
	# 3. splice in loops and the spiral climb
	var splice := {}   # index -> "loop" / "helix"
	for q in cfg.loops:
		splice[_nearest(fp, q, 3.0)] = "loop"
	var hcfg: Dictionary = cfg.helix
	var hi := -1
	if not hcfg.is_empty():
		hi = _nearest(fp, hcfg.at, 1e9)
		splice[hi] = "helix"
	var lift := PackedFloat32Array()   # extra height after the spiral, coming down the big drop
	lift.resize(m)
	if hi >= 0:
		var hold: int = hcfg.hold
		var drop: int = hcfg.drop
		for k in range(1, hold + drop + 1):
			var i := (hi + k) % m
			lift[i] = hcfg.rise * (1.0 - smoothstep(float(hold), float(hold + drop), float(k)))
	var side_off := PackedFloat32Array()   # loops sit beside themselves: ease the track sideways
	side_off.resize(m)
	var blend := 36
	for idx in splice:
		if splice[idx] != "loop":
			continue
		for k in range(-blend, blend + 1):
			var i: int = (idx + k + m) % m
			if k <= 0:
				side_off[i] += -LOOP_SHIFT * 0.5 * smoothstep(float(-blend), 0.0, float(k))
			else:
				side_off[i] += LOOP_SHIFT * 0.5 * (1.0 - smoothstep(0.0, float(blend), float(k)))
	var pts_out := []
	var ups_out := []
	var marks := {}    # index in pts_out where each splice starts
	for i in m:
		var p: Vector3 = fp[i]
		var f: Vector3 = fp[(i + 1) % m] - fp[(i - 1 + m) % m]
		f.y = 0.0
		f = f.normalized()
		var r: Vector3 = f.cross(Vector3.UP).normalized()
		pts_out.append(p + r * side_off[i] + Vector3.UP * lift[i])
		ups_out.append(up_list[i])
		if splice.get(i, "") == "loop":
			marks[pts_out.size() - 1] = "loop"
			var steps := int(TAU * LOOP_R * 4.0)
			var centre := p + r * side_off[i] + Vector3.UP * LOOP_R
			for k in range(1, steps):
				var th := TAU * k / steps
				# the sideways shift eases in and out, so the way in and out has no kink
				pts_out.append(centre + (f * sin(th) - Vector3.UP * cos(th)) * LOOP_R + r * LOOP_SHIFT * smoothstep(0.0, 1.0, float(k) / steps))
				ups_out.append((-f * sin(th) + Vector3.UP * cos(th)).normalized())
		elif splice.get(i, "") == "helix":
			marks[pts_out.size() - 1] = "helix"
			var turns: int = hcfg.turns
			var rise: float = hcfg.rise
			var steps := int(TAU * HELIX_R * turns * 4.0)
			var centre := p + r * HELIX_R
			for k in range(1, steps):
				var th := TAU * turns * k / steps
				var q := centre - r * HELIX_R * cos(th) + f * HELIX_R * sin(th) + Vector3.UP * rise * float(k) / steps
				pts_out.append(q)
				var inward := (Vector3(centre.x, q.y, centre.z) - q).normalized()
				ups_out.append((Vector3.UP * cos(0.38) + inward * sin(0.38)).normalized())
	# 4. even one-metre steps, with a forward and a right for every point
	var res := _resample(pts_out, ups_out)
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
	# where the loops and the spiral ended up (distance along the line)
	var acc := 0.0
	for i in pts_out.size() - 1:
		if marks.has(i):
			if marks[i] == "loop":
				loops.append(Vector2(acc - 3.0, acc + TAU * LOOP_R + 3.0))
			else:
				helix_range = Vector2(acc, acc + TAU * HELIX_R * float(hcfg.turns))
		acc += (pts_out[i] as Vector3).distance_to(pts_out[i + 1])
	for i in range(0, count, 3):
		map_line.append(Vector2(P[i].x, P[i].z))
	map_line.append(map_line[0])

## The nearest point (in plan) to q that is no higher than max_y.
func _nearest(arr: Array, q: Vector2, max_y: float) -> int:
	var best := 0
	var bd := INF
	for i in arr.size():
		if max_y < 1e8 and arr[i].y > max_y + 30.0:
			continue
		var d := Vector2(arr[i].x, arr[i].z).distance_squared_to(q)
		if d < bd:
			bd = d
			best = i
	return best

## Points (and ups) at even STEP spacing along a closed line.
func _resample(src: Array, src_up: Array) -> Array:
	var out := []
	var out_up := []
	var n := src.size()
	# a whole number of equal steps round the closed line, so the join is as
	# smooth as everywhere else
	var length := 0.0
	for i in n:
		length += (src[i] as Vector3).distance_to(src[(i + 1) % n])
	var step := length / maxf(1.0, roundf(length / STEP))
	var carry := 0.0
	for i in n:
		var a: Vector3 = src[i]
		var b: Vector3 = src[(i + 1) % n]
		var l := a.distance_to(b)
		var t := carry
		while t < l:
			var f := t / maxf(l, 1e-4)
			out.append(a.lerp(b, f))
			if not src_up.is_empty():
				out_up.append((src_up[i] as Vector3).slerp(src_up[(i + 1) % n], f).normalized())
			t += step
		carry = t - l
	var want := int(roundf(length / step))
	while out.size() > want:   # rounding can add one at the very end
		out.pop_back()
		if not out_up.is_empty():
			out_up.pop_back()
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
	for l in loops:
		if q >= l.x and q <= l.y:
			return true
	return false

func in_helix(s: float) -> bool:
	var q := fposmod(s, total)
	return q >= helix_range.x and q <= helix_range.y

## Height of the jump arc above the track (cars fly higher than the hump).
func air_height(s: float) -> float:
	var q := fposmod(s, total)
	for j in jumps:
		if q >= j[0] and q <= j[1]:
			var t: float = (q - j[0]) / (j[1] - j[0])
			var a: float = cfg.air
			# off the kicker and up, then a long fall onto the landing
			var x := clampf((t - 0.22) / 0.7, 0.0, 1.0)
			if x < 0.5:
				return a * sin(PI * x)
			return a * 0.5 * (1.0 + cos(PI * (2.0 * x - 1.0)))   # a soft landing
	return 0.0

func _s_near(q: Vector2) -> float:
	var best := 0
	var bd := INF
	for i in pts.size():
		if in_loop(i * STEP) or in_helix(i * STEP):
			continue
		var d := Vector2(pts[i].x, pts[i].z).distance_squared_to(q)
		if d < bd:
			bd = d
			best = i
	return best * STEP

# ------------------------------------------------------------------ features

## Soften every change of tilt (banked turns, the spiral, the jumps) over a few
## metres, so a kart at the edge of the track never gets flicked sideways.
## The loops keep their exact shape.
func _smooth_frames() -> void:
	var count := pts.size()
	for pass_i in 4:
		var out := PackedVector3Array()
		out.resize(count)
		for i in count:
			if in_loop(i * STEP):
				out[i] = ups[i]
				continue
			var sum := Vector3.ZERO
			for k in range(-5, 6):
				sum += ups[(i + k + count) % count]
			out[i] = sum.normalized() if sum.length() > 0.1 else ups[i]
		ups = out
	for i in count:
		var f: Vector3 = fwds[i]
		var u: Vector3 = ups[i]
		if not in_loop(i * STEP):
			# near the ground a banked track would dip its low edge into the grass:
			# bank only as far as the height allows
			var flat := (Vector3.UP - f * f.dot(Vector3.UP)).normalized()
			var ang := flat.angle_to(u)
			var allowed := asin(clampf((pts[i].y - 0.35) / (W * 0.5 + 0.5), 0.0, 1.0))
			if ang > allowed and ang > 0.001:
				u = flat.slerp(u, allowed / ang).normalized()
		var r := f.cross(u).normalized()
		rights[i] = r
		ups[i] = r.cross(f).normalized()

func _choose_features() -> void:
	# a striped kicker ramp, a gap, and a landing ramp
	var count := pts.size()
	for q in cfg.jumps:
		var js := _s_near(q) - 20.0
		var jl := 46.0
		jumps.append([js, js + jl])
		gaps.append([js + jl * 0.34, js + jl * 0.68])
		var i0 := int(js / STEP)
		var i1 := int((js + jl) / STEP)
		for i in range(i0, i1 + 1):
			var t := float(i - i0) / float(i1 - i0)
			var k := i % count
			pts[k] = pts[k] + Vector3.UP * 5.5 * pow(sin(PI * t), 2.0) * (1.0 - 0.3 * t)
		for i in range(i0 - 2, i1 + 3):
			var k := i % count
			fwds[k] = (pts[(k + 1) % count] - pts[(k - 1 + count) % count]).normalized()
	_smooth_frames()
	for q in cfg.tunnels:
		var ts := _s_near(q)
		tunnels.append([ts - 28.0, ts + 28.0])
	for q in cfg.tanks:
		var ts := _s_near(q)
		tanks.append([ts - 34.0, ts + 34.0])
	# boost pads: half the track (left, middle or right), so you have to aim
	var rng := world.rng
	var spots := [36.0]
	var s := 120.0
	while s < total - 60.0:
		if not in_loop(s) and not in_loop(s + 9.0) and not in_ranges(s, jumps) and not in_ranges(s + 9.0, jumps) and not in_helix(s) and not in_helix(s + 9.0) and not in_ranges(s, tanks):
			spots.append(s)
			s += rng.randf_range(150.0, 230.0)
		else:
			s += 20.0
	# and one before every jump, loop and the spiral (replacing any pad close by)
	var before := []
	for j in jumps:
		before.append(fposmod(j[0] - 45.0, total))
	for l in loops:
		before.append(fposmod(l.x - 50.0, total))
	if helix_range.x >= 0.0:
		before.append(fposmod(helix_range.x - 45.0, total))
	for b in before:
		spots = spots.filter(func(x): return absf(fposmod(x - b + total * 0.5, total) - total * 0.5) > 30.0)
		spots.append(b)
	var lanes := [-W * 0.25, 0.0, W * 0.25]
	for i in spots.size():
		boosts.append({"s": spots[i], "u": lanes[(i * 2 + 1) % 3], "half": W * 0.22})
	# rows of stars to steer through
	s = 60.0
	while s < total - 30.0:
		var ok := true
		for d in [0.0, 12.0]:
			if in_loop(s + d) or in_ranges(s + d, jumps) or in_helix(s + d):
				ok = false
		if ok:
			var u := rng.randf_range(-5.0, 5.0)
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
	var chunk := 80
	var hw := W * 0.5
	var c_top: Color = cfg.track
	var c_joint: Color = cfg.track2
	var c_under: Color = cfg.under
	var c_lip: Color = cfg.lip
	var c_lip2: Color = cfg.lip2
	var glow := id == "space"
	for c0 in range(0, count, chunk):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lips := SurfaceTool.new()
		lips.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any := false
		for i in range(c0, mini(c0 + chunk, count)):
			var j := (i + 1) % count
			var s := i * STEP
			if in_ranges(s, gaps) or in_ranges(s + STEP, gaps):
				continue
			any = true
			var pa: Vector3 = pts[i]
			var pb: Vector3 = pts[j]
			var ua: Vector3 = ups[i]
			var ub: Vector3 = ups[j]
			var ra: Vector3 = rights[i]
			var rb: Vector3 = rights[j]
			var n := ua.lerp(ub, 0.5).normalized()
			# track pieces clip together every 6 m: a thin darker joint
			var top := c_joint if fmod(s, 6.0) < STEP * 0.9 else c_top
			if in_ranges(s, jumps):
				top = Color("ffd23f") if int(s / 2.0) % 2 == 0 else Color("ff4d4d")
			_quad(st, pa - ra * hw, pa + ra * hw, pb + rb * hw, pb - rb * hw, n, top)
			# dashed lane lines
			if fmod(s, 8.0) < 4.0:
				for lane in [-W / 6.0, W / 6.0]:
					var la: Vector3 = pa + ra * lane + ua * 0.03
					var lb: Vector3 = pb + rb * lane + ub * 0.03
					_quad(st, la - ra * 0.16, la + ra * 0.16, lb + rb * 0.16, lb - rb * 0.16, n, Color(1, 0.95, 0.85))
			_quad(st, pa - ra * hw - ua * THICK, pa + ra * hw - ua * THICK, pb + rb * hw - ub * THICK, pb - rb * hw - ub * THICK, -n, c_under)
			for side in [-1.0, 1.0]:
				var ea: Vector3 = pa + ra * hw * side
				var eb: Vector3 = pb + rb * hw * side
				var wa: Vector3 = ra * 0.4 * side
				var wb: Vector3 = rb * 0.4 * side
				var lip_col := c_lip if int(s / 6.0) % 2 == 0 else c_lip2
				var nr: Vector3 = ra * side
				_quad(st, ea, eb, eb + ub * LIP, ea + ua * LIP, -nr, c_joint)
				_quad(lips, ea + ua * LIP, eb + ub * LIP, eb + ub * LIP + wb, ea + ua * LIP + wa, n, lip_col)
				_quad(st, ea + wa + ua * LIP, eb + wb + ub * LIP, eb + wb - ub * THICK, ea + wa - ua * THICK, nr, c_joint)
		if not any:
			continue
		_commit(st, _mat(true))
		var lm := _mat(true, 0.5)
		if glow:
			lm.emission_enabled = true
			lm.emission = Color(0.5, 0.5, 0.6)
			lm.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			lm.emission_energy_multiplier = 1.6
		_commit(lips, lm)
	# end caps at the gaps so the edges look solid
	var cap := SurfaceTool.new()
	cap.begin(Mesh.PRIMITIVE_TRIANGLES)
	for g in gaps:
		for k in 2:
			var i := int(floorf(g[0] / STEP)) - 1 if k == 0 else int(ceilf(g[1] / STEP)) + 1
			i = (i + count) % count
			var p: Vector3 = pts[i]
			var r: Vector3 = rights[i]
			var u: Vector3 = ups[i]
			var f: Vector3 = fwds[i] * (1.0 if k == 0 else -1.0)
			_quad(cap, p - r * (hw + 0.4) - u * THICK, p + r * (hw + 0.4) - u * THICK, p + r * (hw + 0.4) + u * 0.02, p - r * (hw + 0.4) + u * 0.02, f, c_under)
	if not gaps.is_empty():
		_commit(cap, _mat(true))

func _build_tunnels() -> void:
	var count := pts.size()
	var R := W * 0.5 + 1.6
	var seg := 16
	var cols: Array = {"park": [Color("3a86ff"), Color("ffbe0b")], "city": [Color("8d99ae"), Color("5c677d")],
		"moon": [Color("e5e7eb"), Color("9ca3af")], "space": [Color("22d3ee"), Color("8b5cf6")]}[id]
	for t in tunnels:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var i0 := int(t[0] / STEP)
		var i1 := int(t[1] / STEP)
		for i in range(i0, i1):
			var a := i % count
			var b := (i + 1) % count
			var stripe: Color = cols[0] if (i / 4) % 2 == 0 else cols[1]
			for k in seg:
				var a0 := PI * k / seg
				var a1 := PI * (k + 1) / seg
				var va := []
				for pair in [[a, a0], [b, a0], [b, a1], [a, a1]]:
					var ii: int = pair[0]
					var ang: float = pair[1]
					va.append(pts[ii] - ups[ii] * 0.2 + rights[ii] * cos(ang) * R + ups[ii] * sin(ang) * R * 0.8)
				var mid: Vector3 = (va[0] + va[2]) * 0.5
				var centre: Vector3 = pts[a] + ups[a] * 1.0
				var out: Vector3 = (mid - centre).normalized()
				_quad(st, va[0], va[1], va[2], va[3], out, stripe)
				var inner := Color(0.16, 0.18, 0.25)
				if k == seg / 2 and i % 3 == 0:
					inner = Color(1.0, 0.95, 0.7)
				var shrink := []
				for v in va:
					shrink.append(centre + (v - centre) * 0.97)
				_quad(st, shrink[0], shrink[1], shrink[2], shrink[3], -out, inner)
		_commit(st, _mat(true, 0.8))
		for k in 2:
			var s: float = t[0] if k == 0 else t[1]
			var a := sample(s)
			var lbl := Label3D.new()
			lbl.text = "TUNNEL" if k == 0 else "WOOHOO!"
			lbl.font_size = 130
			lbl.outline_size = 28
			lbl.pixel_size = 0.016
			lbl.modulate = Color(1, 0.95, 0.4)
			lbl.outline_modulate = Color(0.1, 0.15, 0.4)
			lbl.position = a[0] + (a[2] as Vector3) * (R * 0.8 + 1.4)
			var f: Vector3 = a[1]
			lbl.rotation.y = atan2(f.x, f.z) + (PI if k == 0 else 0.0)
			world.add_child(lbl)

## The underwater part: a big glass tank of water the track runs through.
func _tp(i: int, u: float, y: float) -> Vector3:
	var k := posmod(i, pts.size())
	return pts[k] + rights[k] * u + ups[k] * y

## A box of water that follows the track between rows i0..i1, from u0 to u1
## across and y0 to y1 up (all its faces, so it reads as water from anywhere).
func _water_slab(st: SurfaceTool, i0: int, i1: int, u0: float, u1: float, y0: float, y1: float) -> void:
	var col := Color(1, 1, 1)
	for i in range(i0, i1):
		var j := i + 1
		var r: Vector3 = rights[posmod(i, pts.size())]
		var up: Vector3 = ups[posmod(i, pts.size())]
		_quad(st, _tp(i, u0, y0), _tp(j, u0, y0), _tp(j, u0, y1), _tp(i, u0, y1), -r, col)
		_quad(st, _tp(i, u1, y0), _tp(i, u1, y1), _tp(j, u1, y1), _tp(j, u1, y0), r, col)
		_quad(st, _tp(i, u0, y1), _tp(j, u0, y1), _tp(j, u1, y1), _tp(i, u1, y1), up, col)
	for e in [[i0, -1.0], [i1, 1.0]]:
		var ii: int = e[0]
		var f: Vector3 = fwds[posmod(ii, pts.size())] * float(e[1])
		_quad(st, _tp(ii, u0, y0), _tp(ii, u0, y1), _tp(ii, u1, y1), _tp(ii, u1, y0), f, col)

## The underwater part: the track runs through a dry glass tube with water
## all round it, fish swimming and seaweed waving outside.
func _build_tanks() -> void:
	for t in tanks:
		var i0 := int(t[0] / STEP)
		var i1 := int(t[1] / STEP)
		var R := W * 0.5 + 1.6
		var depth := 12.0
		var side := 13.0
		var roof := R * 0.85 + 0.7
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_water_slab(st, i0, i1, -(R + side), -(R + 0.7), -1.2, depth)
		_water_slab(st, i0, i1, R + 0.7, R + side, -1.2, depth)
		_water_slab(st, i0, i1, -(R + 0.7), R + 0.7, roof, depth)
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.15, 0.55, 0.95, 0.42)
		wm.vertex_color_use_as_albedo = false
		wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wm.cull_mode = BaseMaterial3D.CULL_DISABLED
		wm.roughness = 0.1
		var wmi := _commit(st, wm)
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_build_glass_tube(t, R)
		# white frame posts at the four corners
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color(0.95, 0.96, 0.98)
		for ii in [i0, i1]:
			for u in [-(R + side), R + side]:
				var post := MeshInstance3D.new()
				var pm := BoxMesh.new()
				pm.size = Vector3(0.8, depth + 1.8, 0.8)
				post.mesh = pm
				post.material_override = fm
				post.position = _tp(ii, u, depth * 0.5 - 0.3)
				world.add_child(post)
		# fish and seaweed outside the glass
		var rng := world.rng
		var fish_cols := [Color("ff7f11"), Color("ffd23f"), Color("ff6fb5"), Color("7ae582")]
		for k in 18:
			var fish := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.6
			sm.height = 1.2
			sm.radial_segments = 8
			sm.rings = 4
			fish.mesh = sm
			fish.scale = Vector3(0.6, 0.8, 1.6)
			var fmat := StandardMaterial3D.new()
			fmat.albedo_color = fish_cols[k % fish_cols.size()]
			fish.material_override = fmat
			var u := (1.0 if k % 2 == 0 else -1.0) * rng.randf_range(R + 2.0, R + side - 1.5)
			fish.position = _tp(rng.randi_range(i0 + 2, i1 - 2), u, rng.randf_range(1.0, depth - 2.0))
			fish.rotation.y = rng.randf() * TAU
			world.add_child(fish)
		for k in 20:
			var weed := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.05
			cm.bottom_radius = 0.3
			var h := rng.randf_range(2.0, 6.0)
			cm.height = h
			cm.radial_segments = 5
			cm.rings = 1
			weed.mesh = cm
			var wmat := StandardMaterial3D.new()
			wmat.albedo_color = Color("2a9d55")
			weed.material_override = wmat
			var u := (1.0 if k % 2 == 0 else -1.0) * rng.randf_range(R + 1.5, R + side - 1.0)
			weed.position = _tp(rng.randi_range(i0 + 1, i1 - 1), u, h * 0.5 - 1.2)
			weed.rotation.z = rng.randf_range(-0.2, 0.2)
			world.add_child(weed)
		var bq := SphereMesh.new()
		bq.radius = 0.15
		bq.height = 0.3
		bq.radial_segments = 6
		bq.rings = 3
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.85, 0.95, 1.0, 0.7)
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bq.material = bmat
		var bub := CPUParticles3D.new()
		bub.mesh = bq
		bub.amount = 80
		bub.lifetime = 4.0
		bub.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		var bub_pts := PackedVector3Array()
		for k in 60:
			var u := (1.0 if k % 2 == 0 else -1.0) * rng.randf_range(R + 1.5, R + side - 1.0)
			bub_pts.append(_tp(rng.randi_range(i0, i1), u, -0.8))
		bub.emission_points = bub_pts
		bub.direction = Vector3.UP
		bub.spread = 10.0
		bub.gravity = Vector3(0, 0.8, 0)
		bub.initial_velocity_min = 1.0
		bub.initial_velocity_max = 2.0
		world.add_child(bub)
		var a := sample(t[0])
		var root := Node3D.new()
		root.position = a[0]
		root.rotation.y = atan2((a[1] as Vector3).x, (a[1] as Vector3).z)
		world.add_child(root)
		var lbl := Label3D.new()
		lbl.text = "UNDER THE SEA!"
		lbl.font_size = 140
		lbl.outline_size = 30
		lbl.pixel_size = 0.016
		lbl.modulate = Color(0.6, 0.9, 1.0)
		lbl.outline_modulate = Color(0.05, 0.2, 0.45)
		lbl.position = Vector3(0, depth + 3.0, 0.0)
		lbl.rotation.y = PI
		root.add_child(lbl)

## A see-through glass tube round the track, with white hoops, so the karts
## drive dry through the water and you see the fish outside.
func _build_glass_tube(t: Array, R: float) -> void:
	var count := pts.size()
	var seg := 18
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hoops := SurfaceTool.new()
	hoops.begin(Mesh.PRIMITIVE_TRIANGLES)
	var i0 := int(t[0] / STEP)
	var i1 := int(t[1] / STEP)
	for i in range(i0, i1):
		var a := i % count
		var b := (i + 1) % count
		for k in seg:
			var a0 := PI * k / seg
			var a1 := PI * (k + 1) / seg
			var va := []
			for pair in [[a, a0], [b, a0], [b, a1], [a, a1]]:
				var ii: int = pair[0]
				var ang: float = pair[1]
				va.append(pts[ii] - ups[ii] * 0.2 + rights[ii] * cos(ang) * R + ups[ii] * sin(ang) * R * 0.85)
			var centre: Vector3 = pts[a] + ups[a] * 1.0
			var out: Vector3 = (((va[0] + va[2]) * 0.5) - centre).normalized()
			_quad(glass, va[0], va[1], va[2], va[3], out, Color(1, 1, 1))
			if i % 6 == 0:
				# a white hoop every 6 m
				var th := 0.6
				var hb := []
				for v in [va[0], va[3]]:
					hb.append(v)
				var f: Vector3 = fwds[a] * th
				_quad(hoops, hb[0], hb[0] + f, hb[1] + f, hb[1], out, Color(0.95, 0.97, 1.0))
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.75, 0.92, 1.0, 0.24)
	gm.rim_enabled = true
	gm.rim = 0.6
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.roughness = 0.05
	gm.metallic_specular = 0.9
	var gmi := _commit(glass, gm)
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hm := _mat(true, 0.4)
	hm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit(hoops, hm)

func _build_boost_pads() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frame := SurfaceTool.new()
	frame.begin(Mesh.PRIMITIVE_TRIANGLES)
	var L := 9.0
	for b in boosts:
		var s0: float = b.s
		var u0: float = b.u
		var half: float = b.half
		var k := 0.0
		while k < L:
			var a := sample(s0 + k)
			var c := sample(s0 + k + 1.0)
			var n: Vector3 = a[2]
			var pa: Vector3 = a[0] + (a[3] as Vector3) * u0 + n * 0.05
			var pb: Vector3 = c[0] + (c[3] as Vector3) * u0 + (c[2] as Vector3) * 0.05
			var ra: Vector3 = a[3]
			var rb: Vector3 = c[3]
			# UV: x across (0..1), y along (0..L): the shader draws moving arrows
			for v in [[pa - ra * half, 0.0, k], [pb + rb * half, 1.0, k + 1.0], [pa + ra * half, 1.0, k],
					[pa - ra * half, 0.0, k], [pb - rb * half, 0.0, k + 1.0], [pb + rb * half, 1.0, k + 1.0]]:
				st.set_normal(n)
				st.set_uv(Vector2(v[1], v[2]))
				st.add_vertex(v[0])
			for side in [-1.0, 1.0]:
				var ea: Vector3 = pa + ra * half * side
				var eb: Vector3 = pb + rb * half * side
				_quad(frame, ea, eb, eb + n * 0.35, ea + n * 0.35, ra * side, Color(1, 1, 1))
			k += 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/boost_pad.gdshader")
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)
	var fm := _mat(true, 0.4)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.75, 0.1)
	fm.emission_energy_multiplier = 1.5
	var fmi := _commit(frame, fm)
	fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Is there track below this spot (so a leg would stand on it)?
func _track_below(p: Vector3, own: int) -> bool:
	var count := pts.size()
	for i in range(0, count, 2):
		var di := absi(i - own)
		if di < 30 or di > count - 30:
			continue
		var q: Vector3 = pts[i]
		if q.y < p.y - 2.0 and Vector2(q.x - p.x, q.z - p.z).length() < W * 0.5 + 1.5:
			return true
	return false

## Legs under the track; tall ones under the high parts. None in space.
func _build_legs() -> void:
	if id != "space":
		var xf := []
		var count := pts.size()
		for i in range(0, count, 8):
			var s := i * STEP
			if in_loop(s) or in_ranges(s, gaps) or in_ranges(s, tanks):
				continue
			var u: Vector3 = ups[i]
			if u.y < 0.75:
				continue
			for side in [-1.0, 1.0]:
				var top: Vector3 = pts[i] + rights[i] * side * (W * 0.5 - 0.8) - u * THICK
				var h := top.y
				if h < 0.2 or _track_below(top, i):
					continue
				var thick := 1.0 if h < 12.0 else 1.8
				xf.append(Transform3D(Basis.from_scale(Vector3(thick, h, thick)), Vector3(top.x, h * 0.5, top.z)))
		for l in loops:
			var la := sample(l.x + 3.0)
			var lc: Vector3 = la[0] + (la[3] as Vector3) * LOOP_SHIFT * 0.5
			for side in [-1.0, 1.0]:
				for k in 3:
					var p: Vector3 = lc + (la[3] as Vector3) * side * (LOOP_SHIFT * 0.5 + W * 0.5 + 1.2) + (la[1] as Vector3) * (k - 1) * LOOP_R * 0.9
					var h: float = la[0].y + LOOP_R * (1.0 + 0.9 * (1.0 if k == 1 else 0.45))
					xf.append(Transform3D(Basis.from_scale(Vector3(1.8, h, 1.8)), Vector3(p.x, h * 0.5, p.z)))
		var cm := CylinderMesh.new()
		cm.top_radius = 0.25
		cm.bottom_radius = 0.32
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
		m.albedo_color = cfg.legs
		m.roughness = 0.6
		mmi.material_override = m
		world.add_child(mmi)
	# a tower in the middle of the spiral
	if helix_range.x >= 0.0:
		var a := sample(helix_range.x)
		var c: Vector3 = a[0] + (a[3] as Vector3) * HELIX_R
		var base_y: float = 0.0 if id != "space" else a[0].y - 30.0
		var top_y: float = a[0].y + float(cfg.helix.rise) + 8.0
		var tower := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = HELIX_R - W * 0.5 - 3.0
		tm.bottom_radius = tm.top_radius
		tm.height = top_y - base_y
		tm.radial_segments = 24
		tower.mesh = tm
		var tmat := StandardMaterial3D.new()
		tmat.albedo_color = {"park": Color("ffbe0b"), "city": Color("5c677d"), "space": Color("4c1d95"), "moon": Color("d1d5db")}[id]
		tmat.roughness = 0.7
		tower.material_override = tmat
		tower.position = Vector3(c.x, (top_y + base_y) * 0.5, c.z)
		world.add_child(tower)
		var lbl := Label3D.new()
		lbl.text = "SPIRAL!"
		lbl.font_size = 160
		lbl.outline_size = 30
		lbl.pixel_size = 0.03
		lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		lbl.modulate = Color(1, 0.9, 0.3)
		lbl.outline_modulate = Color(0.3, 0.1, 0.4)
		lbl.position = Vector3(c.x, top_y + 4.0, c.z)
		world.add_child(lbl)

func _build_finish() -> void:
	var a := sample(0.0)
	var p: Vector3 = a[0]
	var f: Vector3 = a[1]
	var r: Vector3 = a[3]
	var u: Vector3 = a[2]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := 16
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
	g.scale = Vector3.ONE * ((W + 2.6) / 1.55)
	g.position = p - u * 0.2
	g.rotation.y = atan2(f.x, f.z)
	world.add_child(g)

# ------------------------------------------------------------------ scenery

func _clear_of_track(q: Vector2, d: float) -> bool:
	var dd := d * d
	for i in map_line.size() - 1:
		if Geometry2D.get_closest_point_to_segment(q, map_line[i], map_line[i + 1]).distance_squared_to(q) < dd:
			return false
	if helix_range.x >= 0.0:
		var a := sample(helix_range.x)
		var c: Vector3 = a[0] + (a[3] as Vector3) * HELIX_R
		if q.distance_to(Vector2(c.x, c.z)) < HELIX_R + W * 0.5 + d:
			return false
	return true

## Many copies of one model in one go (cheap to draw).
func _many(path: String, xfs: Array) -> void:
	if xfs.is_empty():
		return
	for part in world.parts(path):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part[0]
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, (xfs[k] as Transform3D) * (part[1] as Transform3D))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		world.add_child(mmi)

func _put(path: String, q: Vector2, yaw: float, sc: float, y := 0.0) -> void:
	var n: Node3D = world.scene(path).instantiate()
	n.scale = Vector3.ONE * sc
	n.position = Vector3(q.x, y, q.y)
	n.rotation.y = yaw
	world.add_child(n)

func _xf(q: Vector2, yaw: float, sc: float, y := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(q.x, y, q.y))

func _free_spots(n: int, clear: float, area := 250.0) -> Array:
	var out := []
	var tries := 0
	var rng := world.rng
	while out.size() < n and tries < n * 30:
		tries += 1
		var q := Vector2(rng.randf_range(-area, area), rng.randf_range(-area * 0.92, area * 0.92))
		if _clear_of_track(q, clear):
			out.append(q)
	return out

func _start_stands() -> void:
	for k in 4:
		var b := sample(-48.0 + k * 24.0)
		var side: Vector3 = b[3]
		var q3: Vector3 = b[0] - side * (W * 0.5 + 10.0)
		_put("racing/grandStandCovered", Vector2(q3.x, q3.z), atan2(side.x, side.z) + PI * 0.5, 9.0, maxf(0.0, q3.y - 1.0))
	for k in 6:
		var b := sample(-60.0 + k * 20.0)
		var side: Vector3 = b[3]
		var q3: Vector3 = b[0] + side * (W * 0.5 + 3.0)
		_put("racing/bannerTowerRed" if k % 2 == 0 else "racing/bannerTowerGreen", Vector2(q3.x, q3.z), atan2(side.x, side.z), 5.0, maxf(0.0, q3.y - 1.0))

func _scenery_park() -> void:
	_start_stands()
	var rng := world.rng
	var block_cols := [Color("ff595e"), Color("ffca3a"), Color("8ac926"), Color("1982c4"), Color("6a4c93"), Color("ff924c")]
	var trees := []
	var pines := []
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var blocks := {}
	for q in _free_spots(150, W * 0.5 + 7.0):
		var kind := rng.randi() % 5
		if kind <= 1:
			var sz := rng.randf_range(3.0, 7.0)
			var ci := rng.randi() % block_cols.size()
			if not blocks.has(ci):
				blocks[ci] = []
			blocks[ci].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sz), Vector3(q.x, sz * 0.5, q.y)))
		elif kind == 2:
			trees.append(_xf(q, rng.randf() * TAU, rng.randf_range(7.0, 11.0)))
		else:
			pines.append(_xf(q, rng.randf() * TAU, rng.randf_range(7.0, 12.0)))
	for ci in blocks:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = box
		mm.instance_count = blocks[ci].size()
		for k in blocks[ci].size():
			mm.set_instance_transform(k, blocks[ci][k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var m := StandardMaterial3D.new()
		m.albedo_color = block_cols[ci]
		m.roughness = 0.6
		mmi.material_override = m
		world.add_child(mmi)
	_many("toy-car/tree", trees)
	_many("toy-car/tree-pine", pines)

func _scenery_city() -> void:
	_start_stands()
	var rng := world.rng
	var sh: Shader = load("res://shaders/skyscraper.gdshader")
	var cols := [Color("8d99ae"), Color("a3b1c6"), Color("6c7a91"), Color("b8c4d6"), Color("c9b79c"), Color("9fb7c9")]
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var groups := {}
	for q in _free_spots(110, W * 0.5 + 14.0, 270.0):
		var ci := rng.randi() % cols.size()
		var size := Vector3(rng.randf_range(14.0, 26.0), rng.randf_range(35.0, 95.0), rng.randf_range(14.0, 26.0))
		if not groups.has(ci):
			groups[ci] = []
		groups[ci].append(Transform3D(Basis.from_scale(size), Vector3(q.x, size.y * 0.5, q.y)))
	for ci in groups:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = box
		mm.instance_count = groups[ci].size()
		for k in groups[ci].size():
			mm.set_instance_transform(k, groups[ci][k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("wall", cols[ci])
		mmi.material_override = m
		world.add_child(mmi)

func _scenery_moon() -> void:
	var rng := world.rng
	var craters := []
	var rocks := []
	for q in _free_spots(70, W * 0.5 + 10.0, 280.0):
		craters.append(_xf(q, rng.randf() * TAU, rng.randf_range(14.0, 34.0)))
	for q in _free_spots(60, W * 0.5 + 5.0, 260.0):
		rocks.append(_xf(q, rng.randf() * TAU, rng.randf_range(3.0, 7.0)))
	_many("space/craterLarge", craters)
	_many("space/rock_largeA", rocks)
	var base := _free_spots(8, W * 0.5 + 20.0, 200.0)
	var things := ["space/hangar_roundGlass", "space/hangar_largeA", "space/satelliteDish_large", "space/rover", "space/rocket_baseA", "space/astronautA", "space/alien", "space/rock_crystalsLargeA"]
	for i in base.size():
		_put(things[i % things.size()], base[i], rng.randf() * TAU, 6.0)

func _scenery_space() -> void:
	var rng := world.rng
	var rocks := []
	for k in 90:
		var q := Vector3(rng.randf_range(-320, 320), rng.randf_range(-80, 120), rng.randf_range(-300, 300))
		if not _clear_of_track(Vector2(q.x, q.z), W * 0.5 + 12.0) and absf(q.y - 15.0) < 40.0:
			continue
		rocks.append(Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)).scaled(Vector3.ONE * rng.randf_range(4.0, 14.0)), q))
	_many("space/meteor_detailed", rocks)

## Stars, the Earth (from the Moon) or big planets (in space).
func _sky_things(planets: bool) -> void:
	var rng := world.rng
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 4
	sm.rings = 2
	mm.mesh = sm
	mm.instance_count = 700
	for k in 700:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.15 if not planets else -1.0, 1), rng.randf_range(-1, 1)).normalized()
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(1.2, 3.0)), d * 1300.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1, 1, 0.95)
	mmi.material_override = smat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 5000.0
	world.add_child(mmi)
	var bodies := [[Vector3(-500, 380, -900), 160.0, Color("3a7bd5"), false]]
	if planets:
		bodies = [[Vector3(-600, 250, -800), 220.0, Color("f4a259"), true], [Vector3(700, 120, 500), 120.0, Color("5bc0eb"), false],
			[Vector3(300, -300, -900), 90.0, Color("e76f51"), false], [Vector3(-800, -50, 600), 150.0, Color("9b5de5"), true]]
	for b in bodies:
		var p := MeshInstance3D.new()
		var ps := SphereMesh.new()
		ps.radius = b[1]
		ps.height = b[1] * 2.0
		ps.radial_segments = 32
		ps.rings = 16
		p.mesh = ps
		var pm := StandardMaterial3D.new()
		pm.albedo_color = b[2]
		pm.roughness = 1.0
		pm.emission_enabled = true
		pm.emission = (b[2] as Color) * 0.35
		p.material_override = pm
		p.position = b[0]
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(p)
		if not planets:
			for k in 5:
				var land := MeshInstance3D.new()
				var ls := SphereMesh.new()
				ls.radius = b[1] * rng.randf_range(0.25, 0.45)
				ls.height = ls.radius * 2.0
				land.mesh = ls
				var lmat := StandardMaterial3D.new()
				lmat.albedo_color = Color("4caf50")
				lmat.emission_enabled = true
				lmat.emission = Color("4caf50") * 0.3
				land.material_override = lmat
				var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(0.2, 1)).normalized()
				land.position = b[0] + dir * b[1] * 0.75
				world.add_child(land)
		if b[3]:
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = b[1] * 1.3
			tm.outer_radius = b[1] * 1.9
			tm.rings = 48
			ring.mesh = tm
			ring.scale = Vector3(1, 0.04, 1)
			var rmat := StandardMaterial3D.new()
			rmat.albedo_color = (b[2] as Color).lightened(0.3)
			rmat.emission_enabled = true
			rmat.emission = (b[2] as Color) * 0.3
			ring.material_override = rmat
			ring.position = b[0]
			ring.rotation = Vector3(0.4, 0, 0.25)
			world.add_child(ring)
