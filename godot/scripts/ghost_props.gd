class_name GhostProps
extends RefCounted
## The little hand-made things of the Ghost Town: glowing jack-o-lantern pumpkins and
## gravestones. Each is one small mesh, so a whole graveyard is a single draw call.

static var _pumpkin: ArrayMesh
static var _graves := {}

static func _mat(c: Color, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m

## A fat orange pumpkin (about 1.6 m wide) with a glowing, grinning face on its +Z side.
static func pumpkin() -> ArrayMesh:
	if _pumpkin != null:
		return _pumpkin
	var mesh := ArrayMesh.new()
	# body: a squashed ball with ribs
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 20
	sm.rings = 10
	var arrays := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in verts.size():
		var v := verts[i]
		var rib := 1.0 + 0.07 * cos(atan2(v.z, v.x) * 8.0) * (1.0 - absf(v.y) * 0.6)
		verts[i] = Vector3(v.x * rib, v.y * 0.78, v.z * rib) * 0.8
		norms[i] = Vector3(norms[i].x, norms[i].y * 1.2, norms[i].z).normalized()
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _mat(Color("f07a1a"), 0.45))
	# stem
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.16
	cm.height = 0.34
	cm.radial_segments = 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(cm, 0, Transform3D(Basis(Vector3.FORWARD, 0.25), Vector3(0.0, 0.62, 0.0)))
	mesh = _add(mesh, st.commit(), _mat(Color("5b7a2e")))
	# face: eyes and a zig-zag grin, glowing yellow, sitting on the front of the ball
	var fs := SurfaceTool.new()
	fs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.0, 1.0]:
		_tri(fs, Vector2(sx * 0.42, 0.34), Vector2(sx * 0.14, 0.34), Vector2(sx * 0.28, 0.08))
	var mouth := [Vector2(-0.42, -0.12), Vector2(-0.28, -0.3), Vector2(-0.14, -0.14), Vector2(0.0, -0.32),
		Vector2(0.14, -0.14), Vector2(0.28, -0.3), Vector2(0.42, -0.12)]
	for i in mouth.size() - 1:
		var a: Vector2 = mouth[i]
		var b: Vector2 = mouth[i + 1]
		_tri(fs, a, b, a + Vector2(0, 0.1))
		_tri(fs, b, b + Vector2(0, 0.1), a + Vector2(0, 0.1))
	mesh = _add(mesh, fs.commit(), _mat(Color("ffd23f"), 3.0))
	_pumpkin = mesh
	return _pumpkin

static func _add(mesh: ArrayMesh, src: Mesh, mat: Material) -> ArrayMesh:
	var idx := mesh.get_surface_count()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(0))
	mesh.surface_set_material(idx, mat)
	return mesh

## One triangle laid on the front of the pumpkin ball (xy = where on the face).
static func _tri(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2) -> void:
	for p in [a, b, c]:
		var y: float = p.y / 0.78 / 0.8   # undo the squash so the point sits on the ball
		var x: float = p.x / 0.8
		var zz := sqrt(maxf(1.0 - x * x - y * y, 0.02)) * 0.8
		st.set_normal(Vector3(p.x, p.y, zz).normalized())
		st.add_vertex(Vector3(p.x, p.y, zz + 0.012))

## A gravestone about a metre high: kind 0 rounded top, kind 1 a cross.
static func grave(kind: int) -> ArrayMesh:
	if _graves.has(kind):
		return _graves[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind == 0:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.95, 0.9, 0.28)
		st.append_from(bm, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)))
		var cm := CylinderMesh.new()
		cm.top_radius = 0.475
		cm.bottom_radius = 0.475
		cm.height = 0.28
		cm.radial_segments = 12
		st.append_from(cm, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.9, 0)))
	else:
		var a := BoxMesh.new()
		a.size = Vector3(0.3, 1.3, 0.26)
		st.append_from(a, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.65, 0)))
		var b := BoxMesh.new()
		b.size = Vector3(0.85, 0.28, 0.26)
		st.append_from(b, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 0)))
	var m := st.commit()
	m.surface_set_material(0, _mat(Color("7d7794") if kind == 0 else Color("6d6884")))
	_graves[kind] = m
	return m
