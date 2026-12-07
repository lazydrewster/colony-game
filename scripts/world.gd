extends Node3D
## The 3D colony: terrain, fog of war, objects, settlers, clock, events and the job board.

const Terrain := preload("res://scripts/terrain.gd")
const E := preload("res://scripts/entities.gd")
const M := preload("res://scripts/models.gd")
const Settler := preload("res://scripts/settler.gd")
const CameraRig := preload("res://scripts/camera_rig.gd")
const Icons := preload("res://scripts/icons.gd")
const Hud := preload("res://scripts/hud.gd")

var terrain: Terrain
var terrain_mat: ShaderMaterial
var fog_img: Image
var traffic := PackedFloat32Array()   # foot traffic per square metre; worn paths form where it is high
var path_img: Image
var path_tex: ImageTexture
var path_dirty := {}
var fog_tex: ImageTexture
var fog_dirty := false
var fog_timer := 0.0
var revealed_count := 0

var rng := RandomNumberGenerator.new()
var settlers: Array = []
var trees: Array = []
var bushes: Array = []
var items: Array = []
var deer: Array = []
var structures: Array = []
var landmarks: Array = []
var stockpile: E.StructureObj
var ship: Node3D
var ship_wreck: Node = null

var sun: DirectionalLight3D
var env: Environment
var cam: CameraRig
var hud: Hud

var selected: Node3D = null
var tool := ""                  # "", "tent", "fire", "cabin", "field", "chop", "unchop"
var ghost: E.StructureObj = null
var brush_ring: MeshInstance3D
var painting := false

var autoplay := false
var autoplay_log_day := 0
var events_done := {}
var visibility_timer := 0.0
var objectives := {}
var ghost_info := {}
var shots_dir := ""
var deer_cap := 0
var field_crop := "wheat"
var replant_species := ""            # "" lets the ground decide between pine and oak
var field_drag_from := Vector3.INF   # corner where a field drag started
var hunt_zones: Array = []          # centres of painted hunting grounds
var hunt_marks: Array = []
const HUNT_R := 14.0
const SHOTS := [[1, 9, "landfall", 70.0], [1, 11, "building", 26.0], [1, 15, "camp_close", 14.0], [1, 23, "first_night", 30.0],
	[2, 10, "build_menu", 40.0], [5, 11, "soil", 70.0], [5, 14, "research", 40.0],
	[6, 10, "day6_wide", 120.0], [8, 13, "props", 16.0], [9, 14, "day9", 40.0], [12, 21, "dusk", 35.0]]


func _ready() -> void:
	autoplay = "--autoplay" in OS.get_cmdline_user_args()
	rng.seed = Game.site["seed"]
	terrain = Terrain.new()
	terrain.generate(Game.site)
	_build_environment()
	_build_terrain()
	_build_fog()
	_build_paths()
	_build_grass()
	_scatter()
	_place_start()
	cam = CameraRig.new()
	cam.terrain = terrain
	cam.bounds = Rect2(0, 0, Terrain.SIZE, Terrain.SIZE)
	add_child(cam)
	cam.position = terrain.landing + Vector3(10, 0, 0)
	cam.target_distance = 45.0
	cam.distance = 140.0
	hud = Hud.new()
	hud.world = self
	add_child(hud)
	Game.day_started.connect(_on_day_started)
	Game.hour_changed.connect(_on_hour)
	brush_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 5.6
	tm.outer_radius = 6.0
	brush_ring.mesh = tm
	brush_ring.material_override = M.mat(Color(0.9, 0.2, 0.1), false)
	brush_ring.visible = false
	add_child(brush_ring)
	_update_visibility()
	Game.post("Landfall at %s. Priorities for today: shelter, fire, water." % Game.site["name"], "good")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
	if autoplay:
		Game.set_speed(4)
		_autoplay_setup()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--showcase="):
			_showcase(a.substr(11))


# ------------------------------------------------------------------ construction

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.45, 0.6, 0.78)
	sm.sky_horizon_color = Color(0.85, 0.82, 0.72)
	sm.ground_horizon_color = Color(0.85, 0.82, 0.72)
	sm.ground_bottom_color = Color(0.5, 0.48, 0.4)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.ambient_light_sky_contribution = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.82, 0.78, 0.66)
	env.fog_density = 0.0012
	env.fog_aerial_perspective = 0.15
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_hdr_threshold = 1.6
	env.tonemap_exposure = 0.92
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.08
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	add_child(sun)


func _brush_noise() -> NoiseTexture2D:
	var nt := NoiseTexture2D.new()
	var n := FastNoiseLite.new()
	n.frequency = 0.03
	n.fractal_octaves = 3
	nt.noise = n
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	return nt


func _build_terrain() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = terrain.build_mesh()
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load("res://shaders/terrain.gdshader")
	var bn := _brush_noise()
	terrain_mat.set_shader_parameter("brush_noise", bn)
	mi.material_override = terrain_mat
	terrain_mat.set_shader_parameter("fert_tex", ImageTexture.create_from_image(terrain.fertility_image()))
	add_child(mi)
	var water_mat := ShaderMaterial.new()
	water_mat.shader = load("res://shaders/water.gdshader")
	water_mat.set_shader_parameter("brush_noise", bn)
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	pm.subdivide_depth = 60
	pm.subdivide_width = 60
	sea.mesh = pm
	sea.position = Vector3(Terrain.SIZE * 0.5 - 300, 0.0, Terrain.SIZE * 0.5)
	var sea_mat: ShaderMaterial = water_mat.duplicate()
	sea_mat.set_shader_parameter("use_shore", 1.0)
	sea_mat.set_shader_parameter("world_size", float(Terrain.SIZE))
	sea_mat.set_shader_parameter("height_tex", ImageTexture.create_from_image(_height_image()))
	sea.material_override = sea_mat
	add_child(sea)
	var stream := MeshInstance3D.new()
	stream.mesh = terrain.build_stream_mesh()
	var smat: ShaderMaterial = water_mat.duplicate()
	smat.set_shader_parameter("flow", 1.0)
	smat.set_shader_parameter("fade_at_sea", 1.0)
	smat.set_shader_parameter("world_size", float(Terrain.SIZE))
	smat.set_shader_parameter("height_tex", sea_mat.get_shader_parameter("height_tex"))
	smat.set_shader_parameter("shallow", Color(0.5, 0.68, 0.64))
	stream.material_override = smat
	add_child(stream)
	# parchment beyond the mapped square, so the chart continues to the horizon
	var paper := MeshInstance3D.new()
	var pp := PlaneMesh.new()
	pp.size = Vector2(1200, 1200)
	paper.mesh = pp
	paper.position = Vector3(Terrain.SIZE * 0.5 + 600 + Terrain.SIZE * 0.5 - 2, 0.55, Terrain.SIZE * 0.5)
	paper.material_override = M.mat(Color(0.88, 0.82, 0.66))
	add_child(paper)


func _height_image() -> Image:
	var img := Image.create(Terrain.SIZE, Terrain.SIZE, false, Image.FORMAT_RF)
	for z in Terrain.SIZE:
		for x in Terrain.SIZE:
			img.set_pixel(x, z, Color(terrain.heights[z * Terrain.N + x], 0, 0))
	return img


func _build_grass() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = M.grass_tuft()
	var xforms := []
	var dens: float = 0.7 if Game.site["kind"] in ["cliff", "flats", "bay"] else 0.45
	for i in int(42000 * dens):
		var x := rng.randf_range(1, Terrain.SIZE - 1)
		var z := rng.randf_range(1, Terrain.SIZE - 1)
		var h := terrain.height_at(x, z)
		if h < 1.7 or terrain.in_stream(x, z) or terrain.slope_at(x, z) > 0.7:
			continue
		var s := rng.randf_range(0.7, 1.4)
		var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s)), Vector3(x, h - 0.03, z))
		xforms.append([t, Color(1, 1, 1).lerp(Color(1.2, 1.1, 0.7), rng.randf() * 0.6)])
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i][0])
		mm.set_instance_color(i, xforms[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/grass.gdshader")
	gm.set_shader_parameter("fog_tex", fog_tex)
	gm.set_shader_parameter("path_tex", path_tex)
	gm.set_shader_parameter("noise", M.noise_tex())
	gm.set_shader_parameter("world_size", float(Terrain.SIZE))
	mmi.material_override = gm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _build_paths() -> void:
	traffic.resize(Terrain.SIZE * Terrain.SIZE)
	traffic.fill(0.0)
	path_img = Image.create(Terrain.SIZE, Terrain.SIZE, false, Image.FORMAT_L8)
	path_img.fill(Color(0, 0, 0))
	path_tex = ImageTexture.create_from_image(path_img)
	terrain_mat.set_shader_parameter("path_tex", path_tex)


func tread(p: Vector3, d: float) -> void:
	## Feet wear the ground slowly: about forty passes start a visible track, ninety-odd make a path.
	var ix := int(p.x)
	var iz := int(p.z)
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var x: int = ix + dx
			var z: int = iz + dz
			if x < 0 or z < 0 or x >= Terrain.SIZE or z >= Terrain.SIZE:
				continue
			var i: int = z * Terrain.SIZE + x
			var w := 1.0 if dx == 0 and dz == 0 else 0.3
			traffic[i] = minf(1.0, traffic[i] + d * 0.008 * w)
			path_dirty[i] = true


func path_at(p: Vector3) -> float:
	var x := clampi(int(p.x), 0, Terrain.SIZE - 1)
	var z := clampi(int(p.z), 0, Terrain.SIZE - 1)
	return smoothstep(0.25, 0.7, traffic[z * Terrain.SIZE + x])


func _refresh_paths(decay: bool) -> void:
	if decay:
		# paths nobody uses grow back over a few weeks
		for i in traffic.size():
			if traffic[i] > 0.0:
				traffic[i] = traffic[i] * 0.96 - 0.002
				if traffic[i] <= 0.0:
					traffic[i] = 0.0
				path_dirty[i] = true
	if path_dirty.is_empty():
		return
	for i in path_dirty:
		var v := traffic[i]
		path_img.set_pixel(i % Terrain.SIZE, i / Terrain.SIZE, Color(v, v, v))
	path_dirty.clear()
	path_tex.update(path_img)


func _build_fog() -> void:
	fog_img = Image.create(Terrain.SIZE, Terrain.SIZE, false, Image.FORMAT_L8)
	fog_img.fill(Color(0, 0, 0))
	# the sea and the beach the ship has already seen
	for z in Terrain.SIZE:
		for x in Terrain.SIZE:
			if x < terrain.coast_x[z] - 1.0:
				fog_img.set_pixel(x, z, Color(1, 1, 1))
	fog_tex = ImageTexture.create_from_image(fog_img)
	terrain_mat.set_shader_parameter("fog_tex", fog_tex)
	terrain_mat.set_shader_parameter("world_size", float(Terrain.SIZE))
	reveal(terrain.landing + Vector3(6, 0, 0), 24.0)
	_flush_fog()


func reveal(p: Vector3, radius: float) -> void:
	var r := int(radius)
	var cx := int(p.x)
	var cz := int(p.z)
	for z in range(maxi(0, cz - r), mini(Terrain.SIZE, cz + r + 1)):
		for x in range(maxi(0, cx - r), mini(Terrain.SIZE, cx + r + 1)):
			var d := Vector2(x - p.x, z - p.z).length()
			if d > radius:
				continue
			var v := clampf((radius - d) / 4.0, 0.0, 1.0)
			var old := fog_img.get_pixel(x, z).r
			if v > old + 0.02:
				if old < 0.5 and v >= 0.5:
					revealed_count += 1
				fog_img.set_pixel(x, z, Color(v, v, v))
				fog_dirty = true


func is_revealed(p: Vector3) -> bool:
	var x := clampi(int(p.x), 0, Terrain.SIZE - 1)
	var z := clampi(int(p.z), 0, Terrain.SIZE - 1)
	return fog_img.get_pixel(x, z).r > 0.5


func _flush_fog() -> void:
	fog_tex.update(fog_img)
	fog_dirty = false


func _rand_land(min_x := 0.0, max_slope := 0.6) -> Vector3:
	for i in 60:
		var x := rng.randf_range(4, Terrain.SIZE - 4)
		var z := rng.randf_range(4, Terrain.SIZE - 4)
		if x < terrain.coast_x[int(z)] + 4.0 + min_x:
			continue
		if not terrain.is_land(x, z) or terrain.in_stream(x, z) or terrain.slope_at(x, z) > max_slope:
			continue
		return Vector3(x, terrain.height_at(x, z), z)
	return Vector3.INF


func _clear_of_landing(p: Vector3, r: float) -> bool:
	return Vector2(p.x - terrain.landing.x, p.z - terrain.landing.z).length() > r


func _scatter() -> void:
	var tree_density: float = Game.site["trees"]
	var forest := FastNoiseLite.new()
	forest.seed = Game.site["seed"] + 9
	forest.frequency = 0.025
	var tries := int(2600 * tree_density)
	for i in tries:
		var p := _rand_land(6.0, 0.9)
		if p == Vector3.INF:
			continue
		if forest.get_noise_2d(p.x, p.z) < 0.05 - tree_density * 0.25:
			continue
		if not _clear_of_landing(p, 14.0):
			continue
		# meadows stay mostly open: good farmland
		if rng.randf() < terrain.meadow_mask(p.x, p.z) * 0.85:
			continue
		var t := E.TreeObj.new()
		t.setup(rng, p.y > 5.0 or rng.randf() < 0.45)
		t.position = p
		add_child(t)
		trees.append(t)
	# berry thickets: clusters, one guaranteed within a short walk
	var centres := [terrain.landing + Vector3(28, 0, -18)]
	for i in 4:
		var c := _rand_land(10.0, 0.5)
		if c != Vector3.INF:
			centres.append(c)
	for c in centres:
		for k in 3:
			var p: Vector3 = c + Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6))
			if not terrain.is_land(p.x, p.z) or terrain.in_stream(p.x, p.z):
				continue
			p.y = terrain.height_at(p.x, p.z)
			var b := E.BushObj.new()
			b.setup(rng)
			b.position = p
			add_child(b)
			bushes.append(b)
	# rocks
	for i in int(70 * Game.site["hills"] + 20):
		var p := _rand_land(4.0, 2.0)
		if p == Vector3.INF:
			continue
		var r := MeshInstance3D.new()
		r.mesh = M.rock_mesh(rng.randi() % 6)
		r.position = p - Vector3(0, 0.2, 0)
		var rs := rng.randf_range(0.4, 1.4)
		r.scale = Vector3(rs, rs * rng.randf_range(0.5, 0.9), rs * rng.randf_range(0.8, 1.3))
		add_child(r)
		r.rotation.y = rng.randf() * TAU
		r.set_meta("decor", true)
	# shoreline: boulders and driftwood along the tide line
	for z in range(4, Terrain.SIZE - 4, 3):
		var x: float = terrain.coast_x[z] + rng.randf_range(-1.0, 3.0)
		if absf(z - terrain.landing.z) < 10.0:
			continue
		var roll := rng.randf()
		if roll < 0.25:
			var r := MeshInstance3D.new()
			r.mesh = M.rock_mesh(rng.randi() % 6)
			var rs := rng.randf_range(0.3, 1.1)
			r.scale = Vector3(rs, rs * 0.6, rs)
			r.position = Vector3(x, terrain.height_at(x, z) - 0.1, z + rng.randf_range(-1, 1))
			r.rotation.y = rng.randf() * TAU
			r.set_meta("decor", true)
			add_child(r)
		elif roll < 0.33:
			var dw := M.part(M.cyl(0.08, 0.12, rng.randf_range(1.0, 2.4), 6), Color(0.72, 0.66, 0.58), Vector3(x + 1.0, maxf(terrain.height_at(x + 1.0, z), 0.0) + 0.06, z), self)
			dw.rotation = Vector3(PI / 2, rng.randf() * TAU, 0)
			dw.rotation = Vector3(0, rng.randf() * TAU, PI / 2)
			dw.set_meta("decor", true)
	# landmarks: rewards for walking back the fog
	var kinds := ["oak", "salt", "spire", "wolf"]
	for k in kinds:
		var p := Vector3.INF
		for i in 40:
			p = _rand_land(40.0, 0.5)
			if p != Vector3.INF and not _clear_of_landing(p, 50.0):
				p = Vector3.INF
			if p != Vector3.INF:
				break
		if p == Vector3.INF:
			continue
		var l := E.LandmarkObj.new()
		l.setup(k, rng)
		l.position = p
		l.set_meta("type", k)
		add_child(l)
		landmarks.append(l)
	# deer herds
	var herds := 3 if Game.site["kind"] != "inlet" else 5
	for h in herds:
		var c := _rand_land(35.0, 0.6)
		if c == Vector3.INF:
			continue
		for k in rng.randi_range(4, 7):
			_spawn_deer(c + Vector3(rng.randf_range(-5, 5), 0, rng.randf_range(-5, 5)))
	deer_cap = deer.size()


