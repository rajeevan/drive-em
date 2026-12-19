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
## Plain body materials of the newer models, recoloured directly.
var paint_std: Array = []
var brake_lamps: Array = []
var reverse_lamps: Array = []
var smoke: Array = []
var light_bar_l: MeshInstance3D
var light_bar_r: MeshInstance3D
var siren_light: OmniLight3D
var lights_on := false
var length := 4.0
var _t := 0.0
var _flash := 0.0
var _flash_col := Color.WHITE
var _lean := 0.0
var _pitch := 0.0
var _last_speed := 0.0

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
	brake_lamps.clear(); reverse_lamps.clear(); smoke.clear()
	light_bar_l = null; light_bar_r = null; siren_light = null
	pivot = Node3D.new()
	add_child(pivot)
	var model_path: String = GameData.POLICE_MODEL if police else car.model
	if car.get("extra", "") == "bathtub" and not police:
		model = _build_bathtub()
	else:
		model = load(GameData.model_path(model_path)).instantiate()
	model.scale = Vector3.ONE * SCALE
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
	length = bb.size.z
	width = bb.size.x
	if want_len <= 0.0:
		_add_lamps(bb)   # newer models have their own lamps
	_add_smoke(bb)
	if police:
		# the toy police car has a painted bar: our glowing one sits over it
		_add_light_bar(bb, want_len > 0.0)

func _build_bathtub() -> Node3D:
	var root := Node3D.new()
	var tub: Node3D = load(GameData.K + "furniture/bathtub.glb").instantiate()
	# the tub model is 1.19 long along X with its corner at the origin: centre it, point it along Z
	tub.scale = Vector3.ONE * 1.9
	tub.rotation.y = PI * 0.5
	tub.position = Vector3(-0.28 * 1.9, 0.32, 0.595 * 1.9)
	root.add_child(tub)
	var wheel_scene: PackedScene = load(GameData.K + "car/wheel-default.glb")
	for p in [Vector3(0.62, 0.3, 0.75), Vector3(-0.62, 0.3, 0.75), Vector3(0.62, 0.3, -0.75), Vector3(-0.62, 0.3, -0.75)]:
		var holder := Node3D.new()
		holder.name = "wheel-%s-%s" % ["front" if p.z > 0 else "back", "left" if p.x > 0 else "right"]
		holder.position = p
		var w: Node3D = wheel_scene.instantiate()
		if p.x < 0:
			w.rotation.y = PI
		holder.add_child(w)
		root.add_child(holder)
	# a rubber duck riding along
	var duck := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16; sm.height = 0.3
	duck.mesh = sm
	duck.position = Vector3(0, 1.05, 0.2)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color("ffd60a")
	duck.material_override = dm
	root.add_child(duck)
	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.1; hs.height = 0.2
	head.mesh = hs
	head.position = Vector3(0, 1.25, 0.3)
	head.material_override = dm
	root.add_child(head)
	return root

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
	pivot.rotation = Vector3(_pitch, 0.0, _lean)
	# lamps
	for l in brake_lamps:
		l.material_override = _lamp_on_red if car.braking else _lamp_off_red
	for l in reverse_lamps:
		l.material_override = _lamp_on_white if car.reversing() else _lamp_off_white
	# tyre smoke while drifting
	for s in smoke:
		s.emitting = car.drifting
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
