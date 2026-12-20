class_name MapPicker
extends Control
## "Where shall we drive?" Big picture cards to choose the map at the start.

signal picked(map_id: String)

const CARDS := [
	["town", "Toy Town", "Drive anywhere!", Color("5cc46b")],
	["seaside", "Seaside", "Beaches, boats and the sea", Color("3f9fd6")],
	["dunes", "Sand Dunes", "Cactus and big sand hills", Color("d49a4a")],
	["safari", "Safari Run", "Race through the savanna", Color("e0b24a")],
	["jungle", "Jungle Run", "Splash through the jungle", Color("2f8a45")],
	["sea", "Open Sea", "Jet ski or speed boat!", Color("1f78c8")],
	["race", "Race Track", "Loops, jumps, boost!", Color("ff7a1a")],
]
const BOAT_CARDS := [
	["jetski", "Jet ski", "Small, quick and splashy", Color("3a86ff")],
	["boat", "Speed boat", "Big, fast and fun", Color("2a9d8f")],
]

## Set when the Open Sea was picked: which boat to ride.
var boat := ""

var current := "town"

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()

func _process(_d: float) -> void:
	size = get_viewport_rect().size
	position = Vector2.ZERO

func _build(choose_boat := false) -> void:
	for c in get_children():
		c.queue_free()
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.18, 0.3, 0.78)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 22)
	add_child(box)
	var title := Label.new()
	title.text = "Jet ski or speed boat?" if choose_boat else "Where shall we drive?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.2))
	title.add_theme_constant_override("outline_size", 10)
	box.add_child(title)
	var rows := []
	for k in 2:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 24)
		box.add_child(row)
		rows.append(row)
	var cards: Array = BOAT_CARDS if choose_boat else CARDS
	for ci in cards.size():
		var c: Array = cards[ci]
		var per_row := ceili(cards.size() / 2.0)
		var row: HBoxContainer = rows[0 if ci < per_row else 1]
		var b := Button.new()
		b.custom_minimum_size = Vector2(290 if per_row <= 3 else 268, 285)
		b.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = c[3]
		sb.set_corner_radius_all(28)
		sb.border_color = Color.WHITE if c[0] == current else Color(1, 1, 1, 0.35)
		sb.set_border_width_all(8 if c[0] == current else 4)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("focus", sb)
		var pressed := sb.duplicate() as StyleBoxFlat
		pressed.bg_color = (c[3] as Color).lightened(0.2)
		b.add_theme_stylebox_override("pressed", pressed)
		var inner := VBoxContainer.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.offset_left = 16; inner.offset_right = -16; inner.offset_top = 16; inner.offset_bottom = -16
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", 10)
		b.add_child(inner)
		var pic := TextureRect.new()
		var path := "res://assets/previews/%s.png" % c[0]
		if choose_boat:
			b.custom_minimum_size = Vector2(380, 330)
		if ResourceLoader.exists(path):
			pic.texture = load(path)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.custom_minimum_size = Vector2(258 if cards.size() <= 6 else 236, 165)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(pic)
		for t in [[c[1], 34], [c[2], 19]]:
			var l := Label.new()
			l.text = t[0]
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.add_theme_font_size_override("font_size", t[1])
			l.add_theme_color_override("font_color", Color.WHITE)
			l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
			l.add_theme_constant_override("outline_size", 6)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			inner.add_child(l)
		var id: String = c[0]
		if choose_boat:
			b.pressed.connect(func(): boat = id; picked.emit("sea"))
		elif id == "sea":
			b.pressed.connect(func(): _build.call_deferred(true))
		else:
			b.pressed.connect(func(): picked.emit(id))
		row.add_child(b)
