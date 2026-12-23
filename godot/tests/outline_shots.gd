extends SceneTree
## Top-down pictures of the whole open maps, to see their outlines.
## Run: xvfb-run godot --path godot --rendering-driver opengl3 --script res://tests/outline_shots.gd -- town 7 /tmp/town.png
var world: World
var cam: Camera3D
var out_path := ""
var f := 0

func _init():
	var args := OS.get_cmdline_user_args()
	var map: String = args[0]
	var seed_v := int(args[1])
	out_path = args[2]
	root.size = Vector2i(1000, 1000)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.35, 0.55, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.8
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 30, 0)
	root.add_child(sun)
	world = World.new()
	root.add_child(world)
	world.generate(seed_v, map)
	for ch in world.get_children():
		if ch is MultiMeshInstance3D:
			ch.visibility_range_end = 0.0
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 760
	cam.far = 3000
	root.add_child(cam)
	cam.position = Vector3(0, 900, 0)
	cam.rotation_degrees = Vector3(-90, 0, 0)

func _process(_d):
	f += 1
	if f == 8:
		root.get_texture().get_image().save_png(out_path)
		quit()
	return false
