class_name MeshQuads
extends RefCounted
## Collects quads for one ArrayMesh drawn with the stack shader. The vertex
## colour carries height, kind and shade (see shaders/stack.gdshader).

var verts := PackedVector2Array()
var uvs := PackedVector2Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()

func count() -> int:
	return verts.size() / 4

func _push(p: Vector2, uv: Vector2, c: Color) -> void:
	verts.append(p)
	uvs.append(uv)
	cols.append(c)

func _tri_pair() -> void:
	var b := verts.size() - 4
	idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

## Flat picture at height h; r is in model space, mapped by xf after scaling by k.
func add_flat(xf: Transform2D, r: Rect2, k: float, uv: Rect2, h: float, shade: float, kind := 0.0) -> void:
	var c := Color(shade, 0.0, clampf(h / Baked.HMAX, 0.0, 1.0), kind)
	_push(xf * (r.position * k), uv.position, c)
	_push(xf * (Vector2(r.end.x, r.position.y) * k), Vector2(uv.end.x, uv.position.y), c)
	_push(xf * (r.end * k), uv.end, c)
	_push(xf * (Vector2(r.position.x, r.end.y) * k), Vector2(uv.position.x, uv.end.y), c)
	_tri_pair()

## A wall standing from h0 to h1 along the ground line a-b (a = left of the picture), facing n (model space).
## n is the outward normal in the mesh's own space (the shader turns it with the node).
func add_wall(a: Vector2, b: Vector2, h0: float, h1: float, n: Vector2, uv: Rect2) -> void:
	var nc := n * 0.5 + Vector2(0.5, 0.5)
	var c0 := Color(nc.x, nc.y, clampf(h0 / Baked.HMAX, 0.0, 1.0), 1.0)
	var c1 := Color(nc.x, nc.y, clampf(h1 / Baked.HMAX, 0.0, 1.0), 1.0)
	_push(a, Vector2(uv.position.x, uv.end.y), c0)
	_push(b, uv.end, c0)
	_push(b, Vector2(uv.end.x, uv.position.y), c1)
	_push(a, uv.position, c1)
	_tri_pair()

func build() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func clear() -> void:
	verts.clear(); uvs.clear(); cols.clear(); idx.clear()

## Any four-cornered piece with its own height at each corner (ramps).
## kind 0: n.x = shade. kind 1: n = outward normal (a wall).
func add_quad(p: Array, uv: Rect2, h: Array, kind: float, n := Vector2(1, 0)) -> void:
	var uvs4 := [uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]
	for i in 4:
		var c: Color
		if kind > 0.75:
			var nc := n * 0.5 + Vector2(0.5, 0.5)
			c = Color(nc.x, nc.y, clampf(float(h[i]) / Baked.HMAX, 0.0, 1.0), 1.0)
		else:
			c = Color(n.x, 0.0, clampf(float(h[i]) / Baked.HMAX, 0.0, 1.0), kind)
		_push(p[i], uvs4[i], c)
	_tri_pair()

## A box standing on the ground: four walls and a lid. xf places the box's own
## space (centre at the origin, half size hx, hz); uv = a spot on a colour texture.
func add_box(xf: Transform2D, hx: float, hz: float, h0: float, h1: float, uv: Rect2, lid_uv := Rect2()) -> void:
	var c := [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	var w := []
	for v in c:
		w.append(xf * v)
	var normals := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
	for i in 4:
		var a: Vector2 = w[(i + 1) % 4]
		var b: Vector2 = w[i]
		var n: Vector2 = xf.basis_xform(normals[i]).normalized()
		add_wall(a, b, h0, h1, n, uv)
	if lid_uv.size == Vector2.ZERO:
		lid_uv = uv
	add_quad(w, lid_uv, [h1, h1, h1, h1], 0.0, Vector2(1.0, 0))
