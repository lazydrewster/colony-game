extends RefCounted
## Icons drawn in code: resources, buildings, tools and crops. Each is drawn at twice the size
## with an ink outline, then scaled down, so small icons stay crisp and readable.

static var _cache := {}

const INK := Color(0.16, 0.11, 0.07)
const BARK := Color(0.45, 0.29, 0.15)
const BARK_D := Color(0.33, 0.2, 0.1)
const WOOD := Color(0.88, 0.7, 0.44)
const WOOD_D := Color(0.7, 0.5, 0.28)
const CANVAS := Color(0.9, 0.84, 0.68)
const ROOF := Color(0.5, 0.26, 0.16)
const STONE := Color(0.62, 0.6, 0.56)
const GREEN := Color(0.33, 0.62, 0.2)
const FLAME := Color(1.0, 0.55, 0.12)
const FLAME_L := Color(1.0, 0.88, 0.35)
const MEAT := Color(0.66, 0.2, 0.16)


static func get_icon(kind: String, size := 32) -> ImageTexture:
	var key := "%s_%d" % [kind, size]
	if _cache.has(key):
		return _cache[key]
	var big := size * 2
	var img := Image.create(big, big, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_draw(img, kind, float(big))
	img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


static func _draw(img: Image, kind: String, s: float) -> void:
	var o := s * 0.035    # outline width
	match kind:
		"food":
			_disc(img, Vector2(0.5, 0.58) * s, s * 0.34 + o, INK)
			_disc(img, Vector2(0.5, 0.58) * s, s * 0.34, Color(0.78, 0.18, 0.15))
			_disc(img, Vector2(0.4, 0.48) * s, s * 0.09, Color(0.95, 0.55, 0.5))
			_line(img, Vector2(0.5, 0.26) * s, Vector2(0.55, 0.1) * s, s * 0.06, BARK_D)
			_leaf(img, Vector2(0.56, 0.16) * s, Vector2(0.8, 0.12) * s, s * 0.09, GREEN, o)
		"wood":
			# logs: a pyramid of long trunks seen from the end, bark running back behind them
			var ends := [Vector2(0.45, 0.5), Vector2(0.27, 0.76), Vector2(0.6, 0.76)]
			var back := Vector2(0.26, -0.24)
			for e in ends:
				_line(img, e * s, (e + back) * s, s * 0.3 + o * 2.0, INK)
			for e in ends:
				_line(img, e * s, (e + back) * s, s * 0.3, BARK)
				_line(img, (e + Vector2(0.06, -0.12)) * s, (e + back + Vector2(0.06, -0.12)) * s, s * 0.02, BARK_D)
			for e in ends:
				_disc(img, e * s, s * 0.15 + o, INK)
				_disc(img, e * s, s * 0.15, WOOD)
				_ring(img, e * s, s * 0.09, s * 0.016, WOOD_D)
				_disc(img, e * s, s * 0.02, WOOD_D)
		"firewood":
			# firewood: short split pieces leaning together under a big flame
			_flame(img, Vector2(0.5, 0.36) * s, s * 0.26, o)
			_line(img, Vector2(0.14, 0.9) * s, Vector2(0.62, 0.62) * s, s * 0.13 + o * 2.0, INK)
			_line(img, Vector2(0.14, 0.9) * s, Vector2(0.62, 0.62) * s, s * 0.13, WOOD)
			_line(img, Vector2(0.86, 0.9) * s, Vector2(0.38, 0.62) * s, s * 0.13 + o * 2.0, INK)
			_line(img, Vector2(0.86, 0.9) * s, Vector2(0.38, 0.62) * s, s * 0.13, WOOD)
			_line(img, Vector2(0.84, 0.88) * s, Vector2(0.4, 0.64) * s, s * 0.04, BARK)
			_wedge(img, Vector2(0.5, 0.86) * s, s * 0.15, o)
		"furs":
			var hide := Color(0.7, 0.53, 0.33)
			_poly(img, _scale([Vector2(0.5, 0.12), Vector2(0.72, 0.2), Vector2(0.9, 0.16), Vector2(0.82, 0.45), Vector2(0.88, 0.82), Vector2(0.64, 0.74), Vector2(0.5, 0.92), Vector2(0.36, 0.74), Vector2(0.12, 0.82), Vector2(0.18, 0.45), Vector2(0.1, 0.16), Vector2(0.28, 0.2)], s), hide, o)
			_disc(img, Vector2(0.5, 0.5) * s, s * 0.14, hide.lightened(0.2))
		"hours":
			_disc(img, Vector2(0.5, 0.5) * s, s * 0.42, INK)
			_disc(img, Vector2(0.5, 0.5) * s, s * 0.36, Color(0.97, 0.92, 0.8))
			for k in 12:
				var a := TAU * k / 12.0
				_line(img, Vector2(0.5, 0.5) * s + Vector2(cos(a), sin(a)) * s * 0.3, Vector2(0.5, 0.5) * s + Vector2(cos(a), sin(a)) * s * 0.34, s * 0.025, INK)
			_line(img, Vector2(0.5, 0.5) * s, Vector2(0.5, 0.24) * s, s * 0.06, INK)
			_line(img, Vector2(0.5, 0.5) * s, Vector2(0.68, 0.6) * s, s * 0.06, INK)
		"soil":
			_poly(img, _scale([Vector2(0.08, 0.92), Vector2(0.92, 0.92), Vector2(0.8, 0.62), Vector2(0.2, 0.62)], s), Color(0.45, 0.3, 0.17), o)
			for k in 3:
				_line(img, Vector2(0.2 + k * 0.05, 0.72 + k * 0.07) * s, Vector2(0.8 - k * 0.05, 0.72 + k * 0.07) * s, s * 0.02, Color(0.32, 0.2, 0.1))
			_line(img, Vector2(0.5, 0.64) * s, Vector2(0.5, 0.28) * s, s * 0.05, Color(0.25, 0.5, 0.15))
			_leaf(img, Vector2(0.5, 0.36) * s, Vector2(0.24, 0.2) * s, s * 0.1, GREEN, o)
			_leaf(img, Vector2(0.5, 0.3) * s, Vector2(0.78, 0.14) * s, s * 0.1, GREEN, o)
		"axe":
			_line(img, Vector2(0.25, 0.9) * s, Vector2(0.62, 0.18) * s, s * 0.1 + o * 2.0, INK)
			_line(img, Vector2(0.25, 0.9) * s, Vector2(0.62, 0.18) * s, s * 0.1, WOOD_D)
			_poly(img, _scale([Vector2(0.5, 0.14), Vector2(0.86, 0.12), Vector2(0.92, 0.42), Vector2(0.66, 0.34), Vector2(0.52, 0.3)], s), Color(0.7, 0.72, 0.76), o)
			_line(img, Vector2(0.86, 0.13) * s, Vector2(0.92, 0.41) * s, s * 0.03, Color(0.95, 0.96, 1.0))
		"hammer":
			_line(img, Vector2(0.3, 0.9) * s, Vector2(0.58, 0.3) * s, s * 0.1 + o * 2.0, INK)
			_line(img, Vector2(0.3, 0.9) * s, Vector2(0.58, 0.3) * s, s * 0.1, WOOD_D)
			_poly(img, _scale([Vector2(0.3, 0.14), Vector2(0.86, 0.38), Vector2(0.78, 0.54), Vector2(0.22, 0.3)], s), Color(0.55, 0.56, 0.6), o)
		"tent":
			_line(img, Vector2(0.04, 0.88) * s, Vector2(0.96, 0.88) * s, s * 0.05, Color(0.4, 0.55, 0.25))
			_poly(img, _scale([Vector2(0.5, 0.12), Vector2(0.92, 0.86), Vector2(0.08, 0.86)], s), CANVAS, o)
			_poly(img, _scale([Vector2(0.5, 0.12), Vector2(0.92, 0.86), Vector2(0.62, 0.86)], s), CANVAS.darkened(0.15), 0.0)
			_poly(img, _scale([Vector2(0.5, 0.42), Vector2(0.62, 0.86), Vector2(0.38, 0.86)], s), Color(0.3, 0.22, 0.14), 0.0)
			_line(img, Vector2(0.5, 0.04) * s, Vector2(0.5, 0.14) * s, s * 0.04, BARK_D)
		"cabin":
			_house(img, s, 0.12, 0.88, 0.42, o, true, false)
		"warehouse":
			_house(img, s, 0.04, 0.96, 0.4, o, false, true)
			_box(img, Vector2(0.08, 0.72) * s, Vector2(0.2, 0.86) * s, WOOD, o)
		"woodshed":
			_poly(img, _scale([Vector2(0.06, 0.3), Vector2(0.94, 0.16), Vector2(0.94, 0.28), Vector2(0.06, 0.42)], s), ROOF, o)
			_line(img, Vector2(0.12, 0.4) * s, Vector2(0.12, 0.88) * s, s * 0.06, BARK_D)
			_line(img, Vector2(0.88, 0.28) * s, Vector2(0.88, 0.88) * s, s * 0.06, BARK_D)
			for j in 3:
				for i in 4 - (j % 2):
					var c := Vector2(0.27 + i * 0.16 + (j % 2) * 0.08, 0.8 - j * 0.14) * s
					_disc(img, c, s * 0.08 + o * 0.6, INK)
					_disc(img, c, s * 0.08, WOOD)
					_disc(img, c, s * 0.02, WOOD_D)
		"rack":
			_line(img, Vector2(0.1, 0.92) * s, Vector2(0.24, 0.2) * s, s * 0.06, BARK_D)
			_line(img, Vector2(0.38, 0.92) * s, Vector2(0.24, 0.2) * s, s * 0.06, BARK_D)
			_line(img, Vector2(0.62, 0.92) * s, Vector2(0.76, 0.2) * s, s * 0.06, BARK_D)
			_line(img, Vector2(0.9, 0.92) * s, Vector2(0.76, 0.2) * s, s * 0.06, BARK_D)
			_line(img, Vector2(0.14, 0.24) * s, Vector2(0.86, 0.24) * s, s * 0.06, BARK)
			for i in 4:
				var x := 0.3 + i * 0.13
				_poly(img, _scale([Vector2(x - 0.04, 0.26), Vector2(x + 0.04, 0.26), Vector2(x + 0.03, 0.6 + (i % 2) * 0.08), Vector2(x - 0.03, 0.6 + (i % 2) * 0.08)], s), MEAT, o * 0.7)
		"well":
			_line(img, Vector2(0.2, 0.3) * s, Vector2(0.2, 0.66) * s, s * 0.06, BARK_D)
			_line(img, Vector2(0.8, 0.3) * s, Vector2(0.8, 0.66) * s, s * 0.06, BARK_D)
			_poly(img, _scale([Vector2(0.5, 0.06), Vector2(0.96, 0.34), Vector2(0.04, 0.34)], s), ROOF, o)
			_line(img, Vector2(0.5, 0.34) * s, Vector2(0.5, 0.5) * s, s * 0.02, INK)
			_box(img, Vector2(0.43, 0.48) * s, Vector2(0.57, 0.6) * s, WOOD_D, o * 0.7)
			_box(img, Vector2(0.14, 0.64) * s, Vector2(0.86, 0.92) * s, STONE, o)
			for j in 2:
				for i in 4:
					var x0 := 0.14 + i * 0.18 + (j % 2) * 0.09
					_line(img, Vector2(x0, 0.64 + j * 0.14) * s, Vector2(x0, 0.78 + j * 0.14) * s, s * 0.015, STONE.darkened(0.35))
			_line(img, Vector2(0.14, 0.78) * s, Vector2(0.86, 0.78) * s, s * 0.015, STONE.darkened(0.35))
		"field":
			_poly(img, _scale([Vector2(0.04, 0.9), Vector2(0.96, 0.9), Vector2(0.8, 0.4), Vector2(0.2, 0.4)], s), Color(0.5, 0.34, 0.19), o)
			for r in 4:
				var y := 0.48 + r * 0.12
				var inset := 0.2 - r * 0.045
				_line(img, Vector2(inset + 0.02, y) * s, Vector2(1.0 - inset - 0.02, y) * s, s * 0.02, Color(0.36, 0.23, 0.12))
				for i in 5:
					var x := inset + 0.06 + i * (1.0 - inset * 2.0 - 0.12) / 4.0
					_leaf(img, Vector2(x, y) * s, Vector2(x - 0.03, y - 0.09) * s, s * 0.04, GREEN, 0.0)
					_leaf(img, Vector2(x, y) * s, Vector2(x + 0.03, y - 0.09) * s, s * 0.04, GREEN.lightened(0.15), 0.0)
			_wheat(img, Vector2(0.78, 0.36) * s, s * 0.3, o)
		"fire":
			for k in 7:
				var a := PI * 0.05 + PI * 0.9 * k / 6.0
				_disc(img, Vector2(0.5 + cos(a) * 0.36, 0.78 + sin(a) * 0.1) * s, s * 0.08 + o * 0.6, INK)
				_disc(img, Vector2(0.5 + cos(a) * 0.36, 0.78 + sin(a) * 0.1) * s, s * 0.08, STONE)
			_line(img, Vector2(0.28, 0.8) * s, Vector2(0.72, 0.68) * s, s * 0.08, BARK)
			_line(img, Vector2(0.28, 0.68) * s, Vector2(0.72, 0.8) * s, s * 0.08, BARK_D)
			_flame(img, Vector2(0.5, 0.42) * s, s * 0.3, o)
		"tools":
			# a saw and a hammer crossed
			_poly(img, _scale([Vector2(0.12, 0.78), Vector2(0.7, 0.2), Vector2(0.8, 0.3), Vector2(0.24, 0.88)], s), Color(0.74, 0.76, 0.8), o)
			for k in 6:
				var t := 0.15 + k * 0.1
				_line(img, Vector2(0.12 + t * 0.58 + 0.02, 0.78 - t * 0.58 + 0.02) * s, Vector2(0.12 + t * 0.58 + 0.05, 0.78 - t * 0.58 + 0.06) * s, s * 0.02, INK)
			_box(img, Vector2(0.68, 0.12) * s, Vector2(0.9, 0.32) * s, BARK, o)
			_line(img, Vector2(0.86, 0.86) * s, Vector2(0.3, 0.3) * s, s * 0.07 + o * 2.0, INK)
			_line(img, Vector2(0.86, 0.86) * s, Vector2(0.3, 0.3) * s, s * 0.07, WOOD_D)
			_poly(img, _scale([Vector2(0.14, 0.3), Vector2(0.3, 0.14), Vector2(0.46, 0.3), Vector2(0.3, 0.46)], s), Color(0.45, 0.46, 0.5), o)
		"study":
			_house(img, s, 0.12, 0.88, 0.42, o, true, false)
			# an open book on the step
			_poly(img, _scale([Vector2(0.06, 0.82), Vector2(0.24, 0.86), Vector2(0.24, 0.98), Vector2(0.06, 0.94)], s), Color(0.96, 0.92, 0.8), o * 0.6)
			_poly(img, _scale([Vector2(0.42, 0.82), Vector2(0.24, 0.86), Vector2(0.24, 0.98), Vector2(0.42, 0.94)], s), Color(0.9, 0.85, 0.72), o * 0.6)
		"dock":
			_box(img, Vector2(0.0, 0.66) * s, Vector2(1.0, 1.0) * s, Color(0.45, 0.62, 0.72), 0.0)
			for k in 4:
				_line(img, Vector2(0.18 + k * 0.22, 0.56) * s, Vector2(0.18 + k * 0.22, 0.92) * s, s * 0.06, BARK_D)
			_box(img, Vector2(0.06, 0.48) * s, Vector2(0.94, 0.6) * s, WOOD, o)
			for k in 6:
				_line(img, Vector2(0.12 + k * 0.15, 0.48) * s, Vector2(0.12 + k * 0.15, 0.6) * s, s * 0.015, WOOD_D)
			# a fish hanging from a rod
			_line(img, Vector2(0.3, 0.48) * s, Vector2(0.78, 0.08) * s, s * 0.03, BARK)
			_line(img, Vector2(0.78, 0.08) * s, Vector2(0.78, 0.26) * s, s * 0.012, INK)
			_fish(img, Vector2(0.78, 0.33) * s, s * 0.11, o)
		"fish":
			_fish(img, Vector2(0.5, 0.5) * s, s * 0.3, o)
		"hall":
			_house(img, s, 0.04, 0.96, 0.4, o, true, true)
		"church":
			_box(img, Vector2(0.16, 0.48) * s, Vector2(0.84, 0.92) * s, Color(0.88, 0.84, 0.74), o)
			_poly(img, _scale([Vector2(0.5, 0.24), Vector2(0.9, 0.5), Vector2(0.1, 0.5)], s), ROOF, o)
			_box(img, Vector2(0.4, 0.16) * s, Vector2(0.6, 0.34) * s, Color(0.88, 0.84, 0.74), o)
			_poly(img, _scale([Vector2(0.5, 0.0), Vector2(0.62, 0.18), Vector2(0.38, 0.18)], s), ROOF, o)
			_box(img, Vector2(0.42, 0.68) * s, Vector2(0.58, 0.92) * s, Color(0.3, 0.2, 0.12), o * 0.7)
			_box(img, Vector2(0.46, 0.52) * s, Vector2(0.54, 0.62) * s, Color(0.3, 0.4, 0.5), o * 0.5)
		"cemetery":
			for k in 7:
				_line(img, Vector2(0.06 + k * 0.148, 0.62) * s, Vector2(0.06 + k * 0.148, 0.94) * s, s * 0.05, Color(0.85, 0.8, 0.68))
			_line(img, Vector2(0.04, 0.72) * s, Vector2(0.96, 0.72) * s, s * 0.035, WOOD_D)
			for c in [Vector2(0.3, 0.3), Vector2(0.7, 0.36)]:
				_line(img, (c + Vector2(0, -0.2)) * s, (c + Vector2(0, 0.3)) * s, s * 0.07 + o * 2.0, INK)
				_line(img, (c + Vector2(-0.12, -0.06)) * s, (c + Vector2(0.12, -0.06)) * s, s * 0.07 + o * 2.0, INK)
				_line(img, (c + Vector2(0, -0.2)) * s, (c + Vector2(0, 0.3)) * s, s * 0.07, WOOD)
				_line(img, (c + Vector2(-0.12, -0.06)) * s, (c + Vector2(0.12, -0.06)) * s, s * 0.07, WOOD)
		"post":
			_house(img, s, 0.08, 0.76, 0.46, o, false, false)
			_line(img, Vector2(0.88, 0.94) * s, Vector2(0.88, 0.06) * s, s * 0.04, BARK_D)
			_box(img, Vector2(0.6, 0.06) * s, Vector2(0.86, 0.22) * s, Color(0.15, 0.3, 0.55), o * 0.6)
			_box(img, Vector2(0.6, 0.12) * s, Vector2(0.86, 0.16) * s, Color(0.85, 0.8, 0.7), 0.0)
		"kitchen":
			_house(img, s, 0.12, 0.88, 0.44, o, true, false)
			_disc(img, Vector2(0.24, 0.86) * s, s * 0.11 + o, INK)
			_disc(img, Vector2(0.24, 0.86) * s, s * 0.11, Color(0.3, 0.3, 0.32))
			_box(img, Vector2(0.12, 0.8) * s, Vector2(0.36, 0.84) * s, Color(0.3, 0.3, 0.32), 0.0)
		"coop":
			_box(img, Vector2(0.14, 0.4) * s, Vector2(0.66, 0.72) * s, WOOD_D, o)
			_poly(img, _scale([Vector2(0.4, 0.2), Vector2(0.72, 0.42), Vector2(0.08, 0.42)], s), ROOF, o)
			_line(img, Vector2(0.2, 0.72) * s, Vector2(0.2, 0.9) * s, s * 0.04, BARK_D)
			_line(img, Vector2(0.6, 0.72) * s, Vector2(0.6, 0.9) * s, s * 0.04, BARK_D)
			# a hen and an egg
			_disc(img, Vector2(0.78, 0.74) * s, s * 0.13 + o, INK)
			_disc(img, Vector2(0.78, 0.74) * s, s * 0.13, Color(0.92, 0.88, 0.8))
			_disc(img, Vector2(0.86, 0.6) * s, s * 0.07, Color(0.92, 0.88, 0.8))
			_disc(img, Vector2(0.86, 0.52) * s, s * 0.035, Color(0.85, 0.15, 0.1))
			_disc(img, Vector2(0.48, 0.86) * s, s * 0.06, Color(0.98, 0.95, 0.85))
		"goatpen":
			for k in 5:
				_line(img, Vector2(0.08 + k * 0.21, 0.5) * s, Vector2(0.08 + k * 0.21, 0.92) * s, s * 0.05, BARK_D)
			_line(img, Vector2(0.04, 0.6) * s, Vector2(0.96, 0.6) * s, s * 0.04, BARK)
			_line(img, Vector2(0.04, 0.8) * s, Vector2(0.96, 0.8) * s, s * 0.04, BARK)
			_box(img, Vector2(0.3, 0.3) * s, Vector2(0.7, 0.52) * s, Color(0.9, 0.88, 0.82), o)
			_box(img, Vector2(0.66, 0.18) * s, Vector2(0.84, 0.36) * s, Color(0.9, 0.88, 0.82), o)
			_line(img, Vector2(0.7, 0.18) * s, Vector2(0.64, 0.06) * s, s * 0.03, INK)
		"snares":
			_ring(img, Vector2(0.5, 0.6) * s, s * 0.26, s * 0.04, Color(0.6, 0.6, 0.62))
			_line(img, Vector2(0.5, 0.34) * s, Vector2(0.5, 0.06) * s, s * 0.05, BARK_D)
			_box(img, Vector2(0.5, 0.06) * s, Vector2(0.72, 0.18) * s, Color(0.75, 0.15, 0.1), o * 0.5)
			_disc(img, Vector2(0.5, 0.66) * s, s * 0.12, Color(0.6, 0.5, 0.4))
			_leaf(img, Vector2(0.46, 0.58) * s, Vector2(0.42, 0.42) * s, s * 0.04, Color(0.6, 0.5, 0.4), o * 0.5)
		"berryfield":
			for k in 3:
				var c := Vector2(0.2 + k * 0.3, 0.62)
				_disc(img, c * s, s * 0.15 + o, INK)
				_disc(img, c * s, s * 0.15, GREEN.darkened(0.2))
				for j in 3:
					_disc(img, (c + Vector2(-0.06 + j * 0.06, -0.02 + (j % 2) * 0.06)) * s, s * 0.03, Color(0.75, 0.12, 0.25))
			_line(img, Vector2(0.04, 0.86) * s, Vector2(0.96, 0.86) * s, s * 0.05, Color(0.45, 0.3, 0.17))
		"orchard":
			for c in [Vector2(0.28, 0.42), Vector2(0.72, 0.42)]:
				_line(img, (c + Vector2(0, 0.1)) * s, (c + Vector2(0, 0.46)) * s, s * 0.06, BARK_D)
				_disc(img, c * s, s * 0.2 + o, INK)
				_disc(img, c * s, s * 0.2, GREEN)
				_disc(img, (c + Vector2(-0.07, 0.04)) * s, s * 0.04, Color(0.85, 0.2, 0.15))
				_disc(img, (c + Vector2(0.06, -0.05)) * s, s * 0.04, Color(0.85, 0.2, 0.15))
		"forester":
			_house(img, s, 0.3, 0.94, 0.48, o, false, false)
			_line(img, Vector2(0.16, 0.92) * s, Vector2(0.16, 0.62) * s, s * 0.04, BARK_D)
			_poly(img, _scale([Vector2(0.16, 0.2), Vector2(0.3, 0.66), Vector2(0.02, 0.66)], s), GREEN.darkened(0.2), o)
		"dismantle":
			_disc(img, Vector2(0.5, 0.5) * s, s * 0.44 + o, INK)
			_disc(img, Vector2(0.5, 0.5) * s, s * 0.44, Color(0.85, 0.25, 0.15))
			_line(img, Vector2(0.28, 0.78) * s, Vector2(0.66, 0.3) * s, s * 0.07, WOOD)
			_poly(img, _scale([Vector2(0.52, 0.2), Vector2(0.84, 0.36), Vector2(0.76, 0.5), Vector2(0.46, 0.32)], s), Color(0.8, 0.8, 0.84), o * 0.6)
		"workshop":
			_box(img, Vector2(0.06, 0.42) * s, Vector2(0.94, 0.54) * s, WOOD, o)
			_line(img, Vector2(0.14, 0.54) * s, Vector2(0.14, 0.92) * s, s * 0.07, BARK_D)
			_line(img, Vector2(0.86, 0.54) * s, Vector2(0.86, 0.92) * s, s * 0.07, BARK_D)
			_line(img, Vector2(0.14, 0.78) * s, Vector2(0.86, 0.78) * s, s * 0.04, BARK)
			# a saw and a hammer on the bench
			_poly(img, _scale([Vector2(0.14, 0.4), Vector2(0.5, 0.4), Vector2(0.5, 0.3), Vector2(0.14, 0.36)], s), Color(0.72, 0.74, 0.78), o * 0.7)
			_box(img, Vector2(0.46, 0.28) * s, Vector2(0.56, 0.4) * s, BARK, o * 0.7)
			_line(img, Vector2(0.64, 0.4) * s, Vector2(0.84, 0.2) * s, s * 0.05, WOOD_D)
			_poly(img, _scale([Vector2(0.74, 0.12), Vector2(0.92, 0.3), Vector2(0.86, 0.34), Vector2(0.68, 0.16)], s), Color(0.5, 0.52, 0.56), o * 0.7)
		"research":
			# an open notebook with a quill
			_poly(img, _scale([Vector2(0.06, 0.3), Vector2(0.5, 0.38), Vector2(0.5, 0.88), Vector2(0.06, 0.8)], s), Color(0.96, 0.92, 0.8), o)
			_poly(img, _scale([Vector2(0.94, 0.3), Vector2(0.5, 0.38), Vector2(0.5, 0.88), Vector2(0.94, 0.8)], s), Color(0.9, 0.85, 0.72), o)
			for k in 4:
				_line(img, Vector2(0.12, 0.42 + k * 0.1) * s, Vector2(0.44, 0.48 + k * 0.1) * s, s * 0.015, Color(0.4, 0.33, 0.25))
			_line(img, Vector2(0.62, 0.72) * s, Vector2(0.9, 0.08) * s, s * 0.03, INK)
			_leaf(img, Vector2(0.7, 0.5) * s, Vector2(0.92, 0.06) * s, s * 0.09, Color(0.95, 0.95, 0.92), o * 0.6)
		"chopping":
			_box(img, Vector2(0.24, 0.6) * s, Vector2(0.76, 0.92) * s, BARK, o)
			_poly(img, _scale([Vector2(0.24, 0.6), Vector2(0.76, 0.6), Vector2(0.7, 0.52), Vector2(0.3, 0.52)], s), WOOD, o * 0.7)
			_line(img, Vector2(0.56, 0.56) * s, Vector2(0.86, 0.08) * s, s * 0.06, WOOD_D)
			_poly(img, _scale([Vector2(0.44, 0.5), Vector2(0.62, 0.62), Vector2(0.7, 0.48), Vector2(0.54, 0.4)], s), Color(0.7, 0.72, 0.76), o * 0.7)
			_wedge(img, Vector2(0.14, 0.86) * s, s * 0.12, o)
		"hunt":
			# a bow and arrow
			_arc(img, Vector2(0.22, 0.5) * s, s * 0.42, -1.1, 1.1, s * 0.06 + o * 2.0, INK)
			_arc(img, Vector2(0.22, 0.5) * s, s * 0.42, -1.1, 1.1, s * 0.06, BARK)
			_line(img, Vector2(0.22 + cos(-1.1) * 0.42, 0.5 + sin(-1.1) * 0.42) * s, Vector2(0.22 + cos(1.1) * 0.42, 0.5 + sin(1.1) * 0.42) * s, s * 0.015, Color(0.9, 0.88, 0.8))
			_line(img, Vector2(0.38, 0.5) * s, Vector2(0.88, 0.5) * s, s * 0.03, WOOD_D)
			_poly(img, _scale([Vector2(0.96, 0.5), Vector2(0.84, 0.43), Vector2(0.84, 0.57)], s), Color(0.6, 0.62, 0.66), o * 0.6)
			_poly(img, _scale([Vector2(0.38, 0.5), Vector2(0.46, 0.42), Vector2(0.5, 0.42), Vector2(0.44, 0.5), Vector2(0.5, 0.58), Vector2(0.46, 0.58)], s), Color(0.8, 0.25, 0.2), 0.0)
		"cook":
			_line(img, Vector2(0.1, 0.18) * s, Vector2(0.9, 0.18) * s, s * 0.04, BARK_D)
			_line(img, Vector2(0.5, 0.18) * s, Vector2(0.5, 0.34) * s, s * 0.02, INK)
			_poly(img, _scale([Vector2(0.18, 0.36), Vector2(0.82, 0.36), Vector2(0.76, 0.74), Vector2(0.24, 0.74)], s), Color(0.25, 0.25, 0.28), o)
			_disc(img, Vector2(0.5, 0.37) * s, s * 0.06, Color(0.8, 0.6, 0.3))
			for k in 3:
				_line(img, Vector2(0.38 + k * 0.12, 0.3) * s, Vector2(0.36 + k * 0.12, 0.2) * s, s * 0.02, Color(0.92, 0.92, 0.95, 0.8))
			_flame(img, Vector2(0.5, 0.86) * s, s * 0.12, o)
		"meal":
			_disc(img, Vector2(0.5, 0.62) * s, s * 0.38 + o, INK)
			_disc(img, Vector2(0.5, 0.62) * s, s * 0.38, Color(0.85, 0.82, 0.75))
			_disc(img, Vector2(0.5, 0.6) * s, s * 0.28, Color(0.72, 0.42, 0.18))
			_disc(img, Vector2(0.42, 0.55) * s, s * 0.06, Color(0.95, 0.85, 0.4))
			_disc(img, Vector2(0.58, 0.64) * s, s * 0.06, Color(0.4, 0.65, 0.25))
			for k in 2:
				_line(img, Vector2(0.4 + k * 0.2, 0.28) * s, Vector2(0.42 + k * 0.2, 0.08) * s, s * 0.025, Color(0.7, 0.7, 0.72))
		"wheat":
			_wheat(img, Vector2(0.5, 0.5) * s, s * 0.82, o)
		"potato":
			for p in [[Vector2(0.38, 0.6), 0.24], [Vector2(0.66, 0.52), 0.2], [Vector2(0.56, 0.78), 0.16]]:
				_disc(img, p[0] * s, s * p[1] + o, INK)
				_disc(img, p[0] * s, s * p[1], Color(0.72, 0.55, 0.32))
				_disc(img, (p[0] + Vector2(0.05, -0.05)) * s, s * 0.025, Color(0.5, 0.36, 0.2))
			_leaf(img, Vector2(0.45, 0.36) * s, Vector2(0.3, 0.1) * s, s * 0.1, GREEN, o)
		"beans":
			_line(img, Vector2(0.5, 0.95) * s, Vector2(0.5, 0.05) * s, s * 0.05, BARK)
			for k in 3:
				var y := 0.25 + k * 0.22
				var sx := -1.0 if k % 2 == 0 else 1.0
				_leaf(img, Vector2(0.5, y) * s, Vector2(0.5 + sx * 0.3, y + 0.14) * s, s * 0.1, GREEN.darkened(0.1), o)
			for k in 2:
				var x := 0.3 + k * 0.4
				_poly(img, _scale([Vector2(x - 0.04, 0.3), Vector2(x + 0.04, 0.3), Vector2(x + 0.02, 0.8), Vector2(x - 0.02, 0.8)], s), Color(0.55, 0.75, 0.3), o * 0.7)
		"cabbage":
			_disc(img, Vector2(0.5, 0.6) * s, s * 0.36 + o, INK)
			_disc(img, Vector2(0.5, 0.6) * s, s * 0.36, Color(0.42, 0.68, 0.32))
			_disc(img, Vector2(0.5, 0.56) * s, s * 0.22, Color(0.66, 0.85, 0.5))
			_arc(img, Vector2(0.5, 0.6) * s, s * 0.28, PI * 1.1, PI * 1.9, s * 0.02, Color(0.3, 0.5, 0.22))
			_line(img, Vector2(0.5, 0.42) * s, Vector2(0.5, 0.72) * s, s * 0.02, Color(0.88, 0.95, 0.75))
		"meat":
			_disc(img, Vector2(0.44, 0.48) * s, s * 0.3 + o, INK)
			_disc(img, Vector2(0.44, 0.48) * s, s * 0.3, MEAT)
			_disc(img, Vector2(0.4, 0.44) * s, s * 0.16, Color(0.85, 0.45, 0.4))
			_line(img, Vector2(0.62, 0.66) * s, Vector2(0.86, 0.9) * s, s * 0.09 + o * 2.0, INK)
			_line(img, Vector2(0.62, 0.66) * s, Vector2(0.86, 0.9) * s, s * 0.09, Color(0.95, 0.92, 0.85))
		"berries":
			for p in [Vector2(0.36, 0.6), Vector2(0.6, 0.62), Vector2(0.48, 0.42), Vector2(0.48, 0.78)]:
				_disc(img, p * s, s * 0.14 + o, INK)
				_disc(img, p * s, s * 0.14, Color(0.62, 0.1, 0.25))
				_disc(img, (p + Vector2(-0.04, -0.04)) * s, s * 0.035, Color(0.95, 0.6, 0.7))
			_leaf(img, Vector2(0.5, 0.3) * s, Vector2(0.78, 0.12) * s, s * 0.1, GREEN, o)
		_:
			_disc(img, Vector2(0.5, 0.5) * s, s * 0.3, INK)


# ---------------------------------------------------------------- shapes made of shapes

static func _house(img: Image, s: float, x0: float, x1: float, roof_y: float, o: float, chimney: bool, wide: bool) -> void:
	if chimney:
		_box(img, Vector2(x1 - 0.2, roof_y - 0.28) * s, Vector2(x1 - 0.1, roof_y) * s, STONE, o)
		for k in 3:
			_disc(img, Vector2(x1 - 0.14 + k * 0.05, roof_y - 0.34 - k * 0.07) * s, s * (0.035 + k * 0.012), Color(0.85, 0.85, 0.85, 0.7))
	_box(img, Vector2(x0 + 0.04, roof_y) * s, Vector2(x1 - 0.04, 0.92) * s, BARK, o)
	var rows := 5
	for k in rows:
		var y := roof_y + (0.92 - roof_y) * (k + 0.5) / rows
		_line(img, Vector2(x0 + 0.04, y) * s, Vector2(x1 - 0.04, y) * s, s * 0.018, BARK_D)
		_disc(img, Vector2(x0 + 0.04, y) * s, s * 0.035, WOOD)
		_disc(img, Vector2(x1 - 0.04, y) * s, s * 0.035, WOOD)
	_poly(img, _scale([Vector2((x0 + x1) * 0.5, roof_y - 0.3), Vector2(x1 + 0.02, roof_y + 0.02), Vector2(x0 - 0.02, roof_y + 0.02)], s), ROOF, o)
	_line(img, Vector2((x0 + x1) * 0.5, roof_y - 0.27) * s, Vector2(x1 - 0.04, roof_y - 0.02) * s, s * 0.02, ROOF.lightened(0.2))
	if wide:
		_box(img, Vector2(0.36, 0.6) * s, Vector2(0.64, 0.92) * s, Color(0.3, 0.2, 0.12), o * 0.7)
		_line(img, Vector2(0.5, 0.6) * s, Vector2(0.5, 0.92) * s, s * 0.02, INK)
		_line(img, Vector2(0.36, 0.6) * s, Vector2(0.64, 0.92) * s, s * 0.02, BARK)
	else:
		_box(img, Vector2(0.58, 0.62) * s, Vector2(0.74, 0.92) * s, Color(0.3, 0.2, 0.12), o * 0.7)
		_box(img, Vector2(0.26, 0.6) * s, Vector2(0.42, 0.74) * s, Color(1.0, 0.85, 0.45), o * 0.7)
		_line(img, Vector2(0.34, 0.6) * s, Vector2(0.34, 0.74) * s, s * 0.015, INK)


static func _fish(img: Image, c: Vector2, r: float, o: float) -> void:
	var col := Color(0.55, 0.62, 0.68)
	var body := []
	for k in 12:
		var a := TAU * k / 12.0
		body.append(c + Vector2(cos(a) * r, sin(a) * r * 0.45))
	_poly(img, [c + Vector2(r * 0.8, 0), c + Vector2(r * 1.45, -r * 0.45), c + Vector2(r * 1.45, r * 0.45)], col.darkened(0.15), o)
	_poly(img, body, col, o)
	_disc(img, c + Vector2(-r * 0.55, -r * 0.08), r * 0.1, INK)
	_line(img, c + Vector2(-r * 0.3, -r * 0.4), c + Vector2(-r * 0.3, r * 0.4), r * 0.06, col.darkened(0.25))


static func _wedge(img: Image, c: Vector2, r: float, o: float) -> void:
	## a quarter of a split log, end on: pale split faces and a bark rim
	var pts := [c + Vector2(0, -r * 0.2)]
	for k in 7:
		var a := PI * 0.15 + PI * 0.7 * k / 6.0
		pts.append(c + Vector2(cos(a) * r * 1.2, -r * 0.2 + sin(a) * r * 1.1))
	_poly(img, pts, BARK, o)
	var inner := [c + Vector2(0, -r * 0.08)]
	for k in 7:
		var a := PI * 0.2 + PI * 0.6 * k / 6.0
		inner.append(c + Vector2(cos(a) * r * 0.95, -r * 0.2 + sin(a) * r * 0.88))
	_poly(img, inner, WOOD, 0.0)
	_arc(img, c + Vector2(0, -r * 0.2), r * 0.55, PI * 0.25, PI * 0.75, r * 0.08, WOOD_D)


static func _flame(img: Image, c: Vector2, r: float, o: float) -> void:
	var outer := [c + Vector2(0, -r * 1.3), c + Vector2(r * 0.55, -r * 0.3), c + Vector2(r * 0.7, r * 0.4), c + Vector2(r * 0.3, r * 0.85), c + Vector2(-r * 0.3, r * 0.85), c + Vector2(-r * 0.7, r * 0.4), c + Vector2(-r * 0.45, -r * 0.5)]
	_poly(img, outer, FLAME, o)
	var inner := [c + Vector2(0, -r * 0.5), c + Vector2(r * 0.35, r * 0.2), c + Vector2(r * 0.2, r * 0.75), c + Vector2(-r * 0.2, r * 0.75), c + Vector2(-r * 0.35, r * 0.2)]
	_poly(img, inner, FLAME_L, 0.0)


static func _wheat(img: Image, c: Vector2, h: float, o: float) -> void:
	var base := c + Vector2(0, h * 0.5)
	var top := c - Vector2(0, h * 0.5)
	_line(img, base, top, h * 0.05, Color(0.7, 0.58, 0.25))
	for k in 5:
		var y := top.y + h * (0.06 + k * 0.1)
		for sx in [-1.0, 1.0]:
			_leaf(img, Vector2(top.x, y + h * 0.06), Vector2(top.x + sx * h * 0.13, y - h * 0.02), h * 0.07, Color(0.92, 0.74, 0.3), o * 0.5)
	_leaf(img, Vector2(top.x, top.y + h * 0.06), Vector2(top.x, top.y - h * 0.08), h * 0.07, Color(0.92, 0.74, 0.3), o * 0.5)


static func _leaf(img: Image, a: Vector2, b: Vector2, w: float, col: Color, o: float) -> void:
	var mid := (a + b) * 0.5
	var n := (b - a).orthogonal().normalized() * w
	var pts := [a, mid + n, b, mid - n]
	_poly(img, pts, col, o)


static func _box(img: Image, a: Vector2, b: Vector2, col: Color, o: float) -> void:
	_poly(img, [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)], col, o)