func _spawn_deer(p: Vector3) -> void:
	if not terrain.is_land(p.x, p.z):
		return
	var d := E.DeerObj.new()
	d.setup()
	d.home = p
	d.target = p
	d.position = Vector3(p.x, terrain.height_at(p.x, p.z), p.z)
	add_child(d)
	deer.append(d)


func _place_start() -> void:
	var L := terrain.landing
	stockpile = E.StructureObj.new()
	stockpile.setup("stockpile")
	var spot := _flat_spot(L + Vector3(9, 0, 0), stockpile.footprint, 6.0)
	stockpile.position = Vector3(spot.x, spot.y, spot.z)
	add_child(stockpile)
	stockpile.show_foundation(spot.w)
	structures.append(stockpile)
	# crates on the beach, rowed ashore from the ship
	for i in 6:
		var it := spawn_item("crate", _ground(L + Vector3(rng.randf_range(-3, 1), 0, rng.randf_range(-6, 6))))
		it.rotation.y = rng.randf() * TAU
	for i in 2:
		spawn_item("bundle", _ground(L + Vector3(rng.randf_range(-2, 1), 0, rng.randf_range(-5, 5))))
	# the ship at anchor
	ship = _build_ship()
	ship.position = Vector3(L.x - 34, 0, L.z + 4)
	add_child(ship)
	for i in Game.chosen.size():
		var s := Settler.new()
		s.setup(self, Game.chosen[i])
		s.position = _ground(L + Vector3(rng.randf_range(0, 4), 0, -4 + i))
		add_child(s)
		settlers.append(s)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(terrain.height_at(p.x, p.z), 0.0), p.z)


func spawn_item(kind: String, p: Vector3) -> E.ItemObj:
	var it := E.ItemObj.new()
	it.setup(kind)
	it.position = _ground(p)
	add_child(it)
	items.append(it)
	return it


func drop_item(carry: Dictionary, p: Vector3) -> void:
	if carry["kind"] in ["log", "crate", "meat", "grain", "bundle"]:
		var it := spawn_item(carry["kind"], p)
		it.amount = carry["amount"]
		if carry["kind"] == "grain" and carry.get("food", "") != "":
			it.set_crop(carry["food"])
	else:
		store_carry(carry)


func store_carry(carry: Dictionary) -> void:
	if carry["resource"] == "food":
		var fk: String = carry.get("food", "")
		Game.add_food(fk if fk != "" else "stores", carry["amount"])
	else:
		Game.stock[carry["resource"]] = Game.stock.get(carry["resource"], 0) + carry["amount"]
	Game.stats[carry["kind"]] = Game.stats.get(carry["kind"], 0) + carry["amount"]
	if carry.has("furs"):
		Game.stock.furs += carry["furs"]


func nearest_built(kind: String, p: Vector3) -> Node:
	var best: Node = null
	var bd := INF
	for st in structures:
		if st.kind == kind and st.built:
			var d: float = st.position.distance_squared_to(p)
			if d < bd:
				bd = d
				best = st
	return best


func store_for(resource: String, p: Vector3) -> Node:
	## The building a resource is kept in, if there is one (otherwise the open stockpile).
	match resource:
		"food":
			return nearest_built("warehouse", p)
		"firewood":
			return nearest_built("woodshed", p)
	return null


func store_name(resource: String) -> String:
	var st := store_for(resource, stockpile.position)
	return "the %s" % st.label.to_lower() if st else "the stockpile"


func nearest_berries(p: Vector3) -> Node:
	return _nearest(bushes, p, func(o): return o.berries > 0 and o.position.distance_to(p) < 60.0)


func remove_item(it: Node) -> void:
	items.erase(it)
	it.queue_free()


func nearby_item(kind: String, p: Vector3, r: float, exclude: Node) -> Node:
	for it in items:
		if it != exclude and it.kind == kind and it.reserved_by == null and it.global_position.distance_to(p) < r:
			return it
	return null


# ------------------------------------------------------------------ clock and events

func _process(delta: float) -> void:
	var real := delta
	if autoplay:
		real = 0.3    # test harness: same game time per frame as the old 12x
	var hours := Game.advance(real)
	if hours > 0.0:
		# sub-step so fast speeds stay stable
		var steps := int(ceil(hours / 0.05))
		var h := hours / steps
		for i in steps:
			_sim(h)
	for s in settlers:
		if hours == 0.0:
			s._animate(0.0, false, false)
	_update_lighting()
	for st in structures:
		if st.kind == "fire" and st.built:
			st.update_fire(st.is_lit(), 1.0 - Game.daylight())
	fog_timer += delta
	if fog_dirty and fog_timer > 0.15:
		fog_timer = 0.0
		_flush_fog()
	for d in deer:
		if d.visible and d.alive:
			d.animate(delta * maxf(1.0, Game.SPEEDS[Game.speed_level]) if Game.speed_level > 0 else 0.0, d.get_meta("moving", false))
	occlude_timer += delta
	if occlude_timer > 0.15:
		occlude_timer = 0.0
		_update_see_through()
	visibility_timer += maxf(delta, real)
	if visibility_timer > 0.5:
		visibility_timer = 0.0
		_update_visibility()
		stockpile.update_piles(Game.stock)
		var dark := Game.daylight() < 0.45
		for st in structures:
			if st.beds > 0 and st.built:
				st.set_lit(dark and st.owners.any(func(o): return o.sleeping or Game.time_of_day > 18.0))
			elif st.kind == "rack" and st.built and st.smoke:
				st.smoke.emitting = true
			if st.built and st.chimney_tops.size() > 0:
				var cold := Game.temperature() < 8.0
				var lit: bool = (st.house_fuel > 0.0 and cold) if st.kind in ["cabin", "house"] else (cold and st.kind in ["hall", "study"] and not Game.is_night())
				if st.kind == "kitchen":
					lit = settlers.any(func(o): return o.task.get("target") == st)
				st.update_chimneys(lit)


var occlude_timer := 0.0


func _update_see_through() -> void:
	## Anything standing between the camera and its focus (or the followed settler) fades out.
	var eye: Vector3 = cam.cam.global_position
	var focus: Vector3 = cam.global_position + Vector3(0, 1.0, 0)
	if cam.follow and is_instance_valid(cam.follow):
		focus = cam.follow.global_position + Vector3(0, 1.0, 0)
	elif selected and is_instance_valid(selected) and selected.get_script() == Settler:
		focus = selected.global_position + Vector3(0, 1.0, 0)
	var seg := focus - eye
	for st in structures:
		if not st.built or st.kind in ["field", "stockpile", "fire", "berryfield", "orchard", "snares", "cemetery"]:
			continue
		var c: Vector3 = st.global_position + Vector3(0, 1.5, 0)
		var t := clampf((c - eye).dot(seg) / seg.length_squared(), 0.0, 1.0)
		var closest := eye + seg * t
		var r := maxf(st.footprint.x, st.footprint.y) * 0.6 + 0.5
		st.set_see_through(t < 0.97 and closest.distance_to(c) < r and c.distance_to(focus) > 1.5)


func _sim(hours: float) -> void:
	for s in settlers:
		s.tick(hours)
	for st in structures:
		if st.kind == "fire" and st.built and st.fuel > 0.0:
			st.fuel = maxf(0.0, st.fuel - hours * (1.0 if Game.is_night() else 0.15))
		if st.kind in ["cabin", "house"] and st.built and st.house_fuel > 0.0 and Game.temperature() < 8.0:
			var home: bool = st.owners.any(func(o): return o.sleeping or Game.is_night())
			st.house_fuel = maxf(0.0, st.house_fuel - hours * (1.0 if home else 0.3))
		if st.kind == "field" and st.sown and not st.ripe:
			var cr: Dictionary = Game.CROPS[st.crop]
			# nothing grows in winter; autumn growth is slow
			var season_rate: float = [1.0, 1.0, 0.6, 0.0][Game.season_index()]
			st.growth += hours / (float(cr["days"]) * 24.0) * (0.6 + 0.4 * crop_soil(st)) * season_rate
			if st.growth >= 1.0:
				st.growth = 1.0
				st.ripe = true
				Game.post("The %s is ripe. Whoever farms will harvest it." % Game.CROPS[st.crop]["name"].to_lower(), "good")
			if int(st.growth * 40) != st.get_meta("crop_step", -1):
				st.set_meta("crop_step", int(st.growth * 40))
				st.update_crops()
	for t in trees:
		if not t.planned and t.growth < 1.0:
			var gd: float = E.TreeObj.SPECIES[t.species]["grow_days"]
			if t.has_meta("tended"):
				gd *= 0.65    # a forester's care speeds young trees along
			t.set_growth(t.growth + hours / (gd * 24.0))
	for b in bushes:
		if b.berries < 3:
			b.regrow += hours
			if b.regrow > 168.0:
				b.regrow = 0.0
				b.berries += 1
				b.update_look()
	_sim_deer(hours)


func _sim_deer(hours: float) -> void:
	for d in deer:
		if not d.alive:
			continue
		# flee from nearby settlers
		var flee := Vector3.ZERO
		for s in settlers:
			var off: Vector3 = d.position - s.position
			off.y = 0
			if off.length() < 9.0 and s.task.get("type", "") != "hunt":
				flee += off.normalized()
		if flee != Vector3.ZERO:
			d.target = d.position + flee.normalized() * 12.0
		d.wait -= hours
		var to: Vector3 = d.target - d.position
		to.y = 0
		if to.length() < 0.5:
			d.set_meta("moving", false)
			if d.wait <= 0.0:
				d.wait = rng.randf_range(0.3, 2.0)
				d.target = d.home + Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-10, 10))
				if not terrain.is_land(d.target.x, d.target.z):
					d.target = d.home
		else:
			d.set_meta("moving", true)
			var step := minf(to.length(), d.speed * hours * (2.5 if flee != Vector3.ZERO else 0.4))
			d.position += to.normalized() * step
			d.position.y = maxf(terrain.height_at(d.position.x, d.position.z), 0.0)
			d.rotation.y = atan2(to.x, to.z)


func _on_hour(h: int) -> void:
	_refresh_paths(h == 4)
	if autoplay and shots_dir != "":
		_maybe_shot(h)
	if h == 6:
		_morning_digest()
	if h == 18 and not Game.is_night():
		# remind once if nobody has firewood for the fires
		var fires := structures.filter(func(s): return s.kind == "fire" and s.built)
		if fires.size() > 0 and Game.stock.firewood == 0 and fires.all(func(f): return f.fuel < 2.0):
			Game.post("Dusk soon and there is no firewood. Woodcutters split logs into firewood at the stockpile.", "warn")
	if h == 11 and Game.raw_food() >= 6 and Game.ready_food() < settlers.size() * 2 and Game.stock.firewood == 0:
		var lit := structures.any(func(s): return s.kind == "fire" and s.built and s.fuel > 0.5)
		if not lit:
			Game.post("Raw food is piling up but nothing can be cooked: there is no firewood. Split some logs at the woodshed.", "warn")
	if Game.day == 3 and h == 8 and not events_done.has("letter"):
		events_done["letter"] = true
		_company_letter()
	if Game.day == 4 and h == 15 and not events_done.has("wanderer"):
		events_done["wanderer"] = true
		_wanderer()
	if Game.day >= 8 and (Game.day - 8) % 6 == 0 and h == 9 and not events_done.has("ship%d" % Game.day):
		events_done["ship%d" % Game.day] = true
		_company_ship_arrives()
	if company_ship and company_ship_in and Game.day == company_ship_day + 1 and h == 17:
		_company_ship_leaves()
	if Game.day == 10 and h == 11 and not events_done.has("scare"):
		events_done["scare"] = true
		_small_scare()
	if Game.day == 12 and h == 8 and not events_done.has("frost_warning"):
		events_done["frost_warning"] = true
		Game.post("The nights are turning sharp. First frost is two days away.", "warn")
	if Game.day == Game.FIRST_FROST_DAY and h == 6 and not events_done.has("frost"):
		events_done["frost"] = true
		_first_frost()


func _on_day_started(_d: int) -> void:
	_produce_goods()
	_forester_planting()
	_family_life()


