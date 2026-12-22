class_name MathsGame
extends Node3D
## Maths mode: a sum shows at the top of the screen and four answers float on the
## map. Drive into the right one! A wrong one turns red and the guide arrow shows
## the way to the right answer. Ten sums make a round.

signal event(kind: String, pos: Vector3, data: Variant)  # correct / wrong / round

const PER_ROUND := 10
const ANSWERS := 4
const HIT_R := 4.8
const COLOURS := [Color("f2a65a"), Color("7fb8e6"), Color("e98fa8"), Color("b79ad8")]

var world: World
var settings: GameSettings
var rng := RandomNumberGenerator.new()
var active := false
var text := ""           # the sum without its answer, e.g. "3 + 4 = ?"
var answer := 0
var number := 0          # which sum of the round (1..10)
var first_try := 0       # sums right first time this round
var hint := false        # a wrong answer was hit: the arrow shows the right one
var bubbles: Array = []  # {node, sprite, label, pos, value, wrong}
var _wrong_this := false
var _wait := 0.0         # pause before the next sum
var _t := 0.0
var _car := Vector2.ZERO

func setup(w: World, s: GameSettings) -> void:
	world = w
	settings = s
	rng.randomize()

func start(car_pos: Vector2) -> void:
	active = true
	number = 0
	first_try = 0
	_car = car_pos
	_next()

func stop() -> void:
	active = false
	text = ""
	_clear()

func _clear() -> void:
	for b in bubbles:
		b.node.queue_free()
	bubbles.clear()

## Builds a new sum from the chosen operations and numbers.
func make_sum() -> Array:
	var ops := []
	if settings.maths_add: ops.append("+")
	if settings.maths_sub: ops.append("-")
	if settings.maths_mul: ops.append("×")
	if ops.is_empty():
		ops.append("+")
	var lo: int = mini(settings.maths_min, settings.maths_max)
	var hi: int = maxi(settings.maths_min, settings.maths_max)
	var op: String = ops[rng.randi() % ops.size()]
	match op:
		"+":
			var a := rng.randi_range(lo, hi)
			var b := rng.randi_range(lo, hi)
			return ["%d + %d" % [a, b], a + b]
		"-":
			var a := rng.randi_range(lo, hi)
			var b := rng.randi_range(lo, hi)
			if b > a:
				var t := a; a = b; b = t
			return ["%d - %d" % [a, b], a - b]
		_:
			var tables: Array = settings.maths_tables if not settings.maths_tables.is_empty() else [2]
			var t: int = tables[rng.randi() % tables.size()]
			var k := rng.randi_range(1, 10)
			if rng.randf() < 0.5:
				return ["%d × %d" % [k, t], k * t]
			return ["%d × %d" % [t, k], k * t]

## Three wrong answers close to the right one (never negative, all different).
func wrong_answers(right: int) -> Array:
	var out := []
	var spread := maxi(3, int(right * 0.25))
	var tries := 0
	while out.size() < ANSWERS - 1 and tries < 200:
		tries += 1
		var v := right + rng.randi_range(-spread, spread)
		if v < 0 or v == right or out.has(v):
			continue
		out.append(v)
	var extra := right + 1
	while out.size() < ANSWERS - 1:
		if not out.has(extra) and extra != right:
			out.append(extra)
		extra += 1
	return out

func _next() -> void:
	_clear()
	hint = false
	_wrong_this = false
	number += 1
	var s := make_sum()
	text = "%s = ?" % s[0]
	answer = s[1]
	var values := wrong_answers(answer)
	values.append(answer)
	values.shuffle()
	var spots := _spots(values.size())
	for i in values.size():
		_add_bubble(spots[i], values[i], COLOURS[i % COLOURS.size()])

