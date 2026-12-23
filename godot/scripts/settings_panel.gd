class_name SettingsPanel
extends Control
## The settings menu behind the gear icon. It opens on a home screen of big
## picture tiles (My car, Garage, Game, World, Maths, Controls, Camera, Sound,
## Grown-ups); a tile opens a short page with just that topic and a big Back
## button. "Adjust zoom" on the Camera page hides the menu and shows only the game with a
## tall zoom bar on the right and a big OK button that returns to the menu.

signal changed(what: String)
signal closed

var settings: GameSettings
var _car_buttons := {}
var _colour_buttons: Array = []
var _engine_buttons := {}
var _box: VBoxContainer
var _pages := {}             # tab name -> VBoxContainer
var _tab_buttons := {}
var _panel: PanelContainer
var _dim: ColorRect
var _scroll: ScrollContainer
## The tab that was open last time (kept while the game runs).
static var last_tab := "Home"
const TABS := ["Home", "My car", "Garage", "Game", "World", "Maths", "Controls", "Camera", "Sound", "Grown-ups"]
## Home screen tiles: page name, picture, colour.
const TILES := [
	["My car", "🚗", "d9534f"], ["Garage", "🔧", "e0a31e"], ["Game", "🏁", "e08a1e"],
	["World", "🌍", "2e9cca"], ["Maths", "🔢", "8e5bb5"], ["Controls", "🎮", "4f9d69"],
	["Camera", "🎥", "5b7fbf"], ["Sound", "🔊", "c0568a"], ["Grown-ups", "🔒", "6b7280"]]
var _back: Button
var _title: Label
var _home_only: Array = []   # header buttons that only show on the home screen
## Tabs that show the game above the menu while you change things.
const PEEK_TABS := []
var _thumbs := {}

