class_name Hud
extends Control
## On-screen controls and info, drawn by hand so it stays big, round and
## friendly: the driving dial, the speedometer, the star and trophy
## counter, the settings gear (top right), the mini-map, the rocket boost
## button and the police buttons.
## Multi-touch: one finger can steer while another boosts.

signal settings_pressed
signal siren_pressed
signal lights_toggled
signal boost_pressed
signal jump_pressed

const DEAD_ZONE := 0.18
const BG := Color(0, 0, 0, 0.28)

var settings: GameSettings
var world: World
var steer := 0.0
var throttle := 0.0
## Point-to-drive (map stays still): finger direction on screen and how far out it is.
var absolute := false
var point_dir := Vector2.ZERO
var point_power := 0.0
var dial_angle := 0.0     # where the knob is drawn
var dial_amount := 0.0

# info set by the game each frame
var speed01 := 0.0
var boosting := false
var stars := 0
var stars_left := 0
var total_stars := 0
var car_pos := Vector2.ZERO
var car_heading := 0.0
var star_spots: Array = []
var robber_pos = null
var police := false
var lights_on := false
var caught := 0
var zone_name := ""
var zone_time := 0.0
var message := ""
var message_time := 0.0
var star_pop := 0.0
## Fuel tank 0..1, or -1 when fuel is switched off.
var fuel := -1.0
var fuel_filling := false
var fuel_spots: Array = []
var gate_spots: Array = []   # Open Sea: the next gate of each trail
## Maths mode: the sum on screen ("" when off), which sum of the round, right first time.
var maths_text := ""
var maths_number := 0
var maths_score := 0
var answer_spots: Array = []
var answer_hint = null
## Riding the rollercoaster: only messages show.
var riding := false
# race track
var race := false
var race_lap := 1
var race_laps := 3
var underwater := false   # race: driving through the sea tube
var race_place := 1
var race_count := ""        # "3", "2", "1", "GO!" during the countdown
var boost_charge := 1.0
## Wetland horse: a jump button where the boost button is on the race track.
var jump := false
var _jump_down := 0.0
var racer_spots: Array = []  # [Vector2, Color]
var friend_spots: Array = []  # friends playing together (Vector2)
var _boost_down := 0.0
## City Rider in the rain: wipers sweep raindrops off the screen.
var wipers := false
var delivery_on := false
var deliveries := 0
var _drops: Array = []   # {p: Vector2 (0..1), r, age}
var _wipe_t := 0.0

var _touches := {}        # index -> "dial" / "boost" / ...
var _icons := {}
var _font: Font

func _ready() -> void:
	Controls.setup()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	for n in ["gear", "star", "trophy"]:
		_icons[n] = load("res://assets/icons/%s.png" % n)

# ------------------------------------------------------------------ layout

func _ui_scale() -> float:
	return clampf(size.y / 800.0, 0.6, 2.0)

func dial_center() -> Vector2:
	var s := _ui_scale()
	var r := dial_radius()
	var x := r + 60.0 * s
	if settings != null and settings.dial_on_right:
		x = size.x - x
	return Vector2(x, size.y - r - 50.0 * s)

func dial_radius() -> float:
	return 150.0 * _ui_scale()

func _right_side() -> bool:
	# the side WITHOUT the dial
	return settings == null or not settings.dial_on_right

# ---- gamepad layout: steer left/right on the left, go and reverse on the right
func _pad() -> bool:
	return settings != null and settings.gamepad

func pad_radius() -> float:
	return 80.0 * _ui_scale()

## which pad button: "left", "right" (steering), "gas", "rev"
func pad_center(which: String) -> Vector2:
	var s := _ui_scale()
	var r := pad_radius()
	match which:
		"left": return Vector2(60.0 * s + r, size.y - 50.0 * s - r)
		"right": return Vector2(60.0 * s + r * 3.0 + 30.0 * s, size.y - 50.0 * s - r)
		"gas": return Vector2(size.x - 60.0 * s - r, size.y - 50.0 * s - r * 3.0 - 24.0 * s)
	return Vector2(size.x - 60.0 * s - r, size.y - 50.0 * s - r)

## The bottom-right action spot: boost on the race track, jump for the horse.
func action_center() -> Vector2:
	var s := _ui_scale()
	if _pad():
		return Vector2(size.x - 365.0 * s, size.y - 120.0 * s)
	var x := size.x - 230.0 * s if _right_side() else 230.0 * s
	return Vector2(x, size.y - 120.0 * s)

func button_radius() -> float:
	return 78.0 * _ui_scale()

func siren_center() -> Vector2:
	var h := action_center()
	return h + Vector2(0, -190.0 * _ui_scale())

func boost_center() -> Vector2:
	return action_center()

func lights_center() -> Vector2:
	var h := action_center()
	var dx := -150.0 if _right_side() else 150.0
	return h + Vector2(dx * _ui_scale(), -110.0 * _ui_scale())

## The speedometer, top left of everything.
func speedo_rect() -> Rect2:
	var s := _ui_scale()
	return Rect2(24.0 * s, 18.0 * s, 340.0 * s, 72.0 * s)

## The settings gear: always in the top right corner.
func gear_icon_rect() -> Rect2:
	var s := _ui_scale()
	var w := 70.0 * s
	return Rect2(size.x - w - 20.0 * s, 16.0 * s, w, w)

