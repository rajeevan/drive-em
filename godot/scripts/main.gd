extends Node3D
## Little Drivers: an open-world driving game for small children.
## Wires together the world, the car, the fun extras, sounds, camera and HUD.

const CAM_HEIGHT := 18.0
const CAM_BACK := 10.0
const CAM_LOOK_AHEAD := 6.0

var settings := GameSettings.new()
var world: World
var extras: Extras
var effects: Effects
var car := CarPhysics.new()
var gearbox := Gearbox.new()
var visual: CarVisual
var camera: Camera3D
var sun: DirectionalLight3D
var hud: Hud
var panel: SettingsPanel
var ui_layer: CanvasLayer
var engine: EngineAudio
var sfx: Sfx
var music: AudioStreamPlayer
var ambience: AudioStreamPlayer
var thumbs := {}

var _cam_heading := 0.0
var _cam_pos := Vector3.ZERO
var _shake := 0.0
var _reverse_beep := 0.0
var _paused := false
var _music_zone := -1
var _save_timer := 0.0
var _painted := -1
var _music_streams := {}
var _amb_streams := {}
var _fade_music := 1.0
var environment: Environment
## Set by automated tests to drive without touch input: Vector2(steer, throttle).
var test_input = null

func _ready() -> void:
	get_tree().quit_on_go_back = false
	settings.load_settings()
	_setup_environment()
	world = World.new()
	add_child(world)
	world.generate(7)
	effects = Effects.new()
	add_child(effects)
	extras = Extras.new()
	add_child(extras)
	extras.setup(world, effects)
	extras.fun.connect(_on_fun)
	visual = CarVisual.new()
	add_child(visual)
	car.x = 0.0
	car.z = -4.0
	_build_car()

	camera = Camera3D.new()
	camera.fov = 55.0
	camera.far = 900.0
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
	engine.set_kind(settings.engine_for_car())
	engine.start(true)
	_set_police(settings.police_mode)
	_switch_zone_audio(GameData.zone_at(car.x, car.z))
	hud.zone_name = GameData.ZONE_LABELS[GameData.Zone.TOWN]
	hud.zone_time = 3.0
	_make_thumbnails.call_deferred()

