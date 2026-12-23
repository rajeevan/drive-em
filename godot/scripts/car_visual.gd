class_name CarVisual
extends Node3D
## The car you see: a Kenney model with spinning, steering wheels, brake and
## reversing lamps, a repaintable body, cartoon squash after bumps, tyre smoke
## when drifting, and flashing lights on the police car.

const SCALE := 1.6

var pivot: Node3D            # hop, squash and lean happen here
var model: Node3D
var front_wheels: Array = []
var back_wheels: Array = []
var paint_mats: Array = []
var width := 2.0
## Boats and jet skis float: they bob, lift their nose when fast and leave a wake.
var is_boat := false
## The Wetland horse: legs gallop, body bounces, hooves tap (see HorseModel).
var is_horse := false
var horse: Dictionary = {}
var _gait := 0.0
var _stride_prev: Array = [0, 0, 0, 0]
var _horse_air := 0.0
var _breath := 0.0
signal hoof(strength: float)
var wake: Array = []      # CPUParticles3D: foam behind, spray at the sides
## Plain body materials of the newer models, recoloured directly.
var paint_std: Array = []
var brake_lamps: Array = []
var reverse_lamps: Array = []
var smoke: Array = []
var flames: Array = []   # boost fire out the back
var light_bar_l: MeshInstance3D
var light_bar_r: MeshInstance3D
var siren_light: OmniLight3D
var lights_on := false
var length := 4.0
var _bb := AABB()
var headlights: Array = []      # SpotLight3D, on at night
var head_lamps: Array = []      # glowing lamp boxes at the front
var neon: Sprite3D
var parcel: Node3D              # the delivery box on the roof
var _night := 0.0
var _t := 0.0
var _flash := 0.0
var _flash_col := Color.WHITE
var _lean := 0.0
var _pitch := 0.0
var _last_speed := 0.0
var kart_steer: Node3D     # go-kart: the steering wheel (turns with the dial)
var kart_driver: Node3D    # go-kart: the animal, pulled sideways in turns
var kart_flag: Node3D
var kart_head: Node3D
var kart_wiggle: Array = []   # [node, rest rotation, kind]: tails wag, ears flap, scarves flutter
var _prev_fwd := Vector3.ZERO
var _side_g := 0.0
var _driver_roll := 0.0
var _driver_roll_v := 0.0

var _lamp_on_red := StandardMaterial3D.new()
var _lamp_off_red := StandardMaterial3D.new()
var _lamp_on_white := StandardMaterial3D.new()
var _lamp_off_white := StandardMaterial3D.new()

func _init() -> void:
	_lamp_on_red.albedo_color = Color(1.0, 0.15, 0.1)
	_lamp_on_red.emission_enabled = true
	_lamp_on_red.emission = Color(1.0, 0.1, 0.05)
	_lamp_on_red.emission_energy_multiplier = 3.0
	_lamp_off_red.albedo_color = Color(0.55, 0.08, 0.08)
	_lamp_on_white.albedo_color = Color(1, 1, 1)
	_lamp_on_white.emission_enabled = true
	_lamp_on_white.emission = Color(1, 1, 0.9)
	_lamp_on_white.emission_energy_multiplier = 3.0
	_lamp_off_white.albedo_color = Color(0.8, 0.8, 0.85)