func setup(s: GameSettings, thumbs := {}) -> void:
	settings = s
	last_tab = "Home"
	_thumbs = thumbs
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = _make_theme()
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.1, 0.2, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_dim = dim
	var panel := PanelContainer.new()
	_panel = panel
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60; panel.offset_right = -60; panel.offset_top = 30; panel.offset_bottom = -30
	add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)
	var top := HBoxContainer.new()
	outer.add_child(top)
	_back = Button.new()
	_back.text = "  ◀ Back  "
	_back.add_theme_font_size_override("font_size", 38)
	_back.add_theme_stylebox_override("normal", _box_style(Color("3a86ff"), 18))
	_back.add_theme_color_override("font_color", Color.WHITE)
	_back.add_theme_color_override("font_hover_color", Color.WHITE)
	_back.add_theme_color_override("font_pressed_color", Color.WHITE)
	_back.pressed.connect(func(): _show_tab("Home"); changed.emit("tab"))
	top.add_child(_back)
	var title := Label.new()
	title.text = "Settings"
	title.add_theme_font_size_override("font_size", 46)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title = title
	top.add_child(title)
	var close := Button.new()
	close.text = "  Drive!  "
	close.add_theme_font_size_override("font_size", 38)
	close.add_theme_stylebox_override("normal", _box_style(Color("38b000")))
	close.add_theme_stylebox_override("hover", _box_style(Color("4cc400")))
	close.add_theme_stylebox_override("pressed", _box_style(Color("2d8c00")))
	close.pressed.connect(func(): closed.emit())
	# changing the map sits right at the top, next to Drive!, so it's easy to find
	var map_b := Button.new()
	map_b.text = "  Change map  "
	map_b.add_theme_font_size_override("font_size", 34)
	map_b.add_theme_stylebox_override("normal", _box_style(Color("8fd6ff")))
	map_b.add_theme_stylebox_override("hover", _box_style(Color("a6e0ff")))
	map_b.add_theme_stylebox_override("pressed", _box_style(Color("6cc4f5")))
	map_b.pressed.connect(func(): changed.emit("map"))
	top.add_child(map_b)
	_home_only.append(map_b)
	# a fresh random layout for the open maps (roads, houses, hills, islands all move)
	if settings.map in ["town", "seaside", "dunes", "sea", "wetland"]:
		var nb := Button.new()
		nb.text = "  New town  " if settings.map == "town" else "  New map  "
		nb.add_theme_font_size_override("font_size", 34)
		nb.add_theme_stylebox_override("normal", _box_style(Color("b8f2a0")))
		nb.add_theme_stylebox_override("hover", _box_style(Color("c8f7b4")))
		nb.add_theme_stylebox_override("pressed", _box_style(Color("9ee080")))
		nb.pressed.connect(func(): changed.emit("newmap"))
		top.add_child(nb)
		_home_only.append(nb)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(16, 0)
	top.add_child(gap)
	top.add_child(close)
	var exit_b := Button.new()
	exit_b.text = "  Exit  "
	exit_b.add_theme_font_size_override("font_size", 34)
	exit_b.add_theme_color_override("font_color", Color.WHITE)
	exit_b.add_theme_stylebox_override("normal", _box_style(Color("e5484d")))
	exit_b.add_theme_stylebox_override("hover", _box_style(Color("ee5d62")))
	exit_b.add_theme_stylebox_override("pressed", _box_style(Color("c93a3f")))
	exit_b.pressed.connect(func(): changed.emit("exit"))
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(12, 0)
	top.add_child(gap2)
	top.add_child(exit_b)
	# one page at a time; the home page is a grid of big tiles
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(body)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pages)
	for t in TABS:
		if t == "Home":
			var grid := GridContainer.new()
			grid.columns = 3
			grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_theme_constant_override("h_separation", 18)
			grid.add_theme_constant_override("v_separation", 18)
			pages.add_child(grid)
			_pages[t] = grid
			for tile in TILES:
				var tb := Button.new()
				tb.text = "%s\n%s" % [tile[1], tile[0]]
				tb.custom_minimum_size = Vector2(0, 170)
				tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				tb.add_theme_font_size_override("font_size", 40)
				var c := Color(tile[2])
				tb.add_theme_stylebox_override("normal", _box_style(c, 28))
				tb.add_theme_stylebox_override("hover", _box_style(c.lightened(0.12), 28))
				tb.add_theme_stylebox_override("pressed", _box_style(c.darkened(0.12), 28))
				for k in ["font_color", "font_hover_color", "font_pressed_color"]:
					tb.add_theme_color_override(k, Color.WHITE)
				var name: String = tile[0]
				tb.pressed.connect(func(): _show_tab(name); changed.emit("tab"))
				grid.add_child(tb)
			continue
		var pg := VBoxContainer.new()
		pg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pg.add_theme_constant_override("separation", 14)
		pages.add_child(pg)
		_pages[t] = pg
	_build()
	_show_tab("Home")
	refresh()

## Shows one tab. The View tab shrinks the menu to the bottom of the screen so
## the game shows above it.
func _show_tab(t: String) -> void:
	last_tab = t
	for k in _pages:
		(_pages[k] as Control).visible = k == t
	var peek := PEEK_TABS.has(t)
	_dim.visible = not peek
	_panel.offset_top = 30
	_panel.anchor_top = 0.42 if peek else 0.0
	_panel.self_modulate = Color(1, 1, 1, 0.92 if peek else 1.0)
	_scroll.scroll_vertical = 0
	_back.visible = t != "Home"
	for hb in _home_only:
		(hb as Control).visible = t == "Home"
	_title.text = "Settings" if t == "Home" else t

## Zoom screen: the menu hides, a tall bar and a big OK button stay on the right.
var zoom_mode := false
var _zoom_ui: Control