## The mini-map sits under the gear.
func map_rect() -> Rect2:
	var s := _ui_scale()
	var w := 210.0 * s
	var g := gear_icon_rect()
	return Rect2(size.x - w - 20.0 * s, g.end.y + 14.0 * s, w, w)

# ------------------------------------------------------------------ input

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey or event is InputEventJoypadButton:
		_handle_action(event)
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			var what := _hit(t.position)
			if what == "":
				return
			_touches[t.index] = what
			match what:
				"dial": _dial_move(t.position)
				"siren": siren_pressed.emit()
				"lights": lights_toggled.emit()
				"gear": settings_pressed.emit()
				"boost":
					_boost_down = 0.25
					boost_pressed.emit()
				"jump":
					_jump_down = 0.25
					jump_pressed.emit()
			get_viewport().set_input_as_handled()
		else:
			if _touches.get(t.index, "") == "dial":
				steer = 0.0
				throttle = 0.0
				dial_amount = 0.0
				point_dir = Vector2.ZERO
				point_power = 0.0
			_touches.erase(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _pad() and PAD_KEYS.has(_touches.get(d.index, "")):
			# sliding a finger from one pad button to the next switches button
			var w := _hit(d.position)
			if PAD_KEYS.has(w):
				_touches[d.index] = w
			get_viewport().set_input_as_handled()
			return
		if _touches.get(d.index, "") == "dial":
			_dial_move(d.position)
			get_viewport().set_input_as_handled()

const PAD_KEYS := ["left", "right", "gas", "rev"]

func _pad_held(w: String) -> bool:
	return _touches.values().has(w)

func _hit(p: Vector2) -> String:
	if _pad():
		for w in ["left", "right", "gas", "rev"]:
			if p.distance_to(pad_center(w)) < pad_radius() * 1.2:
				return w
	elif p.distance_to(dial_center()) < dial_radius() * 1.25:
		return "dial"
	if race and p.distance_to(boost_center()) < button_radius() * 1.15:
		return "boost"
	if jump and p.distance_to(boost_center()) < button_radius() * 1.15:
		return "jump"
	if police and p.distance_to(siren_center()) < button_radius() * 0.9:
		return "siren"
	if police and p.distance_to(lights_center()) < button_radius() * 0.8:
		return "lights"
	if gear_icon_rect().grow(16).has_point(p):
		return "gear"
	return ""

func _dial_move(p: Vector2) -> void:
	var v := (p - dial_center()) / dial_radius()
	var d := v.length()
	if absolute:
		# point-to-drive: the dial gives a direction on the screen and how fast
		dial_amount = minf(d, 1.0)
		dial_angle = atan2(v.x, -v.y)
		if d < DEAD_ZONE:
			point_dir = Vector2.ZERO
			point_power = 0.0
		else:
			point_dir = v / d
			point_power = clampf((d - DEAD_ZONE) / (1.0 - DEAD_ZONE), 0.35, 1.0)
		return
	if d < DEAD_ZONE:
		steer = 0.0
		throttle = 0.0
		dial_amount = d
		dial_angle = 0.0
		return
	# angle from straight up, positive to the right
	var a := atan2(v.x, -v.y)
	dial_angle = a
	dial_amount = minf(d, 1.0)
	var power := clampf((d - DEAD_ZONE) / (1.0 - DEAD_ZONE), 0.35, 1.0)
	var forward := absf(a) <= deg_to_rad(125.0)
	# Steering follows the finger's angle in a straight line: a little to the side
	# turns a little, 75 degrees or more is full lock. A small band around straight
	# ahead (and straight back) means "go straight", so the car doesn't wander.
	var off := a if forward else signf(a) * (PI - absf(a))
	var full := deg_to_rad(75.0) if forward else deg_to_rad(50.0)
	var band := deg_to_rad(7.0)
	steer = signf(off) * clampf((absf(off) - band) / (full - band), 0.0, 1.0)
	throttle = power if forward else -power

## Keyboard / gamepad (see Controls for the mapping). A finger on the dial wins.
func keyboard_drive() -> void:
	if _pad() and (_touches.values().any(func(v): return PAD_KEYS.has(v))):
		steer = (1.0 if _pad_held("right") else 0.0) - (1.0 if _pad_held("left") else 0.0)
		throttle = (1.0 if _pad_held("gas") else 0.0) - (1.0 if _pad_held("rev") else 0.0)
		return
	if not _touches.values().has("dial"):
		steer = Input.get_axis("steer_left", "steer_right")
		throttle = Input.get_axis("drive_back", "drive_forward")

## Horn, boost, siren and lights from the keyboard or gamepad.
func _handle_action(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed("boost") and race:
		_boost_down = 0.25
		boost_pressed.emit()
	elif event.is_action_pressed("jump") and jump:
		_jump_down = 0.25
		jump_pressed.emit()
	elif event.is_action_pressed("siren") and police:
		siren_pressed.emit()
	elif event.is_action_pressed("lights") and police:
		lights_toggled.emit()

# ------------------------------------------------------------------ drawing

func _process(dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	if _jump_down > 0.0:
		_jump_down -= dt
	if _boost_down > 0.0:
		_boost_down -= dt
	if zone_time > 0.0:
		zone_time -= dt
	if message_time > 0.0:
		message_time -= dt
	if star_pop > 0.0:
		star_pop = maxf(0.0, star_pop - dt * 3.0)
	queue_redraw()

func _text(pos: Vector2, s: String, sz: int, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_CENTER, width := -1.0, outline := 8) -> void:
	if outline > 0:
		draw_string_outline(_font, pos, s, align, width, sz, outline, Color(0.1, 0.1, 0.2, 0.85))
	draw_string(_font, pos, s, align, width, sz, col)

func _draw() -> void:
	var s := _ui_scale()
	if riding:
		_draw_message(s)
		return
	if wipers:
		_draw_wipers(s)
	if underwater:
		_draw_underwater()
	if _pad():
		_draw_pad(s)
	else:
		_draw_dial(s)
	if police:
		_draw_police_buttons(s)
	if race:
		_draw_race(s)
	if jump:
		_draw_jump(s)
	_draw_speedometer(s)
	_draw_stars(s)
	_draw_gear_icon(s)
	_draw_map(s)
	_draw_maths(s)
	if zone_time > 0.0 and zone_name != "":
		var a := clampf(zone_time, 0.0, 1.0)
		var y := (300.0 if maths_text != "" else 150.0) * s
		var w := 520.0 * s
		draw_rect(Rect2(size.x * 0.5 - w * 0.5, y - 52.0 * s, w, 72.0 * s), Color(1, 1, 1, 0.75 * a), true)
		_text(Vector2(size.x * 0.5 - w * 0.5, y), zone_name, int(48 * s), Color(1, 0.45, 0.1, a), HORIZONTAL_ALIGNMENT_CENTER, w, int(10 * s))
	if delivery_on:
		var r := Rect2(20 * s, 174 * s, 230 * s, 50 * s)
		draw_rect(r, BG, true)
		_text(Vector2(r.position.x + 14 * s, r.position.y + 35 * s), "Deliveries: %d" % deliveries, int(28 * s), Color(1, 0.85, 0.5), HORIZONTAL_ALIGNMENT_LEFT, -1, int(5 * s))
	_draw_message(s)

func _draw_message(s: float) -> void:
	if message_time > 0.0 and message != "":
		var a := clampf(message_time, 0.0, 1.0)
		var bounce := 1.0 + 0.15 * sin(message_time * 12.0) * clampf(message_time - 1.5, 0.0, 1.0)
		var sz := int(84 * s * bounce)
		_text(Vector2(0, size.y * 0.42), message, sz, Color(1, 0.85, 0.1, a), HORIZONTAL_ALIGNMENT_CENTER, size.x, int(14 * s))

func _draw_pad(s: float) -> void:
	var r := pad_radius()
	for w in PAD_KEYS:
		var c := pad_center(w)
		var down := _pad_held(w)
		var rr := r * (0.93 if down else 1.0)
		var col := Color(0.25, 0.6, 1.0) if (w == "left" or w == "right") else (Color(0.3, 0.8, 0.35) if w == "gas" else Color(1, 0.6, 0.2))
		draw_circle(c + Vector2(4, 7) * s, rr, Color(0, 0, 0, 0.25))
		draw_circle(c, rr, col.lightened(0.25) if down else col)
		draw_arc(c, rr, 0, TAU, 48, Color(1, 1, 1, 0.95), 6.0 * s, true)
		var d := {"left": Vector2(-1, 0), "right": Vector2(1, 0), "gas": Vector2(0, -1), "rev": Vector2(0, 1)}[w] as Vector2
		var sd := Vector2(-d.y, d.x)
		var tip := c + d * 34.0 * s
		draw_colored_polygon(PackedVector2Array([tip, c - d * 20.0 * s + sd * 36.0 * s, c - d * 20.0 * s - sd * 36.0 * s]), Color.WHITE)
		if w == "gas" or w == "rev":
			_text(c + Vector2(-r, r * 0.95), "GO" if w == "gas" else "R", int(26 * s), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r * 2, int(5 * s))

func _draw_dial(s: float) -> void:
	var c := dial_center()
	var r := dial_radius()
	draw_circle(c, r, Color(1, 1, 1, 0.22))
	draw_arc(c, r, 0, TAU, 64, Color(1, 1, 1, 0.75), 6.0 * s, true)
	if absolute:
		# point-to-drive: a plain ring with four arrows
		draw_arc(c, r - 10.0 * s, 0, TAU, 64, Color(0.35, 0.9, 0.45, 0.8), 10.0 * s, true)
		for a in [0.0, PI * 0.5, PI, PI * 1.5]:
			var dir := Vector2(sin(a), -cos(a))
			var side := Vector2(-dir.y, dir.x)
			var tip := c + dir * r * 0.62
			draw_colored_polygon(PackedVector2Array([tip + dir * 20 * s, tip - dir * 10 * s + side * 18 * s, tip - dir * 10 * s - side * 18 * s]), Color(1, 1, 1, 0.85))
	else:
		_draw_dial_relative(c, r, s)
	_draw_knob(c, r, s)

func _draw_dial_relative(c: Vector2, r: float, s: float) -> void:
	# forward half (green) and reverse wedge (orange)
	var rev := deg_to_rad(125.0)
	draw_arc(c, r - 10.0 * s, -PI * 0.5 - rev, -PI * 0.5 + rev, 48, Color(0.35, 0.9, 0.45, 0.8), 10.0 * s, true)
	draw_arc(c, r - 10.0 * s, -PI * 0.5 + rev, -PI * 0.5 - rev + TAU, 24, Color(1, 0.6, 0.2, 0.85), 10.0 * s, true)
	# arrow up and R at the bottom
	var up := c + Vector2(0, -r * 0.62)
	draw_colored_polygon(PackedVector2Array([up + Vector2(0, -22 * s), up + Vector2(20 * s, 8 * s), up + Vector2(-20 * s, 8 * s)]), Color(1, 1, 1, 0.9))
	_text(c + Vector2(-40 * s, r * 0.75), "R", int(34 * s), Color(1, 0.75, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 80 * s, int(6 * s))

func _draw_knob(c: Vector2, r: float, s: float) -> void:
	var k := c + Vector2(sin(dial_angle), -cos(dial_angle)) * dial_amount * r * 0.78
	draw_circle(k + Vector2(4, 6) * s, 46.0 * s, Color(0, 0, 0, 0.25))
	var kc := Color(1, 0.55, 0.2) if throttle < 0.0 else Color(0.2, 0.75, 1.0)
	draw_circle(k, 46.0 * s, kc)
	draw_circle(k + Vector2(-12, -14) * s, 16.0 * s, Color(1, 1, 1, 0.45))
	draw_arc(k, 46.0 * s, 0, TAU, 40, Color(1, 1, 1, 0.9), 5.0 * s, true)

## The horse's jump button: a round green button with an arrow that hops up.
func _draw_jump(s: float) -> void:
	var c := boost_center()
	var r := button_radius() * (0.92 if _jump_down > 0.0 else 1.0)
	draw_circle(c + Vector2(4, 7) * s, r, Color(0, 0, 0, 0.25))
	draw_circle(c, r, Color(0.45, 0.62, 0.42, 0.92) if _jump_down <= 0.0 else Color(0.6, 0.8, 0.5, 1.0))
	draw_arc(c, r, 0, TAU, 48, Color(1, 1, 0.8, 0.9), 6.0 * s, true)
	# an arrow pointing up, with a little hop line under it
	var col := Color.WHITE
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -42) * s, c + Vector2(-30, -6) * s, c + Vector2(-12, -6) * s,
		c + Vector2(-12, 22) * s, c + Vector2(12, 22) * s, c + Vector2(12, -6) * s, c + Vector2(30, -6) * s]), col)
	draw_line(c + Vector2(-26, 36) * s, c + Vector2(26, 36) * s, col, 6.0 * s, true)
	_text(c + Vector2(-r, r + 34 * s), "JUMP", int(26 * s), col, HORIZONTAL_ALIGNMENT_CENTER, r * 2, int(5 * s))