## Builds the model for a catalogue entry. police = police car with light bar.
func build(car: Dictionary, colour_index: int, police := false) -> void:
	for c in get_children():
		c.queue_free()
	front_wheels.clear(); back_wheels.clear(); paint_mats.clear()
	brake_lamps.clear(); reverse_lamps.clear(); smoke.clear(); flames.clear()
	light_bar_l = null; light_bar_r = null; siren_light = null
	pivot = Node3D.new()
	add_child(pivot)
	var model_path: String = GameData.POLICE_MODEL if police else str(car.get("model", ""))
	kart_steer = null; kart_driver = null; kart_flag = null; kart_head = null
	is_horse = false; horse = {}
	if car.has("kart"):
		model = KartModel.make(str(car.kart), car.get("kart_colour", Color.RED), int(car.get("number", 1)))
		kart_steer = model.get_meta("steering")
		kart_driver = model.get_meta("driver")
		kart_flag = model.find_child("flag", true, false)
		kart_head = model.get_meta("head")
		kart_wiggle.clear()
		for nm in ["tail", "ear_l", "ear_r", "scarf_end"]:
			var n := model.find_child(nm, true, false) as Node3D
			if n != null:
				kart_wiggle.append([n, n.rotation, nm])
	elif car.has("horse"):
		model = HorseModel.make(str(car.horse))
		is_horse = true
		horse = {"legs": model.get_meta("legs"), "body": model.get_meta("body"), "rider": model.get_meta("rider"),
			"head": model.get_meta("head"), "tail": model.get_meta("tail"), "ears": model.get_meta("ears"), "neck": model.get_meta("neck")}
		_gait = 0.0
		_stride_prev = [0, 0, 0, 0]
	else:
		model = load(GameData.model_path(model_path)).instantiate()
	model.scale = Vector3.ONE if (car.has("kart") or car.has("horse")) else Vector3.ONE * SCALE
	pivot.add_child(model)
	# newer models come in metres: hide their fake shadow plane and size them to fit
	var want_len: float = GameData.POLICE_LEN if police else float(car.get("len", 0.0))
	if police == false and car.get("model", "") == GameData.ROBBER_MODEL:
		want_len = GameData.ROBBER_LEN
	if want_len > 0.0:
		for n in model.find_children("*", "Node3D", true, false):
			if String(n.name).to_lower().contains("shadow"):
				n.get_parent().remove_child(n)
				n.free()
		model.scale = Vector3.ONE
		var bb0 := _model_aabb(true)
		model.scale = Vector3.ONE * (want_len / maxf(bb0.size.z, 0.1))
		var bb1 := _model_aabb(true)
		model.position = Vector3(-bb1.get_center().x, -bb1.position.y, -bb1.get_center().z)
	is_boat = car.get("boat", false)
	if is_boat:
		_dress_boat(car)
	if car.get("extra", "") == "icecream" and not police:
		var ic: Node3D = load(GameData.K + "food/ice-cream.glb").instantiate()
		ic.scale = Vector3.ONE * 2.2
		ic.position = Vector3(0, 1.3, -0.3)
		model.add_child(ic)
	for mi in model.find_children("wheel-*", "Node3D", true, false):
		if not (mi.name.ends_with("-left") or mi.name.ends_with("-right")):
			continue   # e.g. the jeep's spare wheel
		if mi.name.contains("front"):
			front_wheels.append(mi)
		else:
			back_wheels.append(mi)
	# race cars: wheelFrontLeft / wheelBackRight
	for n in model.find_children("wheel*", "Node3D", true, false):
		var nm := String(n.name)
		if nm.begins_with("wheelFront"):
			front_wheels.append(n)
		elif nm.begins_with("wheelBack"):
			back_wheels.append(n)
	# the newer cars name their wheels Wheel_FL / wheel_RR and so on
	for n in model.find_children("*", "Node3D", true, false):
		var nm := String(n.name)
		var low := nm.to_lower()
		if not low.begins_with("wheel_") or low.length() < 8:
			continue
		var tag := low.substr(6, 2)
		if tag in ["fl", "fr"]:
			front_wheels.append(n)
		elif tag in ["rl", "rr", "bl", "br"]:
			back_wheels.append(n)
	# materials: swap in the repaintable shader
	var cell: Array = car.get("paint_cell", [])
	var can_paint: bool = car.get("paint", false) and not police and cell.size() == 2
	var shader: Shader = load("res://shaders/car_paint.gdshader")
	paint_std.clear()
	var paint_mat: String = car.get("paint_mat", "")
	if paint_mat != "" and car.get("paint", false) and not police:
		for m in model.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var src := mi.get_active_material(s) as StandardMaterial3D
				if src != null and src.resource_name == paint_mat:
					var pm := src.duplicate() as StandardMaterial3D
					pm.albedo_texture = null
					mi.set_surface_override_material(s, pm)
					paint_std.append(pm)
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as StandardMaterial3D
			if src == null or src.albedo_texture == null:
				continue
			var sm := ShaderMaterial.new()
			sm.shader = shader
			sm.set_shader_parameter("tex", src.albedo_texture)
			if can_paint:
				sm.set_shader_parameter("cell", Vector4(cell[0] / 16.0, cell[1] / 4.0, (cell[0] + 1) / 16.0, (cell[1] + 1) / 4.0))
				sm.set_shader_parameter("ref_lum", 0.49)
			mi.set_surface_override_material(s, sm)
			paint_mats.append(sm)
	set_paint(colour_index if can_paint else -1)
	var bb := _model_aabb()
	_bb = bb
	if car.get("extra", "") == "bat" and not police:
		_dress_bat(bb)
	headlights.clear(); head_lamps.clear(); neon = null; parcel = null
	if not is_boat and not is_horse:
		_add_headlights(bb)
	length = bb.size.z
	width = bb.size.x
	if want_len <= 0.0 and kart_steer == null and not is_horse:
		_add_lamps(bb)   # newer models have their own lamps
	if is_boat:
		_add_wake(bb)
	elif not is_horse:
		_add_smoke(bb)
		_add_flames(bb)
	if police:
		# the toy police car has a painted bar: our glowing one sits over it
		_add_light_bar(bb, want_len > 0.0)

