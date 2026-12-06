extends RefCounted
## Simple world objects settlers interact with: trees, bushes, items, deer, structures, landmarks.

const M := preload("res://scripts/models.gd")
const Icons := preload("res://scripts/icons.gd")

# ---------------------------------------------------------------- world objects

class WorldObj extends Node3D:
	var kind := ""
	var reserved_by: Node = null
	var revealed := false
	var label := ""

	func describe() -> String:
		return label


class TreeObj extends WorldObj:
	var logs := 3
	var marked := false
	var chop_progress := 0.0
	var felled := false
	var growth := 1.0          # saplings grow from 0 to 1
	var planned := false       # a replanting spot nobody has planted yet
	var pine := true
	var base_scale := 1.0
	var marker: MeshInstance3D
	var body: MeshInstance3D
	var stake: MeshInstance3D

	func setup(rng: RandomNumberGenerator, is_pine: bool) -> void:
		kind = "tree"
		pine = is_pine
		label = "Pine tree" if pine else "Oak tree"
		base_scale = rng.randf_range(0.8, 1.3)
		body = MeshInstance3D.new()
		body.mesh = M.tree_mesh(pine, rng.randi() % 6)
		body.visibility_range_end = 280.0
		add_child(body)
		rotation.y = rng.randf() * TAU
		var tm := TorusMesh.new()
		tm.inner_radius = 0.2
		tm.outer_radius = 0.3
		tm.rings = 10
		tm.ring_segments = 4
		marker = MeshInstance3D.new()
		marker.mesh = tm
		marker.material_override = M.mat(Color(0.85, 0.15, 0.1))
		marker.position.y = 1.2
		marker.visible = false
		add_child(marker)
		set_growth(1.0)

	func make_planned() -> void:
		planned = true
		growth = 0.0
		body.visible = false
		label = "Spot for a sapling"
		stake = M.part(M.cyl(0.03, 0.03, 0.8, 5), Color(0.55, 0.4, 0.25), Vector3(0, 0.4, 0), self)
		stake.add_child(M.part(M.box(Vector3(0.12, 0.08, 0.02)), Color(0.85, 0.75, 0.3), Vector3(0, 0.35, 0)))

	func plant() -> void:
		planned = false
		growth = 0.08
		body.visible = true
		if stake:
			stake.queue_free()
			stake = null
		label = "Young pine" if pine else "Young oak"
		set_growth(growth)

	func set_growth(g: float) -> void:
		growth = clampf(g, 0.0, 1.0)
		scale = Vector3.ONE * base_scale * (0.2 + 0.8 * growth)
		logs = maxi(1, int(round(3.0 * growth)))
		if growth >= 1.0 and label.begins_with("Young"):
			label = "Pine tree" if pine else "Oak tree"

	func grown() -> bool:
		return growth >= 1.0 and not planned

	func set_marked(on: bool) -> void:
		marked = on and not felled and not planned
		marker.visible = marked

	func describe() -> String:
		if planned:
			return "Spot for a sapling\nA settler with Chop work will plant a tree here."
		if growth < 1.0:
			return "%s\nGrowing: %d%%. It can be cut once fully grown." % [label, int(growth * 100)]
		return "%s\n%s" % [label, "Marked for chopping" if marked else "Not marked (use the Chop zone)"]


class BushObj extends WorldObj:
	var berries := 3
	var regrow := 0.0
	var marked := false
	var dots: Array = []
	var flag: MeshInstance3D

	func setup(rng: RandomNumberGenerator) -> void:
		kind = "bush"
		label = "Berry bush"
		var mi := MeshInstance3D.new()
		mi.mesh = M._cached("bush%d" % (rng.randi() % 4), func():
			var r := RandomNumberGenerator.new()
			r.seed = rng.randi()
			var parts := []
			for i in 6:
				var a := r.randf() * TAU
				var d := r.randf_range(0.0, 0.45)
				var sc := r.randf_range(0.4, 0.6)
				parts.append([M.sphere(1.0, 7), M.xf(Vector3(cos(a) * d, 0.4 + r.randf_range(0.0, 0.3), sin(a) * d), Vector3.ZERO, Vector3(sc, sc * 0.85, sc)), Color(0.24, 0.4, 0.18).lightened(r.randf_range(-0.05, 0.1)), 1])
			return M.merge(parts))
		add_child(mi)
		for i in 9:
			var a := rng.randf() * TAU
			dots.append(M.part(M.sphere(0.07, 5), Color(0.72, 0.08, 0.2), Vector3(cos(a) * 0.58, 0.45 + rng.randf_range(-0.15, 0.35), sin(a) * 0.58), self))
		flag = M.part(M.box(Vector3(0.04, 0.5, 0.04)), Color(0.85, 0.75, 0.3), Vector3(0, 1.0, 0), self)
		flag.visible = false
		scale = Vector3.ONE * rng.randf_range(0.85, 1.2)

	func set_marked(on: bool) -> void:
		marked = on
		flag.visible = on

	func update_look() -> void:
		for i in dots.size():
			dots[i].visible = i < berries * 3

	func describe() -> String:
		return "Berry bush\n%s%s" % ["%d handfuls of berries" % berries if berries > 0 else "Picked clean; regrowing", "\nMarked for harvest" if marked else ""]


