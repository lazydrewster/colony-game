extends Node3D
## The 3D colony: terrain, fog of war, objects, settlers, clock, events and the job board.

const Terrain := preload("res://scripts/terrain.gd")
const E := preload("res://scripts/entities.gd")
const M := preload("res://scripts/models.gd")
const Settler := preload("res://scripts/settler.gd")
const CameraRig := preload("res://scripts/camera_rig.gd")
const Hud := preload("res://scripts/hud.gd")

var terrain: Terrain
var terrain_mat: ShaderMaterial
var fog_img: Image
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
var ship_leaving := false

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
var shots_dir := ""
const SHOTS := [[1, 9, "landfall", 70.0], [1, 15, "camp_close", 22.0], [1, 23, "first_night", 30.0],
	[3, 12, "day3", 55.0], [6, 10, "day6_wide", 120.0], [9, 14, "day9", 40.0], [12, 19, "dusk", 35.0]]


func _ready() -> void:
	autoplay = "--autoplay" in OS.get_cmdline_user_args()
	rng.seed = Game.site["seed"]
	terrain = Terrain.new()
	terrain.generate(Game.site)
	_build_environment()
	_build_terrain()
	_build_fog()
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
		Game.set_speed(5)
		_autoplay_setup()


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
	env.glow_hdr_threshold = 1.2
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
	sea.material_override = water_mat
	add_child(sea)
	var stream := MeshInstance3D.new()
	stream.mesh = terrain.build_stream_mesh()
	var smat: ShaderMaterial = water_mat.duplicate()
	smat.set_shader_parameter("flow", 1.0)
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
		var r := M.part(M.sphere(rng.randf_range(0.4, 1.4), 7), Color(0.55, 0.53, 0.5), p, self)
		r.scale = Vector3(1.0, rng.randf_range(0.5, 0.9), rng.randf_range(0.8, 1.3))
		r.rotation.y = rng.randf() * TAU
		r.set_meta("decor", true)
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
		for k in rng.randi_range(2, 4):
			_spawn_deer(c + Vector3(rng.randf_range(-5, 5), 0, rng.randf_range(-5, 5)))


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
	stockpile.position = _ground(L + Vector3(9, 0, 0))
	add_child(stockpile)
	structures.append(stockpile)
	# crates on the beach, rowed ashore from the ship
	for i in 6:
		var it := spawn_item("crate", _ground(L + Vector3(rng.randf_range(-3, 1), 0, rng.randf_range(-6, 6))))
		it.rotation.y = rng.randf() * TAU
	for i in 2:
		spawn_item("bundle", _ground(L + Vector3(rng.randf_range(-2, 1), 0, rng.randf_range(-5, 5))))
	# the ship at anchor
	ship = Node3D.new()
	M.part(M.box(Vector3(12, 2.4, 3.6)), Color(0.4, 0.28, 0.18), Vector3(0, 0.6, 0), ship)
	M.part(M.prism(3.6, 3.0, 2.4), Color(0.4, 0.28, 0.18), Vector3(7.2, 0.9, 0), ship).rotation = Vector3(0, PI / 2, -PI / 2)
	M.part(M.cyl(0.15, 0.2, 12.0), Color(0.3, 0.22, 0.15), Vector3(-1, 7, 0), ship)
	M.part(M.cyl(0.12, 0.16, 9.0), Color(0.3, 0.22, 0.15), Vector3(3.5, 5.5, 0), ship)
	M.part(M.box(Vector3(0.1, 6.0, 4.5)), Color(0.92, 0.88, 0.78), Vector3(-1, 7.5, 0), ship).rotation.y = PI / 2
	M.part(M.box(Vector3(0.1, 4.5, 3.5)), Color(0.92, 0.88, 0.78), Vector3(3.5, 6.0, 0), ship).rotation.y = PI / 2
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
	else:
		Game.stock[carry["resource"]] = Game.stock.get(carry["resource"], 0) + carry["amount"]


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
		real = 0.05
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
	visibility_timer += delta
	if visibility_timer > 0.5:
		visibility_timer = 0.0
		_update_visibility()
	if ship_leaving and ship:
		ship.position.x -= delta * 6.0
		if ship.position.x < -200:
			ship.queue_free()
			ship = null


func _sim(hours: float) -> void:
	for s in settlers:
		s.tick(hours)
	for st in structures:
		if st.kind == "fire" and st.built and st.fuel > 0.0:
			st.fuel = maxf(0.0, st.fuel - hours * (1.0 if Game.is_night() else 0.15))
		if st.kind == "field" and st.sown and not st.ripe:
			st.growth += hours / (8.0 * 24.0) * float(Game.site["fertile"])
			if st.growth >= 1.0:
				st.growth = 1.0
				st.ripe = true
				Game.post("The field is ripe. A farmer will harvest it.", "good")
			if int(st.growth * 40) != st.get_meta("crop_step", -1):
				st.set_meta("crop_step", int(st.growth * 40))
				st.update_crops()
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
			if d.wait <= 0.0:
				d.wait = rng.randf_range(0.3, 2.0)
				d.target = d.home + Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-10, 10))
				if not terrain.is_land(d.target.x, d.target.z):
					d.target = d.home
		else:
			var step := minf(to.length(), d.speed * hours * (2.5 if flee != Vector3.ZERO else 0.4))
			d.position += to.normalized() * step
			d.position.y = maxf(terrain.height_at(d.position.x, d.position.z), 0.0)
			d.rotation.y = atan2(to.x, to.z)


