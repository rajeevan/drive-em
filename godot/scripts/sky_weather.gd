class_name SkyWeather
extends Node3D
## Day and night, rain and snow. Night dims the sun and sky and lights the
## street lamps and headlights; rain falls around the car, darkens the ground and
## patters; snow drifts down and turns the ground white.

## Day and night take turns: seconds of day, then dusk, night, dawn.
const DAY_LEN := 200.0
const FADE_LEN := 20.0
const NIGHT_LEN := 70.0
## How long each kind of weather lasts when it changes by itself.
const WEATHER_LEN := 90.0
const LIGHT_POOL := 4   # real lights at the nearest street lamps

var settings: GameSettings
var world: World
var env: Environment
var sun: DirectionalLight3D
var visual: CarVisual
var quality := 1

var night := 0.0          # 0 day .. 1 night
var rain := 0.0           # 0..1
var snow := 0.0           # 0..1 (snow on the ground)
var weather_now := "sunny"
var _clock := 0.0
var _wclock := 0.0
var _wcycle := ["sunny", "rain", "sunny", "snow"]
var _wi := 0
var _rain_p: CPUParticles3D
var _snow_p: CPUParticles3D
var _splash_p: CPUParticles3D
var _rain_snd: AudioStreamPlayer
var _lamp_mmi: MultiMeshInstance3D
var _lamp_mat: StandardMaterial3D
var _pools: Array = []
var _pool_t := 0.0
var _base := {}

var space := false   # Moon / Space race: black sky, stars, no weather
var ghost := false   # Ghost Town: always a purple, moonlit night with a little ambient glow

func setup(s: GameSettings, w: World, e: Environment, l: DirectionalLight3D, v: CarVisual, q: int) -> void:
	settings = s
	world = w
	env = e
	sun = l
	visual = v
	quality = q
	space = w.map_id == "race" and w.race_track_id in ["moon", "space"]
	ghost = w.map_id == "ghost"
	if space:
		var sky_sh := ShaderMaterial.new()
		sky_sh.shader = load("res://shaders/space_sky.gdshader")
		sky_sh.set_shader_parameter("mode", 0 if w.race_track_id == "moon" else 1)
		e.sky = Sky.new()
		e.sky.sky_material = sky_sh
		e.sky.radiance_size = Sky.RADIANCE_SIZE_32
		e.background_mode = Environment.BG_SKY
		e.fog_enabled = false
		e.background_color = Color(0.02, 0.02, 0.05)
	_base = {"sun": l.light_energy, "sun_col": l.light_color, "amb": e.ambient_light_energy,
		"amb_col": e.ambient_light_color, "bg": e.background_color, "fog": e.fog_light_color}
	_build_particles()
	_build_lamps()
	_rain_snd = AudioStreamPlayer.new()
	var st: AudioStreamWAV = load("res://assets/sounds/synth/rain.wav").duplicate()
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_end = int(st.get_length() * st.mix_rate) - 1
	_rain_snd.stream = st
	_rain_snd.volume_db = -80.0
	add_child(_rain_snd)
	# start in the chosen weather straight away (no slow fade at the start)
	weather_now = _wanted_weather()
	rain = 1.0 if weather_now == "rain" else 0.0
	snow = 1.0 if weather_now == "snow" else 0.0
	night = 1.0 if (settings.daytime == "night" or ghost) else 0.0
	_apply(0.0)