class ItemObj extends WorldObj:
	var amount := 1
	var resource := ""   # stock key it turns into: food, wood, furs, firewood
	var badge: Sprite3D

	func setup(item_kind: String) -> void:
		kind = item_kind
		var wood := Color(0.47, 0.33, 0.2)
		match item_kind:
			"log":
				label = "Log"
				resource = "wood"
				var m := M.part(M.cyl(0.17, 0.19, 1.7, 8), wood, Vector3(0, 0.18, 0), self)
				m.rotation.z = PI / 2
				for sx in [-0.86, 0.86]:
					var cap := M.part(M.cyl(0.15, 0.15, 0.02, 8), Color(0.82, 0.66, 0.42), Vector3(sx, 0.18, 0), self)
					cap.rotation.z = PI / 2
			"crate":
				label = "Crate of ship's rations"
				resource = "food"
				amount = 5
				M.part(M.box(Vector3(0.7, 0.55, 0.55)), Color(0.62, 0.47, 0.27), Vector3(0, 0.28, 0), self)
				for y in [0.1, 0.46]:
					M.part(M.box(Vector3(0.72, 0.06, 0.57)), Color(0.4, 0.28, 0.16), Vector3(0, y, 0), self)
				M.part(M.box(Vector3(0.06, 0.56, 0.57)), Color(0.4, 0.28, 0.16), Vector3(0, 0.28, 0), self)
			"bundle":
				label = "Bundle of ship's firewood"
				resource = "firewood"
				amount = 6
				for i in 5:
					M.part(M.cyl(0.07, 0.07, 0.9, 5), wood.lightened(i * 0.03), Vector3(-0.16 + (i % 3) * 0.16, 0.08 + (i / 3) * 0.13, 0), self).rotation.x = PI / 2
				M.part(M.cyl(0.26, 0.26, 0.05, 10), Color(0.7, 0.62, 0.45), Vector3(0, 0.15, 0), self).rotation.x = PI / 2
			"meat":
				label = "Venison and hide"
				resource = "food"
				amount = 6
				M.part(M.box(Vector3(0.9, 0.08, 0.6)), Color(0.62, 0.46, 0.3), Vector3(0, 0.04, 0), self)
				M.part(M.sphere(0.22, 7), Color(0.6, 0.22, 0.2), Vector3(-0.15, 0.18, 0), self).scale = Vector3(1.3, 0.7, 1)
				M.part(M.sphere(0.18, 7), Color(0.65, 0.28, 0.24), Vector3(0.2, 0.15, 0.05), self).scale = Vector3(1.2, 0.7, 1)
			"grain":
				label = "Sheaf of grain"
				resource = "food"
				amount = 5
				M.part(M.cyl(0.12, 0.22, 0.75, 7), Color(0.86, 0.73, 0.38), Vector3(0, 0.38, 0), self)
				M.part(M.cyl(0.25, 0.14, 0.3, 7), Color(0.92, 0.8, 0.45), Vector3(0, 0.88, 0), self)
				M.part(M.cyl(0.13, 0.13, 0.06, 7), Color(0.55, 0.4, 0.2), Vector3(0, 0.55, 0), self)
		badge = Sprite3D.new()
		badge.texture = Icons.get_icon(resource if resource != "" else "food", 32)
		badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		badge.pixel_size = 0.012
		badge.position.y = 1.0
		badge.no_depth_test = true
		badge.visibility_range_end = 45.0
		add_child(badge)

	func describe() -> String:
		return "%s\nWaiting to be hauled to the stockpile (%d %s)" % [label, amount, resource]


