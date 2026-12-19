extends SceneTree
## Renders every car in the game view, for checking by eye (xvfb + opengl3).
var main
var f := 0
var idx := 0
var ids := []
func _init():
	DirAccess.make_dir_recursive_absolute("/tmp/cars/")
	main = load("res://scenes/main.tscn").instantiate()
	main.no_picker = true
	main.force_map = "town"
	root.add_child(main)
	for c in GameData.CARS:
		ids.append(c.id)
	ids.append("police")
func _process(_d):
	f += 1
	if f < 5:
		return false
	if (f - 5) % 12 == 0:
		if idx >= ids.size():
			quit()
			return true
		var id: String = ids[idx]
		main.settings.unlock_all = true
		if id == "police":
			main._set_police(true)
		else:
			main.settings.car_id = id
			main._build_car()
		main.car.x = 0.0; main.car.z = 0.0; main.car.speed = 0.0
		main.car.heading = 0.6; main.car.move_heading = 0.6
		main.test_input = Vector2.ZERO
		main.settings.zoom = 0.6
		main.hud.visible = false
		main._update_camera(1.0, true)
	if (f - 5) % 12 == 11:
		var img: Image = root.get_viewport().get_texture().get_image()
		img.save_png("/tmp/cars/%02d_%s.png" % [idx, ids[idx]])
		idx += 1
	return false
