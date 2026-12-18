class_name Collider
extends RefCounted
## Something the car bounces off: a circle (r > 0) or an axis-aligned box.

var x0: float
var z0: float
var x1: float
var z1: float
var r: float
var kind := ""      # optional tag, e.g. "animal" or "tree", for fun reactions
var node: Node3D = null

static func circle(x: float, z: float, radius: float, tag := "") -> Collider:
	var c := Collider.new()
	c.x0 = x - radius; c.z0 = z - radius; c.x1 = x + radius; c.z1 = z + radius; c.r = radius
	c.kind = tag
	return c

static func box(ax0: float, az0: float, ax1: float, az1: float, tag := "") -> Collider:
	var c := Collider.new()
	c.x0 = minf(ax0, ax1); c.z0 = minf(az0, az1); c.x1 = maxf(ax0, ax1); c.z1 = maxf(az0, az1); c.r = 0.0
	c.kind = tag
	return c

func cx() -> float:
	return (x0 + x1) * 0.5

func cz() -> float:
	return (z0 + z1) * 0.5

## Push-out vector separating a circle (x, z, rad) from this collider, or ZERO.
func penetration(x: float, z: float, rad: float) -> Vector2:
	if r > 0.0:
		var dx := x - cx()
		var dz := z - cz()
		var d := sqrt(dx * dx + dz * dz)
		var mn := rad + r
		if d >= mn:
			return Vector2.ZERO
		if d < 1e-4:
			return Vector2(mn, 0.0)
		return Vector2(dx / d * (mn - d), dz / d * (mn - d))
	var px := clampf(x, x0, x1)
	var pz := clampf(z, z0, z1)
	var dx2 := x - px
	var dz2 := z - pz
	var d2 := dx2 * dx2 + dz2 * dz2
	if d2 >= rad * rad:
		return Vector2.ZERO
	if d2 > 1e-8:
		var dd := sqrt(d2)
		return Vector2(dx2 / dd * (rad - dd), dz2 / dd * (rad - dd))
	var l := x - x0 + rad
	var rr := x1 - x + rad
	var t := z - z0 + rad
	var b := z1 - z + rad
	var m := minf(minf(l, rr), minf(t, b))
	if m == l:
		return Vector2(-l, 0.0)
	if m == rr:
		return Vector2(rr, 0.0)
	if m == t:
		return Vector2(0.0, -t)
	return Vector2(0.0, b)
