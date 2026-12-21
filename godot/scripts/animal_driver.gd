class_name AnimalDriver
extends RefCounted
## The animal drivers: our own cartoon characters built from soft round
## shapes, each with its own look you can tell from behind the kart too:
## a lion's mane, an elephant's big ears and trunk, a rabbit's long ears,
## tiger stripes, giraffe spots and a long neck, a fox's bushy tail...
##
## make() returns the driver sitting at its origin (the seat), facing +Z.
## Meta "head" = the head (it looks into turns), "arms" = [left, right] arm
## nodes the kart hangs from its steering wheel.

const LOOKS := {
	# fur, muzzle/face, dark (nose, ear tips, markings), inner ear
	"dog": [Color("b07a4a"), Color("f1dcc0"), Color("3b2a20"), Color("7a4f2e")],
	"cat": [Color("8d939c"), Color("eef0f2"), Color("33363b"), Color("f2a7b8")],
	"lion": [Color("e0a84c"), Color("f6dfb0"), Color("3a2416"), Color("b0622a")],
	"tiger": [Color("ee8a2c"), Color("fbf3e6"), Color("231a14"), Color("f3b6a0")],
	"bear": [Color("8a5a36"), Color("d9b38c"), Color("2a1b12"), Color("5e3a22")],
	"monkey": [Color("7a5034"), Color("efc9a0"), Color("2e1e14"), Color("efc9a0")],
	"rabbit": [Color("e9e4dc"), Color("ffffff"), Color("4a3b36"), Color("f4a6b6")],
	"sloth": [Color("a68a6d"), Color("eadcc6"), Color("4b3627"), Color("8f7458")],
	"fox": [Color("e3712a"), Color("fff6ea"), Color("2b1d17"), Color("3a2a22")],
	"elephant": [Color("9aa3ad"), Color("b6bec7"), Color("3a3f46"), Color("e3b2b8")],
	"giraffe": [Color("eec15a"), Color("f6e3b0"), Color("6e3f1e"), Color("c98d3a")],
}

static var _shader: Shader

static func _fur(c: Color, mode := 0, mark := Color.BLACK, scale := 1.0) -> Material:
	if mode == 0:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.95
		return m
	if _shader == null:
		_shader = load("res://shaders/fur.gdshader")
	var sm := ShaderMaterial.new()
	sm.shader = _shader
	sm.set_shader_parameter("base", c)
	sm.set_shader_parameter("mark", mark)
	sm.set_shader_parameter("mode", mode)
	sm.set_shader_parameter("scale", scale)
	return sm

