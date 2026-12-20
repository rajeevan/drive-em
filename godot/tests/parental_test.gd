extends SceneTree
## Parental play-time limit: PIN, minutes per 12 hours, lock, fresh time, the 12-hour reset.
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1

func _init() -> void:
	var p := Parental.new()
	p.path = "user://parental_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p.path))
	p.load_state()
	print("parental")
	check(not p.active() and not p.locked(), "off until a grown-up sets it")
	p.set_pin("1234")
	check(p.check_pin("1234") and not p.check_pin("4321"), "the PIN is checked")
	check(p.pin_hash != "1234", "the PIN isn't stored as plain text")
	p.set_limit(15)
	check(p.active() and absf(p.seconds_left() - 900.0) < 1.0, "15 minutes to play")
	var warns := []
	var up := false
	for i in 15 * 60 * 10:
		var r := p.tick(0.1)
		if r == "up":
			up = true
		elif r != "":
			warns.append(r)
	check(warns == ["5", "1"], "warnings at 5 and 1 minutes left (%s)" % str(warns))
	check(up and p.locked(), "after 15 minutes it's time for a break")
	var q := Parental.new()
	q.path = p.path
	q.load_state()
	check(q.locked(), "still locked after closing and opening the game")
	q.fresh_time()
	check(not q.locked() and q.seconds_left() > 890.0, "a grown-up can give fresh time")
	q.used = 900.0
	q.window_start = Parental.now() - Parental.PERIOD - 5.0
	check(not q.locked(), "after 12 hours the time comes back by itself")
	q.set_limit(0)
	check(not q.active() and not q.locked(), "no limit means no lock")
	check(Parental.clock(Parental.now()).contains("M"), "times show as a clock (%s)" % Parental.clock(Parental.now()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p.path))
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
