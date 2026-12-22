class_name RaceGame
extends Node
## Racing on the toy race tracks: you and three animal go-karts, a countdown,
## boost strips on part of the track, a boost button that fills up slowly (and
## a little with every star), loops, jumps, a spiral and a big drop.
## Nobody loses: every place wins stars, then a results card offers a new race.
##
## Smoothness: the race runs in fixed 120 Hz steps and everything you see is
## drawn between the last two steps, so the cars and the camera move evenly
## whatever the frame rate does. The camera is fixed to the track behind you
## (no lagging spring), and the places only change once they've settled.

signal event(kind: String, data: Variant)
# kinds: count (3,2,1,0=go), lap (n), boost, pad, jump, land, loop, spiral, drop,
#        water (true/false), bump, star, finish (place), again

const TOP := 34.0          # m/s, top speed on the throttle
const BOOST_TOP := 52.0
const ACCEL := 12.5
const SIDE_SPEED := 10.0   # how fast you slide across the track
const BOOST_TIME := 2.6
const PAD_TIME := 1.8
const STAR_BOOST := 0.7
const REFILL := 9.0        # seconds for the boost button to fill up again
const CAR_LEN := 2.8
const CAR_W := 2.0
const STEP := 1.0 / 120.0
const PAD_LEN := 9.0
const NAMES := {"dog": "Doggo", "cat": "Whiskers", "lion": "Leo", "tiger": "Stripes", "bear": "Bruno",
	"monkey": "Cheeky", "rabbit": "Hoppy", "sloth": "Slowpoke", "fox": "Foxy", "elephant": "Trunks", "giraffe": "Tall Tim"}

var track: RaceTrack
var world: World
var effects: Effects
var rng := RandomNumberGenerator.new()
var racers: Array = []     # dicts; racers[0] is you
var state := "count"       # count / race / done
var count_t := 0.0
var time := 0.0
var finish_order: Array = []
var boost_charge := 1.0
var stars: Array = []      # {node, s, u, gone}
var laps := 2
var slowmo := 1.0          # main slows the clock while you fly
var player_animal := "dog"
var player_colour := Color.RED
var _acc := 0.0
var _alpha := 1.0
var _last_count := 4
var player_steer := 0.0
var player_throttle := 0.0
var cam_u := 0.0
var cam_up := Vector3.UP
var cam_air := 0.0
var _place_raw := []
var _place_t := 0.0
var _in_water := false

func setup(w: World, fx: Effects, player_car: CarPhysics, animal := "dog", colour := Color.RED) -> void:
	world = w
	track = w.race_track
	laps = track.laps
	effects = fx
	player_animal = animal
	player_colour = colour
	rng.seed = 21
	racers.append({"phys": player_car, "visual": null, "player": true, "name": "You", "animal": animal})
	# three other animals, never the same as yours
	var pool: Array = []
	for a in KartModel.ANIMALS:
		if a[0] != animal:
			pool.append(a[0])
	for k in 3:
		var pick: String = pool[rng.randi() % pool.size()]
		pool.erase(pick)
		var v := CarVisual.new()
		add_child(v)
		var col: Color = KartModel.KART_COLOURS[(KartModel.animal_index(pick) + 3) % KartModel.KART_COLOURS.size()]
		v.build({"kart": pick, "kart_colour": col, "number": k + 2}, -1)
		racers.append({"phys": CarPhysics.new(), "visual": v, "player": false, "name": NAMES.get(pick, pick), "animal": pick,
			"skill": [0.9, 0.86, 0.94][k], "phase": rng.randf() * TAU, "lane": 0.0, "boost_wait": rng.randf_range(6, 14),
			"pad_mood": 0.5})
	_build_stars()
	reset_race()

func reset_race() -> void:
	state = "count"
	count_t = 3.6
	_last_count = 4
	finish_order.clear()
	boost_charge = 1.0
	_acc = 0.0
	slowmo = 1.0
	# a 2 x 2 grid behind the line, you on the front left
	var grid := [[-7.0, -3.2], [-7.0, 3.2], [-13.0, -3.2], [-13.0, 3.2]]
	for i in racers.size():
		var r: Dictionary = racers[i]
		r.s = grid[i][0]
		r.u = grid[i][1]
		r.ps = r.s
		r.pu = r.u
		r.v = 0.0
		r.push = 0.0
		r.yaw = 0.0
		r.boost = 0.0
		r.lap = 0
		r.done = false
		r.place = i + 1
		r.air = false
		r.flying = 0.0
		r.was_loop = false
		r.was_helix = false
		r.on_pad = -1
		r.steer = 0.0
		r.edge = false
		_pose(r, 0.0)
	_place_raw = []
	_place_t = 0.0
	for st in stars:
		st.gone = false
		st.node.visible = true
	cam_u = racers[0].u * 0.7
	cam_up = (track.sample(racers[0].s)[2] as Vector3)
	cam_air = 0.0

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
	if state != "race" or boost_charge < 1.0 or racers[0].done:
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
	return clampi(int(racers[0].lap) + 1, 1, laps)

