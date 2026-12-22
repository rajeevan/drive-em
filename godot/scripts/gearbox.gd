class_name Gearbox
extends RefCounted
## Pretend four-speed gearbox for the engine sound (and a short lull in
## acceleration while shifting). Revs climb in each gear; at the top it lifts
## off for a moment, the revs dip, then it pulls again in the next gear.

const IDLE := 0.06
const UPSHIFT := 0.86
const DOWNSHIFT := 0.3
const SHIFT_TIME := 0.3
const RATIOS := [2.3, 1.55, 1.18, 0.78]

var gear := 0
var rpm := 0.0
var engine_load := 0.0
var shifting := false
var just_shifted := false
var _shift_timer := 0.0

func accel_factor() -> float:
	return 0.35 if shifting else 1.0

func _gear_rpm(g: int, v: float) -> float:
	return IDLE + (1.0 - IDLE) * clampf(v * RATIOS[g], 0.0, 1.0)

func update(dt: float, speed: float, max_speed: float, throttle: float, reversing: bool, braking: bool) -> void:
	just_shifted = false
	var v := absf(speed) / max_speed
	var wants_power := absf(throttle) > 0.1 and not braking
	var target: float
	if reversing:
		gear = 0
		_shift_timer = 0.0
		shifting = false
		target = IDLE + v * 1.3
	else:
		if _shift_timer > 0.0:
			_shift_timer -= dt
			if _shift_timer <= 0.0:
				shifting = false
		target = _gear_rpm(gear, v)
		if not shifting and wants_power and target > UPSHIFT and gear < RATIOS.size() - 1:
			gear += 1
			shifting = true
			just_shifted = true
			_shift_timer = SHIFT_TIME
		elif not shifting and gear > 0 and _gear_rpm(gear, v) < DOWNSHIFT:
			gear -= 1
		target = _gear_rpm(gear, v)
	engine_load = 1.0 if (wants_power and not shifting) else 0.0
	if not wants_power:
		target = minf(target, IDLE + (target - IDLE) * 0.85)
	var rate := 7.0 if shifting else 10.0
	rpm += (target + engine_load * 0.04 - rpm) * minf(dt * rate, 1.0)
	rpm = clampf(rpm, 0.0, 1.0)