func begin_zoom() -> void:
	if zoom_mode:
		return
	zoom_mode = true
	_dim.visible = false
	_panel.visible = false
	_zoom_ui = Control.new()
	_zoom_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_zoom_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_zoom_ui)
	var col := PanelContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	col.offset_left = -150; col.offset_right = -20; col.offset_top = 20; col.offset_bottom = -20
	_zoom_ui.add_child(col)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	col.add_child(v)
	v.add_child(_zoom_label("Far"))
	var sl := VSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.01
	sl.value = inverse_lerp(0.6, 1.6, settings.zoom)
	sl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(70, 0)
	sl.value_changed.connect(func(x): settings.zoom = lerpf(0.6, 1.6, x); changed.emit("zoom"))
	v.add_child(sl)
	v.add_child(_zoom_label("Near"))
	# the big OK sits in the middle of the right side, left of the bar
	var ok := Button.new()
	ok.text = "OK"
	ok.add_theme_font_size_override("font_size", 64)
	ok.add_theme_color_override("font_color", Color.WHITE)
	ok.add_theme_stylebox_override("normal", _box_style(Color("38b000"), 30))
	ok.add_theme_stylebox_override("hover", _box_style(Color("4cc400"), 30))
	ok.add_theme_stylebox_override("pressed", _box_style(Color("2d8c00"), 30))
	ok.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	ok.offset_left = -400; ok.offset_right = -170; ok.offset_top = -100; ok.offset_bottom = 100
	ok.pressed.connect(end_zoom)
	_zoom_ui.add_child(ok)
	changed.emit("tab")

func _zoom_label(s: String) -> Label:
	var l := Label.new()
	l.text = s
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 30)
	return l

func end_zoom() -> void:
	if not zoom_mode:
		return
	zoom_mode = false
	_zoom_ui.queue_free()
	_zoom_ui = null
	_panel.visible = true
	_show_tab(last_tab)
	changed.emit("tab")

## True while the menu is small and the game shows above it.
func peeking() -> bool:
	return PEEK_TABS.has(last_tab)

func _page(t: String) -> void:
	_box = _pages[t]

func _process(_dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs

func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 28
	t.set_stylebox("panel", "PanelContainer", _box_style(Color(1, 1, 1, 0.96), 28, 22))
	t.set_stylebox("normal", "Button", _box_style(Color("e9f1ff")))
	t.set_stylebox("hover", "Button", _box_style(Color("d6e6ff")))
	t.set_stylebox("pressed", "Button", _box_style(Color("b8d4ff")))
	t.set_stylebox("disabled", "Button", _box_style(Color("eeeeee")))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color("223"))
	t.set_color("font_hover_color", "Button", Color("223"))
	t.set_color("font_pressed_color", "Button", Color("223"))
	t.set_color("font_disabled_color", "Button", Color("999"))
	t.set_color("font_color", "Label", Color("223"))
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color("3a86ff")
	grab.set_corner_radius_all(14)
	t.set_stylebox("slider", "HSlider", _box_style(Color("dde6f5"), 10, 6))
	t.set_stylebox("grabber_area", "HSlider", grab)
	t.set_stylebox("grabber_area_highlight", "HSlider", grab)
	t.set_stylebox("slider", "VSlider", _box_style(Color("dde6f5"), 10, 6))
	t.set_stylebox("grabber_area", "VSlider", grab)
	t.set_stylebox("grabber_area_highlight", "VSlider", grab)
	t.set_icon("grabber", "VSlider", _circle_icon(Color("3a86ff"), 30))
	t.set_icon("grabber_highlight", "VSlider", _circle_icon(Color("5a9cff"), 30))
	t.set_icon("grabber", "HSlider", _circle_icon(Color("3a86ff"), 22))
	t.set_icon("grabber_highlight", "HSlider", _circle_icon(Color("5a9cff"), 22))
	return t

func _circle_icon(c: Color, r: int) -> Texture2D:
	var img := Image.create(r * 2, r * 2, false, Image.FORMAT_RGBA8)
	for y in r * 2:
		for x in r * 2:
			var d := Vector2(x - r + 0.5, y - r + 0.5).length()
			var a := clampf(r - d, 0.0, 1.0)
			var col := c if d < r - 3 else Color.WHITE
			col.a = a
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

