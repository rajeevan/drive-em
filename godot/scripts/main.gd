extends Node3D
## Little Drivers: a 3D driving game for small children. Wires together the
## world, the car, the fun extras, sounds, camera, HUD and graphics quality.

## How many map units fit across the screen height at zoom 1.
const VIEW_UNITS := 29.0
## The car sits below the middle of the screen so you see more of what's ahead.
const LOOK_AHEAD := 9.0
## Run maps are for racing: a faster top speed.
const RUN_SPEED := 1.3
var guide: GuideArrow
var fuel: Fuel
var maths: MathsGame
var sky: SkyWeather
var delivery: Delivery
var park: ThemePark
var sea_fun: SeaFun
var wetland_fun: WetlandFun
var wpark: WaterPark
var race: RaceGame
var parental := Parental.new()
var parental_ui: ParentalUI
var net: Node = null          # the "Net" autoload (playing together on Wi-Fi)
var net_ui: NetUI
var friends := {}             # peer id -> friend's car
var _net_send := 0.0
var _look_t := 0.0
var _count_t := 0.0
var pause_menu: Control
var _ride_car := {}

var settings := GameSettings.new()
var world: World
var extras: Extras
var effects: Effects
var car := CarPhysics.new()
var gearbox := Gearbox.new()
var visual: CarVisual
var camera: Camera3D
var sun: DirectionalLight3D
var environment: Environment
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
var _cam_look := Vector3.ZERO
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
var _lead := Vector3.ZERO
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
## Tests can force a graphics level (-1 auto, 0..2).
var force_quality := -2
## Tests can pick the layout number.
var force_seed := -1

func _ready() -> void:
	Controls.setup()
	get_tree().quit_on_go_back = false
	settings.load_settings()
	parental.load_state()
	if force_map != "":
		settings.map = force_map
	if OS.get_environment("TRACK") != "" and OS.is_debug_build():
		settings.race_track = OS.get_environment("TRACK")   # tests and screenshots only
	if OS.get_environment("KART") != "" and OS.is_debug_build():
		settings.kart_animal = OS.get_environment("KART")
	if force_quality > -2:
		settings.quality = force_quality
	if force_seed >= 0:
		settings.map_seed = force_seed
	_setup_environment()
	world = World.new()
	world.quality = settings.effective_quality()
	add_child(world)
	# open worlds use the layout number ("New town" changes it); run tracks stay as they are
	world.generate(7 if settings.map in ["safari", "jungle"] else settings.map_seed, settings.map, settings.race_track)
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
	fuel = Fuel.new()
	add_child(fuel)
	fuel.setup(world)
	fuel.enabled = settings.fuel_on
	fuel.event.connect(_on_fuel)
	maths = MathsGame.new()
	add_child(maths)
	maths.setup(world, settings)
	maths.event.connect(_on_fun)
	delivery = Delivery.new()
	add_child(delivery)
	delivery.setup(world)
	delivery.event.connect(_on_fun)
	park = ThemePark.new()
	add_child(park)
	park.setup(world)
	park.event.connect(_on_ride)
	wpark = WaterPark.new()
	add_child(wpark)
	wpark.setup(world, effects)
	wpark.event.connect(_on_water_ride)
	sea_fun = SeaFun.new()
	add_child(sea_fun)
	sea_fun.setup(world)
	sea_fun.event.connect(_on_fun)
	car.water = world.map_id == "sea"
	if _horse_map():
		# a horse: slower to pick up speed, wider turns, and it can jump
		car.can_jump = true
		car.yaw_scale = 0.72
		car.speed_scale = 0.82
		fuel.enabled = false
		wetland_fun = WetlandFun.new()
		add_child(wetland_fun)
		wetland_fun.setup(world)
		wetland_fun.event.connect(_on_fun)
	if world.map_id == "race":
		race = RaceGame.new()
		add_child(race)
		race.setup(world, effects, car, settings.kart_animal, _kart_colour())
		race.event.connect(_on_race)
		fuel.enabled = false
	if car.water:
		fuel.enabled = false   # no fuel stations at sea
	car.x = world.start_pos.x
	car.z = world.start_pos.y
	car.heading = atan2(world.start_dir.x, world.start_dir.y)
	car.move_heading = car.heading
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

	camera = Camera3D.new()
	camera.fov = 55.0
	camera.far = 900.0
	# a far-off near plane gives the depth buffer much more precision near the
	# ground, so roads, puddles and paths don't flicker on tablet GPUs
	camera.near = 0.5
	add_child(camera)
	camera.make_current()
	_cam_heading = car.heading
	_update_camera(1.0, true)
	if race != null:
		camera.global_transform = race.camera_xform(0.0, settings.zoom, true)

	sfx = Sfx.new()
	add_child(sfx)
	engine = EngineAudio.new()
	add_child(engine)
	music = AudioStreamPlayer.new()
	add_child(music)
	ambience = AudioStreamPlayer.new()
	add_child(ambience)
	for z in ["town", "candy", "safari", "farm", "beach", "ghost"]:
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
	hud.race = race != null
	hud.jump = _horse_map()
	hud.jump_pressed.connect(_on_jump)
	visual.hoof.connect(_on_hoof)
	hud.boost_pressed.connect(func():
		if race != null and not race.try_boost():
			sfx.play("plop", 0.4))
	hud.lights_toggled.connect(func():
		visual.lights_on = not visual.lights_on
		hud.lights_on = visual.lights_on
		sfx.play("click", 0.6))

	_apply_audio_settings()
	apply_graphics()
	sky = SkyWeather.new()
	add_child(sky)
	if world.map_id == "wetland":
		_wetland_mood()
	sky.setup(settings, world, environment, sun, visual, settings.effective_quality())
	engine.set_kind(settings.engine_for_car())
	engine.start(true)
	_set_police(settings.police_mode)
	_switch_zone_audio(world.zone_at(car.x, car.z))
	hud.zone_name = world.title if world.map_id != "town" else GameData.ZONE_LABELS[GameData.Zone.TOWN]
	hud.zone_time = 0.0 if race != null else 3.0
	_apply_maths()
	_apply_delivery()
	_make_thumbnails.call_deferred()
	if not skip_picker and not no_picker:
		_open_picker()
	skip_picker = false
	if parental.locked():
		_open_parental.call_deferred("lock")

## Police chase only lives in the town.
func _police_on() -> bool:
	return settings.police_mode and not world.is_run() and world.map_id != "sea" and world.map_id != "race" and world.map_id != "ghost" and world.map_id != "wetland"

# ------------------------------------------------------------------ map picker