class DeerObj extends WorldObj:
	var home := Vector3.ZERO
	var target := Vector3.ZERO
	var alive := true
	var wait := 0.0
	var speed := 30.0
	var legs: Array = []
	var head: Node3D
	var anim := 0.0

	func setup() -> void:
		kind = "deer"
		label = "Deer"
		var brown := Color(0.56, 0.38, 0.22).lerp(Color(0.62, 0.45, 0.28), randf())
		var belly := Color(0.82, 0.72, 0.58)
		var body := M.part(M.capsule(0.27, 1.25), brown, Vector3(0, 0.95, 0), self)
		body.rotation.x = PI / 2
		M.part(M.capsule(0.2, 0.9), belly, Vector3(0, 0.85, 0), self).rotation.x = PI / 2
		head = Node3D.new()
		head.position = Vector3(0, 1.15, 0.55)
		add_child(head)
		var neck := M.part(M.capsule(0.11, 0.6), brown, Vector3(0, 0.2, 0.08), head)
		neck.rotation.x = -0.5
		M.part(M.capsule(0.1, 0.4), brown, Vector3(0, 0.45, 0.22), head).rotation.x = PI / 2 - 0.3
		M.part(M.sphere(0.04, 5), Color(0.1, 0.08, 0.06), Vector3(0, 0.42, 0.44), head)
		for sx in [-1, 1]:
			var ear := M.part(M.capsule(0.04, 0.2), brown, Vector3(sx * 0.1, 0.58, 0.12), head)
			ear.rotation.z = sx * 0.9
			if randf() < 0.5:
				var ant := M.part(M.cyl(0.015, 0.03, 0.4, 4), Color(0.75, 0.68, 0.55), Vector3(sx * 0.07, 0.72, 0.15), head)
				ant.rotation.z = sx * 0.4
				M.part(M.cyl(0.012, 0.02, 0.2, 4), Color(0.75, 0.68, 0.55), Vector3(sx * 0.13, 0.82, 0.22), head).rotation.x = 0.7
		M.part(M.sphere(0.08, 5), belly, Vector3(0, 1.05, -0.62), self)
		for p in [Vector3(0.14, 0.75, 0.42), Vector3(-0.14, 0.75, 0.42), Vector3(0.14, 0.75, -0.42), Vector3(-0.14, 0.75, -0.42)]:
			var hip := Node3D.new()
			hip.position = p
			add_child(hip)
			M.part(M.cyl(0.035, 0.06, 0.75, 5), brown.darkened(0.2), Vector3(0, -0.37, 0), hip)
			legs.append(hip)

	func animate(dt: float, moving: bool) -> void:
		anim += dt * (8.0 if moving else 0.0)
		for i in legs.size():
			legs[i].rotation.x = sin(anim + (PI if i % 2 == 0 else 0.0) + (0.5 if i < 2 else 0.0)) * (0.5 if moving else 0.0)
		head.rotation.x = 0.0 if moving else lerpf(head.rotation.x, 0.6 + sin(Time.get_ticks_msec() * 0.0007 + position.x) * 0.3, 0.05)

	func describe() -> String:
		return "Deer\nHunters track deer when Hunt is in their priorities"


