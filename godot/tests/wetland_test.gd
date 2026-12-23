extends SceneTree
## Wetland: the horse is stopped by a hurdle, jumps over it with the jump button,
## clip-clops while moving, and the map has ponds, boardwalks and cottages.
var main
var f := 0
var fails := 0
var phase := 0
var t := 0
var hoofs := 0
var cleared := false

func _init():
	main = load("res://scenes/main.tscn").instantiate()
	main.no_picker = true
	main.force_map = "wetland"
	root.add_child(main)

func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _place(z: float) -> void:
	main.car.x = 0.0; main.car.z = z; main.car.speed = 0.0
	main.car.heading = 0.0; main.car.move_heading = 0.0; main.car.hop = 0.0; main.car.hop_vel = 0.0
	main.test_input = Vector2(0, 1)
	t = 0

func _process(_d):
	f += 1
	if f < 5:
		return false
	var w = main.world
	var car = main.car
	if phase == 0:
		_check(w.map_id == "wetland", "map is wetland")
		_check(w.ponds.size() >= 8, "ponds: %d" % w.ponds.size())
		_check(w.boardwalks.size() == 4, "boardwalks: %d" % w.boardwalks.size())
		_check(w.houses.size() == 3, "cottages: %d" % w.houses.size())
		_check(car.can_jump, "horse can jump")
		_check(main.visual.is_horse, "horse model is built")
		_check(not main.fuel.enabled, "no fuel on this map")
		_check(w.blocked(0.0, 26.0, 1.0), "hurdle in front of the start")
		main.visual.hoof.connect(func(_s): hoofs += 1)
		main.hud.jump_pressed.emit()   # a press while standing still: it just hops
		_place(12.0)
		phase = 1
		return false
	t += 1
	if phase == 1 and t == 180:
		_check(car.z < 25.5, "no jump: stopped by the hurdle (z=%.1f)" % car.z)
		_check(hoofs > 4, "hooves tapped: %d" % hoofs)
		_place(10.0)
		phase = 2
	elif phase == 2:
		if t == 1:
			cleared = false
		if car.z > 21.0 and car.hop < 0.05 and not cleared and not car.airborne():
			if main.visual.horse != {}:
				car.jump()
				cleared = true
		if car.cleared_low:
			cleared = true
		if t == 240:
			_check(car.z > 29.0, "jump: over the hurdle (z=%.1f)" % car.z)
			phase = 3
			_place(12.0)
			main.test_input = Vector2(0, 0)
			t = 0
	elif phase == 3 and t == 20:
		_check(car.jump(), "jump works when standing")
		_check(not car.jump(), "no double jump in the air")
		phase = 4
	elif phase == 4 and t == 80:
		_check(car.hop == 0.0, "back on the ground")
		print("FAILS: ", fails)
		quit(1 if fails > 0 else 0)
	return false
