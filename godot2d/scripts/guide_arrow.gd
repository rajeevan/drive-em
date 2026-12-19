class_name GuideArrow
extends Node2D
## A big friendly arrow floating just ahead of the car, pointing the way to go.
## Drawn on the map, so it lies flat and turns with the view like the road does.

const DIST := 6.5     # how far from the car it floats
const HEIGHT := 2.2   # how high it floats

var _alpha := 0.0
var _dir := Vector2(0, 1)
var _t := 0.0
var _pts: PackedVector2Array

func _ready() -> void:
	z_index = World.Z_FX
	# an arrow pointing along +y (world forward), about 4 m long
	_pts = PackedVector2Array([Vector2(0, 2.3), Vector2(1.9, 0.2), Vector2(0.75, 0.2), Vector2(0.75, -1.7),
		Vector2(-0.75, -1.7), Vector2(-0.75, 0.2), Vector2(-1.9, 0.2)])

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
	var bob := sin(_t * 4.0) * 0.35
	position = View.lifted(car + _dir * DIST, HEIGHT + bob)
	rotation = atan2(-_dir.x, _dir.y)
	var pulse := 1.0 + 0.08 * sin(_t * 6.0)
	scale = Vector2.ONE * pulse
	queue_redraw()

func _draw() -> void:
	var a := _alpha
	# shadow-ish outline, then the yellow arrow with a lighter middle
	var outline := PackedVector2Array()
	for p in _pts:
		outline.append(p * 1.18 + Vector2(0, -0.12))
	draw_colored_polygon(outline, Color(0.15, 0.1, 0.05, 0.55 * a))
	draw_colored_polygon(_pts, Color(1.0, 0.78, 0.1, 0.95 * a))
	var inner := PackedVector2Array()
	for p in _pts:
		inner.append(p * 0.55 + Vector2(0, 0.25))
	draw_colored_polygon(inner, Color(1.0, 0.95, 0.55, 0.9 * a))
