class_name WetlandFun
extends Node3D
## Little touches in the Wetland: frogs sitting on lily pads that plop into the
## water when you ride close, fireflies drifting over the ponds, and splashes
## when the horse wades through shallow water.

signal event(kind: String, pos: Vector3, data)

var world: World
var frogs: Array = []     # {node, home, hop (0 = sitting), gone}
var _splash_t := 0.0

func setup(w: World) -> void:
	world = w
	for p in w.frog_spots:
		_frog(p)
	# fireflies: tiny warm glows that drift slowly over a few ponds
	var tex := CarVisual._puff_texture()
	for c in w.firefly_spots:
		var pt := CPUParticles3D.new()
		pt.position = Vector3(c.x, 1.3, c.y)
		pt.amount = 24
		pt.lifetime = 7.0
		pt.preprocess = 7.0
		pt.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		pt.emission_box_extents = Vector3(14, 1.1, 14)
		pt.direction = Vector3(0, 0.2, 0)
		pt.spread = 180.0
		pt.initial_velocity_min = 0.1
		pt.initial_velocity_max = 0.5
		pt.gravity = Vector3.ZERO
		var q := QuadMesh.new()
		q.size = Vector2(0.28, 0.28)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = tex
		m.albedo_color = Color(1.0, 0.9, 0.5, 0.8)
		m.vertex_color_use_as_albedo = true
		q.material = m
		pt.mesh = q
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.0))
		curve.add_point(Vector2(0.5, 1.0))
		curve.add_point(Vector2(1, 0.0))
		pt.scale_amount_curve = curve
		pt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pt)

func _frog(p: Vector2) -> void:
	var f := Node3D.new()
	f.position = Vector3(p.x, 0.12, p.y)
	f.rotation.y = randf() * TAU
	add_child(f)
	var green := StandardMaterial3D.new()
	green.albedo_color = Color("6f9a4f")
	green.roughness = 1.0
	var belly := StandardMaterial3D.new()
	belly.albedo_color = Color("d8d3a0")
	belly.roughness = 1.0
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("1e1a18")
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.5
	sm.radial_segments = 12
	sm.rings = 6
	body.mesh = sm
	body.material_override = green
	body.position = Vector3(0, 0.2, 0)
	body.scale = Vector3(1.0, 0.8, 1.2)
	f.add_child(body)
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.2
	hm.height = 0.36
	hm.radial_segments = 10
	hm.rings = 5
	head.mesh = hm
	head.material_override = green
	head.position = Vector3(0, 0.3, 0.3)
	f.add_child(head)
	for sx in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.1
		em.height = 0.2
		em.radial_segments = 8
		em.rings = 4
		eye.mesh = em
		eye.material_override = green
		eye.position = Vector3(sx * 0.13, 0.46, 0.3)
		f.add_child(eye)
		var pupil := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = 0.045
		pm.height = 0.09
		pm.radial_segments = 6
		pm.rings = 3
		pupil.mesh = pm
		pupil.material_override = dark
		pupil.position = Vector3(sx * 0.14, 0.48, 0.38)
		f.add_child(pupil)
	var tummy := MeshInstance3D.new()
	var tm := SphereMesh.new()
	tm.radius = 0.2
	tm.height = 0.3
	tm.radial_segments = 8
	tm.rings = 4
	tummy.mesh = tm
	tummy.material_override = belly
	tummy.position = Vector3(0, 0.14, 0.28)
	f.add_child(tummy)
	frogs.append({"node": f, "home": p, "hop": 0.0, "gone": 0.0, "dir": Vector2.ZERO})

func update(dt: float, car: CarPhysics) -> void:
	var cp := Vector2(car.x, car.z)
	for fr in frogs:
		var n: Node3D = fr.node
		if fr.gone > 0.0:
			fr.gone -= dt
			if fr.gone <= 0.0:
				n.visible = true
				n.position = Vector3(fr.home.x, 0.12, fr.home.y)
				n.scale = Vector3.ONE
			continue
		if fr.hop > 0.0:
			# a quick hop away and a plop into the water
			fr.hop += dt
			var k: float = fr.hop / 0.5
			n.position += Vector3(fr.dir.x, 0, fr.dir.y) * dt * 3.0
			n.position.y = 0.12 + sin(minf(k, 1.0) * PI) * 0.8
			if k >= 1.0:
				fr.hop = 0.0
				fr.gone = 14.0
				n.visible = false
				event.emit("frog", n.position, null)
				event.emit("pond", n.position, null)
			continue
		var d: float = (fr.home as Vector2).distance_to(cp)
		if d < 7.0 and absf(car.speed) > 1.0:
			fr.hop = 0.01
			fr.dir = ((fr.home as Vector2) - cp).normalized()
			n.rotation.y = atan2(fr.dir.x, fr.dir.y)
	# wading through a pond: little splashes
	_splash_t -= dt
	if _splash_t <= 0.0 and absf(car.speed) > 2.5 and car.hop < 0.1 and world.pond_at(car.x, car.z, -1.0) != -1:
		_splash_t = 0.28
		event.emit("pond", Vector3(car.x, 0.1, car.z), null)
