extends SceneTree
## Bakes the 3D Kenney models into flat pictures for the 2D version (godot2d/):
##  - "stack" models: horizontal cut-away slices, drawn stacked on top of each
##    other in 2D so trees, cars and animals look 3D when the camera turns;
##  - "box" models (buildings): a roof picture plus four wall pictures;
##  - "billboard" models (star, heart): one front picture.
## Also writes the map layout (same world generator as the 3D game).
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 --script tools/bake2d.gd

const PPU := 26.0
const PAGE := 2048
const PAD := 2
const OUT := "/home/user/drive-em/godot2d/assets/baked/"
const PAINT_KEY := Color(1, 0, 1)

## Loose things the car can push around in the 2D game.
const PUSHABLES := {
	"car/cone": 1.75, "city-roads/construction-cone": 8.0, "city-roads/construction-barrier": 8.5,
	"furniture/trashcan": 4.0, "furniture/bench": 5.5, "furniture/loungeChair": 4.3,
	"furniture/cardboardBoxClosed": 4.6, "furniture/pottedPlant": 3.9, "pirate/crate": 1.1,
	"pirate/barrel": 0.9, "graveyard/bench": 2.9, "holiday/bench": 2.2, "platformer/crate": 2.2,
	"mini-market/shopping-cart": 2.8, "graveyard/hay-bale": 5.0, "graveyard/hay-bale-bundled": 5.0,
	"city-commercial/detail-parasol-a": 12.0, "city-commercial/detail-parasol-b": 12.0,
}
## Extra scenery for the Safari Run and Jungle Run tracks.
const RUN_MODELS := {
	"nature/tree_plateau": 6.0, "nature/tree_plateau_fall": 6.0, "nature/tree_palmDetailedTall": 5.0,
	"nature/tree_palmDetailedShort": 5.0, "nature/cactus_tall": 5.0, "nature/cactus_short": 5.0,
	"nature/grass_large": 5.0, "nature/grass_leafsLarge": 5.0, "nature/rock_largeC": 5.0, "nature/rock_tallA": 4.0,
	"nature/rock_tallC": 4.0, "nature/tent_detailedOpen": 5.0, "nature/campfire_logs": 4.0, "nature/log_large": 4.0,
	"nature/log": 4.0, "nature/stump_round": 5.0, "nature/stump_oldTall": 5.0, "nature/tree_detailed_dark": 6.0,
	"nature/tree_fat_darkh": 6.0, "nature/tree_default_dark": 6.0, "nature/tree_tall_dark": 6.0,
	"nature/crops_bambooStageB": 6.0, "nature/plant_bushLargeTriangle": 5.0, "nature/plant_bushDetailed": 5.0,
	"nature/plant_flatTall": 5.0, "nature/mushroom_redGroup": 5.0, "nature/mushroom_tanGroup": 5.0,
	"nature/statue_head": 5.0, "nature/statue_columnDamaged": 5.0, "nature/statue_obelisk": 5.0,
	"nature/lily_large": 5.0, "nature/plant_bushLarge": 5.0, "nature/tree_palmTall": 5.0, "nature/tree_palmBend": 5.0,
	"nature/rock_largeA": 5.0, "nature/rock_largeB": 5.0, "nature/rock_smallA": 4.0, "nature/mushroom_red": 5.0,
}
const BILLBOARDS := {"platformer/star": 9.0, "platformer/heart": 5.5}
const ANIMAL_SCALE := 2.2