func _produce_goods() -> void:
	## Hens lay, goats give milk, snares catch rabbits, berry fields and orchards fruit in season.
	var season := Game.season_index()
	for st in structures:
		if not st.built or st.goods_kind == "":
			continue
		st.age += 1.0
		var n := 0
		match st.kind:
			"coop":
				n = 4 if season < 3 else 1
				if season == 3:
					_feed_animals(st, 1)
			"goatpen":
				n = 3 if season < 3 else 1
				if season == 3:
					_feed_animals(st, 2)
			"snares":
				var near := trees.filter(func(t): return t.position.distance_to(st.position) < 14.0).size()
				var chance := 0.25 + minf(0.45, near * 0.04)
				if st.position.distance_to(stockpile.position) < 30.0:
					chance *= 0.4    # rabbits keep clear of camp
				n = (1 if rng.randf() < chance else 0) + (1 if rng.randf() < chance * 0.4 else 0)
				if season == 3:
					n = 1 if rng.randf() < 0.3 else 0
			"berryfield":
				if season == 1 or (season == 2 and Game.day_of_season() <= 2):
					n = 3
			"orchard":
				if st.age >= 10.0 and season == 2:
					n = 5
		st.goods = mini(st.goods + n, 12)
		st.update_goods()


var last_birth_day := -99


func _adults() -> Array:
	return settlers.filter(func(s): return not s.data.get("child", false))


func _family_life() -> void:
	## Couples form between happy adults. A birth needs a free bed and food above the winter goal,
	## and the colony sees at most one every five days. Children grow up in a year.
	for s in settlers.duplicate():
		if s.data.get("child", false):
			var age: int = Game.day - int(s.data["born"])
			s.set_child_scale(0.55 + 0.45 * clampf(age / 20.0, 0.0, 1.0))
			if age >= 20:
				s.data["child"] = false
				s.set_child_scale(1.0)
				s.set_main_job("")
				Game.post("%s is grown now, and joins the work of the colony as an adult." % s.data["name"], "good")
			elif age == 10:
				Game.post("%s is old enough to help with light chores: hauling, foraging and cooking." % s.data["name"], "info")
	# a birth that is due
	for s in settlers.duplicate():
		if s.data.has("due") and Game.day >= int(s.data["due"]):
			s.data.erase("due")
			_birth(s)
	# new couples
	var single := _adults().filter(func(s): return not s.data.has("partner") and s.mood() >= 60)
	for a in single:
		if a.data.has("partner"):
			continue
		for b in single:
			if b == a or b.data.has("partner") or bool(b.data.get("female", false)) == bool(a.data.get("female", false)):
				continue
			if rng.randf() < 0.25:
				a.data["partner"] = b.data["name"]
				b.data["partner"] = a.data["name"]
				a.add_thought("Fell for %s" % b.data["name"].split(" ")[0], 6, 72.0)
				b.add_thought("Fell for %s" % a.data["name"].split(" ")[0], 6, 72.0)
				Game.post("%s and %s have become a couple." % [a.data["name"], b.data["name"]], "good")
				break
	# a new pregnancy
	if Game.day - last_birth_day < 5 or settlers.any(func(s): return s.data.has("due")):
		return
	var beds := 0
	for st in structures:
		if st.built:
			beds += st.beds
	if beds <= settlers.size() or Game.stock.food < Game.food_goal():
		return
	for m in _adults():
		if not m.data.get("female", false) or not m.data.has("partner") or m.mood() < 60:
			continue
		if rng.randf() < 0.35:
			m.data["due"] = Game.day + 5
			last_birth_day = Game.day + 5
			Game.post("%s and %s are expecting a child, due in five days." % [m.data["name"], m.data["partner"]], "good")
			return


func _birth(mother: Node) -> void:
	var female := rng.randf() < 0.5
	var names: Array = Game.GIVEN_F if female else Game.GIVEN_M
	var used := settlers.map(func(s): return s.data["name"].split(" ")[0])
	var given: String = names[rng.randi() % names.size()]
	for k in 10:
		if not given in used:
			break
		given = names[rng.randi() % names.size()]
	var sur: String = mother.data["name"].split(" ")[1]
	var levels := {}
	for sk in Game.SKILLS:
		levels[sk] = rng.randi_range(1, 3)
	var skills := [Game.SKILLS[rng.randi() % Game.SKILLS.size()], Game.SKILLS[rng.randi() % Game.SKILLS.size()]]
	var d := {"name": "%s %s" % [given, sur], "skills": skills, "levels": levels, "xp": {},
		"trait": Game.TRAITS.keys()[rng.randi() % Game.TRAITS.size()], "skin": mother.data["skin"],
		"hair": mother.data["hair"], "height": mother.data["height"], "female": female,
		"child": true, "born": Game.day, "tool": 0.0}
	var baby := add_settler(d, mother.position + Vector3(0.8, 0, 0))
	baby.set_child_scale(0.55)
	mother.add_thought("A new baby", 12, 120.0)
	for s in settlers:
		if s != mother and s != baby:
			s.add_thought("A child was born in the colony", 4, 48.0)
	Game.post("%s has had a baby: %s. Welcome to the colony." % [mother.data["name"], d["name"]], "good")


func _feed_animals(st: Node, n: int) -> void:
	if Game.raw_food() >= n:
		Game.take_kind_from(n, false)
	else:
		Game.night_report.append("The %s went hungry: no raw food in store to feed them." % ("hens" if st.kind == "coop" else "goats"))
		st.goods = 0


func _forester_planting() -> void:
	for st in structures:
		if st.kind != "forester" or not st.built:
			continue
		var near := trees.filter(func(t): return t.position.distance_to(st.position) < 18.0)
		for t in near:
			t.set_meta("tended", true)
		var planned := near.filter(func(t): return t.planned).size()
		if near.size() >= 24 or planned >= 4:
			continue
		for k in 12:
			var a := rng.randf() * TAU
			var r := rng.randf_range(5.0, 16.0)
			var q := _ground(st.position + Vector3(cos(a) * r, 0, sin(a) * r))
			if not terrain.is_land(q.x, q.z) or terrain.in_stream(q.x, q.z) or terrain.slope_at(q.x, q.z) > 0.9:
				continue
			if trees.any(func(o): return Vector2(o.position.x - q.x, o.position.z - q.z).length() < 2.4):
				continue
			if structures.any(func(o): return _rect_of(o, o.position).grow(1.0).has_point(Vector2(q.x, q.z))):
				continue
			var t := plan_sapling(q, replant_species if replant_species != "" else ["birch", "oak", "pine"][rng.randi() % 3])
			t.set_meta("tended", true)
			planned += 1
			if planned >= 4:
				break


func _field_hazards() -> void:
	## Rich soil has a price: low fields by the stream flood in spring, very rich soil gets blight.
	for f in structures:
		if f.kind != "field" or not f.sown or f.ripe:
			continue
		if Game.season_index() == 0 and terrain.near_stream(f.position.x, f.position.z, 12.0) and rng.randf() < 0.2:
			f.growth *= 0.4
			f.update_crops()
			Game.night_report.append("The stream rose in the night and flooded the field. Much of the young crop is lost.")
		elif f.fertility > 1.2 and rng.randf() < 0.05:
			f.growth = maxf(0.05, f.growth - 0.3)
			f.update_crops()
			Game.night_report.append("Blight has got into the field on the rich bottom land. The farmers are cutting out the sick plants.")


func has_built(kind: String) -> int:
	return structures.filter(func(s): return s.kind == kind and s.built).size()


func meat_yield() -> int:
	return 8 if has_built("rack") > 0 else 6


func _spoilage() -> void:
	## Food left in the open stockpile slowly spoils outside winter; a warehouse keeps 120 safe.
	if Game.season_index() == 3:
		return
	var exposed: int = Game.stock.food - 120 * has_built("warehouse")
	if exposed <= 10:
		return
	var lost := int(floor(exposed * (0.05 if Game.season_index() == 1 else 0.03)))
	if lost > 0:
		Game.take_food(lost, "")
		Game.night_report.append("%d food spoiled in the open stockpile. A warehouse keeps up to 120 food safe." % lost)


func _morning_digest() -> void:
	for s in settlers:
		s.morning()
		if has_built("well") > 0:
			s.add_thought("Fresh water from the well", 3, 24.0)
	_field_hazards()
	_spoilage()
	_deer_regrow()
	var lines: Array = Game.night_report.duplicate()
	Game.night_report.clear()
	var fires := structures.filter(func(s): return s.kind == "fire" and s.built)
	if fires.size() == 0 and Game.day > 1:
		lines.append("There is no fire pit yet. Everyone slept in the cold dark.")
	for f in fires:
		if f.fuel <= 0.0:
			lines.append("The fire went out during the night. Keep firewood in the stockpile.")
			break
	var hungry := settlers.filter(func(s): return s.food < 0.3)
	if hungry.size() > 0 and Game.stock.food < hungry.size():
		lines.append("%d settlers woke up hungry and the stockpile is nearly bare." % hungry.size())
	var avg := 0
	for s in settlers:
		avg += s.mood()
	avg /= maxi(1, settlers.size())
	var head := "Morning, %s. Food %d, wood %d, firewood %d. Average mood %d." % [
		Game.date_string(), Game.stock.food, Game.stock.wood, Game.stock.firewood, avg]
	if lines.is_empty():
		lines.append("A quiet night. Nobody was cold or hungry.")
	if Game.day > 1:
		hud.show_digest(head, lines)
		if autoplay:
			print("DIGEST ", head, " | ", " / ".join(lines))


# ------------------------------------------------------------------ newcomers and the Company ship

var company_ship: Node3D
var company_ship_in := false
var company_ship_day := 0


func _waiting_roster() -> Array:
	var out := []
	for r in Game.roster:
		if not r in Game.chosen:
			out.append(r)
	return out


func add_settler(d: Dictionary, at: Vector3) -> Node:
	Game.chosen.append(d)
	var s := Settler.new()
	s.setup(self, d)
	s.position = _ground(at)
	add_child(s)
	settlers.append(s)
	return s


func _wanderer() -> void:
	var waiting := _waiting_roster()
	if waiting.is_empty():
		return
	var d: Dictionary = waiting[rng.randi_range(0, waiting.size() - 1)]
	# they walk in from the edge of the forest, upstream
	var at := Vector3(terrain.SIZE - 8.0, 0, terrain.stream_z[terrain.SIZE - 8] + 10.0)
	var s := add_settler(d, at)
	s.task = {"type": "goto", "pos": stockpile.position}
	Game.add_food("meat", 6)
	Game.post("A wanderer, %s, walked out of the forest upriver and asked to join you, bringing a haunch of venison. (%s, best at %s)" % [d["name"], d["trait"], " and ".join(d["skills"]).to_lower()], "good")


func _company_ship_arrives() -> void:
	if company_ship == null:
		company_ship = _build_ship()
		add_child(company_ship)
		var flag := M.part(M.box(Vector3(0.05, 1.2, 2.0)), Color(0.15, 0.3, 0.55), Vector3(-4.5, 9.2, 0), company_ship)
		flag.name = "flag"
	var L := terrain.landing
	var post := nearest_built("post", L)
	var anchor: Vector3 = Vector3(terrain.coast_x[clampi(int(post.position.z), 0, terrain.SIZE)] - 26.0, 0, post.position.z) if post else Vector3(L.x - 40, 0, L.z - 14)
	company_ship.position = anchor + Vector3(-90, 0, 0)
	company_ship.visible = true
	create_tween().tween_property(company_ship, "position", anchor, 6.0).set_ease(Tween.EASE_OUT)
	company_ship_in = true
	company_ship_day = Game.day
	var waiting := _waiting_roster()
	var names := []
	for i in mini(2, waiting.size()):
		var d: Dictionary = waiting[i]
		add_settler(d, L + Vector3(rng.randf_range(0, 3), 0, rng.randf_range(-3, 3)))
		names.append(d["name"])
	var msg := "The Company ship is in."
	if names.size() > 0:
		Game.add_food("stores", 14 * names.size())
		msg += " %s came ashore to join the colony, with %d of the Company's provisions." % [" and ".join(names), 14 * names.size()]
	if post:
		msg += " She stays until tomorrow evening: open the trading post to trade."
	else:
		msg += " Build a trading post near the shore and she will trade on her next call."
	Game.post(msg, "good")


func _company_ship_leaves() -> void:
	company_ship_in = false
	var tw := create_tween()
	tw.tween_property(company_ship, "position", company_ship.position + Vector3(-90, 0, 0), 6.0).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): company_ship.visible = false)
	Game.post("The Company ship has sailed. She'll be back in about six days.", "info")


const TRADES := [
	["Sell 4 furs for 2 sets of tools", {"furs": 4}, {"tools": 2}],
	["Sell 4 furs for 24 ship's stores", {"furs": 4}, {"food": 24}],
	["Sell 20 wood for 1 set of tools", {"wood": 20}, {"tools": 1}],
	["Sell 20 wood for 12 ship's stores", {"wood": 20}, {"food": 12}],
]


func trade(i: int) -> void:
	var t: Array = TRADES[i]
	for k in t[1]:
		Game.stock[k] -= t[1][k]
	for k in t[2]:
		if k == "food":
			Game.add_food("stores", t[2][k])
		else:
			Game.stock[k] = Game.stock.get(k, 0) + t[2][k]
	Game.stats["trades"] = Game.stats.get("trades", 0) + 1
	Game.post("Traded with the Company: %s." % t[0].to_lower(), "good")


func _company_letter() -> void:
	var text := "To the settlers at %s,\n\nThe ship that carried you is yours, as agreed: keep her at anchor, or draw her ashore and break her up for timber. The Company's own ship will call in early summer with more hands, and every few weeks after. Build a trading post near the shore and she will trade with you: tools and provisions for furs and timber.\n\nWinter on this coast is said to be hard. Lay in four months of food and firewood before the first frost.\n\nYour servant,\nThe Harbourmaster\n\n(Sealed orders, opened on the third morning as instructed.)" % Game.site["name"]
	hud.show_letter("A letter from the homeland", text)


func _small_scare() -> void:
	var pool := settlers.filter(func(s): return not s.sleeping)
	if pool.is_empty():
		return
	var s = pool[rng.randi_range(0, pool.size() - 1)]
	if Game.site["kind"] == "bay" or rng.randf() < 0.4:
		Game.post("A summer storm blows through. The fire is soaked and %s twisted an ankle running for cover." % s.data["name"], "warn")
		for f in structures:
			if f.kind == "fire":
				f.fuel = 0.0
		var exposed: int = Game.stock.firewood - 60 * has_built("woodshed")
		if exposed > 0:
			var lost := int(ceil(exposed * 0.3))
			Game.stock.firewood -= lost
			Game.post("The rain soaked %d firewood left in the open. A woodshed keeps 60 dry." % lost, "warn")
	else:
		Game.post("%s cut a hand badly. They will work at half speed for two days." % s.data["name"], "warn")
	s.injured_hours = 48.0
	s.add_thought("Injured", -6, 48.0)


