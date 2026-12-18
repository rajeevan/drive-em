class_name CarVisual
extends Node2D
## The car you see: a baked, stacked car with brake and reversing lamps, a
## repaintable body, cartoon wobble after bumps, a hop over stones and ramps,
## tyre smoke when drifting, and flashing lights on the police car.

const JUMP_SHOW := 1.8

var sprite: StackSprite
var fx: Node2D
var lights_on := false
var length := 4.2
var width := 2.0
var tall := 1.6
var police := false
var _lamps := []      # [Sprite2D, local Vector2, height, kind]
var _bar := []        # police light bar glows
var _smoke: Array = []
var _t := 0.0
var _flash := 0.0
var _flash_col := Color.WHITE
var _can_paint := false
var _rear := 0.0
var _jump_k := 1.0

static var _glow: Texture2D
static var _puff: Texture2D

static func glow_texture() -> Texture2D:
	if _glow == null:
		var g := GradientTexture2D.new()
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(1.0, 0.5)
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 1))
		gr.set_color(1, Color(1, 1, 1, 0))
		gr.add_point(0.35, Color(1, 1, 1, 0.75))
		g.gradient = gr
		g.width = 64
		g.height = 64
		_glow = g
	return _glow

static func puff_texture() -> Texture2D:
	if _puff == null:
		var g := GradientTexture2D.new()
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(1.0, 0.5)
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 0.9))
		gr.set_color(1, Color(1, 1, 1, 0))
		g.gradient = gr
		g.width = 48
		g.height = 48
		_puff = g
	return _puff

## key: baked car key ("car:sedan"). colour_index -1 = the car's own colours.
func build(key: String, colour_index: int, can_paint: bool, is_police := false) -> void:
	for c in get_children():
		c.queue_free()
	_lamps.clear()
	_bar.clear()
	_smoke.clear()
	police = is_police
	sprite = StackSprite.new()
	add_child(sprite)
	sprite.setup(key)
	var fp := Baked.footprint(key)
	length = fp.size.y
	width = fp.size.x
	tall = Baked.height(key)
	_rear = fp.position.y + 0.15
	_can_paint = can_paint
	set_paint(colour_index if can_paint else -1)
	fx = Node2D.new()
	fx.top_level = true
	add_child(fx)
	var hw := width * 0.32
	for side in [-1.0, 1.0]:
		_lamp(Vector2(side * hw, _rear), tall * 0.42, "brake", Color(1.0, 0.1, 0.05))
		_lamp(Vector2(side * hw * 0.6, _rear), tall * 0.36, "reverse", Color(1, 1, 0.9))
		_lamp(Vector2(side * hw, fp.end.y - 0.2), tall * 0.4, "head", Color(1, 0.95, 0.7))
	if police:
		for side in [-1.0, 1.0]:
			var s := Sprite2D.new()
			s.texture = glow_texture()
			s.modulate = Color(1, 0.1, 0.1) if side < 0 else Color(0.2, 0.4, 1.0)
			s.z_index = World.Z_FLOAT
			s.z_as_relative = false
			fx.add_child(s)
			_bar.append([s, Vector2(side * 0.35, fp.get_center().y), tall + 0.1])
	for side in [-1.0, 1.0]:
		var p := CPUParticles2D.new()
		p.texture = puff_texture()
		p.amount = 24
		p.lifetime = 0.9
		p.emitting = false
		p.local_coords = false
		p.direction = Vector2(0, -1)
		p.spread = 50.0
		p.initial_velocity_min = 0.5
		p.initial_velocity_max = 1.6
		p.gravity = Vector2.ZERO
		p.scale_amount_min = 0.015
		p.scale_amount_max = 0.03
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.4))
		curve.add_point(Vector2(1, 1.6))
		p.scale_amount_curve = curve
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 0.75))
		grad.set_color(1, Color(1, 1, 1, 0))
		p.color_ramp = grad
		p.z_index = World.Z_DYN_SHADOW + 1
		p.z_as_relative = false
		fx.add_child(p)
		_smoke.append([p, Vector2(side * width * 0.38, _rear + 0.4)])

func _lamp(local: Vector2, h: float, kind: String, col: Color) -> void:
	var s := Sprite2D.new()
	s.texture = glow_texture()
	s.modulate = col
	s.scale = Vector2.ONE * (0.022 if kind != "head" else 0.03)
	s.z_index = World.Z_FLOAT
	s.z_as_relative = false
	s.visible = false
	fx.add_child(s)
	_lamps.append([s, local, h, kind])

func set_paint(colour_index: int) -> void:
	if sprite == null:
		return
	if colour_index >= 0 and _can_paint:
		sprite.set_paint(GameData.COLOURS[colour_index], true)
	else:
		sprite.set_paint(Color.WHITE, false)

func flash(c: Color) -> void:
	_flash = 1.0
	_flash_col = c

func update_visual(car: CarPhysics, dt: float) -> void:
	_t += dt
	var p := Vector2(car.x, car.z)
	var wob := sin(_t * 22.0) * car.wobble * 0.12
	sprite.place(p, car.heading + wob)
	# jumps are shown bigger than they are: higher, and the car grows as it comes up towards you
	var flying := absf(car.hop_vel) > 0.01
	_jump_k = move_toward(_jump_k, JUMP_SHOW if flying else 1.0, dt * 4.0)
	var shown := car.hop * _jump_k
	sprite.lift = shown
	var grow := 1.0 + shown * 0.07
	# a cartoon squash after a bump
	var sq := 1.0 + sin(_t * 18.0) * car.wobble * 0.1
	sprite.scale = Vector2(sq, 2.0 - sq) * grow
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 1.5)
		sprite.set_flash(_flash_col, _flash)
	var xf := Transform2D(-car.heading, p)
	for l in _lamps:
		var s: Sprite2D = l[0]
		var on := false
		match l[3]:
			"brake": on = car.braking or (car.speed > 0.5 and car.reversing())
			"reverse": on = car.reversing()
			"head": on = lights_on and not police
		s.visible = on
		if on:
			s.position = View.lifted(xf * (l[1] * grow), l[2] * grow + shown)
	var blink := fmod(_t * 4.0, 2.0) < 1.0
	for i in _bar.size():
		var b: Array = _bar[i]
		var s: Sprite2D = b[0]
		var lit := lights_on and ((i == 0) == blink)
		s.position = View.lifted(xf * (b[1] * grow), b[2] * grow + shown)
		s.scale = Vector2.ONE * (0.05 if lit else 0.018)
		s.modulate.a = 1.0 if lit else 0.6
	for sm in _smoke:
		var part: CPUParticles2D = sm[0]
		part.position = xf * sm[1]
		part.emitting = car.drifting and car.hop < 0.2
