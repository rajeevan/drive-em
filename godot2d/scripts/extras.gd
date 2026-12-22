class_name Extras
extends Node2D
## Everything fun on the map: stars, booster pads, hearts, balloons, paint
## puddles, the car wash, ramps, animals crossing the road, animals in the
## farm and safari park, loose things to push around, and the cheeky car in
## police-chase mode.

signal fun(kind: String, pos: Vector2, data: Variant)

const STAR_COUNT := 30
const BOOST_TIME := 3.0
## How heavy the car is compared with the loose things (a cone is 1).
const CAR_MASS := 8.0
const PALETTE := [Color("3a86ff"), Color("ffffff"), Color("00b4d8"), Color("ff5da2"), Color("ffbe0b"),
	Color("2b2d42"), Color("e85d04"), Color("cfeffd")]

var world: World
var effects: Effects
var rng := RandomNumberGenerator.new()
var time := 0.0

var stars: Array = []          # {node, shadow, pos, gone, phase}
var hearts: Array = []
var balloons: Array = []
var booster_cd: Array = []
var crossers: Array = []
var wanderers: Array = []
var loose: Array = []          # pushable things: {node, pos, vel, rot, spin, hop, hop_v, r, w, awake}
var robber: Dictionary = {}
var police := false
var caught := 0
var zone := GameData.Zone.TOWN

var _in_wash := false
var _last_puddle := -1
var _airborne := false
var _brushes: Array = []
var _palette_tex: Texture2D
var _mat: ShaderMaterial
var _star_tex: Texture2D
var _heart_tex: Texture2D
var _balloon_tex: Texture2D
var _push_sound_cd := 0.0

static func billboard_texture(key: String) -> Texture2D:
	var m := Baked.info(key)
	var at := AtlasTexture.new()
	at.atlas = Baked.pages[m.img[0]]
	at.region = Rect2(m.img[1], m.img[2], m.img[3], m.img[4])
	return at

func setup(w: World, fx: Effects) -> void:
	world = w
	effects = fx
	rng.seed = 11
	_mat = Baked.material()
	var img := Image.create(PALETTE.size() * 4, 4, false, Image.FORMAT_RGBA8)
	for i in PALETTE.size():
		img.fill_rect(Rect2i(i * 4, 0, 4, 4), PALETTE[i])
	_palette_tex = ImageTexture.create_from_image(img)
	_star_tex = billboard_texture("platformer/star")
	_heart_tex = billboard_texture("platformer/heart")
	_balloon_tex = _make_balloon_texture()
	_build_ramps()
	_build_boosters()
	_build_puddles()
	if not world.car_wash.is_empty():
		_build_car_wash()
	_build_hearts()
	_build_balloons()
	_build_crossers()
	_build_wanderers()
	_build_loose()
	_build_robber()
	if world.is_run():
		_build_run()
	spawn_stars()

func _cell(i: int) -> Rect2:
	var n := float(PALETTE.size())
	return Rect2((i + 0.4) / n, 0.4, 0.2 / n, 0.2)

func _mesh(q: MeshQuads, tex: Texture2D, z: int) -> MeshInstance2D:
	var mi := MeshInstance2D.new()
	mi.mesh = q.build()
	mi.texture = tex
	mi.material = _mat
	mi.z_index = z
	add_child(mi)
	return mi

