class_name Fuel
extends Node3D
## The fuel tank and the fuel stations. The tank starts full each time you play,
## slowly empties as you drive, and fills up when you drive under a station.
## Empty is never "game over": the car just crawls until you reach a station.

signal event(kind: String)   # "low", "empty", "filling", "full"

## Metres you can drive on a full tank.
const TANK_METRES := 2600.0
const LOW := 0.2
## How fast the tank fills under a station (tank per second).
const FILL_RATE := 0.45
## Top speed multiplier when the tank is empty.
const EMPTY_SPEED := 0.4

var world: World
var enabled := true
var level := 1.0
var filling := false
var _last := Vector2.INF
var _warned_low := false
var _warned_empty := false
var _glug := 0.0
var _nags := 0.0
var _signs: Array = []
var _roofs: Array = []   # {p: Vector2, mats: [StandardMaterial3D], a}
var _t := 0.0

func setup(w: World) -> void:
	world = w
	for st in world.fuel_stations:
		_build_station(st)

func _mat(c: Color, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.metallic_specular = 0.2
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _build_station(st: Dictionary) -> void:
	var root := Node3D.new()
	var p: Vector2 = st.p
	var dir: Vector2 = st.dir
	root.position = Vector3(p.x, 0, p.y)
	# local +Z runs along the road, local X across it
	root.rotation.y = atan2(dir.x, dir.y)
	add_child(root)
	var hw := World.FUEL_HALF_W
	var hl := World.FUEL_HALF_L
	var red := _mat(Color("c8574a"))
	var white := _mat(Color("eeeae2"))
	var grey := _mat(Color("6f7780"))
	var blue := _mat(Color("4f86b8"))
	# canopy roof with a red band (it fades while you're under it, so you still see your car)
	var roof_w := _mat(Color("eeeae2"))
	var roof_r := _mat(Color("c8574a"))
	for m in [roof_w, roof_r]:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_box(root, Vector3(hw * 2.0 + 1.6, 0.5, hl * 2.0 + 1.2), Vector3(0, 5.3, 0), roof_w)
	_box(root, Vector3(hw * 2.0 + 1.7, 0.55, hl * 2.0 + 1.3), Vector3(0, 4.95, 0), roof_r)
	_roofs.append({"p": p, "mats": [roof_w, roof_r], "a": 1.0})
	# underside lights
	var glow := _mat(Color(1.0, 0.96, 0.8), 0.6)
	for x in [-hw * 0.5, hw * 0.5]:
		_box(root, Vector3(2.2, 0.06, 0.5), Vector3(x, 4.66, 0), glow)
	# posts
	for sx in [-hw, hw]:
		for sz in [-hl, hl]:
			var post := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.22
			cm.bottom_radius = 0.22
			cm.height = 4.8
			post.mesh = cm
			post.position = Vector3(sx, 2.4, sz)
			post.material_override = white
			root.add_child(post)
		# a pump: body, screen, nozzle, base
		_box(root, Vector3(1.6, 0.25, 1.4), Vector3(sx, 0.12, 0), grey)
		var pump := _box(root, Vector3(0.9, 1.9, 1.0), Vector3(sx, 1.2, 0), blue if sx < 0 else red)
		_box(root, Vector3(0.95, 0.45, 0.7), Vector3(sx, 1.75, 0), white)
		var inward := -signf(sx)
		_box(root, Vector3(0.12, 0.6, 0.2), Vector3(sx + inward * 0.52, 1.25, 0.15), _mat(Color("2b2b30")))
		pump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# a big friendly sign on top
	var label := Label3D.new()
	label.text = "FUEL"
	label.font_size = 160
	label.outline_size = 36
	label.modulate = Color(1.0, 0.86, 0.3)
	label.outline_modulate = Color(0.55, 0.2, 0.15)
	label.pixel_size = 0.012
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	label.position = Vector3(0, 7.0, 0)
	label.no_depth_test = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(label)
	_signs.append(label)

## Called every frame with the car. Returns the speed factor for the car.
func update(dt: float, car: CarPhysics) -> float:
	_t += dt
	for l in _signs:
		l.position.y = 7.0 + 0.2 * sin(_t * 2.0)
	var cp := Vector2(car.x, car.z)
	for r in _roofs:
		var want := 0.3 if cp.distance_to(r.p) < 11.0 else 1.0
		var a: float = move_toward(r.a, want, dt * 3.0)
		if a != r.a:
			r.a = a
			for m in r.mats:
				m.albedo_color.a = a
	if not enabled:
		level = 1.0
		return 1.0
	var p := Vector2(car.x, car.z)
	if _last != Vector2.INF:
		var moved := p.distance_to(_last)
		if moved < 5.0:
			level = maxf(0.0, level - moved / TANK_METRES)
	_last = p
	var was_filling := filling
	filling = world.under_fuel_canopy(p, 0.5) and level < 1.0
	if filling:
		level = minf(1.0, level + FILL_RATE * dt)
		_glug -= dt
		if _glug <= 0.0:
			_glug = 1.2
			event.emit("filling")
		if level >= 1.0:
			event.emit("full")
			_warned_low = false
			_warned_empty = false
	else:
		_glug = 0.0
	if not was_filling and not filling:
		if level < LOW and not _warned_low:
			_warned_low = true
			event.emit("low")
		if level <= 0.0:
			_nags -= dt
			if not _warned_empty or _nags <= 0.0:
				_warned_empty = true
				_nags = 8.0
				event.emit("empty")
	if level > LOW:
		_warned_low = false
	return lerpf(EMPTY_SPEED, 1.0, clampf(level / 0.04, 0.0, 1.0))

## Low on fuel: the guide arrow should point to the nearest station.
func needs_fuel() -> bool:
	return enabled and level < LOW
