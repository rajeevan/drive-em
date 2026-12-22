extends Node2D
## Little Drivers (2D with a 3D look): an open-world driving game for small
## children. Wires together the world, the car, the fun extras, sounds,
## camera and HUD.

## How many map units fit across the screen height at zoom 1.
const VIEW_UNITS := 29.0
## The car sits below the middle of the screen so you see more of what's ahead.
const LOOK_AHEAD := 9.0
## Run maps are for racing: a faster top speed.
const RUN_SPEED := 1.3
## City Rider camera: closer, lower (ground squashed more, tall things lean more,
## stronger depth), with the car near the bottom of the screen.
const RIDER_ZOOM := 0.62
const RIDER_AHEAD := 21.0
const RIDER_SQUASH := 0.46
const RIDER_TILT := 1.45
const RIDER_PERSP := 0.028
var guide: GuideArrow

var settings := GameSettings.new()
var world: World
var extras: Extras
var effects: Effects
var car := CarPhysics.new()
var gearbox := Gearbox.new()
var visual: CarVisual
var camera: Camera2D
var hud: Hud
var panel: SettingsPanel
var ui_layer: CanvasLayer
var engine: EngineAudio
var sfx: Sfx
var music: AudioStreamPlayer
var ambience: AudioStreamPlayer
var thumbs := {}

var _cam_heading := 0.0
var _cam_pos := Vector2.ZERO
var _shake := 0.0
var _reverse_beep := 0.0
var _paused := false
var _music_zone := -1
var _save_timer := 0.0
var _painted := -1
var _music_streams := {}
var _amb_streams := {}
var _fade_music := 1.0
var _thumb_src := {}
var _lead := Vector2.ZERO
var _stall := 0.0
var _backup := 0.0
var _back_blocked := 0.0
## Set by automated tests to drive without touch input: Vector2(steer, throttle).
var test_input = null
## The map picker shows once when the game starts; after choosing a new map the
## scene reloads straight into it.
static var skip_picker := false
var picker: MapPicker
## Tests set this before adding the scene, to skip the picker.
var no_picker := false
## Tests can pick the map before adding the scene.
var force_map := ""

func _ready() -> void:
	get_tree().quit_on_go_back = false
	settings.load_settings()
	if force_map != "":
		settings.map = force_map
	RenderingServer.set_default_clear_color(Color("5fb86a"))
	world = World.new()
	add_child(world)
	world.generate(7, settings.map)
	effects = Effects.new()
	add_child(effects)
	extras = Extras.new()
	add_child(extras)
	extras.setup(world, effects)
	extras.fun.connect(_on_fun)
	visual = CarVisual.new()
	add_child(visual)
	guide = GuideArrow.new()
	add_child(guide)
	car.x = 0.0
	car.z = -4.0
	if world.is_run():
		var f: Dictionary = world.finish
		var d: Vector2 = f.dir
		var p: Vector2 = world.nearest_on_track(f.p - d * 6.0)[0]
		car.x = p.x
		car.z = p.y
		car.heading = atan2(d.x, d.y)
		car.move_heading = car.heading
		car.speed_scale = RUN_SPEED
	_build_car()

	camera = Camera2D.new()
	camera.ignore_rotation = false
	add_child(camera)
	camera.make_current()
	_cam_heading = car.heading
	_update_camera(1.0, true)

	sfx = Sfx.new()
	add_child(sfx)
	engine = EngineAudio.new()
	add_child(engine)
	music = AudioStreamPlayer.new()
	add_child(music)
	ambience = AudioStreamPlayer.new()
	add_child(ambience)
	for z in ["town", "candy", "safari", "farm", "beach"]:
		var m: AudioStreamOggVorbis = load("res://assets/sounds/music/%s.ogg" % z)
		m.loop = true
		_music_streams[z] = m
	for a in ["amb_town", "amb_farm", "amb_beach", "amb_forest", "amb_chimes"]:
		var s: AudioStreamOggVorbis = load("res://assets/sounds/oculus/%s.ogg" % a)
		s.loop = true
		_amb_streams[a] = s

	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	hud = Hud.new()
	hud.settings = settings
	hud.world = world
	ui_layer.add_child(hud)
	hud.settings_pressed.connect(_open_settings)
	hud.horn_pressed.connect(_on_horn)
	hud.siren_pressed.connect(func(): sfx.play("siren_short", 0.9))
	hud.lights_toggled.connect(func():
		visual.lights_on = not visual.lights_on
		hud.lights_on = visual.lights_on
		sfx.play("click", 0.6))

	_apply_audio_settings()
	apply_graphics()
	engine.set_kind(settings.engine_for_car())
	engine.start(true)
	_set_police(settings.police_mode)
	_switch_zone_audio(world.zone_at(car.x, car.z))
	hud.zone_name = world.title if world.is_run() else GameData.ZONE_LABELS[GameData.Zone.TOWN]
	hud.zone_time = 3.0
	_make_thumbnails()
	if not skip_picker and not no_picker:
		_open_picker()
	skip_picker = false

