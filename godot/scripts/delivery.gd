class_name Delivery
extends Node3D
## Delivery jobs: drive into the glowing ring at the pizza & parcel shop, the box
## goes on your roof, then the arrow shows the way to the house. Drive into the
## ring at its door to deliver. No timer, nothing to fail.

signal event(kind: String, pos: Vector3, data: Variant)   # picked / delivered

const RING_R := 4.2

var world: World
var rng := RandomNumberGenerator.new()
var active := false
var state := "to_shop"     # or "to_house"
var kind := ""             # "pizza" or "parcel"
var house := {}
var done := 0
var _shop_ring: MeshInstance3D
var _door_ring: MeshInstance3D
var _house_arrow: Node3D
var _t := 0.0

func setup(w: World) -> void:
	world = w
	rng.randomize()
	if world.depot.is_empty():
		return
	var p: Vector2 = world.depot.p
	_shop_ring = _ring(Color(1.0, 0.6, 0.2))
	_shop_ring.position = Vector3(p.x, 0, p.y)
	_door_ring = _ring(Color(0.35, 0.9, 0.45))
	_build_shop(p, world.depot.dir)
	_house_arrow = _down_arrow()
	visible = false

func can_play() -> bool:
	return not world.depot.is_empty() and not world.houses.is_empty()

func start() -> void:
	if not can_play():
		return
	active = true
	visible = true
	state = "to_shop"
	_door_ring.visible = false
	_house_arrow.visible = false
	_shop_ring.visible = true

func stop() -> void:
	active = false
	visible = false
	kind = ""

## A glowing see-through ring standing on the road (a short open tube, so it is
## never a flat layer on the ground).
func _ring(col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = RING_R
	cm.bottom_radius = RING_R
	cm.height = 2.4
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 32
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(col.r, col.g, col.b, 0.35)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 1.0
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)

## The shop: a stack of boxes and pizza boxes on the pavement and a big sign.
func _build_shop(p: Vector2, dir: Vector2) -> void:
	var root := Node3D.new()
	root.position = Vector3(p.x, 0, p.y)
	root.rotation.y = atan2(dir.x, dir.y)
	add_child(root)
	var side := World.ROAD_W * 0.5 + 1.6
	_box(root, Vector3(1.0, 0.8, 1.0), Vector3(side, 0.4, -1.0), Color("c49a6c"))
	_box(root, Vector3(0.9, 0.7, 0.9), Vector3(side + 0.2, 1.15, -0.9), Color("b88a5a"))
	_box(root, Vector3(1.0, 0.8, 1.0), Vector3(side, 0.4, 0.3), Color("c49a6c"))
	for i in 4:
		_box(root, Vector3(1.0, 0.15, 1.0), Vector3(side, 0.08 + i * 0.16, 1.6), Color("e8d2a6"))
	var shop_sign := Label3D.new()
	shop_sign.text = "PIZZA & PARCELS"
	shop_sign.font_size = 120
	shop_sign.outline_size = 28
	shop_sign.modulate = Color(1.0, 0.75, 0.3)
	shop_sign.outline_modulate = Color(0.45, 0.2, 0.1)
	shop_sign.pixel_size = 0.01
	shop_sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	shop_sign.position = Vector3(0, 4.2, 0)
	root.add_child(shop_sign)

## A big bouncing arrow over the house you're delivering to.
func _down_arrow() -> Node3D:
	var root := Node3D.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.35, 0.9, 0.45)
	m.emission_enabled = true
	m.emission = Color(0.3, 0.8, 0.4)
	m.emission_energy_multiplier = 0.4
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.6
	cm.bottom_radius = 0.0
	cm.height = 2.0
	cone.mesh = cm
	cone.material_override = m
	root.add_child(cone)
	var stick := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.6
	sm.bottom_radius = 0.6
	sm.height = 1.8
	stick.mesh = sm
	stick.material_override = m
	stick.position.y = 1.9
	root.add_child(stick)
	add_child(root)
	root.visible = false
	return root

## Where the guide arrow should point, or null.
func target():
	if not active:
		return null
	if state == "to_shop":
		return world.depot.p
	return house.door

func _pick_house(from: Vector2) -> Dictionary:
	var best := {}
	for i in 60:
		var h: Dictionary = world.houses[rng.randi() % world.houses.size()]
		var d: float = from.distance_to(h.door)
		if d > 60.0 and d < 220.0 and not world.under_fuel_canopy(h.door, 4.0):
			return h
		best = h
	return best

func update(dt: float, car: CarPhysics) -> void:
	if not active:
		return
	_t += dt
	var cp := Vector2(car.x, car.z)
	var pulse := 1.0 + 0.04 * sin(_t * 4.0)
	_shop_ring.scale = Vector3(pulse, 1, pulse)
	_door_ring.scale = Vector3(pulse, 1, pulse)
	if _house_arrow.visible:
		_house_arrow.position.y = house.get("top", 12.0) + 1.5 + 0.8 * absf(sin(_t * 3.0))
		_house_arrow.rotation.y = _t * 1.5
	if state == "to_shop":
		if cp.distance_to(world.depot.p) < RING_R + 1.8:
			kind = "pizza" if rng.randf() < 0.5 else "parcel"
			house = _pick_house(cp)
			state = "to_house"
			_shop_ring.visible = false
			var d: Vector2 = house.door
			_door_ring.position = Vector3(d.x, world.ground_y(d.x, d.y), d.y)
			_door_ring.visible = true
			var hp: Vector2 = house.p
			_house_arrow.position = Vector3(hp.x, float(house.top) + 2.0, hp.y)
			_house_arrow.visible = true
			event.emit("picked", Vector3(cp.x, 1.0, cp.y), kind)
	else:
		if cp.distance_to(house.door) < RING_R + 1.8:
			done += 1
			var at := Vector3(house.door.x, 1.0, house.door.y)
			state = "to_shop"
			_door_ring.visible = false
			_house_arrow.visible = false
			_shop_ring.visible = true
			event.emit("delivered", at, kind)
			kind = ""
