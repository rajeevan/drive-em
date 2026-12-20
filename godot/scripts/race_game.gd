class_name RaceGame
extends Node
## Racing on the toy race track: you and three toy racers, three laps, a
## countdown, boost pads, a boost button that fills up slowly, stars to steer
## through, a loop-the-loop and a jump. Nobody loses: every place wins stars,
## then a new race starts by itself.

signal event(kind: String, data: Variant)
# kinds: count (3,2,1,0=go), lap (n), boost, pad, jump, land, loop, bump, star, finish (place), again

const LAPS := 3
const TOP := 30.0          # m/s, top speed on the throttle
const BOOST_TOP := 42.0
const ACCEL := 11.0
const SIDE_SPEED := 10.0   # how fast you slide across the track
const BOOST_TIME := 2.2
const PAD_TIME := 1.4
const REFILL := 9.0        # seconds for the boost button to fill up again
const CAR_LEN := 3.9
const NAMES := ["Zoomy", "Blinky", "Turbo Ted"]
const MODELS := ["toy-car/vehicle-racer", "toy-car/vehicle-speedster", "toy-car/vehicle-vintage-racer"]

var track: RaceTrack
var world: World
var effects: Effects
var rng := RandomNumberGenerator.new()
var racers: Array = []     # dicts; racers[0] is you
var state := "count"       # count / race / done
var count_t := 0.0
var done_t := 0.0
var time := 0.0
var finish_order: Array = []
var boost_charge := 1.0
var stars: Array = []      # {node, s, u, gone}
var cam_pos := Vector3.ZERO
var cam_up := Vector3.UP
var cam_look := Vector3.ZERO
var _last_count := 4
var player_steer := 0.0
var player_throttle := 0.0

func setup(w: World, fx: Effects, player_car: CarPhysics) -> void:
	world = w
	track = w.race_track
	effects = fx
	rng.seed = 21
	racers.append({"phys": player_car, "visual": null, "player": true, "name": "You"})
	for k in 3:
		var v := CarVisual.new()
		add_child(v)
		v.build({"model": MODELS[k], "len": CAR_LEN, "paint": false}, -1)
		racers.append({"phys": CarPhysics.new(), "visual": v, "player": false, "name": NAMES[k],
			"skill": [0.9, 0.86, 0.94][k], "phase": rng.randf() * TAU, "lane": 0.0, "boost_wait": rng.randf_range(6, 14)})
	_build_stars()
	reset_race()

func reset_race() -> void:
	state = "count"
	count_t = 3.6
	_last_count = 4
	finish_order.clear()
	boost_charge = 1.0
	# a 2 x 2 grid behind the line, you on the front left
	var grid := [[-7.0, -2.4], [-7.0, 2.4], [-14.0, -2.4], [-14.0, 2.4]]
	for i in racers.size():
		var r: Dictionary = racers[i]
		r.s = grid[i][0]
		r.u = grid[i][1]
		r.v = 0.0
		r.boost = 0.0
		r.lap = 0
		r.done = false
		r.place = i + 1
		r.air = false
		r.was_loop = false
		r.pad_hit = -1
		_pose(r, 0.0)
	for st in stars:
		st.gone = false
		st.node.visible = true
	var p: Array = track.sample(racers[0].s)
	cam_pos = p[0] - (p[1] as Vector3) * 9.0 + Vector3.UP * 4.0
	cam_look = p[0]
	cam_up = Vector3.UP

func _build_stars() -> void:
	for sr in track.star_rows:
		var node := Sprite3D.new()
		node.texture = FlatArt.star()
		node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		node.shaded = false
		node.pixel_size = 2.6 / 128.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var a := track.sample(sr[0])
		node.position = a[0] + (a[3] as Vector3) * float(sr[1]) + (a[2] as Vector3) * 1.5
		add_child(node)
		stars.append({"node": node, "s": sr[0], "u": sr[1], "gone": false})

## Press the boost button: only when it's full.
func try_boost() -> bool:
	if state != "race" or boost_charge < 1.0:
		return false
	boost_charge = 0.0
	racers[0].boost = BOOST_TIME
	event.emit("boost", null)
	return true

func player() -> Dictionary:
	return racers[0]

func place_of_player() -> int:
	return int(racers[0].place)

func lap_of_player() -> int:
	return clampi(int(racers[0].lap) + 1, 1, LAPS)