## Police chase only lives in the town.
func _police_on() -> bool:
	return settings.police_mode and not world.is_run()

# ------------------------------------------------------------------ map picker

func _open_picker() -> void:
	if picker != null:
		return
	_paused = true
	picker = MapPicker.new()
	picker.current = settings.map
	ui_layer.add_child(picker)
	picker.picked.connect(_on_map_picked)
	hud.visible = false

func _on_map_picked(id: String) -> void:
	sfx.play("click", 0.7)
	if id == settings.map:
		picker.queue_free()
		picker = null
		_paused = false
		hud.visible = true
		hud.zone_name = world.title
		hud.zone_time = 3.0
		return
	settings.map = id
	settings.save()
	skip_picker = true
	get_tree().reload_current_scene()

## Smooth edges on fast tablets; plain is already light.
func apply_graphics() -> void:
	Engine.max_fps = 60
	get_viewport().msaa_2d = Viewport.MSAA_2X if settings.pretty else Viewport.MSAA_DISABLED

func _build_car() -> void:
	var entry := GameData.car_by_id(settings.car_id)
	var police := _police_on()
	var key: String = "car:police" if police else "car:" + str(entry.id)
	var can_paint: bool = entry.get("paint", false) and not police
	visual.build(key, settings.colour, can_paint, police)
	visual.lights_on = false
	if hud != null:
		hud.lights_on = false
	_painted = -1
	car.half_w = clampf(visual.width * 0.5, 0.7, 1.4)
	car.half_len = maxf(visual.length * 0.5, car.half_w + 0.2)
	car.wheel_r = 0.48

func _set_police(on: bool) -> void:
	settings.police_mode = on
	on = _police_on()
	_build_car()
	extras.set_police(on, car.x, car.z)
	hud.police = on
	hud.caught = extras.caught
	if engine != null:
		engine.set_kind(settings.engine_for_car())

func _apply_audio_settings() -> void:
	engine.volume = settings.engine_volume
	sfx.volume = settings.effects_volume
	music.volume_db = linear_to_db(maxf(settings.music_volume * 0.6 * _fade_music, 0.0001))
	ambience.volume_db = linear_to_db(maxf(settings.effects_volume * 0.35, 0.0001))

func _switch_zone_audio(z: int) -> void:
	if z == _music_zone:
		return
	_music_zone = z
	var names := ["town", "candy", "safari", "farm", "beach"]
	var amb := ["amb_town", "amb_chimes", "amb_forest", "amb_farm", "amb_beach"]
	var m: String = names[z]
	var a: String = amb[z]
	if world.is_run():
		m = "safari"
		a = "amb_forest" if world.map_id == "jungle" else "amb_farm"
	music.stream = _music_streams[m]
	music.play()
	ambience.stream = _amb_streams[a]
	ambience.play()