## Text with a soft dark glow round it, so it reads on any background (no panel).
func _glow_text(pos: Vector2, txt: String, sz: int, col: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var s := _ui_scale()
	draw_string_outline(_font, pos, txt, align, width, sz, int(22 * s), Color(0, 0, 0, 0.16))
	draw_string_outline(_font, pos, txt, align, width, sz, int(14 * s), Color(0, 0, 0, 0.30))
	draw_string_outline(_font, pos, txt, align, width, sz, int(7 * s), Color(0.05, 0.05, 0.12, 0.85))
	draw_string(_font, pos, txt, align, width, sz, col)

## A cartoon rocket: white body, red nose and fins, blue window, flickering flame.
## `tilt` turns it clockwise from pointing straight up (radians).
func _draw_rocket(c: Vector2, k: float, tilt: float, flame_on: bool, pulse: float, col: Color) -> void:
	draw_set_transform(c, tilt, Vector2(k, k))
	var red := Color(0.89, 0.23, 0.23, col.a)
	if flame_on:
		var fl := 26.0 + 9.0 * pulse
		draw_colored_polygon(PackedVector2Array([Vector2(-9, 28), Vector2(0, 28 + fl), Vector2(9, 28)]), Color(1, 0.4, 0.1, 0.95))
		draw_colored_polygon(PackedVector2Array([Vector2(-5, 28), Vector2(0, 28 + fl * 0.65), Vector2(5, 28)]), Color(1, 0.9, 0.3))
	draw_colored_polygon(PackedVector2Array([Vector2(-12, 6), Vector2(-27, 30), Vector2(-27, 40), Vector2(-11, 30)]), red)
	draw_colored_polygon(PackedVector2Array([Vector2(12, 6), Vector2(27, 30), Vector2(27, 40), Vector2(11, 30)]), red)
	var body := PackedVector2Array([Vector2(0, -48), Vector2(8, -37), Vector2(12, -20), Vector2(13, 0), Vector2(12, 22),
		Vector2(10, 30), Vector2(-10, 30), Vector2(-12, 22), Vector2(-13, 0), Vector2(-12, -20), Vector2(-8, -37)])
	draw_colored_polygon(body, col)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -48), Vector2(8, -37), Vector2(11, -26), Vector2(-11, -26), Vector2(-8, -37)]), red)
	draw_circle(Vector2(0, -6), 8.0, Color(0.6, 0.65, 0.75, col.a))
	draw_circle(Vector2(0, -6), 5.5, Color(0.27, 0.72, 1.0, col.a))
	draw_circle(Vector2(-1.5, -7.5), 1.8, Color(1, 1, 1, 0.8 * col.a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

const PLACES := ["1st", "2nd", "3rd", "4th"]

func _draw_race(s: float) -> void:
	# the boost button: fills up slowly, glows when it's ready
	var c := boost_center()
	var r := button_radius() * (0.92 if _boost_down > 0.0 else 1.0)
	var ready := boost_charge >= 1.0
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 150.0)
	draw_circle(c + Vector2(4, 7) * s, r, Color(0, 0, 0, 0.25))
	draw_circle(c, r, Color(0.25, 0.27, 0.35, 0.85))
	if ready:
		draw_circle(c, r, Color(1.0, 0.35 + 0.15 * pulse, 0.1))
	else:
		# a pie that fills up
		var pts := PackedVector2Array([c])
		var n := 32
		for i in n + 1:
			var a := -PI * 0.5 + TAU * boost_charge * i / n
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		if boost_charge > 0.01:
			draw_colored_polygon(pts, Color(1.0, 0.55, 0.2, 0.75))
	draw_arc(c, r, 0, TAU, 48, Color(1, 1, 0.6) if ready else Color(1, 1, 1, 0.8), (8.0 if ready else 5.0) * s, true)
	# a little rocket, tipped to the upper right; its flame flickers when ready
	var col := Color.WHITE if ready else Color(1, 1, 1, 0.65)
	_draw_rocket(c + Vector2(2, -2) * s, s * 1.15, 0.7, ready, pulse, col)
	_text(c + Vector2(-r, r + 34 * s), "BOOST", int(26 * s), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r * 2, int(5 * s))
	# lap and place: a glowing strip at the bottom middle, no panel
	var lap_txt := "LAP %d/%d" % [race_lap, race_laps]
	var dot_txt := "   ·   "
	var place_txt: String = PLACES[clampi(race_place - 1, 0, 3)]
	var fs := int(46 * s)
	var w1 := _font.get_string_size(lap_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w2 := _font.get_string_size(dot_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w3 := _font.get_string_size(place_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x0 := size.x * 0.5 - (w1 + w2 + w3) * 0.5
	var y0 := size.y - 40.0 * s
	var pc: Color = [Color(1, 0.84, 0.1), Color(0.85, 0.88, 0.95), Color(1, 0.6, 0.3), Color(0.7, 0.85, 1)][clampi(race_place - 1, 0, 3)]
	_glow_text(Vector2(x0, y0), lap_txt, fs, Color.WHITE)
	_glow_text(Vector2(x0 + w1, y0), dot_txt, fs, Color(1, 1, 1, 0.8))
	_glow_text(Vector2(x0 + w1 + w2, y0), place_txt, fs, pc)
	if race_count != "":
		var big := 220 if race_count != "GO!" else 200
		_text(Vector2(0, size.y * 0.45), race_count, int(big * s), Color(1, 0.85, 0.1) if race_count != "GO!" else Color(0.4, 1, 0.4), HORIZONTAL_ALIGNMENT_CENTER, size.x, int(20 * s))

func _draw_police_buttons(s: float) -> void:
	var c := siren_center()
	var r := button_radius() * 0.8
	draw_circle(c, r, Color(0.15, 0.25, 0.85))
	draw_arc(c, r, 0, TAU, 40, Color.WHITE, 5 * s, true)
	_text(c + Vector2(-r, 12 * s), "WEE-OO", int(26 * s), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r * 2, int(5 * s))
	var l := lights_center()
	var lr := button_radius() * 0.7
	var t := Time.get_ticks_msec() / 250.0
	var on_red := lights_on and int(t) % 2 == 0
	draw_circle(l, lr, Color(0.2, 0.2, 0.25))
	draw_circle(l + Vector2(-lr * 0.4, 0), lr * 0.38, Color(1, 0.15, 0.1) if (on_red or not lights_on) else Color(0.4, 0.1, 0.1))
	draw_circle(l + Vector2(lr * 0.4, 0), lr * 0.38, Color(0.2, 0.4, 1) if (not on_red or not lights_on) else Color(0.1, 0.15, 0.4))
	draw_arc(l, lr, 0, TAU, 40, Color(1, 1, 0.3) if lights_on else Color.WHITE, 5 * s, true)
	# caught counter
	var cr := Rect2(size.x * 0.5 - 150 * s, size.y - 80 * s, 300 * s, 60 * s)
	draw_rect(cr, BG, true)
	_text(Vector2(cr.position.x, cr.position.y + 44 * s), "Caught: %d" % caught, int(36 * s), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, int(6 * s))

## The speedometer: the speed in km/h, then ten blocks that grow taller and light up.
func _draw_speedometer(s: float) -> void:
	var r := speedo_rect()
	var kmh := int(roundf(clampf(speed01, 0.0, 1.0) * 120.0))
	var fs := int(64 * s)
	_glow_text(Vector2(r.position.x, r.position.y + 54 * s), "%d" % kmh, fs, Color.WHITE, 104 * s, HORIZONTAL_ALIGNMENT_RIGHT)
	var n := 10
	var x0 := r.position.x + 120 * s
	var lit := clampf(speed01, 0.0, 1.0) * n
	for i in n:
		var h := (12.0 + i * 5.0) * s
		var rc := Rect2(x0 + i * 20.0 * s, r.position.y + 58 * s - h, 16 * s, h)
		var on := float(i) + 0.5 <= lit
		if on:
			var frac := float(i) / (n - 1)
			var col := Color(0.3, 0.9, 0.4).lerp(Color(1, 0.85, 0.2), clampf(frac * 1.6, 0, 1)).lerp(Color(1, 0.3, 0.2), clampf(frac * 2.0 - 1.0, 0, 1))
			if boosting:
				col = Color(0.3, 0.95, 1.0)
			draw_rect(rc.grow(5 * s), Color(col.r, col.g, col.b, 0.22), true)
			draw_rect(rc.grow(2.5 * s), Color(0.05, 0.05, 0.12, 0.7), true)
			draw_rect(rc, col, true)
		else:
			draw_rect(rc.grow(2.5 * s), Color(0.05, 0.05, 0.12, 0.45), true)
			draw_rect(rc, Color(1, 1, 1, 0.16), true)

## Stars, trophies and (if on) the fuel gauge in one rounded strip, top middle.
func _draw_stars(s: float) -> void:
	var has_fuel := fuel >= 0.0
	var w := (16.0 + 240.0 + 150.0 + (176.0 if has_fuel else 0.0)) * s
	var r := Rect2(size.x * 0.5 - w * 0.5, 16.0 * s, w, 66.0 * s)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.1, 0.18, 0.55)
	sb.set_corner_radius_all(int(30 * s))
	draw_style_box(sb, r)
	var x := r.position.x + 16.0 * s
	var base := r.position.y + 49.0 * s
	if maths_text != "":
		# maths: right-first-time count and which sum of the ten
		draw_texture_rect(_icons.star, Rect2(Vector2(x, r.position.y + 9 * s), Vector2(48, 48) * s), false, Color(0.55, 0.9, 0.5))
		_text(Vector2(x + 58 * s, base), "%d" % maths_score, int(44 * s), Color(0.7, 1.0, 0.65), HORIZONTAL_ALIGNMENT_LEFT, -1, int(7 * s))
		_text(Vector2(x + 120 * s, base - 2 * s), "sum %d/10" % maths_number, int(24 * s), Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_LEFT, -1, int(5 * s))
	else:
		var pop := 1.0 + star_pop * 0.4
		var icon := Rect2(Vector2(x, r.position.y + 9 * s) - Vector2(24, 24) * s * (pop - 1.0), Vector2(48, 48) * s * pop)
		draw_texture_rect(_icons.star, icon, false, Color(1, 0.85, 0.1))
		_text(Vector2(x + 58 * s, base), "%d" % stars, int(44 * s), Color(1, 0.92, 0.3), HORIZONTAL_ALIGNMENT_LEFT, -1, int(7 * s))
		_text(Vector2(x + 128 * s, base - 2 * s), "%d left" % stars_left, int(24 * s), Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_LEFT, -1, int(5 * s))
	x += 240.0 * s
	# trophy with total stars (for unlocking cars)
	draw_texture_rect(_icons.trophy, Rect2(Vector2(x, r.position.y + 11 * s), Vector2(44, 44) * s), false, Color(1, 0.8, 0.3))
	_text(Vector2(x + 54 * s, base - 4 * s), "%d" % total_stars, int(34 * s), Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, -1, int(5 * s))
	if has_fuel:
		_draw_fuel(s, Rect2(r.end.x - 176.0 * s, r.position.y + 6.0 * s, 170 * s, 54 * s))

## The fuel gauge: a little pump and a bar, in the strip at the top. Blinks red when low.
func _draw_fuel(s: float, r: Rect2) -> void:
	# pump icon
	var ip := r.position + Vector2(12, 8) * s
	var low := fuel < 0.2
	var blink := low and fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.4
	var icol := Color(1, 0.35, 0.3) if blink else Color(1, 1, 1, 0.95)
	draw_rect(Rect2(ip, Vector2(22, 36) * s), icol, true)
	draw_rect(Rect2(ip + Vector2(4, 5) * s, Vector2(14, 9) * s), Color(0.2, 0.25, 0.3), true)
	draw_line(ip + Vector2(22, 8) * s, ip + Vector2(30, 14) * s, icol, 3 * s)
	draw_line(ip + Vector2(30, 14) * s, ip + Vector2(30, 30) * s, icol, 3 * s)
	# bar
	var bar := Rect2(r.position + Vector2(52, 15) * s, Vector2(106, 24) * s)
	draw_rect(bar, Color(0.12, 0.12, 0.16, 0.8), true)
	var col := Color(0.35, 0.85, 0.45).lerp(Color(1, 0.8, 0.2), clampf((0.5 - fuel) * 3.0, 0, 1))
	if low:
		col = Color(1, 0.35, 0.3) if blink else Color(0.9, 0.3, 0.25)
	if fuel_filling:
		col = Color(0.4, 0.8, 1.0)
	draw_rect(Rect2(bar.position + Vector2(3, 3) * s, Vector2((bar.size.x - 6 * s) * clampf(fuel, 0, 1), bar.size.y - 6 * s)), col, true)
	draw_rect(bar, Color(1, 1, 1, 0.8), false, 2 * s)

## Raindrops gather on the "windscreen" and two wiper blades sweep them away.
func _draw_wipers(s: float) -> void:
	var dt := get_process_delta_time()
	_wipe_t = fmod(_wipe_t + dt / 1.6, 1.0)
	if randf() < dt * 14.0:
		_drops.append({"p": Vector2(randf(), randf() * 0.85), "r": randf_range(5.0, 12.0)})
	# the blades swing from flat to upright and back
	var swing := absf(sin(_wipe_t * PI))
	var ang := lerpf(PI - 0.15, PI * 0.5, swing)
	var len := size.y * 0.95
	var pivots := [Vector2(size.x * 0.3, size.y + 20 * s), Vector2(size.x * 0.72, size.y + 20 * s)]
	var keep := []
	for d in _drops:
		var p := Vector2(d.p.x * size.x, d.p.y * size.y)
		var hit := false
		for pv in pivots:
			var rel: Vector2 = p - pv
			if rel.length() < len and absf(wrapf(atan2(rel.y, rel.x) - (-ang), -PI, PI)) < 0.06:
				hit = true
		if not hit:
			keep.append(d)
			draw_circle(p, d.r * s, Color(0.85, 0.92, 1.0, 0.35))
			draw_circle(p - Vector2(d.r, d.r) * 0.3 * s, d.r * 0.35 * s, Color(1, 1, 1, 0.5))
	_drops = keep.slice(maxi(0, keep.size() - 80))
	for pv in pivots:
		var tip: Vector2 = pv + Vector2(cos(-ang), sin(-ang)) * len
		draw_line(pv, tip, Color(0.1, 0.1, 0.12, 0.85), 9 * s, true)
		draw_line(pv.lerp(tip, 0.35), tip, Color(0.25, 0.25, 0.3, 0.9), 5 * s, true)

## The maths sum, big at the top of the screen.
func _draw_maths(s: float) -> void:
	if maths_text == "":
		return
	var w := 420.0 * s
	var r := Rect2(size.x * 0.5 - w * 0.5, 108 * s, w, 80 * s)
	draw_rect(r, Color(1, 1, 1, 0.85), true)
	draw_rect(r, Color(0.3, 0.45, 0.75), false, 4 * s)
	_text(Vector2(r.position.x, r.position.y + 62 * s), maths_text, int(58 * s), Color(0.2, 0.3, 0.6), HORIZONTAL_ALIGNMENT_CENTER, w, int(6 * s))

func _draw_gear_icon(s: float) -> void:
	var r := gear_icon_rect()
	draw_circle(r.get_center(), r.size.x * 0.5, Color(0, 0, 0, 0.35))
	draw_texture_rect(_icons.gear, r.grow(-12 * s), false, Color.WHITE)

func _draw_map(s: float) -> void:
	if world == null:
		return
	var r := map_rect()
	draw_rect(r.grow(4 * s), Color(1, 1, 1, 0.8), true)
	var half := World.HALF
	var sc := r.size.x / (half * 2.0)
	var to_map := func(p: Vector2) -> Vector2:
		return Vector2(r.position.x + (half - p.x) * sc, r.position.y + (half - p.y) * sc)
	if race and world.race_track != null:
		draw_rect(r, Color("8fcf7a"), true)
		var mp := PackedVector2Array()
		for q in world.race_track.map_line:
			mp.append(to_map.call(q))
		draw_polyline(mp, Color("ff7a1a"), 5 * s)
		for sp in racer_spots:
			draw_circle(to_map.call(sp[0]), 6 * s, sp[1])
			draw_arc(to_map.call(sp[0]), 6 * s, 0, TAU, 16, Color.WHITE, 2 * s)
	elif world.is_run():
		draw_rect(r, Color("8fbf6a") if world.map_id == "jungle" else Color("e2cf8a"), true)
		for pts in world.paths:
			var mp := PackedVector2Array()
			for q in pts:
				mp.append(to_map.call(q))
			draw_polyline(mp, Color(0.55, 0.38, 0.22), 4 * s)
		if not world.finish.is_empty():
			draw_circle(to_map.call(world.finish.p), 5 * s, Color.WHITE)
	elif world.map_id == "wetland":
		draw_rect(r, Color("a8b27c"), true)
		for pd in world.ponds:
			draw_circle(to_map.call(pd.c), maxf(2.5, pd.r * sc), Color("7fa5a0"))
		for bw in world.boardwalks:
			var mp2 := PackedVector2Array()
			var bpts: PackedVector2Array = bw
			var k := 0
			while k < bpts.size():
				mp2.append(to_map.call(bpts[k]))
				k += 12
			if mp2.size() > 1:
				draw_polyline(mp2, Color("8d7653"), 3 * s)
	elif world.map_id == "sea":
		draw_rect(r, Color(0.35, 0.65, 0.88), true)
		for isl in world.islands:
			draw_circle(to_map.call(isl.c), maxf(2.5, (isl.r + 2.0) * sc), Color("ecd9a0"))
			if isl.r > 14.0:
				draw_circle(to_map.call(isl.c), maxf(1.5, isl.r * 0.6 * sc), Color("8cbf6a"))
		for g in gate_spots:
			draw_rect(Rect2(to_map.call(g) - Vector2(4, 4) * s, Vector2(8, 8) * s), Color(1.0, 0.6, 0.1), true)
	elif world.map_id != "town":
		draw_rect(r, Color("e3cf98") if world.map_id == "dunes" else Color("8fcf7a"), true)
		if world.map_id == "seaside":
			var x0: float = World.ROADS[-1] + World.ROAD_W * 0.5 + 6.0
			var a: Vector2 = to_map.call(Vector2(half, half))
			var b: Vector2 = to_map.call(Vector2(x0, -half))
			draw_rect(Rect2(a, b - a), Color(0.3, 0.7, 1.0), true)
		for w in world.water_areas:
			if w is Rect2:
				var a2: Vector2 = to_map.call(w.end)
				draw_rect(Rect2(a2, w.size * sc), Color(0.3, 0.7, 1.0), true)
			else:
				draw_circle(to_map.call(w.c), maxf(2.0, w.r * sc), Color(0.3, 0.7, 1.0))
		for line in world.road_lines:
			var mp := PackedVector2Array()
			for q in line:
				mp.append(to_map.call(q))
			draw_polyline(mp, Color(0.4, 0.42, 0.48), 3 * s)
	else:
		# lands
		var zone_cols := [Color("7bd389"), Color("ffb3d9"), Color("cdd56f"), Color("9ad45f"), Color("f6e3a1")]
		draw_rect(Rect2(to_map.call(Vector2(half, half)), Vector2(half, half) * sc), zone_cols[GameData.Zone.CANDY], true)
		draw_rect(Rect2(to_map.call(Vector2(0, half)), Vector2(half, half) * sc), zone_cols[GameData.Zone.SAFARI], true)
		draw_rect(Rect2(to_map.call(Vector2(0, 0)), Vector2(half, half) * sc), zone_cols[GameData.Zone.FARM], true)
		draw_rect(Rect2(to_map.call(Vector2(half, 0)), Vector2(half, half) * sc), zone_cols[GameData.Zone.BEACH], true)
		draw_rect(Rect2(to_map.call(Vector2(80, 80)), Vector2(160, 160) * sc), zone_cols[GameData.Zone.TOWN], true)
		for w in world.water_areas:
			if w is Rect2:
				var a: Vector2 = to_map.call(w.end)
				draw_rect(Rect2(a, w.size * sc), Color(0.3, 0.7, 1.0), true)
			else:
				draw_circle(to_map.call(w.c), maxf(2.0, w.r * sc), Color(0.3, 0.7, 1.0))
		for line in world.road_lines:
			var mp := PackedVector2Array()
			for q in line:
				mp.append(to_map.call(q))
			draw_polyline(mp, Color(0.4, 0.42, 0.48), 3 * s)
	var blink := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 200.0)
	for p in star_spots:
		draw_circle(to_map.call(p), 4 * s, Color(1, 0.85, 0.0, blink))
	for p in fuel_spots:
		var q: Vector2 = to_map.call(p)
		draw_rect(Rect2(q - Vector2(6, 6) * s, Vector2(12, 12) * s), Color(0.85, 0.3, 0.25), true)
		draw_rect(Rect2(q - Vector2(6, 6) * s, Vector2(12, 12) * s), Color.WHITE, false, 2 * s)
	for p in answer_spots:
		draw_circle(to_map.call(p), 5 * s, Color(1, 1, 1, blink))
	if answer_hint != null:
		draw_circle(to_map.call(answer_hint), 7 * s, Color(0.4, 0.9, 0.4, blink))
	for p in friend_spots:
		draw_circle(to_map.call(p), 7 * s, Color("3a86ff"))
		draw_arc(to_map.call(p), 7 * s, 0, TAU, 16, Color.WHITE, 2 * s)
	if robber_pos != null:
		draw_circle(to_map.call(robber_pos), 7 * s, Color(1, 0.2, 0.2, blink))
		draw_arc(to_map.call(robber_pos), 7 * s, 0, TAU, 16, Color.WHITE, 2 * s)
	# car arrow
	var cp: Vector2 = to_map.call(car_pos)
	var f := Vector2(-sin(car_heading), -cos(car_heading))
	var side := Vector2(-f.y, f.x)
	var pts := PackedVector2Array([cp + f * 12 * s, cp - f * 8 * s + side * 8 * s, cp - f * 4 * s, cp - f * 8 * s - side * 8 * s])
	draw_colored_polygon(pts, Color(1, 0.2, 0.3))
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color.WHITE, 2 * s)


## A blue sea tint with bubbles rising, while racing through the sea tube.
func _draw_underwater() -> void:
	var sz := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.05, 0.35, 0.7, 0.22))
	var t := Time.get_ticks_msec() / 1000.0
	for i in 26:
		var x := fposmod(i * 157.3 + sin(t * 1.3 + i) * 18.0, sz.x)
		var y := sz.y - fposmod(t * (80.0 + (i % 5) * 30.0) + i * 97.0, sz.y + 60.0)
		var r := 4.0 + (i % 4) * 3.0
		draw_arc(Vector2(x, y), r, 0, TAU, 14, Color(1, 1, 1, 0.55), 2.0)
