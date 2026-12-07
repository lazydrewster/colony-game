extends RefCounted
## Heightmap terrain generated from the landing site's seed and archetype.
## The sea lies to the west (low x); the landing beach is at the middle of the coast.

const SIZE := 256           # metres per side
const RES := 1.0            # heightmap sample spacing
const N := SIZE + 1

var heights := PackedFloat32Array()
var coast_x := PackedFloat32Array()    # coastline x per integer z
var stream_z := PackedFloat32Array()   # stream centre z per integer x
var stream_start_x := 0.0
var landing := Vector3.ZERO
var arche: Dictionary
var wells: Array[Vector2] = []    # wells water the ground right around them
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var coast_noise := FastNoiseLite.new()
var meadow_noise := FastNoiseLite.new()   # broad flat meadows between the hills


func generate(site: Dictionary) -> void:
	arche = site
	var s: int = site["seed"]
	noise.seed = s
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	detail.seed = s + 1
	detail.frequency = 0.08
	coast_noise.seed = s + 2
	coast_noise.frequency = 0.02
	meadow_noise.seed = s + 3
	meadow_noise.frequency = 0.018
	coast_x.resize(N)
	for z in N:
		coast_x[z] = 34.0 + coast_noise.get_noise_1d(z) * 10.0
		# a gentle cove around the landing beach
		var dz := absf(z - SIZE * 0.5)
		coast_x[z] -= maxf(0.0, 14.0 - dz) * 0.5
	var sd: float = site["stream_dist"]
	var base_z := SIZE * 0.5 + 20.0 + sd * 70.0
	stream_start_x = coast_x[int(clampf(base_z, 0, SIZE))]
	stream_z.resize(N)
	for x in N:
		stream_z[x] = base_z + coast_noise.get_noise_1d(x * 0.8 + 500.0) * 16.0
	heights.resize(N * N)
	for z in N:
		for x in N:
			heights[z * N + x] = _raw_height(x, z)
	var lz := int(SIZE * 0.5)
	landing = Vector3(coast_x[lz] + 6.0, 0.0, lz)
	landing.y = height_at(landing.x, landing.z)


func _raw_height(x: float, z: float) -> float:
	var hills: float = arche["hills"]
	var cx := coast_x[clampi(int(z), 0, SIZE)]
	var d := x - cx    # distance inland from the coastline
	var h: float
	if d < 0.0:
		h = d * 0.25 - 0.3                     # sea floor
	else:
		h = 0.6 + minf(d, 14.0) * 0.12          # beach ramp
		var inland := smoothstep(6.0, 40.0, d)
		h += inland * (2.0 + (noise.get_noise_2d(x, z) * 0.5 + 0.5) * 9.0 * hills)
		# flat land for farming: a flood plain along the river and broad meadows inland
		var base := 0.6 + minf(d, 14.0) * 0.12
		var sz0 := stream_z[clampi(int(x), 0, SIZE)]
		var plain := (1.0 - smoothstep(9.0, 30.0, absf(z - sz0))) * smoothstep(2.0, 10.0, d)
		h = lerpf(h, base + inland * (1.0 + 0.6 * hills), plain * 0.85)
		var m := meadow_mask(x, z)
		h = lerpf(h, base + inland * (2.0 + 3.5 * hills), m * 0.8)
		if arche["kind"] == "cliff":
			var dz := absf(z - SIZE * 0.5)
			var cove := smoothstep(10.0, 22.0, dz)
			h += smoothstep(4.0, 12.0, d) * 7.0 * cove
		if arche["kind"] == "inlet":
			var dz2 := absf(z - SIZE * 0.5)
			h += smoothstep(18.0, 50.0, dz2) * smoothstep(0.0, 20.0, d) * 10.0
	h += detail.get_noise_2d(x, z) * 0.25
	# carve the stream
	if x >= cx - 4.0:
		var sz := stream_z[clampi(int(x), 0, SIZE)]
		var dist := absf(z - sz)
		var mouth := maxf(0.0, 12.0 - (x - cx)) * 0.35    # the river widens into a mouth at the shore
		var carve := 1.0 - smoothstep(3.0 + mouth, 9.0 + mouth, dist)
		# the bed runs down to below sea level at the shore, so the river cuts through the beach
		var bed := lerpf(-0.35, 0.25 + maxf(0.0, (x - cx)) * 0.02, smoothstep(0.0, 16.0, x - cx))
		h = lerpf(h, minf(h, bed), carve)
	return h