var vp: SubViewport
var cam: Camera3D
var sun: DirectionalLight3D
var stage: Node3D
var images := []      # Image per index
var groups := {}      # model key -> image indices (packed onto the same page)
var _cur_key := ""
var meta := {}
var _cull_shaders := {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DirAccess.make_dir_recursive_absolute(OUT + "thumbs")
	_setup_stage()
	var models := _export_layout()
	for key in PUSHABLES:
		models[key] = PUSHABLES[key]
	for key in RUN_MODELS:
		if not models.has(key):
			models[key] = RUN_MODELS[key]
	var t0 := Time.get_ticks_msec()
	var n := 0
	for key in models:
		var kind := _kind(key)
		var node: Node3D = load("res://assets/kenney/" + key + ".glb").instantiate()
		node.scale = Vector3.ONE * float(models[key])
		await _bake(key, node, kind, float(models[key]))
		n += 1
	for key in BILLBOARDS:
		var node: Node3D = load("res://assets/kenney/" + key + ".glb").instantiate()
		node.scale = Vector3.ONE * float(BILLBOARDS[key])
		await _bake(key, node, "billboard", float(BILLBOARDS[key]))
	for a in ["chick", "penguin", "cow", "pig", "chick", "bunny", "dog", "giraffe", "elephant", "lion", "monkey",
			"panda", "tiger", "koala", "deer", "parrot", "crab"]:
		var key: String = "cube-pets/animal-" + a
		if meta.has(key):
			continue
		var node: Node3D = load("res://assets/kenney/" + key + ".glb").instantiate()
		node.scale = Vector3.ONE * ANIMAL_SCALE
		await _bake(key, node, "stack", ANIMAL_SCALE, 8)
	# cars
	var car_list := GameData.CARS.duplicate()
	car_list.append({"id": "police", "model": GameData.POLICE_MODEL, "paint": false, "police": true})
	car_list.append({"id": "robber", "model": GameData.ROBBER_MODEL, "paint": false})
	for c in car_list:
		var v := CarVisual.new()
		stage.add_child(v)
		v.build(c, 0, c.get("police", false))
		await process_frame
		var can_paint: bool = c.get("paint", false) and (c.get("paint_cell", []).size() == 2 or c.has("paint_mat")) and not c.get("police", false)
		for pm in v.paint_std:
			pm.albedo_color = PAINT_KEY
		for sm in v.paint_mats:
			sm.set_shader_parameter("use_paint", 1.0 if can_paint else 0.0)
			sm.set_shader_parameter("paint", PAINT_KEY)
		stage.remove_child(v)
		await _bake("car:" + c.id, v, "stack", 1.0, 12)
		if c.id != "robber":
			await _thumb(c.id, c)
	print("baked ", meta.size(), " models in ", (Time.get_ticks_msec() - t0) / 1000.0, " s")
	_pack()
	quit()

# ------------------------------------------------------------------ stage

func _setup_stage() -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 1, 1)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = e
	vp.add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_energy = 0.75
	sun.light_color = Color(1.0, 0.98, 0.94)
	vp.add_child(sun)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	vp.add_child(cam)
	cam.make_current()
	stage = Node3D.new()
	vp.add_child(stage)

func _kind(key: String) -> String:
	if key.begins_with("city-commercial/building") or key.begins_with("city-suburban/building-type"):
		return "box"
	for f in ["city-roads/road", "nature/flower", "platformer/flowers", "nature/mushroom"]:
		if key.begins_with(f):
			return "flat"
	return "stack"

## Every surface two-sided, so the cut-away slices show the inside instead of nothing.
func _prep(node: Node) -> void:
	for p in node.find_children("*", "CPUParticles3D", true, false):
		p.queue_free()
	for p in node.find_children("*", "GPUParticles3D", true, false):
		p.queue_free()
	for l in node.find_children("*", "Light3D", true, false):
		l.queue_free()
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.material_override != null:
			mi.material_override = _two_sided(mi.material_override)
			continue
		mi.mesh = World._recolour(mi.mesh)
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if mat != null:
				mi.set_surface_override_material(s, _two_sided(mat))

func _two_sided(mat: Material) -> Material:
	if mat is BaseMaterial3D:
		var c: BaseMaterial3D = mat.duplicate()
		c.cull_mode = BaseMaterial3D.CULL_DISABLED
		return c
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		var c := ShaderMaterial.new()
		var key: String = sm.shader.resource_path
		if not _cull_shaders.has(key):
			var sh := Shader.new()
			sh.code = sm.shader.code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode cull_disabled;")
			_cull_shaders[key] = sh
		c.shader = _cull_shaders[key]
		for u in sm.shader.get_shader_uniform_list():
			c.set_shader_parameter(u.name, sm.get_shader_parameter(u.name))
		return c
	return mat

func _aabb(node: Node3D) -> AABB:
	var bb := AABB()
	var first := true
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var b: AABB = mi.global_transform * mi.mesh.get_aabb()
		if first:
			bb = b
			first = false
		else:
			bb = bb.merge(b)
	return bb

func _shot(w: int, h: int, xf: Transform3D, ortho_h: float, near: float, far: float, light: Basis) -> Image:
	vp.size = Vector2i(maxi(w, 2), maxi(h, 2))
	cam.transform = xf
	cam.size = ortho_h
	cam.near = near
	cam.far = far
	sun.transform.basis = light
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img

# ------------------------------------------------------------------ baking

const TOP := Basis(Vector3.RIGHT, -PI * 0.5)

