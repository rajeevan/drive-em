extends SceneTree
## Playing together: run as ROLE=host and ROLE=client at the same time (tests/net_test.sh).
var failures := 0
var got := {}

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call():
			return true
		await process_frame
		t += 0.016
		OS.delay_msec(16)
	return cond.call()

func _init() -> void:
	await process_frame
	await process_frame
	var net = root.get_node("Net")
	var role := OS.get_environment("ROLE")
	print("net " + role)
	check(net.ip_for("1-37", "192.168.0.12") == "192.168.1.37", "a code turns back into an address")
	check(net.ip_for("37", "192.168.1.12") == "192.168.1.37", "a short code works too")
	check(net.code_for("192.168.1.37") == "1-37", "the code is the end of the address")
	if role == "host":
		check(net.host("Toy Town"), "hosting starts")
		var joined := [0]
		net.peer_joined.connect(func(id): joined[0] = id)
		check(await _wait(func(): return joined[0] != 0, 20.0), "a friend joins")
		net.send_welcome("town", 4242, joined[0])
		net.send_stars([Vector3(1, 2, 0), Vector3(5, 6, 1)], joined[0])
		net.car_state.connect(func(id, xf, vel, sp): got["car"] = xf.origin)
		net.star_taken.connect(func(i): got["star"] = i)
		net.honk.connect(func(id, k): got["honk"] = k)
		check(await _wait(func(): return got.has("car") and got.has("star") and got.has("honk"), 15.0), "the friend's car, star and horn arrive")
		check(got.get("car", Vector3.ZERO).is_equal_approx(Vector3(10, 1, 20)), "the car is where the friend is")
		check(got.get("star", -1) == 1, "the right star is taken")
		await _wait(func(): return net.friends.is_empty(), 10.0)
		check(net.friends.is_empty(), "the friend leaves")
	else:
		var w := [false]
		net.welcome.connect(func(m, sd): got["welcome"] = [m, sd])
		net.stars.connect(func(l): got["stars"] = l)
		await _wait(func(): return net.join("127.0.0.1"), 1.0)
		check(await _wait(func(): return net.is_client(), 15.0), "joining the host works")
		check(await _wait(func(): return got.has("welcome") and got.has("stars"), 10.0), "the host's map and stars arrive")
		check(got.get("welcome", []) == ["town", 4242], "same map and same random town")
		check(got.get("stars", []).size() == 2, "same stars")
		for i in 5:
			net.send_car(Transform3D(Basis.IDENTITY, Vector3(10, 1, 20)), Vector3.ZERO, 3.0)
			await process_frame
			OS.delay_msec(50)
		net.send_star_taken(1)
		net.send_honk("quack")
		await _wait(func(): return false, 2.0)
		net.leave(false)
		await _wait(func(): return false, 1.0)
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