func _model_aabb(visible_only := false) -> AABB:
	var bb := AABB()
	var first := true
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if visible_only and (not mi.visible or String(mi.name).to_lower().contains("shadow")):
			continue
		var t := Transform3D.IDENTITY
		var p: Node = mi
		while p != pivot:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		var b := t * mi.get_aabb()
		if first:
			bb = b
			first = false
		else:
			bb = bb.merge(b)
	return bb

func _lamp(pos: Vector3, mat: Material, size: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	return mi

## Headlights: two glowing lamps and one soft spotlight (one light is cheap enough
## for tablets). Only lit at night.
func _add_headlights(bb: AABB) -> void:
	var z := bb.end.z + 0.02
	var y := bb.position.y + bb.size.y * 0.38
	var w := bb.size.x * 0.5 - 0.35
	for sx in [-1.0, 1.0]:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1, 1, 0.9)
		m.emission_enabled = true
		m.emission = Color(1, 0.95, 0.75)
		m.emission_energy_multiplier = 0.0
		head_lamps.append(_lamp(Vector3(sx * w, y, z), m, Vector3(0.36, 0.18, 0.06)))
	var sl := SpotLight3D.new()
	sl.position = Vector3(0, y + 0.3, z)
	sl.rotation.x = deg_to_rad(-12.0)
	# spotlights shine along -Z: turn it round to face forward (+Z)
	sl.rotation.y = PI
	sl.spot_range = 26.0
	sl.spot_angle = 34.0
	sl.light_color = Color(1, 0.95, 0.8)
	sl.light_energy = 0.0
	sl.shadow_enabled = false
	sl.visible = false
	pivot.add_child(sl)
	headlights.append(sl)

## 0 = day, 1 = night: headlights fade in.
func set_night(k: float) -> void:
	_night = k
	for l in head_lamps:
		(l.material_override as StandardMaterial3D).emission_energy_multiplier = 3.0 * k
	for sl in headlights:
		sl.visible = k > 0.05
		sl.light_energy = 2.2 * k

## Garage extras: stickers, spoiler, gold wheels, neon glow.
func add_garage(ids: Array) -> void:
	var bb := _bb
	var top := bb.end.y
	var cz := bb.get_center().z
	if ids.has("spoiler"):
		var wing := StandardMaterial3D.new()
		wing.albedo_color = Color(0.15, 0.15, 0.18)
		wing.roughness = 0.8
		var zr := bb.position.z + 0.35
		var yr := bb.position.y + bb.size.y * 0.62
		_lamp(Vector3(0, yr + 0.42, zr), wing, Vector3(bb.size.x * 0.85, 0.07, 0.5))
		for sx in [-1.0, 1.0]:
			_lamp(Vector3(sx * bb.size.x * 0.28, yr + 0.2, zr + 0.05), wing, Vector3(0.08, 0.4, 0.2))
	if ids.has("roof_star"):
		var st := Sprite3D.new()
		st.texture = FlatArt.star()
		st.pixel_size = minf(bb.size.x * 0.55, 1.1) / 128.0
		st.rotation.x = -PI * 0.5
		st.position = Vector3(0, top + 0.03, cz - bb.size.z * 0.06)
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(st)
	for sx in [-1.0, 1.0]:
		var x: float = sx * (bb.size.x * 0.5 + 0.02)
		if ids.has("flames"):
			var fl := Sprite3D.new()
			fl.texture = FlatArt.flame()
			fl.pixel_size = bb.size.z * 0.5 / 256.0
			fl.position = Vector3(x, bb.position.y + bb.size.y * 0.36, cz - bb.size.z * 0.12)
			# face outwards; flames trail towards the back (-Z)
			fl.rotation.y = PI * 0.5 * sx
			fl.flip_h = sx < 0
			fl.double_sided = false
			fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(fl)
		if ids.has("number"):
			var disc := Sprite3D.new()
			disc.texture = FlatArt.bubble()
			disc.pixel_size = 0.7 / 128.0
			disc.position = Vector3(x + sx * 0.01, bb.position.y + bb.size.y * 0.45, cz + bb.size.z * 0.12)
			disc.rotation.y = PI * 0.5 * sx
			disc.double_sided = false
			pivot.add_child(disc)
			var num := Label3D.new()
			num.text = "7"
			num.font_size = 96
			num.outline_size = 0
			num.modulate = Color(0.12, 0.12, 0.16)
			num.pixel_size = 0.006
			num.position = disc.position + Vector3(sx * 0.02, 0, 0)
			num.rotation.y = PI * 0.5 * sx
			num.double_sided = false
			pivot.add_child(num)
	if ids.has("gold_wheels"):
		var gold := StandardMaterial3D.new()
		gold.albedo_color = Color(1.0, 0.78, 0.3)
		gold.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for n in model.find_children("*", "Node3D", true, false):
			if not String(n.name).to_lower().contains("wheel"):
				continue
			for mi in [n] + n.find_children("*", "MeshInstance3D", true, false):
				if mi is MeshInstance3D:
					(mi as MeshInstance3D).material_overlay = gold
	if ids.has("neon"):
		neon = Sprite3D.new()
		neon.texture = FlatArt.glow()
		neon.rotation.x = -PI * 0.5
		neon.pixel_size = (bb.size.z + 1.4) / 64.0
		neon.scale = Vector3(bb.size.x / bb.size.z + 0.15, 1, 1)
		neon.position = Vector3(0, 0.14, cz)
		var m := StandardMaterial3D.new()
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = neon.texture
		neon.material_override = m
		neon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(neon)   # not on the pivot: stays on the ground when the car hops

