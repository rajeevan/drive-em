class_name Extras
extends Node3D
## Everything fun on the map: stars, booster pads, hearts, balloons, paint
## puddles, the car wash, ramps, animals crossing the road, animals in the
## farm and safari park, and the cheeky car in police-chase mode.

signal fun(kind: String, pos: Vector3, data: Variant)
signal star_index_taken(i: int)   # for playing together: tell friends which star went
signal stars_spawned               # a fresh set of stars is out

const STAR_COUNT := 30
const BOOST_TIME := 3.0
const PICK_R := 5.5    # drive close to a star to get it, no need to hit it
const MAGNET_R := 9.0  # stars this close drift toward the car
const GHOST_H := 2.7   # the Ghost Town's floating ghosts hover a bit higher than stars

var world: World
var effects: Effects
var rng := RandomNumberGenerator.new()
var time := 0.0

var stars: Array = []          # {node, pos: Vector2, gone}
var stars_on := true
var hearts: Array = []         # {node, pos, gone, back}
var balloons: Array = []       # {node, pos, colour, gone, back, mat}
var booster_cd: Array = []
var crossers: Array = []       # {node, anim, path, t, dir, wait, hop, hop_v, cool, flee: Vector2}
var wanderers: Array = []      # {node, anim, home, target, wait, scale, kind, hop, hop_v, cool, pos}
var robber: Dictionary = {}
var police := false
var caught := 0
var zone := GameData.Zone.TOWN

var _in_wash := false
var _last_puddle := -1
var _airborne := false
var _brushes: Array = []

func setup(w: World, fx: Effects) -> void:
	world = w
	effects = fx
	rng.seed = 11
	_build_ramps()
	_build_boosters()
	_build_puddles()
	if not world.car_wash.is_empty():
		_build_car_wash()
	_build_hearts()
	_build_balloons()
	_build_crossers()
	_build_wanderers()
	_build_robber()
	_build_loose()
	if world.is_run():
		_build_run()
	if world.map_id == "ghost":
		_build_ghost_bats()
	if world.map_id != "race":   # the race track has its own stars along the track
		spawn_stars()

# ------------------------------------------------------------------ building

func _model(path: String, s: float) -> Node3D:
	var n: Node3D = world.scene(path).instantiate()
	n.scale = Vector3.ONE * s
	add_child(n)
	return n