func _setup_environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("4aa8ff")
	sm.sky_horizon_color = Color("bfe6ff")
	sm.ground_bottom_color = Color("7ccf7a")
	sm.ground_horizon_color = Color("bfe6ff")
	sm.sun_angle_max = 30.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_energy = 0.3
	env.ambient_light_sky_contribution = 0.5
	env.ambient_light_color = Color(0.9, 0.93, 1.0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("cfeaff")
	env.fog_depth_begin = 110.0
	env.fog_depth_end = 200.0
	env.fog_sky_affect = 0.0
	environment = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_energy = 0.8
	sun.light_color = Color(1.0, 0.97, 0.9)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	add_child(sun)
	apply_graphics()

## Light graphics by default so it runs smoothly on any tablet; "extra pretty" for fast ones.
func apply_graphics() -> void:
	var pretty := settings.pretty
	Engine.max_fps = 60
	get_viewport().scaling_3d_scale = 1.0 if pretty else 0.75
	environment.glow_enabled = pretty
	if pretty:
		environment.background_mode = Environment.BG_SKY
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		environment.ambient_light_energy = 0.3
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 110.0
	else:
		environment.background_mode = Environment.BG_COLOR
		environment.background_color = Color("8fd0ff")
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color(0.82, 0.88, 1.0)
		environment.ambient_light_energy = 0.42
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 55.0

func _build_car() -> void:
	var entry := GameData.car_by_id(settings.car_id)
	visual.build(entry, settings.colour, settings.police_mode)
	visual.lights_on = false
	if hud != null:
		hud.lights_on = false
	_painted = -1
	car.wheel_r = 0.3 * CarVisual.SCALE

func _set_police(on: bool) -> void:
	settings.police_mode = on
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
	var pos := 0.0
	music.stream = _music_streams[names[z]]
	music.play(pos)
	ambience.stream = _amb_streams[amb[z]]
	ambience.play()

# ------------------------------------------------------------------ frame

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	var steer := 0.0
	var throttle := 0.0
	if not _paused:
		hud.keyboard_drive()
		steer = hud.steer
		throttle = hud.throttle
		if test_input != null:
			steer = test_input.x
			throttle = test_input.y
	var max_speed := CarPhysics.MAX_SPEED * car.boost_factor()
	car.accel_scale = gearbox.accel_factor()
	# fixed small physics steps, so steering feels the same at any frame rate
	var bump := 0.0
	var steps := maxi(1, ceili(dt / (1.0 / 60.0)))
	var squeal := false
	var changed := false
	for i in steps:
		bump = maxf(bump, car.update(dt / steps, steer, throttle, world))
		squeal = squeal or car.brake_squeal
		changed = changed or car.gear_changed
	if bump > 0.0:
		sfx.boing(bump)
		_shake = minf(0.6, bump / 25.0)
		if car.last_hit != null and car.last_hit.kind == "water":
			sfx.play("splash", 0.8, 1.0, 0.3)
			effects.splash(Vector3(car.x, 0, car.z), Color(0.4, 0.8, 1.0))
		elif car.last_hit != null and car.last_hit.kind == "candy":
			sfx.play("plop", 0.6, 1.2, 0.3)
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

	gearbox.update(dt, car.speed, CarPhysics.MAX_SPEED, throttle, car.reversing(), car.braking)
	if gearbox.just_shifted:
		sfx.play("shift", 0.3, randf_range(0.95, 1.05))
	engine.update(dt, gearbox.rpm, gearbox.engine_load, absf(car.speed) / max_speed)

	extras.update(dt, car)
	visual.update_visual(car, dt)
	_update_camera(dt)

	hud.speed01 = absf(car.speed) / (CarPhysics.MAX_SPEED * CarPhysics.BOOST)
	hud.gear_label = "R" if car.reversing() else str(gearbox.gear + 1)
	hud.boosting = car.boost_time > 0.0
	hud.stars_left = extras.stars_left()
	hud.total_stars = settings.total_stars
	hud.car_pos = Vector2(car.x, car.z)
	hud.car_heading = car.heading
	hud.star_spots = extras.star_positions()
	hud.robber_pos = extras.robber_lane_pos() if settings.police_mode else null

	_save_timer -= dt
	if _save_timer < 0.0:
		_save_timer = 20.0
		settings.save()

func _update_camera(dt: float, snap := false) -> void:
	# follow the car's turns smoothly; reversing doesn't swing the camera round
	_cam_heading = lerp_angle(_cam_heading, car.heading, minf(1.0, dt * 4.0))
	var z := settings.zoom
	var fwd := Vector3(sin(_cam_heading), 0, cos(_cam_heading))
	var target := Vector3(car.x, car.hop * 0.3, car.z)
	var desired := target - fwd * CAM_BACK * z + Vector3.UP * CAM_HEIGHT * z
	if snap:
		_cam_pos = desired
	else:
		_cam_pos = _cam_pos.lerp(desired, minf(1.0, dt * 6.0))
	var shake := Vector3.ZERO
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - dt * 1.5)
		shake = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake
	camera.position = _cam_pos + shake
	camera.look_at(target + fwd * CAM_LOOK_AHEAD * z, Vector3.UP)

# ------------------------------------------------------------------ events

func _on_horn() -> void:
	if settings.police_mode:
		sfx.play("horn_beep")
	else:
		sfx.horn()
	extras.honk(car.x, car.z)

func _on_fun(kind: String, pos: Vector3, data: Variant) -> void:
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
				effects.confetti(Vector3(car.x, 0, car.z), 120)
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
			if GameData.car_by_id(settings.car_id).get("paint", false) and not settings.police_mode:
				visual.set_paint(c)
			visual.flash(GameData.COLOURS[c])
		"wash":
			sfx.play("bubbles", 0.7)
			sfx.play("splash", 0.6, 1.3)
			_painted = -1
			var entry := GameData.car_by_id(settings.car_id)
			if entry.get("paint", false) and not settings.police_mode:
				visual.set_paint(settings.colour)
			visual.flash(Color(0.8, 0.95, 1.0))
		"ramp":
			sfx.play("wheee", 0.9, randf_range(0.95, 1.1))
		"land":
			sfx.play("land", 0.8)
			sfx.play("snare", 0.25)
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
			hud.zone_name = GameData.ZONE_LABELS[z]
			hud.zone_time = 2.5
			_switch_zone_audio(z)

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
		"mode":
			_set_police(settings.police_mode)
			sfx.play("siren_short" if settings.police_mode else "door", 0.6)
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
		"dial", "zoom", "unlock":
			sfx.play("click", 0.5)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if panel != null:
				_close_settings()
			else:
				_open_settings()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			settings.save()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			settings.save()

# ------------------------------------------------------------------ car pictures for the menu

func _make_thumbnails() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 160)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -30, 0)
	vp.add_child(light)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 1, 1)
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	vp.add_child(env)
	var cam := Camera3D.new()
	cam.fov = 35.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(5.5, 4.2, 6.5), Vector3(0, 0.9, 0), Vector3.UP)
	for c in GameData.CARS:
		var v := CarVisual.new()
		vp.add_child(v)
		v.build(c, settings.colour)
		v.rotation.y = 0.35
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		thumbs[c.id] = ImageTexture.create_from_image(img)
		v.queue_free()
	vp.queue_free()