func _open_picker(mode := "") -> void:
	if picker != null:
		return
	_paused = true
	picker = MapPicker.new()
	picker.current = settings.map
	picker.current_track = settings.race_track
	picker.current_kart = settings.kart_animal
	picker.start_mode = mode
	ui_layer.add_child(picker)
	picker.picked.connect(_on_map_picked)
	hud.visible = false

func _on_map_picked(id: String) -> void:
	sfx.play("click", 0.7)
	if picker.horse != "" and picker.horse != settings.horse_id:
		settings.horse_id = picker.horse
		settings.save()
		if id == settings.map:
			_build_car()
	if picker.boat != "" and picker.boat != settings.boat_id:
		settings.boat_id = picker.boat
		settings.save()
		if id == settings.map:
			_build_car()
			engine.set_kind(settings.engine_for_car())
	if id == "race" and picker.race_track != "" and (picker.race_track != settings.race_track or picker.kart != settings.kart_animal):
		# another track or driver: build the race again
		settings.race_track = picker.race_track
		settings.kart_animal = picker.kart
		settings.map = id
		settings.save()
		if net != null and net.is_client():
			net.leave()
		skip_picker = true
		get_tree().reload_current_scene()
		return
	if id == settings.map:
		if race != null and race.state == "done":
			race.reset_race()
			camera.global_transform = race.camera_xform(0.0, settings.zoom, true)
		picker.queue_free()
		picker = null
		_paused = false
		hud.visible = true
		hud.zone_name = world.title
		hud.zone_time = 3.0
		return
	if id == "ghost" and settings.car_id != "batmobile":
		# the Ghost Town is ridden in the Bat-mobile; the old car comes back when you leave
		settings.prev_car = settings.car_id
		settings.car_id = "batmobile"
		settings.police_mode = false
	elif id != "ghost" and settings.map == "ghost" and settings.car_id == "batmobile" and settings.prev_car != "":
		settings.car_id = settings.prev_car
		settings.prev_car = ""
	settings.map = id
	settings.save()
	if net != null and net.is_client():
		net.leave()   # a friend going to another map stops playing together
	skip_picker = true
	get_tree().reload_current_scene()

## Smooth edges on fast tablets; plain is already light.
## Graphics quality: Low / Medium / High (Auto picks one from the device and
## steps down by itself if the game runs slowly). The matte, softer look is the same at all levels.
func apply_graphics() -> void:
	var q := settings.effective_quality()
	Engine.max_fps = 60
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = [0.6, 0.78, 1.0][q]
	vp.msaa_3d = Viewport.MSAA_2X if q == 2 else Viewport.MSAA_DISABLED
	sun.shadow_enabled = q > 0 and OS.get_environment("NOSHADOW") == ""
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = [40.0, 60.0, 110.0][q]
	environment.glow_enabled = q == 2
	environment.background_mode = Environment.BG_SKY if q == 2 or (sky != null and sky.space) else Environment.BG_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.fog_depth_begin = world.view_range() * 0.55
	environment.fog_depth_end = world.view_range() * 0.95
	camera.far = world.view_range() + 60.0
	if world.map_id == "ghost":
		# misty: the haunted streets fade into purple fog close by
		environment.fog_depth_begin = world.view_range() * 0.3
		environment.fog_depth_end = world.view_range() * 0.8
	if world.map_id == "race":
		# race tracks are long and high up: see further, fog starts later
		environment.fog_depth_begin = world.view_range() * 0.9
		environment.fog_depth_end = world.view_range() * 1.6
		camera.far = world.view_range() * 1.6 + 60.0

## Wetland: a soft, warm, storybook haze (muted greens and tans, golden light).
func _wetland_mood() -> void:
	var sm := environment.sky.sky_material as ProceduralSkyMaterial
	sm.sky_top_color = Color("a9bfc0")
	sm.sky_horizon_color = Color("eadfc4")
	sm.ground_bottom_color = Color("9aa27a")
	sm.ground_horizon_color = Color("eadfc4")
	environment.background_color = Color("dfd8bc")
	environment.ambient_light_color = Color(0.95, 0.9, 0.8)
	environment.ambient_light_energy = 0.4
	environment.fog_light_color = Color("e3dcc0")
	environment.adjustment_saturation = 0.8
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 0.64
	sun.rotation_degrees = Vector3(-38, -35, 0)

func _setup_environment() -> void:
	# a soft, matte, slightly muted look: gentle sky, warm sun, filmic tone mapping,
	# a little less colour saturation
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("7fa9cc")
	sm.sky_horizon_color = Color("d9e4e8")
	sm.ground_bottom_color = Color("8a9a7a")
	sm.ground_horizon_color = Color("d9e4e8")
	sm.sun_angle_max = 30.0
	sky.sky_material = sm
	env.sky = sky
	env.background_color = Color("b9d3e3")
	env.ambient_light_color = Color(0.86, 0.88, 0.92)
	env.ambient_light_energy = 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.9
	env.adjustment_contrast = 1.03
	env.glow_intensity = 0.35
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("d4e2ea")
	env.fog_sky_affect = 0.0
	environment = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 0.78
	sun.light_color = Color(1.0, 0.96, 0.9)
	sun.shadow_blur = 2.0
	sun.shadow_opacity = 0.7
	add_child(sun)

func _cp3() -> Vector3:
	return Vector3(car.x, 0.0, car.z)

func _kart_colour() -> Color:
	return KartModel.KART_COLOURS[KartModel.animal_index(settings.kart_animal)]

func _build_car() -> void:
	var entry := GameData.car_by_id(settings.car_id)
	if world.map_id == "sea":
		entry = GameData.boat_by_id(settings.boat_id)
	if world.map_id == "race":
		entry = {"kart": settings.kart_animal, "kart_colour": _kart_colour(), "number": 1}
	if world.map_id == "wetland":
		entry = GameData.horse_by_id(settings.horse_id)
	visual.build(entry, settings.colour, _police_on())
	if not _police_on() and world.map_id != "sea" and world.map_id != "race" and world.map_id != "wetland":
		visual.add_garage(settings.garage_on.filter(func(id): return settings.garage_owned.has(id)))
	visual.lights_on = false
	if hud != null:
		hud.lights_on = false
	_painted = -1
	car.half_w = clampf(visual.width * 0.5, 0.7, 1.4)
	car.half_len = maxf(visual.length * 0.5, car.half_w + 0.2)
	car.wheel_r = 0.48
	if sky != null:
		sky.set_visual(visual)
	if delivery != null and delivery.active and delivery.kind != "":
		visual.set_parcel(delivery.kind)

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
	engine.volume = 0.0 if _horse_map() else settings.engine_volume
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
	if world.map_id == "sea":
		m = "beach"
		a = "amb_beach"
	if world.map_id == "wetland":
		m = "farm"
		a = "amb_forest"
	if world.map_id == "ghost":
		m = "ghost"
		a = "amb_chimes"
	music.stream = _music_streams[m]
	music.play()
	ambience.stream = _amb_streams[a]
	ambience.play()