func height_at(x: float, z: float) -> float:
	x = clampf(x, 0.0, SIZE - 0.001)
	z = clampf(z, 0.0, SIZE - 0.001)
	var ix := int(x)
	var iz := int(z)
	var fx := x - ix
	var fz := z - iz
	var h00 := heights[iz * N + ix]
	var h10 := heights[iz * N + ix + 1]
	var h01 := heights[(iz + 1) * N + ix]
	var h11 := heights[(iz + 1) * N + ix + 1]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)


func slope_at(x: float, z: float) -> float:
	var dx := height_at(x + 1.0, z) - height_at(x - 1.0, z)
	var dz := height_at(x, z + 1.0) - height_at(x, z - 1.0)
	return Vector2(dx, dz).length() * 0.5


func is_land(x: float, z: float) -> bool:
	return height_at(x, z) > 0.35 and x > 1.0 and z > 1.0 and x < SIZE - 1.0 and z < SIZE - 1.0


func in_stream(x: float, z: float) -> bool:
	var cx := coast_x[clampi(int(z), 0, SIZE)]
	if x < cx:
		return false
	return absf(z - stream_z[clampi(int(x), 0, SIZE)]) < 3.4 + maxf(0.0, 12.0 - (x - cx)) * 0.35


func meadow_mask(x: float, z: float) -> float:
	return smoothstep(0.05, 0.3, meadow_noise.get_noise_2d(x, z))


func fertility(x: float, z: float) -> float:
	## Soil quality, about 0.2 to 1.6: rich by the stream and on low flats, thin on
	## hilltops, slopes, sand and dry exposed ground. The site's archetype scales it.
	var h := height_at(x, z)
	var f := 1.0
	f -= smoothstep(4.0, 11.0, h) * 0.45
	f -= clampf(slope_at(x, z) * 0.6, 0.0, 0.5)
	if x > coast_x[clampi(int(z), 0, SIZE)]:
		var ds := absf(z - stream_z[clampi(int(x), 0, SIZE)])
		f += 0.5 * clampf(1.0 - ds / 16.0, 0.0, 1.0)
	f -= (1.0 - smoothstep(1.2, 2.4, h)) * 0.6
	f += meadow_mask(x, z) * 0.15
	f += detail.get_noise_2d(x * 0.4 + 300.0, z * 0.4) * 0.35
	f *= float(arche["fertile"])
	for w in wells:
		f += 0.3 * clampf(1.0 - Vector2(x, z).distance_to(w) / 9.0, 0.0, 1.0)
	return clampf(f, 0.15, 1.6)


const FERT_BANDS := [
	[0.45, Color(0.62, 0.12, 0.1), "very poor"],
	[0.7, Color(0.9, 0.45, 0.12), "poor"],
	[0.95, Color(0.95, 0.85, 0.25), "fair"],
	[1.2, Color(0.45, 0.78, 0.2), "good"],
	[99.0, Color(0.05, 0.42, 0.12), "rich"],
]


static func fert_band(f: float) -> int:
	for i in FERT_BANDS.size():
		if f < FERT_BANDS[i][0]:
			return i
	return FERT_BANDS.size() - 1


func near_stream(x: float, z: float, r: float) -> bool:
	return x > coast_x[clampi(int(z), 0, SIZE)] and absf(z - stream_z[clampi(int(x), 0, SIZE)]) < r


func fertility_image() -> Image:
	var img := Image.create(SIZE / 2, SIZE / 2, false, Image.FORMAT_RGB8)
	# clear bands, not a smooth blend, so a glance tells good ground from bad
	for j in SIZE / 2:
		for i in SIZE / 2:
			var f := fertility(i * 2.0, j * 2.0)
			var c: Color = FERT_BANDS[fert_band(f)][1]
			img.set_pixel(i, j, c)
	return img


