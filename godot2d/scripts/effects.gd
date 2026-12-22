class_name Effects
extends Node2D
## One-shot bursts: confetti, sparkles, lots of little hearts, balloon pops,
## paint splashes and car-wash bubbles.

var _square: Texture2D
var _heart: Texture2D

func _ready() -> void:
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_square = ImageTexture.create_from_image(img)
	_heart = Extras.billboard_texture("platformer/heart")

func _burst(p: Vector2, tex: Texture2D, n: int, speed: Vector2, life: float, size: Vector2, colours: Array, spin := 0.0, damping := 6.0) -> CPUParticles2D:
	var e := CPUParticles2D.new()
	e.texture = tex
	e.one_shot = true
	e.explosiveness = 0.95
	e.amount = n
	e.lifetime = life
	e.local_coords = false
	e.position = p
	e.spread = 180.0
	e.gravity = Vector2.ZERO
	e.initial_velocity_min = speed.x
	e.initial_velocity_max = speed.y
	e.damping_min = damping
	e.damping_max = damping * 1.4
	e.scale_amount_min = size.x
	e.scale_amount_max = size.y
	e.angular_velocity_min = -spin
	e.angular_velocity_max = spin
	e.angle_min = 0.0
	e.angle_max = 360.0
	var grad := Gradient.new()
	if colours.size() > 1:
		grad.remove_point(1)
		for i in colours.size():
			if i == 0:
				grad.set_color(0, colours[0])
				grad.set_offset(0, 0.0)
			else:
				grad.add_point(float(i) / (colours.size() - 1), colours[i])
		e.color_initial_ramp = grad
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 1))
		fade.add_point(0.7, Color(1, 1, 1, 1))
		fade.set_color(1, Color(1, 1, 1, 0))
		e.color_ramp = fade
	else:
		var fade := Gradient.new()
		fade.set_color(0, colours[0])
		var c1: Color = colours[0]
		c1.a = 0.0
		fade.set_color(1, c1)
		e.color_ramp = fade
	e.z_index = World.Z_FX
	e.z_as_relative = false
	add_child(e)
	e.emitting = true
	get_tree().create_timer(life + 0.3).timeout.connect(e.queue_free)
	return e

func confetti(p: Vector2, n := 90) -> void:
	var cols := [Color("ff595e"), Color("ffca3a"), Color("8ac926"), Color("1982c4"), Color("6a4c93"), Color("ff85c0")]
	_burst(View.lifted(p, 2.0), _square, n, Vector2(8, 22), 1.6, Vector2(0.08, 0.14), cols, 400.0, 7.0)

func sparkle(p: Vector2) -> void:
	_burst(View.lifted(p, 1.5), CarVisual.glow_texture(), 26, Vector2(4, 12), 0.8, Vector2(0.01, 0.025), [Color(1, 0.9, 0.3), Color(1, 1, 0.8)], 0.0, 8.0)

func hearts(p: Vector2) -> void:
	var cols := [Color("ff4d6d"), Color("ff8fab"), Color("ff006e"), Color("ffb3c6")]
	var e := _burst(View.lifted(p, 1.5), _heart, 60, Vector2(6, 20), 1.8, Vector2(0.006, 0.014), cols, 0.0, 5.0)
	e.angle_min = -15.0
	e.angle_max = 15.0
	e.rotation = View.upright()

func pop(p: Vector2, h: float, c: Color) -> void:
	_burst(View.lifted(p, h), _square, 40, Vector2(6, 16), 0.9, Vector2(0.08, 0.16), [c, c.lightened(0.4)], 500.0, 8.0)

func splash(p: Vector2, c: Color) -> void:
	_burst(p, CarVisual.puff_texture(), 30, Vector2(4, 11), 0.8, Vector2(0.012, 0.03), [c, c.lightened(0.3)], 0.0, 7.0)

func bubbles(p: Vector2) -> void:
	_burst(View.lifted(p, 1.5), CarVisual.puff_texture(), 50, Vector2(3, 9), 2.0, Vector2(0.015, 0.04), [Color(0.85, 0.97, 1.0, 0.9), Color(1, 1, 1, 0.8)], 0.0, 3.0)

func puff(p: Vector2) -> void:
	_burst(p, CarVisual.puff_texture(), 8, Vector2(2, 5), 0.6, Vector2(0.012, 0.022), [Color(0.85, 0.8, 0.7, 0.7)], 0.0, 6.0)

func leaves(p: Vector2, cols: Array) -> void:
	if _leaf == null:
		var img := Image.create(16, 8, false, Image.FORMAT_RGBA8)
		for y in 8:
			for x in 16:
				var d := Vector2((x - 7.5) / 8.0, (y - 3.5) / 4.0).length()
				img.set_pixel(x, y, Color(1, 1, 1, 1.0 if d < 1.0 else 0.0))
		_leaf = ImageTexture.create_from_image(img)
	var e := _burst(View.lifted(p, 1.0), _leaf, 70, Vector2(5, 16), 2.2, Vector2(0.04, 0.07), cols, 300.0, 3.5)
	e.color_initial_ramp = null
	var grad := Gradient.new()
	grad.remove_point(1)
	grad.set_color(0, cols[0])
	for i in range(1, cols.size()):
		grad.add_point(float(i) / (cols.size() - 1), cols[i])
	e.color_initial_ramp = grad

var _leaf: Texture2D