## Everyone in finishing order, for the results card: [name, animal, place, is_you].
func results() -> Array:
	var order := racers.duplicate()
	order.sort_custom(func(x, y): return int(x.place) < int(y.place))
	var out := []
	for r in order:
		out.append([r.name, r.animal, int(r.place), bool(r.player)])
	return out

func update(dt: float, steer: float, throttle: float) -> void:
	player_steer = steer
	player_throttle = throttle
	_acc += minf(dt, 0.1)
	while _acc >= STEP:
		_acc -= STEP
		_step(STEP)
	_alpha = _acc / STEP
	for r in racers:
		_pose(r, dt)
	# slow-mo while you're high up in the air
	var me: Dictionary = racers[0]
	var want := 0.5 if me.flying > 1.2 else 1.0
	slowmo += (want - slowmo) * minf(1.0, dt * 6.0)

func _step(dt: float) -> void:
	time += dt
	match state:
		"count":
			count_t -= dt
			var c := ceili(count_t - 0.6)
			if c < _last_count and c >= 0:
				_last_count = c
				event.emit("count", c)
			if count_t <= 0.6:
				state = "race"
	if state != "count":
		boost_charge = minf(1.0, boost_charge + dt / REFILL)
	for r in racers:
		r.ps = r.s
		r.pu = r.u
		_drive(r, dt)
	_bumps(dt)
	_places(dt)
	_stars()

func _drive(r: Dictionary, dt: float) -> void:
	var racing := state != "count"
	var want := 0.0
	var side := 0.0
	var q := fposmod(r.s, track.total)
	if r.player:
		if racing and not r.done:
			want = TOP * clampf(player_throttle, 0.0, 1.0)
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
		# wander between lanes, sometimes go for a boost strip, go round anyone in front
		var lane: float = sin(time * 0.35 + r.phase) * 4.5
		for bi in track.boosts.size():
			var b: Dictionary = track.boosts[bi]
			var ahead := fposmod(b.s - q, track.total)
			if ahead < 45.0 and r.pad_mood > 0.45:
				lane = b.u
		for o in racers:
			if is_same(o, r):
				continue
			var ds: float = o.s - r.s
			if ds > 0.0 and ds < 12.0 and absf(o.u - r.u) < CAR_W + 0.6:
				lane = o.u + (CAR_W + 1.0) * (1.0 if r.u >= o.u else -1.0)
		r.lane = clampf(lane, -RaceTrack.W * 0.5 + 1.6, RaceTrack.W * 0.5 - 1.6)
		side = clampf((r.lane - r.u) * 0.5, -1.0, 1.0)
		r.boost_wait -= dt
		if r.boost_wait <= 0.0 and not r.done:
			r.boost_wait = rng.randf_range(10.0, 18.0)
			if gap < 5.0 and gap > -45.0:
				r.boost = BOOST_TIME * 0.8
	r.steer = side
	if r.boost > 0.0:
		r.boost -= dt
		want = BOOST_TOP
	var a: Array = track.sample(r.s)
	var fwd: Vector3 = a[1]
	var in_loop := track.in_loop(r.s)
	var in_helix := track.in_helix(r.s)
	var grav: float = track.cfg.get("gravity", 1.0)
	# rolling up and down hills (whee down the big drop)
	if not in_loop and not r.air:
		r.v -= 9.8 * grav * fwd.y * dt * 0.6
	var rate := ACCEL * (2.4 if r.boost > 0.0 else 1.0)   # a strong (but smooth) push
	var braking: bool = r.player and player_throttle < 0.0
	if r.v < want:
		r.v = minf(want, r.v + rate * dt)
	elif not (fwd.y < -0.05 and not braking):   # going downhill you keep the extra speed
		r.v = maxf(want, r.v - (14.0 if braking else 5.0) * dt)
	r.v = minf(r.v, BOOST_TOP + 6.0)
	if in_loop:
		r.v = maxf(r.v, 21.0)   # always make it round the loop
	if in_helix and racing:
		r.v = maxf(r.v, 17.0)   # and up the spiral
	if track.in_ranges(r.s, track.jumps):
		r.v = maxf(r.v, 22.0)   # and over the jump
	r.v = maxf(r.v, 0.0)
	r.s += r.v * dt
	var lim := RaceTrack.W * 0.5 - CAR_W * 0.5 - 0.3
	r.u += side * SIDE_SPEED * clampf(r.v / 12.0, 0.25, 1.0) * dt
	# bumps push you sideways gently over a few frames, not in one jump
	r.u += r.push * dt
	r.push *= maxf(0.0, 1.0 - 8.0 * dt)
	if absf(r.u) > lim:
		r.u = clampf(r.u, -lim, lim)
		r.v *= 1.0 - 0.6 * dt
		r.push = 0.0
		r.edge = true
	else:
		r.edge = false
	# boost strips: only if you drive over the strip, not just past it
	q = fposmod(r.s, track.total)
	var pad := -1
	for bi in track.boosts.size():
		var b: Dictionary = track.boosts[bi]
		var into := fposmod(q - float(b.s), track.total)
		if into < PAD_LEN and absf(r.u - float(b.u)) < float(b.half) + CAR_W * 0.3:
			pad = bi
	if pad >= 0 and pad != r.on_pad:
		r.boost = maxf(r.boost, PAD_TIME)
		if r.player:
			event.emit("pad", null)
		else:
			r.pad_mood = rng.randf()
	r.on_pad = pad
	# flying
	var gap := track.in_ranges(r.s, track.gaps)
	r.flying = track.air_height(r.s)
	if gap and not r.air and r.player:
		event.emit("jump", null)
	if not gap and r.air and r.player:
		event.emit("land", null)
	r.air = gap
	if in_loop and not r.was_loop and r.player:
		event.emit("loop", null)
	r.was_loop = in_loop
	if in_helix and not r.was_helix and r.player:
		event.emit("spiral", null)
	if not in_helix and r.was_helix and r.player:
		event.emit("drop", null)
	r.was_helix = in_helix
	if r.player:
		var wet := track.in_ranges(r.s, track.tanks)
		if wet != _in_water:
			_in_water = wet
			event.emit("water", wet)
	# laps
	var lap := floori(r.s / track.total)
	if lap > r.lap and r.s > 0.0:
		r.lap = lap
		if r.lap >= laps and not r.done:
			r.done = true
			finish_order.append(r)
			if r.player:
				state = "done"
				_places(1.0, true)
				event.emit("finish", int(r.place))
		elif r.player and not r.done:
			event.emit("lap", r.lap + 1)