class StructureObj extends WorldObj:
	var built := false
	var progress := 0.0
	var work_needed := 1.0      # game hours of skilled labour
	var wood_needed := 0
	var wood_delivered := 0
	var beds := 0
	var shelter_warmth := 0.0
	var owners: Array = []
	var fuel := 0.0             # fire: hours of burn left
	var footprint := Vector2(2, 2)
	var built_parts: Array = []
	var light: OmniLight3D
	var flames: Array = []
	var smoke: CPUParticles3D
	# field
	var growth := 0.0
	var sown := false
	var ripe := false
	var crop_parts: Array = []
	var sow_progress := 0.0
	var fertility := 1.0
	var foundation: MeshInstance3D
	# stockpile piles
	var piles := {}
	# construction site
	var placed := false
	var dirt: MeshInstance3D
	var scaffold: Node3D
	static var _ok_mat: StandardMaterial3D
	static var _bad_mat: StandardMaterial3D

	const LOG := Color(0.5, 0.36, 0.23)
	const LOG_DARK := Color(0.4, 0.28, 0.18)
	const STONE := Color(0.46, 0.44, 0.41)
	const CANVAS := Color(0.74, 0.68, 0.55)
	const PLANK := Color(0.45, 0.33, 0.22)

	func _p(mesh: Mesh, c: Color, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
		var m := M.part(mesh, c, pos, self)
		m.rotation = rot
		m.scale = scl
		built_parts.append(m)
		return m

	func setup(t: String) -> void:
		kind = t
		match t:
			"tent":
				label = "Tent"
				work_needed = 1.5
				beds = 2
				shelter_warmth = 4.0
				footprint = Vector2(2.4, 3.0)
				_build_tent()
			"fire":
				label = "Fire pit"
				work_needed = 0.75
				footprint = Vector2(1.8, 1.8)
				_build_fire()
			"cabin":
				label = "Log cabin"
				work_needed = 9.0
				wood_needed = 16
				beds = 4
				shelter_warmth = 14.0
				footprint = Vector2(4.6, 5.2)
				_build_log_house(4.4, 5.0, 7, true, false)
			"warehouse":
				label = "Warehouse"
				work_needed = 12.0
				wood_needed = 24
				footprint = Vector2(6.2, 7.2)
				_build_log_house(6.0, 7.0, 8, false, true)
			"woodshed":
				label = "Woodshed"
				work_needed = 4.0
				wood_needed = 8
				footprint = Vector2(3.4, 2.6)
				_build_woodshed()
			"rack":
				label = "Drying rack"
				work_needed = 2.0
				wood_needed = 4
				footprint = Vector2(2.8, 1.6)
				_build_rack()
			"well":
				label = "Well"
				work_needed = 8.0
				wood_needed = 6
				footprint = Vector2(2.2, 2.2)
				_build_well()
			"field":
				label = "Field"
				work_needed = 5.0
				footprint = Vector2(8, 8)
				var soil := M.part(M.box(Vector3(8, 0.12, 8)), Color(0.38, 0.28, 0.19), Vector3(0, 0.02, 0), self)
				built_parts.append(soil)
				for zx in 9:
					for zz in 5:
						var c := M.part(M.grass_tuft(), Color(0.5, 0.65, 0.25), Vector3(-3.6 + zx * 0.9, 0.3, -3.2 + zz * 1.6), self)
						c.rotation.y = randf() * TAU
						c.visible = false
						crop_parts.append(c)
			"wreck":
				label = "Ship (being broken up)"
				work_needed = 14.0
				footprint = Vector2(4, 12)
			"stockpile":
				label = "Stockpile"
				built = true
				footprint = Vector2(6, 6)
				_build_stockpile()
		_blueprint_look(0.0)

	# ---------------------------------------------------------------- models (parts are listed bottom-up)

	func _build_tent() -> void:
		var tilt := 0.72
		for sx in [-1, 1]:
			_p(M.box(Vector3(1.55, 0.04, 2.8)), CANVAS.darkened(0.05 if sx < 0 else 0.0), Vector3(sx * 0.55, 0.72, 0), Vector3(0, 0, -sx * tilt))
		_p(M.cyl(0.03, 0.03, 3.0, 5), LOG_DARK, Vector3(0, 1.42, 0), Vector3(PI / 2, 0, 0))
		for sz in [-1.4, 1.4]:
			_p(M.cyl(0.03, 0.03, 1.45, 5), LOG_DARK, Vector3(0, 0.72, sz))
		_p(M.prism(2.1, 1.4, 0.04), CANVAS.darkened(0.12), Vector3(0, 0.7, -1.38))
		for sx in [-1, 1]:
			var flap := _p(M.prism(1.0, 1.35, 0.03), CANVAS, Vector3(sx * 0.6, 0.68, 1.5), Vector3(0, sx * 0.5, 0))
			flap.scale = Vector3(1.0, 1.0, 1.0)
			for sz in [-1.3, 1.3]:
				_p(M.cyl(0.008, 0.008, 1.3, 3), Color(0.75, 0.7, 0.6), Vector3(sx * 1.25, 0.45, sz), Vector3(0, 0, sx * 0.95))

	func _build_fire() -> void:
		for i in 9:
			var a := TAU * i / 9.0
			var r := M.part(M.rock_mesh(i % 6), Color.WHITE, Vector3(cos(a) * 0.68, 0.08, sin(a) * 0.68), self)
			r.material_override = null
			r.scale = Vector3(0.2, 0.15, 0.2)
			r.rotation.y = a
			built_parts.append(r)
		for i in 3:
			var a := TAU * i / 3.0
			_p(M.cyl(0.06, 0.07, 0.9, 6), LOG_DARK, Vector3(cos(a) * 0.15, 0.2, sin(a) * 0.15), Vector3(0.0, -a, 1.2))
		for i in 3:
			var f := M.part(M.cyl(0.0, 0.25 - i * 0.05, 0.7 - i * 0.12, 6), Color(1.0, 0.55 + i * 0.15, 0.15), Vector3(0, 0.4, 0), self)
			var fm: StandardMaterial3D = f.material_override.duplicate()
			fm.emission_enabled = true
			fm.emission = Color(1.0, 0.45, 0.1)
			fm.emission_energy_multiplier = 2.5
			f.material_override = fm
			f.visible = false
			flames.append(f)
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.62, 0.3)
		light.omni_range = 11.0
		light.light_energy = 0.0
		light.position = Vector3(0, 1.0, 0)
		add_child(light)
		smoke = CPUParticles3D.new()
		smoke.amount = 14
		smoke.lifetime = 4.0
		smoke.emitting = false
		smoke.direction = Vector3(0, 1, 0)
		smoke.spread = 12.0
		smoke.initial_velocity_min = 0.6
		smoke.initial_velocity_max = 1.0
		smoke.gravity = Vector3(0.25, 0.15, 0)
		smoke.scale_amount_min = 0.4
		smoke.scale_amount_max = 0.8
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.3))
		curve.add_point(Vector2(1, 1.4))
		smoke.scale_amount_curve = curve
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.albedo_color = Color(0.75, 0.73, 0.7, 0.18)
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		smoke.mesh = M.sphere(0.5, 6)
		smoke.material_override = sm
		smoke.position.y = 0.8
		add_child(smoke)

	func _build_log_house(w: float, d: float, courses: int, chimney: bool, wide_door: bool) -> void:
		var r := 0.16
		var top := 0.0
		for i in courses:
			var y := 0.18 + i * 0.32
			var tint := LOG.lightened(0.04 * float(i % 2)) 
			for sz in [-1, 1]:
				_p(M.cyl(r, r, w + 0.5, 7), tint, Vector3(0, y, sz * d * 0.5), Vector3(0, 0, PI / 2))
			for sx in [-1, 1]:
				_p(M.cyl(r, r, d + 0.5, 7), tint.darkened(0.06), Vector3(sx * w * 0.5, y + 0.16, 0), Vector3(PI / 2, 0, 0))
			top = y + 0.32
		# door and window on the front (+z)
		var dw := 1.8 if wide_door else 0.9
		_p(M.box(Vector3(dw, 1.75, 0.1)), Color(0.28, 0.19, 0.11), Vector3(0.6 if not wide_door else 0.0, 0.88, d * 0.5 + 0.14))
		_p(M.box(Vector3(dw + 0.2, 0.12, 0.14)), LOG_DARK, Vector3(0.6 if not wide_door else 0.0, 1.8, d * 0.5 + 0.16))
		if not wide_door:
			_p(M.box(Vector3(0.65, 0.55, 0.08)), Color(0.22, 0.27, 0.32), Vector3(-1.1, 1.3, d * 0.5 + 0.14))
			_p(M.box(Vector3(0.05, 0.6, 0.1)), LOG_DARK, Vector3(-1.1, 1.3, d * 0.5 + 0.17))
		# gables and roof
		var rise := w * 0.34
		for sz in [-1, 1]:
			_p(M.prism(w + 0.3, rise, 0.3), LOG.darkened(0.03), Vector3(0, top + rise * 0.5, sz * d * 0.5))
		var half := w * 0.5 + 0.35
		var ang := atan2(rise, w * 0.5)
		var slope := sqrt(half * half + rise * rise)
		for sx in [-1, 1]:
			var cx: float = sx * half * 0.5
			var roof := _p(M.box(Vector3(slope, 0.1, d + 0.8)), Color(0.36, 0.27, 0.2), Vector3(cx, top + rise * 0.5 + 0.08, 0), Vector3(0, 0, -sx * ang))
			for k in 4:
				var f := (k + 0.5) / 4.0
				_p(M.box(Vector3(0.05, 0.03, d + 0.8)), Color(0.28, 0.21, 0.15), Vector3(sx * half * f, top + rise * (1.0 - f) + 0.14, 0))
		_p(M.cyl(0.08, 0.08, d + 0.9, 6), LOG_DARK, Vector3(0, top + rise + 0.08, 0), Vector3(PI / 2, 0, 0))
		if chimney:
			for i in 9:
				var y := 0.3 + i * 0.45
				_p(M.box(Vector3(0.7, 0.45, 0.7)), STONE.lightened(0.06 * float(i % 3)) if i % 2 == 0 else STONE.darkened(0.05), Vector3(w * 0.5 + 0.2, y, -d * 0.25))
		if wide_door:
			for i in 3:
				_p(M.box(Vector3(0.6, 0.5, 0.55)), Color(0.6, 0.46, 0.27), Vector3(w * 0.5 + 0.7, 0.25 + (i / 2) * 0.5, 1.0 - (i % 2) * 0.7))

	func _build_woodshed() -> void:
		for p in [Vector2(-1.5, -1.1), Vector2(1.5, -1.1), Vector2(-1.5, 1.1), Vector2(1.5, 1.1)]:
			_p(M.cyl(0.07, 0.08, 2.0 if p.y < 0 else 1.6, 6), LOG_DARK, Vector3(p.x, 1.0 if p.y < 0 else 0.8, p.y))
		for i in 3:
			for j in 4:
				_p(M.cyl(0.08, 0.08, 1.9, 6), LOG.lightened(0.05 * ((i + j) % 2)), Vector3(-0.9 + j * 0.6, 0.12 + i * 0.17, -0.2), Vector3(PI / 2, 0, 0)).scale = Vector3(1, 1, 1)
		_p(M.box(Vector3(3.6, 0.08, 2.8)), Color(0.38, 0.28, 0.2), Vector3(0, 1.85, 0), Vector3(-0.17, 0, 0))

	func _build_rack() -> void:
		for sx in [-1.2, 1.2]:
			for k in [-1, 1]:
				_p(M.cyl(0.04, 0.05, 1.9, 5), LOG_DARK, Vector3(sx, 0.9, k * 0.25), Vector3(k * 0.28, 0, 0))
		_p(M.cyl(0.04, 0.04, 2.6, 5), LOG_DARK, Vector3(0, 1.72, 0), Vector3(0, 0, PI / 2))
		for i in 5:
			_p(M.box(Vector3(0.12, 0.6, 0.03)), Color(0.5, 0.17, 0.14), Vector3(-0.9 + i * 0.45, 1.4, 0))

	func _build_well() -> void:
		for layer in 3:
			for i in 12:
				var a := TAU * (i + 0.5 * layer) / 12.0
				_p(M.box(Vector3(0.42, 0.24, 0.26)), STONE.lightened(0.05 * ((i + layer) % 3)), Vector3(cos(a) * 0.78, 0.12 + layer * 0.24, sin(a) * 0.78), Vector3(0, -a, 0))
		_p(M.cyl(0.66, 0.66, 0.04, 14), Color(0.12, 0.2, 0.24), Vector3(0, 0.45, 0))
		for sx in [-1, 1]:
			_p(M.cyl(0.06, 0.07, 1.9, 6), LOG_DARK, Vector3(sx * 0.95, 0.95, 0))
		_p(M.cyl(0.06, 0.06, 2.1, 6), LOG, Vector3(0, 1.6, 0), Vector3(0, 0, PI / 2))
		_p(M.prism(2.4, 0.7, 1.4), Color(0.36, 0.27, 0.2), Vector3(0, 2.2, 0))
		_p(M.cyl(0.13, 0.11, 0.25, 8), PLANK, Vector3(0.3, 1.1, 0))

	func _build_stockpile() -> void:
		for i in 6:
			var m := M.part(M.box(Vector3(6.0, 0.06, 0.8)), PLANK.lightened(0.04 * (i % 2)), Vector3(0, 0.03, -2.5 + i), self)
			built_parts.append(m)
		for c in [Vector3(-3, 0.55, -3), Vector3(3, 0.55, -3), Vector3(-3, 0.55, 3), Vector3(3, 0.55, 3)]:
			M.part(M.cyl(0.06, 0.07, 1.1, 5), LOG_DARK, c, self)
		# piles that show how much is stored
		piles["food"] = []
		for i in 12:
			var m := M.part(M.box(Vector3(0.6, 0.45, 0.5)), Color(0.62, 0.47, 0.27) if i % 3 else Color(0.8, 0.72, 0.5), Vector3(-2.2 + (i % 4) * 0.68, 0.3 + (i / 8) * 0.46, -2.2 + ((i / 4) % 2) * 0.6), self)
			m.visible = false
			piles["food"].append(m)
		piles["wood"] = []
		for i in 12:
			var m := M.part(M.cyl(0.16, 0.16, 2.2, 7), LOG, Vector3(1.6, 0.2 + (i / 4) * 0.3, -2.4 + (i % 4) * 0.34), self)
			m.rotation.z = PI / 2
			m.visible = false
			piles["wood"].append(m)
		piles["firewood"] = []
		for i in 10:
			var m := M.part(M.box(Vector3(0.9, 0.3, 0.45)), LOG.lightened(0.1), Vector3(-2.0 + (i % 5) * 0.95, 0.2 + (i / 5) * 0.31, 2.2), self)
			m.visible = false
			piles["firewood"].append(m)
		piles["furs"] = []
		for i in 4:
			var m := M.part(M.box(Vector3(0.8, 0.08, 0.6)), Color(0.66, 0.5, 0.33), Vector3(1.8, 0.1 + i * 0.09, 1.4), self)
			m.visible = false
			piles["furs"].append(m)

	func update_piles(stock: Dictionary) -> void:
		var per := {"food": 8.0, "wood": 3.0, "firewood": 5.0, "furs": 2.0}
		for k in piles:
			var n := int(ceil(stock.get(k, 0) / per[k]))
			for i in piles[k].size():
				piles[k][i].visible = i < n

	# ---------------------------------------------------------------- states

	func _blueprint_look(f: float) -> void:
		## While placing, the whole building shows as a see-through ghost. Once placed it starts as
		## a patch of cleared dirt; scaffolding goes up and parts appear bottom-up as work goes in.
		if kind in ["stockpile", "field", "wreck"]:
			return
		if not placed or built:
			for p in built_parts:
				p.visible = true
				p.transparency = 0.0 if built else 0.55
			if dirt:
				dirt.visible = false
			if scaffold and built:
				scaffold.queue_free()
				scaffold = null
			return
		if dirt == null:
			dirt = MeshInstance3D.new()
			dirt.mesh = M.box(Vector3(1, 1, 1))
			dirt.material_override = M.mat(Color(0.32, 0.24, 0.16))
			dirt.scale = Vector3(footprint.x + 0.8, 0.06, footprint.y + 0.8)
			dirt.position.y = -0.01
			add_child(dirt)
			for i in 5:
				var peg := M.part(M.cyl(0.03, 0.03, 0.5, 4), Color(0.75, 0.65, 0.45), Vector3(0, 0.25, 0), self)
				var c: Vector2 = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(0, 1)][i]
				peg.position = Vector3(c.x * footprint.x * 0.5, 0.25, c.y * footprint.y * 0.5)
				dirt.set_meta("peg%d" % i, peg)
		dirt.visible = true
		var solid := int(floor(f * built_parts.size()))
		for i in built_parts.size():
			built_parts[i].visible = i < solid
			built_parts[i].transparency = 0.0
		if f > 0.02 and scaffold == null and kind not in ["fire", "rack"]:
			_build_scaffold()

	func _build_scaffold() -> void:
		scaffold = Node3D.new()
		add_child(scaffold)
		var top: float = 1.5
		for p in built_parts:
			top = maxf(top, p.position.y)
		top = minf(top + 0.3, 5.0)
		var hw := footprint.x * 0.5 + 0.5
		var hd := footprint.y * 0.5 + 0.5
		var pole := Color(0.62, 0.52, 0.36)
		var nx := maxi(2, int(ceil(footprint.x / 2.0)) + 1)
		var nz := maxi(2, int(ceil(footprint.y / 2.0)) + 1)
		for i in nx:
			for sz in [-1, 1]:
				var x := -hw + 2.0 * hw * i / (nx - 1)
				M.part(M.cyl(0.04, 0.05, top, 5), pole, Vector3(x, top * 0.5, sz * hd), scaffold)
		for j in range(1, nz - 1):
			for sx in [-1, 1]:
				var z := -hd + 2.0 * hd * j / (nz - 1)
				M.part(M.cyl(0.04, 0.05, top, 5), pole, Vector3(sx * hw, top * 0.5, z), scaffold)
		var y := 1.2
		while y < top:
			for sz in [-1, 1]:
				M.part(M.box(Vector3(hw * 2.0, 0.05, 0.35)), Color(0.55, 0.45, 0.3), Vector3(0, y, sz * hd), scaffold)
			for sx in [-1, 1]:
				M.part(M.box(Vector3(0.35, 0.05, hd * 2.0)), Color(0.55, 0.45, 0.3), Vector3(sx * hw, y, 0), scaffold)
			y += 1.3
		# a ladder and a cross brace for good measure
		M.part(M.box(Vector3(0.4, minf(top, 2.6), 0.05)), Color(0.5, 0.4, 0.28), Vector3(hw * 0.5, minf(top, 2.6) * 0.5, hd + 0.2), scaffold).rotation.x = -0.2
		var brace := M.part(M.cyl(0.03, 0.03, sqrt(hw * hw * 4.0 + top * top), 4), pole, Vector3(0, top * 0.5, -hd), scaffold)
		brace.rotation.z = atan2(hw * 2.0, top)

	func show_foundation(drop: float) -> void:
		if kind in ["field", "fire", "stockpile", "wreck"]:
			return
		if foundation == null:
			foundation = MeshInstance3D.new()
			foundation.mesh = M.box(Vector3(1, 1, 1))
			foundation.material_override = M.mat(STONE.darkened(0.15) if kind != "tent" else LOG_DARK)
			add_child(foundation)
		var h := drop + 0.25
		foundation.visible = drop > 0.25
		foundation.scale = Vector3(footprint.x * 0.98, h, footprint.y * 0.98)
		foundation.position = Vector3(0, -h * 0.5 - 0.04, 0)

	func clear_ghost() -> void:
		for c in find_children("*", "MeshInstance3D", true, false):
			c.material_overlay = null

	func set_ghost_ok(ok: bool) -> void:
		if _ok_mat == null:
			_ok_mat = StandardMaterial3D.new()
			_ok_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_ok_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_ok_mat.albedo_color = Color(0.3, 1.0, 0.35, 0.35)
			_bad_mat = _ok_mat.duplicate()
			_bad_mat.albedo_color = Color(1.0, 0.15, 0.1, 0.55)
		for c in find_children("*", "MeshInstance3D", true, false):
			c.material_overlay = _ok_mat if ok else _bad_mat

	func finish() -> void:
		built = true
		progress = work_needed
		_blueprint_look(1.0)

	func set_build_fraction(f: float) -> void:
		if kind == "field":
			return
		if kind == "wreck":
			for c in get_children():
				c.scale = Vector3(1, maxf(0.15, 1.0 - f), 1)
			return
		_blueprint_look(f)

	func is_lit() -> bool:
		return kind == "fire" and built and fuel > 0.0

	func update_fire(lit: bool, night: float) -> void:
		for f in flames:
			f.visible = lit
			if lit:
				f.scale = Vector3.ONE * randf_range(0.85, 1.15)
		light.light_energy = (0.6 + night * 2.4) * randf_range(0.9, 1.1) if lit else 0.0
		smoke.emitting = lit

	func update_crops() -> void:
		for i in crop_parts.size():
			var c: MeshInstance3D = crop_parts[i]
			c.visible = sown
			if sown:
				var g := clampf(growth, 0.12, 1.0)
				c.scale = Vector3(1.2, g * 1.8, 1.2)
				c.material_override = M.mat(Color(0.45, 0.62, 0.22).lerp(Color(0.86, 0.72, 0.34), clampf((growth - 0.6) * 2.5, 0, 1)))

	func describe() -> String:
		var s := label
		if kind == "stockpile":
			return "Stockpile\nFood %d · Wood %d · Firewood %d · Furs %d" % [Game.stock.food, Game.stock.wood, Game.stock.firewood, Game.stock.furs]
		if kind == "wreck":
			return "The ship, drawn ashore\nBeing broken up: %d%%. Builders do this work." % int(progress / work_needed * 100)
		if kind == "field":
			if not sown:
				return "Field (not sown)\nAny settler can sow it; skilled farmers are faster and grow more.\nSoil fertility x%.1f · sown %d%%" % [fertility, int(sow_progress / work_needed * 100)]
			return "Field\n%s · growth %d%%\nSoil fertility x%.1f%s" % ["Ripe, ready to harvest" if ripe else "Growing", int(growth * 100), fertility, " (rich: watch for blight)" if fertility > 1.2 else ""]
		if not built:
			s += " (blueprint)\n"
			if wood_needed > 0:
				s += "Wood delivered %d / %d\n" % [wood_delivered, wood_needed]
			s += "Built %d%%" % int(progress / work_needed * 100)
			return s
		match kind:
			"fire":
				return "Fire pit\n%s · firewood for %.1f more hours\nWarms anyone within about 7 m" % ["Burning" if fuel > 0 else "Out", fuel]
			"warehouse":
				return "Warehouse\nKeeps up to 120 food dry and safe from spoiling."
			"woodshed":
				return "Woodshed\nKeeps up to 60 firewood dry when storms come."
			"rack":
				return "Drying rack\nHunters smoke and dry venison here: each deer gives 2 more food."
			"well":
				return "Well\nClean water close to camp lifts everyone's mood."
		if beds > 0:
			var names := []
			for o in owners:
				names.append(o.data["name"])
			s += "\nSleeps %d · %s" % [beds, ", ".join(names) if names.size() else "nobody yet"]
		return s


