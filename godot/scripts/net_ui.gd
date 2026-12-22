class_name NetUI
extends Control
## "Play together" screen: host a game, join one found on the Wi-Fi, or type a code.

signal closed

var net: Node
var map_title := ""
var mode := ""            # menu / code / (the rest follow net.role)
var note := ""
var _entry := ""
var _box: VBoxContainer
var _built_for := ""

func setup(n: Node, title: String) -> void:
	net = n
	map_title = title
	net.start_finding()
	net.changed.connect(_rebuild)
	net.ended.connect(_on_ended)
	mode = "menu"
	_rebuild()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP

func _exit_tree() -> void:
	if net != null:
		net.stop_finding()

func _process(_d: float) -> void:
	size = get_viewport_rect().size
	position = Vector2.ZERO

func _on_ended(why: String) -> void:
	match why:
		"no_game": note = "Couldn't find that game. Check the code, and that both tablets are on the same Wi-Fi."
		"host_left": note = "The host stopped playing together."
	mode = "menu"
	_rebuild()

func _style(c: Color, r := 26) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.content_margin_left = 22; s.content_margin_right = 22
	s.content_margin_top = 12; s.content_margin_bottom = 12
	return s

func _button(text: String, col: Color, cb: Callable, w := 0.0, fs := 30) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fs)
	var dark := col.get_luminance() < 0.55
	for k in ["font_color", "font_pressed_color", "font_hover_color"]:
		b.add_theme_color_override(k, Color.WHITE if dark else Color(0.12, 0.13, 0.2))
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

func _row() -> HBoxContainer:
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 16)
	_box.add_child(r)
	return r

func _rebuild() -> void:
	for c in get_children():
		c.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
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
	_box.custom_minimum_size = Vector2(820, 0)
	panel.add_child(_box)
	_box.add_child(_label("Play together", 46, Color("3a5ba0")))
	match net.role:
		"host": _build_host()
		"client": _build_client()
		"joining": _build_joining()
		_:
			if mode == "code":
				_build_code()
			else:
				_build_menu()
	if note != "":
		_box.add_child(_label(note, 24, Color(0.85, 0.25, 0.2)))

func _build_menu() -> void:
	_box.add_child(_label("Drive in the same world with friends on the same Wi-Fi. Everyone needs Little Drivers on their tablet.", 24))
	var r := _row()
	r.add_child(_button("Host a game", Color("3cb043"), _on_host, 300))
	r.add_child(_button("Join with a code", Color("8fd3ff"), func(): mode = "code"; _entry = ""; note = ""; _rebuild(), 300))
	_box.add_child(_label("Games nearby", 30, Color("3a5ba0")))
	if net.found.is_empty():
		_box.add_child(_label("Looking for games on this Wi-Fi...", 24, Color(0.45, 0.47, 0.55)))
	for ip in net.found:
		var g: Dictionary = net.found[ip]
		var text := "Join %s  (code %s, %d playing)" % [g.map, g.code, g.players]
		var addr: String = ip
		_box.add_child(_button(text, Color("ffd23f"), func(): note = ""; net.join(addr), 0.0, 28))
	_row().add_child(_button("Close", Color("dfe7f5"), func(): closed.emit(), 200))

func _on_host() -> void:
	note = ""
	if net.local_ip() == "":
		note = "This tablet isn't on Wi-Fi. Connect to Wi-Fi first."
		_rebuild()
		return
	if not net.host(map_title):
		note = "Couldn't start the game. Try again."
		_rebuild()

func _build_host() -> void:
	_box.add_child(_label("You're hosting!", 36, Color(0.2, 0.6, 0.25)))
	_box.add_child(_label("Your code:  %s" % net.code, 54, Color(1, 0.5, 0.1)))
	_box.add_child(_label("Friends can tap Play together and pick this game, or type the code.", 24))
	_box.add_child(_label("Friends here: %d" % net.friends.size(), 30))
	var r := _row()
	r.add_child(_button("Stop playing together", Color("e5484d"), func(): net.leave(), 0.0))
	r.add_child(_button("Back to the game", Color("3cb043"), func(): closed.emit(), 0.0))

func _build_client() -> void:
	_box.add_child(_label("You're playing together!", 36, Color(0.2, 0.6, 0.25)))
	_box.add_child(_label("Game %s, %d playing" % [net.code, net.players()], 30))
	var r := _row()
	r.add_child(_button("Leave", Color("e5484d"), func(): net.leave(), 200))
	r.add_child(_button("Back to the game", Color("3cb043"), func(): closed.emit(), 0.0))

func _build_joining() -> void:
	_box.add_child(_label("Joining game %s..." % net.code, 34))
	_row().add_child(_button("Cancel", Color("dfe7f5"), func(): net.leave(false), 200))

func _build_code() -> void:
	_box.add_child(_label("Type the code from the host's tablet", 30))
	var shown := _label(_entry if _entry != "" else "_ _ - _ _", 56, Color(0.2, 0.35, 0.7))
	_box.add_child(shown)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	var wrap := CenterContainer.new()
	wrap.add_child(grid)
	_box.add_child(wrap)
	for k in ["1", "2", "3", "-", "4", "5", "6", "del", "7", "8", "9", "0"]:
		var text: String = {"del": "Delete"}.get(k, k)
		var key: String = k
		var b := _button(text, Color("dfe7f5") if k.is_valid_int() or k == "-" else Color("f2d7b6"), func():
			if key == "del":
				_entry = _entry.left(maxi(0, _entry.length() - 1))
			elif _entry.length() < 7:
				_entry += key
			_rebuild(), 150, 36)
		b.custom_minimum_size.y = 72
		grid.add_child(b)
	var r := _row()
	r.add_child(_button("Back", Color("dfe7f5"), func(): mode = "menu"; _rebuild(), 200))
	r.add_child(_button("Join", Color("3cb043"), func():
		note = ""
		if not net.join_code(_entry):
			note = "That code doesn't look right, or this tablet isn't on Wi-Fi."
			_rebuild(), 200))
