class_name MapPicker
extends Control
## "Where shall we drive?" Big picture cards to choose the map at the start.

signal picked(map_id: String)

const CARDS := [
	["town", "Toy Town", "Drive anywhere!", Color("5cc46b")],
	["seaside", "Seaside", "Beaches, boats and the sea", Color("3f9fd6")],
	["dunes", "Sand Dunes", "Cactus and big sand hills", Color("d49a4a")],
	["ghost", "Ghost Town", "Bat-mobile and ghosts!", Color("6b3fa0")],
	["safari", "Safari Run", "Race through the savanna", Color("e0b24a")],
	["jungle", "Jungle Run", "Splash through the jungle", Color("2f8a45")],
	["sea", "Open Sea", "Jet ski or speed boat!", Color("1f78c8")],
	["race", "Race Track", "Animal karts, 4 tracks!", Color("ff7a1a")],
	["wetland", "Wetland", "Ride a horse and jump!", Color("8a9a5a")],
]
const BOAT_CARDS := [
	["jetski", "Jet ski", "Small, quick and splashy", Color("3a86ff")],
	["boat", "Speed boat", "Big, fast and fun", Color("2a9d8f")],
]

const HORSE_CARDS := [
	["chestnut", "Chestnut", "Warm and brave", Color("9a6038")],
	["grey", "Dapple grey", "Gentle and quick", Color("7e8c90")],
	["palomino", "Palomino", "Golden and bouncy", Color("c79a4d")],
]

const TRACK_CARDS := [
	["park", "Toy Park", "Figure 8, bridge, under the sea", Color("ff7a1a")],
	["city", "Sky City", "Race high between skyscrapers", Color("5c677d")],
	["moon", "Moon", "Giant floaty jumps", Color("8d8f99")],
	["space", "Space", "Loops among the planets", Color("5b2a86")],
]

## Set when the Open Sea was picked: which boat to ride.
var boat := ""
## Set when the Wetland was picked: which horse to ride.
var horse := ""
## Set when the Race Track was picked: which track and which animal drives.
var race_track := ""
var kart := ""
## Open straight at "track" (the results card's "Other track").
var start_mode := ""

var current := "town"
var current_track := "park"
var current_kart := "dog"

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build(start_mode)

func _process(_d: float) -> void:
	size = get_viewport_rect().size
	position = Vector2.ZERO

func _build(mode := "") -> void:
	var choose_boat := mode == "boat"
	var choose_horse := mode == "horse"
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
	title.text = {"boat": "Jet ski or speed boat?", "horse": "Which horse?", "track": "Which race track?", "driver": "Who's driving?"}.get(mode, "Where shall we drive?")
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
	var cards: Array = CARDS
	var cur := {"track": current_track, "driver": current_kart}.get(mode, current) as String
	if choose_boat:
		cards = BOAT_CARDS
	elif choose_horse:
		cards = HORSE_CARDS
	elif mode == "track":
		cards = TRACK_CARDS
	elif mode == "driver":
		cards = []
		for a in KartModel.ANIMALS:
			cards.append([a[0], a[1], "", KartModel.KART_COLOURS[KartModel.animal_index(a[0])]])
	for ci in cards.size():
		var c: Array = cards[ci]
		var per_row := ceili(cards.size() / 2.0)
		var row: HBoxContainer = rows[0 if ci < per_row else 1]
		var b := Button.new()
		b.custom_minimum_size = Vector2(290 if per_row <= 3 else (268 if per_row <= 4 else 226), 285)
		if mode == "driver":
			b.custom_minimum_size = Vector2(176, 210)
		elif mode == "track":
			b.custom_minimum_size = Vector2(340, 300)
		b.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = c[3]
		sb.set_corner_radius_all(28)
		sb.border_color = Color.WHITE if c[0] == cur else Color(1, 1, 1, 0.35)
		sb.set_border_width_all(8 if c[0] == cur else 4)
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
		if choose_horse:
			path = "res://assets/previews/horse_%s.png" % c[0]
		if mode == "track":
			path = "res://assets/previews/race_%s.png" % c[0]
		elif mode == "driver":
			path = "res://assets/previews/kart_%s.png" % c[0]
		if choose_boat or choose_horse:
			b.custom_minimum_size = Vector2(380, 330)
		if ResourceLoader.exists(path):
			pic.texture = load(path)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.custom_minimum_size = Vector2(258 if cards.size() <= 6 else (236 if cards.size() <= 8 else 198), 165)
		if mode == "driver":
			pic.custom_minimum_size = Vector2(144, 130)
		elif mode == "track":
			pic.custom_minimum_size = Vector2(308, 175)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(pic)
		for t in [[c[1], 30 if mode == "driver" else (34 if cards.size() <= 8 else 30)], [c[2], 19 if cards.size() <= 8 else 15]]:
			if t[0] == "":
				continue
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
		if choose_horse:
			b.pressed.connect(func(): horse = id; picked.emit("wetland"))
		elif choose_boat:
			b.pressed.connect(func(): boat = id; picked.emit("sea"))
		elif mode == "track":
			b.pressed.connect(func(): race_track = id; _build.call_deferred("driver"))
		elif mode == "driver":
			b.pressed.connect(func(): kart = id; picked.emit("race"))
		elif id == "sea":
			b.pressed.connect(func(): _build.call_deferred("boat"))
		elif id == "wetland":
			b.pressed.connect(func(): _build.call_deferred("horse"))
		elif id == "race":
			b.pressed.connect(func(): _build.call_deferred("track"))
		else:
			b.pressed.connect(func(): picked.emit(id))
		row.add_child(b)