# ------------------------------------------------------------------ frame

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_tick_parental(delta)
	_net_step(dt)
	if _paused or parental_ui != null:
		# everything stands still while a menu is open; the camera still follows
		# the settings (zoom, view) so you can see the change
		engine.update(dt, 0.0, 0.0, 0.0)
		if race != null:
			camera.global_transform = race.camera_xform(dt, settings.zoom)
		elif not park.riding and not wpark.riding:
			_update_camera(dt)
		return
	sky.update(dt, Vector3(car.x, 0, car.z), Vector3(sin(car.move_heading), 0, cos(car.move_heading)) * car.speed)
	hud.wipers = settings.rider_view and sky.rain > 0.3 and not park.riding
	if race != null:
		_race_step(dt, delta)
		return
	park.update(dt)
	if park.riding:
		camera.global_transform = park.ride_camera()
		camera.fov = 70.0
		engine.update(dt, 0.0, 0.0, 0.0)
		hud.riding = true
		return
	wpark.update(dt, car)
	if wpark.riding:
		camera.global_transform = wpark.ride_camera(car)
		camera.fov = 65.0
		engine.update(dt, 0.45, 0.3, absf(car.speed) / CarPhysics.MAX_SPEED)
		visual.update_visual(car, dt)
		hud.riding = true
		return
	hud.riding = false
	if park.at_gate(Vector2(car.x, car.z)) and not _paused:
		_start_ride()
		return
	if wpark.at_gate(Vector2(car.x, car.z)) and not _paused:
		car.speed = 0.0
		guide.visible = false
		wpark.start_ride()
		return
	var steer := 0.0
	var throttle := 0.0
	if not _paused:
		hud.absolute = not (settings.turn_view or settings.rider_view or settings.gamepad)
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
	car.fuel_k = fuel.update(dt, car)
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
			effects.splash(_cp3(), Color(0.45, 0.7, 0.85))
		elif car.last_hit != null and car.last_hit.kind == "candy":
			sfx.play("plop", 0.6, 1.2, 0.3)
	elif car.touch > 0.0:
		# a gentle touch: a soft little sound, nothing else
		sfx.play("plop", clampf(car.touch / 20.0, 0.15, 0.4), randf_range(0.8, 1.0), 0.3)
		car.touch = 0.0
		car.touch_cooldown = 0.8
	if stone:
		sfx.play("snare", 0.18, randf_range(1.3, 1.6), 0.15)
		effects.puff(_cp3())
	if squeal and not _horse_map():
		sfx.play("brake_squeak", clampf(absf(car.speed) / 14.0, 0.25, 0.6), randf_range(0.95, 1.05), 0.5)
	if changed:
		sfx.play("click", 0.35)
	# reverse beeps while backing up
	if car.reversing() and not _horse_map() and (absf(car.speed) > 0.2 or throttle < 0.0):
		_reverse_beep -= dt
		if _reverse_beep <= 0.0:
			_reverse_beep = 0.75
			sfx.play("reverse_beep", 0.45)
	else:
		_reverse_beep = 0.0
	sfx.skid(car.drifting and not _horse_map(), clampf(absf(car.drift_angle) * 3.0, 0.4, 1.0))

	gearbox.update(dt, car.speed, CarPhysics.MAX_SPEED * car.speed_scale, throttle, car.reversing(), car.braking)
	if gearbox.just_shifted and not _horse_map():
		sfx.play("shift", 0.3, randf_range(0.95, 1.05))
	engine.update(dt, gearbox.rpm, gearbox.engine_load, absf(car.speed) / max_speed)

	_update_camera(dt)
	extras.update(dt, car)
	maths.update(dt, car)
	delivery.update(dt, car)
	sea_fun.update(dt, car)
	if wetland_fun != null:
		wetland_fun.update(dt, car)
		if car.cleared_low and car.hop < 0.05:
			car.cleared_low = false
			_on_fun("hurdle", _cp3(), null)
	_update_guide(dt)
	_watch_speed(delta)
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
	hud.delivery_on = delivery.active
	hud.fuel = fuel.level if fuel.enabled else -1.0
	hud.fuel_filling = fuel.filling
	hud.gate_spots = sea_fun.gate_spots()
	hud.fuel_spots = world.fuel_stations.map(func(st): return st.p) if fuel.enabled else []
	hud.maths_text = maths.text if maths.active else ""
	hud.maths_number = maths.number
	hud.maths_score = maths.first_try
	hud.answer_spots = maths.positions() if maths.active else []
	hud.answer_hint = maths.answer_pos() if maths.active and maths.hint else null

	_save_timer -= dt
	if _save_timer < 0.0:
		_save_timer = 20.0
		settings.save()

# ------------------------------------------------------------------ playing together on Wi-Fi

func _seed_used() -> int:
	return 7 if settings.map in ["safari", "jungle", "race"] else settings.map_seed

func _my_look() -> Dictionary:
	return {"car": settings.car_id, "colour": settings.colour, "boat": settings.boat_id, "horse": settings.horse_id, "police": _police_on(), "kart": settings.kart_animal}

func _hook_net() -> void:
	net = get_node_or_null("/root/Net")
	if net == null:
		return
	net.welcome.connect(_on_net_welcome)
	net.car_state.connect(_on_net_car)
	net.car_look.connect(_on_net_look)
	net.honk.connect(_on_net_honk)
	net.stars.connect(func(list): extras.spawn_stars(list))
	net.star_taken.connect(func(i): extras.take_star(i))
	net.want_stars.connect(func(id): net.send_stars(_star_list(), id))
	net.peer_joined.connect(_on_net_joined)
	net.peer_left.connect(_on_net_left)
	net.ended.connect(_on_net_ended)
	extras.stars_spawned.connect(func():
		if net.is_host():
			net.send_stars(_star_list()))
	extras.star_index_taken.connect(func(i): net.send_star_taken(i))
	if net.is_host():
		net.map_name = world.title
		net.send_welcome(_net_map(), _seed_used())
		net.send_stars(_star_list())
	elif net.is_client():
		extras.wait_for_host = true
		net.ask_stars()
	if net.active():
		net.send_look(_my_look())

## Star spots with a "gone" flag: Vector3(x, z, 1 if taken).
func _star_list() -> Array:
	var out := []
	for st in extras.stars:
		out.append(Vector3(st.pos.x, st.pos.y, 1.0 if st.gone else 0.0))
	return out