func _quad_mat(tex: Texture2D, col: Color, fixed_y: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	m.albedo_texture = tex
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if fixed_y else BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	return m

func _build_particles() -> void:
	var k: float = [0.4, 0.7, 1.0][quality]
	_rain_p = CPUParticles3D.new()
	_rain_p.amount = int(900 * k)
	_rain_p.lifetime = 0.9
	_rain_p.local_coords = false
	_rain_p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_p.emission_box_extents = Vector3(28, 1, 28)
	_rain_p.direction = Vector3(0.1, -1, 0)
	_rain_p.spread = 4.0
	_rain_p.initial_velocity_min = 22.0
	_rain_p.initial_velocity_max = 26.0
	_rain_p.gravity = Vector3(0, -10, 0)
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 1.1)
	q.material = _quad_mat(null, Color(0.85, 0.9, 1.0, 0.45), true)
	_rain_p.mesh = q
	_rain_p.emitting = false
	_rain_p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain_p)

	_splash_p = CPUParticles3D.new()
	_splash_p.amount = int(160 * k)
	_splash_p.lifetime = 0.35
	_splash_p.local_coords = false
	_splash_p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_splash_p.emission_box_extents = Vector3(16, 0.0, 16)
	_splash_p.direction = Vector3(0, 1, 0)
	_splash_p.spread = 35.0
	_splash_p.initial_velocity_min = 1.5
	_splash_p.initial_velocity_max = 2.5
	_splash_p.gravity = Vector3(0, -9, 0)
	_splash_p.scale_amount_min = 0.6
	_splash_p.scale_amount_max = 1.0
	var sq := QuadMesh.new()
	sq.size = Vector2(0.12, 0.12)
	sq.material = _quad_mat(FlatArt.glow(), Color(0.9, 0.95, 1.0, 0.7), false)
	_splash_p.mesh = sq
	_splash_p.emitting = false
	add_child(_splash_p)

	_snow_p = CPUParticles3D.new()
	_snow_p.amount = int(900 * k)
	_snow_p.lifetime = 6.0
	_snow_p.preprocess = 6.0
	_snow_p.local_coords = false
	_snow_p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow_p.emission_box_extents = Vector3(30, 1, 30)
	_snow_p.direction = Vector3(0.2, -1, 0.1)
	_snow_p.spread = 25.0
	_snow_p.initial_velocity_min = 2.0
	_snow_p.initial_velocity_max = 3.5
	_snow_p.gravity = Vector3(0.3, -0.6, 0)
	_snow_p.scale_amount_min = 0.6
	_snow_p.scale_amount_max = 1.3
	var fq := QuadMesh.new()
	fq.size = Vector2(0.32, 0.32)
	fq.material = _quad_mat(FlatArt.glow(), Color(1, 1, 1, 0.95), false)
	_snow_p.mesh = fq
	_snow_p.emitting = false
	_snow_p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_snow_p)

## Glowing bulbs on every street lamp (one MultiMesh), plus a few real lights
## that hop to the lamps nearest the car so the road under them lights up.
func _build_lamps() -> void:
	if world.lamps.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.5
	sm.radial_segments = 10
	sm.rings = 5
	mm.mesh = sm
	mm.instance_count = world.lamps.size()
	for i in world.lamps.size():
		mm.set_instance_transform(i, Transform3D(Basis(), world.lamps[i]))
	_lamp_mmi = MultiMeshInstance3D.new()
	_lamp_mmi.multimesh = mm
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color(1, 0.95, 0.8)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1, 0.85, 0.55)
	_lamp_mat.emission_energy_multiplier = 0.0
	_lamp_mmi.material_override = _lamp_mat
	_lamp_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lamp_mmi)
	if quality == 0:
		return
	for i in LIGHT_POOL:
		var o := OmniLight3D.new()
		o.omni_range = 11.0
		o.light_color = Color(1, 0.85, 0.6)
		o.light_energy = 0.0
		o.shadow_enabled = false
		o.visible = false
		add_child(o)
		_pools.append(o)

func _wanted_weather() -> String:
	if space:
		return "sunny"   # no rain on the moon
	if settings.weather == "changes":
		return _wcycle[_wi]
	return settings.weather

## Called when the settings change: jump to the chosen time of day.
func settings_changed() -> void:
	if settings.daytime == "day":
		_clock = 0.0
	elif settings.daytime == "night":
		_clock = DAY_LEN + FADE_LEN

func update(dt: float, car_pos: Vector3, car_vel: Vector3) -> void:
	# time of day
	var want_night := 0.0
	match "night" if ghost else settings.daytime:
		"night":
			want_night = 1.0
		"changes":
			_clock = fmod(_clock + dt, DAY_LEN + NIGHT_LEN + FADE_LEN * 2.0)
			if _clock < DAY_LEN:
				want_night = 0.0
			elif _clock < DAY_LEN + FADE_LEN:
				want_night = (_clock - DAY_LEN) / FADE_LEN
			elif _clock < DAY_LEN + FADE_LEN + NIGHT_LEN:
				want_night = 1.0
			else:
				want_night = 1.0 - (_clock - DAY_LEN - FADE_LEN - NIGHT_LEN) / FADE_LEN
	if space:
		want_night = 0.0
	night = move_toward(night, want_night, dt * 0.5)
	# weather
	if settings.weather == "changes":
		_wclock += dt
		if _wclock > WEATHER_LEN:
			_wclock = 0.0
			_wi = (_wi + 1) % _wcycle.size()
	weather_now = _wanted_weather()
	rain = move_toward(rain, 1.0 if weather_now == "rain" else 0.0, dt * 0.25)
	snow = move_toward(snow, 1.0 if weather_now == "snow" else 0.0, dt * (0.08 if weather_now == "snow" else 0.15))
	# particles follow the car, a little ahead of where it's going
	var ahead := car_pos + car_vel * 0.6
	_rain_p.global_position = ahead + Vector3(0, 16, 0)
	_rain_p.emitting = rain > 0.35
	_splash_p.global_position = Vector3(ahead.x, 0.15, ahead.z)
	_splash_p.emitting = rain > 0.5
	_snow_p.global_position = ahead + Vector3(0, 14, 0)
	_snow_p.emitting = weather_now == "snow"
	_rain_snd.volume_db = linear_to_db(maxf(rain * settings.effects_volume * 0.55, 0.0001))
	if rain > 0.05 and not _rain_snd.playing:
		_rain_snd.play()
	elif rain <= 0.05 and _rain_snd.playing:
		_rain_snd.stop()
	_apply(dt)
	# light pools at the street lamps nearest the car
	_pool_t -= dt
	if not _pools.is_empty() and _pool_t <= 0.0:
		_pool_t = 0.5
		var near := world.lamps.duplicate()
		near.sort_custom(func(a, b): return a.distance_squared_to(car_pos) < b.distance_squared_to(car_pos))
		for i in _pools.size():
			var o: OmniLight3D = _pools[i]
			if i < near.size():
				o.global_position = near[i] - Vector3(0, 0.6, 0)
	for o in _pools:
		o.visible = night > 0.1
		o.light_energy = 1.6 * night