func update(dt: float, steer: float, throttle: float) -> void:
	time += dt
	player_steer = steer
	player_throttle = throttle
	match state:
		"count":
			count_t -= dt
			var c := ceili(count_t - 0.6)
			if c < _last_count and c >= 0:
				_last_count = c
				event.emit("count", c)
			if count_t <= 0.6:
				state = "race"
		"done":
			done_t -= dt
			if done_t <= 0.0:
				reset_race()
				event.emit("again", null)
				return
	if state != "count":
		boost_charge = minf(1.0, boost_charge + dt / REFILL)
	for r in racers:
		_drive(r, dt)
	_bumps(dt)
	_places()
	_stars(dt)
	for r in racers:
		_pose(r, dt)

func _drive(r: Dictionary, dt: float) -> void:
	var racing := state != "count"
	var want := 0.0
	var side := 0.0
	if r.player:
		if racing and not r.done:
			want = TOP * clampf(player_throttle, 0.0, 1.0)
			if player_throttle < 0.0:
				want = 0.0
			side = player_steer
		elif r.done:
			want = TOP * 0.5
	elif racing:
		var me: Dictionary = racers[0]
		# stay close to you, so it's always a race (but you can win)
		var gap: float = r.s - me.s
		var k := 1.0
		if gap > 25.0:
			k = 0.8
		elif gap > 8.0:
			k = 0.9
		elif gap < -60.0:
			k = 1.06
		want = TOP * r.skill * k
		if r.done:
			want = TOP * 0.5
		# wander between lanes, and go round anyone in front
		var lane: float = sin(time * 0.35 + r.phase) * 3.0
		for o in racers:
			if is_same(o, r):
				continue
			var ds: float = o.s - r.s
			if ds > 0.0 and ds < 14.0 and absf(o.u - r.u) < 2.6:
				lane = o.u + (3.0 if r.u >= o.u else -3.0)
		r.lane = clampf(lane, -3.8, 3.8)
		side = clampf((r.lane - r.u) * 0.6, -1.0, 1.0)
		r.boost_wait -= dt
		if r.boost_wait <= 0.0 and not r.done:
			r.boost_wait = rng.randf_range(10.0, 18.0)
			if gap < 5.0 and gap > -45.0:
				r.boost = BOOST_TIME * 0.8
	if r.boost > 0.0:
		r.boost -= dt
		want = BOOST_TOP
	var s_now: float = r.s
	var a: Array = track.sample(s_now)
	var fwd: Vector3 = a[1]
	var in_loop := track.in_loop(s_now)
	# rolling up and down hills
	if not in_loop and not r.air:
		r.v -= 9.8 * fwd.y * dt * 0.5
	var rate := ACCEL * (1.6 if r.boost > 0.0 else 1.0)
	if r.v < want:
		r.v = minf(want, r.v + rate * dt)
	else:
		r.v = maxf(want, r.v - (14.0 if r.player and player_throttle < 0.0 else 6.0) * dt)
	if in_loop:
		r.v = maxf(r.v, 20.0)   # always make it round the loop
	if track.in_ranges(s_now, track.jumps):
		r.v = maxf(r.v, 18.0)   # and over the jump
	r.v = maxf(r.v, 0.0)
	r.s += r.v * dt
	var lim := RaceTrack.W * 0.5 - 1.25
	r.u += side * SIDE_SPEED * clampf(r.v / 12.0, 0.25, 1.0) * dt
	if absf(r.u) > lim:
		r.u = clampf(r.u, -lim, lim)
		r.v *= 1.0 - 0.6 * dt
		r.edge = true
	else:
		r.edge = false
	# things on the track
	var q := fposmod(r.s, track.total)
	for bi in track.boosts.size():
		var b: float = track.boosts[bi]
		if q >= b and q < b + 5.4 and r.pad_hit != bi:
			r.pad_hit = bi
			r.boost = maxf(r.boost, PAD_TIME)
			if r.player:
				event.emit("pad", null)
	var air := track.in_ranges(r.s, track.gaps)
	if air and not r.air and r.player:
		event.emit("jump", null)
	if not air and r.air and r.player:
		event.emit("land", null)
	r.air = air
	if in_loop and not r.was_loop and r.player:
		event.emit("loop", null)
	r.was_loop = in_loop
	# laps
	var lap := floori(r.s / track.total)
	if lap > r.lap and r.s > 0.0:
		r.lap = lap
		if r.lap >= LAPS and not r.done:
			r.done = true
			finish_order.append(r)
			if r.player:
				state = "done"
				done_t = 7.0
				event.emit("finish", finish_order.size())
		elif r.player and not r.done:
			event.emit("lap", r.lap + 1)