func _box_style(c: Color, radius := 18, pad := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad; s.content_margin_right = pad
	s.content_margin_top = pad * 0.6; s.content_margin_bottom = pad * 0.6
	return s

func _section(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 34)
	l.add_theme_color_override("font_color", Color("3a5ba0"))
	_box.add_child(l)

func _row() -> HFlowContainer:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", 12)
	r.add_theme_constant_override("v_separation", 12)
	_box.add_child(r)
	return r

func _build() -> void:
	_page("My car")
	_section("Pick your car")
	var cars := _row()
	for c in GameData.CARS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(190, 150)
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.expand_icon = true
		if _thumbs.has(c.id):
			b.icon = _thumbs[c.id]
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(_on_car.bind(c.id))
		cars.add_child(b)
		_car_buttons[c.id] = b

	_section("Colour")
	var cols := _row()
	for i in GameData.COLOURS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(84, 84)
		b.add_theme_stylebox_override("normal", _box_style(GameData.COLOURS[i], 42))
		b.add_theme_stylebox_override("hover", _box_style(GameData.COLOURS[i].lightened(0.15), 42))
		b.add_theme_stylebox_override("pressed", _box_style(GameData.COLOURS[i].darkened(0.15), 42))
		b.pressed.connect(_on_colour.bind(i))
		cols.add_child(b)
		_colour_buttons.append(b)

	_page("World")
	_section("On the Open Sea, ride a")
	var boats := _row()
	for bt in GameData.BOATS:
		var id: String = bt.id
		_toggle(boats, bt.label, func(): return settings.boat_id == id, func(): settings.boat_id = id; _emit("boat"))

	_page("Game")
	_section("Play together (same Wi-Fi)")
	var pt := _row()
	_toggle(pt, "Play together with friends", func(): return false, func(): changed.emit("net"))
	_section("Game")
	var mode := _row()
	_toggle(mode, "Free driving", func(): return not settings.police_mode and not settings.delivery_mode, func(): settings.police_mode = false; settings.delivery_mode = false; _emit("mode"))
	_toggle(mode, "Police chase", func(): return settings.police_mode, func(): settings.police_mode = true; settings.delivery_mode = false; _emit("mode"))
	_toggle(mode, "Delivery jobs", func(): return settings.delivery_mode, func(): settings.delivery_mode = true; settings.police_mode = false; _emit("mode"))
	var mb := Button.new()
	mb.text = "Change map"
	mb.custom_minimum_size = Vector2(260, 70)
	mb.add_theme_stylebox_override("normal", _box_style(Color("8fd6ff")))
	mb.pressed.connect(func(): changed.emit("map"))
	mode.add_child(mb)

	_page("Garage")
	_section("Garage (spend your stars)")
	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 28)
	_box.add_child(_coins_label)
	var gar := _row()
	for item in GameData.GARAGE:
		var b := Button.new()
		b.custom_minimum_size = Vector2(240, 70)
		b.pressed.connect(_on_garage.bind(item))
		gar.add_child(b)
		_garage_buttons.append([b, item])

	_page("World")
	_section("Weather")
	var we := _row()
	for w in [["sunny", "Sunny"], ["rain", "Rain"], ["snow", "Snow"], ["changes", "It changes"]]:
		_toggle(we, w[1], func(): return settings.weather == w[0], func(): settings.weather = w[0]; _emit("sky"))
	_section("Day and night")
	var dn := _row()
	for d in [["day", "Day"], ["night", "Night"], ["changes", "Day, then night"]]:
		_toggle(dn, d[1], func(): return settings.daytime == d[0], func(): settings.daytime = d[0]; _emit("sky"))

	_page("Game")
	_section("Fuel")
	var fu := _row()
	_toggle(fu, "Fuel on (fill up at stations)", func(): return settings.fuel_on, func(): settings.fuel_on = true; _emit("fuel"))
	_toggle(fu, "Fuel off (never runs out)", func(): return not settings.fuel_on, func(): settings.fuel_on = false; _emit("fuel"))

	_page("Maths")
	_section("Maths game")
	var mg := _row()
	_toggle(mg, "Collect stars", func(): return not settings.maths_on, func(): settings.maths_on = false; _emit("maths"))
	_toggle(mg, "Maths: drive to the answer", func(): return settings.maths_on, func(): settings.maths_on = true; _emit("maths"))
	var ops := _row()
	_toggle(ops, "Add  +", func(): return settings.maths_add, func(): _flip_op("maths_add"))
	_toggle(ops, "Take away  -", func(): return settings.maths_sub, func(): _flip_op("maths_sub"))
	_toggle(ops, "Times  ×", func(): return settings.maths_mul, func(): _flip_op("maths_mul"))
	_stepper("Smallest number (+ and -)", func(): return settings.maths_min, func(v):
		settings.maths_min = clampi(v, 0, settings.maths_max))
	_stepper("Biggest number (+ and -)", func(): return settings.maths_max, func(v):
		settings.maths_max = clampi(v, maxi(1, settings.maths_min), 100))
	var tl := Label.new()
	tl.text = "Times tables"
	tl.add_theme_font_size_override("font_size", 26)
	_box.add_child(tl)
	var tt := _row()
	for n in range(1, 11):
		var b := Button.new()
		b.text = str(n)
		b.custom_minimum_size = Vector2(84, 70)
		b.pressed.connect(func():
			var t: Array = settings.maths_tables.duplicate()
			if t.has(n):
				if t.size() > 1:
					t.erase(n)
			else:
				t.append(n)
				t.sort()
			settings.maths_tables = t
			_emit("maths_opts"))
		tt.add_child(b)
		_toggles.append([b, func(): return settings.maths_tables.has(n)])

	_page("My car")
	_section("Car engine sound")
	var eng := _row()
	for e in GameData.ENGINES:
		var b := Button.new()
		b.text = GameData.ENGINE_LABELS[e]
		b.custom_minimum_size = Vector2(190, 70)
		b.pressed.connect(func(): settings.engine_sound = e; _emit("engine"))
		eng.add_child(b)
		_engine_buttons[e] = b
	var note := Label.new()
	note.text = "Trucks, tractor, vans and boats keep their own real sound."
	note.add_theme_font_size_override("font_size", 24)
	note.add_theme_color_override("font_color", Color("5b6b85"))
	_box.add_child(note)

	_page("Camera")
	_section("Zoom")
	var zrow := _row()
	var zb := Button.new()
	zb.text = "Adjust zoom"
	zb.custom_minimum_size = Vector2(300, 80)
	zb.add_theme_font_size_override("font_size", 34)
	zb.pressed.connect(begin_zoom)
	zrow.add_child(zb)

	_page("Controls")
	_section("Controls")
	var kind := _row()
	_toggle(kind, "Steering dial", func(): return not settings.gamepad, func(): settings.gamepad = false; _emit("dial"))
	_toggle(kind, "Gamepad buttons", func(): return settings.gamepad, func(): settings.gamepad = true; _emit("dial"))
	var note2 := Label.new()
	note2.text = "Gamepad: steer left and right on the left, go and reverse on the right."
	note2.add_theme_font_size_override("font_size", 24)
	note2.add_theme_color_override("font_color", Color("5b6b85"))
	_box.add_child(note2)
	_section("Keyboard and gamepad")
	var help := Label.new()
	var lines := PackedStringArray()
	lines.append("Keyboard")
	for h in Controls.HELP_KEYBOARD:
		lines.append("   %s: %s" % [h[0], h[1]])
	lines.append("Gamepad")
	for h in Controls.HELP_GAMEPAD:
		lines.append("   %s: %s" % [h[0], h[1]])
	help.text = "\n".join(lines)
	help.add_theme_font_size_override("font_size", 24)
	help.add_theme_color_override("font_color", Color("5b6b85"))
	_box.add_child(help)
	var side := _row()
	_toggle(side, "Dial on the left", func(): return not settings.dial_on_right, func(): settings.dial_on_right = false; _emit("dial"))
	_toggle(side, "Dial on the right", func(): return settings.dial_on_right, func(): settings.dial_on_right = true; _emit("dial"))
	_page("Camera")
	_section("Camera")
	var view := _row()
	_toggle(view, "Map stays still", func(): return not settings.turn_view and not settings.rider_view, func(): settings.turn_view = false; settings.rider_view = false; _emit("view"))
	_toggle(view, "Map turns with the car", func(): return settings.turn_view and not settings.rider_view, func(): settings.turn_view = true; settings.rider_view = false; _emit("view"))
	_toggle(view, "City Rider (low, behind the car)", func(): return settings.rider_view, func(): settings.rider_view = true; _emit("view"))

	_page("Grown-ups")
	_section("Graphics")
	var gq := _row()
	var auto_name: String = ["Low", "Medium", "High"][settings.auto_level]
	_toggle(gq, "Auto (now %s)" % auto_name, func(): return settings.quality < 0, func(): settings.quality = -1; _emit("quality"))
	_toggle(gq, "Low (fastest)", func(): return settings.quality == 0, func(): settings.quality = 0; _emit("quality"))
	_toggle(gq, "Medium", func(): return settings.quality == 1, func(): settings.quality = 1; _emit("quality"))
	_toggle(gq, "High (most detail)", func(): return settings.quality == 2, func(): settings.quality = 2; _emit("quality"))

	_page("Sound")
	_section("Volume")
	_slider("Engine", settings.engine_volume, func(v): settings.engine_volume = v; changed.emit("volume"))
	_slider("Effects", settings.effects_volume, func(v): settings.effects_volume = v; changed.emit("volume"))
	_slider("Music", settings.music_volume, func(v): settings.music_volume = v; changed.emit("volume"))

	_page("Grown-ups")
	_section("Parental controls")
	var pc := _row()
	_toggle(pc, "Play time limit and PIN", func(): return false, func(): changed.emit("parental"))
	_section("For grown-ups")
	var par := _row()
	_toggle(par, "Unlock all cars", func(): return settings.unlock_all, func(): settings.unlock_all = not settings.unlock_all; _emit("unlock"))
	var credits := Label.new()
	credits.text = "3D models: Kenney (kenney.nl), Vuena toy cars and Kayque Rotondo rally cars, all CC0.  Sounds: \"Oculus Audio Pack 01\" by Oculus VR, LLC, CC BY 4.0; engine recordings by CryHam (Stunt Rally, made in engine-sim), CC BY 4.0; Kenney (CC0); and our own."
	credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credits.add_theme_font_size_override("font_size", 18)
	credits.add_theme_color_override("font_color", Color("667"))
	_box.add_child(credits)

