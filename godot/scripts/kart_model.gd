class_name KartModel
extends RefCounted
## Open go-karts with an animal driver: our own simple design built from boxes
## and cylinders, with a Kenney cube-pet (CC0) sitting in the seat. The
## driver's front paws hold the steering wheel, so they turn with it.
##
## make() returns a Node3D pointing along +Z, wheels on the ground at y = 0.
## Wheel holders are named wheel-front-left and so on (CarVisual spins them);
## meta "steering" = the steering wheel, "driver" = the animal's lean pivot.

const ANIMALS := [
	# id, name, model, tint (multiplies the model's colours)
	["dog", "Dog", "dog", Color(1, 1, 1)],
	["cat", "Cat", "cat", Color(1, 1, 1)],
	["lion", "Lion", "lion", Color(1, 1, 1)],
	["tiger", "Tiger", "tiger", Color(1, 1, 1)],
	["bear", "Bear", "polar", Color(0.62, 0.42, 0.26)],
	["monkey", "Monkey", "monkey", Color(1, 1, 1)],
	["rabbit", "Rabbit", "bunny", Color(1, 1, 1)],
	["sloth", "Sloth", "koala", Color(0.86, 0.72, 0.52)],
	["fox", "Fox", "fox", Color(1, 1, 1)],
	["elephant", "Elephant", "elephant", Color(1, 1, 1)],
	["giraffe", "Giraffe", "giraffe", Color(1, 1, 1)],
]
const KART_COLOURS := [Color("ff4d4d"), Color("3a86ff"), Color("8ac926"), Color("ffca3a"),
	Color("ff7ab8"), Color("9b5de5"), Color("ff8c1a"), Color("00c2a8"), Color("2d6a4f"), Color("2b2d42"), Color("e63946")]
const LENGTH := 2.7

static func animal(id: String) -> Array:
	for a in ANIMALS:
		if a[0] == id:
			return a
	return ANIMALS[0]

static func animal_index(id: String) -> int:
	for i in ANIMALS.size():
		if ANIMALS[i][0] == id:
			return i
	return 0