func _bake(key: String, node: Node3D, kind: String, scale: float, force_n := 0) -> void:
	_cur_key = key
	groups[key] = []
	stage.add_child(node)
	_prep(node)
	await process_frame
	var bb := _aabb(node)
	var x0 := bb.position.x
	var z0 := bb.position.z
	var x1 := bb.end.x
	var z1 := bb.end.z
	var top := bb.end.y
	var H := maxf(top, 0.05)
	var m := {"kind": kind, "scale": scale, "h": H, "rect": [x0, z0, x1 - x0, z1 - z0]}
	var w_px := ceili((x1 - x0) * PPU) + PAD * 2
	var h_px := ceili((z1 - z0) * PPU) + PAD * 2
	# the picture covers the footprint plus a little padding
	var pad_u := PAD / PPU
	m.rect = [x0 - pad_u, z0 - pad_u, w_px / PPU, h_px / PPU]
	var cx: float = m.rect[0] + m.rect[2] * 0.5
	var cz: float = m.rect[1] + m.rect[3] * 0.5
	var top_light := Basis(Vector3.UP, 0.6) * Basis(Vector3.RIGHT, -1.15)
	if kind == "billboard":
		var bw := ceili((x1 - x0) * PPU) + PAD * 2
		var bh := ceili((top - bb.position.y) * PPU) + PAD * 2
		var img := await _shot(bw, bh, Transform3D(Basis.IDENTITY, Vector3((x0 + x1) * 0.5, (top + bb.position.y) * 0.5, 50.0)),
			bh / PPU, 0.1, 200.0, Basis(Vector3.RIGHT, -0.5))
		m.size = [bw / PPU, bh / PPU]
		m.img = _add(img)
	else:
		var slices := []
		var n := 1
		if kind == "stack":
			n = force_n if force_n > 0 else clampi(roundi(H / 0.45), 2, 16)
		elif kind == "box":
			n = 1
		var last_hash := ""
		for i in n:
			var h := H * float(i + 1) / n
			var cut := h + 0.002 if i < n - 1 else top + 1.0
			var img := await _shot(w_px, h_px, Transform3D(TOP, Vector3(cx, cut, cz)), h_px / PPU, 0.001, cut + 5.0, top_light)
			var hh := str(Marshalls.raw_to_base64(img.get_data()).hash())
			if hh == last_hash and slices.size() > 0:
				slices[-1].h = h
				continue
			last_hash = hh
			slices.append({"h": h, "img": _add(img)})
		m.slices = slices
		if kind == "box":
			var walls := []
			var mid := H * 0.5
			var sides := [
				[Basis.IDENTITY, Vector3(cx, mid, z1 + 30.0), x1 - x0, [x0, z1], [x1, z1], [0, 1]],
				[Basis(Vector3.UP, PI), Vector3(cx, mid, z0 - 30.0), x1 - x0, [x1, z0], [x0, z0], [0, -1]],
				[Basis(Vector3.UP, PI * 0.5), Vector3(x1 + 30.0, mid, cz), z1 - z0, [x1, z1], [x1, z0], [1, 0]],
				[Basis(Vector3.UP, -PI * 0.5), Vector3(x0 - 30.0, mid, cz), z1 - z0, [x0, z0], [x0, z1], [-1, 0]],
			]
			for sd in sides:
				var basis: Basis = sd[0]
				var ww := ceili(float(sd[2]) * PPU)
				var wh := ceili(H * PPU)
				var light := basis * Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, -0.6)
				var img := await _shot(ww, wh, Transform3D(basis, sd[1]), wh / PPU, 0.1, 80.0, light)
				walls.append({"a": sd[3], "b": sd[4], "n": sd[5], "img": _add(img)})
			m.walls = walls
	meta[key] = m
	node.queue_free()
	await process_frame

func _thumb(id: String, car: Dictionary) -> void:
	var v := CarVisual.new()
	stage.add_child(v)
	v.build(car, 0, car.get("police", false))
	for sm in v.paint_mats:
		sm.set_shader_parameter("paint", PAINT_KEY)
	for pm in v.paint_std:
		pm.albedo_color = PAINT_KEY
	v.rotation.y = 0.35
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.near = 0.05
	cam.far = 100.0
	cam.fov = 35.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	vp.size = Vector2i(256, 160)
	cam.look_at_from_position(Vector3(5.5, 4.2, 6.5), Vector3(0, 0.9, 0), Vector3.UP)
	sun.transform.basis = Basis.from_euler(Vector3(deg_to_rad(-45), deg_to_rad(-30), 0))
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(OUT + "thumbs/%s.png" % id)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	v.queue_free()
	await process_frame

func _add(img: Image) -> int:
	images.append(img)
	groups[_cur_key].append(images.size() - 1)
	return images.size() - 1