static func _ball(parent: Node3D, r: float, pos: Vector3, mat: Material, sc := Vector3.ONE, seg := 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = seg
	sm.rings = seg / 2
	mi.mesh = sm
	mi.position = pos
	mi.scale = sc
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _caps(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = maxf(h, r * 2.0)
	cm.radial_segments = 12
	cm.rings = 4
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _cone(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, top := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = top
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _plain(c: Color, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

## Two big cartoon eyes on the front of a head of radius r (at head origin).
static func _eyes(head: Node3D, r: float, spread := 0.38, up := 0.18, size := 1.0) -> void:
	var white := _plain(Color(1, 1, 1), 0.3)
	var black := _plain(Color(0.06, 0.06, 0.08), 0.2)
	for sx in [-1.0, 1.0]:
		var at := Vector3(sx * r * spread, r * up, 0.0)
		at.z = sqrt(maxf(r * r - at.x * at.x - at.y * at.y, 0.0)) * 0.93
		_ball(head, r * 0.24 * size, at, white, Vector3(1, 1.1, 0.7))
		_ball(head, r * 0.13 * size, at + Vector3(0, -r * 0.02, r * 0.11), black)
		_ball(head, r * 0.045 * size, at + Vector3(r * 0.05, r * 0.06, r * 0.17), white)

static func make(id: String, scarf: Color) -> Node3D:
	var look: Array = LOOKS.get(id, LOOKS["dog"])
	var fur_c: Color = look[0]
	var face_c: Color = look[1]
	var dark_c: Color = look[2]
	var ear_c: Color = look[3]
	var pattern := 0
	if id == "tiger":
		pattern = 1
	elif id == "giraffe":
		pattern = 2
	var fur := _fur(fur_c, pattern, dark_c, 1.0)
	var face := _plain(face_c, 0.95)
	var dark := _plain(dark_c, 0.7)
	var inner := _plain(ear_c, 0.95)
	var root := Node3D.new()
	root.name = "animal_" + id
	# body: a round tummy sitting on the seat, a scarf in the kart's colour
	var big := id in ["elephant", "bear"]
	var body_r := 0.27 if big else 0.23
	_caps(root, body_r, 0.66, Vector3(0, 0.3, -0.02), fur, Vector3(-0.12, 0, 0))
	_ball(root, body_r * 0.82, Vector3(0, 0.26, body_r * 0.45), face, Vector3(1, 1.1, 0.6))
	var scarf_mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = body_r * 0.62
	tm.outer_radius = body_r * 1.05
	tm.rings = 16
	tm.ring_segments = 8
	scarf_mi.mesh = tm
	scarf_mi.position = Vector3(0, 0.58, -0.04)
	scarf_mi.material_override = _plain(scarf, 0.8)
	root.add_child(scarf_mi)
	var tail_end := _caps(root, 0.05, 0.3, Vector3(0, 0.22, -0.32), _plain(scarf, 0.8), Vector3(1.1, 0, 0.3))   # scarf end flapping behind
	tail_end.name = "scarf_end"
	# neck (long for the giraffe) and head
	var head_y := 0.86
	if id == "giraffe":
		_caps(root, 0.1, 0.75, Vector3(0, 0.88, 0.02), fur, Vector3(0.12, 0, 0))
		head_y = 1.3
	var head := Node3D.new()
	head.name = "head"
	head.position = Vector3(0, head_y, 0.04)
	root.add_child(head)
	root.set_meta("head", head)
	var hr := 0.27
	match id:
		"elephant": hr = 0.3
		"giraffe": hr = 0.22
		"rabbit", "cat", "fox": hr = 0.25
	_ball(head, hr, Vector3.ZERO, fur, Vector3(1.0, 0.95, 0.95), 20)
	_eyes(head, hr)
	# --- each animal's own features
	match id:
		"dog":
			_ball(head, hr * 0.5, Vector3(0, -hr * 0.3, hr * 0.78), face, Vector3(1.1, 0.8, 0.9))
			_ball(head, hr * 0.17, Vector3(0, -hr * 0.12, hr * 1.18), dark)
			_ball(head, hr * 0.13, Vector3(hr * 0.08, -hr * 0.62, hr * 0.98), _plain(Color("ff6f91")), Vector3(1, 0.4, 1.3))  # tongue
			for sx in [-1.0, 1.0]:
				var ear := _caps(head, hr * 0.22, hr * 1.2, Vector3(sx * hr * 0.88, -hr * 0.15, -hr * 0.05), _plain(ear_c, 0.95), Vector3(0, 0, sx * 0.35))
				ear.scale = Vector3(1, 1, 0.45)
			_ball(root, 0.06, Vector3(0, 0.18, -0.36), fur)  # wagging tail stub
		"cat":
			_ball(head, hr * 0.42, Vector3(0, -hr * 0.32, hr * 0.78), face, Vector3(1.2, 0.75, 0.8))
			_ball(head, hr * 0.1, Vector3(0, -hr * 0.13, hr * 1.0), _plain(Color("f08aa2")))
			for sx in [-1.0, 1.0]:
				_cone(head, hr * 0.32, hr * 0.62, Vector3(sx * hr * 0.55, hr * 0.85, -hr * 0.05), fur, Vector3(0, 0, -sx * 0.32))
				_cone(head, hr * 0.18, hr * 0.42, Vector3(sx * hr * 0.55, hr * 0.82, hr * 0.06), inner, Vector3(0, 0, -sx * 0.32))
				for k in 3:
					_cone(head, 0.006, hr * 1.1, Vector3(sx * hr * 0.6, -hr * (0.22 + k * 0.09), hr * 0.9), dark, Vector3(0, 0, PI * 0.5 + sx * (k - 1) * 0.15), 0.006)
			var tail := _caps(root, 0.05, 0.6, Vector3(0.12, 0.45, -0.34), fur, Vector3(-0.4, 0, -0.3))
			tail.name = "tail"
		"lion":
			# the big mane all round the head (seen from behind too)
			var mane := _plain(Color("a8541f"), 0.95)
			for k in 14:
				var a := TAU * k / 14.0
				_ball(head, hr * 0.42, Vector3(cos(a) * hr * 0.95, sin(a) * hr * 0.95, -hr * 0.18), mane)
			_ball(head, hr * 1.05, Vector3(0, 0, -hr * 0.35), mane, Vector3(1, 1, 0.7))
			_ball(head, hr * 0.48, Vector3(0, -hr * 0.3, hr * 0.78), face, Vector3(1.15, 0.8, 0.85))
			_ball(head, hr * 0.15, Vector3(0, -hr * 0.12, hr * 1.12), dark, Vector3(1.2, 0.8, 1))
			for sx in [-1.0, 1.0]:
				_ball(head, hr * 0.2, Vector3(sx * hr * 0.6, hr * 0.78, hr * 0.05), fur, Vector3(1, 1, 0.6))
			var tail := _caps(root, 0.035, 0.6, Vector3(0, 0.25, -0.42), fur, Vector3(-1.0, 0, 0))
			_ball(tail, 0.08, Vector3(0, 0.3, 0), mane)
		"tiger":
			_ball(head, hr * 0.48, Vector3(0, -hr * 0.3, hr * 0.78), face, Vector3(1.2, 0.8, 0.85))
			_ball(head, hr * 0.14, Vector3(0, -hr * 0.12, hr * 1.12), _plain(Color("e0717a")), Vector3(1.2, 0.8, 1))
			for sx in [-1.0, 1.0]:
				_ball(head, hr * 0.22, Vector3(sx * hr * 0.62, hr * 0.75, 0.0), fur, Vector3(1, 1, 0.55))
				_ball(head, hr * 0.12, Vector3(sx * hr * 0.62, hr * 0.75, hr * 0.06), inner, Vector3(1, 1, 0.4))
			var tail := _caps(root, 0.05, 0.7, Vector3(0.1, 0.35, -0.38), fur, Vector3(-0.7, 0, -0.4))
			tail.name = "tail"
		"bear":
			_ball(head, hr * 0.5, Vector3(0, -hr * 0.3, hr * 0.75), face, Vector3(1.1, 0.85, 0.9))
			_ball(head, hr * 0.2, Vector3(0, -hr * 0.1, hr * 1.12), dark, Vector3(1.3, 0.9, 1))
			for sx in [-1.0, 1.0]:
				_ball(head, hr * 0.27, Vector3(sx * hr * 0.68, hr * 0.7, -hr * 0.05), fur, Vector3(1, 1, 0.6))
				_ball(head, hr * 0.15, Vector3(sx * hr * 0.68, hr * 0.7, hr * 0.05), inner, Vector3(1, 1, 0.4))
		"monkey":
			# heart-shaped face mask, big round ears, curly tail
			for sx in [-1.0, 1.0]:
				_ball(head, hr * 0.42, Vector3(sx * hr * 0.25, hr * 0.12, hr * 0.62), face, Vector3(1, 1.1, 0.6))
				_ball(head, hr * 0.34, Vector3(sx * hr * 1.0, hr * 0.05, 0.0), fur, Vector3(0.45, 1, 1))
				_ball(head, hr * 0.24, Vector3(sx * hr * 1.06, hr * 0.05, 0.02), face, Vector3(0.35, 1, 1))
			_ball(head, hr * 0.52, Vector3(0, -hr * 0.35, hr * 0.7), face, Vector3(1.2, 0.85, 0.85))
			for sx in [-1.0, 1.0]:
				_ball(head, hr * 0.05, Vector3(sx * hr * 0.1, -hr * 0.22, hr * 1.12), dark)
			var curl := Node3D.new()
			curl.position = Vector3(0, 0.3, -0.36)
			root.add_child(curl)
			for k in 7:
				var a := k * 0.75
				_ball(curl, 0.045, Vector3(0, sin(a) * 0.14 + k * 0.05, -cos(a) * 0.14 - 0.1), fur)
		"rabbit":
			_ball(head, hr * 0.42, Vector3(0, -hr * 0.32, hr * 0.78), face, Vector3(1.2, 0.8, 0.8))
			_ball(head, hr * 0.11, Vector3(0, -hr * 0.12, hr * 1.06), _plain(Color("f28aa5")))
			for sx in [-1.0, 1.0]:
				_cone(head, hr * 0.012 + 0.03, hr * 0.32, Vector3(sx * hr * 0.09, -hr * 0.62, hr * 0.9), _plain(Color(1, 1, 1), 0.3), Vector3(0, 0, 0), 0.03)  # teeth
				var ear := _caps(head, hr * 0.2, hr * 1.7, Vector3(sx * hr * 0.32, hr * 1.55, -hr * 0.1), fur, Vector3(-0.15, 0, -sx * 0.12))
				ear.scale = Vector3(1, 1, 0.55)
				var ein := _caps(head, hr * 0.11, hr * 1.35, Vector3(sx * hr * 0.32, hr * 1.55, -hr * 0.02), inner, Vector3(-0.15, 0, -sx * 0.12))
				ein.scale = Vector3(1, 1, 0.4)
			_ball(root, 0.09, Vector3(0, 0.15, -0.33), _plain(Color(1, 1, 1), 0.95))  # cotton tail
		"sloth":
			# pale face with the dark sleepy eye patches and a little smile
			_ball(head, hr * 0.8, Vector3(0, -hr * 0.05, hr * 0.38), face, Vector3(1.1, 0.95, 0.7))
			for sx in [-1.0, 1.0]:
				var patch := _ball(head, hr * 0.26, Vector3(sx * hr * 0.4, hr * 0.08, hr * 0.8), dark, Vector3(1.5, 0.75, 0.45))
				patch.rotation.z = -sx * 0.4
			_ball(head, hr * 0.13, Vector3(0, -hr * 0.18, hr * 1.02), dark, Vector3(1.3, 0.9, 1))
			var smile := MeshInstance3D.new()
			var sm := TorusMesh.new()
			sm.inner_radius = hr * 0.16
			sm.outer_radius = hr * 0.2
			smile.mesh = sm
			smile.material_override = dark
			smile.position = Vector3(0, -hr * 0.42, hr * 0.88)
			smile.rotation = Vector3(PI * 0.5 + 0.3, 0, 0)
			smile.scale = Vector3(1, 1, 0.5)
			head.add_child(smile)
			# shaggy fur on top
			for k in 5:
				_ball(head, hr * 0.25, Vector3((k - 2) * hr * 0.3, hr * 0.85, -hr * 0.1), fur)
		"fox":
			# pointy snout with a white chin, tall ears with dark tips, bushy tail
			_cone(head, hr * 0.42, hr * 0.85, Vector3(0, -hr * 0.22, hr * 0.95), face, Vector3(PI * 0.5, 0, 0))
			_ball(head, hr * 0.1, Vector3(0, -hr * 0.22, hr * 1.38), dark)
			for sx in [-1.0, 1.0]:
				_ball(head, hr * 0.4, Vector3(sx * hr * 0.45, -hr * 0.32, hr * 0.55), face, Vector3(1, 0.8, 0.8))
				_cone(head, hr * 0.32, hr * 0.85, Vector3(sx * hr * 0.55, hr * 0.95, -hr * 0.05), fur, Vector3(0, 0, -sx * 0.25))
				_cone(head, hr * 0.14, hr * 0.32, Vector3(sx * hr * 0.67, hr * 1.25, -hr * 0.05), dark, Vector3(0, 0, -sx * 0.25))
			var tail := Node3D.new()
			tail.name = "tail"
			tail.position = Vector3(0.12, 0.3, -0.38)
			tail.rotation = Vector3(-0.9, 0, -0.35)
			root.add_child(tail)
			_ball(tail, 0.15, Vector3(0, 0.2, 0), fur, Vector3(1, 2.0, 1))
			_ball(tail, 0.1, Vector3(0, 0.52, 0), face, Vector3(1, 1.3, 1))
		"elephant":
			# huge flappy ears, a trunk curling up, little tusks
			for sx in [-1.0, 1.0]:
				var ear := _ball(head, hr * 0.75, Vector3(sx * hr * 1.05, hr * 0.05, -hr * 0.2), fur, Vector3(0.22, 1.0, 0.95))
				ear.rotation.y = sx * 0.5
				ear.name = "ear_l" if sx < 0 else "ear_r"
				var ein := _ball(head, hr * 0.55, Vector3(sx * hr * 1.08, hr * 0.02, -hr * 0.1), inner, Vector3(0.15, 1.0, 0.9))
				ein.rotation.y = sx * 0.5
				_cone(head, 0.035, hr * 0.5, Vector3(sx * hr * 0.32, -hr * 0.55, hr * 0.75), _plain(Color("fffaf0"), 0.4), Vector3(0.9, 0, -sx * 0.2), 0.01)
			var trunk := Node3D.new()
			trunk.position = Vector3(0, -hr * 0.15, hr * 0.85)
			head.add_child(trunk)
			for k in 8:
				var a := k * 0.28
				var rr := hr * (0.24 - k * 0.016)
				_ball(trunk, rr, Vector3(0, -sin(a) * hr * 1.0 + k * hr * 0.03, (1.0 - cos(a)) * hr * 0.4 + k * hr * 0.11), fur)
		"giraffe":
			# long face, little horns with round tips, small ears, spotty neck
			_ball(head, hr * 0.62, Vector3(0, -hr * 0.35, hr * 0.72), face, Vector3(0.95, 0.85, 1.25))
			for sx in [-1.0, 1.0]:
				_ball(head, hr * 0.06, Vector3(sx * hr * 0.18, -hr * 0.35, hr * 1.45), dark)
				_cone(head, 0.035, hr * 0.7, Vector3(sx * hr * 0.32, hr * 1.1, -hr * 0.1), dark, Vector3(0, 0, -sx * 0.15), 0.03)
				_ball(head, 0.055, Vector3(sx * hr * 0.37, hr * 1.45, -hr * 0.1), dark)
				var ear := _caps(head, hr * 0.14, hr * 0.6, Vector3(sx * hr * 0.85, hr * 0.5, -hr * 0.15), fur, Vector3(0, 0, -sx * 1.1))
				ear.scale = Vector3(1, 1, 0.5)
			var mane2 := _plain(Color("8a4b22"), 0.95)
			for k in 5:
				_ball(root, 0.045, Vector3(0, 0.65 + k * 0.14, -0.08), mane2)
	# arms (the kart hangs these from its steering wheel): fur sleeves with paws
	var arms := []
	for sx in [1.0, -1.0]:
		var arm := Node3D.new()
		arm.name = "arm_l" if sx > 0 else "arm_r"
		_caps(arm, 0.07 if not big else 0.085, 0.6, Vector3(0, -0.27, 0), fur)
		_ball(arm, 0.085 if not big else 0.1, Vector3(0, 0.0, 0), face if id in ["monkey", "sloth"] else fur)
		arms.append(arm)
	root.set_meta("arms", arms)
	return root