class LandmarkObj extends WorldObj:
	var discovered := false
	var text := ""
	var mood_name := ""

	func setup(t: String, rng: RandomNumberGenerator) -> void:
		kind = "landmark"
		match t:
			"oak":
				label = "The Giant Oak"
				text = "A scout found an enormous old oak standing alone. Settlers who visit it feel at home here."
				M.part(M.cyl(0.6, 1.0, 5.0), Color(0.33, 0.24, 0.16), Vector3(0, 2.5, 0), self)
				M.part(M.sphere(3.6, 10), Color(0.27, 0.42, 0.2), Vector3(0, 7.0, 0), self)
				M.part(M.sphere(2.6, 10), Color(0.32, 0.48, 0.22), Vector3(2.0, 7.8, 1.0), self)
			"salt":
				label = "Salt lick"
				text = "Deer tracks everywhere around a salt lick. More deer will wander nearby."
				M.part(M.box(Vector3(2.0, 0.6, 1.4)), Color(0.86, 0.84, 0.78), Vector3(0, 0.3, 0), self)
			"spire":
				label = "Stone spire"
				text = "A tall finger of rock you can see from the beach. A good landmark for finding the way home."
				M.part(M.cyl(0.6, 1.4, 9.0, 7), Color(0.55, 0.53, 0.5), Vector3(0, 4.5, 0), self)
				M.part(M.cyl(0.2, 0.6, 2.0, 7), Color(0.5, 0.48, 0.45), Vector3(0, 10.0, 0), self)
			"wolf":
				label = "Wolf tracks"
				text = "A hunter found fresh wolf prints. The area is marked as dangerous on the map."
				for i in 6:
					M.part(M.cyl(0.18, 0.18, 0.04, 6), Color(0.25, 0.2, 0.15), Vector3(i * 0.6 - 1.5, 0.04, sin(i) * 0.4), self)
				var ring := MeshInstance3D.new()
				var tm := TorusMesh.new()
				tm.inner_radius = 11.6
				tm.outer_radius = 12.0
				ring.mesh = tm
				ring.material_override = M.mat(Color(0.7, 0.12, 0.08))
				ring.position.y = 0.3
				add_child(ring)

	func describe() -> String:
		return "%s\n%s" % [label, text]