func ground_color(x: float, z: float) -> Color:
	var h := height_at(x, z)
	var sl := slope_at(x, z)
	var sand := Color(0.86, 0.77, 0.56)
	var grass := Color(0.36, 0.48, 0.24)
	var dry := Color(0.52, 0.52, 0.3)
	var rock := Color(0.55, 0.52, 0.48)
	var mud := Color(0.42, 0.36, 0.26)
	var c := grass.lerp(dry, clampf(detail.get_noise_2d(x * 0.3, z * 0.3) * 0.8 + 0.3, 0.0, 1.0))
	if arche["kind"] == "inlet":
		c = c.lerp(Color(0.45, 0.5, 0.38), 0.5)
	if arche["kind"] == "bay":
		c = c.lerp(Color(0.38, 0.52, 0.3), 0.3)
	c = sand.lerp(c, smoothstep(1.0, 2.2, h))
	c = c.lerp(rock, smoothstep(0.45, 0.9, sl))
	var sandy := 1.0 - smoothstep(1.0, 2.2, h)
	if absf(z - stream_z[clampi(int(x), 0, SIZE)]) < 3.5 and x > coast_x[clampi(int(z), 0, SIZE)]:
		c = c.lerp(mud, 0.5)
		sandy = 0.0
	if h < 0.2:
		c = sand.darkened(0.25)
	c.a = sandy
	return c


func build_mesh(step: float = 1.5) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := int(SIZE / step)
	for zi in cells + 1:
		for xi in cells + 1:
			var x := xi * step
			var z := zi * step
			st.set_color(ground_color(x, z))
			st.set_uv(Vector2(x, z) / SIZE)
			st.add_vertex(Vector3(x, height_at(x, z), z))
	var row := cells + 1
	for zi in cells:
		for xi in cells:
			var i := zi * row + xi
			st.add_index(i)
			st.add_index(i + 1)
			st.add_index(i + row)
			st.add_index(i + 1)
			st.add_index(i + row + 1)
			st.add_index(i + row)
	st.generate_normals()
	return st.commit()


func build_stream_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	## The river runs from the inland edge down to the shore and ends in a widening mouth
	## that meets the sea at sea level; it no longer continues out over the water.
	var pts := []
	var widths := []
	var x := 0.0
	while x <= SIZE:
		var z := stream_z[int(x)]
		var cx := coast_x[clampi(int(z), 0, SIZE)]
		var d := x - cx
		if d >= -4.0:
			var bed := height_at(x, z)
			var y := maxf(bed + 0.3, 0.03)
			y = lerpf(0.03, y, smoothstep(0.0, 16.0, d))   # settles to sea level across the beach
			pts.append(Vector3(x, y, z))
			widths.append(3.4 + maxf(0.0, 12.0 - d) * 0.35)
		x += 2.0
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var w: float = widths[i]
		var wb: float = widths[i + 1]
		# offset across the flow, so bends keep their width
		var pa: Vector3 = (b - (pts[i - 1] if i > 0 else a)).normalized().cross(Vector3.UP) * w
		var pb: Vector3 = ((pts[i + 2] if i + 2 < pts.size() else b) - a).normalized().cross(Vector3.UP) * wb
		pa.y = 0
		pb.y = 0
		var v := [a + pa, a - pa, b + pb, b - pb]
		for idx in [0, 2, 1, 1, 2, 3]:
			st.set_uv(Vector2(v[idx].x / 8.0, (v[idx].z - a.z) / 4.8 + 0.5))
			st.add_vertex(v[idx])
	st.generate_normals()
	return st.commit()


func ray_pick(origin: Vector3, dir: Vector3) -> Variant:
	## March a camera ray against the heightmap; returns the hit point or null.
	var t := 0.0
	var step := 1.0
	var prev := origin
	for i in 1200:
		var p := origin + dir * t
		if p.x >= -20 and p.z >= -20 and p.x <= SIZE + 20 and p.z <= SIZE + 20:
			var h := maxf(height_at(p.x, p.z), 0.0)
			if p.y <= h:
				# refine between prev and p
				var lo := prev
				var hi := p
				for k in 8:
					var mid := (lo + hi) * 0.5
					if mid.y <= maxf(height_at(mid.x, mid.z), 0.0):
						hi = mid
					else:
						lo = mid
				return hi
		prev = p
		t += step
		if p.y < -5.0:
			break
	return null