func _mat(c: Color, emission := 0.0, rough := 0.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m

## Playing together as a friend (not the host): the host puts the stars out.
var wait_for_host := false

func spawn_stars(spots: Array = []) -> void:
	for s in stars:
		s.node.queue_free()
	stars.clear()
	var taken := []
	for i in (spots.size() if not spots.is_empty() else STAR_COUNT):
		var gone := false
		var p: Vector2
		if spots.is_empty():
			p = world.random_star_spot(taken)
		elif spots[i] is Vector3:
			p = Vector2(spots[i].x, spots[i].y)
			gone = spots[i].z > 0.5
		else:
			p = spots[i]
		taken.append(p)
		var holder := Node3D.new()
		holder.position = Vector3(p.x, world.ground_y(p.x, p.y), p.y)
		add_child(holder)
		# a flat star that always faces the camera, floating above the ground (no ground
		# disc or shadow, so nothing flickers on the road underneath)
		var st := Sprite3D.new()
		var ghostly := world.map_id == "ghost"
		st.texture = FlatArt.ghost() if ghostly else FlatArt.star()
		st.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		st.shaded = false
		st.pixel_size = 4.4 / 192.0 if ghostly else 3.6 / 128.0
		st.position.y = GHOST_H if ghostly else 1.9
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		st.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		holder.add_child(st)
		stars.append({"node": holder, "star": st, "pos": p, "gone": gone, "phase": rng.randf() * TAU, "h": st.position.y})
		holder.visible = not gone
	stars_spawned.emit()

## Where every star is (taken or not), to send to friends.
func all_star_spots() -> Array:
	var out := []
	for s in stars:
		out.append(s.pos)
	return out

## A friend took this star: it goes, without a reward here.
func take_star(i: int) -> void:
	if i >= 0 and i < stars.size() and not stars[i].gone:
		stars[i].gone = true
		stars[i].node.visible = false
		effects.sparkle(Vector3(stars[i].pos.x, 0, stars[i].pos.y))

## Maths mode hides the stars (the answers float on the map instead).
func set_stars_on(on: bool) -> void:
	stars_on = on
	for s in stars:
		s.node.visible = on and not s.gone

func stars_left() -> int:
	var n := 0
	for s in stars:
		if not s.gone:
			n += 1
	return n

func star_positions() -> Array:
	var out := []
	for s in stars:
		if not s.gone and stars_on:
			out.append(s.pos)
	return out

func _build_ramps() -> void:
	for r in world.ramps:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var half := World.RAMP_LEN * 0.5
		var w := World.ROAD_W * 0.5 - 0.5
		var steps := 10
		var yel := Color("ffbe0b")
		var dark := Color("2b2d42")
		var side := Color("e85d04")
		for k in steps:
			var a0 := -half + World.RAMP_LEN * k / steps
			var a1 := -half + World.RAMP_LEN * (k + 1) / steps
			var y0 := world.ramp_height(a0) + 0.03
			var y1 := world.ramp_height(a1) + 0.03
			var c := yel if k % 2 == 0 else dark
			_quad3(st, Vector3(-w, y0, a0), Vector3(-w, y1, a1), Vector3(w, y1, a1), Vector3(w, y0, a0), c)
			for sx in [-w, w]:
				_quad3(st, Vector3(sx, 0, a0), Vector3(sx, 0, a1), Vector3(sx, y1, a1), Vector3(sx, y0, a0), side)
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.6
		mi.material_override = m
		mi.position = Vector3(r.x, 0, r.z)
		mi.rotation.y = atan2(r.dx, r.dz)
		add_child(mi)

func _quad3(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_color(col)
		st.add_vertex(v)

func _build_boosters() -> void:
	var sh: Shader = load("res://shaders/booster.gdshader")
	for b in world.boosters:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(World.ROAD_W - 2.0, 7.0)
		mi.mesh = pm
		var m := ShaderMaterial.new()
		m.shader = sh
		mi.material_override = m
		mi.position = Vector3(b.x, 0.05, b.z)
		# arrows point along the road (both ways are fine for a booster, pick +)
		mi.rotation.y = atan2(b.dx, b.dz)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		booster_cd.append(0.0)

func _build_puddles() -> void:
	for p in world.puddles:
		var c: Color = GameData.COLOURS[p.colour]
		var m := _mat(c, 0.15, 0.05)
		m.metallic_specular = 1.0
		var blob := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 2.6; cm.bottom_radius = 2.7; cm.height = 0.08; cm.radial_segments = 24
		blob.mesh = cm
		blob.material_override = m
		blob.scale = Vector3(1.0, 1.0, 0.8)
		blob.position = Vector3(p.x, 0.04, p.z)
		blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(blob)
		for k in 6:
			var a := rng.randf() * TAU
			var d := rng.randf_range(2.8, 3.8)
			var drop := MeshInstance3D.new()
			var dm := CylinderMesh.new()
			var rr := rng.randf_range(0.25, 0.55)
			dm.top_radius = rr; dm.bottom_radius = rr; dm.height = 0.06; dm.radial_segments = 10
			drop.mesh = dm
			drop.material_override = m
			drop.position = Vector3(p.x + cos(a) * d, 0.04, p.z + sin(a) * d)
			add_child(drop)
		# a paint pot on the kerb
		var pot := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.5; pc.bottom_radius = 0.45; pc.height = 0.9
		pot.mesh = pc
		pot.material_override = _mat(c, 0.1, 0.4)
		pot.position = Vector3(p.x + 3.4, 0.45, p.z - 2.0)
		pot.rotation.z = 1.2
		add_child(pot)

func _build_car_wash() -> void:
	var sp: Dictionary = world.car_wash
	var root := Node3D.new()
	root.position = Vector3(sp.x, 0, sp.z)
	root.rotation.y = atan2(sp.dx, sp.dz)   # local Z along the road, X across it
	add_child(root)
	var half := World.ROAD_W * 0.5 + 1.0
	var blue := _mat(Color("3a86ff"), 0.0, 0.4)
	for side in [-half, half]:
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.2, 5.0, 6.0)
		post.mesh = bm
		post.material_override = blue
		post.position = Vector3(side, 2.5, 0)
		root.add_child(post)
	for k in 6:
		var stripe := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(half * 2.0 + 1.2, 0.8, 1.0)
		stripe.mesh = bm2
		stripe.material_override = _mat(Color.WHITE if k % 2 == 0 else Color("00b4d8"))
		stripe.position = Vector3(0, 5.4, -2.5 + k)
		root.add_child(stripe)
	# a big sign with bubbles on the roof
	for k in 9:
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(0.5, 1.0); sm.height = sm.radius * 2.0
		b.mesh = sm
		var bmat := _mat(Color(0.88, 0.98, 1.0), 0.15, 0.05)
		bmat.rim_enabled = true
		b.material_override = bmat
		b.position = Vector3(rng.randf_range(-half, half), 6.2 + rng.randf() * 0.6, rng.randf_range(-2.5, 2.5))
		root.add_child(b)
	# spinning fluffy brushes either side of the lane
	for side in [-2.7, 2.7]:
		var br := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.9; cm.bottom_radius = 0.9; cm.height = 3.2; cm.radial_segments = 12
		br.mesh = cm
		br.material_override = _mat(Color("ff5da2"), 0.05, 0.9)
		br.position = Vector3(side, 2.4, 0)
		root.add_child(br)
		_brushes.append(br)
	# sparkly water drips
	var drip := CPUParticles3D.new()
	var dm := SphereMesh.new()
	dm.radius = 0.12; dm.height = 0.24
	var dmat := _mat(Color(0.6, 0.9, 1.0), 0.3, 0.05)
	dm.material = dmat
	drip.mesh = dm
	drip.amount = 40
	drip.lifetime = 0.9
	drip.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drip.emission_box_extents = Vector3(half - 1.0, 0.1, 2.5)
	drip.direction = Vector3.DOWN
	drip.initial_velocity_min = 1.0
	drip.initial_velocity_max = 2.0
	drip.position = Vector3(0, 5.0, 0)
	root.add_child(drip)

func _build_hearts() -> void:
	var m := _mat(Color("ff4d6d"), 0.4, 0.25)
	for p in world.heart_spots:
		var n := _model("platformer/heart", 5.5)
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = m
		n.position = Vector3(p.x, 1.2, p.y)
		hearts.append({"node": n, "pos": p, "gone": false, "back": 0.0})

func _build_balloons() -> void:
	var string_mat := _mat(Color(0.95, 0.95, 0.95))
	for p in world.balloon_spots:
		var root := Node3D.new()
		root.position = Vector3(p.x, 0, p.y)
		add_child(root)
		var c: Color = GameData.COLOURS[rng.randi() % 8]
		if world.map_id == "ghost":
			c = [Color("ff7a1a"), Color("8a4fd6"), Color("7ed321"), Color("ff7a1a")][rng.randi() % 4]
		var m := _mat(c, 0.1, 0.12)
		m.rim_enabled = true
		m.rim = 0.6
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.3; sm.height = 3.0
		b.mesh = sm
		b.material_override = m
		b.position.y = 4.2
		root.add_child(b)
		var knot := MeshInstance3D.new()
		var km := CylinderMesh.new()
		km.top_radius = 0.05; km.bottom_radius = 0.25; km.height = 0.35
		knot.mesh = km
		knot.material_override = m
		knot.position.y = 2.65
		root.add_child(knot)
		var s := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.03; cm.bottom_radius = 0.03; cm.height = 2.5
		s.mesh = cm
		s.material_override = string_mat
		s.position.y = 1.25
		root.add_child(s)
		balloons.append({"node": root, "pos": p, "colour": c, "mat": m, "gone": false, "back": 0.0, "phase": rng.randf() * TAU})

func _animal(path: String, s: float) -> Array:
	var n := _model(path, s)
	var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		for a in ["walk", "run", "idle", "dance", "eat", "gesture-positive"]:
			if ap.has_animation(a):
				ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR if a in ["walk", "run", "idle", "dance"] else Animation.LOOP_NONE
	return [n, ap]

func _play(ap: AnimationPlayer, a: String) -> void:
	if ap != null and ap.current_animation != a and ap.has_animation(a):
		ap.play(a, 0.2)

func _build_crossers() -> void:
	for path in world.animal_paths:
		var model := "cube-pets/animal-" + str(path.kind)
		var na := _animal(model, 1.4)
		crossers.append({"node": na[0], "anim": na[1], "path": path, "t": rng.randf(), "dir": 1, "wait": rng.randf() * 3.0,
			"hop": 0.0, "hop_v": 0.0, "cool": 0.0, "flee": Vector2.ZERO, "kind": path.kind})

func _build_wanderers() -> void:
	for w in world.wanderers:
		var na := _animal(w.model, w.scale)
		var home: Rect2 = w.home
		var p := Vector2(rng.randf_range(home.position.x, home.end.x), rng.randf_range(home.position.y, home.end.y))
		var kind: String = w.model.get_file().replace("animal-", "")
		wanderers.append({"node": na[0], "anim": na[1], "home": home, "pos": p, "target": p, "wait": rng.randf() * 4.0,
			"kind": kind, "hop": 0.0, "hop_v": 0.0, "cool": 0.0, "dance": 0.0, "heading": rng.randf() * TAU})

func _build_robber() -> void:
	var v := CarVisual.new()
	add_child(v)
	v.build({"model": GameData.ROBBER_MODEL, "paint": false}, -1)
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
	var pp := world.unwarp(Vector2(px, pz))
	px = pp.x
	pz = pp.y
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
	var pick: Array = no_uturn[rng.randi() % no_uturn.size()]
	if rng.randf() < 0.65:
		var best_d := -1.0
		for o in no_uturn:
			var d := Vector2(World.ROADS[o[0]] - px, World.ROADS[o[1]] - pz).length()
			if d > best_d:
				best_d = d
				pick = o
	robber.ix = pick[0]
	robber.iz = pick[1]

## Where the robber is (it drives on the grid; this is in the bent world).
func robber_lane_pos() -> Vector2:
	var h: float = robber.heading
	return world.warp(Vector2(robber.x - cos(h) * 2.5, robber.z + sin(h) * 2.5))

func _update_robber(dt: float, px: float, pz: float) -> void:
	var pp := world.unwarp(Vector2(px, pz))
	px = pp.x
	pz = pp.y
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
	var wd := world.warp_dir(Vector2(robber.x, robber.z), Vector2(sin(robber.heading), cos(robber.heading)))
	phys.heading = atan2(wd.x, wd.y)
	phys.hop = world.ground_y(lp.x, lp.y)
	phys.speed = robber.speed
	phys.wheel_spin += robber.speed * dt / 0.48
	robber.visual.update_visual(phys, dt)
	robber.laugh -= dt
	if robber.laugh <= 0.0:
		robber.laugh = rng.randf_range(7.0, 14.0)
		if d < 60.0:
			fun.emit("robber_laugh", Vector3(lp.x, 0, lp.y), null)

# ------------------------------------------------------------------ update

func honk(car_x: float, car_z: float) -> void:
	# animals nearby have a little dance when you honk
	for w in wanderers:
		if (w.pos as Vector2).distance_to(Vector2(car_x, car_z)) < 30.0:
			w.dance = 2.5
	for c in crossers:
		if (c.node as Node3D).position.distance_to(Vector3(car_x, 0, car_z)) < 25.0:
			c.hop_v = 5.0

func update(dt: float, car: CarPhysics) -> void:
	time += dt
	var cx := car.x
	var cz := car.z
	var cp := Vector2(cx, cz)

	var z := world.zone_at(cx, cz)
	if z != zone:
		zone = z
		fun.emit("zone", Vector3(cx, 0, cz), z)

	_update_ghosts(dt, cp)

	# stars
	for si in stars.size():
		var s: Dictionary = stars[si]
		if s.gone or not stars_on:
			continue
		var st: Sprite3D = s.star
		# bob up and down and gently pulse
		st.position.y = float(s.h) + 0.35 * sin(time * 3.0 + s.phase)
		st.scale = Vector3.ONE * (1.0 + 0.07 * sin(time * 5.0 + s.phase))
		# close by is enough: the star floats toward the car, then pops
		var sd := cp.distance_to(s.pos)
		if sd < MAGNET_R and car.hop < 2.5:
			var pull := 1.0 - sd / MAGNET_R
			st.position.x = (cp.x - s.pos.x) * pull * 0.6
			st.position.z = (cp.y - s.pos.y) * pull * 0.6
		else:
			st.position.x = 0.0
			st.position.z = 0.0
		if sd < PICK_R and car.hop < 2.5:
			s.gone = true
			s.node.visible = false
			if world.map_id == "ghost":
				_ghost_down(Vector3(s.pos.x, 0, s.pos.y) + Vector3(st.position.x, st.position.y, st.position.z), s.pos)
				effects.sparkle(Vector3(s.pos.x, 0, s.pos.y), Color(0.75, 0.55, 1.0))
			else:
				effects.sparkle(Vector3(s.pos.x, 0, s.pos.y))
			fun.emit("star", Vector3(s.pos.x, 0, s.pos.y), stars_left())
			star_index_taken.emit(si)
	if stars_on and stars_left() == 0 and not stars.is_empty():
		fun.emit("all_stars", Vector3(cx, 0, cz), null)
		if wait_for_host:
			for s in stars:
				s.node.queue_free()
			stars.clear()
		else:
			spawn_stars()

	# boosters
	for i in world.boosters.size():
		if booster_cd[i] > 0.0:
			booster_cd[i] -= dt
			continue
		var b: Dictionary = world.boosters[i]
		if cp.distance_to(Vector2(b.x, b.z)) < 5.0 and car.speed > 1.0:
			car.boost_time = BOOST_TIME
			booster_cd[i] = 1.5
			fun.emit("boost", Vector3(cx, 0, cz), null)

	# hearts
	for h in hearts:
		var n: Node3D = h.node
		if h.gone:
			if time > h.back:
				h.gone = false
				n.visible = true
			continue
		n.rotation = Vector3(-0.8, time * 1.8, 0.0)
		n.position.y = 1.2 + 0.3 * sin(time * 2.5 + h.pos.x)
		var beat := 1.0 + 0.08 * maxf(0.0, sin(time * 7.0))
		n.scale = Vector3.ONE * 5.5 * beat
		if cp.distance_to(h.pos) < 5.0:
			h.gone = true
			h.back = time + 40.0
			n.visible = false
			effects.hearts(Vector3(h.pos.x, 0, h.pos.y))
			fun.emit("heart", Vector3(h.pos.x, 0, h.pos.y), null)

	# balloons
	for b in balloons:
		var n: Node3D = b.node
		if b.gone:
			if time > b.back:
				b.gone = false
				n.visible = true
			continue
		n.position.y = 0.4 * sin(time * 1.6 + b.phase)
		n.rotation.z = 0.06 * sin(time * 1.1 + b.phase)
		if cp.distance_to(b.pos) < 4.6:
			b.gone = true
			b.back = time + 30.0
			n.visible = false
			effects.pop(Vector3(b.pos.x, 4.2, b.pos.y), b.colour)
			fun.emit("balloon", Vector3(b.pos.x, 4, b.pos.y), b.colour)

	# paint puddles
	var on_puddle := -1
	for i in world.puddles.size():
		var p: Dictionary = world.puddles[i]
		if cp.distance_to(Vector2(p.x, p.z)) < 3.0:
			on_puddle = i
	if on_puddle >= 0 and on_puddle != _last_puddle and car.hop < 0.3:
		var pd: Dictionary = world.puddles[on_puddle]
		effects.splash(Vector3(cx, 0, cz), GameData.COLOURS[pd.colour])
		fun.emit("paint", Vector3(cx, 0, cz), pd.colour)
	_last_puddle = on_puddle

	# car wash
	for br in _brushes:
		br.rotation.y += dt * 8.0
	var w: Dictionary = world.car_wash
	var in_wash := false
	if not w.is_empty():
		var along: float = (cx - w.x) * w.dx + (cz - w.z) * w.dz
		var across: float = (cx - w.x) * w.dz + (cz - w.z) * w.dx
		in_wash = absf(along) < 3.0 and absf(across) < World.ROAD_W * 0.5
	if in_wash and not _in_wash:
		effects.bubbles(Vector3(cx, 0, cz))
		fun.emit("wash", Vector3(cx, 0, cz), null)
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
				car.launch(2.5 + absf(car.speed) * 0.42)
				_airborne = true
				fun.emit("ramp", Vector3(cx, 0, cz), null)
	if on_ramp and not _airborne and car.hop < ramp_y:
		car.ride_on(ramp_y)
	# road hills: the car follows the ground up and down and tips with the slope
	var gy := world.ground_y(cx, cz)
	car.ground_h = gy
	var fw := Vector2(sin(car.heading), cos(car.heading)) * 1.5
	car.ground_slope = (world.ground_y(cx + fw.x, cz + fw.y) - world.ground_y(cx - fw.x, cz - fw.y)) / 3.0
	if not on_ramp and not _airborne:
		if car.hop < gy or (gy > 0.0 and car.hop < gy + 0.25 and car.hop_vel <= 0.5):
			car.ride_on(gy)
	if _airborne and car.hop <= 0.01:
		_airborne = false
		effects.confetti(Vector3(cx, 0, cz))
		fun.emit("land", Vector3(cx, 0, cz), null)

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
			effects.confetti(Vector3(rp.x, 0, rp.y), 110)
			fun.emit("caught", Vector3(rp.x, 0, rp.y), caught)
			_robber_place_far(cx, cz)

func _update_crossers(dt: float, car: CarPhysics) -> void:
	var cp := Vector2(car.x, car.z)
	for a in crossers:
		var path: Dictionary = a.path
		if a.wait > 0.0:
			a.wait -= dt
			_play(a.anim, "idle")
		else:
			a.t += a.dir * dt * 0.08
			_play(a.anim, "walk")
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
			fun.emit("animal", Vector3(pos.x, 0, pos.y), a.kind)
		if d < 4.0:
			var away := (pos - cp) / maxf(d, 0.1)
			a.flee += away * dt * 10.0
		else:
			a.flee *= (1.0 - dt * 0.5)
		if a.hop > 0.0 or a.hop_v > 0.0:
			a.hop_v -= 20.0 * dt
			a.hop += a.hop_v * dt
			if a.hop < 0.0:
				a.hop = 0.0; a.hop_v = 0.0
		var n: Node3D = a.node
		n.position = Vector3(pos.x, a.hop, pos.y)
		var dirv: Vector2 = (path.b - path.a) * a.dir
		n.rotation.y = atan2(dirv.x, dirv.y)

func _update_wanderers(dt: float, car: CarPhysics) -> void:
	var cp := Vector2(car.x, car.z)
	for w in wanderers:
		var pos: Vector2 = w.pos
		if w.dance > 0.0:
			w.dance -= dt
			_play(w.anim, "dance")
		elif w.wait > 0.0:
			w.wait -= dt
			_play(w.anim, "eat" if int(time / 3.0 + pos.x) % 2 == 0 else "idle")
		else:
			var to: Vector2 = w.target - pos
			if to.length() < 0.5:
				w.wait = rng.randf_range(2.0, 6.0)
				var home: Rect2 = w.home
				w.target = Vector2(rng.randf_range(home.position.x, home.end.x), rng.randf_range(home.position.y, home.end.y))
			else:
				pos += to.normalized() * minf(to.length(), dt * 2.2)
				w.heading = lerp_angle(w.heading, atan2(to.x, to.y), minf(1.0, dt * 4.0))
				_play(w.anim, "walk")
		# the car bumps into an animal: both bounce, the animal hops and makes its noise
		var d := pos.distance_to(cp)
		var min_d := CarPhysics.RADIUS + 1.3
		if d < min_d:
			var n := (cp - pos) / maxf(d, 0.01)
			car.x += n.x * (min_d - d)
			car.z += n.y * (min_d - d)
			var head_on := -(sin(car.heading) * n.x + cos(car.heading) * n.y) * signf(car.speed)
			if head_on > 0.3 and absf(car.speed) > 2.0:
				car.speed = -car.speed * 0.4
				car.wobble = 1.0
			if w.cool <= 0.0:
				w.hop_v = 6.0
				w.cool = 1.5
				w.dance = 1.5
				fun.emit("animal", Vector3(pos.x, 0, pos.y), w.kind)
		if w.cool > 0.0:
			w.cool -= dt
		if w.hop > 0.0 or w.hop_v > 0.0:
			w.hop_v -= 20.0 * dt
			w.hop += w.hop_v * dt
			if w.hop < 0.0:
				w.hop = 0.0; w.hop_v = 0.0
		w.pos = pos
		var node: Node3D = w.node
		node.position = Vector3(pos.x, w.hop, pos.y)
		node.rotation.y = w.heading

# ------------------------------------------------------------------ loose things

const CAR_MASS := 8.0
var loose: Array = []          # {node, pos, vel, rot, spin, hop, hop_v, r, w, awake, key}
var _push_sound_cd := 0.0

func _build_loose() -> void:
	for p in world.pushables:
		var n := _model(p.key, p.s)
		n.position = Vector3(p.pos.x, 0, p.pos.y)
		n.rotation.y = p.rot
		var weight: float = World.PUSH_KINDS.get(p.key, 1.0)
		loose.append({"node": n, "pos": p.pos, "vel": Vector2.ZERO, "rot": float(p.rot), "spin": 0.0,
			"hop": 0.0, "hop_v": 0.0, "r": world.push_radius(p.key, p.s), "w": weight, "key": p.key, "awake": false})

func _hop_l(a: Dictionary, dt: float) -> void:
	if a.hop > 0.0 or a.hop_v > 0.0:
		a.hop_v -= 20.0 * dt
		a.hop += a.hop_v * dt
		if a.hop < 0.0:
			a.hop = 0.0; a.hop_v = 0.0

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
							fun.emit("push", Vector3(pos.x, 0, pos.y), {"key": o.key, "speed": rel})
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
			if near:
				for e in ends:
					var d2: float = pos.distance_to(e)
					var md: float = car.half_w + o.r
					if d2 < md - 0.05:
						var n2: Vector2 = (e - pos) / maxf(d2, 0.01)
						if o.w < 1.5:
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
			_hop_l(o, dt)
			if o.vel.length_squared() < 0.01 and absf(o.spin) < 0.05 and o.hop <= 0.0:
				o.vel = Vector2.ZERO
				o.spin = 0.0
				o.awake = false
			o.pos = pos
			var node: Node3D = o.node
			node.position = Vector3(pos.x, o.hop, pos.y)
			node.rotation.y = o.rot
			# a little tumble while flying
			node.rotation.x = clampf(o.hop * 0.25, 0.0, 0.6) * signf(o.spin)
		else:
			o.pos = pos
			(o.node as Node3D).position = Vector3(pos.x, 0.0, pos.y)

# ------------------------------------------------------------------ run maps (safari / jungle)

var laps := 0
var _armed := false
var _in_puddle := -1
var _pile_nodes: Array = []
var rival: Dictionary = {}
const LEAF_COLOURS := [Color("c9772e"), Color("d9a54a"), Color("b24f35"), Color("8d5a33"), Color("8fa64a"), Color("c99b48")]

func _leaf_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [Vector3(0, 0, 0.5), Vector3(0.22, 0, 0.0), Vector3(0, 0, -0.5), Vector3(-0.22, 0, 0.0)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.add_vertex(pts[i])
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, mat)
	return m

func _leaf_multimesh(items: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _leaf_mesh()
	mm.instance_count = items.size()
	for i in items.size():
		var it: Array = items[i]
		var p: Vector2 = it[0]
		var b := Basis(Vector3.UP, it[1]).scaled(Vector3.ONE * float(it[2]))
		b = Basis(Vector3(1, 0, 0), rng.randf_range(-0.3, 0.3)) * b
		mm.set_instance_transform(i, Transform3D(b, Vector3(p.x, float(it[4]), p.y)))
		mm.set_instance_color(i, it[3])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi

func _build_run() -> void:
	for pd in world.splash_puddles:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var dir: Vector2 = pd.dir
		var n := Vector2(-dir.y, dir.x)
		var ring := []
		for i in 22:
			var a := TAU * i / 22.0
			var rr: float = pd.r * (1.0 + 0.18 * sin(a * 3.0 + pd.p.x) + 0.1 * cos(a * 5.0 + pd.p.y))
			ring.append(pd.p + dir * cos(a) * rr * 1.3 + n * sin(a) * rr * 0.8)
		for i in 22:
			var a2: Vector2 = ring[i]
			var b2: Vector2 = ring[(i + 1) % 22]
			for v in [pd.p, b2, a2]:
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(v.x, 0.07, v.y))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/water.gdshader")
		if pd.mud:
			m.set_shader_parameter("deep", Color(0.33, 0.23, 0.14))
			m.set_shader_parameter("shallow", Color(0.45, 0.33, 0.2))
		else:
			m.set_shader_parameter("deep", Color(0.3, 0.46, 0.55))
			m.set_shader_parameter("shallow", Color(0.48, 0.64, 0.7))
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if not pd.mud and world.map_id == "jungle" and rng.randf() < 0.5:
			var lily := _model("nature/lily_large", 2.5)
			var lp: Vector2 = pd.p + n * pd.r * 0.4
			lily.position = Vector3(lp.x, 0.05, lp.y)
			lily.rotation.y = rng.randf() * TAU
	# fallen leaves all along the track, and big piles to drive through
	var items := []
	var n_loose: int = [250, 450, 700][clampi(world.quality, 0, 2)] if world.map_id == "jungle" else [150, 260, 380][clampi(world.quality, 0, 2)]
	for i in n_loose:
		var pts: PackedVector2Array = world.paths[rng.randi() % world.paths.size()]
		var p: Vector2 = pts[rng.randi() % pts.size()] + Vector2(rng.randf_range(-7, 7), rng.randf_range(-7, 7))
		items.append([p, rng.randf() * TAU, rng.randf_range(0.7, 1.1), LEAF_COLOURS[rng.randi() % LEAF_COLOURS.size()], 0.08])
	_leaf_multimesh(items)
	for pile in world.leaf_piles:
		var pi := []
		for k in 90:
			var a := rng.randf() * TAU
			var d: float = sqrt(rng.randf()) * pile.r
			var h: float = 0.1 + (1.0 - d / pile.r) * 0.7 * rng.randf()
			pi.append([pile.p + Vector2(cos(a), sin(a)) * d, rng.randf() * TAU, rng.randf_range(0.8, 1.2), LEAF_COLOURS[rng.randi() % LEAF_COLOURS.size()], h])
		var node := _leaf_multimesh(pi)
		_pile_nodes.append({"node": node, "p": pile.p, "r": pile.r, "gone": false, "back": 0.0})
	_build_rival()

func _build_rival() -> void:
	var v := CarVisual.new()
	add_child(v)
	v.build({"model": GameData.ROBBER_MODEL, "paint": false}, -1)
	rival = {"visual": v, "phys": CarPhysics.new(), "route": world.run_loop, "i": 6.0, "branch": -1,
		"speed": 0.0, "heading": 0.0, "laugh": 6.0, "pos": world.run_loop[6]}

func _update_run(dt: float, car: CarPhysics) -> void:
	var cp := Vector2(car.x, car.z)
	var inside := -1
	for i in world.splash_puddles.size():
		var pd: Dictionary = world.splash_puddles[i]
		if cp.distance_to(pd.p) < pd.r + 0.6:
			inside = i
	if inside >= 0 and inside != _in_puddle and car.hop < 0.4 and absf(car.speed) > 1.0:
		var pd: Dictionary = world.splash_puddles[inside]
		var col := Color(0.42, 0.3, 0.18) if pd.mud else Color(0.62, 0.78, 0.86)
		var c3 := Vector3(cp.x, 0, cp.y)
		effects.splash(c3, col)
		effects.splash(c3 + Vector3(sin(car.heading), 0, cos(car.heading)) * 1.5, col.lightened(0.2))
		car.speed *= 0.85
		fun.emit("puddle", c3, pd.mud)
	_in_puddle = inside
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
			effects.leaves(Vector3(pile.p.x, 0, pile.p.y), LEAF_COLOURS)
			fun.emit("leaves", Vector3(pile.p.x, 0, pile.p.y), null)
	var fin: Vector2 = world.finish.p
	var dfin := cp.distance_to(fin)
	if dfin > 120.0:
		_armed = true
	if _armed and dfin < world.track_w * 0.5 + 2.0:
		_armed = false
		laps += 1
		effects.confetti(Vector3(cp.x, 0, cp.y), 120)
		fun.emit("lap", Vector3(cp.x, 0, cp.y), laps)
	_update_rival(dt, car)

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
	phys.move_heading = r.heading
	r.visual.update_visual(phys, dt)
	var dd: float = (r.pos as Vector2).distance_to(cp)
	if dd < 3.0:
		var n: Vector2 = (cp - r.pos) / maxf(dd, 0.01)
		car.x += n.x * (3.0 - dd) * 0.6
		car.z += n.y * (3.0 - dd) * 0.6
	r.laugh -= dt
	if r.laugh <= 0.0:
		r.laugh = rng.randf_range(6.0, 12.0)
		if d < 40.0:
			fun.emit("rival", Vector3(r.pos.x, 0, r.pos.y), null)


# ------------------------------------------------------------------ Ghost Town

var _bats: Array = []        # {node, a, r, h, speed, phase}
var _falling: Array = []     # {node, v, t, spin}

## A ghost you hit gets knocked flat: it squashes, drops to the ground and fades away.
func _ghost_down(at: Vector3, from: Vector2) -> void:
	var g := Sprite3D.new()
	g.texture = FlatArt.ghost()
	g.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	g.shaded = false
	g.pixel_size = 4.4 / 192.0
	g.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	g.transparent = true
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.position = at
	add_child(g)
	_falling.append({"node": g, "v": 4.0, "t": 0.0, "from": from})

func _build_ghost_bats() -> void:
	for i in 14:
		var b := Sprite3D.new()
		b.texture = FlatArt.bat()
		b.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		b.shaded = false
		b.pixel_size = 1.8 / 128.0
		b.transparent = true
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(b)
		_bats.append({"node": b, "a": rng.randf() * TAU, "r": rng.randf_range(10.0, 34.0), "h": rng.randf_range(7.0, 15.0),
			"speed": rng.randf_range(0.25, 0.6) * (1.0 if i % 2 == 0 else -1.0), "phase": rng.randf() * TAU})

## Bats flutter in circles around the car; knocked ghosts fall and fade.
func _update_ghosts(dt: float, cp: Vector2) -> void:
	for b in _bats:
		b.a += b.speed * dt
		var n: Sprite3D = b.node
		n.position = Vector3(cp.x + cos(b.a) * b.r, b.h + sin(time * 1.3 + b.phase) * 1.2, cp.y + sin(b.a) * b.r)
		n.scale = Vector3(1.0, 0.55 + 0.45 * absf(sin(time * 9.0 + b.phase)), 1.0)
	for i in range(_falling.size() - 1, -1, -1):
		var f: Dictionary = _falling[i]
		f.t += dt
		var n: Sprite3D = f.node
		f.v -= 22.0 * dt
		n.position.y = maxf(n.position.y + f.v * dt, 0.5)
		var k := clampf(f.t / 0.55, 0.0, 1.0)
		n.scale = Vector3(1.0 + k * 0.5, 1.0 - k * 0.55, 1.0)
		n.modulate.a = 1.0 - k
		if f.t > 0.55:
			n.queue_free()
			_falling.remove_at(i)
