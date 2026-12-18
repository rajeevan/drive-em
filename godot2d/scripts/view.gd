class_name View
extends RefCounted
## Where the camera looks, shared by the stack shader (as global uniforms)
## and by scripts that place glows and sprites at a height.

static var cam_center := Vector2.ZERO
static var cam_up := Vector2(0, -1)
static var tilt := 0.45
static var persp := 0.012
static var sun := Vector2(0.6, 0.45)

static func apply() -> void:
	RenderingServer.global_shader_parameter_set("cam_center", cam_center)
	RenderingServer.global_shader_parameter_set("cam_up", cam_up)
	RenderingServer.global_shader_parameter_set("view_tilt", tilt)
	RenderingServer.global_shader_parameter_set("view_persp", persp)
	RenderingServer.global_shader_parameter_set("sun_dir", sun)

## Where something at height h above ground point p shows up on the 2D map.
static func lifted(p: Vector2, h: float) -> Vector2:
	return p + (cam_up * tilt + (p - cam_center) * persp) * h

## Screen-upright rotation for sprites (stars, balloons, glows).
static func upright() -> float:
	return atan2(cam_up.x, -cam_up.y)