# ------------------------------------------------------------------ atlas

func _pack() -> void:
	# one model's pictures always share a page, so its layers draw in order
	var keys := groups.keys()
	var tallest := func(k) -> int:
		var t := 0
		for i in groups[k]:
			t = maxi(t, images[i].get_height())
		return t
	keys.sort_custom(func(a, b): return tallest.call(a) > tallest.call(b))
	var place := {}
	var pages := [Image.create(PAGE, PAGE, false, Image.FORMAT_RGBA8)]
	var x := 0
	var y := 0
	var row_h := 0
	for key in keys:
		var fits := _try_group(groups[key], pages[-1], x, y, row_h, place, pages.size() - 1, true)
		if fits.is_empty():
			pages.append(Image.create(PAGE, PAGE, false, Image.FORMAT_RGBA8))
			x = 0; y = 0; row_h = 0
			fits = _try_group(groups[key], pages[-1], x, y, row_h, place, pages.size() - 1, true)
		_try_group(groups[key], pages[-1], x, y, row_h, place, pages.size() - 1, false)
		x = fits[0]; y = fits[1]; row_h = fits[2]
	for p in pages.size():
		pages[p].save_png(OUT + "atlas_%d.png" % p)
	# swap image indices for atlas places
	for key in meta:
		var m: Dictionary = meta[key]
		if m.has("img"):
			m.img = place[m.img]
		for s in m.get("slices", []):
			s.img = place[s.img]
		for w in m.get("walls", []):
			w.img = place[w.img]
	var f := FileAccess.open(OUT + "models.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"ppu": PPU, "pages": pages.size(), "models": meta}))
	print("atlas pages: ", pages.size(), " images: ", images.size())

## Shelf-packs a group of pictures from (x, y). dry = only check it fits. Returns [x, y, row_h] or [] if not.
func _try_group(idx: Array, page: Image, x: int, y: int, row_h: int, place: Dictionary, p: int, dry: bool) -> Array:
	for i in idx:
		var img: Image = images[i]
		var w := img.get_width()
		var h := img.get_height()
		if x + w > PAGE:
			x = 0
			y += row_h + PAD
			row_h = 0
		if y + h > PAGE:
			return []
		if not dry:
			page.blit_rect(img, Rect2i(0, 0, w, h), Vector2i(x, y))
			place[i] = [p, x, y, w, h]
		x += w + PAD
		row_h = maxi(row_h, h)
	return [x, y, row_h]

# ------------------------------------------------------------------ layout

func _export_layout() -> Dictionary:
	var world := World.new()
	root.add_child(world)
	world.generate(7)
	var models := {}
	var placements := []
	for r in world.recorded:
		var path: String = r[0]
		var t: Transform3D = r[1]
		var s := t.basis.x.length()
		var rot := atan2(-t.basis.x.z, t.basis.x.x)
		placements.append([path, snappedf(t.origin.x, 0.001), snappedf(t.origin.z, 0.001), snappedf(rot, 0.0001), snappedf(s, 0.0001), snappedf(t.origin.y, 0.001)])
		models[path] = maxf(models.get(path, 0.0), s)
	var water := []
	for w in world.water_areas:
		if w is Rect2:
			water.append({"rect": [w.position.x, w.position.y, w.size.x, w.size.y]})
		else:
			water.append({"c": [w.c.x, w.c.y], "r": w.r})
	var solid := []
	for c in world.colliders:
		if c.kind in ["water", "wash"]:
			solid.append([c.kind, c.r, c.x0, c.z0, c.x1, c.z1])
	var wander := []
	for w in world.wanderers:
		var h: Rect2 = w.home
		wander.append({"model": w.model, "home": [h.position.x, h.position.y, h.size.x, h.size.y], "scale": w.scale})
	var paths := []
	for p in world.animal_paths:
		paths.append({"a": [p.a.x, p.a.y], "b": [p.b.x, p.b.y], "kind": p.kind})
	var v2 := func(arr: Array) -> Array:
		var o := []
		for p in arr:
			o.append([p.x, p.y])
		return o
	var layout := {
		"placements": placements, "water": water, "solid": solid, "wanderers": wander, "animal_paths": paths,
		"ramps": world.ramps, "boosters": world.boosters, "puddles": world.puddles, "car_wash": world.car_wash,
		"hearts": v2.call(world.heart_spots), "balloons": v2.call(world.balloon_spots),
	}
	var f := FileAccess.open(OUT + "layout.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(layout))
	f.close()
	print("placements: ", placements.size(), " models: ", models.size())
	world.free()
	return models
