class_name FlatArt
## Little textures drawn in code: the flat floating star and the round answer bubble.

static var _star: ImageTexture
static var _bubble: ImageTexture
static var _flame: ImageTexture
static var _glow: ImageTexture
static var _ghost: ImageTexture
static var _bat: ImageTexture

## Racing flames for the side of a car (pointing towards +x = the back).
static func flame() -> ImageTexture:
	if _flame != null:
		return _flame
	var w := 256
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := float(x) / w          # 0 front .. 1 back
			var v := (float(y) / h) * 2.0 - 1.0
			# three tongues of flame that thin out towards the back
			var tongue := 0.0
			for k in 3:
				var c := -0.55 + k * 0.55
				var width := (1.0 - u) * 0.42 + 0.04
				var wave := 0.12 * sin(u * 9.0 + k * 2.0) * u
				tongue = maxf(tongue, 1.0 - absf(v - c - wave) / width)
			var len_k := u < 0.92 - absf(v) * 0.25
			if tongue <= 0.0 or not len_k:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var col := Color(1.0, 0.95, 0.4).lerp(Color(1.0, 0.45, 0.1), clampf(u * 1.3, 0, 1)).lerp(Color(0.9, 0.15, 0.1), clampf(1.0 - tongue * 2.5, 0, 1))
			col.a = clampf(tongue * 6.0, 0.0, 1.0)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	_flame = ImageTexture.create_from_image(img)
	return _flame

## A soft round glow (white, fades to clear at the edge).
static func glow() -> ImageTexture:
	if _glow != null:
		return _glow
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(n, n) * 0.5) / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	img.generate_mipmaps()
	_glow = ImageTexture.create_from_image(img)
	return _glow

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

## A friendly little ghost: white sheet, big dark eyes, a smile and pink cheeks, with a
## soft lilac glow. Floats in the Ghost Town where the stars would be.
static func ghost() -> ImageTexture:
	if _ghost != null:
		return _ghost
	var n := 192
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var cx := n * 0.5
	var rad := n * 0.27
	var cy := n * 0.42
	var arms := [Vector2(cx - rad * 1.02, n * 0.58), Vector2(cx + rad * 1.02, n * 0.58)]
	for y in n:
		for x in n:
			var px := x + 0.5
			var py := y + 0.5
			var col := Color(0, 0, 0, 0)
			var bottom := n * 0.76 + n * 0.045 * cos((px - cx) / rad * 3.0 * PI)
			var inside := false
			var edge := 99.0   # how far inside the outline (px)
			if py <= cy:
				var d := Vector2(px, py).distance_to(Vector2(cx, cy))
				inside = d <= rad
				edge = rad - d
			elif absf(px - cx) <= rad and py <= bottom:
				inside = true
				edge = minf(rad - absf(px - cx), bottom - py)
			for a in arms:
				var ad := Vector2(px, py).distance_to(a)
				if ad <= n * 0.05:
					inside = true
					edge = maxf(edge if edge < 99.0 else 0.0, n * 0.05 - ad)
			if inside:
				var k := clampf((py - cy) / (bottom - cy), 0.0, 1.0)
				col = Color(1.0, 1.0, 1.0).lerp(Color(0.82, 0.8, 0.98), k * 0.8)
				if edge < 3.0:
					col = col.lerp(Color(0.62, 0.55, 0.9), 1.0 - edge / 3.0)
				# eyes
				for sx in [-1.0, 1.0]:
					var e := Vector2((px - (cx + sx * rad * 0.42)) / (n * 0.034), (py - n * 0.4) / (n * 0.056))
					if e.length() < 1.0:
						col = Color(0.14, 0.08, 0.26)
						if Vector2(e.x + 0.3, e.y + 0.35).length() < 0.32:
							col = Color(1, 1, 1)
				# smile
				var md := Vector2(px, py).distance_to(Vector2(cx, n * 0.45))
				if absf(md - n * 0.07) < 1.8 and py > n * 0.47:
					col = Color(0.3, 0.16, 0.42)
				# cheeks
				for sx in [-1.0, 1.0]:
					if Vector2(px, py).distance_to(Vector2(cx + sx * rad * 0.72, n * 0.49)) < n * 0.036:
						col = col.lerp(Color(1.0, 0.6, 0.75), 0.7)
			else:
				var g := clampf(1.0 - Vector2(px, py).distance_to(Vector2(cx, n * 0.5)) / (n * 0.5), 0.0, 1.0)
				col = Color(0.7, 0.6, 1.0, g * g * 0.5)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	_ghost = ImageTexture.create_from_image(img)
	return _ghost

## A little bat with its wings out (dark purple, orange eyes), for the sky.
static func bat() -> ImageTexture:
	if _bat != null:
		return _bat
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var right := [Vector2(0.0, -0.10), Vector2(0.045, -0.18), Vector2(0.075, -0.08), Vector2(0.2, -0.13), Vector2(0.44, -0.22),
		Vector2(0.4, -0.05), Vector2(0.33, 0.04), Vector2(0.27, 0.0), Vector2(0.2, 0.1), Vector2(0.12, 0.04), Vector2(0.06, 0.13)]
	var pts := PackedVector2Array()
	var c := Vector2(n, n) * 0.5
	for p in right:
		pts.append(c + p * n)
	pts.append(c + Vector2(0.0, 0.17) * n)
	for i in range(right.size() - 1, -1, -1):
		pts.append(c + Vector2(-right[i].x, right[i].y) * n)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := _poly_dist(p, pts)
			var col := Color(0, 0, 0, 0)
			if d < 0.0:
				col = Color(0.1, 0.05, 0.16)
				for sx in [-1.0, 1.0]:
					if p.distance_to(c + Vector2(sx * 0.03, -0.06) * n) < 2.2:
						col = Color(1.0, 0.65, 0.15)
			elif d < 1.0:
				col = Color(0.1, 0.05, 0.16, 1.0 - d)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	_bat = ImageTexture.create_from_image(img)
	return _bat

## A soft white disc with a darker ring (the racing-number disc in the garage).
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
