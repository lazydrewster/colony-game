extends RefCounted
## Small resource icons drawn in code: food, wood, firewood, furs, work hours.

static var _cache := {}


static func get_icon(kind: String, size := 32) -> ImageTexture:
	var key := "%s_%d" % [kind, size]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var s := float(size)
	match kind:
		"food":
			_disc(img, Vector2(s * 0.5, s * 0.58), s * 0.34, Color(0.78, 0.18, 0.15))
			_disc(img, Vector2(s * 0.4, s * 0.48), s * 0.1, Color(0.95, 0.5, 0.45))
			_line(img, Vector2(s * 0.5, s * 0.26), Vector2(s * 0.55, s * 0.12), s * 0.05, Color(0.35, 0.22, 0.1))
			_disc(img, Vector2(s * 0.66, s * 0.18), s * 0.09, Color(0.3, 0.6, 0.2))
		"wood":
			_line(img, Vector2(s * 0.12, s * 0.62), Vector2(s * 0.8, s * 0.38), s * 0.2, Color(0.55, 0.37, 0.2))
			_disc(img, Vector2(s * 0.8, s * 0.38), s * 0.2, Color(0.85, 0.68, 0.42))
			_ring(img, Vector2(s * 0.8, s * 0.38), s * 0.11, s * 0.03, Color(0.6, 0.42, 0.24))
		"firewood":
			_tri(img, Vector2(s * 0.5, s * 0.08), Vector2(s * 0.18, s * 0.7), Vector2(s * 0.82, s * 0.7), Color(0.95, 0.5, 0.1))
			_tri(img, Vector2(s * 0.5, s * 0.3), Vector2(s * 0.32, s * 0.7), Vector2(s * 0.68, s * 0.7), Color(1.0, 0.85, 0.3))
			_line(img, Vector2(s * 0.15, s * 0.82), Vector2(s * 0.85, s * 0.72), s * 0.1, Color(0.45, 0.3, 0.17))
			_line(img, Vector2(s * 0.15, s * 0.72), Vector2(s * 0.85, s * 0.82), s * 0.1, Color(0.52, 0.35, 0.2))
		"furs":
			_disc(img, Vector2(s * 0.5, s * 0.52), s * 0.3, Color(0.7, 0.55, 0.36))
			for p in [Vector2(0.2, 0.25), Vector2(0.8, 0.25), Vector2(0.22, 0.82), Vector2(0.78, 0.82)]:
				_disc(img, p * s, s * 0.11, Color(0.62, 0.47, 0.3))
			_disc(img, Vector2(s * 0.5, s * 0.52), s * 0.14, Color(0.8, 0.66, 0.46))
		"hours":
			_disc(img, Vector2(s * 0.5, s * 0.5), s * 0.4, Color(0.3, 0.22, 0.14))
			_disc(img, Vector2(s * 0.5, s * 0.5), s * 0.33, Color(0.95, 0.9, 0.78))
			_line(img, Vector2(s * 0.5, s * 0.5), Vector2(s * 0.5, s * 0.25), s * 0.06, Color(0.3, 0.22, 0.14))
			_line(img, Vector2(s * 0.5, s * 0.5), Vector2(s * 0.68, s * 0.58), s * 0.06, Color(0.3, 0.22, 0.14))
		"soil":
			_disc(img, Vector2(s * 0.5, s * 0.7), s * 0.3, Color(0.45, 0.32, 0.2))
			_line(img, Vector2(s * 0.5, s * 0.6), Vector2(s * 0.5, s * 0.2), s * 0.06, Color(0.3, 0.6, 0.2))
			_disc(img, Vector2(s * 0.38, s * 0.3), s * 0.1, Color(0.35, 0.68, 0.25))
			_disc(img, Vector2(s * 0.62, s * 0.24), s * 0.1, Color(0.35, 0.68, 0.25))
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


static func _blend(img: Image, x: int, y: int, c: Color, a: float) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height() or a <= 0.0:
		return
	var old := img.get_pixel(x, y)
	var na := a + old.a * (1.0 - a)
	var rgb := (Color(c.r, c.g, c.b) * a + Color(old.r, old.g, old.b) * old.a * (1.0 - a)) / maxf(na, 0.001)
	img.set_pixel(x, y, Color(rgb.r, rgb.g, rgb.b, na))


static func _disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	for y in range(int(c.y - r - 2), int(c.y + r + 2)):
		for x in range(int(c.x - r - 2), int(c.x + r + 2)):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			_blend(img, x, y, col, clampf(r - d + 0.5, 0.0, 1.0))


static func _ring(img: Image, c: Vector2, r: float, w: float, col: Color) -> void:
	for y in range(int(c.y - r - 2), int(c.y + r + 2)):
		for x in range(int(c.x - r - 2), int(c.x + r + 2)):
			var d := absf(Vector2(x + 0.5, y + 0.5).distance_to(c) - r)
			_blend(img, x, y, col, clampf(w - d + 0.5, 0.0, 1.0))


static func _line(img: Image, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(w, w)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(w, w)
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var t := clampf((p - a).dot(b - a) / maxf((b - a).length_squared(), 0.001), 0.0, 1.0)
			var d := p.distance_to(a + (b - a) * t)
			_blend(img, x, y, col, clampf(w * 0.5 - d + 0.5, 0.0, 1.0))


static func _tri(img: Image, a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)))
	var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)))
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			if Geometry2D.point_is_inside_triangle(p, a, b, c):
				_blend(img, x, y, col, 1.0)
