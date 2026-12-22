extends SceneTree
## Gamepad layout: touching the pad buttons steers and drives; the zoom screen hides the menu.
var main
var f := 0
var fails := 0

func _init():
	main = load("res://scenes/main.tscn").instantiate()
	main.no_picker = true
	main.force_map = "town"
	root.add_child(main)

func _check(ok: bool, what: String) -> void:
	print("  ", "ok  " if ok else "FAIL", " ", what)
	if not ok: fails += 1

func _touch(i: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = pos
	e.pressed = down
	main.hud._input(e)

var h0 := 0.0
var p0 := Vector2.ZERO

func _process(_d):
	f += 1
	var hud = main.hud
	if f == 3:
		main.settings.gamepad = true
		_check(hud.pad_center("left").x < hud.pad_center("right").x and hud.pad_center("right").x < size_mid(), "steer buttons on the left")
		_check(hud.pad_center("gas").x > size_mid() and hud.pad_center("rev").x > size_mid() and hud.pad_center("gas").y < hud.pad_center("rev").y, "gas above reverse on the right")
		for w in ["left", "right", "gas", "rev"]:
			_check(hud._hit(hud.pad_center(w)) == w, "hit " + w)
		_check(hud._hit(hud.horn_center()) == "horn", "horn reachable")
		var sb: Rect2 = hud.speedbar_rect()
		for w in ["left", "right"]:
			_check(not sb.intersects(Rect2(hud.pad_center(w) - Vector2.ONE * hud.pad_radius(), Vector2.ONE * hud.pad_radius() * 2)), "speed bar clear of " + w)
		p0 = Vector2(main.car.x, main.car.z); h0 = main.car.heading
		_touch(1, hud.pad_center("gas"), true)
		_touch(2, hud.pad_center("right"), true)
	if f == 90:
		var moved := Vector2(main.car.x, main.car.z) - p0
		_check(moved.length() > 3.0, "gas moves the car (%.1f m)" % moved.length())
		var dh := angle_difference(h0, main.car.heading)
		_check(dh < -0.1, "right turns the car clockwise (steer +1 like the dial) (%.2f rad)" % dh)
		_touch(1, hud.pad_center("gas"), false)
		_touch(2, hud.pad_center("right"), false)
	if f == 91:
		_check(hud.steer == 0.0 and hud.throttle == 0.0, "release stops input")
		main._open_settings()
	if f == 93:
		var p: SettingsPanel = main.panel
		_check(p != null and p._panel.visible, "settings open")
		p.begin_zoom()
		_check(p.zoom_mode and not p._panel.visible and not p._dim.visible, "zoom hides the menu")
		var z0: float = main.settings.zoom
		var sl: VSlider = p._zoom_ui.find_children("*", "VSlider", true, false)[0]
		sl.value = 0.0
		_check(not is_equal_approx(main.settings.zoom, z0) and is_equal_approx(main.settings.zoom, 0.6), "bar changes zoom")
		var ok_b: Button = p._zoom_ui.find_children("*", "Button", true, false)[0]
		ok_b.pressed.emit()
		_check(not p.zoom_mode and p._panel.visible, "OK returns to the menu")
		print("FAILURES: ", fails)
		quit(1 if fails > 0 else 0)
	return false

func size_mid() -> float:
	return main.hud.size.x * 0.5
