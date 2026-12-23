class_name HorseModel
extends RefCounted
## The horse and rider for the Wetland map: our own simple design built from
## capsules, cylinders and boxes (no downloaded models). Muted, matte colours
## to match the storybook wetland.
##
## make() returns a Node3D pointing along +Z with the hooves at y = 0 and these
## meta values for CarVisual to animate:
##   "legs"   = Array of {hip, knee, phase}  (front-left, front-right, back-left, back-right)
##   "body"   = the part that bounces (body, neck, head, rider)
##   "rider"  = the rider's pivot (bounces a little later than the horse)
##   "head", "tail", "ear_l", "ear_r"

const HORSES := [
	# id, label, coat, mane/tail, socks, blaze
	{"id": "chestnut", "label": "Chestnut", "coat": Color("9a6038"), "mane": Color("3e2a20"), "sock": Color("e9dfcf"), "blaze": true, "card": Color("9a6038")},
	{"id": "grey", "label": "Dapple grey", "coat": Color("aeb2b4"), "mane": Color("5d6366"), "sock": Color("7d8386"), "blaze": false, "card": Color("7e8c90")},
	{"id": "palomino", "label": "Palomino", "coat": Color("d6a95e"), "mane": Color("f1e6cd"), "sock": Color("f1e6cd"), "blaze": true, "card": Color("c79a4d")},
]
const LENGTH := 3.0

static func by_id(id: String) -> Dictionary:
	for h in HORSES:
		if h.id == id:
			return h
	return HORSES[0]

static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.metallic_specular = 0.15
	return m