func _deer_regrow() -> void:
	## Herds slowly recover when they're left alone: a fawn now and then.
	var alive := deer.filter(func(d): return d.alive)
	if alive.size() == 0 or alive.size() >= deer_cap:
		return
	if rng.randf() < 0.15:
		var mother: Node = alive[rng.randi() % alive.size()]
		_spawn_deer(mother.home + Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6)))


func huntable(d: Node) -> bool:
	## A deer may be hunted if it's inside a hunting ground and the herd round it stays above the limit.
	var zone := Vector3.INF
	for z in hunt_zones:
		if Vector2(d.position.x - z.x, d.position.z - z.z).length() < HUNT_R:
			zone = z
			break
	if zone == Vector3.INF:
		return false
	var near := deer.filter(func(o): return o.alive and Vector2(o.position.x - zone.x, o.position.z - zone.z).length() < 45.0).size()
	return near > Game.hunt_limit


func _first_frost() -> void:
	# potatoes still in the ground are hit hard by the first frost
	for f in structures:
		if f.kind == "field" and f.sown and f.crop == "potatoes":
			f.growth *= 0.4
			f.ripe = false
			f.update_crops()
			Game.post("The frost blackened the potato plants still in the ground.", "warn")
	var fg := Game.food_goal()
	var wg := Game.firewood_goal()
	var ok_food: bool = Game.stock.food >= fg
	var ok_wood: bool = Game.stock.firewood >= wg
	var cabins := structures.filter(func(s): return s.kind == "cabin" and s.built).size()
	var title := "First frost"
	var verdict: String
	if ok_food and ok_wood:
		verdict = "The colony is ready for winter."
	elif ok_food or ok_wood:
		verdict = "The colony is half ready. Winter will be hard."
	else:
		verdict = "The colony is not ready. Some may not see spring."
	var body := "%s\n\nFood: %d of %d needed\nFirewood: %d of %d needed\nCabins built: %d\nLand explored: %d%%\nDays survived: %d\n\nThis is the end of the prototype's first-30-minutes loop. You can keep playing to see what happens." % [
		verdict, Game.stock.food, fg, Game.stock.firewood, wg, cabins, explored_percent(), Game.day]
	hud.show_letter(title, body)
	if autoplay:
		print("FROST ", body.replace("\n", " | "))
		print("STATS ", Game.stats)
		get_tree().quit()


func explored_percent() -> int:
	var land := 0
	var seen := 0
	for z in range(0, Terrain.SIZE, 4):
		for x in range(0, Terrain.SIZE, 4):
			if x > terrain.coast_x[z]:
				land += 1
				if fog_img.get_pixel(x, z).r > 0.5:
					seen += 1
	return int(100.0 * seen / maxi(1, land))


func _update_lighting() -> void:
	var t := Game.time_of_day
	var day := Game.daylight()
	var ang := (t - 6.0) / 12.0 * PI    # sunrise at 6, set at 18-ish
	sun.rotation = Vector3(-clampf(sin(ang), 0.15, 1.0) * 1.1, -0.6 + (t - 12.0) * 0.08, 0)
	var dusk := clampf(1.0 - absf(t - 13.0) / 7.0, 0.0, 1.0)
	var warm := Color(1.0, 0.72, 0.48).lerp(Color(1.0, 0.96, 0.88), dusk)
	sun.light_color = warm.lerp(Color(0.55, 0.62, 0.9), 1.0 - day)
	sun.light_energy = lerpf(0.15, 0.8, day)
	env.ambient_light_energy = lerpf(0.25, 0.5, day)
	env.ambient_light_color = Color(0.4, 0.45, 0.7).lerp(Color(1, 1, 1), day)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if day < 0.5 else Environment.AMBIENT_SOURCE_SKY
	var sm: ProceduralSkyMaterial = env.sky.sky_material
	sm.sky_top_color = Color(0.06, 0.08, 0.18).lerp(Color(0.45, 0.6, 0.78), day)
	sm.sky_horizon_color = Color(0.15, 0.15, 0.25).lerp(Color(0.92, 0.8, 0.66).lerp(Color(0.85, 0.82, 0.72), dusk), day)
	env.fog_light_color = Color(0.12, 0.13, 0.2).lerp(Color(0.82, 0.78, 0.66), day)
	env.background_energy_multiplier = lerpf(0.4, 1.0, day)


func _update_visibility() -> void:
	for t in trees:
		t.visible = is_revealed(t.position)
	for b in bushes:
		b.visible = is_revealed(b.position)
	for d in deer:
		d.visible = is_revealed(d.position)
	for l in landmarks:
		var r := is_revealed(l.position)
		l.visible = r
		if r and not l.discovered:
			l.discovered = true
			_discover(l)
	for c in get_children():
		if c.has_meta("decor"):
			c.visible = is_revealed(c.position)


func _discover(l: Node) -> void:
	Game.post("Discovered: %s. %s" % [l.label, l.text], "good")
	match l.get_meta("type"):
		"oak":
			for s in settlers:
				s.add_thought("Heard about the Giant Oak", 4, 48.0)
		"salt":
			for k in 4:
				_spawn_deer(l.position + Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(-8, 8)))
		"wolf":
			for s in settlers:
				s.add_thought("Wolves are about", -3, 24.0)


# ------------------------------------------------------------------ comfort helpers

func nearest_lit_fire(p: Vector3) -> Node:
	var best: Node = null
	var bd := INF
	for st in structures:
		if st.kind == "fire" and st.is_lit():
			var d: float = st.global_position.distance_to(p)
			if d < bd:
				bd = d
				best = st
	return best


func ground_sleep_spot(s: Node) -> Vector3:
	var fire: Node = null
	for st in structures:
		if st.kind == "fire" and st.built:
			fire = st
			break
	var c: Vector3 = fire.global_position if fire else stockpile.global_position
	var i := settlers.find(s)
	var a := TAU * i / maxf(1.0, settlers.size())
	return _ground(c + Vector3(cos(a) * 3.0, 0, sin(a) * 3.0))


func structure_finished(st: Node) -> void:
	st.finish()
	if st.upgrade_of != null and is_instance_valid(st.upgrade_of):
		_finish_upgrade(st)
		return
	match st.kind:
		"tent":
			_assign_beds(st)
			Game.post("A tent is up.", "good")
			objectives["tent"] = true
		"fire":
			Game.post("The fire pit is ready. Settlers will keep it fed with firewood.", "good")
			st.fuel = 4.0
			objectives["fire"] = true
		"wreck":
			_ship_broken(st)
		"cabin":
			Game.post("The first log cabin is finished!", "good")
			objectives["cabin"] = true
			_cabin_dispute(st)
		"study":
			Game.post("The study is ready. Pick what to research in the Research tab.", "good")
		"workshop":
			Game.post("The workshop is ready. Settlers will make tools there when spares run low.", "good")
		"dock":
			Game.post("The fishing dock is finished. Hunters will fish from it when there's no game to chase.", "good")
		"hall":
			Game.post("The mess hall is open. People will take their meals there together.", "good")
		"church":
			Game.post("The church is finished. Every fifth day the settlers will gather for a service.", "good")
		"post":
			Game.post("The trading post is ready. When the Company ship calls, open the post to trade.", "good")
		"house":
			_assign_beds(st)
		"well":
			terrain.wells.append(Vector2(st.position.x, st.position.z))
			refresh_fertility()
			Game.post("The well is dug. Clean water lifts spirits, and the ground right around it grows a little better.", "good")


func can_upgrade(old: Node) -> String:
	## Empty string if the upgrade can start, otherwise why not.
	if not UPGRADES.has(old.kind) or not old.built:
		return "nothing to upgrade to"
	var nk: String = UPGRADES[old.kind]
	if not unlocked(nk):
		return needs_text(nk)
	for st in structures:
		if st.upgrade_of == old:
			return "already being upgraded"
	var probe := E.StructureObj.new()
	probe.setup(nk)
	probe.rotation.y = old.rotation.y
	var info := _placement(probe, old.position, old)
	probe.free()
	if not info["ok"]:
		return "no room: %s" % info["reason"]
	return ""


func start_upgrade(old: Node) -> void:
	var why := can_upgrade(old)
	if why != "":
		Game.post("Can't upgrade the %s: %s." % [old.label.to_lower(), why], "warn")
		return
	var nk: String = UPGRADES[old.kind]
	var st := E.StructureObj.new()
	st.setup(nk)
	st.rotation.y = old.rotation.y
	st.placed = true
	st.upgrade_of = old
	var info := _placement(st, old.position, old)
	st.position = Vector3(old.position.x, info["y"], old.position.z)
	add_child(st)
	structures.append(st)
	st.show_foundation(info["drop"])
	# you only pay the difference, and the old frame saves some work
	st.wood_needed = maxi(0, int(COSTS[nk]["wood"]) - int(COSTS.get(old.kind, {"wood": 0})["wood"]))
	st.work_needed *= 0.75
	st.set_build_fraction(0.0)
	old.visible = false    # the old one is taken down around them; they keep sleeping there
	Game.post("Upgrading the %s to a %s: %d wood. Its people keep their beds while the work goes on." % [old.label.to_lower(), st.label.to_lower(), st.wood_needed], "good")


func _finish_upgrade(st: Node) -> void:
	var old: Node = st.upgrade_of
	st.upgrade_of = null
	for s in old.owners:
		s.bed = st
		st.owners.append(s)
	old.owners.clear()
	structures.erase(old)
	if selected == old:
		select(st)
	old.queue_free()
	_assign_beds(st)
	Game.post("The %s is finished. %s" % [st.label.to_lower(), "Room for %d now." % st.beds], "good")
	if st.kind == "cabin":
		objectives["cabin"] = true


func actions_for(o: Node) -> Array:
	## Buttons shown in the inspector: [label, callable, enabled, tooltip].
	var out := []
	if o == null or not is_instance_valid(o) or not (o is E.StructureObj):
		return out
	if UPGRADES.has(o.kind) and o.built:
		var nk: String = UPGRADES[o.kind]
		var why := can_upgrade(o)
		var diff := maxi(0, int(COSTS[nk]["wood"]) - int(COSTS.get(o.kind, {"wood": 0})["wood"]))
		out.append(["Upgrade to %s (%d wood)" % [{"cabin": "log cabin", "house": "timber house"}[nk], diff], func(): start_upgrade(o), why == "", why if why != "" else "Built around the old one; its people keep their beds."])
	if o.kind == "field" and not o.sown:
		for c in Game.CROPS:
			var cr: Dictionary = Game.CROPS[c]
			var ok := Game.tech_done(cr["tech"])
			out.append([cr["name"], set_field_crop.bind(o, c), ok and o.crop != c, cr["note"] if ok else "Needs research: %s" % Game.TECHS[cr["tech"]]["name"]])
	elif o.kind == "field":
		# a crop is in the ground: choose what follows it, or dig it up and lose it
		for c in Game.CROPS:
			var cr: Dictionary = Game.CROPS[c]
			var ok := Game.tech_done(cr["tech"])
			var cur: String = o.next_crop if o.next_crop != "" else o.crop
			out.append(["Next: %s" % cr["name"], set_next_crop.bind(o, c), ok and cur != c, ("Sow %s after this harvest. %s" % [cr["name"].to_lower(), cr["note"]]) if ok else "Needs research: %s" % Game.TECHS[cr["tech"]]["name"]])
		out.append(["Dig it up now", dig_up_field.bind(o), true, "Clears the field so it can be sown again straight away. The %s in the ground is lost." % Game.CROPS[o.crop]["name"].to_lower()])
	if o.kind == "post" and o.built:
		for i in TRADES.size():
			var t: Array = TRADES[i]
			var can := company_ship_in
			for k in t[1]:
				can = can and Game.stock.get(k, 0) >= t[1][k]
			out.append([t[0], trade.bind(i), can, "Only while the Company ship is in." if not company_ship_in else ("" if can else "Not enough to sell.")])
	if o.kind not in ["wreck", "stockpile"] and o.upgrade_of == null:
		if o.dismantle:
			out.append(["Keep it (cancel dismantling)", func(): o.dismantle = false; o.dismantle_progress = 0.0; o.set_dismantle_marker(false), true, "Stop taking it down."])
		elif o.built:
			var back := dismantle_refund(o)
			out.append(["Dismantle (+%d wood)" % back if back > 0 else "Dismantle", func(): o.dismantle = true; o.set_dismantle_marker(true), true,
				"A builder takes it down and you get back about half the wood it cost. Anyone sleeping here loses their bed." if o.kind != "field" else "Turns the field back into open ground."])
		else:
			out.append(["Cancel (+%d wood back)" % o.wood_delivered if o.wood_delivered > 0 else "Cancel", cancel_structure.bind(o), true, "Remove the plan. Wood already carried there goes back to the stockpile."])
	return out


func set_field_crop(f: Node, c: String) -> void:
	f.crop = c
	f.update_crops()


func set_next_crop(f: Node, c: String) -> void:
	f.next_crop = "" if c == f.crop else c
	Game.post("After this harvest the field will be sown with %s." % Game.CROPS[c]["name"].to_lower(), "info")


func dig_up_field(f: Node) -> void:
	f.sown = false
	f.ripe = false
	f.growth = 0.0
	f.sow_progress = 0.0
	if f.next_crop != "":
		f.crop = f.next_crop
		f.next_crop = ""
	f.update_crops()
	Game.post("The field is dug over and ready to sow %s." % Game.CROPS[f.crop]["name"].to_lower(), "info")


func dismantle_refund(o: Node) -> int:
	return int(floor(float(COSTS.get(o.kind, {"wood": 0})["wood"]) * 0.5))


func cancel_structure(o: Node) -> void:
	if o.wood_delivered > 0:
		var it := spawn_item("log", o.position)
		it.amount = o.wood_delivered
	_remove_structure(o)


func finish_dismantle(o: Node) -> void:
	var n := dismantle_refund(o)
	var left := n
	while left > 0:
		var it := spawn_item("log", o.position + Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-1.5, 1.5)))
		it.amount = mini(4, left)
		left -= it.amount
	Game.post("The %s is taken down%s." % [o.label.to_lower(), ": %d wood to haul back" % n if n > 0 else ""], "info")
	_remove_structure(o)


