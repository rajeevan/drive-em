class_name Effects
extends Node3D
## Little one-shot particle bursts: confetti, hearts, sparkles, balloon bits, bubbles.

var _heart_mesh: Mesh
var _quad_mat: StandardMaterial3D

func _ready() -> void:
	var hs: Node3D = load(GameData.K + "platformer/heart.glb").instantiate()
	var mi := hs.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_heart_mesh = mi.mesh
	hs.free()
	_quad_mat = StandardMaterial3D.new()
	_quad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_quad_mat.vertex_color_use_as_albedo = true
	_quad_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_quad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

func _burst(pos: Vector3, mesh: Mesh, amount: int, life: float, speed: Vector2, colours: Array, gravity := -9.0, spread := 60.0, scale_range := Vector2(1, 1)) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = Vector3(0, gravity, 0)
	p.angular_velocity_min = -360
	p.angular_velocity_max = 360
	p.scale_amount_min = scale_range.x
	p.scale_amount_max = scale_range.y
	p.position = pos
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in colours.size():
		offs.append(float(i) / maxf(1.0, colours.size() - 1))
		cols.append(colours[i])
	if colours.size() == 1:
		offs.append(1.0)
		cols.append(colours[0])
	g.offsets = offs
	g.colors = cols
	p.color_initial_ramp = g
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = fade
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.5).timeout.connect(p.queue_free)
	return p

func _quad(sz: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(sz, sz * 0.6)
	q.material = _quad_mat
	return q

func confetti(pos: Vector3, amount := 70) -> void:
	_burst(pos + Vector3(0, 1.5, 0), _quad(0.35), amount, 2.2, Vector2(6, 12),
		[Color("ff4d4d"), Color("ffd60a"), Color("5ad65a"), Color("2ec4f6"), Color("b15cff"), Color("ff6fb5")], -7.0, 70.0)

func hearts(pos: Vector3) -> void:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.emission_enabled = true
	m.emission = Color(1, 0.2, 0.4)
	m.emission_energy_multiplier = 0.6
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var hm: Mesh = _heart_mesh.duplicate()
	hm.surface_set_material(0, m)
	_burst(pos + Vector3(0, 1.5, 0), hm, 40, 2.0, Vector2(5, 11),
		[Color("ff4d6d"), Color("ff8fab"), Color("ffb3c6"), Color("ff006e")], -5.0, 80.0, Vector2(1.5, 3.5))

func sparkle(pos: Vector3, colour := Color(1, 0.9, 0.3)) -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = _quad_mat
	_burst(pos + Vector3(0, 1.2, 0), sm, 30, 1.0, Vector2(3, 8), [colour, Color.WHITE], -4.0, 90.0)

func pop(pos: Vector3, colour: Color) -> void:
	_burst(pos, _quad(0.5), 26, 1.0, Vector2(4, 9), [colour, colour.lightened(0.3)], -10.0, 180.0)

func splash(pos: Vector3, colour: Color) -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = _quad_mat
	_burst(pos + Vector3(0, 0.3, 0), sm, 40, 1.2, Vector2(4, 8), [colour, colour.lightened(0.2)], -14.0, 50.0)

func bubbles(pos: Vector3) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.97, 1.0, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	m.rim_enabled = true
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	sm.material = m
	_burst(pos + Vector3(0, 1.0, 0), sm, 40, 2.5, Vector2(1, 4), [Color.WHITE], 1.0, 80.0, Vector2(0.5, 1.6))

## Little leaves flying everywhere (driving through a leaf pile).
func leaves(pos: Vector3, cols: Array) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.2)
	q.material = _quad_mat
	_burst(pos + Vector3(0, 0.5, 0), q, 70, 2.4, Vector2(4, 10), cols, -3.0, 75.0, Vector2(0.7, 1.4))

## A small dust puff (driving over a stone).
func puff(pos: Vector3) -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = _quad_mat
	_burst(pos + Vector3(0, 0.2, 0), sm, 8, 0.6, Vector2(1, 2.5), [Color(0.85, 0.8, 0.7, 0.7)], 1.0, 60.0)