func _on_net_joined(id: int) -> void:
	net.send_look(_my_look(), id)
	if net.is_host():
		net.send_welcome(_net_map(), _seed_used(), id)
		net.send_stars(_star_list(), id)
		hud.message = "A friend joined!"
		hud.message_time = 2.5
		sfx.play("levelup", 0.7)
	elif id == 1:
		extras.wait_for_host = true

func _on_net_left(id: int) -> void:
	if friends.has(id):
		friends[id].visual.queue_free()
		friends.erase(id)
		hud.message = "A friend left"
		hud.message_time = 2.0

func _on_net_ended(why: String) -> void:
	for id in friends.keys():
		friends[id].visual.queue_free()
	friends.clear()
	extras.wait_for_host = false
	if extras.stars.is_empty() and world.map_id != "race":
		extras.spawn_stars()
	if why == "host_left":
		hud.message = "The host stopped playing together"
		hud.message_time = 3.0

## The host's map: go there (reloading if it's a different one).
## The map name sent to friends: the race track goes with it ("race/moon").
func _net_map() -> String:
	return "race/" + settings.race_track if settings.map == "race" else settings.map

func _on_net_welcome(map_full: String, seed_value: int) -> void:
	var map := map_full.get_slice("/", 0)
	var track := map_full.get_slice("/", 1) if map_full.contains("/") else settings.race_track
	var same := map == settings.map and (map in ["safari", "jungle", "race"] or seed_value == settings.map_seed)
	if map == "race" and track != settings.race_track:
		same = false
	if not same:
		settings.race_track = track
		settings.map = map
		settings.map_seed = seed_value
		settings.save()
		skip_picker = true
		get_tree().reload_current_scene.call_deferred()
		return
	if picker != null:
		_on_map_picked(settings.map)
	hud.message = "Playing together!"
	hud.message_time = 2.5
	sfx.play("levelup", 0.7)
	net.ask_stars()

func _friend(id: int) -> Dictionary:
	if friends.has(id):
		return friends[id]
	var v := CarVisual.new()
	add_child(v)
	var f := {"visual": v, "phys": CarPhysics.new(), "xf": Transform3D.IDENTITY, "cur": Transform3D.IDENTITY,
		"vel": Vector3.ZERO, "speed": 0.0, "t": 0.0, "look": {}, "fresh": true}
	var lbl := Label3D.new()
	lbl.text = "Friend %d" % (friends.size() + 1)
	lbl.font_size = 72
	lbl.outline_size = 16
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.modulate = [Color("3a86ff"), Color("8ac926"), Color("ff006e")][friends.size() % 3]
	lbl.outline_modulate = Color(1, 1, 1)
	add_child(lbl)
	f.label = lbl
	friends[id] = f
	_build_friend(f, {"car": "sedan", "colour": 4, "boat": "jetski", "police": false})
	return f

func _build_friend(f: Dictionary, look: Dictionary) -> void:
	f.look = look
	var entry := GameData.car_by_id(str(look.get("car", "sedan")))
	if world.map_id == "sea":
		entry = GameData.boat_by_id(str(look.get("boat", "jetski")))
	if world.map_id == "wetland":
		entry = GameData.horse_by_id(str(look.get("horse", "chestnut")))
	if world.map_id == "race":
		var animal := str(look.get("kart", "dog"))
		entry = {"kart": animal, "kart_colour": KartModel.KART_COLOURS[KartModel.animal_index(animal)], "number": 5}
	(f.visual as CarVisual).build(entry, int(look.get("colour", 4)), bool(look.get("police", false)) and world.map_id != "sea")

func _on_net_car(id: int, xf: Transform3D, vel: Vector3, speed: float) -> void:
	var f := _friend(id)
	f.xf = xf
	f.vel = vel
	f.speed = speed
	f.t = 0.0
	if f.fresh:
		f.fresh = false
		f.cur = xf

func _on_net_look(id: int, look: Dictionary) -> void:
	var f := _friend(id)
	if look != f.look:
		_build_friend(f, look)

func _on_net_honk(id: int, kind: String) -> void:
	if not friends.has(id):
		return
	var p: Vector3 = friends[id].cur.origin
	var d := p.distance_to(Vector3(car.x, p.y, car.z))
	sfx.play(kind, clampf(1.2 - d / 80.0, 0.25, 1.0), randf_range(0.95, 1.08))
	effects.sparkle(p + Vector3.UP * 2.0)

func _net_step(dt: float) -> void:
	if net == null:
		_hook_net()
		if net == null:
			return
	if not net.active():
		return
	_net_send -= dt
	if _net_send <= 0.0:
		_net_send = 1.0 / 15.0
		var xf: Transform3D = visual.pivot.global_transform.orthonormalized() if visual.pivot != null else visual.global_transform
		var vel := Vector3(sin(car.move_heading), 0, cos(car.move_heading)) * car.speed
		if race != null:
			vel = (race.track.sample(race.player().s)[1] as Vector3) * float(race.player().v)
		net.send_car(xf, vel, car.speed)
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 5.0
		net.send_look(_my_look())
	var spots := []
	for id in friends:
		var f: Dictionary = friends[id]
		f.t += dt
		var target: Transform3D = f.xf
		target.origin += f.vel * minf(f.t, 0.3)
		var cur: Transform3D = f.cur
		var k := minf(1.0, dt * 10.0)
		cur.origin = cur.origin.lerp(target.origin, k)
		cur.basis = Basis(cur.basis.get_rotation_quaternion().slerp(target.basis.get_rotation_quaternion(), k))
		f.cur = cur
		var ph: CarPhysics = f.phys
		ph.rail = true
		ph.rail_xform = cur
		ph.speed = f.speed
		ph.wheel_spin += f.speed * dt / 0.45
		(f.visual as CarVisual).update_visual(ph, dt)
		(f.label as Label3D).position = cur.origin + Vector3.UP * 3.4
		spots.append(Vector2(cur.origin.x, cur.origin.z))
		# friends' cars are solid: a soft push apart (not on the race track)
		if race == null and not park.riding and not wpark.riding:
			var d := Vector2(car.x - cur.origin.x, car.z - cur.origin.z)
			var dl := d.length()
			if dl < 2.8 and dl > 0.01 and absf(cur.origin.y - car.hop) < 2.0:
				car.x += d.x / dl * (2.8 - dl) * 0.5
				car.z += d.y / dl * (2.8 - dl) * 0.5
	hud.friend_spots = spots

func _open_net_ui() -> void:
	if net_ui != null:
		return
	if net == null:
		_hook_net()
	if net == null:
		return
	net_ui = NetUI.new()
	ui_layer.add_child(net_ui)
	net_ui.setup(net, world.title)
	net_ui.closed.connect(_close_net_ui)

