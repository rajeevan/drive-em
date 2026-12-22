class_name Baked
extends RefCounted
## The baked model pictures (see godot/tools/bake2d.gd) and helpers that turn
## them into quads for the stack shader. A model placed in the world becomes:
## a soft shadow, stacked slices (trees, cars, animals, props) or walls plus a
## roof (buildings).

const DIR := "res://assets/baked/"
## Height between two drawn copies of a slice; smaller = smoother but more drawing.
const STEP := 0.26
const HMAX := 32.0

enum Band { SHADOW, LOW, MID, HIGH }
## Slices up to this height are drawn under cars, the rest over them.
const LOW_TOP := 1.0
const MID_TOP := 3.2

static var models := {}
static var pages: Array = []
static var ppu := 20.0
static var shader: Shader
static var _loaded := false

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "models.json"))
	ppu = data.ppu
	models = data.models
	for i in int(data.pages):
		pages.append(load(DIR + "atlas_%d.png" % i))
	shader = load("res://shaders/stack.gdshader")

static func has(key: String) -> bool:
	ensure_loaded()
	return models.has(key)

static func info(key: String) -> Dictionary:
	ensure_loaded()
	return models.get(key, {})

## Footprint of a model in its own space (x0, z0, w, h) at scale s.
static func footprint(key: String, s := -1.0) -> Rect2:
	var m := info(key)
	if m.is_empty():
		return Rect2(-0.5, -0.5, 1, 1)
	var k: float = 1.0 if s < 0.0 else s / float(m.scale)
	var r: Array = m.rect
	return Rect2(r[0] * k, r[1] * k, r[2] * k, r[3] * k)

static func height(key: String, s := -1.0) -> float:
	var m := info(key)
	if m.is_empty():
		return 1.0
	var k: float = 1.0 if s < 0.0 else s / float(m.scale)
	return float(m.h) * k

static func material() -> ShaderMaterial:
	ensure_loaded()
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat

## Adds a model's quads. out: Dictionary band -> page -> MeshQuads.
## xf maps the model's own (x, z) to the 2D world. k = scale relative to the baked scale.
## base_h = height of the model's floor (e.g. a sunken boat), shadow = draw a ground shadow.
static func add(out: Dictionary, key: String, xf: Transform2D, k: float, base_h := 0.0, shadow := true, flat_band := -1) -> void:
	var m := info(key)
	if m.is_empty():
		return
	var r: Array = m.rect
	var rect := Rect2(r[0], r[1], r[2], r[3])
	var H: float = float(m.h) * k
	var kind: String = m.kind
	if kind == "flat":
		var s0: Dictionary = m.slices[-1]
		_quad_rect(_bucket(out, flat_band if flat_band >= 0 else Band.LOW, s0.img[0]), xf, rect, k, s0.img, null, maxf(base_h, 0.0), 1.0)
		return
	var top: Dictionary = m.slices[-1]
	if shadow:
		var sq := _bucket(out, Band.SHADOW, top.img[0])
		if kind == "box":
			# a building's shadow: its outline pulled out along the sun, like a real box
			var c := Rect2(top.img[1] + top.img[3] * 0.45, top.img[2] + top.img[4] * 0.45, top.img[3] * 0.1, top.img[4] * 0.1)
			var tex: Texture2D = pages[top.img[0]]
			var uv := Rect2(c.position / tex.get_size(), c.size / tex.get_size())
			var L := clampf(H * 0.5, 0.5, 10.0)
			var inner := rect.grow(-0.3)
			var cs := [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
			for i in 4:
				var a: Vector2 = xf * (cs[i] * k)
				var b: Vector2 = xf * (cs[(i + 1) % 4] * k)
				sq.add_quad([a, b, b, a], uv, [0.0, 0.0, L, L], 0.5, Vector2.ZERO)
			sq.add_quad([xf * (cs[0] * k), xf * (cs[1] * k), xf * (cs[2] * k), xf * (cs[3] * k)], uv, [L, L, L, L], 0.5, Vector2.ZERO)
		else:
			_quad_rect(sq, xf, rect, k, top.img, null, clampf(H * 0.4, 0.15, 3.0), 0.0, 0.5)
	if kind == "box":
		for w in m.walls:
			var a := xf * (Vector2(w.a[0], w.a[1]) * k)
			var b := xf * (Vector2(w.b[0], w.b[1]) * k)
			var n := xf.basis_xform(Vector2(w.n[0], w.n[1])).normalized()
			var q := _bucket(out, Band.LOW, w.img[0])
			q.add_wall(a, b, base_h, base_h + H, n, _uv(w.img))
		_quad_rect(_bucket(out, Band.HIGH, top.img[0]), xf, rect, k, top.img, null, base_h + H, 1.0)
		return
	# stacked slices, low to high
	var slices: Array = m.slices
	var n_s := slices.size()
	var prev := 0.0
	for i in n_s:
		var s: Dictionary = slices[i]
		var hi: float = float(s.h) * k
		var copies := maxi(1, ceili((hi - prev) / STEP)) if i > 0 else maxi(1, ceili(hi / STEP))
		var tiles = s.get("tiles", null)
		for c in copies:
			var h := prev + (hi - prev) * float(c + 1) / copies
			var shade := 1.0 if i == n_s - 1 and c == copies - 1 else 0.6 + 0.32 * clampf(h / maxf(H, 0.01), 0.0, 1.0)
			var band := Band.LOW if h + base_h <= LOW_TOP else (Band.MID if h + base_h <= MID_TOP else Band.HIGH)
			_quad_rect(_bucket(out, band, s.img[0]), xf, rect, k, s.img, tiles, maxf(base_h + h, 0.0), shade)
		prev = hi

static func _bucket(out: Dictionary, band: int, page: int) -> MeshQuads:
	if not out.has(band):
		out[band] = {}
	if not out[band].has(page):
		out[band][page] = MeshQuads.new()
	return out[band][page]

static func _uv(img: Array) -> Rect2:
	var tex: Texture2D = pages[img[0]]
	var sz := tex.get_size()
	return Rect2(img[1] / sz.x, img[2] / sz.y, img[3] / sz.x, img[4] / sz.y)

## A picture lying flat at height h, covering rect (model space) mapped by xf.
static func _quad_rect(q: MeshQuads, xf: Transform2D, rect: Rect2, k: float, img: Array, tiles, h: float, shade: float, kind := 0.0) -> void:
	var tex: Texture2D = pages[img[0]]
	var sz := tex.get_size()
	var px: float = img[1]
	var py: float = img[2]
	var pw: float = img[3]
	var ph: float = img[4]
	if tiles == null:
		tiles = [[0, 0, pw, ph]]
	for t in tiles:
		var tx: float = t[0]
		var ty: float = t[1]
		var tw: float = t[2]
		var th: float = t[3]
		var r := Rect2(rect.position.x + rect.size.x * tx / pw, rect.position.y + rect.size.y * ty / ph,
			rect.size.x * tw / pw, rect.size.y * th / ph)
		var uv := Rect2((px + tx) / sz.x, (py + ty) / sz.y, tw / sz.x, th / sz.y)
		q.add_flat(xf, r, k, uv, h, shade, kind)