# ------------------------------------------------------------------ frame

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	var steer := 0.0
	var throttle := 0.0
	if not _paused:
		hud.absolute = not (settings.turn_view or settings.rider_view)
		hud.keyboard_drive()
		steer = hud.steer
		throttle = hud.throttle
		if hud.absolute and hud.point_power > 0.0:
			var st := _point_drive(dt, hud.point_dir, hud.point_power)
			steer = st.x
			throttle = st.y
		else:
			_stall = 0.0
			_backup = 0.0
		if test_input != null:
			steer = test_input.x
			throttle = test_input.y
	var max_speed := CarPhysics.MAX_SPEED * car.speed_scale * car.boost_factor()
	car.accel_scale = gearbox.accel_factor()
	# fixed small physics steps, so steering feels the same at any frame rate
	var bump := 0.0
	var steps := maxi(1, ceili(dt / (1.0 / 60.0)))
	var squeal := false
	var changed := false
	var stone := false
	for i in steps:
		bump = maxf(bump, car.update(dt / steps, steer, throttle, world))
		squeal = squeal or car.brake_squeal
		changed = changed or car.gear_changed
		stone = stone or car.stone_hit
	if bump > 0.0:
		sfx.boing(bump)
		_shake = minf(0.5, bump / 30.0)
		if car.last_hit != null and car.last_hit.kind == "water":
			sfx.play("splash", 0.8, 1.0, 0.3)
			effects.splash(Vector2(car.x, car.z), Color(0.4, 0.8, 1.0))
		elif car.last_hit != null and car.last_hit.kind == "candy":
			sfx.play("plop", 0.6, 1.2, 0.3)
	elif car.touch > 0.0:
		# a gentle touch: a soft little sound, nothing else
		sfx.play("plop", clampf(car.touch / 20.0, 0.15, 0.4), randf_range(0.8, 1.0), 0.3)
		car.touch = 0.0
		car.touch_cooldown = 0.8
	if stone:
		sfx.play("snare", 0.18, randf_range(1.3, 1.6), 0.15)
		effects.puff(Vector2(car.x, car.z))
	if squeal:
		sfx.play("brake_squeak", 0.7, randf_range(0.95, 1.05), 0.4)
	if changed:
		sfx.play("click", 0.35)
	# reverse beeps while backing up
	if car.reversing() and (absf(car.speed) > 0.2 or throttle < 0.0):
		_reverse_beep -= dt
		if _reverse_beep <= 0.0:
			_reverse_beep = 0.75
			sfx.play("reverse_beep", 0.45)
	else:
		_reverse_beep = 0.0
	sfx.skid(car.drifting, clampf(absf(car.drift_angle) * 3.0, 0.4, 1.0))

	gearbox.update(dt, car.speed, CarPhysics.MAX_SPEED * car.speed_scale, throttle, car.reversing(), car.braking)
	if gearbox.just_shifted:
		sfx.play("shift", 0.3, randf_range(0.95, 1.05))
	engine.update(dt, gearbox.rpm, gearbox.engine_load, absf(car.speed) / max_speed)

	_update_camera(dt)
	extras.update(dt, car)
	_update_guide(dt)
	visual.update_visual(car, dt)

	hud.speed01 = absf(car.speed) / (CarPhysics.MAX_SPEED * car.speed_scale * CarPhysics.BOOST)
	hud.gear_label = "R" if car.reversing() else str(gearbox.gear + 1)
	hud.boosting = car.boost_time > 0.0
	hud.stars_left = extras.stars_left()
	hud.total_stars = settings.total_stars
	hud.car_pos = Vector2(car.x, car.z)
	hud.car_heading = car.heading
	hud.star_spots = extras.star_positions()
	hud.robber_pos = extras.robber_lane_pos() if _police_on() else null

	_save_timer -= dt
	if _save_timer < 0.0:
		_save_timer = 20.0
		settings.save()

## Point-to-drive: turn towards where the finger points on the screen and drive.
## If the car is pushing against something and not moving, it backs up a little by itself.
func _point_drive(dt: float, dir: Vector2, power: float) -> Vector2:
	var up_w := Vector2(sin(_cam_heading), cos(_cam_heading))
	var right_w := Vector2(-cos(_cam_heading), sin(_cam_heading))
	var w := right_w * dir.x - up_w * dir.y
	var target := atan2(w.x, w.y)
	var diff := wrapf(target - car.heading, -PI, PI)
	if _backup > 0.0:
		# back up, swinging the nose round, until the car points where the finger
		# points (then drive off). Give up if backing is blocked too.
		_backup += dt
		if absf(car.speed) < 0.4 and car.reversing():
			_back_blocked += dt
		else:
			_back_blocked = 0.0
		var done := _backup > 0.6 and absf(diff) < 0.45
		if not (done or _backup > 3.0 or _back_blocked > 0.6):
			return Vector2(clampf(diff * 2.5, -1.0, 1.0), -0.85)
		_backup = 0.0
		_stall = 0.0
	if absf(car.speed) < 0.6:
		_stall += dt
		if _stall > 0.6:
			_stall = 0.0
			_backup = 0.001
			_back_blocked = 0.0
	else:
		_stall = 0.0
	var steer := clampf(-diff * 1.6, -1.0, 1.0)
	var throttle := power * lerpf(1.0, 0.5, clampf(absf(diff) / PI * 1.5, 0.0, 1.0))
	return Vector2(steer, throttle)