func _remove_structure(o: Node) -> void:
	for s in settlers:
		if s.bed == o:
			s.bed = null
		if s.task.get("target") == o:
			s.task = {}
	if o.kind == "well":
		terrain.wells.erase(Vector2(o.position.x, o.position.z))
		refresh_fertility()
	structures.erase(o)
	if selected == o:
		select(null)
	o.queue_free()


func refresh_fertility() -> void:
	terrain_mat.set_shader_parameter("fert_tex", ImageTexture.create_from_image(terrain.fertility_image()))
	for f in structures:
		if f.kind == "field":
			f.fertility = field_fertility(f)


func _assign_beds(st: Node) -> void:
	for s in settlers:
		if st.owners.size() >= st.beds:
			break
		if s.bed == null:
			s.bed = st
			st.owners.append(s)


func _cabin_dispute(cabin: Node) -> void:
	var candidates := settlers.filter(func(s): return s.bed == null or s.bed.kind == "tent")
	if candidates.size() < 2:
		_assign_beds(cabin)
		return
	candidates.shuffle()
	var a = candidates[0]
	var b = candidates[1]
	if autoplay:
		_settle_cabin(cabin, a, b, false)
		return
	hud.show_choice("Who gets the cabin?",
		"%s and %s both want a bed in the new cabin, and there is a quarrel. The cabin sleeps %d.\n\nYou can let them settle it between themselves, or step in and assign it. Stepping in works, but whoever loses out will resent being overruled." % [a.data["name"], b.data["name"], cabin.beds],
		["Let them sort it out", "Give it to %s" % a.data["name"].split(" ")[0], "Give it to %s" % b.data["name"].split(" ")[0]],
		func(i):
			if i == 0:
				_settle_cabin(cabin, a, b, false)
			elif i == 1:
				_settle_cabin(cabin, a, b, true)
			else:
				_settle_cabin(cabin, b, a, true))


func _settle_cabin(cabin: Node, winner: Node, loser: Node, ordered: bool) -> void:
	if not ordered and rng.randf() < 0.5:
		var t = winner
		winner = loser
		loser = t
	for s in [winner]:
		if s.bed:
			s.bed.owners.erase(s)
		s.bed = cabin
		cabin.owners.append(s)
	if ordered:
		loser.add_thought("Overruled about the cabin", -10, 72.0)
		Game.post("You gave the cabin to %s. %s resents being overruled." % [winner.data["name"], loser.data["name"]], "warn")
	else:
		loser.add_thought("Lost the cabin quarrel", -5, 36.0)
		Game.post("%s won the cabin quarrel. %s grumbles but accepts it." % [winner.data["name"], loser.data["name"]])
	# fill the remaining beds quietly, then hand freed tent beds to anyone sleeping rough
	for s in settlers:
		if cabin.owners.size() >= cabin.beds:
			break
		if s != loser and (s.bed == null or s.bed.kind == "tent") and s not in cabin.owners:
			if s.bed:
				s.bed.owners.erase(s)
			s.bed = cabin
			cabin.owners.append(s)
	for st in structures:
		if st.kind == "tent" and st.built:
			_assign_beds(st)


func fell_tree(t: Node) -> void:
	t.felled = true
	t.set_marked(false)
	trees.erase(t)
	var dir := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	var tw := create_tween()
	tw.tween_property(t, "rotation", Vector3(dir.z * 1.5, t.rotation.y, -dir.x * 1.5), 0.6).set_ease(Tween.EASE_IN)
	tw.tween_callback(t.queue_free)
	for i in t.logs:
		var it := spawn_item("log", t.position + dir * (1.0 + i * 1.1) + Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)))
		it.rotation.y = atan2(dir.x, dir.z)


func kill_deer(d: Node, hunter: Node) -> void:
	d.alive = false
	d.rotation.z = PI / 2
	d.position.y += 0.3
	Game.post("%s brought down a deer." % hunter.data["name"], "good")


func scare_deer(d: Node) -> void:
	d.home = d.position + (d.position - stockpile.position).normalized() * 25.0
	d.target = d.home
	if not terrain.is_land(d.home.x, d.home.z):
		d.home = d.position
	if d.reserved_by:
		d.reserved_by = null


func remove_deer(d: Node) -> void:
	deer.erase(d)
	d.queue_free()


func crop_soil(f: Node) -> float:
	## How much the soil helps this crop: potatoes shrug off poor ground, cabbage needs rich.
	var cr: Dictionary = Game.CROPS[f.crop]
	return maxf(0.2, 1.0 + (f.fertility + f.soil_bonus - 1.0) * float(cr["soil"]))


func harvest_field(f: Node, farmer: Node = null) -> void:
	var skill: float = 0.7 + (farmer.level("Farming") * 0.03 if farmer else 0.3)
	var cr: Dictionary = Game.CROPS[f.crop]
	var n := maxi(1, int(round(4.8 * f.area_factor() * crop_soil(f) * skill * float(cr["yield"]))))
	for i in n:
		var it := spawn_item("grain", f.position + Vector3(rng.randf_range(-0.4, 0.4) * f.footprint.x, 0, rng.randf_range(-0.4, 0.4) * f.footprint.y))
		it.set_crop(f.crop)
	if f.crop == "beans":
		f.soil_bonus = minf(0.3, f.soil_bonus + 0.15)
	else:
		f.soil_bonus = 0.0
	f.sown = false
	f.ripe = false
	f.growth = 0.0
	f.sow_progress = 0.0
	if f.next_crop != "":
		f.crop = f.next_crop
		f.next_crop = ""
	f.update_crops()
	Game.post("Harvest in: %d loads of %s%s." % [n, cr["name"].to_lower(), ". Beans leave the soil richer for the next crop" if f.crop == "beans" else ""], "good")
	objectives["harvest"] = true


# ------------------------------------------------------------------ job board

func deck_at(p: Vector3) -> float:
	## Height of a dock's planks under this point, so people walk on the pier, not the sea bed.
	for st in structures:
		if st.kind == "dock" and st.built:
			var l: Vector3 = st.global_transform.affine_inverse() * p
			if absf(l.x) < 1.3 and absf(l.z) < 4.5:
				return st.position.y + 0.8
	return -INF


func find_task(s: Node) -> Dictionary:
	if s.data.get("child", false):
		var age: int = Game.day - int(s.data["born"])
		if age < 10:
			return {"type": "play", "pos": _ground(stockpile.position + Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-10, 10)))}
		for wt in ["Haul", "Cook", "Forage"]:
			var t := _task_for(s, wt)
			if not t.is_empty():
				return t
		return {"type": "play", "pos": _ground(stockpile.position + Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-10, 10)))}
	# the service: every fifth morning everyone goes to church
	if Game.day % 5 == 0 and Game.time_of_day >= 9.0 and Game.time_of_day < 11.0 and int(s.data.get("worshipped", -1)) != Game.day:
		var ch := nearest_built("church", s.position)
		if ch:
			return {"type": "worship", "target": ch}
	# worn-out tools get replaced from the store first
	if not s.has_tools() and Game.stock.get("tools", 0) > 0:
		return {"type": "get_tool"}
	# on cold days, homes with people in them need firewood for the stove
	if s.priorities["Haul"] > 0 and Game.stock.firewood > 0 and Game.temperature() < 8.0 and Game.time_of_day >= 14.0:
		for st in structures:
			if st.kind in ["cabin", "house"] and st.built and st.owners.size() > 0 and st.house_fuel < 3.0 and st.reserved_by == null:
				return _reserve(s, st, "stoke")
	# fires come first in the evening
	if s.priorities["Haul"] > 0 and Game.stock.firewood > 0 and (Game.time_of_day >= 15.0 or Game.is_night()):
		for st in structures:
			if st.kind == "fire" and st.built and st.fuel < 7.0 and st.reserved_by == null:
				st.reserved_by = s
				return {"type": "fuel", "target": st}
	for p in [1, 2, 3, 4]:
		var options := []
		for wt in s.priorities:
			if s.priorities[wt] == p:
				options.append(wt)
		# within a priority level: skilled work first, then by a fixed order
		options.sort_custom(func(a, b): return _work_rank(s, a) < _work_rank(s, b))
		for wt in options:
			var t := _task_for(s, wt)
			if not t.is_empty():
				return t
	return {}


func _work_rank(s: Node, wt: String) -> int:
	var order := ["Build", "Farm", "Cook", "Craft", "Haul", "Chop", "Hunt", "Fish", "Forage", "Research", "Scout"]
	var r := order.find(wt)
	if Settler.WORK_SKILL.has(wt) and s.has_skill(Settler.WORK_SKILL[wt]):
		r -= 10
	return r


func _nearest(list: Array, p: Vector3, pred: Callable) -> Node:
	var best: Node = null
	var bd := INF
	for o in list:
		if not is_instance_valid(o) or o.reserved_by != null:
			continue
		if not pred.call(o):
			continue
		var d: float = o.position.distance_squared_to(p)
		if d < bd:
			bd = d
			best = o
	return best


func _reserve(s: Node, o: Node, type: String) -> Dictionary:
	o.reserved_by = s
	return {"type": type, "target": o}


func _task_for(s: Node, wt: String) -> Dictionary:
	match wt:
		"Haul":
			var it := _nearest(items, s.position, func(o): return is_revealed(o.position))
			if it:
				return _reserve(s, it, "haul")
		"Build":
			for st in structures:
				if st.dismantle and st.reserved_by == null:
					return _reserve(s, st, "dismantle")
			for st in structures:
				if st.built or st.kind in ["stockpile", "field"]:
					continue
				var pending: int = st.wood_needed - st.wood_delivered - st.get_meta("incoming", 0)
				if pending > 0 and Game.stock.wood > 0:
					return {"type": "deliver", "target": st}
				if st.wood_delivered >= st.wood_needed and st.reserved_by == null and trees_blocking(st) == 0:
					return _reserve(s, st, "build")
				# builders clear the site themselves rather than wait for a woodcutter
				var blocker := _blocking_tree(st, s)
				if blocker:
					return _reserve(s, blocker, "chop")
		"Chop":
			# splitting firewood comes first when the woodpile is low
			var wood_reserved := 0
			for st in structures:
				if not st.built:
					wood_reserved += st.wood_needed - st.wood_delivered
			var splitters := settlers.filter(func(o): return o.task.get("type", "") == "split").size()
			var can_split: bool = Game.stock.wood > wood_reserved and Game.stock.firewood < Game.firewood_target and splitters < 2
			if can_split and Game.stock.firewood < 20:
				return {"type": "split"}
			var t := _nearest(trees, s.position, func(o): return o.marked and o.grown() and is_revealed(o.position))
			if t:
				return _reserve(s, t, "chop")
			var sp := _nearest(trees, s.position, func(o): return o.planned)
			if sp:
				return _reserve(s, sp, "plant")
			if can_split:
				return {"type": "split"}
		"Cook":
			var cooked: int = Game.food_kinds.get("meals", 0) + Game.food_kinds.get("stew", 0)
			if Game.raw_food() >= 4 and cooked < settlers.size() * 3:
				var kit := _nearest(structures, s.position, func(o): return o.kind == "kitchen" and o.built)
				if kit and Game.stock.firewood > 0:
					return _reserve(s, kit, "cook")
				var fire := _nearest(structures, s.position, func(o): return o.kind == "fire" and o.built)
				if fire and (fire.fuel > 0.0 or Game.stock.firewood > 0):
					return _reserve(s, fire, "cook")
		"Research":
			if Game.research["current"] != "":
				var wb := _nearest(structures, s.position, func(o): return o.kind == "study" and o.built)
				if wb:
					return _reserve(s, wb, "research")
		"Forage":
			# only bushes you have marked with a Harvest zone
			var b := _nearest(bushes, s.position, func(o): return o.marked and o.berries > 0)
			if b:
				return _reserve(s, b, "forage")
			# with woodland lore: mushrooms, nuts and herbs under the trees, spring to autumn
			if Game.tech_done("woodlore") and Game.season_index() <= 2 and Game.stock.food < Game.fish_until:
				var wood_t := _nearest(trees, s.position + Vector3(rng.randf_range(-20, 20), 0, rng.randf_range(-20, 20)), func(o): return o.grown() and is_revealed(o.position) and int(o.get_meta("foraged", -9)) < Game.day - 3 and o.position.distance_to(stockpile.position) > 20.0)
				if wood_t:
					return _reserve(s, wood_t, "forage_wood")
		"Hunt":
			var sn := _nearest(structures, s.position, func(o): return o.built and o.kind == "snares" and o.goods > 0)
			if sn:
				return _reserve(s, sn, "collect")
			# only in hunting grounds you have painted, and never below the herd limit
			var d := _nearest(deer, s.position, func(o): return o.alive and is_revealed(o.position) and huntable(o))
			if d:
				return _reserve(s, d, "hunt")
		"Fish":
			# fishing stops once the store holds as much food as you asked for (Zones tab)
			if Game.stock.food < Game.fish_until:
				var dk := _nearest(structures, s.position, func(o): return o.kind == "dock" and o.built)
				if dk:
					return _reserve(s, dk, "fish")
		"Craft":
			if Game.stock.get("tools", 0) < Game.tools_target and Game.stock.wood >= 2:
				var ws := _nearest(structures, s.position, func(o): return o.kind == "workshop" and o.built)
				if ws:
					return _reserve(s, ws, "craft")
		"Farm":
			var g := _nearest(structures, s.position, func(o): return o.built and o.goods >= 3 and o.kind in ["coop", "goatpen", "berryfield", "orchard"])
			if g:
				return _reserve(s, g, "collect")
			for st in structures:
				# crops only go in during spring and summer; ripe ones are brought in any time
				if st.kind == "field" and st.reserved_by == null and ((not st.sown and Game.season_index() <= 1) or st.ripe):
					return _reserve(s, st, "harvest" if st.ripe else "sow")
		"Scout":
			var p := _frontier_point(s)
			if p != Vector3.INF:
				return {"type": "scout", "pos": p}
	return {}


func _frontier_point(s: Node) -> Vector3:
	# a point just beyond the revealed area, preferring ones near the scout and away from other scouts
	var best := Vector3.INF
	var bscore := INF
	for i in 50:
		var x := rng.randf_range(6, Terrain.SIZE - 6)
		var z := rng.randf_range(6, Terrain.SIZE - 6)
		if not terrain.is_land(x, z) or fog_img.get_pixel(int(x), int(z)).r > 0.3:
			continue
		var p := Vector3(x, 0, z)
		var d := Vector2(x - s.position.x, z - s.position.z).length()
		var score := d
		for o in settlers:
			if o != s and o.task.get("type", "") == "scout":
				if Vector2(x - o.task["pos"].x, z - o.task["pos"].z).length() < 30.0:
					score += 60.0
		if score < bscore:
			bscore = score
			best = p
	return best


