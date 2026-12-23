class_name CarPhysics
extends RefCounted
## Arcade car physics tuned for small children: gentle top speed, calm
## steering, and bumps bounce you back instead of stopping you dead.
## Heading 0 faces +Z; forward = (sin h, 0, cos h). Positive steer = right.

const MAX_SPEED := 22.0
const MAX_REVERSE := 7.0
const ACCEL := 9.5
const BRAKE := 22.0
const ROLL := 5.0
const GEAR_PAUSE := 0.35
const BOOST := 1.6
const DRIFT_SPEED := 14.0
## How fast the wheel turns towards the dial (per second), and how fast it comes back to centre.
const STEER_RATE := 4.5
const STEER_RETURN := 9.0
## Most the car can turn (radians per second); about the same at every speed so it always answers.
const MAX_YAW := 1.25
const RADIUS := 1.0
const JUMP_SPEED := 10.5

var x := 0.0
var z := 0.0
var heading := 0.0
var speed := 0.0
var smooth_steer := 0.0
var move_heading := 0.0
var drifting := false
var drift_angle := 0.0
var steer_angle := 0.0
var wheel_spin := 0.0
var wheel_r := 0.45
var accel_scale := 1.0
## Run maps are faster (set by the game); grass beside the track slows you a little.
var speed_scale := 1.0
var ground_k := 1.0
## 1 normally; lower when the fuel tank is empty (the car just crawls along).
var fuel_k := 1.0
## On water (boats, jet skis): glides further and slides more in turns.
var water := false
## Horse riding: a wider turning circle (1 = a car), and a jump button.
var yaw_scale := 1.0
var can_jump := false
## Set when a jump carried you over a low fence or log; the game reads and clears it.
var cleared_low := false
var boost_time := 0.0
var wobble := 0.0
var bump_cooldown := 0.0
var hop := 0.0
var ground_h := 0.0      # height of the road under the car (road hills)
var ground_slope := 0.0  # uphill (+) or downhill (-) along the car
var hop_vel := 0.0
## On the race track the car rides a 3D line (loops too): this is where it is.
var rail := false
var rail_xform := Transform3D.IDENTITY
var gear := 1
var braking := false
var brake_squeal := false
var gear_changed := false
var _stopped_for := 0.0
var bump_dir := Vector2.ZERO
var last_hit: Collider = null
## Size of the car's body: two round ends of radius half_w, half_len from the middle to the nose.
var half_w := 1.0
var half_len := 2.1
## Set when the car gently touched something (soft sound, no bounce) or rolled over a stone.
var touch := 0.0
var touch_cooldown := 0.0
var stone_hit := false
var _last_stone := {}

## Top forward speed right now (boosters, map and grass included).
func top_speed() -> float:
	return MAX_SPEED * speed_scale * ground_k * fuel_k * boost_factor()

func boost_factor() -> float:
	return BOOST if boost_time > 0.0 else 1.0

func reversing() -> bool:
	return gear < 0

func airborne() -> bool:
	return hop > 0.25

