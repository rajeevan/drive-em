extends SceneTree
func _init():
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			var s = load("res://scripts/" + f)
			if s == null:
				print("FAILED ", f)
	print("compile check done")
	quit()