## Switches the camera between the normal high view and the low City Rider view.
func _set_view_angle(rider: bool) -> void:
	View.squash = RIDER_SQUASH if rider else 0.7
	View.tilt = RIDER_TILT if rider else 0.9
	View.persp = RIDER_PERSP if rider else 0.008

func _update_camera(dt: float, snap := false) -> void:
	var z := clampf(settings.zoom, 0.5, 3.0)
	var fwd: Vector2
	var desired: Vector2
	_set_view_angle(settings.rider_view)
	if settings.rider_view:
		# City Rider: close and low behind the car, seeing far down the road
		z *= RIDER_ZOOM
		_cam_heading = lerp_angle(_cam_heading, car.heading, minf(1.0, dt * 5.0))
		fwd = Vector2(sin(_cam_heading), cos(_cam_heading))
		desired = Vector2(car.x, car.z) + fwd * RIDER_AHEAD * z
	elif settings.turn_view:
		# follow the car's turns smoothly; reversing doesn't swing the camera round
		_cam_heading = lerp_angle(_cam_heading, car.heading, minf(1.0, dt * 4.0))
		fwd = Vector2(sin(_cam_heading), cos(_cam_heading))
		desired = Vector2(car.x, car.z) + fwd * LOOK_AHEAD * z
	else:
		# the map stays still; the camera glides a little ahead of where the car is going
		_cam_heading = 0.0
		fwd = Vector2(0, 1)
		var vel := Vector2(sin(car.move_heading), cos(car.move_heading)) * car.speed
		var lead := vel / CarPhysics.MAX_SPEED * LOOK_AHEAD * 0.8 * z + fwd * 2.5 * z
		_lead = lead if snap else _lead.lerp(lead, minf(1.0, dt * 1.2))
		desired = Vector2(car.x, car.z) + _lead
	if snap:
		_cam_pos = desired
	else:
		_cam_pos = _cam_pos.lerp(desired, minf(1.0, dt * 5.0))
	# no camera shake: a moving screen makes some people feel sick
	camera.position = _cam_pos
	camera.rotation = PI - _cam_heading
	var vp_h := get_viewport().get_visible_rect().size.y
	var ppu := vp_h / (VIEW_UNITS * z)
	camera.zoom = Vector2(ppu, ppu * View.squash)
	View.cam_center = camera.position
	View.cam_up = fwd
	View.apply()

## The floating arrow: points the way to whoever you're chasing (the cheeky car in
## police chase, the rival on the runs), or to the nearest star in City Rider.
func _update_guide(dt: float) -> void:
	var cp := Vector2(car.x, car.z)
	var target = null
	if _police_on():
		target = extras.robber_lane_pos()
	elif world.is_run() and not extras.rival.is_empty():
		var rp: Vector2 = extras.rival.pos
		# only while the rival is ahead of us
		var fwd := Vector2(sin(car.heading), cos(car.heading))
		if (rp - cp).dot(fwd) > 0.0:
			target = rp
	elif settings.rider_view:
		var best := INF
		for p in extras.star_positions():
			var d := cp.distance_squared_to(p)
			if d < best:
				best = d
				target = p
	var show: bool = target != null and (target as Vector2).distance_to(cp) > 14.0 and (settings.rider_view or _police_on() or world.is_run())
	guide.update_guide(dt, cp, target if show else null)

# ------------------------------------------------------------------ events

func _on_horn() -> void:
	if _police_on():
		sfx.play("horn_beep")
	else:
		sfx.horn()
	extras.honk(car.x, car.z)