## Free places 8-17 m from the car (mostly on screen), apart from each other.
func _spots(n: int) -> Array:
	var out := []
	for tries in 3000:
		if out.size() >= n:
			break
		var relax := tries / 600   # be less fussy the longer it takes
		var p: Vector2
		if world.is_run():
			var path: PackedVector2Array = world.paths[rng.randi() % world.paths.size()]
			p = path[rng.randi() % path.size()] + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		else:
			var a := rng.randf() * TAU
			p = _car + Vector2(cos(a), sin(a)) * rng.randf_range(8.0, 17.0 + relax * 10.0)
			if relax < 2 and not world.on_road(p.x, p.y, 1.0):
				continue
			if absf(p.x) > World.HALF - 12.0 or absf(p.y) > World.HALF - 12.0:
				continue
		var d := p.distance_to(_car)
		if d < 8.0 - relax * 1.0 or d > (40.0 if world.is_run() else 18.0) + relax * 15.0:
			continue
		if world.blocked(p.x, p.y, 3.0):
			continue
		var close := false
		for q in out:
			if p.distance_to(q) < 11.0 - relax * 1.5:
				close = true
		if close:
			continue
		out.append(p)
	while out.size() < n:
		out.append(_car + Vector2(20.0 * (out.size() + 1), 0))
	return out

func _add_bubble(p: Vector2, value: int, col: Color) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(p.x, world.ground_y(p.x, p.y), p.y)
	add_child(holder)
	var sp := Sprite3D.new()
	sp.texture = FlatArt.bubble()
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.shaded = false
	sp.modulate = col
	sp.pixel_size = 3.8 / 128.0
	sp.position.y = 2.4
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.render_priority = 0
	holder.add_child(sp)
	var lb := Label3D.new()
	lb.text = str(value)
	lb.font_size = 150
	lb.outline_size = 30
	lb.modulate = Color(0.16, 0.16, 0.22)
	lb.outline_modulate = Color(1, 1, 1)
	lb.pixel_size = 0.0105 if value < 100 else 0.008
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.position.y = 2.4
	lb.render_priority = 2
	lb.outline_render_priority = 1
	lb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(lb)
	bubbles.append({"node": holder, "sprite": sp, "label": lb, "pos": p, "value": value, "wrong": false,
		"phase": rng.randf() * TAU, "shake": 0.0})

## The right answer's spot (for the guide arrow), or null.
func answer_pos():
	for b in bubbles:
		if b.value == answer:
			return b.pos
	return null

func nearest_pos(car: Vector2):
	var best = null
	var bd := INF
	for b in bubbles:
		if b.wrong:
			continue
		var d: float = car.distance_squared_to(b.pos)
		if d < bd:
			bd = d
			best = b.pos
	return best

func positions() -> Array:
	return bubbles.filter(func(b): return not b.wrong).map(func(b): return b.pos)

func update(dt: float, car: CarPhysics) -> void:
	if not active:
		return
	_t += dt
	_car = Vector2(car.x, car.z)
	if _wait > 0.0:
		_wait -= dt
		if _wait <= 0.0:
			if number >= PER_ROUND:
				number = 0
				first_try = 0
			_next()
		return
	for b in bubbles:
		var y := 2.4 + 0.3 * sin(_t * 2.6 + b.phase)
		var x := 0.0
		if b.shake > 0.0:
			b.shake -= dt
			x = sin(b.shake * 60.0) * 0.4 * b.shake
		b.sprite.position = Vector3(x, y, 0)
		b.label.position = Vector3(x, y, 0)
		if hint and b.value == answer:
			var k := 1.0 + 0.12 * sin(_t * 8.0)
			b.sprite.scale = Vector3.ONE * k
			b.sprite.modulate = Color(0.45, 0.85, 0.45)
		if b.wrong or car.hop > 2.5:
			continue
		if _car.distance_to(b.pos) < HIT_R:
			var at := Vector3(b.pos.x, 2.0, b.pos.y)
			if b.value == answer:
				if not _wrong_this:
					first_try += 1
				text = text.replace("?", str(answer))
				b.node.visible = false
				if number >= PER_ROUND:
					event.emit("round", at, first_try)
					_wait = 4.5
				else:
					event.emit("correct", at, answer)
					_wait = 1.6
				for o in bubbles:
					o.node.visible = false
				return
			b.wrong = true
			b.shake = 0.6
			b.sprite.modulate = Color(0.85, 0.3, 0.28)
			b.label.modulate = Color(1, 1, 1)
			b.label.outline_modulate = Color(0.5, 0.1, 0.1)
			_wrong_this = true
			hint = true
			event.emit("wrong", at, b.value)
