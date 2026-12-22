extends SceneTree
## Two whole games playing together (run by tests/net_game_test.sh, under xvfb for screenshots).
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _main():
	return current_scene

func _init() -> void:
	var role := OS.get_environment("ROLE")
	var m = load("res://scenes/main.tscn").instantiate()
	m.no_picker = true
	m.force_map = "town"
	m.force_seed = 555 if role == "host" else 99
	root.add_child(m)
	current_scene = m
	await _frames(5)
	var net = root.get_node("Net")
	print("game " + role)
	if role == "host":
		check(net.host(_main().world.title), "hosting from the game")
		var t := 0
		while net.friends.is_empty() and t < 1500:
			await _frames(1)
			t += 1
		check(not net.friends.is_empty(), "a friend joins the game")
		_main().test_input = Vector2(0.0, 0.6)
		await _frames(400)
		check(_main().friends.size() == 1, "the friend's car is in my world")
		var spots: Array = _main()._star_list()
		var f = FileAccess.open("/tmp/net_host_stars.txt", FileAccess.WRITE)
		f.store_string(str(spots.size()) + " " + str(spots[0]))
		f.close()
		await _frames(200)
	else:
		check(net.join("127.0.0.1"), "joining from the game")
		var t := 0
		while _main().settings.map_seed != 555 and t < 1500:
			await _frames(1)
			t += 1
		await _frames(30)
		check(_main().settings.map_seed == 555, "the friend's game switched to the host's town")
		check(net.is_client(), "still playing together after the switch")
		_main().test_input = Vector2(0.3, 0.6)
		await _frames(300)
		check(_main().friends.size() == 1, "the host's car is in my world")
		var mine: Array = _main()._star_list()
		await _frames(150)
		if FileAccess.file_exists("/tmp/net_host_stars.txt"):
			var host_txt := FileAccess.get_file_as_string("/tmp/net_host_stars.txt")
			check(host_txt.begins_with(str(mine.size()) + " "), "same number of stars as the host")
		var img := root.get_viewport().get_texture().get_image()
		if img != null:
			img.save_png("/tmp/net_friend_view.png")
		# move the camera to look at the host's car for a picture
		var fr = _main().friends.values()[0]
		var p: Vector3 = fr.cur.origin
		_main().car.x = p.x - 6.0
		_main().car.z = p.z - 10.0
		_main().test_input = Vector2(0, 0)
		await _frames(40)
		img = root.get_viewport().get_texture().get_image()
		if img != null:
			img.save_png("/tmp/net_friend_view2.png")
		net.leave(false)
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