func _apply(_dt: float) -> void:
	var gloom := clampf(rain * 0.35 + snow * 0.1, 0.0, 0.5)
	var nk := night
	if ghost:
		_apply_ghost(gloom)
		return
	sun.light_energy = lerpf(_base.sun * (1.0 - gloom), 0.16, nk)
	sun.light_color = (_base.sun_col as Color).lerp(Color(0.6, 0.7, 1.0), nk)
	sun.shadow_opacity = lerpf(0.7, 0.3, maxf(nk, gloom))
	env.ambient_light_energy = lerpf(_base.amb, 0.2, nk) * (1.0 - gloom * 0.3)
	env.ambient_light_color = (_base.amb_col as Color).lerp(Color(0.45, 0.55, 0.85), nk)
	var bg: Color = (_base.bg as Color).lerp(Color(0.62, 0.66, 0.7), gloom * 1.6)
	env.background_color = bg.lerp(Color(0.07, 0.09, 0.2), nk)
	env.fog_light_color = (_base.fog as Color).lerp(Color(0.66, 0.7, 0.74), gloom * 1.6).lerp(Color(0.08, 0.1, 0.2), nk)
	if space:
		env.background_color = Color(0.02, 0.02, 0.05)
	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var sm := env.sky.sky_material as ProceduralSkyMaterial
		sm.sky_top_color = Color("7fa9cc").lerp(Color("8a939c"), gloom * 1.6).lerp(Color("0b1330"), nk)
		sm.sky_horizon_color = Color("d9e4e8").lerp(Color("aab2b8"), gloom * 1.6).lerp(Color("1d2647"), nk)
	if _lamp_mat != null:
		_lamp_mat.emission_energy_multiplier = 4.0 * nk
	visual.set_night(clampf(nk * 1.3 + gloom * 0.6, 0.0, 1.0))
	RenderingServer.global_shader_parameter_set("wet", rain)
	RenderingServer.global_shader_parameter_set("snow", snow)

## The Ghost Town's night: a purple sky, a pale moonlight and plenty of ambient glow so
## it is spooky but never pitch black.
func _apply_ghost(gloom: float) -> void:
	sun.light_energy = 0.55
	sun.light_color = Color(0.74, 0.7, 1.0)
	sun.shadow_opacity = 0.35
	env.ambient_light_energy = 0.62 * (1.0 - gloom * 0.2)
	env.ambient_light_color = Color(0.62, 0.54, 0.86)
	env.background_color = Color(0.13, 0.07, 0.22)
	env.fog_light_color = Color(0.2, 0.11, 0.3)
	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var sm := env.sky.sky_material as ProceduralSkyMaterial
		sm.sky_top_color = Color("160c33")
		sm.sky_horizon_color = Color("5a2a66")
		sm.ground_bottom_color = Color("1c1030")
		sm.ground_horizon_color = Color("5a2a66")
	if _lamp_mat != null:
		_lamp_mat.emission_energy_multiplier = 4.5
	visual.set_night(1.0)
	RenderingServer.global_shader_parameter_set("wet", rain)
	RenderingServer.global_shader_parameter_set("snow", snow)

func set_visual(v: CarVisual) -> void:
	visual = v
	visual.set_night(clampf(night * 1.3, 0.0, 1.0))