func _on_fun(kind: String, pos: Vector2, data: Variant) -> void:
	match kind:
		"star":
			sfx.play("star", 0.8, randf_range(0.97, 1.06))
			hud.stars += 1
			hud.star_pop = 1.0
			var before := _unlocked_count()
			settings.total_stars += 1
			if _unlocked_count() > before:
				var newest := _newest_unlocked()
				hud.message = "New car: %s!" % newest
				hud.message_time = 3.0
				sfx.play("levelup", 0.9)
				effects.confetti(Vector2(car.x, car.z), 120)
		"all_stars":
			hud.message = "All the stars! Hooray!"
			hud.message_time = 3.5
			sfx.play("victory")
			effects.confetti(pos, 150)
		"boost":
			sfx.play("boost", 0.8, 1.0, 0.5)
			sfx.play("whoosh", 0.6)
		"heart":
			sfx.play("heart", 0.9)
		"balloon":
			sfx.play("balloon_pop", 0.9, randf_range(0.9, 1.2))
		"paint":
			sfx.play("splash", 0.8)
			var c: int = data
			_painted = c
			if GameData.car_by_id(settings.car_id).get("paint", false) and not _police_on():
				visual.set_paint(c)
			visual.flash(GameData.COLOURS[c])
		"wash":
			sfx.play("bubbles", 0.7)
			sfx.play("splash", 0.6, 1.3)
			_painted = -1
			var entry := GameData.car_by_id(settings.car_id)
			if entry.get("paint", false) and not _police_on():
				visual.set_paint(settings.colour)
			visual.flash(Color(0.8, 0.95, 1.0))
		"ramp":
			sfx.play("wheee", 0.9, randf_range(0.95, 1.1))
		"land":
			sfx.play("land", 0.8)
			sfx.play("snare", 0.25)
		"push":
			var key: String = data.key
			var v: float = data.speed
			if key.contains("cone") or key.contains("parasol"):
				sfx.play("plop", clampf(v / 12.0, 0.3, 0.8), randf_range(1.1, 1.4))
			elif key.contains("hay") or key.contains("box"):
				sfx.play("boing2", clampf(v / 15.0, 0.25, 0.6), randf_range(1.2, 1.5))
			else:
				sfx.play("snare", clampf(v / 12.0, 0.3, 0.7), randf_range(0.8, 1.0))
		"animal":
			_animal_sound(str(data))
		"caught":
			sfx.play("caught", 0.9)
			sfx.play("victory", 0.6)
			hud.caught = int(data)
			hud.message = "Caught you!"
			hud.message_time = 2.5
		"robber_laugh":
			sfx.play("laugh2", 0.5, 1.15)
		"zone":
			var z: int = data
			if not world.is_run():
				hud.zone_name = GameData.ZONE_LABELS[z]
				hud.zone_time = 2.5
			_switch_zone_audio(z)
		"puddle":
			var mud: bool = data
			sfx.play("splash", 0.85, randf_range(0.85, 1.05) if mud else randf_range(1.0, 1.2), 0.25)
		"leaves":
			sfx.play("swoosh", 0.7, randf_range(0.8, 1.0), 0.3)
			sfx.play("whoosh", 0.3, 1.4, 0.3)
		"lap":
			var n: int = data
			sfx.play("levelup", 0.9)
			hud.message = "Lap %d! Well done!" % n
			hud.message_time = 3.0
			effects.confetti(pos, 120)
		"rival":
			sfx.play("horn_beep", 0.5, 1.3, 1.5)
			sfx.play("laugh2", 0.4, 1.3, 1.5)

func _animal_sound(kind: String) -> void:
	match kind:
		"chick": sfx.play("cluck", 0.8, 1.0, 0.3)
		"penguin", "parrot": sfx.play("quack", 0.8, 1.1 if kind == "penguin" else 1.4, 0.3)
		"cow": sfx.play("moo", 0.9, 1.0, 0.5)
		"pig": sfx.play("pig", 0.8, 1.0, 0.5)
		"dog": sfx.play("dog", 0.8, 1.0, 0.5)
		"elephant": sfx.play("horn_trumpet", 0.8, 0.8, 0.5)
		"monkey": sfx.play("laugh", 0.6, 1.4, 0.5)
		"deer", "giraffe": sfx.play("horse", 0.6, 1.3, 0.5)
		"bunny", "koala", "panda": sfx.play("boing2", 0.7, 1.3, 0.3)
		"lion", "tiger": sfx.play("burp", 0.7, 0.7, 0.5)
		"crab": sfx.play("click", 0.8, 0.8, 0.3)
		_: sfx.play("boing1", 0.6, 1.2, 0.3)

