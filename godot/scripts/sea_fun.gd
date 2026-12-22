class_name SeaFun
extends Node3D
## Open Sea fun: trails of floating gates to ride through one after another.
## The next gate in each trail bobs and pulses; ride through it and it spins
## away with a ding. Finish a whole trail for a big splash of confetti and
## bonus stars. Trails come back after a while so there is always one to do.

signal event(kind: String, pos: Vector3, data)

const HALF_GAP := 5.2      # how far from the middle of a gate still counts
const COME_BACK := 40.0    # seconds before a finished trail returns
const GATE_SCALE := 2.6

var world: World
var trails: Array = []     # {gates: [{p, dir, node, done, spin}], next, back}
var _t := 0.0

func setup(w: World) -> void:
	world = w
	for gl in w.gate_trails:
		var tr := {"gates": [], "next": 0, "back": 0.0}
		for i in gl.size():
			var g: Dictionary = gl[i]
			var last: bool = i == gl.size() - 1
			var holder := Node3D.new()
			holder.position = Vector3(g.p.x, 0, g.p.y)
			holder.rotation.y = atan2(g.dir.x, g.dir.y)
			add_child(holder)
			var m: Node3D = w.scene("watercraft/gate-finish" if last else "watercraft/gate").instantiate()
			m.scale = Vector3.ONE * GATE_SCALE
			holder.add_child(m)
			var num := Label3D.new()
			num.text = str(i + 1)
			num.font_size = 160
			num.outline_size = 32
			num.pixel_size = 0.012
			num.modulate = Color(1.0, 0.95, 0.6)
			num.outline_modulate = Color(0.1, 0.2, 0.4)
			num.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			num.position = Vector3(0, 6.4, 0)
			holder.add_child(num)
			tr.gates.append({"p": g.p, "dir": g.dir, "node": holder, "model": m, "label": num, "done": false, "spin": 0.0})
		trails.append(tr)

## The next gate to aim for nearest to p (or null).
func next_gate_near(p: Vector2):
	var best = null
	var bd := INF
	for tr in trails:
		if tr.next >= tr.gates.size():
			continue
		var g: Dictionary = tr.gates[tr.next]
		var d: float = p.distance_to(g.p)
		# a trail already started wins over a new one
		if tr.next > 0:
			d *= 0.3
		if d < bd:
			bd = d
			best = g.p
	return best

func update(dt: float, car: CarPhysics) -> void:
	_t += dt
	var cp := Vector2(car.x, car.z)
	for tr in trails:
		var gates: Array = tr.gates
		if tr.next >= gates.size():
			if _t > tr.back:
				_reset(tr)
			continue
		for i in gates.size():
			var g: Dictionary = gates[i]
			var node: Node3D = g.node
			if g.done:
				# spin up and sink away
				g.spin += dt
				node.rotation.y += dt * 9.0
				node.scale = Vector3.ONE * maxf(0.01, 1.0 - g.spin * 1.6)
				node.visible = g.spin < 0.65
				continue
			var is_next: bool = i == tr.next
			var bob := sin(_t * 2.0 + i) * 0.15
			node.position.y = bob
			var k := 1.0 + (0.06 * sin(_t * 6.0) if is_next else 0.0)
			(g.model as Node3D).scale = Vector3.ONE * GATE_SCALE * k
			(g.label as Label3D).visible = is_next
		var ng: Dictionary = gates[tr.next]
		var d: Vector2 = cp - (ng.p as Vector2)
		var along: float = d.dot(ng.dir)
		var across: float = absf(d.dot(Vector2(ng.dir.y, -ng.dir.x)))
		if absf(along) < 2.5 and across < HALF_GAP:
			ng.done = true
			tr.next += 1
			var at := Vector3(ng.p.x, 2.0, ng.p.y)
			if tr.next >= gates.size():
				tr.back = _t + COME_BACK
				event.emit("trail", at, 3)
			else:
				event.emit("gate", at, tr.next)

func _reset(tr: Dictionary) -> void:
	tr.next = 0
	for g in tr.gates:
		g.done = false
		g.spin = 0.0
		var node: Node3D = g.node
		node.visible = true
		node.scale = Vector3.ONE
		node.rotation.y = atan2(g.dir.x, g.dir.y)

## Gates still to ride through, for the map.
func gate_spots() -> Array:
	var out := []
	for tr in trails:
		if tr.next < tr.gates.size():
			out.append(tr.gates[tr.next].p)
	return out