func _close_net_ui() -> void:
	if net_ui == null:
		return
	net_ui.queue_free()
	net_ui = null
	sfx.play("close", 0.6)

# ------------------------------------------------------------------ parental play-time limit

func _tick_parental(delta: float) -> void:
	match parental.tick(delta):
		"5":
			hud.message = "5 minutes left!"
			hud.message_time = 3.0
			sfx.play("ding", 0.7)
		"1":
			hud.message = "1 minute left!"
			hud.message_time = 3.0
			sfx.play("ding", 0.7)
		"up":
			_open_parental("lock")

func _open_parental(m: String) -> void:
	if parental_ui != null:
		return
	if m == "lock":
		sfx.play("victory", 0.6)
		engine.update(0.0, 0.0, 0.0, 0.0)
	parental_ui = ParentalUI.new()
	ui_layer.add_child(parental_ui)
	parental_ui.setup(parental, m)
	parental_ui.closed.connect(_close_parental)
	parental_ui.exit_game.connect(_quit_game)
	hud.visible = false

func _close_parental() -> void:
	if parental_ui == null:
		return
	parental_ui.queue_free()
	parental_ui = null
	sfx.play("close", 0.6)
	if parental.locked():
		_open_parental.call_deferred("lock")
		return
	if panel == null and picker == null and pause_menu == null:
		_paused = false
		hud.visible = true

## The race track: the car rides the track; the dial steers across it and sets the speed.
func _race_step(dt: float, delta: float) -> void:
	hud.absolute = false
	hud.keyboard_drive()
	var steer := hud.steer
	var throttle := hud.throttle
	if test_input != null:
		steer = test_input.x
		throttle = test_input.y
	race.update(dt * race.slowmo, steer, throttle)
	var me := race.player()
	camera.global_transform = race.camera_xform(dt, settings.zoom)
	var fast := clampf(me.v / RaceGame.TOP, 0.0, 1.5)
	var want_fov := 60.0 + 10.0 * fast + (8.0 if me.boost > 0.0 else 0.0)
	camera.fov = lerpf(camera.fov, want_fov, minf(1.0, dt * 3.0))
	gearbox.update(dt, me.v, RaceGame.TOP, maxf(throttle, 0.0), false, car.braking)
	if gearbox.just_shifted:
		sfx.play("shift", 0.3, randf_range(0.95, 1.05))
	engine.update(dt, gearbox.rpm, gearbox.engine_load, me.v / RaceGame.BOOST_TOP)
	visual.update_visual(car, dt)
	guide.visible = false
	if _count_t > 0.0:
		_count_t -= dt
		if _count_t <= 0.0:
			hud.race_count = ""
	hud.speed01 = me.v / RaceGame.BOOST_TOP
	hud.gear_label = str(gearbox.gear + 1)
	hud.boosting = me.boost > 0.0
	hud.stars_left = race.stars.filter(func(st): return not st.gone).size()
	hud.total_stars = settings.total_stars
	hud.car_pos = Vector2(car.x, car.z)
	hud.car_heading = car.heading
	hud.star_spots = []
	hud.race_lap = race.lap_of_player()
	hud.race_laps = race.laps
	hud.race_place = race.place_of_player()
	hud.boost_charge = race.boost_charge
	hud.racer_spots = race.map_spots()
	hud.fuel = -1.0
	if _results_t > 0.0:
		_results_t -= dt
		if _results_t <= 0.0:
			_open_results()
	_watch_speed(delta)
	_save_timer -= dt
	if _save_timer < 0.0:
		_save_timer = 20.0
		settings.save()

const RACE_PRIZE := [5, 3, 2, 1]

func _on_race(kind: String, data: Variant) -> void:
	match kind:
		"count":
			var c: int = data
			if c > 0:
				hud.race_count = str(c)
				sfx.play("ding", 0.8, 1.0)
			else:
				hud.race_count = "GO!"
				_count_t = 1.0
				sfx.play("ding", 0.9, 1.6)
				sfx.play("boost", 0.7)
		"lap":
			var n: int = data
			hud.message = "Last lap!" if n == race.laps else "Lap %d!" % n
			hud.message_time = 2.0
			sfx.play("ding", 0.8, 1.3)
		"boost":
			sfx.play("boost", 0.9)
			sfx.play("whoosh", 0.7)
		"pad":
			sfx.play("boost", 0.6, 1.15)
			sfx.play("whoosh", 0.5, 1.2)
		"jump":
			sfx.play("wheee", 0.9, randf_range(0.95, 1.1))
			effects.confetti(visual.global_position, 90)
			hud.message = ["WHEEE!", "Big air!", "Fly, fly!"][randi() % 3]
			hud.message_time = 1.4
		"spiral":
			hud.message = "Up the spiral!"
			hud.message_time = 1.8
			sfx.play("ding", 0.6, 1.4)
		"drop":
			sfx.play("wheee", 1.0, 0.9)
			hud.message = "Big drop!"
			hud.message_time = 1.6
		"water":
			if data:
				sfx.play("splash", 0.8)
				hud.message = "Under the sea! Look, fish!"
				hud.message_time = 1.8
			else:
				sfx.play("splash", 0.5, 1.3)
		"land":
			sfx.play("land", 0.8)
		"loop":
			sfx.play("wheee", 0.9, 1.15)
			hud.message = "Loop-the-loop!"
			hud.message_time = 1.8
		"bump":
			sfx.boing(clampf(float(data) * 3.0, 4.0, 18.0))
		"star":
			_on_fun("star", data, null)
		"finish":
			var place: int = data
			var prize: int = RACE_PRIZE[clampi(place - 1, 0, 3)]
			settings.total_stars += prize
			hud.message = "You came %s! +%d stars" % [Hud.PLACES[clampi(place - 1, 0, 3)], prize]
			hud.message_time = 2.5
			sfx.play("victory")
			effects.confetti(visual.global_position, 200 if place == 1 else 120)
			settings.save()
			_results_t = 2.2
			_results_prize = prize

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
## Three views: the map stays still (north up, seen from high behind), the map turns
## with the car, or City Rider (low and close behind the car, seeing far ahead).
func _update_camera(dt: float, snap := false) -> void:
	var z := clampf(settings.zoom, 0.5, 3.0)
	var target := Vector3(car.x, car.ground_h + (car.hop - car.ground_h) * 0.3, car.z)
	var height: float
	var back: float
	var ahead: float
	if settings.rider_view:
		_cam_heading = lerp_angle(_cam_heading, car.heading, minf(1.0, dt * 5.0))
		height = 6.8 * z
		back = 10.0 * z
		ahead = 12.0
	elif settings.turn_view:
		_cam_heading = lerp_angle(_cam_heading, car.heading, minf(1.0, dt * 4.0))
		height = 18.0 * z
		back = 10.0 * z
		ahead = 6.0 * z
	else:
		_cam_heading = 0.0
		height = 16.0 * z
		back = 13.0 * z
		ahead = 0.0
	var fwd := Vector3(sin(_cam_heading), 0, cos(_cam_heading))
	var look := target + fwd * ahead
	if not settings.rider_view and not settings.turn_view:
		# the map stays still; the camera glides a little ahead of where the car is going
		var vel := Vector3(sin(car.move_heading), 0, cos(car.move_heading)) * car.speed
		var lead := vel / CarPhysics.MAX_SPEED * 7.0 * z
		_lead = lead if snap else _lead.lerp(lead, minf(1.0, dt * 1.2))
		look = target + _lead
	var desired := look - fwd * back + Vector3.UP * height
	if settings.rider_view:
		desired = target - fwd * back + Vector3.UP * height
	if snap:
		_cam_pos = desired
		_cam_look = look
	else:
		_cam_pos = _cam_pos.lerp(desired, minf(1.0, dt * 6.0))
		_cam_look = _cam_look.lerp(look, minf(1.0, dt * 8.0))
	# no camera shake: a moving screen makes some people feel sick
	camera.position = _cam_pos
	camera.fov = 62.0 if settings.rider_view else 55.0
	camera.look_at(_cam_look, Vector3.UP)