func _unlocked_count() -> int:
	var n := 0
	for c in GameData.CARS:
		if settings.total_stars >= int(c.stars):
			n += 1
	return n

func _newest_unlocked() -> String:
	var best := ""
	for c in GameData.CARS:
		if settings.total_stars >= int(c.stars):
			best = c.label
	return best

# ------------------------------------------------------------------ settings

func _open_settings() -> void:
	if panel != null:
		return
	_paused = true
	sfx.play("open", 0.6)
	_make_thumbnails()
	panel = SettingsPanel.new()
	ui_layer.add_child(panel)
	panel.setup(settings, thumbs)
	panel.changed.connect(_on_setting_changed)
	panel.closed.connect(_close_settings)
	hud.visible = false

func _close_settings() -> void:
	if panel == null:
		return
	sfx.play("close", 0.6)
	panel.queue_free()
	panel = null
	_paused = false
	hud.visible = true
	settings.save()

func _on_setting_changed(what: String) -> void:
	match what:
		"car", "colour":
			if settings.police_mode:
				_set_police(false)
			else:
				_build_car()
			engine.set_kind(settings.engine_for_car())
			sfx.play("door", 0.6)
			if what == "colour":
				_make_thumbnails()
		"mode":
			_set_police(settings.police_mode)
			sfx.play("siren_short" if _police_on() else "door", 0.6)
		"map":
			_close_settings()
			_open_picker()
		"engine":
			engine.set_kind(settings.engine_for_car())
			engine.start(true)
		"volume":
			_apply_audio_settings()
		"locked":
			sfx.play("horn_beep", 0.5, 0.8)
		"graphics":
			apply_graphics()
			sfx.play("click", 0.5)
		"view":
			_update_camera(1.0, true)
			sfx.play("click", 0.5)
		"dial", "zoom", "unlock":
			sfx.play("click", 0.5)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if picker != null:
				_on_map_picked(settings.map)
			elif panel != null:
				_close_settings()
			else:
				_open_settings()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			settings.save()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			settings.save()

# ------------------------------------------------------------------ car pictures for the menu

## The baked car pictures have a magenta body; paint it in the chosen colour.
var _thumb_colour := -1

func _make_thumbnails() -> void:
	if _thumb_colour == settings.colour:
		return
	_thumb_colour = settings.colour
	var col: Color = GameData.COLOURS[settings.colour]
	for c in GameData.CARS:
		if not _thumb_src.has(c.id):
			var path := Baked.DIR + "thumbs/%s.png" % c.id
			if not ResourceLoader.exists(path):
				continue
			var src := (load(path) as Texture2D).get_image()
			# crop to the car (with a little room), keeping the picture's shape
			var used := src.get_used_rect()
			var want_w := maxi(used.size.x + 16, int((used.size.y + 16) * 1.6))
			var want_h := int(want_w / 1.6)
			var r := Rect2i(used.get_center() - Vector2i(want_w, want_h) / 2, Vector2i(want_w, want_h))
			r = r.intersection(Rect2i(Vector2i.ZERO, src.get_size()))
			_thumb_src[c.id] = src.get_region(r)
		var img: Image = _thumb_src[c.id].duplicate()
		if c.get("paint", false):
			img.convert(Image.FORMAT_RGBA8)
			for y in img.get_height():
				for x in img.get_width():
					var p := img.get_pixel(x, y)
					if p.a > 0.0 and p.r > 0.12 and absf(p.r - p.b) < 0.16 * maxf(p.r, 0.3) and p.g < 0.45 * minf(p.r, p.b):
						var l := (p.r + p.b) * 0.5
						var k := clampf(0.35 + 0.95 * l, 0.5, 1.3)
						img.set_pixel(x, y, Color(col.r * k, col.g * k, col.b * k, p.a))
		if thumbs.has(c.id):
			(thumbs[c.id] as ImageTexture).update(img)
		else:
			thumbs[c.id] = ImageTexture.create_from_image(img)