## Returns the bump strength (0 when nothing was hit) so the game can play a sound.
func update(dt: float, steer: float, throttle: float, world) -> float:
	brake_squeal = false
	gear_changed = false
	stone_hit = false
	var want := 0 if absf(throttle) < 0.1 else int(signf(throttle))
	var was_braking := braking
	braking = false
	if want == 0:
		_stopped_for = 0.0
		var f := ROLL * (0.45 if water else 1.0) * dt
		speed = 0.0 if absf(speed) <= f else speed - f * signf(speed)
	elif want == gear:
		_stopped_for = 0.0
		var top := (top_speed() if gear > 0 else MAX_REVERSE) * clampf(absf(throttle), 0.35, 1.0)
		var v := speed * gear
		if v < top:
			var k := 0.7 if gear < 0 else accel_scale * boost_factor() * speed_scale * (1.0 - 0.6 * clampf(v / top_speed(), 0.0, 1.0))
			speed += gear * ACCEL * dt * k
		elif v > top + 0.5:
			speed -= gear * ROLL * dt
		if speed * gear > top and speed * gear - top < 0.5:
			speed = top * gear
	else:
		if absf(speed) > 0.3:
			braking = true
			if not was_braking and absf(speed) > 5.0:
				brake_squeal = true
			var f := BRAKE * dt
			speed = 0.0 if absf(speed) <= f else speed - f * signf(speed)
			_stopped_for = 0.0
		elif not was_braking:
			speed = 0.0
			gear = want
			gear_changed = true
			_stopped_for = 0.0
		else:
			speed = 0.0
			braking = true
			_stopped_for += dt
			if _stopped_for > GEAR_PAUSE:
				gear = want
				gear_changed = true
				_stopped_for = 0.0
				braking = false
	speed = clampf(speed, -MAX_REVERSE, MAX_SPEED * speed_scale * boost_factor())
	if world != null and world.has_method("is_run") and world.is_run():
		var off: float = world.distance_to_track(Vector2(x, z)) - world.track_w * 0.5
		ground_k = lerpf(1.0, 0.7, clampf(off / 3.0, 0.0, 1.0))
	else:
		ground_k = 1.0
	if boost_time > 0.0:
		boost_time -= dt

	# steering: rate limited, turn circle widens with speed, no turning when stopped or flying
	var toward_centre := absf(steer) < absf(smooth_steer) or signf(steer) != signf(smooth_steer)
	var max_rate := (STEER_RETURN if toward_centre else STEER_RATE) * dt
	smooth_steer += clampf(steer - smooth_steer, -max_rate, max_rate)
	var vabs := absf(speed)
	var in_air := airborne()
	var wheel_lock := 0.5 / (1.0 + vabs / 8.0)
	steer_angle += (-smooth_steer * wheel_lock - steer_angle) * minf(1.0, dt * 10.0)
	# turning rate: builds up over the first few metres per second, then eases off
	# a little at top speed so fast driving stays calm
	var yaw := MAX_YAW * yaw_scale * clampf(vabs / 4.0, 0.0, 1.0) * (1.0 - 0.35 * clampf(vabs / MAX_SPEED, 0.0, 1.0))
	if not in_air:
		heading += -smooth_steer * yaw * signf(speed) * dt

	# drift: turning hard at speed the tyres let go a little (the look, not much extra turn)
	drifting = not in_air and speed > (7.0 if water else DRIFT_SPEED) and absf(smooth_steer) > 0.6
	if drifting:
		heading += -smooth_steer * yaw * 0.12 * dt
	var grip := 4.0 if drifting else 16.0
	if water:
		grip = 2.2 if drifting else 4.5
	var d := wrapf(heading - move_heading, -PI, PI)
	move_heading += d * minf(1.0, dt * grip)
	drift_angle = d
	if drifting:
		speed *= (1.0 - 0.1 * dt)

	x += sin(move_heading) * speed * dt
	z += cos(move_heading) * speed * dt
	wheel_spin += speed * dt / wheel_r

	# collisions. The car is two round ends (front and back), so it can drive
	# close past trees and walls without touching. Touching something at an
	# angle slides the car along it; only driving straight into something fast
	# gives a cartoon bounce back.
	var bump := 0.0
	last_hit = null
	if world != null:
		var f := Vector2(sin(heading), cos(heading))
		var ends := [half_len - half_w, -(half_len - half_w)]
		for _iter in 3:
			var hit := false
			for o in ends:
				var cx: float = x + f.x * o
				var cz: float = z + f.y * o
				var pens := []
				for c in world.nearby(cx, cz):
					var p: Vector2 = c.penetration(cx, cz, half_w)
					if p != Vector2.ZERO:
						if c.kind == "low" and hop > 0.45:
							cleared_low = true   # jumping over a fence, log or hay bale
							continue
						pens.append([p, c])
				if world.has_method("track_push"):
					var tp: Vector2 = world.track_push(cx, cz, half_w)
					if tp != Vector2.ZERO:
						pens.append([tp, null])
				for pc in pens:
					var p: Vector2 = pc[0]
					x += p.x
					z += p.y
					cx += p.x
					cz += p.y
					hit = true
					bump = maxf(bump, _contact(p, pc[1], f, dt))
			if not hit:
				break
		var edge_p := Vector2(x, z)
		var inside_p: Vector2 = world.clamp_to_edge(edge_p, half_w + 0.6)
		if inside_p != edge_p:
			if absf(speed) > 7.0:
				bump = maxf(bump, absf(speed))
				speed = -speed * 0.3
			else:
				speed *= 0.5
			x = inside_p.x
			z = inside_p.y
		# small stones: a little hop, no stopping
		if world.has_method("bump_at"):
			var found := {}
			for o in ends:
				var b: Dictionary = world.bump_at(x + f.x * o, z + f.y * o, half_w * 0.6)
				if not b.is_empty():
					found = b
			if found.is_empty():
				_last_stone = {}
			elif not is_same(found, _last_stone):
				_last_stone = found
				if hop <= 0.01 and absf(speed) > 2.0:
					hop_vel = minf(1.6 + absf(speed) * 0.08, 3.0)
					hop = 0.02
					stone_hit = true
	if touch_cooldown > 0.0:
		touch_cooldown -= dt

	if hop > 0.0 or hop_vel > 0.0:
		hop_vel -= 30.0 * dt
		hop += hop_vel * dt
		if hop <= 0.0:
			hop = 0.0
			hop_vel = -hop_vel * 0.35 if hop_vel < -4.0 else 0.0
	if bump_cooldown > 0.0:
		bump_cooldown -= dt
	wobble = maxf(0.0, wobble - dt * 1.6)
	if bump > 2.5 and bump_cooldown <= 0.0:
		wobble = 1.0
		hop_vel = minf(3.0 + bump * 0.35, 8.0)
		bump_cooldown = 0.35
		return bump
	return 0.0