# ------------------------------------------------------------------ player tools

var soil_overlay := false


func toggle_soil(on: Variant = null) -> void:
	soil_overlay = (not soil_overlay) if on == null else bool(on)
	_apply_soil()


func _apply_soil() -> void:
	terrain_mat.set_shader_parameter("fert_show", 1.0 if (soil_overlay or tool == "field") else 0.0)


func set_tool(t: String) -> void:
	tool = t
	_apply_zone_overlay()
	field_drag_from = Vector3.INF
	_apply_soil()
	if ghost:
		ghost.queue_free()
		ghost = null
	brush_ring.visible = t in PAINT_TOOLS
	if COSTS.has(t):
		ghost = E.StructureObj.new()
		ghost.setup(t)
		add_child(ghost)


func _unhandled_input(event: InputEvent) -> void:
	if cam.handle_input(event):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				Game.toggle_pause()
			KEY_1, KEY_2, KEY_3, KEY_4:
				Game.set_speed(event.keycode - KEY_0)
			KEY_ESCAPE:
				set_tool("")
				select(null)
			KEY_F:
				if selected and selected.get_script() == Settler:
					cam.follow = selected
			KEY_P:
				hud.toggle_priorities()
			KEY_R:
				if ghost:
					ghost.rotation.y += PI / 2
					ghost.set_meta("turned", true)
	if event is InputEventMouseMotion:
		var hit = _mouse_ground(event.position)
		if hit != null:
			if ghost:
				if ghost.kind == "dock" and not ghost.has_meta("turned"):
					ghost.rotation.y = -PI / 2    # reaching out to sea, which lies west
				elif not ghost.has_meta("turned") and ghost.kind not in ["field", "fire"]:
					# doors face the camera by default, so you see the front of what you build
					var to_cam: Vector3 = cam.cam.global_position - hit
					ghost.rotation.y = snappedf(atan2(to_cam.x, to_cam.z), PI / 2)
				var at: Vector3 = hit
				if ghost.kind == "field" and field_drag_from != Vector3.INF and Vector2(hit.x - field_drag_from.x, hit.z - field_drag_from.z).length() > 2.5:
					# drag out a field from the corner you pressed on
					var fs := Vector2(clampf(snappedf(absf(hit.x - field_drag_from.x), 1.0), 4.0, 24.0), clampf(snappedf(absf(hit.z - field_drag_from.z), 1.0), 4.0, 24.0))
					if fs != ghost.footprint:
						ghost.set_field_size(fs)
					at = field_drag_from + Vector3(signf(hit.x - field_drag_from.x) * fs.x * 0.5, 0, signf(hit.z - field_drag_from.z) * fs.y * 0.5)
					at.y = terrain.height_at(at.x, at.z)
				var info := _placement(ghost, at)
				ghost.position = Vector3(at.x, info["y"], at.z)
				ghost.visible = true
				ghost.show_foundation(info["drop"])
				ghost.set_ghost_ok(info["ok"])
				ghost_info = info
			brush_ring.position = hit + Vector3(0, 0.3, 0)
			if painting:
				_paint_chop(hit)
		hud.hover_text(_hover_desc(event.position))
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			painting = false
			if ghost and ghost.kind == "field" and field_drag_from != Vector3.INF:
				field_drag_from = Vector3.INF
				var info := _placement(ghost, ghost.position)
				if info["ok"]:
					_place_structure("field", ghost.position, 0.0, ghost.footprint)
					if not event.shift_pressed:
						set_tool("")
				else:
					Game.post("Can't make a field there: %s." % info["reason"], "warn")
				if ghost:
					ghost.set_field_size(Vector2(8, 8))
			return
		var hit = _mouse_ground(event.position)
		if ghost and ghost.kind == "field" and hit != null:
			field_drag_from = hit
			return
		if tool in PAINT_TOOLS:
			painting = true
			if hit != null:
				_paint_chop(hit)
			return
		if ghost and hit != null:
			var info := _placement(ghost, hit)
			if info["ok"]:
				_place_structure(tool, hit, ghost.rotation.y)
				if not event.shift_pressed:
					set_tool("")
			else:
				Game.post("Can't build there: %s." % info["reason"], "warn")
			return
		select(_pick(event.position))
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		if tool != "":
			set_tool("")
			return
		if selected and selected.get_script() == Settler:
			_direct_order(selected, event.position)


func _mouse_ground(sp: Vector2) -> Variant:
	var c := cam.cam
	return terrain.ray_pick(c.project_ray_origin(sp), c.project_ray_normal(sp))


const MAX_DROP := {"field": 1.6, "fire": 0.8, "cemetery": 0.8, "snares": 3.0, "berryfield": 1.2, "orchard": 2.0}   # metres of fall across the footprint; buildings default below
const MAX_DROP_BUILDING := 2.2


func _flat_spot(c: Vector3, fp: Vector2, radius: float) -> Vector4:
	## The flattest dry spot near c for a footprint; returns (x, top height, z, fall).
	var best := Vector4(c.x, terrain.height_at(c.x, c.z), c.z, INF)
	for ring in range(0, int(radius) + 1, 2):
		for k in maxi(1, ring * 3):
			var a := TAU * k / maxf(1.0, ring * 3.0)
			var x := c.x + cos(a) * ring
			var z := c.z + sin(a) * ring
			var hmin := INF
			var hmax := -INF
			var dry := true
			for i in 4:
				for j in 4:
					var px := x - fp.x * 0.5 + fp.x * i / 3.0
					var pz := z - fp.y * 0.5 + fp.y * j / 3.0
					if not terrain.is_land(px, pz) or terrain.in_stream(px, pz):
						dry = false
					var h := terrain.height_at(px, pz)
					hmin = minf(hmin, h)
					hmax = maxf(hmax, h)
			if dry and hmax - hmin < best.w - 0.05:
				best = Vector4(x, hmax, z, hmax - hmin)
	return best


func _rect_of(st: Node, p: Vector3) -> Rect2:
	var fp: Vector2 = st.footprint
	if int(round(st.rotation.y / (PI / 2))) % 2 != 0:
		fp = Vector2(fp.y, fp.x)
	return Rect2(p.x - fp.x * 0.5, p.z - fp.y * 0.5, fp.x, fp.y)


func _placement(st: Node, p: Vector3, ignore: Node = null) -> Dictionary:
	## Buildings stay level: they sit at the footprint's highest point on a foundation that
	## reaches down to the lowest. Past the slope limit they can't be placed at all.
	var r := _rect_of(st, p)
	var out := {"ok": false, "reason": "", "y": p.y, "drop": 0.0, "trees": 0}
	if not is_revealed(p):
		out["reason"] = "that land hasn't been explored yet"
		return out
	if st.kind == "dock":
		return _dock_placement(st, p)
	if st.kind == "post":
		var cx: float = terrain.coast_x[clampi(int(p.z), 0, terrain.SIZE)]
		if p.x - cx > 30.0:
			out["reason"] = "the trading post must stand near the shore (within 30 m) for the ship to put in"
			return out
	var hmin := INF
	var hmax := -INF
	for i in 4:
		for j in 4:
			var x := r.position.x + r.size.x * i / 3.0
			var z := r.position.y + r.size.y * j / 3.0
			if not terrain.is_land(x, z):
				out["reason"] = "too close to the water"
				return out
			if terrain.in_stream(x, z):
				out["reason"] = "it would sit in the stream"
				return out
			var h := terrain.height_at(x, z)
			hmin = minf(hmin, h)
			hmax = maxf(hmax, h)
	var drop := hmax - hmin
	out["drop"] = drop
	out["y"] = hmax if st.kind not in ["field", "cemetery", "snares", "berryfield", "orchard"] else terrain.height_at(p.x, p.z)
	if drop > MAX_DROP.get(st.kind, MAX_DROP_BUILDING):
		out["reason"] = "too steep (%.1f m of fall, the limit is %.1f m)" % [drop, MAX_DROP.get(st.kind, MAX_DROP_BUILDING)]
		return out
	for o in structures:
		if o == st or o == ignore:
			continue
		if _rect_of(o, o.position).grow(0.4).intersects(r):
			out["reason"] = "it overlaps the %s" % o.label.to_lower()
			return out
	for tr in trees:
		if r.grow(0.3).has_point(Vector2(tr.position.x, tr.position.z)):
			out["trees"] += 1
	out["ok"] = true
	return out


func _dock_placement(st: Node, p: Vector3) -> Dictionary:
	## A dock's back end stands on the beach and its front reaches out over the sea.
	var out := {"ok": false, "reason": "", "y": 0.0, "drop": 0.0, "trees": 0}
	var back: Vector3 = p + Vector3(0, 0, -3.8).rotated(Vector3.UP, st.rotation.y)
	var front: Vector3 = p + Vector3(0, 0, 4.0).rotated(Vector3.UP, st.rotation.y)
	if not is_revealed(back):
		out["reason"] = "that shore hasn't been explored yet"
		return out
	if not terrain.is_land(back.x, back.z):
		out["reason"] = "the land end must sit on the beach (turn it with R)"
		return out
	if terrain.height_at(front.x, front.z) > -0.4:
		out["reason"] = "the far end must reach out into deep enough water (turn it with R)"
		return out
	var hb := terrain.height_at(back.x, back.z)
	if hb > 1.6:
		out["reason"] = "the shore here is too high above the water"
		return out
	for o in structures:
		if o != st and _rect_of(o, o.position).grow(0.4).intersects(_rect_of(st, p)):
			out["reason"] = "it overlaps the %s" % o.label.to_lower()
			return out
	out["y"] = maxf(hb - 0.75, 0.0)
	out["ok"] = true
	return out


func _place_structure(t: String, p: Vector3, rot := 0.0, fsize := Vector2.ZERO) -> Node:
	var st := E.StructureObj.new()
	st.setup(t)
	if t == "field" and fsize != Vector2.ZERO:
		st.set_field_size(fsize)
	st.rotation.y = rot if t != "field" else 0.0
	st.placed = true
	var info := _placement(st, p)
	st.position = Vector3(p.x, info["y"], p.z)
	add_child(st)
	structures.append(st)
	st.show_foundation(info["drop"])
	st.set_build_fraction(0.0)
	if t not in ["field", "fire", "stockpile"]:
		st.work_needed += info["drop"] * 1.5    # deeper foundations take longer
	if t == "field":
		st.crop = field_crop
		_fit_field(st)
	if t in ["cabin", "house", "warehouse", "woodshed", "study", "hall", "church", "post", "kitchen", "forester", "coop"]:
		var dp: Vector3 = st.door_point()
		st.add_stairs(st.position.y - terrain.height_at(dp.x, dp.z))
	# trees in the way are cut first; building waits for them
	# young saplings are simply dug up; grown trees get the axe mark straight away
	var r := _rect_of(st, st.position).grow(0.3)
	for tr in trees.duplicate():
		if r.has_point(Vector2(tr.position.x, tr.position.z)):
			if tr.grown():
				tr.set_marked(true)
				tr.visible = true
			else:
				trees.erase(tr)
				tr.queue_free()
	return st


func _blocking_tree(st: Node, s: Node) -> Node:
	var r := _rect_of(st, st.position).grow(0.3)
	var best: Node = null
	for tr in trees:
		if tr.reserved_by == null and tr.grown() and r.has_point(Vector2(tr.position.x, tr.position.z)):
			if best == null or tr.position.distance_to(s.position) < best.position.distance_to(s.position):
				best = tr
	return best


func trees_blocking(st: Node) -> int:
	var r := _rect_of(st, st.position).grow(0.3)
	var n := 0
	for tr in trees:
		if r.has_point(Vector2(tr.position.x, tr.position.z)):
			n += 1
	return n


func _fit_field(f: Node) -> void:
	## Lay the field's soil and crop rows over the ground instead of a flat slab.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = f.footprint.x * 0.5
	var hz: float = f.footprint.y * 0.5
	var n := 8
	for i in n:
		for j in n:
			var quad := []
			for c in [Vector2(i, j), Vector2(i + 1, j), Vector2(i, j + 1), Vector2(i + 1, j + 1)]:
				var lx: float = -hw + c.x * f.footprint.x / n
				var lz: float = -hz + c.y * f.footprint.y / n
				var y: float = terrain.height_at(f.position.x + lx, f.position.z + lz) - f.position.y + 0.06
				quad.append(Vector3(lx, y, lz))
			for k in [0, 1, 2, 1, 3, 2]:
				st.add_vertex(quad[k])
	st.generate_normals()
	var soil: MeshInstance3D = f.built_parts[0]
	soil.mesh = st.commit()
	for c in f.crop_parts:
		c.set_meta("ground_y", terrain.height_at(f.position.x + c.position.x, f.position.z + c.position.z) - f.position.y + 0.06)
		c.position.y = c.get_meta("ground_y")
	f.fertility = field_fertility(f)


func field_fertility(f: Node) -> float:
	var total := 0.0
	var n := 0
	for i in 5:
		for j in 5:
			total += terrain.fertility(f.position.x + (i / 4.0 - 0.5) * (f.footprint.x - 1.0), f.position.z + (j / 4.0 - 0.5) * (f.footprint.y - 1.0))
			n += 1
	return total / n


const PAINT_TOOLS := ["chop", "unchop", "harvest", "replant", "hunt", "clear"]


func add_hunt_zone(p: Vector3) -> void:
	for z in hunt_zones:
		if Vector2(z.x - p.x, z.z - p.z).length() < HUNT_R * 0.8:
			return
	hunt_zones.append(Vector3(p.x, 0, p.z))
	# a ring of stakes with a bow on a post marks the hunting ground
	var m := Node3D.new()
	m.position = Vector3(p.x, terrain.height_at(p.x, p.z), p.z)
	add_child(m)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = HUNT_R - 0.25
	tm.outer_radius = HUNT_R
	tm.rings = 48
	tm.ring_segments = 3
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.55, 0.3, 0.12, 0.55)
	rm.no_depth_test = true
	ring.material_override = rm
	ring.scale = Vector3(1, 0.2, 1)
	ring.position.y = 0.4
	m.add_child(ring)
	var bow := Sprite3D.new()
	bow.texture = Icons.get_icon("hunt", 48)
	bow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bow.pixel_size = 0.03
	bow.no_depth_test = true
	bow.position.y = 3.0
	m.add_child(bow)
	hunt_marks.append(m)