func _bumps(_dt: float) -> void:
	for i in racers.size():
		for j in range(i + 1, racers.size()):
			var a: Dictionary = racers[i]
			var b: Dictionary = racers[j]
			if a.flying > 0.5 or b.flying > 0.5:
				continue
			var ds: float = fposmod(b.s - a.s + track.total * 0.5, track.total) - track.total * 0.5
			var du: float = b.u - a.u
			if absf(ds) < CAR_LEN and absf(du) < CAR_W:
				var dir := signf(du) if du != 0.0 else 1.0
				var overlap := CAR_W - absf(du)
				if a.push * -dir < overlap * 6.0:
					a.push = -dir * overlap * 6.0
				if b.push * dir < overlap * 6.0:
					b.push = dir * overlap * 6.0
				# the one behind can't drive through: it slows to the front one's speed
				var back: Dictionary = a if ds > 0.0 else b
				var front: Dictionary = b if ds > 0.0 else a
				if back.v > front.v and absf(du) < CAR_W * 0.75:
					var dv: float = back.v - front.v
					back.v = front.v + dv * 0.2
					front.v += dv * 0.3
					if (back.player or front.player) and dv > 1.5:
						event.emit("bump", dv)

## Places by distance raced. A new order has to hold for 0.4 s before the
## numbers change, so two cars side by side don't make them flicker.
func _places(dt: float, now := false) -> void:
	var order := racers.duplicate()
	order.sort_custom(func(x, y):
		var fx: int = _finish_index(x)
		var fy: int = _finish_index(y)
		if fx >= 0 or fy >= 0:
			if fx < 0: return false
			if fy < 0: return true
			return fx < fy
		return x.s > y.s)
	var ids := order.map(func(r): return racers.find(r))
	if ids != _place_raw:
		_place_raw = ids
		_place_t = 0.0
	_place_t += dt
	if _place_t >= 0.4 or now:
		for i in order.size():
			order[i].place = i + 1

func _finish_index(r: Dictionary) -> int:
	for i in finish_order.size():
		if is_same(finish_order[i], r):
			return i
	return -1

