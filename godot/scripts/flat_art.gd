class_name FlatArt
## Little textures drawn in code: the flat floating star and the round answer bubble.

static var _star: ImageTexture
static var _bubble: ImageTexture

## A chunky five-pointed star with a soft golden glow and a white rim.
static func star() -> ImageTexture:
	if _star != null:
		return _star
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) * 0.5
	var outer := n * 0.40
	var inner := outer * 0.5
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + i * PI / 5.0
		var r := outer if i % 2 == 0 else inner
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := _poly_dist(p, pts)   # <0 inside
			var col := Color(0, 0, 0, 0)
			if d < -3.5:
				# gold with a light top-left and darker bottom-right for a friendly look
				var k := clampf((p.y - c.y) / outer * 0.5 + 0.5, 0.0, 1.0)
				col = Color(1.0, 0.86, 0.22).lerp(Color(1.0, 0.66, 0.08), k)
			elif d < 0.0:
				col = Color(1.0, 0.97, 0.85)
			elif d < 1.0:
				col = Color(1.0, 0.97, 0.85, 1.0 - d)
			# glow behind
			var g := clampf(1.0 - (p.distance_to(c) / (n * 0.5)), 0.0, 1.0)
			var glow := Color(1.0, 0.85, 0.3, g * g * 0.55)
			if col.a < 1.0:
				col = glow.blend(col) if col.a > 0.0 else glow
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	_star = ImageTexture.create_from_image(img)
	return _star

## A soft white disc with a darker ring: the background of a maths answer.
static func bubble() -> ImageTexture:
	if _bubble != null:
		return _bubble
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) * 0.5
	var r := n * 0.46
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var col := Color(0, 0, 0, 0)
			if d < r - 6.0:
				col = Color(1, 1, 1)
			elif d < r:
				col = Color(0.8, 0.8, 0.8)
			elif d < r + 1.0:
				col = Color(0.8, 0.8, 0.8, r + 1.0 - d)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	_bubble = ImageTexture.create_from_image(img)
	return _bubble

static func _poly_dist(p: Vector2, pts: PackedVector2Array) -> float:
	var best := INF
	var inside := Geometry2D.is_point_in_polygon(p, pts)
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		best = minf(best, p.distance_to(q))
	return -best if inside else best
