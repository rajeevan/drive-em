extends SceneTree
## Renders a picture of every animal kart for the "Who's driving?" cards:
## xvfb-run -a godot --rendering-driver opengl3 --script tools/kart_previews.gd
## (OUT=dir to write somewhere else; ONLY=dog for one; VIEW=side/front/top)
var vp: SubViewport
var holder: Node3D
var i := -1
var wait := 0
var ids := []
var out := "res://assets/previews/"

func _init() -> void:
	if OS.get_environment("OUT") != "":
		out = OS.get_environment("OUT")
	for a in KartModel.ANIMALS:
		if OS.get_environment("ONLY") == "" or OS.get_environment("ONLY") == a[0]:
			ids.append(a[0])
	vp = SubViewport.new()
	vp.size = Vector2i(320, 260)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.85)
	e.ambient_light_energy = 0.8
	env.environment = e
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.light_energy = 1.2
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30
	var view := OS.get_environment("VIEW")
	var at := Vector3(4.6, 2.6, 4.6)
	if view == "side":
		at = Vector3(6.5, 1.2, 0.0)
	elif view == "front":
		at = Vector3(0.0, 1.5, 6.5)
	elif view == "back":
		at = Vector3(0.0, 2.5, -6.5)
	var target := Vector3(0, 0.75, 0)
	if view == "" or view == "portrait":
		at = Vector3(2.0, 2.2, 3.6)   # the cards: a close look at the driver
		target = Vector3(0, 1.1, -0.2)
	cam.transform = Transform3D(Basis.looking_at(target - at), at)
	vp.add_child(cam)
	holder = Node3D.new()
	vp.add_child(holder)

func _process(_d: float) -> bool:
	if wait > 0:
		wait -= 1
		return false
	if i >= 0:
		var img := vp.get_texture().get_image()
		img.save_png(out + "kart_%s.png" % ids[i])
		print("saved ", ids[i])
	i += 1
	if i >= ids.size():
		quit()
		return true
	for c in holder.get_children():
		c.queue_free()
	var k := KartModel.make(ids[i], KartModel.KART_COLOURS[KartModel.animal_index(ids[i])], 1)
	holder.add_child(k)
	wait = 6
	return false