## A parcel (or pizza box) on the roof while delivering.
func set_parcel(kind: String) -> void:
	if parcel != null:
		parcel.queue_free()
		parcel = null
	if kind == "":
		return
	parcel = Node3D.new()
	var m := StandardMaterial3D.new()
	m.roughness = 1.0
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	if kind == "pizza":
		bm.size = Vector3(0.9, 0.16, 0.9)
		m.albedo_color = Color("e8d2a6")
	else:
		bm.size = Vector3(0.8, 0.6, 0.7)
		m.albedo_color = Color("c49a6c")
	box.mesh = bm
	box.material_override = m
	box.position.y = bm.size.y * 0.5
	parcel.add_child(box)
	var tape := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(bm.size.x + 0.01, bm.size.y + 0.01, 0.12)
	tape.mesh = tm
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color("d9534f") if kind == "pizza" else Color("e9d8a6")
	tape.material_override = tmat
	tape.position.y = bm.size.y * 0.5
	parcel.add_child(tape)
	parcel.position = Vector3(0, _bb.end.y + 0.02, _bb.get_center().z - 0.2)
	pivot.add_child(parcel)

func _add_lamps(bb: AABB) -> void:
	var z := bb.position.z - 0.02
	var y := bb.position.y + bb.size.y * 0.42
	var w := bb.size.x * 0.5 - 0.3
	for sx in [-1.0, 1.0]:
		brake_lamps.append(_lamp(Vector3(sx * w, y, z), _lamp_off_red, Vector3(0.42, 0.16, 0.08)))
		reverse_lamps.append(_lamp(Vector3(sx * (w - 0.42), y, z), _lamp_off_white, Vector3(0.2, 0.14, 0.08)))

func _add_smoke(bb: AABB) -> void:
	var tex_mat := StandardMaterial3D.new()
	tex_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tex_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tex_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	tex_mat.vertex_color_use_as_albedo = true
	tex_mat.albedo_texture = _puff_texture()
	for sx in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.2, 1.2)
		q.material = tex_mat
		p.mesh = q
		p.amount = 24
		p.lifetime = 1.1
		p.emitting = false
		p.local_coords = false
		p.direction = Vector3(0, 1, -0.4)
		p.spread = 35.0
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 1.6
		p.gravity = Vector3(0, 0.6, 0)
		p.scale_amount_min = 0.8
		p.scale_amount_max = 1.3
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.5))
		curve.add_point(Vector2(1, 2.6))
		p.scale_amount_curve = curve
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 0.75))
		grad.set_color(1, Color(0.9, 0.9, 0.9, 0.0))
		p.color_ramp = grad
		p.position = Vector3(sx * (bb.size.x * 0.5 - 0.3), 0.3, bb.position.z + 0.6)
		pivot.add_child(p)
		smoke.append(p)

## Fire out of the back while boosting.
func _add_flames(bb: AABB) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _puff_texture()
	for sx in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.9, 0.9)
		q.material = mat
		p.mesh = q
		p.amount = 28
		p.lifetime = 0.35
		p.emitting = false
		p.local_coords = true
		p.direction = Vector3(0, 0.15, -1)
		p.spread = 10.0
		p.initial_velocity_min = 7.0
		p.initial_velocity_max = 10.0
		p.gravity = Vector3.ZERO
		var curve := Curve.new()
		curve.add_point(Vector2(0, 1.0))
		curve.add_point(Vector2(1, 0.3))
		p.scale_amount_curve = curve
		var grad := Gradient.new()
		grad.set_color(0, Color(1.0, 0.95, 0.6, 1.0))
		grad.add_point(0.35, Color(1.0, 0.55, 0.1, 0.9))
		grad.set_color(grad.get_point_count() - 1, Color(0.9, 0.15, 0.05, 0.0))
		p.color_ramp = grad
		p.position = Vector3(sx * minf(bb.size.x * 0.25, 0.45), 0.45, bb.position.z + 0.1)
		if kart_steer != null:
			p.position = Vector3(sx * 0.18, 0.48, -1.6)
			q.size = Vector2(0.6, 0.6)
		pivot.add_child(p)
		flames.append(p)