func _sprite(tex: Texture2D, world_w: float, z: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.scale = Vector2.ONE * world_w / tex.get_size().x
	s.z_index = z
	add_child(s)
	return s

func _ground_shadow(r: float) -> Sprite2D:
	var s := _sprite(CarVisual.glow_texture(), r * 2.0, World.Z_DYN_SHADOW)
	s.modulate = Color(0.05, 0.1, 0.2, 0.35)
	return s

# ------------------------------------------------------------------ stars

func spawn_stars() -> void:
	for s in stars:
		s.node.queue_free()
		s.shadow.queue_free()
		s.ring.queue_free()
		s.glow.queue_free()
	stars.clear()
	var taken := []
	for i in STAR_COUNT:
		var p := world.random_star_spot(taken)
		taken.append(p)
		var ring := _sprite(CarVisual.glow_texture(), 4.4, World.Z_DECAL)
		ring.modulate = Color(1, 0.9, 0.3, 0.55)
		ring.position = p
		var sh := _ground_shadow(1.3)
		sh.position = p
		var glow := _sprite(CarVisual.glow_texture(), 4.5, World.Z_FLOAT - 1)
		glow.modulate = Color(1, 0.85, 0.2, 0.7)
		var st := _sprite(_star_tex, 3.6, World.Z_FLOAT)
		stars.append({"node": st, "glow": glow, "shadow": sh, "ring": ring, "pos": p, "gone": false, "phase": rng.randf() * TAU})

func stars_left() -> int:
	var n := 0
	for s in stars:
		if not s.gone:
			n += 1
	return n

func star_positions() -> Array:
	var out := []
	for s in stars:
		if not s.gone:
			out.append(s.pos)
	return out

# ------------------------------------------------------------------ building

func _build_ramps() -> void:
	var half := World.RAMP_LEN * 0.5
	var w := World.ROAD_W * 0.5 - 0.5
	var steps := 10
	for r in world.ramps:
		var q := MeshQuads.new()
		var xf := World.xf_for(r.x, r.z, atan2(r.dx, r.dz))
		for k in steps:
			var a0 := -half + World.RAMP_LEN * k / steps
			var a1 := -half + World.RAMP_LEN * (k + 1) / steps
			var y0 := world.ramp_height(a0)
			var y1 := world.ramp_height(a1)
			var c := _cell(4 if k % 2 == 0 else 5)
			q.add_quad([xf * Vector2(-w, a0), xf * Vector2(w, a0), xf * Vector2(w, a1), xf * Vector2(-w, a1)], c, [y0, y0, y1, y1], 0.0, Vector2(0.95, 0))
			for sx in [-w, w]:
				var n: Vector2 = xf.basis_xform(Vector2(signf(sx), 0))
				q.add_quad([xf * Vector2(sx, a0), xf * Vector2(sx, a1), xf * Vector2(sx, a1), xf * Vector2(sx, a0)], _cell(6), [0.0, 0.0, y1, y0], 1.0, n)
		_mesh(q, _palette_tex, World.Z_LOW)

func _build_boosters() -> void:
	var sh: Shader = load("res://shaders/booster.gdshader")
	var m := ShaderMaterial.new()
	m.shader = sh
	for b in world.boosters:
		var poly := Polygon2D.new()
		var hw := (World.ROAD_W - 2.0) * 0.5
		var hl := 3.5
		m.set_shader_parameter("half_size", Vector2(hw, hl))
		poly.polygon = PackedVector2Array([Vector2(-hw, -hl), Vector2(hw, -hl), Vector2(hw, hl), Vector2(-hw, hl)])
		poly.uv = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
		poly.material = m
		poly.position = Vector2(b.x, b.z)
		poly.rotation = -atan2(b.dx, b.dz)
		poly.z_index = World.Z_DECAL
		add_child(poly)
		booster_cd.append(0.0)

func _build_puddles() -> void:
	for p in world.puddles:
		var c: Color = GameData.COLOURS[int(p.colour)]
		var blob := Polygon2D.new()
		var pts := PackedVector2Array()
		for i in 20:
			var a := TAU * i / 20.0
			var rr := 2.6 + 0.35 * sin(a * 3.0 + p.x) + 0.2 * cos(a * 5.0)
			pts.append(Vector2(cos(a) * rr, sin(a) * rr * 0.8))
		blob.polygon = pts
		blob.color = c
		blob.position = Vector2(p.x, p.z)
		blob.z_index = World.Z_DECAL
		add_child(blob)
		var shine := Polygon2D.new()
		var sp := PackedVector2Array()
		for i in 10:
			var a := TAU * i / 10.0
			sp.append(Vector2(-0.8 + cos(a) * 0.7, -0.6 + sin(a) * 0.35))
		shine.polygon = sp
		shine.color = Color(1, 1, 1, 0.45)
		blob.add_child(shine)
		for k in 6:
			var a := rng.randf() * TAU
			var d := rng.randf_range(2.9, 3.8)
			var drop := Polygon2D.new()
			drop.polygon = World._circle_poly(Vector2(cos(a) * d, sin(a) * d), rng.randf_range(0.25, 0.5), 10)
			drop.color = c
			blob.add_child(drop)

func _build_car_wash() -> void:
	var sp: Dictionary = world.car_wash
	var rot := atan2(sp.dx, sp.dz)   # own z along the road, x across it
	var xf := World.xf_for(sp.x, sp.z, rot)
	var half := World.ROAD_W * 0.5 + 1.0
	var q := MeshQuads.new()
	for side in [-half, half]:
		q.add_box(xf * Transform2D(0.0, Vector2(side, 0)), 0.6, 3.0, 0.0, 5.0, _cell(0))
	var top := MeshQuads.new()
	for k in 6:
		top.add_box(xf * Transform2D(0.0, Vector2(0, -2.5 + k)), half + 0.6, 0.5, 5.0, 5.8, _cell(1 if k % 2 == 0 else 2))
	_mesh(q, _palette_tex, World.Z_LOW)
	_mesh(top, _palette_tex, World.Z_HIGH)
	# spinning fluffy brushes either side of the lane
	for side in [-2.7, 2.7]:
		var br := Node2D.new()
		br.position = xf * Vector2(side, 0)
		add_child(br)
		var bq := MeshQuads.new()
		for k in 6:
			var a := TAU * k / 6.0
			bq.add_box(Transform2D(a, Vector2.ZERO), 0.9, 0.25, 0.6, 4.2, _cell(3))
		var mi := MeshInstance2D.new()
		mi.mesh = bq.build()
		mi.texture = _palette_tex
		mi.material = _mat
		mi.z_index = World.Z_MID
		br.add_child(mi)
		_brushes.append(br)
	for k in 9:
		var b := _sprite(_balloon_tex, rng.randf_range(1.0, 2.0), World.Z_HIGH + 1)
		b.modulate = Color(0.9, 0.98, 1.0, 0.9)
		b.set_meta("ground", xf * Vector2(rng.randf_range(-half, half), rng.randf_range(-2.5, 2.5)))
		b.set_meta("h", 6.2 + rng.randf() * 0.6)
		_brushes.append(b)

func _build_hearts() -> void:
	for p in world.heart_spots:
		var sh := _ground_shadow(1.1)
		sh.position = p
		var n := _sprite(_heart_tex, 2.4, World.Z_FLOAT)
		hearts.append({"node": n, "shadow": sh, "pos": p, "gone": false, "back": 0.0})

func _make_balloon_texture() -> Texture2D:
	var size := 64
	var img := Image.create(size, int(size * 1.2), false, Image.FORMAT_RGBA8)
	var c := Vector2(size * 0.5, size * 0.55)
	for y in img.get_height():
		for x in size:
			var d := (Vector2(x, y) - c) / Vector2(size * 0.46, size * 0.54)
			var r := d.length()
			if r < 1.0:
				var hl := clampf(1.0 - (Vector2(x, y) - c - Vector2(-size * 0.15, -size * 0.18)).length() / (size * 0.22), 0.0, 1.0)
				var shade := 0.78 + 0.22 * (1.0 - r)
				var col := Color(shade, shade, shade).lerp(Color.WHITE, hl * 0.8)
				col.a = clampf((1.0 - r) * 12.0, 0.0, 1.0)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

func _build_balloons() -> void:
	for p in world.balloon_spots:
		var c: Color = GameData.COLOURS[rng.randi() % 8]
		var line := Line2D.new()
		line.width = 0.08
		line.default_color = Color(1, 1, 1, 0.9)
		line.z_index = World.Z_FLOAT - 1
		add_child(line)
		var sh := _ground_shadow(0.9)
		sh.position = p + View.sun * 2.0
		var b := _sprite(_balloon_tex, 2.6, World.Z_FLOAT)
		b.modulate = c
		balloons.append({"node": b, "line": line, "shadow": sh, "pos": p, "colour": c, "gone": false, "back": 0.0, "phase": rng.randf() * TAU})

func _build_crossers() -> void:
	for path in world.animal_paths:
		var key: String = "cube-pets/animal-" + str(path.kind)
		var n := StackSprite.new()
		add_child(n)
		n.setup(key, 0.7)
		crossers.append({"node": n, "path": path, "t": rng.randf(), "dir": 1, "wait": rng.randf() * 3.0,
			"hop": 0.0, "hop_v": 0.0, "cool": 0.0, "flee": Vector2.ZERO, "kind": path.kind})

func _build_wanderers() -> void:
	for w in world.wanderers:
		var n := StackSprite.new()
		add_child(n)
		n.setup(w.model, float(w.scale) / 2.2)
		var home: Rect2 = w.home
		var p := Vector2(rng.randf_range(home.position.x, home.end.x), rng.randf_range(home.position.y, home.end.y))
		var kind: String = w.model.get_file().replace("animal-", "")
		wanderers.append({"node": n, "home": home, "pos": p, "target": p, "wait": rng.randf() * 4.0,
			"kind": kind, "hop": 0.0, "hop_v": 0.0, "cool": 0.0, "dance": 0.0, "heading": rng.randf() * TAU,
			"r": maxf(n.size.x, n.size.y) * 0.45})

func _build_loose() -> void:
	for p in world.pushables:
		var n := StackSprite.new()
		add_child(n)
		var k: float = float(p.s) / float(Baked.info(p.key).scale)
		n.setup(p.key, k)
		n.place(p.pos, p.rot)
		var weight: float = World.PUSH_KINDS.get(p.key, 1.0)
		loose.append({"node": n, "pos": p.pos, "vel": Vector2.ZERO, "rot": float(p.rot), "spin": 0.0,
			"hop": 0.0, "hop_v": 0.0, "r": World.push_radius(p.key, p.s), "w": weight, "key": p.key, "awake": false})

func _build_robber() -> void:
	var v := CarVisual.new()
	add_child(v)
	v.build("car:robber", -1, false)
	v.visible = false
	var phys := CarPhysics.new()
	robber = {"visual": v, "phys": phys, "x": 0.0, "z": 0.0, "heading": 0.0, "speed": 0.0,
		"ix": 3, "iz": 3, "from_ix": 3, "from_iz": 3, "laugh": 4.0}

func set_police(on: bool, car_x: float, car_z: float) -> void:
	police = on
	robber.visual.visible = on
	if on:
		_robber_place_far(car_x, car_z)

# ------------------------------------------------------------------ robber AI

func _robber_place_far(px: float, pz: float) -> void:
	var best := [0, 0]
	var best_d := -1.0
	for i in 14:
		var a := rng.randi() % World.ROADS.size()
		var b := rng.randi() % World.ROADS.size()
		var d := Vector2(World.ROADS[a] - px, World.ROADS[b] - pz).length()
		if d > best_d and d < 200.0 and d > 60.0:
			best_d = d
			best = [a, b]
	if best_d < 0:
		best = [0, 0]
	robber.from_ix = best[0]
	robber.from_iz = best[1]
	robber.x = World.ROADS[best[0]]
	robber.z = World.ROADS[best[1]]
	robber.ix = best[0]
	robber.iz = best[1]
	_robber_pick_next(px, pz)

func _robber_pick_next(px: float, pz: float) -> void:
	var n := World.ROADS.size()
	var options := []
	for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
		var a: int = robber.from_ix + d[0]
		var b: int = robber.from_iz + d[1]
		if a >= 0 and a < n and b >= 0 and b < n:
			options.append([a, b])
	var no_uturn := []
	for o in options:
		if not (o[0] == robber.ix and o[1] == robber.iz):
			no_uturn.append(o)
	if no_uturn.is_empty():
		no_uturn = options
	var choice: Array = no_uturn[rng.randi() % no_uturn.size()]
	if rng.randf() < 0.65:
		var best_d := -1.0
		for o in no_uturn:
			var d := Vector2(World.ROADS[o[0]] - px, World.ROADS[o[1]] - pz).length()
			if d > best_d:
				best_d = d
				choice = o
	robber.ix = choice[0]
	robber.iz = choice[1]

func robber_lane_pos() -> Vector2:
	var h: float = robber.heading
	return Vector2(robber.x - cos(h) * 2.5, robber.z + sin(h) * 2.5)

func _update_robber(dt: float, px: float, pz: float) -> void:
	var d := Vector2(robber.x - px, robber.z - pz).length()
	var target := 6.0 if d > 90.0 else (10.0 if d > 45.0 else (15.0 if d < 20.0 else 12.5))
	robber.speed += (target - robber.speed) * minf(1.0, dt * 1.5)
	var tx: float = World.ROADS[robber.ix]
	var tz: float = World.ROADS[robber.iz]
	var dx: float = tx - robber.x
	var dz: float = tz - robber.z
	var dist := sqrt(dx * dx + dz * dz)
	if dist < robber.speed * dt + 0.01:
		robber.x = tx
		robber.z = tz
		var old := [robber.from_ix, robber.from_iz]
		robber.from_ix = robber.ix
		robber.from_iz = robber.iz
		robber.ix = old[0]
		robber.iz = old[1]
		_robber_pick_next(px, pz)
	else:
		var want := atan2(dx, dz)
		robber.heading += wrapf(want - robber.heading, -PI, PI) * minf(1.0, dt * 8.0)
		robber.x += dx / dist * robber.speed * dt
		robber.z += dz / dist * robber.speed * dt
	var phys: CarPhysics = robber.phys
	var lp := robber_lane_pos()
	phys.x = lp.x
	phys.z = lp.y
	phys.heading = robber.heading
	phys.speed = robber.speed
	robber.visual.update_visual(phys, dt)
	robber.laugh -= dt
	if robber.laugh <= 0.0:
		robber.laugh = rng.randf_range(7.0, 14.0)
		if d < 60.0:
			fun.emit("robber_laugh", lp, null)

# ------------------------------------------------------------------ update

func honk(car_x: float, car_z: float) -> void:
	for w in wanderers:
		if (w.pos as Vector2).distance_to(Vector2(car_x, car_z)) < 30.0:
			w.dance = 2.5
	for c in crossers:
		if (c.node as Node2D).position.distance_to(Vector2(car_x, car_z)) < 25.0:
			c.hop_v = 5.0

func update(dt: float, car: CarPhysics) -> void:
	time += dt
	var cx := car.x
	var cz := car.z
	var cp := Vector2(cx, cz)
	var up := View.upright()

	var z := world.zone_at(cx, cz)
	if z != zone:
		zone = z
		fun.emit("zone", cp, z)

	# stars: bob up and down and spin round (squeezing the picture looks like turning)
	for s in stars:
		if s.gone:
			continue
		var st: Sprite2D = s.node
		var h := 1.4 + 0.35 * sin(time * 3.0 + s.phase)
		st.position = View.lifted(s.pos, h)
		st.rotation = up
		var spin := cos(time * 2.0 + s.phase)
		st.scale = View.upright_scale(Vector2(absf(spin) * 0.85 + 0.15, 1.0) * 3.6 / _star_tex.get_size().x)
		st.modulate = Color(1.15, 1.1, 0.9) if spin > 0.0 else Color(0.95, 0.8, 0.4)
		s.glow.position = st.position
		s.glow.scale = Vector2.ONE * (4.5 + 0.5 * sin(time * 5.0 + s.phase)) / 64.0
		if cp.distance_to(s.pos) < 3.4 and car.hop < 2.5:
			s.gone = true
			st.visible = false
			s.shadow.visible = false
			s.ring.visible = false
			s.glow.visible = false
			effects.sparkle(s.pos)
			fun.emit("star", s.pos, stars_left())
	if stars_left() == 0:
		fun.emit("all_stars", cp, null)
		spawn_stars()

	# boosters
	for i in world.boosters.size():
		if booster_cd[i] > 0.0:
			booster_cd[i] -= dt
			continue
		var b: Dictionary = world.boosters[i]
		if cp.distance_to(Vector2(b.x, b.z)) < 4.0 and car.speed > 1.0:
			car.boost_time = BOOST_TIME
			booster_cd[i] = 1.5
			fun.emit("boost", cp, null)

	# hearts
	for hh in hearts:
		var n: Sprite2D = hh.node
		if hh.gone:
			if time > hh.back:
				hh.gone = false
				n.visible = true
				hh.shadow.visible = true
			continue
		var beat := 1.0 + 0.1 * maxf(0.0, sin(time * 7.0))
		n.position = View.lifted(hh.pos, 1.5 + 0.3 * sin(time * 2.5 + hh.pos.x))
		n.rotation = up + 0.15 * sin(time * 1.8 + hh.pos.y)
		n.scale = View.upright_scale(Vector2.ONE * 2.4 * beat / _heart_tex.get_size().x)
		if cp.distance_to(hh.pos) < 3.2:
			hh.gone = true
			hh.back = time + 40.0
			n.visible = false
			hh.shadow.visible = false
			effects.hearts(hh.pos)
			fun.emit("heart", hh.pos, null)

	# balloons
	for b in balloons:
		var n: Sprite2D = b.node
		var line: Line2D = b.line
		if b.gone:
			if time > b.back:
				b.gone = false
				n.visible = true
				line.visible = true
				b.shadow.visible = true
			continue
		var h := 4.2 + 0.4 * sin(time * 1.6 + b.phase)
		var sway := Vector2(cos(up), sin(up)) * 0.3 * sin(time * 1.1 + b.phase)
		n.position = View.lifted(b.pos + sway, h)
		n.rotation = up + 0.08 * sin(time * 1.1 + b.phase)
		n.scale = View.upright_scale(Vector2.ONE * 2.6 / _balloon_tex.get_size().x)
		line.points = PackedVector2Array([b.pos, View.lifted(b.pos + sway * 0.5, h * 0.5), View.lifted(b.pos + sway, h - 1.4)])
		if cp.distance_to(b.pos) < 2.8:
			b.gone = true
			b.back = time + 30.0
			n.visible = false
			line.visible = false
			b.shadow.visible = false
			effects.pop(b.pos, h, b.colour)
			fun.emit("balloon", b.pos, b.colour)

	# paint puddles
	var on_puddle := -1
	for i in world.puddles.size():
		var p: Dictionary = world.puddles[i]
		if cp.distance_to(Vector2(p.x, p.z)) < 3.0:
			on_puddle = i
	if on_puddle >= 0 and on_puddle != _last_puddle and car.hop < 0.3:
		var pd: Dictionary = world.puddles[on_puddle]
		effects.splash(cp, GameData.COLOURS[int(pd.colour)])
		fun.emit("paint", cp, int(pd.colour))
	_last_puddle = on_puddle

	# car wash
	for br in _brushes:
		if br is Sprite2D:
			br.position = View.lifted(br.get_meta("ground"), br.get_meta("h") + 0.2 * sin(time * 2.0 + br.get_meta("h") * 5.0))
		else:
			br.rotation += dt * 8.0
	var w: Dictionary = world.car_wash
	var in_wash := false
	if not w.is_empty():
		var along: float = (cx - w.x) * w.dx + (cz - w.z) * w.dz
		var across: float = (cx - w.x) * w.dz + (cz - w.z) * w.dx
		in_wash = absf(along) < 3.0 and absf(across) < World.ROAD_W * 0.5
	if in_wash and not _in_wash:
		effects.bubbles(cp)
		fun.emit("wash", cp, null)
	_in_wash = in_wash

	# ramps: ride up the hump, fly off the top
	var ramp_y := 0.0
	var on_ramp := false
	for r in world.ramps:
		var a: float = (cx - r.x) * r.dx + (cz - r.z) * r.dz
		var c: float = (cx - r.x) * r.dz + (cz - r.z) * r.dx
		if absf(a) < World.RAMP_LEN * 0.5 and absf(c) < World.ROAD_W * 0.5:
			on_ramp = true
			ramp_y = world.ramp_height(a)
			var v_along: float = car.speed * (sin(car.heading) * r.dx + cos(car.heading) * r.dz)
			var going_out: bool = (a > 0.0 and v_along > 0.0) or (a < 0.0 and v_along < 0.0)
			if going_out and absf(a) < 1.2 and absf(car.speed) > 6.0 and not _airborne:
				car.launch(3.0 + absf(car.speed) * 0.5)
				_airborne = true
				fun.emit("ramp", cp, null)
	if on_ramp and not _airborne and car.hop < ramp_y:
		car.ride_on(ramp_y)
	if _airborne and car.hop <= 0.01:
		_airborne = false
		effects.confetti(cp)
		fun.emit("land", cp, null)

	_update_crossers(dt, car)
	_update_wanderers(dt, car)
	_update_loose(dt, car)
	if world.is_run():
		_update_run(dt, car)

	if police:
		_update_robber(dt, cx, cz)
		var rp := robber_lane_pos()
		if rp.distance_to(cp) < 4.8:
			caught += 1
			effects.confetti(rp, 110)
			fun.emit("caught", rp, caught)
			_robber_place_far(cx, cz)

func _update_crossers(dt: float, car: CarPhysics) -> void:
	var cp := Vector2(car.x, car.z)
	for a in crossers:
		var path: Dictionary = a.path
		var walking := false
		if a.wait > 0.0:
			a.wait -= dt
		else:
			walking = true
			a.t += a.dir * dt * 0.08
			if a.t > 1.0:
				a.t = 1.0; a.dir = -1; a.wait = rng.randf_range(2.0, 7.0)
			elif a.t < 0.0:
				a.t = 0.0; a.dir = 1; a.wait = rng.randf_range(2.0, 7.0)
		var base: Vector2 = path.a.lerp(path.b, a.t)
		var pos: Vector2 = base + a.flee
		if a.cool > 0.0:
			a.cool -= dt
		var d := pos.distance_to(cp)
		if d < 8.0 and absf(car.speed) > 2.0 and a.cool <= 0.0:
			a.hop_v = 6.0
			a.cool = 2.5
			fun.emit("animal", pos, a.kind)
		if d < 4.0:
			var away := (pos - cp) / maxf(d, 0.1)
			a.flee += away * dt * 10.0
		else:
			a.flee *= (1.0 - dt * 0.5)
		_hop(a, dt)
		var n: StackSprite = a.node
		var dirv: Vector2 = (path.b - path.a) * a.dir
		var waddle := sin(time * 12.0 + path.a.x) * 0.25 if walking else 0.0
		n.place(pos, atan2(dirv.x, dirv.y) + waddle)
		n.lift = a.hop + (absf(sin(time * 12.0)) * 0.15 if walking else 0.0)

func _hop(a: Dictionary, dt: float) -> void:
	if a.hop > 0.0 or a.hop_v > 0.0:
		a.hop_v -= 20.0 * dt
		a.hop += a.hop_v * dt
		if a.hop < 0.0:
			a.hop = 0.0; a.hop_v = 0.0

func _update_wanderers(dt: float, car: CarPhysics) -> void:
	var cp := Vector2(car.x, car.z)
	for w in wanderers:
		var pos: Vector2 = w.pos
		var walking := false
		var dancing := false
		if w.dance > 0.0:
			w.dance -= dt
			dancing = true
		elif w.wait > 0.0:
			w.wait -= dt
		else:
			var to: Vector2 = w.target - pos
			if to.length() < 0.5:
				w.wait = rng.randf_range(2.0, 6.0)
				var home: Rect2 = w.home
				w.target = Vector2(rng.randf_range(home.position.x, home.end.x), rng.randf_range(home.position.y, home.end.y))
			else:
				pos += to.normalized() * minf(to.length(), dt * 2.2)
				w.heading = lerp_angle(w.heading, atan2(to.x, to.y), minf(1.0, dt * 4.0))
				walking = true
		# the car bumps into an animal: the car is gently pushed aside, the animal hops and makes its noise
		var d := pos.distance_to(cp)
		var min_d: float = car.half_w + w.r
		if d < min_d:
			var n := (cp - pos) / maxf(d, 0.01)
			car.x += n.x * (min_d - d)
			car.z += n.y * (min_d - d)
			car.speed *= 0.9
			if w.cool <= 0.0:
				w.hop_v = 6.0
				w.cool = 1.5
				w.dance = 1.5
				fun.emit("animal", pos, w.kind)
		if w.cool > 0.0:
			w.cool -= dt
		_hop(w, dt)
		w.pos = pos
		var node: StackSprite = w.node
		var wig := 0.0
		if walking:
			wig = sin(time * 9.0 + pos.x) * 0.18
		elif dancing:
			wig = sin(time * 14.0) * 0.5
		node.place(pos, w.heading + wig)
		node.lift = w.hop + (absf(sin(time * 9.0)) * 0.12 if walking else 0.0)

## Loose things: the car shoves them, they slide, spin, hop a little and
## bounce off walls. Only the ones near the car or still moving are worked on.
func _update_loose(dt: float, car: CarPhysics) -> void:
	var cp := Vector2(car.x, car.z)
	var f := Vector2(sin(car.heading), cos(car.heading))
	var cv := f * car.speed
	var ends := [cp + f * (car.half_len - car.half_w), cp - f * (car.half_len - car.half_w)]
	_push_sound_cd -= dt
	for o in loose:
		var pos: Vector2 = o.pos
		var near := pos.distance_squared_to(cp) < 100.0
		if not near and not o.awake:
			continue
		if near and car.hop < 1.2:
			for e in ends:
				var d: float = pos.distance_to(e)
				var min_d: float = car.half_w + o.r
				if d < min_d:
					var n: Vector2 = (pos - e) / maxf(d, 0.01)
					pos += n * (min_d - d)
					# a little crash between the car (heavy) and the thing (light)
					var rel: float = (cv - o.vel).dot(n)
					if rel > 0.3:
						var w: float = o.w
						var j := rel * 1.5 / (1.0 / CAR_MASS + 1.0 / w)
						o.vel = o.vel + n * j / w + cv * 0.15
						o.spin += rng.randf_range(-5.0, 5.0) * rel / (w * 4.0)
						o.hop_v = maxf(o.hop_v, minf(rel * 0.45, 6.0) / sqrt(w))
						car.speed -= f.dot(n) * j / CAR_MASS
						o.awake = true
						if _push_sound_cd <= 0.0:
							_push_sound_cd = 0.15
							fun.emit("push", pos, {"key": o.key, "speed": rel})
		if o.awake:
			pos += o.vel * dt
			o.vel *= exp(-2.2 * dt)
			o.rot += o.spin * dt
			o.spin *= exp(-2.5 * dt)
			for c in world.nearby(pos.x, pos.y):
				var p: Vector2 = c.penetration(pos.x, pos.y, o.r)
				if p != Vector2.ZERO:
					pos += p
					var n := p.normalized()
					var vn: float = o.vel.dot(n)
					if vn < 0.0:
						o.vel -= n * vn * 1.6
			var e2: float = World.HALF - o.r - 0.5
			pos = pos.clamp(Vector2(-e2, -e2), Vector2(e2, e2))
			# squashed between the car and a wall: the car stops at it instead of going through
			if near:
				for e in ends:
					var d2: float = pos.distance_to(e)
					var md: float = car.half_w + o.r
					if d2 < md - 0.05:
						var n2: Vector2 = (e - pos) / maxf(d2, 0.01)
						if o.w < 1.5:
							# light things squirt out sideways instead of blocking the car
							var side := Vector2(-f.y, f.x)
							var sgn := 1.0 if (pos - e).dot(side) >= 0.0 else -1.0
							pos += side * sgn * (md - d2)
							o.vel = o.vel + side * sgn * maxf(absf(car.speed), 2.0) * 0.6
						else:
							car.x += n2.x * (md - d2)
							car.z += n2.y * (md - d2)
							var into := f.dot(-n2) * car.speed
							if into > 0.0:
								car.speed *= 0.6
			_hop(o, dt)
			if o.vel.length_squared() < 0.01 and absf(o.spin) < 0.05 and o.hop <= 0.0:
				o.vel = Vector2.ZERO
				o.spin = 0.0
				o.awake = false
		o.pos = pos
		var node: StackSprite = o.node
		node.place(pos, o.rot)
		node.lift = o.hop

# ------------------------------------------------------------------ run maps (safari / jungle)

var laps := 0
var _armed := false
var _in_puddle := -1
var _puddle_nodes: Array = []
var _pile_nodes: Array = []
var rival: Dictionary = {}
const LEAF_COLOURS := [Color("e07a1f"), Color("f2b134"), Color("c8452c"), Color("9b5b2a"), Color("8bb33a"), Color("d9a23d")]

func _build_run() -> void:
	var water_sh: Shader = load("res://shaders/water.gdshader")
	for pd in world.splash_puddles:
		var m := ShaderMaterial.new()
		m.shader = water_sh
		if pd.mud:
			m.set_shader_parameter("deep", Color(0.36, 0.23, 0.12))
			m.set_shader_parameter("shallow", Color(0.52, 0.36, 0.2))
		else:
			m.set_shader_parameter("deep", Color(0.25, 0.5, 0.65))
			m.set_shader_parameter("shallow", Color(0.5, 0.75, 0.85))
		var blob := Polygon2D.new()
		var pts := PackedVector2Array()
		var dir: Vector2 = pd.dir
		var n := Vector2(-dir.y, dir.x)
		for i in 22:
			var a := TAU * i / 22.0
			var rr: float = pd.r * (1.0 + 0.18 * sin(a * 3.0 + pd.p.x) + 0.1 * cos(a * 5.0 + pd.p.y))
			pts.append(pd.p + dir * cos(a) * rr * 1.3 + n * sin(a) * rr * 0.8)
		blob.polygon = pts
		blob.material = m
		blob.z_index = World.Z_DECAL
		add_child(blob)
		_puddle_nodes.append(blob)
		if not pd.mud and world.map_id == "jungle" and rng.randf() < 0.5:
			var lily := StackSprite.new()
			add_child(lily)
			lily.setup("nature/lily_large", 0.5, World.Z_DECAL + 1, false)
			lily.place(pd.p + n * pd.r * 0.4, rng.randf() * TAU)
	# scattered fallen leaves along the track, and big piles to drive through
	var layer := LeafLayer.new()
	layer.z_index = World.Z_DECAL
	add_child(layer)
	var n_loose := 700 if world.map_id == "jungle" else 380
	for i in n_loose:
		var pts: PackedVector2Array = world.paths[rng.randi() % world.paths.size()]
		var p: Vector2 = pts[rng.randi() % pts.size()] + Vector2(rng.randf_range(-7, 7), rng.randf_range(-7, 7))
		layer.leaves.append([p, rng.randf() * TAU, rng.randf_range(0.35, 0.6), LEAF_COLOURS[rng.randi() % LEAF_COLOURS.size()]])
	layer.queue_redraw()
	for pile in world.leaf_piles:
		var pl := LeafLayer.new()
		pl.z_index = World.Z_DECAL + 1
		for k in 70:
			var a := rng.randf() * TAU
			var d: float = sqrt(rng.randf()) * pile.r
			pl.leaves.append([pile.p + Vector2(cos(a), sin(a)) * d, rng.randf() * TAU, rng.randf_range(0.4, 0.65), LEAF_COLOURS[rng.randi() % LEAF_COLOURS.size()]])
		add_child(pl)
		_pile_nodes.append({"node": pl, "p": pile.p, "r": pile.r, "gone": false, "back": 0.0})
	_build_rival()

func _build_rival() -> void:
	var v := CarVisual.new()
	add_child(v)
	v.build("car:robber", -1, false)
	rival = {"visual": v, "phys": CarPhysics.new(), "route": world.run_loop, "i": 6.0, "branch": -1,
		"speed": 0.0, "heading": 0.0, "laugh": 6.0, "pos": world.run_loop[6]}

func _update_run(dt: float, car: CarPhysics) -> void:
	var cp := Vector2(car.x, car.z)
	# puddles: a big splash (only when you drive into one)
	var inside := -1
	for i in world.splash_puddles.size():
		var pd: Dictionary = world.splash_puddles[i]
		if cp.distance_to(pd.p) < pd.r + 0.6:
			inside = i
	if inside >= 0 and inside != _in_puddle and car.hop < 0.4 and absf(car.speed) > 1.0:
		var pd: Dictionary = world.splash_puddles[inside]
		var col := Color(0.45, 0.3, 0.16) if pd.mud else Color(0.6, 0.85, 1.0)
		effects.splash(cp, col)
		effects.splash(cp + Vector2(sin(car.heading), cos(car.heading)) * 1.5, col.lightened(0.2))
		car.speed *= 0.85
		fun.emit("puddle", cp, pd.mud)
	_in_puddle = inside
	# leaf piles: leaves fly everywhere
	for pile in _pile_nodes:
		if pile.gone:
			if time > pile.back:
				pile.gone = false
				pile.node.visible = true
			continue
		if cp.distance_to(pile.p) < pile.r + 1.0 and absf(car.speed) > 2.0 and car.hop < 1.0:
			pile.gone = true
			pile.back = time + 25.0
			pile.node.visible = false
			effects.leaves(pile.p, LEAF_COLOURS)
			fun.emit("leaves", pile.p, null)
	# laps: once you've been far from the finish, crossing it again counts
	var fin: Vector2 = world.finish.p
	var dfin := cp.distance_to(fin)
	if dfin > 120.0:
		_armed = true
	if _armed and dfin < world.track_w * 0.5 + 2.0:
		_armed = false
		laps += 1
		effects.confetti(cp, 120)
		fun.emit("lap", cp, laps)
	_update_rival(dt, car)

## The friendly racer: follows the track, sometimes takes a branch, and
## waits a little for you if you're far behind.
func _update_rival(dt: float, car: CarPhysics) -> void:
	var r := rival
	var cp := Vector2(car.x, car.z)
	var d: float = (r.pos as Vector2).distance_to(cp)
	var target := (8.0 if d > 80.0 else (15.5 if d < 30.0 else 13.0)) * car.speed_scale
	r.speed += (target - r.speed) * minf(1.0, dt * 1.2)
	var route: PackedVector2Array = r.route
	var move: float = r.speed * dt
	while move > 0.0:
		var i := int(r.i)
		if i >= route.size() - 1:
			if r.branch >= 0:
				var b: Dictionary = world.run_branches[r.branch]
				r.route = world.run_loop
				r.i = float(b.to)
				r.branch = -1
			else:
				r.i = 0.0
			route = r.route
			continue
		var a: Vector2 = route[i]
		var bpt: Vector2 = route[i + 1]
		var seg := a.distance_to(bpt)
		var frac: float = r.i - i
		var left := seg * (1.0 - frac)
		if move < left:
			r.i += move / maxf(seg, 0.001)
			move = 0.0
		else:
			move -= left
			r.i = float(i + 1)
			# on the main loop, maybe turn off onto a branch here
			if r.branch < 0:
				for bi in world.run_branches.size():
					if world.run_branches[bi].from == i + 1 and rng.randf() < 0.5:
						r.branch = bi
						r.route = world.run_branches[bi].pts
						r.i = 0.0
						route = r.route
						break
	var i2 := int(r.i)
	var p0: Vector2 = route[mini(i2, route.size() - 1)]
	var p1: Vector2 = route[mini(i2 + 1, route.size() - 1)]
	var t := (p1 - p0).normalized() if p1 != p0 else Vector2(sin(r.heading), cos(r.heading))
	var lane := Vector2(-t.y, t.x) * 2.2
	r.pos = p0.lerp(p1, r.i - i2) + lane
	r.heading = lerp_angle(r.heading, atan2(t.x, t.y), minf(1.0, dt * 6.0))
	var phys: CarPhysics = r.phys
	phys.x = r.pos.x
	phys.z = r.pos.y
	phys.heading = r.heading
	phys.speed = r.speed
	r.visual.update_visual(phys, dt)
	# bumping into each other: a gentle nudge
	var dd: float = (r.pos as Vector2).distance_to(cp)
	if dd < 3.0:
		var n: Vector2 = (cp - r.pos) / maxf(dd, 0.01)
		car.x += n.x * (3.0 - dd) * 0.6
		car.z += n.y * (3.0 - dd) * 0.6
	r.laugh -= dt
	if r.laugh <= 0.0:
		r.laugh = rng.randf_range(6.0, 12.0)
		if d < 40.0:
			fun.emit("rival", r.pos, null)