## Auto graphics: if the game runs slowly for a while, step down a level (remembered).
var _fps_time := 0.0
var _fps_frames := 0
var _fps_wait := 4.0

func _watch_speed(delta: float) -> void:
	if settings.quality >= 0 or _paused or test_input != null:
		return
	if _fps_wait > 0.0:
		_fps_wait -= delta   # skip the first seconds while everything loads
		return
	_fps_time += delta
	_fps_frames += 1
	if _fps_time >= 6.0:
		var fps := _fps_frames / _fps_time
		_fps_time = 0.0
		_fps_frames = 0
		if fps < 40.0 and settings.auto_level > 0:
			settings.auto_level -= 1
			settings.save()
			apply_graphics()
			_fps_wait = 3.0

## The floating arrow: points the way to whoever you're chasing (the cheeky car in
## police chase, the rival on the runs), or to the nearest star in City Rider.
func _update_guide(dt: float) -> void:
	var cp := Vector2(car.x, car.z)
	var target = null
	var urgent := false
	if fuel.needs_fuel() and not world.fuel_stations.is_empty():
		# low on fuel beats everything: show the way to the nearest station
		target = world.nearest_fuel(cp).p
		urgent = true
	elif maths.active and maths.hint:
		target = maths.answer_pos()
		urgent = true
	elif delivery.active and delivery.target() != null:
		target = delivery.target()
		urgent = true
	elif _police_on():
		target = extras.robber_lane_pos()
	elif world.is_run() and not extras.rival.is_empty():
		var rp: Vector2 = extras.rival.pos
		# only while the rival is ahead of us
		var fwd := Vector2(sin(car.heading), cos(car.heading))
		if (rp - cp).dot(fwd) > 0.0:
			target = rp
	elif settings.rider_view and maths.active:
		target = maths.nearest_pos(cp)
	elif world.map_id == "sea" and sea_fun.next_gate_near(cp) != null:
		target = sea_fun.next_gate_near(cp)
	elif settings.rider_view:
		var best := INF
		for p in extras.star_positions():
			var d := cp.distance_squared_to(p)
			if d < best:
				best = d
				target = p
	var show: bool = target != null and (target as Vector2).distance_to(cp) > 14.0 and (urgent or settings.rider_view or _police_on() or world.is_run() or world.map_id == "sea")
	guide.update_guide(dt, cp, target if show else null, settings.rider_view)

# ------------------------------------------------------------------ events

## Special vehicles play their own real-world horn or siren.
const SPECIAL_HORNS := {"fire": "siren_fire", "ambulance": "siren_amb", "icecream": "icecream_chime",
	"tractor": "tractor_horn", "garbage": "air_horn", "monster": "air_horn", "pickup": "horn_beep", "batmobile": "spooky_horn"}

func _horse_map() -> bool:
	return world.map_id == "wetland"

## The jump button (or key): the horse leaps over fences, logs and hurdles.
func _on_jump() -> void:
	if _paused or not _horse_map():
		return
	if car.jump():
		sfx.play("whoosh", 0.5, randf_range(1.25, 1.45), 0.2)

func _on_hoof(strength: float) -> void:
	sfx.play("hoof%d" % (1 + randi() % 3), 0.35 + 0.55 * strength, randf_range(0.92, 1.08))

func _on_horn() -> void:
	var kind := "horn_beep"
	var own: String = SPECIAL_HORNS.get(settings.car_id, "") if world.map_id != "sea" and world.map_id != "race" and world.map_id != "wetland" else ""
	if _horse_map():
		kind = "horse"
		sfx.play("horse", 0.9, randf_range(0.95, 1.08))
	elif _police_on():
		sfx.play("horn_beep")
	elif own != "":
		# fire truck, ambulance, ice cream van, tractor and trucks sound like the real thing
		kind = own
		sfx.play(own, 0.8)
	else:
		kind = sfx.horn()
	if net != null:
		net.send_honk(kind)
	extras.honk(car.x, car.z)