static var _puff: Texture2D

static func _puff_texture() -> Texture2D:
	if _puff == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		_puff = gt
	return _puff

func _add_light_bar(bb: AABB, over_model := false) -> void:
	var y := bb.end.y + 0.08
	if over_model:
		y = bb.end.y - 0.1
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(1, 0.1, 0.1)
	red.emission_enabled = true
	red.emission = Color(1, 0.05, 0.05)
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(0.1, 0.3, 1)
	blue.emission_enabled = true
	blue.emission = Color(0.1, 0.3, 1)
	light_bar_l = _lamp(Vector3(0.35, y, -0.2), red, Vector3(0.6, 0.22, 0.4))
	light_bar_r = _lamp(Vector3(-0.35, y, -0.2), blue, Vector3(0.6, 0.22, 0.4))
	siren_light = OmniLight3D.new()
	siren_light.position = Vector3(0, y + 0.8, 0)
	siren_light.omni_range = 9.0
	siren_light.light_energy = 0.0
	siren_light.shadow_enabled = false
	pivot.add_child(siren_light)

## colour_index -1 keeps the model's own colours.
func set_paint(colour_index: int) -> void:
	if colour_index >= 0:
		for pm in paint_std:
			pm.albedo_color = GameData.COLOURS[colour_index]
	for sm in paint_mats:
		if colour_index >= 0:
			sm.set_shader_parameter("use_paint", 1.0)
			sm.set_shader_parameter("paint", GameData.COLOURS[colour_index])
		else:
			sm.set_shader_parameter("use_paint", 0.0)

func flash(c: Color) -> void:
	_flash = 1.0
	_flash_col = c

func update_visual(car: CarPhysics, dt: float) -> void:
	_t += dt
	if neon != null:
		var hue := fmod(_t * 0.12, 1.0)
		(neon.material_override as StandardMaterial3D).albedo_color = Color.from_hsv(hue, 0.8, 0.6 + 0.4 * _night)
	if parcel != null:
		parcel.rotation.y = sin(_t * 3.0) * 0.06
	position = Vector3(car.x, 0.0, car.z)
	rotation.y = car.heading
	# wheels
	for w in front_wheels:
		w.rotation = Vector3(car.wheel_spin, car.steer_angle, 0.0)
	for w in back_wheels:
		w.rotation = Vector3(car.wheel_spin, 0.0, 0.0)
	# body: hop, squash after a bump, lean into turns, nose dip when braking
	var accel := (car.speed - _last_speed) / maxf(dt, 1e-3)
	_last_speed = car.speed
	var target_lean := clampf(car.smooth_steer * absf(car.speed) / CarPhysics.MAX_SPEED, -1.0, 1.0) * 0.07
	_lean += (target_lean - _lean) * minf(1.0, dt * 6.0)
	_pitch += (clampf(-accel * 0.004, -0.06, 0.06) - _pitch) * minf(1.0, dt * 5.0)
	var w := car.wobble
	var sq := sin(_t * 30.0) * w
	pivot.position.y = car.hop
	pivot.scale = Vector3(1.0 + 0.10 * sq, 1.0 - 0.14 * sq, 1.0 + 0.06 * sq)
	pivot.rotation = Vector3(_pitch - atan(car.ground_slope), 0.0, _lean)
	if car.rail:
		# riding a track (or a friend's car): the whole pose comes from outside
		transform = car.rail_xform
		pivot.position.y = 0.0
		pivot.scale = Vector3.ONE
		pivot.rotation = Vector3(0.0, 0.0, _lean * 1.5)
	if kart_steer != null:
		_animate_kart(car, dt)
	if is_horse:
		_animate_horse(car, dt)
	if is_boat:
		# bob on the waves, nose up as it speeds along, lean more into turns
		var fast := clampf(absf(car.speed) / CarPhysics.MAX_SPEED, 0.0, 1.0)
		var air := car.hop > 0.3
		pivot.position.y = car.hop + (0.0 if air else 0.12 * sin(_t * 2.3) + 0.05 * sin(_t * 3.7))
		pivot.rotation = Vector3(-0.1 * fast + 0.03 * sin(_t * 1.9) + _pitch * 0.5, 0.0, _lean * 2.2 + 0.04 * sin(_t * 1.6))
		for i in wake.size():
			var pt: CPUParticles3D = wake[i]
			pt.emitting = not air and absf(car.speed) > (1.0 if i == 0 else 5.0)
	# lamps
	for l in brake_lamps:
		l.material_override = _lamp_on_red if car.braking else _lamp_off_red
	for l in reverse_lamps:
		l.material_override = _lamp_on_white if car.reversing() else _lamp_off_white
	# tyre smoke while drifting
	for s in smoke:
		s.emitting = car.drifting and not is_boat
	for f in flames:
		f.emitting = car.boost_time > 0.0 and not is_boat
	# flash (paint splash / car wash sparkle)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 1.5)
		for sm in paint_mats:
			sm.set_shader_parameter("flash", _flash)
			sm.set_shader_parameter("flash_col", _flash_col)
	# police lights
	if light_bar_l != null:
		var phase := fmod(_t * 4.0, 2.0) < 1.0
		var on := lights_on
		(light_bar_l.material_override as StandardMaterial3D).emission_energy_multiplier = (4.0 if phase else 0.2) if on else 0.3
		(light_bar_r.material_override as StandardMaterial3D).emission_energy_multiplier = (0.2 if phase else 4.0) if on else 0.3
		siren_light.light_energy = 3.0 if on else 0.0
		siren_light.light_color = Color(1, 0.1, 0.1) if phase else Color(0.1, 0.3, 1)


