class_name RaceResults
extends Control
## The card after the last lap: everyone's place, your stars, and what next.

signal chosen(what: String)   # again / track / map

const PLACE_COLS := [Color("ffd166"), Color("d9dde3"), Color("e0a36b"), Color("9fd3ff")]

var _rows: Array = []
var _prize := 0
var _title := ""
var _t := 0.0
var _cards: Array = []

func setup(rows: Array, prize: int, track_title: String) -> void:
	_rows = rows
	_prize = prize
	_title = track_title

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.12, 0.25, 0.6)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var you := 1
	for r in _rows:
		if r[3]:
			you = r[2]
	box.add_child(_label("%s! You came %s" % [_title, Hud.PLACES[clampi(you - 1, 0, 3)]], 44, Color.WHITE))
	box.add_child(_label("+%d stars" % _prize, 30, Color("ffd166")))
	for r in _rows:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 16)
		var panel := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		var place: int = r[2]
		sb.bg_color = PLACE_COLS[clampi(place - 1, 0, 3)]
		if not r[3]:
			sb.bg_color = sb.bg_color.darkened(0.25)
		sb.set_corner_radius_all(18)
		sb.border_color = Color.WHITE
		sb.set_border_width_all(6 if r[3] else 0)
		sb.content_margin_left = 18; sb.content_margin_right = 18
		sb.content_margin_top = 4; sb.content_margin_bottom = 4
		panel.add_theme_stylebox_override("panel", sb)
		panel.custom_minimum_size = Vector2(560, 64)
		var inner := HBoxContainer.new()
		inner.add_theme_constant_override("separation", 18)
		panel.add_child(inner)
		inner.add_child(_label(Hud.PLACES[clampi(place - 1, 0, 3)], 34, Color(0.15, 0.15, 0.25), false))
		var pic := TextureRect.new()
		var path := "res://assets/previews/kart_%s.png" % r[1]
		if ResourceLoader.exists(path):
			pic.texture = load(path)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(70, 56)
		inner.add_child(pic)
		var name_text: String = ("You (%s)" % KartModel.animal(r[1])[1]) if r[3] else "%s the %s" % [r[0], KartModel.animal(r[1])[1]]
		inner.add_child(_label(name_text, 30, Color(0.15, 0.15, 0.25), false))
		row.add_child(panel)
		box.add_child(row)
		_cards.append(panel)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 22)
	box.add_child(buttons)
	for b in [["Race again", Color("06d6a0"), "again"], ["Other track", Color("ff7a1a"), "track"], ["Choose map", Color("3a86ff"), "map"]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(250, 92)
		btn.add_theme_font_size_override("font_size", 32)
		var st := StyleBoxFlat.new()
		st.bg_color = b[1]
		st.set_corner_radius_all(24)
		st.border_color = Color.WHITE
		st.set_border_width_all(4)
		btn.add_theme_stylebox_override("normal", st)
		btn.add_theme_stylebox_override("hover", st)
		var pr := st.duplicate() as StyleBoxFlat
		pr.bg_color = (b[1] as Color).lightened(0.2)
		btn.add_theme_stylebox_override("pressed", pr)
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
		btn.add_theme_constant_override("outline_size", 6)
		var what: String = b[2]
		btn.pressed.connect(func(): chosen.emit(what))
		buttons.add_child(btn)

func _label(text: String, size: int, col: Color, outline := true) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if outline:
		l.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.2))
		l.add_theme_constant_override("outline_size", 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _process(dt: float) -> void:
	size = get_viewport_rect().size
	_t += dt
	# the cards pop in one after another
	for i in _cards.size():
		var k := clampf((_t - i * 0.15) * 4.0, 0.0, 1.0)
		(_cards[i] as Control).modulate.a = k