func _on_fun(kind: String, pos: Vector3, data: Variant) -> void:
	match kind:
		"star":
			if world.map_id == "ghost":
				sfx.play("ghost_pop", 0.85, randf_range(0.9, 1.15), 0.06)   # a cheerful "boo!"
				sfx.play("star", 0.25, randf_range(1.2, 1.4), 0.06)
			else:
				sfx.play("star", 0.32, randf_range(0.96, 1.08), 0.06)   # a soft little ting
			hud.stars += 1
			hud.star_pop = 1.0
			var before := _unlocked_count()
			settings.total_stars += 1
			if _unlocked_count() > before:
				var newest := _newest_unlocked()
				hud.message = "New car: %s!" % newest
				hud.message_time = 3.0
				sfx.play("levelup", 0.9)
				effects.confetti(_cp3(), 120)
		"all_stars":
			hud.message = "All the ghosts! Boo-hooray!" if world.map_id == "ghost" else "All the stars! Hooray!"
			hud.message_time = 3.5
			sfx.play("victory")
			effects.confetti(pos, 150)
		"hurdle":
			sfx.play("ding", 0.7, 1.2)
			sfx.play("horse", 0.45, randf_range(1.0, 1.15), 1.5)
			effects.sparkle(pos)
			hud.message = "Great jump!"
			hud.message_time = 1.4
		"frog":
			sfx.play("plop", 0.55, randf_range(1.2, 1.6), 0.15)
		"pond":
			sfx.play("splash", 0.35, randf_range(1.1, 1.4), 0.25)
			effects.splash(pos, Color(0.7, 0.85, 0.85))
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
			if world.map_id == "sea":
				sfx.play("splash", 0.9)
				effects.splash(pos, Color(0.85, 0.95, 1.0))
			else:
				sfx.play("land", 0.8)
				sfx.play("snare", 0.25)
		"gate":
			sfx.play("ding", 0.8, 1.0 + 0.08 * float(data))
			effects.sparkle(pos)
			hud.message = "Gate %d of 5!" % (int(data) + 0)
			hud.message_time = 1.4
		"trail":
			sfx.play("wheee", 0.9)
			sfx.play("star", 0.8, 1.2)
			effects.confetti(pos, 140)
			settings.total_stars += int(data)
			hud.message = "All 5 gates! +%d stars" % int(data)
			hud.message_time = 3.0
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
			if world.map_id == "town":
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
		"picked":
			visual.set_parcel(str(data))
			sfx.play("door", 0.7)
			sfx.play("coin", 0.6)
			hud.message = ("Pizza" if data == "pizza" else "Parcel") + " on! Follow the arrow"
			hud.message_time = 3.0
		"delivered":
			visual.set_parcel("")
			sfx.play("doorbell", 0.9)
			sfx.play("star", 0.6, 1.1)
			hud.message = "Delivered! Thank you!"
			hud.message_time = 2.5
			effects.confetti(pos, 120)
			settings.total_stars += 2
			hud.deliveries = delivery.done
		"correct":
			sfx.play("ding", 0.9)
			sfx.play("star", 0.5, 1.1)
			hud.message = ["Yes!", "Well done!", "Super!", "You got it!", "Brilliant!"].pick_random()
			hud.message_time = 1.6
			effects.confetti(pos, 90)
			settings.total_stars += 1
		"wrong":
			sfx.play("uhoh", 0.7)
			sfx.play("boing2", 0.4)
			hud.message = "Not %d. Follow the arrow!" % int(data)
			hud.message_time = 2.2
		"round":
			var n: int = data
			sfx.play("ding", 0.9)
			sfx.play("victory", 0.9)
			hud.message = "%d out of 10 first time!" % n if n < 10 else "10 out of 10! Amazing!"
			hud.message_time = 4.0
			effects.confetti(pos, 160)
			effects.confetti(_cp3(), 120)
			settings.total_stars += 3
		"rival":
			sfx.play("horn_beep", 0.5, 1.3, 1.5)
			sfx.play("laugh2", 0.4, 1.3, 1.5)

## Into the theme park: hide the car and ride the rollercoaster.
func _start_ride() -> void:
	_ride_car = {"speed": car.speed}
	car.speed = 0.0
	visual.visible = false
	guide.visible = false
	park.start_ride()

func _on_ride(kind: String) -> void:
	match kind:
		"start":
			hud.message = "Rollercoaster!"
			hud.message_time = 2.5
			sfx.play("levelup", 0.7)
		"clack":
			sfx.play("click", 0.35, randf_range(0.9, 1.1))
		"drop":
			sfx.play("wheee", 1.0, randf_range(0.95, 1.1))
			sfx.play("whoosh", 0.7)
		"end":
			visual.visible = true
			var rp: Vector2 = world.theme_park.road_point
			var rd: Vector2 = world.theme_park.road_dir
			car.x = rp.x
			car.z = rp.y
			car.heading = atan2(rd.x, rd.y)
			car.move_heading = car.heading
			car.speed = 0.0
			_cam_heading = car.heading
			_update_camera(1.0, true)
			hud.message = "What a ride!"
			hud.message_time = 3.0
			sfx.play("victory", 0.8)
			effects.confetti(_cp3() + Vector3.UP * 2.0, 140)

func _on_water_ride(kind: String) -> void:
	match kind:
		"start":
			hud.message = "Water park!"
			hud.message_time = 2.5
			sfx.play("levelup", 0.7)
		"top":
			sfx.play("wheee", 1.0, randf_range(0.95, 1.1))
			sfx.play("whoosh", 0.7)
		"splash":
			sfx.play("splash", 1.0)
			sfx.play("splash", 0.7, 0.8)
			effects.confetti(_cp3() + Vector3.UP * 2.0, 90)
		"end":
			guide.visible = true
			var rp: Vector2 = world.water_park.road_point
			var rd: Vector2 = world.water_park.road_dir
			car.x = rp.x
			car.z = rp.y
			car.heading = atan2(rd.x, rd.y)
			car.move_heading = car.heading
			car.speed = 0.0
			_cam_heading = car.heading
			_update_camera(1.0, true)
			hud.message = "Splashtastic!"
			hud.message_time = 3.0
			sfx.play("victory", 0.8)

## Delivery jobs are a town game mode, like police chase.
func _apply_delivery() -> void:
	var on := settings.delivery_mode and not world.is_run() and world.map_id != "sea" and world.map_id != "wetland" and delivery.can_play()
	if on and not delivery.active:
		delivery.start()
	elif not on and delivery.active:
		delivery.stop()
		visual.set_parcel("")

func _on_fuel(kind: String) -> void:
	match kind:
		"low":
			hud.message = "Fuel is low! Follow the arrow"
			hud.message_time = 3.0
			sfx.play("uhoh", 0.6)
		"empty":
			hud.message = "Out of fuel! Find a fuel station"
			hud.message_time = 3.0
			sfx.play("uhoh", 0.7, 0.9)
		"filling":
			sfx.play("glug", 0.8, randf_range(0.95, 1.05))
		"full":
			hud.message = "Tank full!"
			hud.message_time = 2.0
			sfx.play("powerup", 0.7)
			effects.sparkle(_cp3())

## Maths mode on: hide the stars and start a round. Off: stars come back.
func _apply_maths() -> void:
	extras.set_stars_on(not settings.maths_on)
	if settings.maths_on and race == null:
		maths.start(Vector2(car.x, car.z))
	else:
		maths.stop()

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

# ------------------------------------------------------------------ pause menu & exit

## Back button in the game: everything stops, with big buttons to carry on,
## open settings, change map or leave the game.
func _open_pause() -> void:
	if pause_menu != null:
		return
	_paused = true
	hud.visible = false
	sfx.play("open", 0.6)
	pause_menu = Control.new()
	pause_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_layer.add_child(pause_menu)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.1, 0.2, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_menu.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 18)
	pause_menu.add_child(box)
	var title := Label.new()
	title.text = "Paused"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.2))
	title.add_theme_constant_override("outline_size", 10)
	box.add_child(title)
	for b in [["Keep playing", Color("38b000"), _close_pause], ["Settings", Color("8fd6ff"), func(): _close_pause(); _open_settings()],
			["Change map", Color("ffd166"), func(): _close_pause(); _open_picker()], ["Exit game", Color("e5484d"), _ask_exit]]:
		box.add_child(_big_button(b[0], b[1], b[2]))