# ------------------------------------------------------------------ bat-mobile

## The Bat-mobile: a glossy near-black purple body, two big scalloped bat-wing fins at the
## back, little pointy ears on the bonnet and a purple glow underneath. (Our own design.)
func _dress_bat(bb: AABB) -> void:
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.2, 0.11, 0.32)
	body.roughness = 0.35
	body.metallic = 0.5
	body.emission_enabled = true
	body.emission = Color(0.3, 0.1, 0.5)
	body.emission_energy_multiplier = 0.5
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if String(mi.name).to_lower().contains("body"):
			for s in mi.mesh.get_surface_count():
				mi.set_surface_override_material(s, body)
	var wing_mat := StandardMaterial3D.new()
	wing_mat.albedo_color = Color(0.3, 0.14, 0.45)
	wing_mat.roughness = 0.55
	wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wing_mat.emission_enabled = true
	wing_mat.emission = Color(0.5, 0.18, 0.8)
	wing_mat.emission_energy_multiplier = 0.9
	# the wing outline: z along the car (towards the back is negative), v upwards
	var prof := PackedVector2Array([Vector2(0.0, 0.0), Vector2(-0.2, 0.75), Vector2(-0.85, 1.55), Vector2(-1.1, 1.0),
		Vector2(-1.45, 1.3), Vector2(-1.75, 0.75), Vector2(-2.1, 0.95), Vector2(-2.35, 0.0)])
	prof = PackedVector2Array(Array(prof).map(func(v): return v * 1.35))
	var tris := Geometry2D.triangulate_polygon(prof)
	var zr := bb.position.z + bb.size.z * 0.46
	var y0 := bb.position.y + bb.size.y * 0.55
	var x0 := bb.size.x * 0.34
	var tilt := 0.42   # leaning outwards
	for side in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in tris:
			var p := prof[i]
			st.add_vertex(Vector3(side * (x0 + p.y * sin(tilt)), y0 + p.y * cos(tilt), zr + p.x))
		st.generate_normals()
		var wi := MeshInstance3D.new()
		wi.mesh = st.commit()
		wi.material_override = wing_mat
		wi.name = "bat_wing"
		pivot.add_child(wi)
	# two pointy ears above the headlights
	for side in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.13
		cm.height = 0.6
		cm.radial_segments = 4
		ear.mesh = cm
		ear.material_override = body
		ear.position = Vector3(side * bb.size.x * 0.3, bb.position.y + bb.size.y * 0.66, bb.end.z - 0.95)
		ear.rotation = Vector3(-0.35, 0.0, -side * 0.22)
		pivot.add_child(ear)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.7, 0.35, 1.0)
	glow.light_energy = 1.3
	glow.omni_range = 7.0
	glow.shadow_enabled = false
	glow.position = Vector3(0, 0.45, 0)
	pivot.add_child(glow)

# ------------------------------------------------------------------ boats

## Sits the hull down in the water; a jet ski gets an animal rider.
func _dress_boat(car: Dictionary) -> void:
	var bb := _model_aabb(true)
	model.position.y -= bb.size.y * 0.22
	if car.get("extra", "") == "jetski":
		var rider: Node3D = load(GameData.K + "cube-pets/animal-dog.glb").instantiate()
		rider.scale = Vector3.ONE * 0.62
		rider.position = Vector3(0, bb.size.y * 0.55, -0.45)
		pivot.add_child(rider)