func _on_hour(h: int) -> void:
	if autoplay and shots_dir != "":
		_maybe_shot(h)
	if h == 6:
		_morning_digest()
	if h == 18 and not Game.is_night():
		# remind once if nobody has firewood for the fires
		var fires := structures.filter(func(s): return s.kind == "fire" and s.built)
		if fires.size() > 0 and Game.stock.firewood == 0 and fires.all(func(f): return f.fuel < 2.0):
			Game.post("Dusk soon and there is no firewood. Woodcutters split logs into firewood at the stockpile.", "warn")
	if Game.day == 8 and h == 17 and not events_done.has("ship"):
		events_done["ship"] = true
		_ship_departs()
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
	pass


func _morning_digest() -> void:
	for s in settlers:
		s.morning()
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


func _ship_departs() -> void:
	ship_leaving = true
	Game.post("The supply ship has weighed anchor and is sailing home.", "info")
	var text := "To the settlers at %s,\n\nThe Company trusts you are well ashore. A second ship will call in late autumn. It expects a first shipment of timber or furs in return for the season's supplies.\n\nWinter on this coast is said to be hard. Lay in four months of food and firewood before the first frost.\n\nYour servant,\nThe Harbourmaster" % Game.site["name"]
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
	else:
		Game.post("%s cut a hand badly. They will work at half speed for two days." % s.data["name"], "warn")
	s.injured_hours = 48.0
	s.add_thought("Injured", -6, 48.0)


func _first_frost() -> void:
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
	sun.light_energy = lerpf(0.15, 0.9, day)
	env.ambient_light_energy = lerpf(0.25, 0.6, day)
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
	match st.kind:
		"tent":
			_assign_beds(st)
			Game.post("A tent is up.", "good")
			objectives["tent"] = true
		"fire":
			Game.post("The fire pit is ready. Settlers will keep it fed with firewood.", "good")
			st.fuel = 4.0
			objectives["fire"] = true
		"cabin":
			Game.post("The first log cabin is finished!", "good")
			objectives["cabin"] = true
			_cabin_dispute(st)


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


func harvest_field(f: Node) -> void:
	var n := int(round(6.0 * float(Game.site["fertile"])))
	for i in n:
		spawn_item("grain", f.position + Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3)))
	f.sown = false
	f.ripe = false
	f.growth = 0.0
	f.sow_progress = 0.0
	f.update_crops()
	Game.post("The first harvest is in: %d sheaves of grain." % n, "good")
	objectives["harvest"] = true


# ------------------------------------------------------------------ job board

func find_task(s: Node) -> Dictionary:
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
	var order := ["Build", "Farm", "Haul", "Chop", "Hunt", "Forage", "Scout"]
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
				if st.built or st.kind in ["stockpile", "field"]:
					continue
				var pending: int = st.wood_needed - st.wood_delivered - st.get_meta("incoming", 0)
				if pending > 0 and Game.stock.wood > 0:
					return {"type": "deliver", "target": st}
				if st.wood_delivered >= st.wood_needed and st.reserved_by == null:
					return _reserve(s, st, "build")
		"Chop":
			var t := _nearest(trees, s.position, func(o): return o.marked and is_revealed(o.position))
			if t:
				return _reserve(s, t, "chop")
			# no trees marked: split logs into firewood if the stockpile is short
			var wood_reserved := 0
			for st in structures:
				if not st.built:
					wood_reserved += st.wood_needed - st.wood_delivered
			if Game.stock.wood > wood_reserved and Game.stock.firewood < Game.firewood_goal() + 10:
				return {"type": "split"}
		"Forage":
			var b := _nearest(bushes, s.position, func(o): return o.berries > 0 and is_revealed(o.position))
			if b:
				return _reserve(s, b, "forage")
		"Hunt":
			var d := _nearest(deer, s.position, func(o): return o.alive and is_revealed(o.position))
			if d:
				return _reserve(s, d, "hunt")
			# no game in sight: skilled hunters go tracking into the unknown
			if s.has_skill("Hunting"):
				var p := _frontier_point(s)
				if p != Vector3.INF:
					return {"type": "scout", "pos": p, "tracking": true}
		"Farm":
			if not s.has_skill("Farming"):
				return {}
			for st in structures:
				if st.kind == "field" and st.reserved_by == null and ((not st.sown) or st.ripe):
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