func _close_pause() -> void:
	if pause_menu == null:
		return
	pause_menu.queue_free()
	pause_menu = null
	_paused = panel != null or picker != null
	hud.visible = not _paused

func _big_button(text: String, col: Color, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(420, 92)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 40)
	var fc := Color.WHITE if col.get_luminance() < 0.55 else Color("223")
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(st, fc)
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col.lightened(0.1) if st == "hover" else (col.darkened(0.15) if st == "pressed" else col)
		sb.set_corner_radius_all(26)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(on_press)
	return b

var _confirm_box: Control

## "Leave the game?" with a big Yes and No, so a stray tap doesn't quit.
func _ask_exit() -> void:
	if _confirm_box != null:
		return
	_confirm_box = Control.new()
	_confirm_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_box.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_layer.add_child(_confirm_box)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.1, 0.2, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_box.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 18)
	_confirm_box.add_child(box)
	var l := Label.new()
	l.text = "Leave the game?"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 52)
	l.add_theme_color_override("font_color", Color.WHITE)
	box.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)
	var yes := _big_button("Yes, exit", Color("e5484d"), _quit_game)
	yes.custom_minimum_size = Vector2(300, 92)
	var no := _big_button("No, stay", Color("38b000"), _close_confirm)
	no.custom_minimum_size = Vector2(300, 92)
	row.add_child(no)
	row.add_child(yes)

func _close_confirm() -> void:
	if _confirm_box != null:
		_confirm_box.queue_free()
		_confirm_box = null

func _quit_game() -> void:
	settings.save()
	parental.save()
	get_tree().quit()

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
		"parental":
			sfx.play("click", 0.6)
			_open_parental("panel")
		"net":
			sfx.play("click", 0.6)
			_open_net_ui()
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
			_apply_delivery()
			sfx.play("siren_short" if _police_on() else "door", 0.6)
		"map":
			_close_settings()
			_open_picker()
		"engine":
			engine.set_kind(settings.engine_for_car())
			engine.start(false)
			engine.preview()
		"volume":
			_apply_audio_settings()
		"locked":
			sfx.play("horn_beep", 0.5, 0.8)
		"newmap":
			# a fresh random layout: same map, new roads, houses and hills
			sfx.play("wheee", 0.7)
			if net != null and net.is_client():
				net.leave()   # a friend's own new town: stop playing together
			settings.map_seed = randi_range(100, 999999)
			settings.save()
			skip_picker = true
			get_tree().reload_current_scene.call_deferred()
		"boat":
			sfx.play("click", 0.5)
			if world.map_id == "sea":
				_build_car()
				engine.set_kind(settings.engine_for_car())
		"quality":
			# scenery density changes with quality, so start the map again
			sfx.play("click", 0.5)
			settings.save()
			skip_picker = true
			get_tree().reload_current_scene.call_deferred()
		"graphics":
			apply_graphics()
			sfx.play("click", 0.5)
		"view":
			_update_camera(1.0, true)
			sfx.play("click", 0.5)
		"fuel":
			fuel.enabled = settings.fuel_on and not car.water and not _horse_map()
			fuel.level = 1.0
			sfx.play("click", 0.5)
		"delivery":
			_set_police(settings.police_mode)
			_apply_delivery()
			sfx.play("door", 0.6)
		"sky":
			sky.settings_changed()
			sfx.play("click", 0.5)
		"garage":
			_build_car()
			sfx.play("coin", 0.7)
		"maths":
			_apply_maths()
			sfx.play("click", 0.5)
		"maths_opts":
			# new choices: start a fresh round with them
			if maths.active:
				maths.start(Vector2(car.x, car.z))
			sfx.play("click", 0.5)
		"dial", "unlock":
			sfx.play("click", 0.5)
		"zoom":
			pass   # the camera follows on the next frame (the game shows above the menu)
		"tab":
			sfx.play("click", 0.4)
		"exit":
			_ask_exit()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not (event is InputEventKey and (event as InputEventKey).echo):
		_go_back()
		get_viewport().set_input_as_handled()

## Back (Android back button, Esc or gamepad Start): always one step out. Picker/menus close,
## and in the game it opens the pause menu, where you can leave the game.
func _go_back() -> void:
	if net_ui != null and parental_ui == null:
		_close_net_ui()
	elif parental_ui != null:
		if parental_ui.mode == "panel":
			_close_parental()
		elif parental_ui.mode != "lock":
			parental_ui._on_key("back")
	elif picker != null:
		_on_map_picked(settings.map)
	elif results_box != null:
		_results_choice("again")
	elif _confirm_box != null:
		_close_confirm()
	elif panel != null:
		if panel.zoom_mode:
			panel.end_zoom()
		else:
			_close_settings()
	elif pause_menu != null:
		_close_pause()
	else:
		_open_pause()

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_go_back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			settings.save()
			parental.save()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			settings.save()

# ------------------------------------------------------------------ car pictures for the menu

var _thumb_colour := -1
var _thumbs_busy := false

## Renders a small picture of every car (in the chosen colour) for the settings menu.
func _make_thumbnails() -> void:
	if _thumb_colour == settings.colour or _thumbs_busy:
		return
	_thumbs_busy = true
	_thumb_colour = settings.colour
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
		if thumbs.has(c.id):
			(thumbs[c.id] as ImageTexture).update(img)
		else:
			thumbs[c.id] = ImageTexture.create_from_image(img)
		v.queue_free()
	vp.queue_free()
	_thumbs_busy = false
	if panel != null:
		panel.refresh_thumbs(thumbs)


# ------------------------------------------------------------------ race results

var results_box: Control
var _results_t := 0.0
var _results_prize := 0

## Everyone's place after the last lap, with "Race again", "Other track" and "Choose map".
func _open_results() -> void:
	if results_box != null or race == null:
		return
	var box := RaceResults.new()
	box.setup(race.results(), _results_prize, race.track.cfg.title)
	box.chosen.connect(_results_choice)
	ui_layer.add_child(box)
	results_box = box
	hud.visible = false

func _close_results() -> void:
	if results_box != null:
		results_box.queue_free()
		results_box = null
	hud.visible = true

func _results_choice(what: String) -> void:
	sfx.play("click", 0.7)
	match what:
		"again":
			_close_results()
			race.reset_race()
			camera.global_transform = race.camera_xform(0.0, settings.zoom, true)
		"track":
			_close_results()
			_open_picker("track")
		"map":
			_close_results()
			_open_picker()