static func _mesh(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func _capsule(parent: Node3D, r: float, h: float, m: Material, pos: Vector3, rot := Vector3.ZERO, sc := Vector3.ONE) -> MeshInstance3D:
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = maxf(h, r * 2.0)
	cm.radial_segments = 14
	cm.rings = 5
	var mi := _mesh(parent, cm, m, pos, rot)
	mi.scale = sc
	return mi

static func _sphere(parent: Node3D, r: float, m: Material, pos: Vector3, sc := Vector3.ONE) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	var mi := _mesh(parent, sm, m, pos)
	mi.scale = sc
	return mi

static func _cyl(parent: Node3D, top: float, bottom: float, h: float, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = 10
	return _mesh(parent, cm, m, pos, rot)

static func _box(parent: Node3D, size: Vector3, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh(parent, bm, m, pos, rot)

static func make(horse_id: String) -> Node3D:
	var h := by_id(horse_id)
	var coat := _mat(h.coat)
	var dark := _mat(h.mane)
	var sock := _mat(h.sock)
	var hoof := _mat(Color("2c2622"))
	var root := Node3D.new()
	root.name = "horse"
	var body := Node3D.new()      # everything above the legs bounces together
	body.name = "body"
	body.position = Vector3(0, 1.25, 0)
	root.add_child(body)
	# barrel, chest and rump
	_capsule(body, 0.44, 1.5, coat, Vector3(0, 0, 0), Vector3(PI * 0.5, 0, 0), Vector3(1.0, 1.0, 0.95))
	_sphere(body, 0.46, coat, Vector3(0, 0.02, 0.62), Vector3(1.0, 1.05, 1.0))
	_sphere(body, 0.47, coat, Vector3(0, 0.0, -0.62), Vector3(1.0, 1.0, 1.05))
	# neck, leaning forward and up
	var neck := Node3D.new()
	neck.position = Vector3(0, 0.25, 0.78)
	body.add_child(neck)
	_capsule(neck, 0.24, 1.0, coat, Vector3(0, 0.38, 0.28), Vector3(0.62, 0, 0))
	# the head hangs from the top of the neck
	var head := Node3D.new()
	head.name = "head"
	head.position = Vector3(0, 0.82, 0.58)
	neck.add_child(head)
	_capsule(head, 0.2, 0.62, coat, Vector3(0, -0.08, 0.2), Vector3(1.25, 0, 0))
	_sphere(head, 0.17, coat, Vector3(0, 0.0, 0.0))
	_sphere(head, 0.15, _mat(h.coat.darkened(0.12)), Vector3(0, -0.2, 0.46), Vector3(1.0, 0.9, 1.05))   # muzzle
	for sx in [-1.0, 1.0]:
		_sphere(head, 0.032, _mat(Color("1e1a18")), Vector3(sx * 0.15, 0.06, 0.1))   # eyes
		_sphere(head, 0.018, _mat(Color("2a2420")), Vector3(sx * 0.06, -0.24, 0.57))  # nostrils
	if h.blaze:
		_capsule(head, 0.05, 0.4, _mat(Color("f2ead9")), Vector3(0, -0.06, 0.36), Vector3(1.25, 0, 0), Vector3(0.7, 1, 0.5))
	# ears
	var ears := []
	for sx in [-1.0, 1.0]:
		var ear := Node3D.new()
		ear.position = Vector3(sx * 0.1, 0.17, -0.04)
		head.add_child(ear)
		_cyl(ear, 0.0, 0.06, 0.2, coat, Vector3(0, 0.1, 0), Vector3(-0.15, 0, sx * -0.12))
		ears.append(ear)
	# mane: a row of soft tufts down the neck
	for i in 7:
		var t := float(i) / 6.0
		_capsule(neck, 0.075, 0.2, dark, Vector3(0, 0.18 + 0.72 * t + 0.1, 0.05 + 0.45 * t - 0.02 - 0.1), Vector3(0.62 - 0.2 * t, 0, 0), Vector3(1.0, 1.0, 1.2))
	_capsule(head, 0.07, 0.2, dark, Vector3(0, 0.15, 0.06), Vector3(0.3, 0, 0))   # forelock
	# tail swings from the rump
	var tail := Node3D.new()
	tail.name = "tail"
	tail.position = Vector3(0, 0.2, -1.02)
	body.add_child(tail)
	_capsule(tail, 0.07, 0.8, dark, Vector3(0, -0.34, -0.1), Vector3(-0.2, 0, 0), Vector3(1.0, 1.0, 1.3))
	# saddle: a blanket and a leather seat
	_box(body, Vector3(0.78, 0.07, 0.8), _mat(Color("7c9aa0")), Vector3(0, 0.44, -0.02))
	_box(body, Vector3(0.6, 0.1, 0.62), _mat(Color("6b4630")), Vector3(0, 0.51, -0.02))
	_box(body, Vector3(0.6, 0.14, 0.1), _mat(Color("6b4630")), Vector3(0, 0.55, -0.34))
	# legs: hip pivot, upper leg, knee pivot, lower leg, hoof
	var legs := []
	var spots := [Vector3(-0.27, -0.12, 0.62), Vector3(0.27, -0.12, 0.62), Vector3(-0.27, -0.12, -0.62), Vector3(0.27, -0.12, -0.62)]
	var phases := [0.0, 0.3, 0.55, 0.85]   # gallop: back legs, then front legs, one after the other
	for i in 4:
		var hip := Node3D.new()
		hip.position = spots[i]
		body.add_child(hip)
		var front: bool = i < 2
		_capsule(hip, 0.12, 0.62, coat, Vector3(0, -0.28, 0), Vector3.ZERO, Vector3(1.0, 1.0, 1.05))
		var knee := Node3D.new()
		knee.position = Vector3(0, -0.56, 0)
		hip.add_child(knee)
		_cyl(knee, 0.075, 0.055, 0.5, coat, Vector3(0, -0.22, 0))
		_cyl(knee, 0.082, 0.082, 0.18, sock, Vector3(0, -0.46, 0))
		_cyl(knee, 0.09, 0.1, 0.1, hoof, Vector3(0, -0.57, 0.01))
		legs.append({"hip": hip, "knee": knee, "phase": phases[i], "front": front})
	# the rider sits in the saddle
	var rider := Node3D.new()
	rider.name = "rider"
	rider.position = Vector3(0, 0.6, -0.04)
	body.add_child(rider)
	var jacket := _mat(Color("58878a"))
	var skin := _mat(Color("e2b48f"))
	_capsule(rider, 0.2, 0.7, jacket, Vector3(0, 0.38, 0), Vector3(-0.08, 0, 0))
	_sphere(rider, 0.19, skin, Vector3(0, 0.88, 0.04))
	_cyl(rider, 0.16, 0.2, 0.1, _mat(Color("8a4b3a")), Vector3(0, 0.99, 0.04))          # riding hat
	_cyl(rider, 0.12, 0.12, 0.12, _mat(Color("8a4b3a")), Vector3(0, 1.06, 0.04))
	_sphere(rider, 0.026, _mat(Color("1e1a18")), Vector3(-0.07, 0.9, 0.21))
	_sphere(rider, 0.026, _mat(Color("1e1a18")), Vector3(0.07, 0.9, 0.21))
	for sx in [-1.0, 1.0]:
		# arms forward to the reins, legs down the horse's sides
		_capsule(rider, 0.06, 0.55, jacket, Vector3(sx * 0.24, 0.42, 0.22), Vector3(1.1, 0, sx * -0.12))
		_capsule(rider, 0.085, 0.62, _mat(Color("c8b99a")), Vector3(sx * 0.32, 0.0, 0.1), Vector3(-0.1, 0, sx * 0.12))
		_sphere(rider, 0.09, _mat(Color("4d3524")), Vector3(sx * 0.33, -0.3, 0.14), Vector3(1.0, 0.8, 1.4))   # boots
	root.set_meta("legs", legs)
	root.set_meta("body", body)
	root.set_meta("rider", rider)
	root.set_meta("head", head)
	root.set_meta("tail", tail)
	root.set_meta("ears", ears)
	root.set_meta("neck", neck)
	return root