func _bumps(_dt: float) -> void:
	for i in racers.size():
		for j in range(i + 1, racers.size()):
			var a: Dictionary = racers[i]
			var b: Dictionary = racers[j]
			var ds: float = b.s - a.s
			var du: float = b.u - a.u
			if absf(ds) < CAR_LEN * 0.95 and absf(du) < 2.2:
				var push := (2.2 - absf(du)) * 0.5
				var dir := signf(du) if du != 0.0 else 1.0
				a.u -= dir * push
				b.u += dir * push
				# the one behind can't drive through: it slows to the front one's speed
				var back: Dictionary = a if ds > 0.0 else b
				var front: Dictionary = b if ds > 0.0 else a
				if back.v > front.v and absf(du) < 1.6:
					var dv: float = back.v - front.v
					back.v = front.v
					front.v += dv * 0.3
					if back.player or front.player:
						event.emit("bump", dv)

func _places() -> void:
	var order := racers.duplicate()
	order.sort_custom(func(x, y):
		var fx: int = _finish_index(x)
		var fy: int = _finish_index(y)
		if fx >= 0 or fy >= 0:
			if fx < 0: return false
			if fy < 0: return true
			return fx < fy
		return x.s > y.s)
	for i in order.size():
		order[i].place = i + 1

func _finish_index(r: Dictionary) -> int:
	for i in finish_order.size():
		if is_same(finish_order[i], r):
			return i
	return -1

func _stars(_dt: float) -> void:
	var me: Dictionary = racers[0]
	var q := fposmod(me.s, track.total)
	for st in stars:
		if st.gone:
			continue
		var ds: float = absf(q - st.s)
		if ds < 2.4 and absf(me.u - st.u) < 2.4:
			st.gone = true
			st.node.visible = false
			event.emit("star", st.node.position)

func _pose(r: Dictionary, dt: float) -> void:
	var a: Array = track.sample(r.s)
	var p: Vector3 = a[0]
	var f: Vector3 = a[1]
	var up: Vector3 = a[2]
	var right: Vector3 = a[3]
	var pos := p + right * float(r.u)
	var phys: CarPhysics = r.phys
	var basis := Basis(up.cross(f).normalized(), up, f)
	phys.rail = true
	phys.rail_xform = Transform3D(basis, pos)
	phys.x = pos.x
	phys.z = pos.z
	phys.heading = atan2(f.x, f.z)
	phys.move_heading = phys.heading
	phys.speed = r.v
	phys.hop = 0.0
	phys.ground_h = pos.y
	phys.ground_slope = 0.0
	phys.wheel_spin += r.v * dt / 0.45
	phys.braking = r.player and player_throttle < 0.0 and r.v > 1.0
	phys.smooth_steer = lerpf(phys.smooth_steer, -(player_steer if r.player else 0.0) * 0.5, minf(1.0, dt * 6.0))
	phys.boost_time = r.boost
	if r.visual != null:
		(r.visual as CarVisual).update_visual(phys, dt)

## The chase camera: behind and above your car, tilting with the track (round the loop too).
func camera_xform(dt: float, zoom: float, snap := false) -> Transform3D:
	var me: Dictionary = racers[0]
	var z := clampf(zoom, 0.6, 2.0)
	var a: Array = track.sample(me.s)
	var behind: Array = track.sample(me.s - 7.5 * z)
	var p: Vector3 = a[0] + (a[3] as Vector3) * float(me.u) * 0.8
	var up: Vector3 = a[2]
	var bp: Vector3 = behind[0] + (behind[3] as Vector3) * float(me.u) * 0.8
	var desired := bp + (behind[2] as Vector3) * 3.4 * z
	var look := track.point(me.s + 10.0, float(me.u) * 0.5) + up * 0.8
	if snap or dt <= 0.0:
		cam_pos = desired
		cam_look = look
		cam_up = up
	else:
		var k := minf(1.0, dt * 9.0)
		cam_pos = cam_pos.lerp(desired, k)
		cam_look = cam_look.lerp(look, minf(1.0, dt * 12.0))
		cam_up = cam_up.slerp(up, minf(1.0, dt * 5.0)).normalized()
	var t := Transform3D(Basis.IDENTITY, cam_pos)
	return t.looking_at(cam_look, cam_up)

## Spots for the little map: [position, colour] of every racer.
func map_spots() -> Array:
	var out := []
	var cols := [Color(1, 0.2, 0.3), Color("3a86ff"), Color("8ac926"), Color("ffca3a")]
	for i in range(racers.size() - 1, -1, -1):
		var ph: CarPhysics = racers[i].phys
		out.append([Vector2(ph.x, ph.z), cols[i]])
	return out