var _toggles: Array = []
var _garage_buttons: Array = []
var _coins_label: Label

## Buy a garage item with stars, or fit / take off one you already have.
func _on_garage(item: Dictionary) -> void:
	var id: String = item.id
	if settings.garage_owned.has(id):
		var on: Array = settings.garage_on.duplicate()
		if on.has(id):
			on.erase(id)
		else:
			on.append(id)
		settings.garage_on = on
		_emit("garage")
		return
	if settings.coins() < int(item.cost):
		changed.emit("locked")
		return
	settings.stars_spent += int(item.cost)
	var owned: Array = settings.garage_owned.duplicate()
	owned.append(id)
	settings.garage_owned = owned
	var on2: Array = settings.garage_on.duplicate()
	on2.append(id)
	settings.garage_on = on2
	_emit("garage")
var _steppers: Array = []

## Turn a maths operation on or off (at least one always stays on).
func _flip_op(key: String) -> void:
	var on: bool = settings.get(key)
	var count := int(settings.maths_add) + int(settings.maths_sub) + int(settings.maths_mul)
	if on and count <= 1:
		changed.emit("locked")
		return
	settings.set(key, not on)
	_emit("maths_opts")

## A "-  value  +" row for a whole number.
func _stepper(label: String, getter: Callable, setter: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(380, 0)
	row.add_child(l)
	var minus := Button.new()
	minus.text = "-"
	minus.custom_minimum_size = Vector2(80, 70)
	row.add_child(minus)
	var val := Label.new()
	val.custom_minimum_size = Vector2(90, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.add_theme_font_size_override("font_size", 34)
	row.add_child(val)
	var plus := Button.new()
	plus.text = "+"
	plus.custom_minimum_size = Vector2(80, 70)
	row.add_child(plus)
	var step := func(dir: int):
		var v: int = getter.call()
		var by := 5 if (v >= 20 and dir > 0) or (v > 20 and dir < 0) else 1
		setter.call(v + dir * by)
		_emit("maths_opts")
	minus.pressed.connect(step.bind(-1))
	plus.pressed.connect(step.bind(1))
	_box.add_child(row)
	_steppers.append([val, getter])

func _toggle(parent: Control, text: String, is_on: Callable, on_press: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 70)
	b.pressed.connect(on_press)
	parent.add_child(b)
	_toggles.append([b, is_on])

func _slider(label: String, value: float, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(200, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.01
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 60)
	s.value_changed.connect(on_change)
	row.add_child(s)
	_box.add_child(row)

## Car pictures arrive a moment after the menu opens.
func refresh_thumbs(thumbs: Dictionary) -> void:
	_thumbs = thumbs
	for id in _car_buttons:
		if thumbs.has(id):
			(_car_buttons[id] as Button).icon = thumbs[id]

func _emit(what: String) -> void:
	refresh()
	changed.emit(what)

func _on_car(id: String) -> void:
	var c := GameData.car_by_id(id)
	if not settings.is_unlocked(c):
		changed.emit("locked")
		return
	settings.car_id = id
	settings.police_mode = false
	_emit("car")

func _on_colour(i: int) -> void:
	settings.colour = i
	_emit("colour")

func refresh() -> void:
	for c in GameData.CARS:
		var b: Button = _car_buttons[c.id]
		var unlocked := settings.is_unlocked(c)
		b.text = c.label if unlocked else "%s\n%d stars" % [c.label, c.stars]
		b.modulate = Color.WHITE if unlocked else Color(1, 1, 1, 0.55)
		var sel: bool = c.id == settings.car_id and not settings.police_mode
		b.add_theme_stylebox_override("normal", _box_style(Color("ffd60a") if sel else Color("e9f1ff")))
	for i in _colour_buttons.size():
		var b: Button = _colour_buttons[i]
		b.text = "✓" if i == settings.colour else ""
		b.add_theme_color_override("font_color", Color.BLACK if i in [2, 8] else Color.WHITE)
	for e in _engine_buttons:
		var b: Button = _engine_buttons[e]
		b.add_theme_stylebox_override("normal", _box_style(Color("ffd60a") if e == settings.engine_sound else Color("e9f1ff")))
	if _coins_label != null:
		_coins_label.text = "You have %d stars to spend" % settings.coins()
	for gb in _garage_buttons:
		var b: Button = gb[0]
		var it: Dictionary = gb[1]
		var owned: bool = settings.garage_owned.has(it.id)
		var on: bool = settings.garage_on.has(it.id) and owned
		if not owned:
			b.text = "%s\n%d stars" % [it.label, it.cost]
		else:
			b.text = "%s\n%s" % [it.label, "fitted" if on else "tap to fit"]
		b.add_theme_stylebox_override("normal", _box_style(Color("ffd60a") if on else (Color("e9f1ff") if owned else Color("f4e4ff"))))
		b.modulate = Color.WHITE if owned or settings.coins() >= int(it.cost) else Color(1, 1, 1, 0.55)
	for st in _steppers:
		(st[0] as Label).text = str(st[1].call())
	for t in _toggles:
		var b: Button = t[0]
		var on: bool = t[1].call()
		b.add_theme_stylebox_override("normal", _box_style(Color("ffd60a") if on else Color("e9f1ff")))
