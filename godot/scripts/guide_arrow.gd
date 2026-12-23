class_name GuideArrow
extends Node3D
## A big friendly arrow floating just ahead of the car, pointing the way to go
## (to the cheeky car, the rival or the nearest star).

const HEIGHT := 3.3   # above the car roof

var _alpha := 0.0
var _dir := Vector2(0, 1)
var _t := 0.0
var _mat: StandardMaterial3D

func _ready() -> void:
	# a flat arrow shape pointing along +Z, with a little thickness
	var outline := [Vector2(0, 2.3), Vector2(1.9, 0.2), Vector2(0.75, 0.2), Vector2(0.75, -1.7),
		Vector2(-0.75, -1.7), Vector2(-0.75, 0.2), Vector2(-1.9, 0.2)]
	var poly := CSGPolygon3D.new()
	var pts := PackedVector2Array()
	for p in outline:
		pts.append(Vector2(p.x, p.y))
	poly.polygon = pts
	poly.depth = 0.35
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(1.0, 0.8, 0.25)
	_mat.emission_enabled = true
	_mat.emission = Color(1.0, 0.7, 0.1)
	_mat.emission_energy_multiplier = 0.35
	_mat.roughness = 0.9
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	poly.material = _mat
	# CSG polygons lie in X/Y and extrude along Z: turn it to lie flat, tip along +Z
	poly.rotation.x = PI * 0.5
	add_child(poly)
	var mi := MeshInstance3D.new()
	add_child(mi)
	poly.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	visible = false

## The arrow floats above the car and turns to face the camera, so it reads the
## same from every view (a flat arrow would be edge-on from a low camera).
func update_guide(dt: float, car: Vector2, target) -> void:
	_t += dt
	var want := 0.0
	if target != null:
		want = 1.0
		var d: Vector2 = (target as Vector2) - car
		if d.length() > 0.01:
			var nd := d.normalized()
			_dir = _dir.slerp(nd, minf(1.0, dt * 6.0)) if _alpha > 0.05 else nd
	_alpha = move_toward(_alpha, want, dt * 3.0)
	visible = _alpha > 0.01
	if not visible:
		return
	var pulse := 0.05 * sin(_t * 6.0)
	# lit evenly (the sun would leave it in shade when it faces the camera)
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var p := car + _dir * 1.5
	position = Vector3(p.x, HEIGHT + sin(_t * 4.0) * 0.15, p.y)
	var cam := get_viewport().get_camera_3d()
	var n := Vector3.UP
	var scale := 0.5
	if cam != null:
		n = (cam.global_position - position).normalized()
		# keep the same size on screen: further cameras get a bigger arrow
		scale = 0.5 * clampf(cam.global_position.distance_to(position) / 12.0, 1.0, 2.5)
	var d3 := Vector3(_dir.x, 0.0, _dir.y)
	var tip := d3 - n * d3.dot(n)
	if tip.length() < 0.05:
		tip = Vector3.UP - n * n.y
	tip = tip.normalized()
	basis = Basis(n.cross(tip), n, tip).scaled(Vector3.ONE * (scale + pulse))
	_mat.albedo_color.a = _alpha