static func _scale(pts: Array, s: float) -> Array:
	return pts.map(func(p): return p * s)


# ---------------------------------------------------------------- primitives

static func _blend(img: Image, x: int, y: int, c: Color, a: float) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height() or a <= 0.0:
		return
	a *= c.a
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
	for y in range(int(c.y - r - w - 2), int(c.y + r + w + 2)):
		for x in range(int(c.x - r - w - 2), int(c.x + r + w + 2)):
			var d := absf(Vector2(x + 0.5, y + 0.5).distance_to(c) - r)
			_blend(img, x, y, col, clampf(w - d + 0.5, 0.0, 1.0))


static func _arc(img: Image, c: Vector2, r: float, a0: float, a1: float, w: float, col: Color) -> void:
	var steps := 16
	for k in steps:
		var t0 := a0 + (a1 - a0) * k / steps
		var t1 := a0 + (a1 - a0) * (k + 1) / steps
		_line(img, c + Vector2(cos(t0), sin(t0)) * r, c + Vector2(cos(t1), sin(t1)) * r, w, col)


static func _line(img: Image, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(w, w)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(w, w)
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var t := clampf((p - a).dot(b - a) / maxf((b - a).length_squared(), 0.001), 0.0, 1.0)
			var d := p.distance_to(a + (b - a) * t)
			_blend(img, x, y, col, clampf(w * 0.5 - d + 0.5, 0.0, 1.0))


static func _poly(img: Image, pts: Array, col: Color, outline: float) -> void:
	## Filled polygon (any simple shape), with an ink outline drawn first if outline > 0.
	var packed := PackedVector2Array(pts)
	if outline > 0.0:
		for i in pts.size():
			_line(img, pts[i], pts[(i + 1) % pts.size()], outline * 2.0, INK)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), packed):
				_blend(img, x, y, col, 1.0)
