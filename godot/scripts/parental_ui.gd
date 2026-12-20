class_name ParentalUI
extends Control
## Screens for the parental play-time limit: the PIN pad, the grown-ups panel
## (minutes per 12 hours, fresh time, change PIN) and the "time for a break"
## screen that stops play when the time is used up.

signal closed
signal exit_game

var parental: Parental
var mode := "panel"        # lock / pin / pin_new / pin_again / panel
var from_lock := false
var _entry := ""
var _first := ""
var _note := ""
var _box: VBoxContainer
var _dots: Label
var _note_label: Label
var _status: Label

func setup(p: Parental, start_mode: String) -> void:
	parental = p
	from_lock = start_mode == "lock"
	if start_mode == "panel":
		start_mode = "pin" if p.has_pin() else "pin_new"
	_show(start_mode)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP

func _process(_d: float) -> void:
	size = get_viewport_rect().size
	position = Vector2.ZERO
	if mode == "lock" and not parental.locked():
		closed.emit()   # the 12 hours are over: play again
	if mode == "panel" and _status != null:
		_status.text = _status_text()

func _style(c: Color, r := 26) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.content_margin_left = 22; s.content_margin_right = 22
	s.content_margin_top = 12; s.content_margin_bottom = 12
	return s

func _button(text: String, col: Color, cb: Callable, w := 0.0, fs := 34) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fs)
	var dark := col.get_luminance() < 0.55
	b.add_theme_color_override("font_color", Color.WHITE if dark else Color(0.12, 0.13, 0.2))
	b.add_theme_color_override("font_pressed_color", Color.WHITE if dark else Color(0.12, 0.13, 0.2))
	b.add_theme_color_override("font_hover_color", Color.WHITE if dark else Color(0.12, 0.13, 0.2))
	b.add_theme_stylebox_override("normal", _style(col))
	b.add_theme_stylebox_override("hover", _style(col))
	b.add_theme_stylebox_override("pressed", _style(col.darkened(0.15)))
	if w > 0.0:
		b.custom_minimum_size = Vector2(w, 0)
	b.pressed.connect(cb)
	return b

func _label(text: String, fs: int, col := Color(0.15, 0.17, 0.25)) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l

func _show(m: String) -> void:
	mode = m
	_entry = ""
	for c in get_children():
		c.queue_free()
	_status = null
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.2, 0.35, 0.96) if m == "lock" or from_lock else Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.97, 0.97, 0.99, 0.98), 34))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 14)
	_box.custom_minimum_size = Vector2(620, 0)
	panel.add_child(_box)
	match m:
		"lock": _build_lock()
		"panel": _build_panel()
		_: _build_pad()

# ------------------------------------------------------------------ time's up

func _build_lock() -> void:
	_box.add_child(_label("Time for a break!", 60, Color(1, 0.5, 0.1)))
	_box.add_child(_label("You've had lots of fun driving today.", 30))
	_box.add_child(_label("You can play again at %s." % Parental.clock(parental.unlock_time()), 30))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	row.add_child(_button("Grown-ups", Color("8fd3ff"), func(): _show("pin"), 260))
	row.add_child(_button("Exit game", Color("e5484d"), func(): exit_game.emit(), 260))
	_box.add_child(row)

# ------------------------------------------------------------------ PIN pad

func _build_pad() -> void:
	var title: String = {"pin": "Grown-ups: type your PIN", "pin_new": "Choose a 4-number PIN for grown-ups", "pin_again": "Type the same PIN again"}[mode]
	_box.add_child(_label(title, 34))
	_dots = _label("", 56, Color(0.2, 0.35, 0.7))
	_box.add_child(_dots)
	_note_label = _label(_note, 24, Color(0.85, 0.2, 0.2))
	_box.add_child(_note_label)
	_note = ""
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	var wrap := CenterContainer.new()
	wrap.add_child(grid)
	_box.add_child(wrap)
	for k in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "back", "0", "del"]:
		var text: String = {"back": "Cancel", "del": "Delete"}.get(k, k)
		var col := Color("dfe7f5") if k.is_valid_int() else Color("f2d7b6")
		var b := _button(text, col, _on_key.bind(k), 170, 40 if k.is_valid_int() else 28)
		b.custom_minimum_size.y = 78
		grid.add_child(b)
	_update_dots()

func _update_dots() -> void:
	var s := ""
	for i in 4:
		s += ("● " if i < _entry.length() else "○ ")
	_dots.text = s.strip_edges()

func _on_key(k: String) -> void:
	if k == "back":
		if from_lock:
			_show("lock")
		else:
			closed.emit()
		return
	if k == "del":
		_entry = _entry.left(maxi(0, _entry.length() - 1))
		_update_dots()
		return
	if _entry.length() >= 4:
		return
	_entry += k
	_update_dots()
	if _entry.length() < 4:
		return
	match mode:
		"pin":
			if parental.check_pin(_entry):
				_show("panel")
			else:
				_note = "That's not the PIN. Try again."
				_show("pin")
		"pin_new":
			_first = _entry
			_show("pin_again")
		"pin_again":
			if _entry == _first:
				parental.set_pin(_entry)
				_show("panel")
			else:
				_note = "The two PINs were different. Let's start again."
				_show("pin_new")

# ------------------------------------------------------------------ grown-ups panel

func _status_text() -> String:
	if parental.limit_min <= 0:
		return "No limit: the game can be played as long as you like."
	var left := parental.seconds_left()
	var played := int(parental.used / 60.0)
	var back := Parental.clock(parental.unlock_time())
	if left <= 0.0:
		return "Time is used up. It comes back by itself at %s." % back
	return "Played %d of %d minutes. %d minutes left. A new 12 hours starts at %s." % [played, parental.limit_min, ceili(left / 60.0), back]

func _build_panel() -> void:
	_box.custom_minimum_size = Vector2(900, 0)
	_box.add_child(_label("Parental controls", 46, Color("3a5ba0")))
	_box.add_child(_label("How long can the game be played in every 12 hours?", 28))
	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 12)
	_box.add_child(flow)
	for m in Parental.CHOICES:
		var text: String = "No limit" if m == 0 else ("%d min" % m if m < 60 else ("%d hour%s" % [m / 60, "s" if m >= 120 else ""] if m % 60 == 0 else "%d h %d min" % [m / 60, m % 60]))
		var on: bool = parental.limit_min == m
		var mm: int = m
		flow.add_child(_button(text, Color("ffd23f") if on else Color("e8eef8"), func():
			parental.set_limit(mm)
			_show("panel"), 0.0, 28))
	_status = _label(_status_text(), 24, Color(0.25, 0.3, 0.4))
	_box.add_child(_status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	if parental.limit_min > 0:
		row.add_child(_button("Give fresh play time now", Color("8ac926"), func():
			parental.fresh_time()
			_show("panel"), 0.0, 28))
	row.add_child(_button("Change PIN", Color("dfe7f5"), func(): _show("pin_new"), 0.0, 28))
	row.add_child(_button("Done", Color("3cb043"), func(): closed.emit(), 180, 30))
	_box.add_child(row)
	_box.add_child(_label("The time counts while the game is open. Forgot the PIN? In Android Settings > Apps > Little Drivers > Storage, tap \"Clear cache\": this removes the PIN and the limit, and keeps the stars.", 19, Color(0.45, 0.47, 0.55)))
