class_name LeafLayer
extends Node2D
## Lots of little fallen leaves, built once into a single mesh (one cheap draw).

var leaves: Array = []   # [pos, angle, size, colour]
var _mesh: ArrayMesh

func _draw() -> void:
	if _mesh == null:
		_build()
	if _mesh != null:
		draw_mesh(_mesh, null)

func queue_rebuild() -> void:
	_mesh = null
	queue_redraw()

func _build() -> void:
	if leaves.is_empty():
		return
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	for l in leaves:
		var p: Vector2 = l[0]
		var a: float = l[1]
		var s: float = l[2]
		var c: Color = l[3]
		var fwd := Vector2(cos(a), sin(a)) * s
		var side := Vector2(-fwd.y, fwd.x) * 0.45
		var q := [p - fwd, p - fwd * 0.3 + side, p + fwd, p - fwd * 0.3 - side]
		# two triangles for the leaf, the middle a touch darker like a vein
		verts.append_array(PackedVector2Array([q[0], q[1], q[2], q[0], q[2], q[3]]))
		var d := c.darkened(0.12)
		cols.append_array(PackedColorArray([d, c, d, d, d, c]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