func _stars() -> void:
	var me: Dictionary = racers[0]
	var q := fposmod(me.s, track.total)
	for st in stars:
		if st.gone:
			continue
		var ds: float = absf(q - st.s)
		if ds < 2.6 and absf(me.u - st.u) < 2.8 and me.flying < 2.0:
			st.gone = true
			st.node.visible = false
			# every star gives a little push and fills the boost button a bit
			me.boost = maxf(me.boost, STAR_BOOST)
			boost_charge = minf(1.0, boost_charge + 0.12)
			event.emit("star", st.node.position)

## Where a racer is between the last two steps (s, u).
func _lerp_su(r: Dictionary) -> Vector2:
	var s: float = lerpf(r.ps, r.s, _alpha)
	var u: float = lerpf(r.pu, r.u, _alpha)
	return Vector2(s, u)

func _pose(r: Dictionary, dt: float) -> void:
	var su := _lerp_su(r)
	var a: Array = track.sample(su.x)
	var p: Vector3 = a[0]
	var f: Vector3 = a[1]
	var up: Vector3 = a[2]
	var right: Vector3 = a[3]
	var air := track.air_height(su.x)
	var pos := p + right * su.y + up * air
	# nose follows the flight: up off the ramp, down onto the landing
	if air > 0.0:
		var slope := (track.air_height(su.x + 1.0) - air)
		f = (f + up * slope).normalized()
		up = right.cross(f).normalized()
	# sliding across the track turns the kart's nose that way (and its front wheels more)
	var side_v: float = (r.u - r.pu) / STEP
	var want_yaw := atan2(side_v, maxf(absf(r.v), 4.0)) * 1.3
	if air > 0.0:
		want_yaw *= 0.3
	r.yaw = lerpf(float(r.get("yaw", 0.0)), clampf(want_yaw, -0.45, 0.45), minf(1.0, dt * 9.0))
	var yaw: float = r.yaw
	f = (f * cos(yaw) + right * sin(yaw)).normalized()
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
	phys.wheel_spin += r.v * dt / 0.37
	phys.braking = r.player and player_throttle < 0.0 and r.v > 1.0
	phys.smooth_steer = lerpf(phys.smooth_steer, -float(r.steer) * 0.5, minf(1.0, dt * 8.0))
	# front wheels point a bit further into the slide than the body does
	var wheel_turn: float = yaw * 0.9 * (1.0 if right.dot(basis.x) > 0.0 else -1.0)
	phys.steer_angle = lerpf(phys.steer_angle, clampf(wheel_turn, -0.5, 0.5), minf(1.0, dt * 12.0))
	phys.boost_time = r.boost
	if r.visual != null:
		(r.visual as CarVisual).update_visual(phys, dt)

## The chase camera: fixed to the track behind your kart (round the loop too).
## Only the sideways follow and the tilt are smoothed, by elapsed time.
func camera_xform(dt: float, zoom: float, snap := false) -> Transform3D:
	var me: Dictionary = racers[0]
	var su := _lerp_su(me)
	var z := clampf(zoom, 0.6, 2.0)
	var back := 7.5 * z
	var behind: Array = track.sample(su.x - back)
	var a: Array = track.sample(su.x)
	var air := track.air_height(su.x)
	if snap or dt <= 0.0:
		cam_u = su.y * 0.7
		cam_up = behind[2]
		cam_air = air
	else:
		cam_u = lerpf(cam_u, su.y * 0.7, 1.0 - exp(-dt * 6.0))
		var to_up: Vector3 = behind[2]
		var mixed := cam_up.lerp(to_up, 1.0 - exp(-dt * 7.0))
		cam_up = mixed.normalized() if mixed.length() > 0.2 else to_up
		cam_air = lerpf(cam_air, air, 1.0 - exp(-dt * 5.0))
	var pos: Vector3 = behind[0] + (behind[3] as Vector3) * cam_u + cam_up * (3.2 * z + cam_air * 0.75)
	# fly-by: high in the air the camera swings out to the side to watch you
	pos += (behind[3] as Vector3) * cam_air * 0.5
	var look: Vector3 = track.point(su.x + 9.0, su.y * 0.5) + (a[2] as Vector3) * (0.9 + air * 0.8)
	var t := Transform3D(Basis.IDENTITY, pos)
	return t.looking_at(look, cam_up)

## Spots for the little map: [position, colour] of every racer.
func map_spots() -> Array:
	var out := []
	var cols := [Color(1, 0.2, 0.3), Color("3a86ff"), Color("8ac926"), Color("ffca3a")]
	for i in range(racers.size() - 1, -1, -1):
		var ph: CarPhysics = racers[i].phys
		out.append([Vector2(ph.x, ph.z), cols[i]])
	return out

func in_water() -> bool:
	return _in_water