var zone_img: Image
var zone_tex: ImageTexture


func _paint_zone_map(p: Vector3, r: float) -> void:
	## Remember painted areas per tool (R chop, G berries, B replant, A hunting) for the overlay.
	if zone_img == null:
		zone_img = Image.create(Terrain.SIZE, Terrain.SIZE, false, Image.FORMAT_RGBA8)
		zone_img.fill(Color(0, 0, 0, 0))
		zone_tex = ImageTexture.create_from_image(zone_img)
		terrain_mat.set_shader_parameter("zone_tex", zone_tex)
	var ch: int = {"chop": 0, "unchop": 0, "harvest": 1, "replant": 2, "hunt": 3}.get(tool, -1)
	var set_on: bool = tool not in ["unchop", "clear"]
	var rr := r + (4.0 if tool == "hunt" else 0.0)
	for z in range(int(p.z - rr), int(p.z + rr) + 1):
		for x in range(int(p.x - rr), int(p.x + rr) + 1):
			if x < 0 or z < 0 or x >= Terrain.SIZE or z >= Terrain.SIZE:
				continue
			if Vector2(x + 0.5 - p.x, z + 0.5 - p.z).length() > rr:
				continue
			var c := zone_img.get_pixel(x, z)
			if tool == "clear":
				c = Color(0, 0, 0, 0)
			else:
				c[ch] = 1.0 if set_on else 0.0
			zone_img.set_pixel(x, z, c)
	zone_tex.update(zone_img)


func _apply_zone_overlay() -> void:
	var mask: Vector4 = {"chop": Vector4(1, 0, 0, 0), "unchop": Vector4(1, 0, 0, 0), "harvest": Vector4(0, 1, 0, 0),
		"replant": Vector4(0, 0, 1, 0), "hunt": Vector4(0, 0, 0, 1), "clear": Vector4(1, 1, 1, 1)}.get(tool, Vector4.ZERO)
	if zone_img == null and mask != Vector4.ZERO:
		_paint_zone_map(Vector3(-100, 0, -100), 1.0)
	terrain_mat.set_shader_parameter("zone_show", mask)


func _paint_chop(p: Vector3) -> void:
	var r := 5.8
	if is_revealed(p):
		_paint_zone_map(p, r)
	match tool:
		"chop", "unchop":
			for t in trees:
				if Vector2(t.position.x - p.x, t.position.z - p.z).length() < r and is_revealed(t.position):
					t.set_marked(tool == "chop")
			if tool == "chop":
				objectives["chop"] = true
		"harvest":
			for b in bushes:
				if Vector2(b.position.x - p.x, b.position.z - p.z).length() < r and is_revealed(b.position):
					b.set_marked(true)
		"hunt":
			if is_revealed(p):
				add_hunt_zone(p)
		"clear":
			for i in range(hunt_zones.size() - 1, -1, -1):
				if Vector2(hunt_zones[i].x - p.x, hunt_zones[i].z - p.z).length() < r + 4.0:
					hunt_zones.remove_at(i)
					hunt_marks[i].queue_free()
					hunt_marks.remove_at(i)
			for t in trees.duplicate():
				if Vector2(t.position.x - p.x, t.position.z - p.z).length() < r:
					if t.planned:
						trees.erase(t)
						t.queue_free()
					else:
						t.set_marked(false)
			for b in bushes:
				if Vector2(b.position.x - p.x, b.position.z - p.z).length() < r:
					b.set_marked(false)
		"replant":
			# sapling spots on a loose 3 m grid, clear of trees and buildings
			for gx in range(-2, 3):
				for gz in range(-2, 3):
					var q := Vector3(floor(p.x / 3.0 + gx) * 3.0 + 1.5, 0, floor(p.z / 3.0 + gz) * 3.0 + 1.5)
					if Vector2(q.x - p.x, q.z - p.z).length() > r or not is_revealed(q):
						continue
					if not terrain.is_land(q.x, q.z) or terrain.in_stream(q.x, q.z) or terrain.slope_at(q.x, q.z) > 0.9:
						continue
					if trees.any(func(o): return Vector2(o.position.x - q.x, o.position.z - q.z).length() < 2.2):
						continue
					if structures.any(func(o): return _rect_of(o, o.position).grow(0.5).has_point(Vector2(q.x, q.z))):
						continue
					plan_sapling(q, replant_species)


func plan_sapling(q: Vector3, sp: String) -> Node:
	var t := E.TreeObj.new()
	if sp == "":
		sp = "pine" if terrain.height_at(q.x, q.z) > 5.0 or rng.randf() < 0.5 else "oak"
	t.setup(rng, sp == "pine", sp)
	t.position = Vector3(q.x, terrain.height_at(q.x, q.z), q.z)
	t.make_planned()
	add_child(t)
	trees.append(t)
	return t


func _pick(sp: Vector2) -> Node3D:
	var c := cam.cam
	var best: Node3D = null
	var bd := 28.0
	var pools := [settlers, deer, structures, items, bushes, trees, landmarks]
	for pi in pools.size():
		for o in pools[pi]:
			if not is_instance_valid(o) or not o.visible:
				continue
			var wp: Vector3 = o.global_position + Vector3(0, 1.0, 0)
			if c.is_position_behind(wp):
				continue
			var d := c.unproject_position(wp).distance_to(sp)
			# settlers win ties so they are easy to click in a crowd
			if pi == 0:
				d -= 8.0
			if pi == 2:
				var o_r: float = maxf(o.footprint.x, o.footprint.y)
				d -= o_r * 2.0
			if d < bd:
				bd = d
				best = o
	return best


func _hover_desc(sp: Vector2) -> String:
	match tool:
		"chop":
			return "Drag over trees to mark them for chopping. Right-click to stop."
		"unchop":
			return "Drag over marked trees to unmark them."
		"harvest":
			return "Drag over berry bushes to mark them. Foragers only pick marked bushes."
		"hunt":
			return "Click or drag to make a hunting ground (a %d m circle). Hunters only hunt inside one, and stop when %d or fewer deer are left nearby." % [int(HUNT_R), Game.hunt_limit]
		"replant":
			return "Drag over open ground to mark spots for saplings. Woodcutters plant them; they grow in about 10 days."
		"clear":
			return "Drag to clear chop, harvest, replant and hunting marks."
	if ghost:
		var gi := ghost_info
		if gi.is_empty():
			return ""
		if not gi["ok"]:
			return "Can't build here: %s." % gi["reason"]
		var t := "%s · %s" % [ghost.label, cost_text(ghost.kind)]
		if gi["drop"] > 0.5 and ghost.kind not in ["field", "fire"]:
			t += " · foundation %.1f m" % gi["drop"]
		if gi["trees"] > 0:
			t += " · %d tree%s cut first" % [gi["trees"], "s" if gi["trees"] > 1 else ""]
		if ghost.kind == "field":
			var f := 0.0
			for i in 3:
				for j in 3:
					f += terrain.fertility(ghost.position.x - 3 + i * 3, ghost.position.z - 3 + j * 3)
			t += " · soil %s" % soil_word(f / 9.0)
		return t + "  (click to place, Shift for several, R rotates, right-click cancels)"
	var o := _pick(sp)
	if o == null:
		return ""
	if o.get_script() == Settler:
		return "%s — %s" % [o.data["name"], o.activity]
	if o.has_method("describe"):
		return o.describe().split("\n")[0]
	return ""


func select(o: Node3D) -> void:
	if selected and is_instance_valid(selected) and selected.get_script() == Settler:
		selected.select_ring.visible = false
		selected.name_label.visible = false
	selected = o
	if o and o.get_script() == Settler:
		o.select_ring.visible = true
		o.name_label.visible = true
	hud.show_inspector(o)


func _direct_order(s: Node, sp: Vector2) -> void:
	var target := _pick(sp)
	var task := {}
	if target and target != s:
		if target is E.TreeObj:
			target.set_marked(true)
			task = {"type": "chop", "target": target}
		elif target is E.DeerObj and target.alive:
			task = {"type": "hunt", "target": target}
		elif target is E.ItemObj:
			task = {"type": "haul", "target": target}
		elif target is E.StructureObj and not target.built and target.kind != "field":
			task = {"type": "build", "target": target}
		elif target is E.BushObj and target.berries > 0:
			task = {"type": "forage", "target": target}
	if task.is_empty():
		var hit = _mouse_ground(sp)
		if hit == null:
			return
		task = {"type": "goto", "pos": hit}
	if task.has("target"):
		var t = task["target"]
		if t.reserved_by and t.reserved_by != s and is_instance_valid(t.reserved_by):
			t.reserved_by.cancel_task()
		t.reserved_by = s
	s.cancel_task()
	s.sleeping = false
	s.task = task
	s.orders_today += 1
	# direct orders work, but they cost the settler's goodwill
	s.add_thought("Ordered about (%dx today)" % s.orders_today if s.orders_today > 1 else "Ordered about", -3 * mini(s.orders_today, 3), 12.0)
	for th in s.thoughts.duplicate():
		if th["text"].begins_with("Ordered about") and th["text"] != ("Ordered about (%dx today)" % s.orders_today if s.orders_today > 1 else "Ordered about"):
			s.thoughts.erase(th)
	Game.post("You ordered %s directly. It costs a little mood each time." % s.data["name"])


# ------------------------------------------------------------------ autoplay test harness

var auto_spots: Array = []


func _auto_place(w: String) -> bool:
	var spots := auto_spots
	if w == "field":
		# a sensible player reads the soil map before laying out fields
		spots = []
		for r in range(12, 56, 4):
			for a in range(0, 360, 15):
				var q := _ground(terrain.landing + Vector3(9, 0, 0) + Vector3(cos(deg_to_rad(a)) * r, 0, sin(deg_to_rad(a)) * r))
				if is_revealed(q):
					spots.append(q)
		spots.sort_custom(func(a, b): return terrain.fertility(a.x, a.z) > terrain.fertility(b.x, b.z))
	for fs in ([Vector2(12, 10), Vector2(8, 8), Vector2(6, 5)] if w == "field" else [Vector2.ZERO]):
		for p in spots:
			var tmp := E.StructureObj.new()
			tmp.setup(w)
			if w == "field":
				tmp.set_field_size(fs)
			var ok: bool = _placement(tmp, p)["ok"]
			tmp.free()
			if ok:
				_place_structure(w, p, 0.0, fs)
				return true
	return false


func _showcase(dir: String) -> void:
	## Debug: put up one of every building near the landing, wear some paths, and photograph them.
	Game.set_speed(0)
	var L := terrain.landing
	reveal(L + Vector3(20, 0, 0), 70.0)
	_update_visibility()
	var spots: Array = []
	for r in [14.0, 22.0, 30.0, 38.0, 46.0]:
		for a in range(-150, 180, 25):
			spots.append(_ground(L + Vector3(10, 0, 0) + Vector3(cos(deg_to_rad(a)) * r, 0, sin(deg_to_rad(a)) * r)))
	var built := {}
	for w in ["study", "workshop", "hall", "church", "cemetery", "post", "cabin", "house",
			"kitchen", "coop", "goatpen", "snares", "berryfield", "orchard", "forester"]:
		for p in spots:
			var tmp := E.StructureObj.new()
			tmp.setup(w)
			var to_cam := Vector3(-1, 0, 0.3)
			tmp.rotation.y = snappedf(atan2(to_cam.x, to_cam.z), PI / 2)
			var ok: bool = _placement(tmp, p)["ok"]
			var rot := tmp.rotation.y
			tmp.free()
			if ok:
				var st := _place_structure(w, p, rot)
				st.finish()
				built[w] = st
				break
	# a dock reaching out to sea
	for dz in range(-30, 30, 3):
		var z := L.z + dz
		var cx := terrain.coast_x[clampi(int(z), 0, terrain.SIZE)]
		var p := _ground(Vector3(cx + 0.5, 0, z))
		var tmp := E.StructureObj.new()
		tmp.setup("dock")
		tmp.rotation.y = -PI / 2
		var info := _dock_placement(tmp, p)
		tmp.free()
		if info["ok"]:
			var st := _place_structure("dock", p, -PI / 2)
			st.finish()
			built["dock"] = st
			break
	# a big dragged field, half sown
	for p in spots:
		var tmp := E.StructureObj.new()
		tmp.setup("field")
		tmp.set_field_size(Vector2(16, 10))
		var ok: bool = _placement(tmp, p)["ok"]
		tmp.free()
		if ok:
			var f := _place_structure("field", p, 0.0, Vector2(16, 10))
			f.finish()
			f.sown = true
			f.growth = 0.7
			f.update_crops()
			built["field"] = f
			break
	# well-trodden paths from the stockpile to each building
	for k in built:
		var a: Vector3 = stockpile.position
		var b: Vector3 = built[k].position
		for n in 40:
			for t in 100:
				tread(a.lerp(b, t / 100.0) + Vector3(sin(t * 0.3) * 0.4, 0, 0), 0.6)
	_refresh_paths(false)
	for st in structures:
		st.visible = true
		if st.kind in ["coop", "goatpen", "snares", "berryfield", "orchard", "dock"]:
			st.goods = 6
			st.age = 20
			st.update_goods()
		if st.kind in ["cabin", "house", "kitchen", "hall"]:
			st.update_chimneys(true)
	if built.has("study"):
		built["study"].set_dismantle_marker(true)
	await get_tree().process_frame
	hud.dock_panel.visible = false
	hud.help.visible = false
	var shots := [["overview", stockpile.position + Vector3(10, 0, 0), 95.0, -PI / 2]]
	for k in built:
		shots.append([k, built[k].position, 26.0 if k not in ["church", "hall", "field"] else 34.0, -PI / 2 + 0.5])
	var mz := terrain.stream_z[int(terrain.coast_x[int(terrain.stream_z[60])])]
	var mx: float = terrain.coast_x[clampi(int(mz), 0, terrain.SIZE)]
	reveal(Vector3(mx + 10, 0, mz), 30.0)
	shots.append(["rivermouth", Vector3(mx + 6, 0, mz), 40.0, -PI / 2])
	if settlers.size() > 0:
		shots.append(["settler", settlers[0].position, 7.0, -PI / 2 + 0.3])
	shots.append(["zones", stockpile.position + Vector3(20, 0, 0), 70.0, -PI / 2])
	for sh in shots:
		if sh[0] == "zones":
			tool = "chop"
			_paint_chop(_ground(stockpile.position + Vector3(28, 0, 10)))
			_paint_chop(_ground(stockpile.position + Vector3(31, 0, 13)))
			tool = "hunt"
			_paint_chop(_ground(stockpile.position + Vector3(20, 0, -18)))
			set_tool("chop")
			hud._open_tab("Build")
		cam.position = sh[1]
		cam.target_distance = sh[2]
		cam.distance = sh[2]
		cam.yaw = sh[3]
		for i in 20:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, sh[0]])
		print("SHOT ", sh[0])
	get_tree().quit()


