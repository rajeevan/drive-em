class_name CarPhysics
extends RefCounted
## Arcade car physics tuned for small children: gentle top speed, calm
## steering, and bumps bounce you back instead of stopping you dead.
## Heading 0 faces +Z; forward = (sin h, 0, cos h). Positive steer = right.

const MAX_SPEED := 17.0
const MAX_REVERSE := 7.0
const ACCEL := 7.5
const BRAKE := 22.0
const ROLL := 5.0
const GEAR_PAUSE := 0.35
const BOOST := 1.6
const DRIFT_SPEED := 11.0
## How fast the wheel turns towards the dial (per second), and how fast it comes back to centre.
const STEER_RATE := 4.5
const STEER_RETURN := 9.0
## Most the car can turn (radians per second); about the same at every speed so it always answers.
const MAX_YAW := 1.25
const RADIUS := 1.7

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
var boost_time := 0.0
var wobble := 0.0
var bump_cooldown := 0.0
var hop := 0.0
var hop_vel := 0.0
var gear := 1
var braking := false
var brake_squeal := false
var gear_changed := false
var _stopped_for := 0.0
var bump_dir := Vector2.ZERO
var last_hit: Collider = null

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
	var want := 0 if absf(throttle) < 0.1 else int(signf(throttle))
	var was_braking := braking
	braking = false
	if want == 0:
		_stopped_for = 0.0
		var f := ROLL * dt
		speed = 0.0 if absf(speed) <= f else speed - f * signf(speed)
	elif want == gear:
		_stopped_for = 0.0
		var top := (MAX_SPEED * boost_factor() if gear > 0 else MAX_REVERSE) * clampf(absf(throttle), 0.35, 1.0)
		var v := speed * gear
		if v < top:
			var k := 0.7 if gear < 0 else accel_scale * boost_factor() * (1.0 - 0.6 * clampf(v / (MAX_SPEED * boost_factor()), 0.0, 1.0))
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
	speed = clampf(speed, -MAX_REVERSE, MAX_SPEED * boost_factor())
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
	var yaw := MAX_YAW * clampf(vabs / 4.0, 0.0, 1.0) * (1.0 - 0.35 * clampf(vabs / MAX_SPEED, 0.0, 1.0))
	if not in_air:
		heading += -smooth_steer * yaw * signf(speed) * dt

	# drift: turning hard at speed the tyres let go a little (the look, not much extra turn)
	drifting = not in_air and speed > DRIFT_SPEED and absf(smooth_steer) > 0.6
	if drifting:
		heading += -smooth_steer * yaw * 0.12 * dt
	var grip := 4.0 if drifting else 16.0
	var d := wrapf(heading - move_heading, -PI, PI)
	move_heading += d * minf(1.0, dt * grip)
	drift_angle = d
	if drifting:
		speed *= (1.0 - 0.1 * dt)

	x += sin(move_heading) * speed * dt
	z += cos(move_heading) * speed * dt
	wheel_spin += speed * dt / wheel_r

	# collisions: push out, bounce back when head-on, slide when glancing
	var bump := 0.0
	last_hit = null
	if world != null:
		for _iter in 3:
			var hit := false
			for c in world.nearby(x, z):
				var p: Vector2 = c.penetration(x, z, RADIUS)
				if p == Vector2.ZERO:
					continue
				x += p.x
				z += p.y
				var l := maxf(p.length(), 1e-4)
				var head_on := -(sin(heading) * p.x + cos(heading) * p.y) / l * signf(speed)
				if head_on > 0.3:
					if absf(speed) > bump:
						bump = absf(speed)
						last_hit = c
						bump_dir = p / l
					speed = -speed * 0.45
				else:
					speed *= 0.97
				hit = true
			if not hit:
				break
		var e: float = world.HALF - RADIUS - 0.6
		if absf(x) > e or absf(z) > e:
			if absf(speed) > 3.0:
				bump = maxf(bump, absf(speed))
			x = clampf(x, -e, e)
			z = clampf(z, -e, e)
			speed = -speed * 0.45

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

func launch(up_speed: float) -> void:
	hop_vel = up_speed
	if hop < 0.05:
		hop = 0.05

func ride_on(h: float) -> void:
	hop = h
	hop_vel = 0.0
