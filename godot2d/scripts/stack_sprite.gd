class_name StackSprite
extends Node2D
## A baked model that moves: a car, an animal, a crate you can push.
## Its slices are one mesh drawn with the stack shader; its shadow is a
## second mesh drawn on the ground.

var body: MeshInstance2D
var shadow: MeshInstance2D
var mat: ShaderMaterial
var shadow_mat: ShaderMaterial
var key := ""
var size := Vector2.ONE     # footprint (model space, after scale)
var tall := 1.0
var lift := 0.0:
	set(v):
		lift = v
		if mat != null:
			mat.set_shader_parameter("lift", v)

func setup(model_key: String, k := 1.0, z := World.Z_DYN, with_shadow := true) -> StackSprite:
	key = model_key
	for c in get_children():
		c.queue_free()
	if shadow != null and is_instance_valid(shadow):
		shadow.queue_free()
		shadow = null
	var m := Baked.info(model_key)
	if m.is_empty():
		push_warning("no baked model " + model_key)
		return self
	var out := {}
	Baked.add(out, model_key, Transform2D.IDENTITY, k, 0.0, with_shadow)
	var fp := Baked.footprint(model_key)
	size = fp.size * k
	tall = float(m.h) * k
	mat = Baked.material()
	var merged := MeshQuads.new()
	var page := -1
	for band in [Baked.Band.LOW, Baked.Band.MID, Baked.Band.HIGH]:
		if out.has(band):
			for p in out[band]:
				page = p
				var q: MeshQuads = out[band][p]
				_append(merged, q)
	body = MeshInstance2D.new()
	body.mesh = merged.build()
	body.texture = Baked.pages[page]
	body.material = mat
	body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	body.z_index = z
	body.z_as_relative = false
	add_child(body)
	if with_shadow and out.has(Baked.Band.SHADOW):
		for p in out[Baked.Band.SHADOW]:
			shadow = MeshInstance2D.new()
			shadow.mesh = (out[Baked.Band.SHADOW][p] as MeshQuads).build()
			shadow.texture = Baked.pages[p]
			shadow_mat = Baked.material()
			shadow.material = shadow_mat
			if World.shadows != null:
				World.shadows.add_child(shadow)
				shadow.visible = false
				tree_exiting.connect(shadow.queue_free)
			else:
				add_child(shadow)
	return self

static func _append(dst: MeshQuads, src: MeshQuads) -> void:
	var base := dst.verts.size()
	dst.verts.append_array(src.verts)
	dst.uvs.append_array(src.uvs)
	dst.cols.append_array(src.cols)
	for i in src.idx:
		dst.idx.append(i + base)

func set_paint(c: Color, on: bool) -> void:
	mat.set_shader_parameter("paint", Color(c.r, c.g, c.b, 1.0 if on else 0.0))

func set_flash(c: Color, amount: float) -> void:
	mat.set_shader_parameter("flash", Color(c.r, c.g, c.b, amount))

func set_fade(f: float) -> void:
	mat.set_shader_parameter("fade", f)
	if shadow_mat != null:
		shadow_mat.set_shader_parameter("fade", f)

## Places it: world position, heading in the 3D sense (0 = facing +Z).
func place(p: Vector2, heading: float) -> void:
	position = p
	rotation = -heading
	if shadow != null and shadow.get_parent() != self:
		shadow.position = p
		shadow.rotation = -heading
		shadow.visible = is_visible_in_tree()