## White foam behind the boat and spray from the sides when it goes fast.
func _add_wake(bb: AABB) -> void:
	wake.clear()
	var foam := StandardMaterial3D.new()
	foam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	foam.vertex_color_use_as_albedo = true
	foam.albedo_texture = _puff_texture()
	for kind in ["wake", "spray_l", "spray_r"]:
		var p := CPUParticles3D.new()
		var q := QuadMesh.new()
		q.material = foam
		p.mesh = q
		p.local_coords = false
		p.emitting = false
		var grad := Gradient.new()
		if kind == "wake":
			q.size = Vector2(1.3, 1.3)
			p.amount = 60
			p.lifetime = 2.2
			p.position = Vector3(0, 0.15, bb.position.z + 0.2)
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents = Vector3(bb.size.x * 0.35, 0.02, 0.2)
			p.direction = Vector3(0, 0.2, -1)
			p.spread = 20.0
			p.initial_velocity_min = 0.5
			p.initial_velocity_max = 1.5
			p.gravity = Vector3.ZERO
			var curve := Curve.new()
			curve.add_point(Vector2(0, 0.6))
			curve.add_point(Vector2(1, 2.4))
			p.scale_amount_curve = curve
			grad.set_color(0, Color(1, 1, 1, 0.85))
			grad.set_color(1, Color(0.85, 0.95, 1.0, 0.0))
		else:
			var sx := -1.0 if kind == "spray_l" else 1.0
			q.size = Vector2(0.5, 0.5)
			p.amount = 30
			p.lifetime = 0.7
			p.position = Vector3(sx * bb.size.x * 0.45, 0.2, bb.position.z + bb.size.z * 0.6)
			p.direction = Vector3(sx, 1.2, -0.6)
			p.spread = 18.0
			p.initial_velocity_min = 2.5
			p.initial_velocity_max = 4.0
			p.gravity = Vector3(0, -9.0, 0)
			grad.set_color(0, Color(1, 1, 1, 0.9))
			grad.set_color(1, Color(0.8, 0.95, 1.0, 0.0))
		p.color_ramp = grad
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		wake.append(p)


# ------------------------------------------------------------------ go-karts

## The steering wheel turns with the dial; the driver gets pulled to the
## outside of a corner (g-force) with a little springy wobble, and looks
## into the turn. The flag flaps faster the faster you go.
func _animate_kart(car: CarPhysics, dt: float) -> void:
	var fwd := transform.basis.z.normalized() if car.rail else Vector3(sin(car.heading), 0, cos(car.heading))
	var up := transform.basis.y.normalized() if car.rail else Vector3.UP
	if dt > 0.0 and _prev_fwd != Vector3.ZERO:
		# turn rate around our own up: positive = turning left
		var yaw := _prev_fwd.cross(fwd).dot(up)
		var g := clampf(yaw / dt * absf(car.speed) / 9.8, -2.5, 2.5)
		_side_g += (g - _side_g) * minf(1.0, dt * 8.0)
	_prev_fwd = fwd
	var wheel := clampf(-car.smooth_steer * 2.2 - _side_g * 0.35, -1.6, 1.6)
	kart_steer.rotation.y += (wheel - kart_steer.rotation.y) * minf(1.0, dt * 10.0)
	# a spring for the lean: target roll is to the outside of the turn
	var target := clampf(_side_g * 0.22, -0.45, 0.45)
	var acc := (target - _driver_roll) * 120.0 - _driver_roll_v * 11.0
	_driver_roll_v += acc * dt
	_driver_roll += _driver_roll_v * dt
	kart_driver.rotation = Vector3(-clampf(car.boost_time, 0.0, 1.0) * 0.12, clampf(_side_g * 0.18, -0.35, 0.35), _driver_roll)
	if kart_head != null:
		# look into the turn, and bob a little with the bumps
		kart_head.rotation = Vector3(-0.05 + 0.03 * sin(_t * 9.0) * clampf(absf(car.speed) / 20.0, 0.0, 1.0), clampf(_side_g * 0.25, -0.45, 0.45), -_driver_roll * 0.6)
	var fast := clampf(absf(car.speed) / 25.0, 0.0, 1.0)
	for w in kart_wiggle:
		var n: Node3D = w[0]
		var rest: Vector3 = w[1]
		match w[2]:
			"tail":
				n.rotation = rest + Vector3(0, 0, sin(_t * 7.0) * 0.35)
			"ear_l", "ear_r":
				n.rotation = rest + Vector3(0, (1.0 if w[2] == "ear_l" else -1.0) * (0.15 * sin(_t * 5.0) + 0.35 * fast), 0)
			"scarf_end":
				n.rotation = rest + Vector3(0.6 * fast + 0.15 * sin(_t * 14.0), 0, 0.2 * sin(_t * 11.0))
	if kart_flag != null:
		kart_flag.rotation.y = sin(_t * (6.0 + absf(car.speed) * 0.6)) * 0.35 + clampf(absf(car.speed) * 0.04, 0.0, 1.0)


