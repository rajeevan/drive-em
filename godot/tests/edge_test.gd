extends SceneTree
## The edge-of-world wall follows the organic outline: a car pushed hard in every
## direction on each open map stays inside it, and nothing is placed outside it.
## One map per run (a second layout in the same run is slow):
## xvfb-run godot --path godot --rendering-driver opengl3 --script res://tests/edge_test.gd -- town 7
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1

func _init():
	var args := OS.get_cmdline_user_args()
	for map in [args[0]]:
		for sd in [int(args[1])]:
			var w := World.new()
			root.add_child(w)
			w.generate(sd, map)
			var bad := 0
			var worst := 0.0
			for i in 72:
				var a := TAU * i / 72.0
				var p := Vector2(cos(a), sin(a)) * 450.0
				var q: Vector2 = w.clamp_to_edge(p, 2.0)
				var f := w.edge_f(q.x, q.y)
				worst = maxf(worst, f)
				if f > 1.0:
					bad += 1
			check(bad == 0, "%s seed %d: wall keeps the car inside (worst %.3f)" % [map, sd, worst])
			var poly := w.outline_polygon(96)
			var minr := 1e9
			var maxr := 0.0
			for v in poly:
				minr = minf(minr, v.length())
				maxr = maxf(maxr, v.length())
			check(minr > 190.0, "%s seed %d: outline radius %.0f to %.0f" % [map, sd, minr, maxr])
			var outside := 0
			for r in w.recorded:
				var t: Transform3D = r[1]
				if w.edge_out(Vector2(t.origin.x, t.origin.z), -4.0):
					outside += 1
			check(outside == 0, "%s seed %d: nothing placed outside" % [map, sd])
			check(not w.edge_out(w.start_pos, 5.0), "%s seed %d: start is inside" % [map, sd])
			var ok_star := true
			for i in 20:
				var s: Vector2 = w.random_star_spot([])
				if w.edge_out(s, 0.0):
					ok_star = false
			check(ok_star, "%s seed %d: star spots inside" % [map, sd])
			w.free()
	print("FAILS: ", fails)
	quit(1 if fails > 0 else 0)