static func _mat(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = m
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, m: Material, rot := Vector3.ZERO, top := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r if top < 0.0 else top
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 18
	cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = m
	parent.add_child(mi)
	return mi

static func make(animal_id: String, colour: Color, number := 1) -> Node3D:
	var root := Node3D.new()
	root.name = "Kart"
	var paint := _mat(colour, 0.45)
	var dark := _mat(Color(0.12, 0.12, 0.14), 0.8)
	var metal := _mat(Color(0.75, 0.77, 0.8), 0.35, 0.6)
	var trim := _mat(colour.lightened(0.35) if colour.get_luminance() < 0.6 else colour.darkened(0.35), 0.5)
	# floor pan and the frame tubes
	_box(root, Vector3(1.15, 0.1, 2.2), Vector3(0, 0.22, 0.0), dark)
	for sx in [-0.6, 0.6]:
		_cyl(root, 0.045, 2.1, Vector3(sx, 0.26, 0.0), metal, Vector3(PI * 0.5, 0, 0))
	# nose with a round bumper, side pods, a number board
	var nose := _box(root, Vector3(1.05, 0.28, 0.75), Vector3(0, 0.38, 0.95), paint, Vector3(-0.18, 0, 0))
	nose.name = "nose"
	_cyl(root, 0.09, 1.5, Vector3(0, 0.28, 1.38), trim, Vector3(0, 0, PI * 0.5))
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(0.28, 0.26, 1.0), Vector3(sx * 0.66, 0.36, -0.05), paint)
		_box(root, Vector3(0.3, 0.06, 1.02), Vector3(sx * 0.66, 0.5, -0.05), trim)
	var plate := _box(root, Vector3(0.5, 0.36, 0.04), Vector3(0, 0.62, 1.2), _mat(Color(0.97, 0.97, 0.95), 0.6), Vector3(-0.5, 0, 0))
	var num := Label3D.new()
	num.text = str(number)
	num.font_size = 72
	num.pixel_size = 0.004
	num.modulate = Color(0.1, 0.1, 0.15)
	num.outline_size = 0
	num.position = Vector3(0, 0, 0.025)
	plate.add_child(num)
	# seat
	_box(root, Vector3(0.72, 0.14, 0.62), Vector3(0, 0.36, -0.42), dark)
	_box(root, Vector3(0.72, 0.62, 0.14), Vector3(0, 0.62, -0.75), dark, Vector3(-0.22, 0, 0))
	# engine at the back, two shiny exhausts (the boost flames come out here)
	_box(root, Vector3(0.6, 0.38, 0.42), Vector3(0, 0.48, -1.05), metal)
	_box(root, Vector3(0.66, 0.08, 0.46), Vector3(0, 0.7, -1.05), paint)
	for sx in [-0.18, 0.18]:
		_cyl(root, 0.06, 0.45, Vector3(sx, 0.48, -1.38), metal, Vector3(PI * 0.5, 0, 0))
	# rear bumper bar and a little flag on a whip
	_cyl(root, 0.07, 1.7, Vector3(0, 0.3, -1.4), trim, Vector3(0, 0, PI * 0.5))
	_cyl(root, 0.012, 1.3, Vector3(0.42, 1.2, -1.0), dark)
	var flag := _box(root, Vector3(0.02, 0.22, 0.32), Vector3(0.42, 1.75, -1.15), trim)
	flag.name = "flag"
	# wheels: fat at the back, smaller at the front
	var tyre := _mat(Color(0.1, 0.1, 0.11), 0.9)
	var hub := _mat(colour.lightened(0.5), 0.4, 0.3)
	for w in [[0.82, 0.37, -0.82, 0.42, "back"], [0.78, 0.3, 0.82, 0.32, "front"]]:
		for side in [1.0, -1.0]:
			var holder := Node3D.new()
			holder.name = "wheel-%s-%s" % [w[4], "left" if side > 0 else "right"]
			holder.position = Vector3(side * float(w[0]), float(w[1]), float(w[2]))
			root.add_child(holder)
			_cyl(holder, float(w[1]), float(w[3]), Vector3.ZERO, tyre, Vector3(0, 0, PI * 0.5))
			_cyl(holder, float(w[1]) * 0.55, float(w[3]) + 0.02, Vector3.ZERO, hub, Vector3(0, 0, PI * 0.5))
			# a stripe so you can see them spin
			_box(holder, Vector3(float(w[3]) + 0.04, float(w[1]) * 1.1, 0.07), Vector3.ZERO, metal)
	# steering column and wheel
	var col_base := Vector3(0, 0.45, 0.72)
	var col_top := Vector3(0, 0.9, 0.3)
	var mid := (col_base + col_top) * 0.5
	var col := _cyl(root, 0.035, col_base.distance_to(col_top), mid, metal)
	col.rotation = Vector3(atan2(col_base.z - col_top.z, col_top.y - col_base.y), 0, 0)
	var steer := Node3D.new()
	steer.name = "steering"
	steer.position = col_top
	steer.rotation = Vector3(-0.75, 0, 0)   # tilted towards the driver
	root.add_child(steer)
	var spin := Node3D.new()            # turns around the column
	spin.name = "spin"
	steer.add_child(spin)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.17
	tm.outer_radius = 0.23
	tm.rings = 20
	tm.ring_segments = 8
	ring.mesh = tm
	ring.material_override = dark
	spin.add_child(ring)
	_box(spin, Vector3(0.36, 0.04, 0.05), Vector3.ZERO, trim)
	root.set_meta("steering", spin)
	# the driver
	var a := animal(animal_id)
	var driver := Node3D.new()      # leans with the g-force (pivot at the seat)
	driver.name = "driver"
	driver.position = Vector3(0, 0.42, -0.4)
	root.add_child(driver)
	root.set_meta("driver", driver)
	var pet: Node3D = load(GameData.K + "cube-pets/animal-%s.glb" % a[2]).instantiate()
	var tint: Color = a[3]
	for mi in pet.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var src := m.get_active_material(s) as StandardMaterial3D
			if src == null:
				continue
			var nm := src.duplicate() as StandardMaterial3D
			nm.albedo_color = src.albedo_color * tint
			nm.roughness = 1.0
			m.set_surface_override_material(s, nm)
	# sit it up: the cube pets stand on four legs, so tip it back onto its bottom
	var body := pet.find_child("body", true, false) as Node3D
	var legs := []
	for n in pet.find_children("leg-*", "Node3D", true, false):
		legs.append(n)
	var seat := Node3D.new()
	seat.name = "seat"
	driver.add_child(seat)
	var sc := 0.7
	if body != null:
		var holder := body.get_parent()
		holder.remove_child(body)
		for c in body.find_children("*", "Node", true, false):
			c.owner = null
		body.owner = null
		seat.add_child(body)
		body.rotation = Vector3(-0.22, 0, 0)   # leaning on the wheel, nose up a little
		body.scale = Vector3.ONE * sc
		body.position = Vector3(0, -0.02, -0.08)
		root.set_meta("head", body)
	# front legs become arms holding the wheel (they turn with it); back legs tuck away
	for n in legs:
		var leg := n as Node3D
		leg.get_parent().remove_child(leg)
		leg.owner = null
		var nm := String(leg.name)
		if not nm.contains("front"):
			leg.free()
			continue
		var sx := 1.0 if nm.ends_with("left") else -1.0
		leg.scale = Vector3(0.5, 1.45, 0.5)
		spin.add_child(leg)
		leg.position = Vector3(sx * 0.19, 0.03, 0.0)
		leg.rotation = Vector3(2.0, 0, -sx * 0.2)
	pet.free()
	return root
