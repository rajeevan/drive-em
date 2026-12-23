extends SceneTree
## Keyboard and gamepad: keys and sticks drive and steer, buttons fire horn/boost/siren/lights, Esc and Start pause.
var main
var f := 0
var fails := 0
var horns := 0
var sirens := 0
var lights := 0
var boosts := 0
var p0 := Vector2.ZERO
var h0 := 0.0

func _init():
	main = load("res://scenes/main.tscn").instantiate()
	main.no_picker = true
	main.force_map = "town"
	root.add_child(main)

func _check(ok: bool, what: String) -> void:
	print("  ", "ok  " if ok else "FAIL", " ", what)
	if not ok: fails += 1

func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func _btn(b: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)

func _axis(a: JoyAxis, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	Input.parse_input_event(e)

func _process(_d) -> bool:
	f += 1
	var hud = main.hud
	if f == 3:
		hud.horn_pressed.connect(func(): horns += 1)
		hud.siren_pressed.connect(func(): sirens += 1)
		hud.lights_toggled.connect(func(): lights += 1)
		hud.boost_pressed.connect(func(): boosts += 1)
		p0 = Vector2(main.car.x, main.car.z); h0 = main.car.heading
		_key(KEY_W, true)
		_key(KEY_D, true)
	if f == 80:
		_check((Vector2(main.car.x, main.car.z) - p0).length() > 3.0, "W drives the car")
		_check(angle_difference(h0, main.car.heading) < -0.1, "D steers right")
		_check(hud.throttle > 0.9 and hud.steer > 0.9, "keys give full throttle and steer")
		_key(KEY_W, false)
		_key(KEY_D, false)
	if f == 82:
		_check(hud.throttle == 0.0 and hud.steer == 0.0, "releasing keys stops input")
		_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		_axis(JOY_AXIS_LEFT_X, -1.0)
	if f == 84:
		_check(hud.throttle > 0.9, "right trigger goes")
		_check(hud.steer < -0.9, "left stick steers left")
		_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		_axis(JOY_AXIS_LEFT_X, 0.0)
		_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	if f == 86:
		_check(hud.throttle < -0.9, "left trigger brakes/reverses")
		_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		_key(KEY_H, true); _key(KEY_H, false)
		_btn(JOY_BUTTON_X, true); _btn(JOY_BUTTON_X, false)
	if f == 88:
		_check(horns == 2, "H and gamepad X blow the horn (%d)" % horns)
		_key(KEY_E, true); _key(KEY_E, false)
		_key(KEY_L, true); _key(KEY_L, false)
		_key(KEY_B, true); _key(KEY_B, false)
	if f == 90:
		_check(sirens == 0 and lights == 0 and boosts == 0, "siren, lights and boost only work where they exist")
		hud.police = true
		hud.race = true
		_key(KEY_E, true); _key(KEY_E, false)
		_btn(JOY_BUTTON_LEFT_SHOULDER, true); _btn(JOY_BUTTON_LEFT_SHOULDER, false)
		_btn(JOY_BUTTON_Y, true); _btn(JOY_BUTTON_Y, false)
	if f == 92:
		_check(sirens == 1 and lights == 1 and boosts == 1, "E siren, left bumper lights, Y boost (%d %d %d)" % [sirens, lights, boosts])
		_check(main.pause_menu == null, "not paused yet")
		_key(KEY_ESCAPE, true); _key(KEY_ESCAPE, false)
	if f == 95:
		_check(main.pause_menu != null, "Esc opens the pause menu")
		_btn(JOY_BUTTON_START, true); _btn(JOY_BUTTON_START, false)
	if f == 98:
		_check(main.pause_menu == null, "gamepad Start closes it again")
		print("FAILURES: ", fails)
		quit(1 if fails > 0 else 0)
	return false