func _autoplay_setup() -> void:
	var L := terrain.landing
	for r in [8.0, 11.0, 14.0, 17.0, 20.0, 24.0]:
		for a in range(0, 360, 20):
			auto_spots.append(_ground(L + Vector3(9, 0, 0) + Vector3(cos(deg_to_rad(a)) * r, 0, sin(deg_to_rad(a)) * r)))
	for w in ["fire", "tent", "tent", "tent", "study", "woodshed", "workshop", "cabin", "well"]:
		_auto_place(w)
	var near := trees.duplicate()
	near.sort_custom(func(a, b): return a.position.distance_to(L) < b.position.distance_to(L))
	for i in mini(24, near.size()):
		near[i].set_marked(true)
	# berries near camp, and a hunting ground on the nearest herd
	for b in bushes:
		if b.position.distance_to(L) < 45.0:
			b.set_marked(true)
	var by_dist := deer.duplicate()
	by_dist.sort_custom(func(a, b): return a.position.distance_to(L) < b.position.distance_to(L))
	for d in by_dist:
		if hunt_zones.size() >= 2:
			break
		add_hunt_zone(d.home)
	Game.research["current"] = "storehouse"
	print("AUTOPLAY site=%s structures=%d trees=%d marked=24 bushes=%d deer=%d" % [Game.site["name"], structures.size(), trees.size(), bushes.size(), deer.size()])
	tool = "replant"
	_paint_chop(_ground(L + Vector3(14, 0, 14)))
	tool = ""
	var order := ["storehouse", "trapping", "fishing", "drying", "garden", "hearth", "husbandry", "woodlore", "axes",
		"kitchen", "berries", "trade", "timber", "faith", "commons", "forestry", "orchards"]
	Game.day_started.connect(func(d):
		if d == 2:
			break_up_ship()
		# like a player, keep a few trees marked for the axe
		if trees.filter(func(o): return o.marked).size() < 8:
			var cand := trees.filter(func(o): return not o.marked and o.grown() and is_revealed(o.position))
			cand.sort_custom(func(a, b): return a.position.distance_to(L) < b.position.distance_to(L))
			for i in mini(12, cand.size()):
				cand[i].set_marked(true)
		if Game.tech_done("fishing") and not structures.any(func(o): return o.kind == "dock"):
			for dz in range(-40, 40, 3):
				var z := L.z + dz
				var p := _ground(Vector3(terrain.coast_x[clampi(int(z), 0, terrain.SIZE)] + 0.5, 0, z))
				var tmp := E.StructureObj.new()
				tmp.setup("dock")
				tmp.rotation.y = -PI / 2
				var ok: bool = _dock_placement(tmp, p)["ok"]
				tmp.free()
				if ok:
					_place_structure("dock", p, -PI / 2)
					break
		for b in bushes:
			if is_revealed(b.position) and b.position.distance_to(L) < 90.0:
				b.set_marked(true)
		if Game.research["current"] == "":
			for id in order:
				if Game.tech_available(id):
					Game.research["current"] = id
					break
		if Game.tech_done("storehouse") and not structures.any(func(o): return o.kind == "warehouse"):
			_auto_place("warehouse")
		if Game.tech_done("drying") and not structures.any(func(o): return o.kind == "rack"):
			_auto_place("rack")
		for pair in [["trapping", "snares"], ["husbandry", "coop"], ["kitchen", "kitchen"], ["berries", "berryfield"]]:
			if Game.tech_done(pair[0]) and not structures.any(func(o): return o.kind == pair[1]):
				_auto_place(pair[1])
		var nf := structures.filter(func(o): return o.kind == "field").size()
		if d >= 2 and nf < 2:
			field_crop = "potatoes" if nf == 1 else "wheat"
			_auto_place("field")
		elif Game.tech_done("garden") and nf < 3:
			field_crop = "beans"
			_auto_place("field")
		if d == 7:
			for st in structures:
				if st.kind == "tent" and st.built and can_upgrade(st) == "":
					start_upgrade(st)
					break
		var moods := settlers.map(func(s): return s.mood())
		var lvls := settlers.map(func(s): return s.data["levels"][s.data["skills"][0]])
		print("DAY %d stock=%s food=%s built=%s research=%s explored=%d%% moods=%s top-skill=%s deer=%d fields=%s" % [d, Game.stock, Game.food_kinds, structures.filter(func(x): return x.built).map(func(x): return x.kind), Game.research["done"], explored_percent(), moods, lvls, deer.filter(func(x): return x.alive).size(), structures.filter(func(x): return x.kind == "field").map(func(x): return "%s %dx%d %d%%" % [x.crop, x.footprint.x, x.footprint.y, int(x.growth * 100) if x.sown else -1])]))


func _maybe_shot(h: int) -> void:
	for s in SHOTS:
		if s[0] == Game.day and s[1] == h:
			var keep := Game.speed_level
			Game.set_speed(0)
			cam.position = stockpile.position + Vector3(4, 0, 0)
			cam.target_distance = s[3]
			cam.distance = s[3]
			if s[2] == "camp_close" and settlers.size() > 0:
				select(settlers[0])
				cam.position = settlers[0].position
			if s[2] != "camp_close":
				select(null)
			hud.dock_panel.visible = false
			soil_overlay = false
			_apply_soil()
			match s[2]:
				"build_menu":
					hud._open_tab("Build")
				"props":
					var focus: Node = nearest_built("rack", stockpile.position)
					if focus == null:
						focus = nearest_built("woodshed", stockpile.position)
					if focus:
						cam.position = focus.position
					var t := _nearest(trees, cam.position, func(o): return o.marked)
					if t:
						t.set_marked(true)
				"soil":
					soil_overlay = true
					_apply_soil()
					hud._open_tab("Zones")
				"research":
					hud._open_tab("Research")
					var wb := nearest_built("study", stockpile.position)
					if wb:
						cam.position = wb.position
						select(wb)
			for i in 30:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots_dir, s[2]])
			print("SHOT ", s[2])
			Game.set_speed(keep)
			if s == SHOTS[-1]:
				get_tree().quit()


const COSTS := {
	"tent": {"wood": 0, "hours": 1.5, "note": "ship's canvas"},
	"fire": {"wood": 0, "hours": 0.75, "note": "stones"},
	"cabin": {"wood": 16, "hours": 9.0},
	"field": {"wood": 0, "hours": 5.0},
	"warehouse": {"wood": 24, "hours": 12.0},
	"woodshed": {"wood": 8, "hours": 4.0},
	"rack": {"wood": 4, "hours": 2.0},
	"well": {"wood": 6, "hours": 8.0},
	"study": {"wood": 8, "hours": 5.0},
	"workshop": {"wood": 6, "hours": 4.0},
	"dock": {"wood": 12, "hours": 6.0},
	"hall": {"wood": 30, "hours": 14.0},
	"church": {"wood": 32, "hours": 16.0},
	"cemetery": {"wood": 6, "hours": 3.0},
	"post": {"wood": 22, "hours": 10.0},
	"kitchen": {"wood": 20, "hours": 10.0},
	"coop": {"wood": 10, "hours": 5.0},
	"goatpen": {"wood": 14, "hours": 6.0},
	"snares": {"wood": 2, "hours": 1.5},
	"berryfield": {"wood": 0, "hours": 6.0},
	"orchard": {"wood": 4, "hours": 8.0},
	"forester": {"wood": 12, "hours": 6.0},
	"house": {"wood": 30, "hours": 14.0},
}
const TECH_FOR := {"warehouse": "storehouse", "rack": "drying", "house": "timber", "dock": "fishing",
	"hall": "commons", "church": "faith", "cemetery": "faith", "post": "trade", "kitchen": "kitchen",
	"coop": "husbandry", "goatpen": "husbandry", "snares": "trapping", "berryfield": "berries",
	"orchard": "orchards", "forester": "forestry"}
const UPGRADES := {"tent": "cabin", "cabin": "house"}


func unlocked(kind: String) -> bool:
	return Game.tech_done(TECH_FOR.get(kind, ""))


func needs_text(kind: String) -> String:
	var t: String = TECH_FOR.get(kind, "")
	return "" if t == "" else "Needs research: %s" % Game.TECHS[t]["name"]


func cost_text(kind: String) -> String:
	var c: Dictionary = COSTS.get(kind, {})
	if c.is_empty():
		return ""
	var parts := []
	if c["wood"] > 0:
		parts.append("%d wood" % c["wood"])
	elif c.has("note"):
		parts.append(c["note"])
	parts.append("about %s work hours" % str(c["hours"]).trim_suffix(".0"))
	return ", ".join(parts)


func soil_word(f: float) -> String:
	if f >= 1.25:
		return "rich (x%.1f)" % f
	if f >= 0.9:
		return "good (x%.1f)" % f
	if f >= 0.6:
		return "thin (x%.1f)" % f
	return "poor (x%.1f)" % f


func break_up_ship() -> void:
	if ship == null or ship_wreck != null:
		return
	if autoplay:
		_do_break_up()
		return
	hud.show_choice("Break up the ship?",
		"The crew can warp the ship onto the beach and take her apart. That gives about 45 logs of seasoned timber, hauled up from the beach a log at a time.\n\nOnce she is broken up there is no ship to leave in.",
		["Draw her ashore and break her up", "Keep the ship"],
		func(i):
			if i == 0:
				_do_break_up())


func _do_break_up() -> void:
	var L := terrain.landing
	var z := L.z + 16.0
	var x: float = terrain.coast_x[int(z)] + 1.5
	ship_wreck = E.StructureObj.new()
	ship_wreck.setup("wreck")
	ship_wreck.position = Vector3(x, maxf(terrain.height_at(x, z), 0.0), z)
	add_child(ship_wreck)
	structures.append(ship_wreck)
	remove_child(ship)
	ship_wreck.add_child(ship)
	ship.position = Vector3(0, -0.6, 0)
	ship.rotation = Vector3(0, PI / 2, 0.15)
	ship_wreck.built_parts = []
	Game.post("The crew warps the ship onto the beach. Builders will take her apart.", "info")


func _ship_broken(st: Node) -> void:
	var rng2 := rng
	for i in 45:
		var a := rng2.randf() * TAU
		var r := rng2.randf_range(1.0, 6.0)
		spawn_item("log", st.position + Vector3(cos(a) * r * 0.5, 0, sin(a) * r))
	structures.erase(st)
	st.queue_free()
	ship = null
	Game.post("The ship is broken up. 45 logs lie on the beach for hauling.", "good")


func _build_ship() -> Node3D:
	## A small three-masted merchant ship, bow toward the shore (+x).
	var s := Node3D.new()
	var hull := Color(0.36, 0.25, 0.16)
	var trim := Color(0.62, 0.5, 0.3)
	var deck := Color(0.6, 0.48, 0.32)
	var sail := Color(0.92, 0.88, 0.76)
	# hull: stacked strakes that narrow toward the keel
	for i in 5:
		var w := 3.8 - (4 - i) * 0.45
		var l := 14.0 - (4 - i) * 1.3
		M.part(M.box(Vector3(l, 0.5, w)), hull.lightened(0.03 * (i % 2)), Vector3(-0.3, -0.9 + i * 0.5, 0), s)
	M.part(M.box(Vector3(14.2, 0.12, 3.9)), trim, Vector3(-0.3, 1.45, 0), s)
	M.part(M.box(Vector3(13.6, 0.06, 3.5)), deck, Vector3(-0.3, 1.2, 0), s)
	# bow and bowsprit
	var bow := M.part(M.prism(3.8, 3.4, 2.6), hull, Vector3(7.9, 0.15, 0), s)
	bow.rotation = Vector3(0, PI / 2, -PI / 2)
	M.part(M.cyl(0.08, 0.14, 5.0), hull.darkened(0.2), Vector3(10.6, 2.2, 0), s).rotation.z = -1.2
	# stern castle with windows
	M.part(M.box(Vector3(3.2, 1.6, 3.8)), hull.lightened(0.05), Vector3(-6.0, 2.2, 0), s)
	M.part(M.box(Vector3(3.4, 0.12, 4.0)), trim, Vector3(-6.0, 3.05, 0), s)
	for z in [-1.0, 0.0, 1.0]:
		M.part(M.box(Vector3(0.05, 0.45, 0.5)), Color(0.85, 0.75, 0.45), Vector3(-7.62, 2.3, z), s)
	# rails
	for side in [-1, 1]:
		M.part(M.box(Vector3(10.0, 0.4, 0.08)), trim.darkened(0.2), Vector3(0.5, 1.7, side * 1.9), s)
	# masts, yards and sails
	for m in [[3.6, 9.5, 3.6], [-0.6, 11.5, 4.6], [-4.4, 8.5, 3.0]]:
		var x: float = m[0]
		var h: float = m[1]
		var w: float = m[2]
		M.part(M.cyl(0.12, 0.2, h), hull.darkened(0.25), Vector3(x, 1.2 + h * 0.5, 0), s)
		for k in 2:
			var y := 1.2 + h * (0.45 + k * 0.33)
			var sw := w * (1.0 - k * 0.25)
			var yard := M.part(M.cyl(0.07, 0.07, sw + 0.6, 5), hull.darkened(0.25), Vector3(x + 0.1, y + h * 0.15, 0), s)
			yard.rotation.x = PI / 2
			var sl := M.part(M.box(Vector3(0.06, h * 0.28, sw)), sail.darkened(0.04 * k), Vector3(x + 0.25, y, 0), s)
			sl.rotation.z = 0.06
		M.part(M.box(Vector3(0.04, 0.5, 0.7)), Color(0.6, 0.15, 0.12), Vector3(x, 1.5 + h, 0.35), s)
	# rigging down to the rails
	for m in [3.6, -0.6, -4.4]:
		for side in [-1, 1]:
			var a := Vector3(m, 9.0, 0)
			var b := Vector3(m - 1.0, 1.7, side * 1.9)
			var mid := (a + b) * 0.5
			var line := M.part(M.cyl(0.015, 0.015, a.distance_to(b), 3), Color(0.2, 0.16, 0.12), mid, s)
			line.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	# a rowing boat alongside
	var boat := M.part(M.box(Vector3(3.0, 0.5, 1.2)), hull.lightened(0.1), Vector3(2.0, -0.05, 3.2), s)
	boat.rotation.y = 0.1
	return s