# ------------------------------------------------------------------ horse

## Gallop: the four legs swing one after the other, the body bounces, the head
## nods, the tail streams behind. In the air the legs tuck up and reach out.
## Each hoof that lands sends out a "hoof" signal for the clip-clop sound.
func _animate_horse(car: CarPhysics, dt: float) -> void:
	var sp := absf(car.speed)
	var move := clampf(sp / 6.0, 0.0, 1.0)            # 0 standing, 1 trotting or faster
	var fast := clampf((sp - 6.0) / 12.0, 0.0, 1.0)   # 0 trot, 1 full gallop
	var freq := 0.0 if sp < 0.3 else 1.1 + 0.11 * sp
	_gait = fmod(_gait + dt * freq, 1000.0)
	var air := clampf((car.hop - 0.1) / 0.5, 0.0, 1.0)
	_horse_air += (air - _horse_air) * minf(1.0, dt * 14.0)
	var rising := car.hop_vel > 0.0
	var swing := (0.35 + 0.45 * fast) * move
	var legs: Array = horse.legs
	for i in legs.size():
		var l: Dictionary = legs[i]
		var ph: float = (_gait + float(l.phase)) * TAU
		var hip := l.hip as Node3D
		var knee := l.knee as Node3D
		var s := sin(ph)
		# forward is negative rotation about x; the knee folds while the leg comes forward
		var hip_a := -s * swing
		var fold := clampf(-cos(ph) * 0.5 + 0.35, 0.0, 1.0)
		var knee_a := fold * (0.5 + 0.9 * fast) * move if bool(l.front) else -fold * (0.3 + 0.6 * fast) * move
		# jumping: front legs tuck and reach forward, back legs trail behind
		var jump_hip := -1.05 if bool(l.front) else 0.55
		var jump_knee := 1.5 if bool(l.front) else -1.2
		hip.rotation.x = lerpf(hip_a, jump_hip, _horse_air)
		knee.rotation.x = lerpf(knee_a, jump_knee, _horse_air)
		# a hoof lands each time its leg passes the front of the swing
		var beat := int(floor(_gait + float(l.phase) + 0.25))
		if beat != _stride_prev[i]:
			_stride_prev[i] = beat
			if _horse_air < 0.2 and move > 0.2:
				hoof.emit(clampf(0.35 + 0.65 * move, 0.0, 1.0))
	_breath += dt
	var body: Node3D = horse.body
	var bounce := (0.5 - 0.5 * cos(_gait * TAU * 2.0)) * (0.05 + 0.1 * fast) * move
	body.position.y = 1.25 + bounce + 0.012 * sin(_breath * 2.0) * (1.0 - move)
	var rock := sin(_gait * TAU) * 0.05 * move * (1.0 - _horse_air)
	var tilt := -0.28 * _horse_air if rising else 0.22 * _horse_air
	body.rotation.x = rock + tilt - 0.04 * fast
	# the rider rises and falls a little after the horse, and leans into turns
	var rider: Node3D = horse.rider
	rider.position.y = 0.6 + 0.05 * sin(_gait * TAU * 2.0 - 0.9) * move
	rider.rotation = Vector3(0.1 * fast + (-0.15 if rising else 0.05) * _horse_air, 0.0, -clampf(car.smooth_steer, -1.0, 1.0) * 0.12 * move)
	var head: Node3D = horse.head
	head.rotation.x = 0.28 - 0.22 * fast + 0.12 * sin(_gait * TAU * 2.0 + 0.5) * move - 0.2 * _horse_air
	var neck: Node3D = horse.neck
	neck.rotation.x = -0.08 * fast + 0.04 * sin(_gait * TAU * 2.0) * move
	var tail: Node3D = horse.tail
	tail.rotation = Vector3(-0.15 - 0.55 * fast - 0.3 * _horse_air, 0.0, 0.18 * sin(_t * (2.0 + 6.0 * fast)))
	var ears: Array = horse.ears
	for i in ears.size():
		(ears[i] as Node3D).rotation.x = -0.25 * fast + 0.06 * sin(_t * 3.0 + i * 2.0)
	# the whole horse leans into a turn a bit more than a car
	pivot.rotation = Vector3(pivot.rotation.x, 0.0, _lean * 1.6)