## Something pushed the car out by p: slide along it, or bounce if it was a fast head-on hit.
func _contact(p: Vector2, c, f: Vector2, dt: float) -> float:
	var n := p / maxf(p.length(), 1e-4)
	var v := f * speed
	var vn := v.dot(n)
	if vn >= 0.0:
		return 0.0
	var head_on := -vn / maxf(absf(speed), 0.01)
	if head_on > 0.8 and absf(speed) > 7.0:
		var b := absf(speed)
		last_hit = c
		bump_dir = n
		speed = -speed * 0.3
		return b
	# keep the part of the speed along the wall and turn the nose to follow it
	speed *= 1.0 - head_on * 0.75
	var t := v - n * vn
	if t.length() > 0.2 and head_on < 0.85:
		var along := atan2(t.x, t.y) if speed >= 0.0 else atan2(-t.x, -t.y)
		heading = lerp_angle(heading, along, minf(1.0, dt * 5.0 * (1.0 - head_on)))
		move_heading = lerp_angle(move_heading, along, minf(1.0, dt * 5.0 * (1.0 - head_on)))
	if head_on > 0.5 and absf(speed) > 3.0 and touch_cooldown <= 0.0:
		touch = maxf(touch, absf(speed))
		last_hit = c
	return 0.0

## The horse jumps (about 1.5 m high, in the air for 0.6 s). Returns false if already in the air.
func jump() -> bool:
	if not can_jump or hop > 0.05 or rail:
		return false
	hop_vel = JUMP_SPEED
	hop = 0.06
	return true

func launch(up_speed: float) -> void:
	hop_vel = up_speed
	if hop < 0.05:
		hop = 0.05

func ride_on(h: float) -> void:
	hop = h
	hop_vel = 0.0