func set_tool(t: String) -> void:
	tool = t
	if ghost:
		ghost.queue_free()
		ghost = null
	brush_ring.visible = t in ["chop", "unchop"]
	if t in ["tent", "fire", "cabin", "field"]:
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
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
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
	if event is InputEventMouseMotion:
		var hit = _mouse_ground(event.position)
		if hit != null:
			if ghost:
				ghost.position = hit
				var ok := _can_place(ghost, hit)
				ghost.visible = true
				ghost.scale = Vector3.ONE if ok else Vector3.ONE * 0.9
			brush_ring.position = hit + Vector3(0, 0.3, 0)
			if painting:
				_paint_chop(hit)
		hud.hover_text(_hover_desc(event.position))
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			painting = false
			return
		var hit = _mouse_ground(event.position)
		if tool in ["chop", "unchop"]:
			painting = true
			if hit != null:
				_paint_chop(hit)
			return
		if ghost and hit != null:
			if _can_place(ghost, hit):
				_place_structure(tool, hit, ghost.rotation.y)
				if not event.shift_pressed:
					set_tool("")
			else:
				Game.post("Can't build there: it must be on revealed, fairly flat, dry land.", "warn")
			return
		select(_pick(event.position))
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if tool != "":
			set_tool("")
			return
		if selected and selected.get_script() == Settler:
			_direct_order(selected, event.position)


func _mouse_ground(sp: Vector2) -> Variant:
	var c := cam.cam
	return terrain.ray_pick(c.project_ray_origin(sp), c.project_ray_normal(sp))


func _can_place(st: Node, p: Vector3) -> bool:
	if not is_revealed(p):
		return false
	var hw: float = st.footprint.x * 0.5
	var hd: float = st.footprint.y * 0.5
	var hmin := INF
	var hmax := -INF
	for c in [Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(-hw, hd), Vector2(hw, hd), Vector2.ZERO]:
		var x: float = p.x + c.x
		var z: float = p.z + c.y
		if not terrain.is_land(x, z) or terrain.in_stream(x, z):
			return false
		var h := terrain.height_at(x, z)
		hmin = minf(hmin, h)
		hmax = maxf(hmax, h)
	if hmax - hmin > (2.0 if st.kind == "field" else 1.4):
		return false
	for o in structures:
		var r: float = maxf(o.footprint.x, o.footprint.y) * 0.5 + maxf(hw, hd)
		if Vector2(o.position.x - p.x, o.position.z - p.z).length() < r * 0.9:
			return false
	return true


func _place_structure(t: String, p: Vector3, rot := 0.0) -> Node:
	var st := E.StructureObj.new()
	st.setup(t)
	st.position = p
	st.rotation.y = rot
	add_child(st)
	structures.append(st)
	# clear trees under it
	for tr in trees.duplicate():
		if Vector2(tr.position.x - p.x, tr.position.z - p.z).length() < maxf(st.footprint.x, st.footprint.y) * 0.6:
			tr.set_marked(true)
	if t == "field" and not settlers.any(func(s): return s.has_skill("Farming")):
		Game.post("Nobody in the colony knows Farming, so this field can't be sown.", "warn")
	return st


func _paint_chop(p: Vector3) -> void:
	for t in trees:
		if Vector2(t.position.x - p.x, t.position.z - p.z).length() < 5.8 and is_revealed(t.position):
			t.set_marked(tool == "chop")
	if tool == "chop":
		objectives["chop"] = true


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
	if tool == "chop":
		return "Drag over trees to mark them for chopping. Right-click to stop."
	if tool == "unchop":
		return "Drag over marked trees to unmark them."
	if ghost:
		return "Click to place the %s. Hold Shift to place several, R to rotate, right-click to cancel." % ghost.label.to_lower()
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

func _autoplay_setup() -> void:
	var L := terrain.landing
	var spots := []
	for r in [8.0, 11.0, 14.0, 17.0, 20.0]:
		for a in range(0, 360, 20):
			var p := _ground(L + Vector3(9, 0, 0) + Vector3(cos(deg_to_rad(a)) * r, 0, sin(deg_to_rad(a)) * r))
			spots.append(p)
	var want := ["fire", "tent", "tent", "tent", "tent", "cabin", "field"]
	for w in want:
		for p in spots:
			var tmp := E.StructureObj.new()
			tmp.setup(w)
			var ok := _can_place(tmp, p)
			tmp.free()
			if ok:
				_place_structure(w, p)
				break
	var near := trees.duplicate()
	near.sort_custom(func(a, b): return a.position.distance_to(L) < b.position.distance_to(L))
	for i in mini(24, near.size()):
		near[i].set_marked(true)
	print("AUTOPLAY site=%s structures=%d trees=%d marked=24 bushes=%d deer=%d" % [Game.site["name"], structures.size(), trees.size(), bushes.size(), deer.size()])
	Game.day_started.connect(func(d):
		var acts := {}
		for s in settlers:
			acts[s.activity] = acts.get(s.activity, 0) + 1
		var moods := settlers.map(func(s): return s.mood())
		print("DAY %d stock=%s built=%s explored=%d%% moods=%s" % [d, Game.stock, structures.filter(func(x): return x.built).map(func(x): return x.kind), explored_percent(), moods]))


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
			for i in 30:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots_dir, s[2]])
			print("SHOT ", s[2])
			Game.set_speed(keep)
			if s == SHOTS[-1]:
				get_tree().quit()
