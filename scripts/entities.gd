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
	var species := ""          # pine, oak or birch
	var base_scale := 1.0
	var marker: Node3D
	var body: MeshInstance3D
	var stake: MeshInstance3D

	const SPECIES := {
		"pine": {"name": "Pine", "logs": 3, "grow_days": 10.0},
		"oak": {"name": "Oak", "logs": 4, "grow_days": 14.0},
		"birch": {"name": "Birch", "logs": 2, "grow_days": 5.0},
	}

	func setup(rng: RandomNumberGenerator, is_pine: bool, sp: String = "") -> void:
		kind = "tree"
		pine = is_pine
		species = sp if sp != "" else ("pine" if is_pine else "oak")
		pine = species == "pine"
		label = "%s tree" % SPECIES[species]["name"]
		base_scale = rng.randf_range(0.8, 1.3)
		body = MeshInstance3D.new()
		body.mesh = M.birch_mesh(rng.randi() % 6) if species == "birch" else M.tree_mesh(pine, rng.randi() % 6)
		body.visibility_range_end = 280.0
		add_child(body)
		rotation.y = rng.randf() * TAU
		# marked for felling: an axe above the tree and a red slash painted on the trunk
		marker = Node3D.new()
		marker.visible = false
		add_child(marker)
		var axe := Sprite3D.new()
		axe.texture = Icons.get_icon("axe", 48)
		axe.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		axe.pixel_size = 0.022
		axe.no_depth_test = true
		axe.render_priority = 2
		axe.position.y = 6.2 if pine else 5.4
		axe.visibility_range_end = 140.0
		marker.add_child(axe)
		var slash := M.part(M.box(Vector3(0.36, 0.1, 0.36)), Color(0.85, 0.12, 0.08), Vector3(0, 1.1, 0), marker)
		slash.rotation = Vector3(0.0, 0.3, 0.35)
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
		label = "Young %s" % SPECIES[species]["name"].to_lower()
		set_growth(growth)

	func set_growth(g: float) -> void:
		growth = clampf(g, 0.0, 1.0)
		scale = Vector3.ONE * base_scale * (0.2 + 0.8 * growth)
		logs = maxi(1, int(round(float(SPECIES[species]["logs"]) * growth)))
		if growth >= 1.0 and label.begins_with("Young"):
			label = "%s tree" % SPECIES[species]["name"]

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
		var pick := Sprite3D.new()
		pick.texture = Icons.get_icon("berries", 48)
		pick.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		pick.pixel_size = 0.016
		pick.no_depth_test = true
		pick.position.y = 1.6
		pick.visibility_range_end = 120.0
		flag.add_child(pick)
		scale = Vector3.ONE * rng.randf_range(0.85, 1.2)

	func set_marked(on: bool) -> void:
		marked = on
		flag.visible = on

	func update_look() -> void:
		for i in dots.size():
			dots[i].visible = i < berries * 3

	func describe() -> String:
		return "Berry bush\n%s\n%s" % ["%d handfuls of berries" % berries if berries > 0 else "Picked clean; regrowing", "Marked: foragers will pick it" if marked else "Not marked. Paint a Harvest zone to have it picked."]


class ItemObj extends WorldObj:
	var amount := 1
	var resource := ""   # stock key it turns into: food, wood, furs, firewood
	var food_kind := ""  # for food: stores, meat, berries, or a crop
	var badge: Sprite3D

	func set_crop(crop: String) -> void:
		## A harvested crop: sheaves of wheat, sacks of potatoes, baskets of beans, heads of cabbage.
		food_kind = crop
		for c in get_children():
			if c != badge:
				c.queue_free()
		match crop:
			"wheat":
				label = "Sheaf of wheat"
				M.part(M.cyl(0.12, 0.22, 0.75, 7), Color(0.86, 0.73, 0.38), Vector3(0, 0.38, 0), self)
				M.part(M.cyl(0.25, 0.14, 0.3, 7), Color(0.92, 0.8, 0.45), Vector3(0, 0.88, 0), self)
				M.part(M.cyl(0.13, 0.13, 0.06, 7), Color(0.55, 0.4, 0.2), Vector3(0, 0.55, 0), self)
			"potatoes":
				label = "Sack of potatoes"
				M.part(M.sphere(0.32, 8), Color(0.62, 0.5, 0.32), Vector3(0, 0.3, 0), self).scale = Vector3(1, 1.2, 1)
				M.part(M.cyl(0.08, 0.12, 0.16, 6), Color(0.55, 0.44, 0.28), Vector3(0, 0.68, 0), self)
				for i in 3:
					M.part(M.sphere(0.08, 6), Color(0.72, 0.56, 0.32), Vector3(0.35 + i * 0.1, 0.07, 0.15 - i * 0.1), self)
			"beans":
				label = "Basket of beans"
				M.part(M.cyl(0.32, 0.24, 0.35, 10), Color(0.62, 0.48, 0.28), Vector3(0, 0.18, 0), self)
				M.part(M.cyl(0.3, 0.3, 0.06, 10), Color(0.45, 0.62, 0.25), Vector3(0, 0.36, 0), self)
			"cabbage":
				label = "Cabbages"
				for i in 3:
					M.part(M.sphere(0.2, 8), Color(0.45, 0.68, 0.32).lightened(i * 0.06), Vector3(-0.2 + i * 0.2, 0.18, (i % 2) * 0.18), self)
		badge.texture = Icons.get_icon(crop, 32)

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
				food_kind = "stores"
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
				food_kind = "meat"
				amount = 6
				M.part(M.box(Vector3(0.9, 0.08, 0.6)), Color(0.62, 0.46, 0.3), Vector3(0, 0.04, 0), self)
				M.part(M.sphere(0.22, 7), Color(0.6, 0.22, 0.2), Vector3(-0.15, 0.18, 0), self).scale = Vector3(1.3, 0.7, 1)
				M.part(M.sphere(0.18, 7), Color(0.65, 0.28, 0.24), Vector3(0.2, 0.15, 0.05), self).scale = Vector3(1.2, 0.7, 1)
			"grain":
				label = "Sheaf of grain"
				resource = "food"
				food_kind = "wheat"
				amount = 5
				M.part(M.cyl(0.12, 0.22, 0.75, 7), Color(0.86, 0.73, 0.38), Vector3(0, 0.38, 0), self)
				M.part(M.cyl(0.25, 0.14, 0.3, 7), Color(0.92, 0.8, 0.45), Vector3(0, 0.88, 0), self)
				M.part(M.cyl(0.13, 0.13, 0.06, 7), Color(0.55, 0.4, 0.2), Vector3(0, 0.55, 0), self)
		badge = Sprite3D.new()
		var ic: String = {"wood": "wood", "firewood": "firewood", "food": "food"}.get(resource, "food")
		if food_kind == "meat":
			ic = "meat"
		badge.texture = Icons.get_icon(ic, 32)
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
	var chimney_tops: Array = []      # where chimney smoke rises
	var chimney_smoke: Array = []
	var house_fuel := 0.0             # hours of firewood in the stove
	var stair_depth := 0.0
	var dismantle_icon: Sprite3D
	# field
	var growth := 0.0
	var sown := false
	var ripe := false
	var crop_parts: Array = []
	var sow_progress := 0.0
	var fertility := 1.0
	var crop := "wheat"
	var soil_bonus := 0.0       # beans leave the soil better for the next crop
	# upgrades: the new building goes up around the old one, which stays in use until it's done
	var upgrade_of: Node = null
	var next_crop := ""          # fields: what to sow after this harvest
	var goods := 0               # eggs, milk, rabbits, berries or fruit waiting to be collected
	var goods_kind := ""
	var age := 0.0               # days since finished (orchards take time to bear)
	var goods_parts: Array = []
	var dismantle := false       # marked to be taken down for half its wood
	var dismantle_progress := 0.0
	var glow: Node3D            # lit windows when people are home at night
	var chop_spot := Vector3.ZERO   # woodshed: where the chopping block stands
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
	const CANVAS := Color(0.66, 0.6, 0.48)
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
			"house":
				label = "Timber house"
				work_needed = 14.0
				wood_needed = 30
				beds = 6
				shelter_warmth = 18.0
				footprint = Vector2(5.8, 6.6)
				_build_timber_house(5.6, 6.4)
			"study":
				label = "Study"
				work_needed = 5.0
				wood_needed = 8
				footprint = Vector2(3.6, 3.8)
				_build_study()
			"workshop":
				label = "Workshop"
				work_needed = 4.0
				wood_needed = 6
				footprint = Vector2(3.6, 2.6)
				_build_workshop()
			"dock":
				label = "Fishing dock"
				work_needed = 6.0
				wood_needed = 12
				footprint = Vector2(2.6, 9.0)
				_build_dock()
			"hall":
				label = "Mess hall"
				work_needed = 14.0
				wood_needed = 30
				footprint = Vector2(6.6, 8.4)
				_build_hall()
			"church":
				label = "Church"
				work_needed = 16.0
				wood_needed = 32
				footprint = Vector2(5.0, 7.6)
				_build_church()
			"cemetery":
				label = "Cemetery"
				work_needed = 3.0
				wood_needed = 6
				footprint = Vector2(6.0, 6.0)
				_build_cemetery()
			"kitchen":
				label = "Kitchen"
				work_needed = 10.0
				wood_needed = 20
				footprint = Vector2(4.4, 4.6)
				_build_kitchen()
			"coop":
				label = "Chicken coop"
				work_needed = 5.0
				wood_needed = 10
				footprint = Vector2(4.4, 4.0)
				goods_kind = "eggs"
				_build_coop()
			"goatpen":
				label = "Goat pen"
				work_needed = 6.0
				wood_needed = 14
				footprint = Vector2(7.0, 6.0)
				goods_kind = "milk"
				_build_goatpen()
			"snares":
				label = "Snare line"
				work_needed = 1.5
				wood_needed = 2
				footprint = Vector2(3.0, 3.0)
				goods_kind = "rabbit"
				_build_snares()
			"berryfield":
				label = "Berry field"
				work_needed = 6.0
				wood_needed = 0
				footprint = Vector2(8.0, 6.0)
				goods_kind = "berries"
				_build_berryfield()
			"orchard":
				label = "Orchard"
				work_needed = 8.0
				wood_needed = 4
				footprint = Vector2(10.0, 10.0)
				goods_kind = "fruit"
				_build_orchard()
			"forester":
				label = "Forester's lodge"
				work_needed = 6.0
				wood_needed = 12
				footprint = Vector2(3.6, 3.4)
				_build_forester()
			"post":
				label = "Trading post"
				work_needed = 10.0
				wood_needed = 22
				footprint = Vector2(5.6, 5.4)
				_build_post()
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
				set_field_size(Vector2(8, 8))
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
		# the doorway: a dark opening between the tied-back flaps
		_p(M.prism(1.05, 1.25, 0.02), Color(0.12, 0.09, 0.07), Vector3(0, 0.63, 1.38))
		for sx in [-1, 1]:
			_p(M.cyl(0.012, 0.012, 0.3, 4), Color(0.7, 0.6, 0.45), Vector3(sx * 0.62, 0.75, 1.5), Vector3(0, 0, PI / 2))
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
		# door and window on the front (+z), a window at the back
		_door(Vector3(0.6 if not wide_door else 0.0, 0.0, d * 0.5 + 0.17), 1.7 if wide_door else 0.95, 1.85, wide_door)
		if not wide_door:
			_window(Vector3(-1.1, 1.3, d * 0.5 + 0.16), 0.7, 0.6, 1)
			_window(Vector3(0.0, 1.3, -d * 0.5 - 0.16), 0.7, 0.6, -1)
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
			chimney_tops.append(Vector3(w * 0.5 + 0.2, 4.4, -d * 0.25))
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
		# board walls with gaps for air (firewood dries better), and a door on the front
		var board := Color(0.5, 0.37, 0.24)
		for i in 9:
			_p(M.box(Vector3(0.3, 1.9, 0.04)), board.lightened(0.04 * (i % 2)), Vector3(-1.45 + i * 0.36, 0.95, -1.12))
		for sx in [-1, 1]:
			for i in 6:
				var h := 1.85 - i * 0.05
				_p(M.box(Vector3(0.04, h, 0.3)), board.darkened(0.04 * (i % 2)), Vector3(sx * 1.52, h * 0.5, -0.95 + i * 0.37))
		for i in 6:
			if i == 3 or i == 4:
				continue
			_p(M.box(Vector3(0.3, 1.55, 0.04)), board.lightened(0.04 * (i % 2)), Vector3(-1.45 + i * 0.36 + (0.36 if i > 4 else 0.0), 0.78, 1.12))
		_p(M.box(Vector3(0.3, 1.55, 0.04)), board, Vector3(1.43, 0.78, 1.12))
		_door(Vector3(0.0 + 0.36 * 0.5 + 0.18, 0.0, 1.16), 0.8, 1.55, false)
		# the chopping block out front, with an axe sunk in it and split wood scattered round
		chop_spot = Vector3(1.0, 0, 2.3)
		_p(M.cyl(0.32, 0.36, 0.55, 9), LOG, chop_spot + Vector3(0, 0.27, 0))
		_p(M.cyl(0.3, 0.3, 0.02, 9), Color(0.78, 0.62, 0.4), chop_spot + Vector3(0, 0.56, 0))
		_p(M.cyl(0.025, 0.025, 0.7, 5), Color(0.55, 0.4, 0.25), chop_spot + Vector3(0.1, 0.85, 0), Vector3(0, 0, -0.5))
		_p(M.box(Vector3(0.05, 0.16, 0.22)), Color(0.55, 0.57, 0.6), chop_spot + Vector3(-0.04, 0.6, 0), Vector3(0, 0, -0.5))
		for i in 4:
			var a := 0.6 + i * 1.3
			_p(M.prism(0.22, 0.16, 0.5), LOG.lightened(0.18), chop_spot + Vector3(cos(a) * 0.7, 0.08, sin(a) * 0.6), Vector3(PI / 2, a, 0))

	func _build_rack() -> void:
		## Two A-frames carry a ridge pole and two rails; strips of venison and split fish hang
		## over a low smouldering bed of embers that smokes them.
		var pole := Color(0.42, 0.3, 0.19)
		for sx in [-1.25, 1.25]:
			for k in [-1, 1]:
				_p(M.cyl(0.045, 0.06, 2.1, 6), pole, Vector3(sx, 0.98, k * 0.36), Vector3(k * 0.36, 0, 0))
			_p(M.cyl(0.03, 0.03, 0.75, 5), pole, Vector3(sx, 0.55, 0), Vector3(PI / 2, 0, 0))
		_p(M.cyl(0.05, 0.05, 2.9, 6), LOG_DARK, Vector3(0, 1.9, 0), Vector3(0, 0, PI / 2))
		for k in [-1, 1]:
			_p(M.cyl(0.03, 0.03, 2.8, 5), pole, Vector3(0, 1.35, k * 0.22), Vector3(0, 0, PI / 2))
		for i in 7:
			var x := -1.0 + i * 0.33
			var z := 0.22 if i % 2 == 0 else -0.22
			var y := 1.35
			if i % 3 == 2:
				# a split fish, silver skin out
				_p(M.box(Vector3(0.14, 0.42, 0.02)), Color(0.72, 0.74, 0.76), Vector3(x, y - 0.25, z))
				_p(M.box(Vector3(0.12, 0.38, 0.025)), Color(0.85, 0.5, 0.38), Vector3(x, y - 0.25, z + 0.012))
				_p(M.prism(0.18, 0.1, 0.02), Color(0.6, 0.62, 0.64), Vector3(x, y - 0.5, z), Vector3(0, 0, PI))
			else:
				var l := 0.4 + (i % 2) * 0.15
				_p(M.box(Vector3(0.11, l, 0.04)), Color(0.48, 0.14, 0.11).lightened((i % 2) * 0.06), Vector3(x, y - l * 0.5 - 0.02, z))
				_p(M.box(Vector3(0.11, 0.06, 0.05)), Color(0.85, 0.8, 0.7), Vector3(x, y - l * 0.6, z))
			_p(M.cyl(0.006, 0.006, 0.08, 3), Color(0.75, 0.7, 0.6), Vector3(x, y - 0.02, z))
		# smoke bed: a ring of stones round a glowing heap
		for i in 7:
			var a := TAU * i / 7.0
			_p(M.box(Vector3(0.22, 0.14, 0.18)), STONE, Vector3(cos(a) * 0.5, 0.07, sin(a) * 0.28), Vector3(0, -a, 0))
		var ember := _p(M.sphere(0.32, 8), Color(0.55, 0.2, 0.08), Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(1.2, 0.3, 0.7))
		var em: StandardMaterial3D = ember.material_override.duplicate()
		em.emission_enabled = true
		em.emission = Color(1.0, 0.35, 0.08)
		em.emission_energy_multiplier = 0.8
		ember.material_override = em
		smoke = CPUParticles3D.new()
		smoke.amount = 8
		smoke.lifetime = 3.5
		smoke.emitting = false
		smoke.direction = Vector3(0, 1, 0)
		smoke.spread = 25.0
		smoke.initial_velocity_min = 0.3
		smoke.initial_velocity_max = 0.6
		smoke.gravity = Vector3(0.2, 0.1, 0)
		smoke.scale_amount_min = 0.5
		smoke.scale_amount_max = 0.9
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.albedo_color = Color(0.7, 0.7, 0.68, 0.14)
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		smoke.mesh = M.sphere(0.5, 6)
		smoke.material_override = sm
		smoke.position.y = 0.3
		add_child(smoke)

	func _build_study() -> void:
		## A small log hut with a stove: books, a desk by the window and a lamp that burns late.
		_build_log_house(3.4, 3.6, 6, true, false)
		# a slate board by the door with chalked figures
		_p(M.box(Vector3(0.7, 0.5, 0.05)), Color(0.2, 0.22, 0.24), Vector3(-1.1, 1.0, 1.98))
		_p(M.box(Vector3(0.78, 0.06, 0.07)), LOG_DARK, Vector3(-1.1, 1.27, 1.99))
		for k in 3:
			_p(M.box(Vector3(0.4 - k * 0.08, 0.02, 0.01)), Color(0.9, 0.9, 0.85), Vector3(-1.15, 1.12 - k * 0.1, 2.01))
		_p(M.cyl(0.03, 0.03, 0.9, 5), LOG_DARK, Vector3(-1.4, 0.45, 1.98))
		_p(M.cyl(0.03, 0.03, 0.9, 5), LOG_DARK, Vector3(-0.8, 0.45, 1.98))

	func _build_workshop() -> void:
		## The old workbench grown into a workshop: bench, vice and tools, a grindstone,
		## a rack of new handles and an anvil on a stump. Tools for everyone are made here.
		_build_workbench()
		_p(M.cyl(0.32, 0.32, 0.1, 12), Color(0.6, 0.58, 0.52), Vector3(1.75, 0.7, 0.6), Vector3(PI / 2, 0, 0))
		for sx in [-1, 1]:
			_p(M.box(Vector3(0.06, 0.7, 0.06)), LOG_DARK, Vector3(1.75, 0.35, 0.6 + sx * 0.12))
		_p(M.cyl(0.3, 0.34, 0.6, 9), LOG, Vector3(-1.85, 0.3, 0.7))
		_p(M.box(Vector3(0.5, 0.18, 0.2)), Color(0.25, 0.25, 0.28), Vector3(-1.85, 0.68, 0.7))
		_p(M.prism(0.2, 0.15, 0.2), Color(0.25, 0.25, 0.28), Vector3(-1.55, 0.7, 0.7), Vector3(0, 0, -PI / 2))
		for k in 5:
			_p(M.cyl(0.025, 0.025, 1.0, 5), Color(0.62, 0.48, 0.3), Vector3(-0.8 + k * 0.18, 1.55, -0.82), Vector3(0.15, 0, 0))

	func _build_dock() -> void:
		## A plank pier on posts running out over the water, with a rowboat, a net rack and barrels.
		## Its front (+z) reaches out to sea.
		var plank := Color(0.5, 0.38, 0.25)
		for k in 5:
			var z := -4.0 + k * 2.0
			for sx in [-1, 1]:
				_p(M.cyl(0.11, 0.13, 3.4, 6), LOG_DARK, Vector3(sx * 1.1, -0.9, z))
		for k in 22:
			_p(M.box(Vector3(2.5, 0.07, 0.38)), plank.lightened(0.05 * float(k % 3)), Vector3(0, 0.75, -4.3 + k * 0.41))
		for sx in [-1, 1]:
			_p(M.box(Vector3(0.12, 0.12, 9.0)), LOG_DARK, Vector3(sx * 1.15, 0.66, 0))
		# rail along one side
		for k in 5:
			_p(M.cyl(0.04, 0.04, 0.9, 5), LOG_DARK, Vector3(1.15, 1.2, -4.0 + k * 2.0))
		_p(M.cyl(0.035, 0.035, 8.2, 5), LOG, Vector3(1.15, 1.6, 0), Vector3(PI / 2, 0, 0))
		# rowboat tied alongside
		var boat := Color(0.42, 0.3, 0.2)
		_p(M.box(Vector3(1.0, 0.35, 2.8)), boat, Vector3(-1.9, 0.05, 2.2))
		_p(M.prism(1.0, 0.35, 0.8), boat, Vector3(-1.9, 0.05, 3.9), Vector3(PI / 2, 0, 0))
		_p(M.box(Vector3(0.9, 0.04, 0.2)), plank, Vector3(-1.9, 0.22, 2.0))
		_p(M.cyl(0.02, 0.02, 1.6, 4), Color(0.75, 0.68, 0.5), Vector3(-1.4, 0.4, 1.0), Vector3(0.6, 0, 1.2))
		# net drying on a frame at the land end, barrels and a fish basket
		for sx in [-0.8, 0.8]:
			_p(M.cyl(0.04, 0.04, 1.6, 5), LOG_DARK, Vector3(sx, 1.55, -3.6))
		_p(M.box(Vector3(1.6, 0.9, 0.02)), Color(0.6, 0.55, 0.42), Vector3(0, 1.75, -3.6))
		for k in 2:
			_p(M.cyl(0.25, 0.25, 0.6, 9), Color(0.48, 0.34, 0.2), Vector3(0.6 + k * 0.4, 1.08, -2.0 + k * 0.5))
		_p(M.cyl(0.25, 0.2, 0.3, 8), Color(0.65, 0.55, 0.35), Vector3(-0.6, 0.93, 3.6))
		goods_kind = "fish"
		_add_goods_spot(Vector3(-0.6, 1.0, 3.6), Color(0.6, 0.66, 0.72), 0.1, 0.18)

	func _build_hall() -> void:
		## A long log hall with a wide door and two chimneys: everyone eats together here.
		_build_log_house(6.4, 8.2, 8, true, true)
		_window(Vector3(-2.2, 1.3, 4.26), 0.8, 0.6, 1)
		_window(Vector3(2.2, 1.3, 4.26), 0.8, 0.6, 1)
		for i in 9:
			_p(M.box(Vector3(0.7, 0.45, 0.7)), STONE.darkened(0.05 * float(i % 2)), Vector3(-3.4, 0.3 + i * 0.45, 2.0))
		chimney_tops.append(Vector3(-3.4, 4.4, 2.0))
		# a bench by the door and a bell on a post to call people in
		_p(M.box(Vector3(1.6, 0.08, 0.35)), LOG, Vector3(-2.2, 0.45, 4.9))
		for sx in [-0.7, 0.7]:
			_p(M.box(Vector3(0.08, 0.45, 0.3)), LOG_DARK, Vector3(-2.2 + sx, 0.22, 4.9))
		_p(M.cyl(0.06, 0.07, 2.2, 6), LOG_DARK, Vector3(3.4, 1.1, 4.8))
		_p(M.box(Vector3(0.5, 0.06, 0.06)), LOG_DARK, Vector3(3.2, 2.1, 4.8))
		_p(M.cyl(0.06, 0.13, 0.2, 8), Color(0.65, 0.5, 0.25), Vector3(3.05, 1.95, 4.8))

	func _build_church() -> void:
		## A tall plank church with a steep roof, a bell tower and steeple over the door.
		var wall := Color(0.82, 0.78, 0.68)
		var trim := Color(0.32, 0.22, 0.14)
		var w := 4.6
		var d := 7.2
		var wall_h := 3.2
		_p(M.box(Vector3(w + 0.3, 0.35, d + 0.3)), STONE, Vector3(0, 0.17, 0))
		for sz in [-1, 1]:
			_p(M.box(Vector3(w, wall_h, 0.16)), wall, Vector3(0, 0.35 + wall_h * 0.5, sz * d * 0.5))
		for sx in [-1, 1]:
			_p(M.box(Vector3(0.16, wall_h, d)), wall.darkened(0.06), Vector3(sx * w * 0.5, 0.35 + wall_h * 0.5, 0))
			for k in 3:
				_p(M.box(Vector3(0.06, 1.3, 0.55)), Color(0.28, 0.34, 0.42), Vector3(sx * (w * 0.5 + 0.05), 2.1, -2.2 + k * 2.2))
				_p(M.prism(0.55, 0.3, 0.06), trim, Vector3(sx * (w * 0.5 + 0.06), 2.9, -2.2 + k * 2.2), Vector3(0, PI / 2, 0))
		for i in 8:
			_p(M.box(Vector3(0.05, wall_h, 0.04)), wall.darkened(0.15), Vector3(-w * 0.5 + 0.3 + i * 0.57, 0.35 + wall_h * 0.5, d * 0.5 + 0.09))
		var top := 0.35 + wall_h
		var rise := w * 0.75
		for sz in [-1, 1]:
			_p(M.prism(w + 0.2, rise, 0.16), wall, Vector3(0, top + rise * 0.5, sz * d * 0.5))
		var half := w * 0.5 + 0.3
		var ang := atan2(rise, w * 0.5)
		var slope := sqrt(half * half + rise * rise)
		for sx in [-1, 1]:
			_p(M.box(Vector3(slope, 0.1, d + 0.6)), Color(0.3, 0.24, 0.2), Vector3(sx * half * 0.5, top + rise * 0.5 + 0.06, 0), Vector3(0, 0, -sx * ang))
		# bell tower and steeple over the front
		var tz := d * 0.5 - 0.7
		_p(M.box(Vector3(1.4, 1.6, 1.4)), wall, Vector3(0, top + rise + 0.3, tz))
		for sx in [-1, 1]:
			_p(M.box(Vector3(0.05, 0.7, 0.5)), Color(0.15, 0.12, 0.1), Vector3(sx * 0.71, top + rise + 0.5, tz))
		_p(M.cyl(0.12, 0.2, 0.3, 8), Color(0.65, 0.5, 0.25), Vector3(0, top + rise + 0.5, tz))
		_p(M.cyl(0.0, 1.05, 2.6, 4), Color(0.3, 0.24, 0.2), Vector3(0, top + rise + 2.4, tz), Vector3(0, PI / 4, 0))
		_p(M.box(Vector3(0.06, 0.7, 0.06)), trim, Vector3(0, top + rise + 4.0, tz))
		_p(M.box(Vector3(0.4, 0.06, 0.06)), trim, Vector3(0, top + rise + 4.1, tz))
		_door(Vector3(0, 0.35, d * 0.5 + 0.1), 1.5, 2.3, true)
		_window(Vector3(0, 3.0, d * 0.5 + 0.1), 0.6, 0.7, 1)

	func _build_cemetery() -> void:
		## A low picket fence with a gate; wooden markers are added as graves are dug.
		var pale := Color(0.72, 0.66, 0.55)
		for side in 4:
			for k in 13:
				var t := -2.9 + k * 0.48
				if side == 0 and absf(t) < 0.6:
					continue
				var p := Vector3(t, 0.4, 3.0) if side == 0 else (Vector3(t, 0.4, -3.0) if side == 1 else Vector3(3.0 * (1 if side == 2 else -1), 0.4, t))
				_p(M.box(Vector3(0.08, 0.8, 0.08)), pale, p)
		for sz in [-3.0, 3.0]:
			for y in [0.25, 0.6]:
				_p(M.box(Vector3(6.0, 0.06, 0.04)), pale.darkened(0.1), Vector3(0, y, sz))
		for sx in [-3.0, 3.0]:
			for y in [0.25, 0.6]:
				_p(M.box(Vector3(0.04, 0.06, 6.0)), pale.darkened(0.1), Vector3(sx, y, 0))
		for sx in [-0.65, 0.65]:
			_p(M.box(Vector3(0.14, 1.4, 0.14)), LOG_DARK, Vector3(sx, 0.7, 3.0))
		_p(M.box(Vector3(1.44, 0.12, 0.14)), LOG_DARK, Vector3(0, 1.4, 3.0))
		# a young yew in the corner
		_p(M.cyl(0.08, 0.1, 1.0, 6), LOG_DARK, Vector3(-2.2, 0.5, -2.2))
		_p(M.sphere(0.8, 8), Color(0.2, 0.32, 0.18), Vector3(-2.2, 1.5, -2.2))

	func add_grave(n: int) -> void:
		var x := -1.6 + float(n % 4) * 1.1
		var z := -1.4 + float(n / 4) * 1.5
		M.part(M.box(Vector3(0.7, 0.1, 1.3)), Color(0.36, 0.26, 0.18), Vector3(x, 0.05, z), self)
		M.part(M.box(Vector3(0.08, 0.8, 0.08)), Color(0.55, 0.42, 0.28), Vector3(x, 0.4, z - 0.6), self)
		M.part(M.box(Vector3(0.45, 0.08, 0.08)), Color(0.55, 0.42, 0.28), Vector3(x, 0.6, z - 0.6), self)

	func _build_post() -> void:
		## The Company's trading post: a log store with a deep porch, a counter, crates
		## and a flagpole flying the Company colours, so the ship knows where to put in.
		_build_log_house(5.0, 4.2, 7, false, false)
		for sx in [-2.4, 0.0, 2.4]:
			_p(M.cyl(0.08, 0.09, 2.3, 6), LOG_DARK, Vector3(sx, 1.15, 3.4))
		_p(M.box(Vector3(5.4, 0.08, 1.6)), Color(0.36, 0.27, 0.2), Vector3(0, 2.3, 2.85), Vector3(-0.15, 0, 0))
		_p(M.box(Vector3(5.2, 0.08, 1.3)), Color(0.5, 0.38, 0.25), Vector3(0, 0.08, 2.8))
		_p(M.box(Vector3(1.6, 0.9, 0.5)), LOG, Vector3(-1.5, 0.5, 2.6))
		for k in 3:
			_p(M.box(Vector3(0.6, 0.5, 0.55)), Color(0.6, 0.46, 0.27), Vector3(1.6 + (k % 2) * 0.3, 0.33 + (k / 2) * 0.5, 2.7 - (k % 2) * 0.1))
		_p(M.cyl(0.05, 0.07, 6.0, 6), LOG_DARK, Vector3(2.9, 3.0, -1.6))
		_p(M.box(Vector3(0.04, 0.7, 1.1)), Color(0.15, 0.3, 0.55), Vector3(2.9, 5.55, -1.0))
		_p(M.box(Vector3(0.045, 0.2, 1.1)), Color(0.85, 0.8, 0.7), Vector3(2.9, 5.55, -1.0))

	func _build_kitchen() -> void:
		## A squat log kitchen with a big stone chimney, a woodpile and a water barrel.
		_build_log_house(4.2, 4.4, 6, true, false)
		for i in 4:
			_p(M.box(Vector3(0.9, 0.5, 0.9)), STONE.darkened(0.04 * float(i % 2)), Vector3(-2.4, 4.0 + i * 0.5, 0.6))
		chimney_tops.append(Vector3(-2.4, 6.0, 0.6))
		for i in 3:
			for j in 4:
				_p(M.cyl(0.08, 0.08, 0.5, 6), LOG.lightened(0.15), Vector3(1.0 + j * 0.18, 0.1 + i * 0.16, 2.6), Vector3(PI / 2, 0, 0))
		_p(M.cyl(0.3, 0.3, 0.7, 10), Color(0.45, 0.32, 0.2), Vector3(-1.5, 0.35, 2.6))
		_p(M.cyl(0.27, 0.27, 0.02, 10), Color(0.3, 0.42, 0.5), Vector3(-1.5, 0.7, 2.6))

	func _build_coop() -> void:
		## A little raised hen house with a ramp, a fenced run and hens.
		var plank := Color(0.55, 0.4, 0.26)
		for p in [Vector2(-0.8, -1.4), Vector2(0.8, -1.4), Vector2(-0.8, -0.2), Vector2(0.8, -0.2)]:
			_p(M.box(Vector3(0.1, 0.5, 0.1)), LOG_DARK, Vector3(p.x, 0.25, p.y))
		_p(M.box(Vector3(1.8, 1.0, 1.4)), plank, Vector3(0, 1.0, -0.8))
		_p(M.prism(2.0, 0.6, 1.6), Color(0.38, 0.28, 0.2), Vector3(0, 1.8, -0.8))
		_p(M.box(Vector3(0.3, 0.35, 0.05)), Color(0.15, 0.1, 0.08), Vector3(0.4, 0.75, -0.08))
		_p(M.box(Vector3(0.35, 0.04, 1.0)), plank, Vector3(0.4, 0.3, 0.35), Vector3(-0.55, 0, 0))
		var pale := Color(0.62, 0.5, 0.34)
		for k in 9:
			_p(M.box(Vector3(0.06, 0.6, 0.06)), pale, Vector3(-2.1 + k * 0.52, 0.3, 1.9))
		for sx in [-2.1, 2.1]:
			for k in 5:
				_p(M.box(Vector3(0.06, 0.6, 0.06)), pale, Vector3(sx, 0.3, -1.9 + k * 0.95))
		for y in [0.2, 0.5]:
			_p(M.box(Vector3(4.2, 0.04, 0.03)), pale, Vector3(0, y, 1.9))
			for sx in [-2.1, 2.1]:
				_p(M.box(Vector3(0.03, 0.04, 3.8)), pale, Vector3(sx, y, 0))
		for k in 5:
			var hen := Vector3(-1.4 + k * 0.7, 0, 0.6 + float(k % 2) * 0.6)
			var c: Color = [Color(0.85, 0.82, 0.75), Color(0.55, 0.32, 0.18), Color(0.2, 0.18, 0.16)][k % 3]
			_p(M.sphere(0.16, 7), c, hen + Vector3(0, 0.18, 0), Vector3.ZERO, Vector3(1.0, 0.8, 1.3))
			_p(M.sphere(0.08, 6), c, hen + Vector3(0, 0.32, 0.16))
			_p(M.box(Vector3(0.04, 0.05, 0.04)), Color(0.8, 0.15, 0.1), hen + Vector3(0, 0.41, 0.16))
		_add_goods_spot(Vector3(-0.6, 0.55, -0.05), Color(0.95, 0.9, 0.8), 0.07)

	func _build_goatpen() -> void:
		## A rail-fenced pen with a lean-to shelter, a hay rack and a few goats.
		var rail := Color(0.48, 0.35, 0.22)
		for side in 4:
			for k in 8:
				var t := -3.3 + k * 0.94
				if side == 0 and absf(t) < 0.6:
					continue
				var p := Vector3(t, 0.5, 2.9) if side == 0 else (Vector3(t, 0.5, -2.9) if side == 1 else Vector3(3.4 * (1 if side == 2 else -1), 0.5, t * 0.85))
				_p(M.cyl(0.06, 0.07, 1.0, 5), LOG_DARK, p)
		for y in [0.45, 0.85]:
			for sz in [-2.9, 2.9]:
				_p(M.cyl(0.04, 0.04, 6.8, 5), rail, Vector3(0, y, sz), Vector3(0, 0, PI / 2))
			for sx in [-3.4, 3.4]:
				_p(M.cyl(0.04, 0.04, 5.8, 5), rail, Vector3(sx, y, 0), Vector3(PI / 2, 0, 0))
		for sx in [-2.8, -0.6]:
			_p(M.cyl(0.07, 0.07, 1.8, 6), LOG_DARK, Vector3(sx, 0.9, -1.5))
		_p(M.box(Vector3(2.6, 0.08, 2.0)), Color(0.38, 0.28, 0.2), Vector3(-1.7, 1.75, -2.2), Vector3(-0.25, 0, 0))
		_p(M.box(Vector3(1.0, 0.6, 0.5)), Color(0.8, 0.7, 0.35), Vector3(-1.7, 0.45, -2.5))
		for k in 3:
			var g := Vector3(0.6 + k * 0.9, 0, -0.3 + float(k % 2) * 1.2)
			var c: Color = [Color(0.85, 0.82, 0.75), Color(0.4, 0.3, 0.22), Color(0.6, 0.55, 0.48)][k]
			_p(M.box(Vector3(0.35, 0.35, 0.75)), c, g + Vector3(0, 0.55, 0))
			_p(M.box(Vector3(0.22, 0.25, 0.3)), c, g + Vector3(0, 0.8, 0.45))
			for lx in [-0.12, 0.12]:
				for lz in [-0.28, 0.28]:
					_p(M.box(Vector3(0.06, 0.38, 0.06)), c.darkened(0.3), g + Vector3(lx, 0.19, lz))
			_p(M.prism(0.06, 0.15, 0.04), Color(0.3, 0.25, 0.2), g + Vector3(0.05, 1.0, 0.4))
		_add_goods_spot(Vector3(1.8, 0.2, 2.2), Color(0.9, 0.88, 0.82), 0.09)

	func _build_snares() -> void:
		## A line of wire snares on stakes, with a marker post and a red rag.
		for k in 4:
			var p := Vector3(-1.2 + k * 0.8, 0, -1.0 + float(k % 2) * 1.6)
			_p(M.cyl(0.025, 0.025, 0.5, 4), LOG_DARK, p + Vector3(0, 0.25, 0))
			_p(M.cyl(0.12, 0.12, 0.015, 10), Color(0.6, 0.6, 0.62), p + Vector3(0.12, 0.12, 0), Vector3(PI / 2, 0, 0))
		_p(M.cyl(0.05, 0.05, 1.4, 5), LOG_DARK, Vector3(1.3, 0.7, 1.2))
		_p(M.box(Vector3(0.3, 0.2, 0.02)), Color(0.75, 0.15, 0.1), Vector3(1.45, 1.3, 1.2))
		_add_goods_spot(Vector3(0, 0.12, 0.2), Color(0.55, 0.45, 0.35), 0.13)

	func _build_berryfield() -> void:
		## Rows of planted berry bushes along low stakes and string.
		for row in 3:
			var z := -2.0 + row * 2.0
			_p(M.box(Vector3(7.4, 0.1, 0.9)), Color(0.36, 0.26, 0.18), Vector3(0, 0.05, z))
			for k in 7:
				var b := _p(M.sphere(0.45, 7), Color(0.22, 0.38, 0.18).lightened(0.05 * float(k % 3)), Vector3(-3.0 + k * 1.0, 0.4, z), Vector3.ZERO, Vector3(1.0, 0.8, 1.0))
				b.set_meta("bush", true)
		_add_goods_spot(Vector3(0, 0.6, 0), Color(0.7, 0.12, 0.25), 0.08, 3.4)

	func _build_orchard() -> void:
		## A square of young fruit trees in grass, with a ladder and a basket.
		for i in 3:
			for j in 3:
				var p := Vector3(-3.3 + i * 3.3, 0, -3.3 + j * 3.3)
				_p(M.cyl(0.08, 0.12, 1.4, 6), Color(0.38, 0.27, 0.18), p + Vector3(0, 0.7, 0))
				var crown := _p(M.sphere(1.0, 8), Color(0.26, 0.45, 0.2), p + Vector3(0, 1.9, 0), Vector3.ZERO, Vector3(1.1, 0.85, 1.1))
				crown.set_meta("crown", true)
		_p(M.box(Vector3(0.06, 2.0, 0.06)), LOG, Vector3(0.8, 1.0, 3.3), Vector3(0, 0, 0.2))
		_p(M.box(Vector3(0.06, 2.0, 0.06)), LOG, Vector3(1.2, 1.0, 3.3), Vector3(0, 0, 0.2))
		_add_goods_spot(Vector3(0, 1.9, 0), Color(0.85, 0.2, 0.15), 0.1, 4.0)

	func _build_forester() -> void:
		## A small log lodge with a sapling nursery bed and a spade.
		_build_log_house(3.4, 3.2, 6, false, false)
		_p(M.box(Vector3(2.4, 0.15, 1.0)), Color(0.32, 0.23, 0.16), Vector3(0, 0.08, 2.6))
		for k in 6:
			_p(M.cyl(0.0, 0.18, 0.45, 6), Color(0.2, 0.42, 0.22), Vector3(-1.0 + k * 0.4, 0.38, 2.6))
		_p(M.cyl(0.02, 0.02, 1.1, 4), Color(0.55, 0.4, 0.25), Vector3(1.5, 0.55, 2.2), Vector3(0, 0, 0.2))
		_p(M.box(Vector3(0.2, 0.28, 0.03)), Color(0.5, 0.5, 0.55), Vector3(1.55, 0.1, 2.2))

	func _add_goods_spot(at: Vector3, c: Color, r: float, spread: float = 0.35) -> void:
		## Small things (eggs, fruit, rabbits...) that appear as goods pile up, so you can see them.
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(kind)
		for k in 12:
			var off := Vector3(rng.randf_range(-spread, spread), rng.randf_range(0.0, 0.15) if spread > 1.0 else 0.0, rng.randf_range(-spread, spread))
			var m := M.part(M.sphere(r, 6), c, at + off, self)
			m.visible = false
			goods_parts.append(m)

	var see_through := false

	func set_see_through(on: bool) -> void:
		## Fade a building that stands between the camera and what you're looking at.
		if on == see_through or not built:
			return
		see_through = on
		for p in built_parts:
			p.transparency = 0.72 if on else 0.0
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	func update_goods() -> void:
		for i in goods_parts.size():
			goods_parts[i].visible = built and i < goods

	func _build_workbench() -> void:
		## A sturdy bench under a lean-to roof: a vice, saw, hammer, a notebook and a candle.
		var top := Color(0.62, 0.46, 0.28)
		for p in [Vector2(-1.1, -0.45), Vector2(1.1, -0.45), Vector2(-1.1, 0.45), Vector2(1.1, 0.45)]:
			_p(M.box(Vector3(0.12, 0.9, 0.12)), LOG_DARK, Vector3(p.x, 0.45, p.y))
		_p(M.box(Vector3(2.0, 0.06, 0.12)), LOG_DARK, Vector3(0, 0.25, 0.45))
		_p(M.box(Vector3(2.5, 0.1, 1.1)), top, Vector3(0, 0.95, 0))
		for k in 3:
			_p(M.box(Vector3(2.5, 0.012, 0.01)), top.darkened(0.2), Vector3(0, 1.005, -0.35 + k * 0.35))
		# lean-to roof on two tall back posts
		for sx in [-1.35, 1.35]:
			_p(M.cyl(0.06, 0.07, 2.4, 6), LOG_DARK, Vector3(sx, 1.2, -0.75))
			_p(M.cyl(0.05, 0.06, 1.8, 6), LOG_DARK, Vector3(sx, 0.9, 0.85))
		_p(M.box(Vector3(3.0, 0.07, 2.0)), Color(0.36, 0.27, 0.2), Vector3(0, 2.15, 0.05), Vector3(0.3, 0, 0))
		# tools
		_p(M.box(Vector3(0.6, 0.02, 0.18)), Color(0.72, 0.74, 0.78), Vector3(-0.6, 1.02, 0.2), Vector3(0, 0.2, 0))
		_p(M.box(Vector3(0.18, 0.06, 0.08)), Color(0.45, 0.3, 0.18), Vector3(-0.95, 1.04, 0.13), Vector3(0, 0.2, 0))
		_p(M.cyl(0.025, 0.025, 0.35, 5), Color(0.55, 0.4, 0.25), Vector3(0.1, 1.03, 0.25), Vector3(0, 0.6, PI / 2))
		_p(M.box(Vector3(0.14, 0.06, 0.06)), Color(0.5, 0.5, 0.55), Vector3(0.22, 1.03, 0.08), Vector3(0, 0.6, 0))
		_p(M.box(Vector3(0.34, 0.03, 0.26)), Color(0.92, 0.88, 0.76), Vector3(0.75, 1.02, -0.15), Vector3(0, -0.2, 0))
		_p(M.cyl(0.03, 0.03, 0.14, 6), Color(0.95, 0.93, 0.85), Vector3(1.05, 1.07, 0.25))
		_p(M.box(Vector3(0.22, 0.25, 0.18)), Color(0.4, 0.4, 0.43), Vector3(-1.05, 1.12, -0.35))
		# a plank and offcuts underneath
		_p(M.box(Vector3(1.6, 0.06, 0.3)), top.lightened(0.1), Vector3(0.1, 0.32, 0.0), Vector3(0, 0.1, 0))

	func _build_timber_house(w: float, d: float) -> void:
		## The step up from a log cabin: a stone sill, a dark timber frame with braces, pale plank
		## infill, glazed windows, a shingled roof and a big stone chimney.
		var frame := Color(0.3, 0.2, 0.13)
		var infill := Color(0.72, 0.62, 0.46)
		var wall_h := 2.6
		for sx in [-1, 1]:
			_p(M.box(Vector3(0.4, 0.35, d + 0.2)), STONE, Vector3(sx * w * 0.5, 0.17, 0))
		for sz in [-1, 1]:
			_p(M.box(Vector3(w + 0.2, 0.35, 0.4)), STONE.darkened(0.05), Vector3(0, 0.17, sz * d * 0.5))
		for sz in [-1, 1]:
			_p(M.box(Vector3(w, wall_h, 0.18)), infill, Vector3(0, 0.35 + wall_h * 0.5, sz * d * 0.5))
		for sx in [-1, 1]:
			_p(M.box(Vector3(0.18, wall_h, d)), infill.darkened(0.05), Vector3(sx * w * 0.5, 0.35 + wall_h * 0.5, 0))
		# frame: corner and mid posts, rails, braces
		for sz in [-1, 1]:
			for i in 5:
				var x := -w * 0.5 + w * i / 4.0
				_p(M.box(Vector3(0.16, wall_h, 0.06)), frame, Vector3(x, 0.35 + wall_h * 0.5, sz * (d * 0.5 + 0.1)))
			for y in [0.4, 0.35 + wall_h * 0.5, 0.35 + wall_h - 0.05]:
				_p(M.box(Vector3(w + 0.1, 0.14, 0.06)), frame, Vector3(0, y, sz * (d * 0.5 + 0.1)))
			for i in 2:
				var x0 := -w * 0.5 + w * (i * 3) / 4.0 + w / 8.0
				var b := _p(M.box(Vector3(0.1, 1.45, 0.05)), frame, Vector3(x0, 0.35 + wall_h * 0.75, sz * (d * 0.5 + 0.11)))
				b.rotation.z = 0.75 * (1 if i == 0 else -1)
		for sx in [-1, 1]:
			for i in 5:
				var z := -d * 0.5 + d * i / 4.0
				_p(M.box(Vector3(0.06, wall_h, 0.16)), frame, Vector3(sx * (w * 0.5 + 0.1), 0.35 + wall_h * 0.5, z))
		# door and windows (front, +z)
		_door(Vector3(0, 0.35, d * 0.5 + 0.17), 1.05, 1.95, false)
		for x in [-w * 0.3, w * 0.3]:
			_p(M.box(Vector3(0.75, 0.7, 0.06)), Color(0.22, 0.3, 0.36), Vector3(x, 1.75, d * 0.5 + 0.12))
			_p(M.box(Vector3(0.05, 0.7, 0.08)), frame, Vector3(x, 1.75, d * 0.5 + 0.14))
			_p(M.box(Vector3(0.75, 0.05, 0.08)), frame, Vector3(x, 1.75, d * 0.5 + 0.14))
		# gables and a steep shingled roof
		var top := 0.35 + wall_h
		var rise := w * 0.45
		for sz in [-1, 1]:
			_p(M.prism(w + 0.2, rise, 0.2), infill.darkened(0.08), Vector3(0, top + rise * 0.5, sz * d * 0.5))
		var half := w * 0.5 + 0.45
		var ang := atan2(rise, w * 0.5)
		var slope := sqrt(half * half + rise * rise)
		for sx in [-1, 1]:
			_p(M.box(Vector3(slope, 0.12, d + 1.0)), Color(0.32, 0.22, 0.17), Vector3(sx * half * 0.5, top + rise * 0.5 + 0.1, 0), Vector3(0, 0, -sx * ang))
			for k in 7:
				var f := (k + 0.5) / 7.0
				_p(M.box(Vector3(0.06, 0.04, d + 1.0)), Color(0.25, 0.17, 0.13), Vector3(sx * half * f, top + rise * (1.0 - f) + 0.18, 0))
		_p(M.box(Vector3(0.25, 0.25, d + 1.1)), frame, Vector3(0, top + rise + 0.1, 0))
		for i in 12:
			_p(M.box(Vector3(0.9, 0.5, 0.9)), STONE.lightened(0.05 * float(i % 3)), Vector3(-w * 0.25, 0.25 + i * 0.5, -d * 0.2))
		chimney_tops.append(Vector3(-w * 0.25, 6.2, -d * 0.2))

	func _door(at: Vector3, w: float, h: float, double: bool) -> void:
		## A plank door in a frame: boards, a Z brace, iron hinges and a handle, and a step.
		var frame := Color(0.3, 0.2, 0.12)
		var plank := Color(0.42, 0.28, 0.16)
		var iron := Color(0.2, 0.2, 0.22)
		var y0 := at.y
		for sx in [-1, 1]:
			_p(M.box(Vector3(0.12, h + 0.1, 0.14)), frame, Vector3(at.x + sx * (w * 0.5 + 0.06), y0 + (h + 0.1) * 0.5, at.z))
		_p(M.box(Vector3(w + 0.36, 0.14, 0.16)), frame, Vector3(at.x, y0 + h + 0.07, at.z))
		var leaves := 2 if double else 1
		var lw := w / leaves
		for l in leaves:
			var cx := at.x - w * 0.5 + lw * (l + 0.5)
			var boards := maxi(3, int(round(lw / 0.2)))
			for b in boards:
				_p(M.box(Vector3(lw / boards - 0.012, h, 0.06)), plank.lightened(0.05 * ((b + l) % 2)), Vector3(cx - lw * 0.5 + lw * (b + 0.5) / boards, y0 + h * 0.5, at.z + 0.02))
			for yy in [0.22, 0.78]:
				_p(M.box(Vector3(lw * 0.92, 0.1, 0.04)), plank.darkened(0.15), Vector3(cx, y0 + h * yy, at.z + 0.07))
			var diag := _p(M.box(Vector3(0.09, h * 0.62, 0.035)), plank.darkened(0.15), Vector3(cx, y0 + h * 0.5, at.z + 0.07))
			diag.rotation.z = atan2(lw * 0.85, h * 0.56) * (1 if l == 0 else -1)
			var hinge_x := cx - lw * 0.5 + 0.12 if l == 0 else cx + lw * 0.5 - 0.12
			for yy in [0.22, 0.78]:
				_p(M.box(Vector3(0.28, 0.05, 0.03)), iron, Vector3(hinge_x + (0.08 if l == 0 else -0.08), y0 + h * yy, at.z + 0.1))
			var handle_x := cx + lw * 0.5 - 0.12 if l == 0 else cx - lw * 0.5 + 0.12
			_p(M.sphere(0.045, 6), Color(0.55, 0.5, 0.35), Vector3(handle_x, y0 + h * 0.5, at.z + 0.12))
		_p(M.box(Vector3(w + 0.5, 0.12, 0.5)), STONE, Vector3(at.x, y0 + 0.02, at.z + 0.35))

	func _window(at: Vector3, w: float, h: float, facing: int) -> void:
		## Glazed window with a frame, a cross bar and shutters.
		var frame := Color(0.3, 0.2, 0.12)
		var z := at.z
		_p(M.box(Vector3(w, h, 0.05)), Color(0.2, 0.27, 0.33), at)
		_p(M.box(Vector3(w + 0.12, 0.08, 0.1)), frame, Vector3(at.x, at.y + h * 0.5, z + facing * 0.02))
		_p(M.box(Vector3(w + 0.2, 0.08, 0.16)), frame, Vector3(at.x, at.y - h * 0.5, z + facing * 0.04))
		_p(M.box(Vector3(0.04, h, 0.08)), frame, Vector3(at.x, at.y, z + facing * 0.02))
		_p(M.box(Vector3(w, 0.04, 0.08)), frame, Vector3(at.x, at.y, z + facing * 0.02))
		for sx in [-1, 1]:
			_p(M.box(Vector3(w * 0.5, h, 0.04)), Color(0.35, 0.42, 0.3), Vector3(at.x + sx * w * 0.78, at.y, z + facing * 0.03))

	func set_lit(on: bool) -> void:
		## Lamplight in the windows when people are home after dark.
		if kind not in ["cabin", "house", "tent"] or not built:
			return
		if glow == null:
			glow = Node3D.new()
			add_child(glow)
			var d := footprint.y * 0.5
			var spots: Array = [Vector3(-1.1, 1.3, d - 0.08)] if kind == "cabin" else ([Vector3(-footprint.x * 0.28, 1.75, d - 0.06), Vector3(footprint.x * 0.28, 1.75, d - 0.06)] if kind == "house" else [Vector3(0, 0.55, 1.42)])
			for p in spots:
				var g := M.part(M.box(Vector3(0.6, 0.5, 0.05) if kind != "tent" else Vector3(0.5, 0.5, 0.04)), Color(1.0, 0.8, 0.4), p, glow)
				var gm := StandardMaterial3D.new()
				gm.albedo_color = Color(1.0, 0.8, 0.45)
				gm.emission_enabled = true
				gm.emission = Color(1.0, 0.7, 0.3)
				gm.emission_energy_multiplier = 2.0
				g.material_override = gm
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.7, 0.4)
			l.omni_range = 5.0
			l.light_energy = 0.8
			l.position = Vector3(0, 1.4, d + 0.8)
			glow.add_child(l)
		glow.visible = on

	func add_stairs(rise: float) -> void:
		## A building raised on its foundation gets plank steps from the door down to the ground.
		if rise < 0.3:
			return
		var n := int(ceil(rise / 0.22))
		var step_h := rise / n
		var x := 0.6 if kind == "cabin" else 0.0
		var z0 := footprint.y * 0.5 + 0.2
		var wood := Color(0.47, 0.34, 0.22)
		for i in n:
			var top := -step_h * (i + 1) + step_h
			_p(M.box(Vector3(1.1, 0.07, 0.32)), wood.lightened(0.04 * float(i % 2)), Vector3(x, top - 0.035, z0 + i * 0.3 + 0.16))
			_p(M.box(Vector3(1.0, step_h, 0.05)), wood.darkened(0.15), Vector3(x, top - step_h * 0.5, z0 + i * 0.3 + 0.31))
		var run := n * 0.3
		for sx in [-0.58, 0.58]:
			var stringer := _p(M.box(Vector3(0.06, 0.2, sqrt(run * run + rise * rise))), wood.darkened(0.25), Vector3(x + sx, -rise * 0.5, z0 + run * 0.5))
			stringer.rotation.x = atan2(rise, run)
			# a handrail
			_p(M.cyl(0.03, 0.03, 0.9, 5), wood.darkened(0.25), Vector3(x + sx, -rise + 0.45, z0 + run))
		stair_depth = run

	func set_dismantle_marker(on: bool) -> void:
		if on and dismantle_icon == null:
			dismantle_icon = Sprite3D.new()
			dismantle_icon.texture = Icons.get_icon("dismantle", 64)
			dismantle_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			dismantle_icon.pixel_size = 0.03
			dismantle_icon.no_depth_test = true
			dismantle_icon.render_priority = 2
			dismantle_icon.position.y = 5.5 if kind in ["church", "hall", "house"] else 3.8
			add_child(dismantle_icon)
		if dismantle_icon:
			dismantle_icon.visible = on

	func update_chimneys(on: bool) -> void:
		## Smoke from the chimney when the stove is lit on a cold day.
		if chimney_smoke.is_empty() and on:
			for c in chimney_tops:
				var p := CPUParticles3D.new()
				p.amount = 16
				p.lifetime = 5.0
				p.direction = Vector3(0, 1, 0)
				p.spread = 10.0
				p.initial_velocity_min = 0.7
				p.initial_velocity_max = 1.1
				p.gravity = Vector3(0.3, 0.12, 0.1)
				p.scale_amount_min = 0.5
				p.scale_amount_max = 0.9
				var curve := Curve.new()
				curve.add_point(Vector2(0, 0.35))
				curve.add_point(Vector2(1, 1.6))
				p.scale_amount_curve = curve
				var sm := StandardMaterial3D.new()
				sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				sm.albedo_color = Color(0.78, 0.76, 0.74, 0.2)
				sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				p.mesh = M.sphere(0.5, 6)
				p.material_override = sm
				p.position = c
				add_child(p)
				chimney_smoke.append(p)
		for p in chimney_smoke:
			p.emitting = on

	func door_point() -> Vector3:
		## Where people go in and out: the middle of the front wall, just outside (past any steps).
		var local := Vector3(0, 0, footprint.y * 0.5 + 0.7 + stair_depth)
		if kind == "cabin":
			local.x = 0.6
		return global_transform * local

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
		if kind in ["field", "fire", "wreck", "cemetery", "snares", "berryfield", "orchard"]:
			return
		if foundation == null:
			foundation = MeshInstance3D.new()
			foundation.mesh = M.box(Vector3(1, 1, 1))
			foundation.material_override = M.mat(LOG_DARK if kind in ["tent", "stockpile"] else STONE.darkened(0.15))
			add_child(foundation)
		var h := drop + 0.25
		foundation.visible = drop > 0.25
		foundation.scale = Vector3(footprint.x * 0.98, h, footprint.y * 0.98)
		foundation.position = Vector3(0, -h * 0.5 - 0.04, 0)

	func clear_ghost() -> void:
		for c in find_children("*", "MeshInstance3D", true, false):
			c.material_overlay = null

	func set_field_size(fs: Vector2) -> void:
		## Fields can be dragged out to any size; crop rows run every 1.6 m, plants every 0.9 m.
		footprint = fs
		var soil: MeshInstance3D = built_parts[0]
		soil.mesh = M.box(Vector3(fs.x, 0.12, fs.y))
		for c in crop_parts:
			c.queue_free()
		crop_parts.clear()
		var nx := maxi(2, int(fs.x / 0.9))
		var nz := maxi(2, int(fs.y / 1.6))
		for zx in nx:
			for zz in nz:
				var p := Vector3(-fs.x * 0.5 + (zx + 0.5) * fs.x / nx, 0.3, -fs.y * 0.5 + (zz + 0.5) * fs.y / nz)
				var c := M.part(M.grass_tuft(), Color(0.5, 0.65, 0.25), p, self)
				c.rotation.y = randf() * TAU
				c.visible = false
				crop_parts.append(c)
		work_needed = 5.0 * area_factor()

	func area_factor() -> float:
		## how this field compares with the standard 8 x 8 m plot
		return footprint.x * footprint.y / 64.0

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
			if not sown:
				continue
			var g := clampf(growth, 0.12, 1.0)
			var ripe_t := clampf((growth - 0.6) * 2.5, 0, 1)
			match crop:
				"wheat":
					c.mesh = M.grass_tuft()
					c.scale = Vector3(1.2, g * 2.2, 1.2)
					c.material_override = M.mat(Color(0.45, 0.62, 0.22).lerp(Color(0.86, 0.72, 0.34), ripe_t))
				"potatoes":
					c.mesh = M.sphere(0.3, 7)
					c.scale = Vector3(1.3, 0.7, 1.3) * g
					c.material_override = M.mat(Color(0.3, 0.52, 0.2).lerp(Color(0.45, 0.48, 0.25), ripe_t))
				"beans":
					c.mesh = M.cyl(0.05, 0.16, 1.6, 5)
					c.scale = Vector3(1, g, 1)
					c.material_override = M.mat(Color(0.25, 0.5, 0.2).lerp(Color(0.4, 0.55, 0.22), ripe_t))
				"cabbage":
					c.mesh = M.sphere(0.32, 8)
					c.scale = Vector3(1, 0.85, 1) * g
					c.material_override = M.mat(Color(0.4, 0.66, 0.3).lerp(Color(0.6, 0.8, 0.45), ripe_t))
			var off := {"wheat": 0.05, "potatoes": 0.1 * g, "cabbage": 0.2 * g, "beans": 0.8 * g}
			c.position.y = float(c.get_meta("ground_y", 0.0)) + float(off[crop])

	const PURPOSE := {
		"tent": "Shelter for the first nights. Sleeps 2, a little warmer than the open. Upgrade it to a log cabin later.",
		"fire": "Cooks raw food into hot meals that go further and lift mood. Warms anyone within about 7 m.",
		"cabin": "A proper home: sleeps 4 and keeps them warm through winter. Can be upgraded to a timber house.",
		"house": "The best home here: sleeps 6 and is the warmest.",
		"field": "Grows a crop. Each crop suits different soil; harvests add to the shared food store.",
		"warehouse": "Food kept here stays dry and safe: up to 120 food won't spoil.",
		"woodshed": "Keeps up to 60 firewood dry in storms. Its chopping block is where logs get split into firewood.",
		"rack": "Smokes and dries venison and fish: each deer gives 2 more food.",
		"well": "Clean water close to camp: lifts everyone's mood and waters the ground right around it.",
		"study": "A quiet room to think and write. Research happens here. Pick what to research in the Research tab.",
		"workshop": "Where tools are made: 2 wood makes a set. Tools wear out, and work without them goes slower.",
		"dock": "Fishing from the pier: steady food that never runs out. Build it at the shore, reaching into the sea.",
		"hall": "Meals eaten together here lift everyone's mood more than eating alone at the store.",
		"church": "Every fifth day everyone gathers for a service, which lifts their mood for days.",
		"cemetery": "Where the dead are buried. Mourners grieve less when a friend is laid to rest properly.",
		"kitchen": "Cooks twice as fast as a fire pit and makes hearty stew (more food, better mood). Burns firewood.",
		"coop": "Hens lay eggs every day except in deep winter, when they need feeding. Farmers collect the eggs.",
		"goatpen": "Goats give milk every day; in winter they eat raw food from the store. Farmers do the milking.",
		"snares": "Catches rabbits while nobody watches. Best among trees, away from camp. Hunters check it.",
		"berryfield": "Planted berry bushes that fruit through summer and early autumn. Farmers pick them.",
		"orchard": "Apple and plum trees: they bear after about ten days, then fruit every autumn.",
		"forester": "The forester plants saplings around the lodge and young trees here grow faster. Pick the kind in Zones.",
		"post": "The Company ship puts in here. While she is in, trade furs and wood for tools and food.",
		"stockpile": "Where everything is kept until there's a proper store for it.",
	}

	func describe() -> String:
		var s := label
		if kind == "stockpile":
			return "Stockpile\nFood %d · Wood %d · Firewood %d · Furs %d" % [Game.stock.food, Game.stock.wood, Game.stock.firewood, Game.stock.furs]
		if kind == "wreck":
			return "The ship, drawn ashore\nBeing broken up: %d%%. Builders do this work." % int(progress / work_needed * 100)
		if kind == "field":
			var cn: String = Game.CROPS[crop]["name"]
			var soil := "Soil fertility x%.1f%s" % [fertility + soil_bonus, " (+%.1f from beans)" % soil_bonus if soil_bonus > 0.0 else ""]
			if not sown:
				var when := "Any settler can sow it; skilled farmers are faster and grow more." if Game.season_index() <= 1 else "Too late in the year to sow. It will be sown in spring."
				return "Field: %s (not sown) · %dx%d m\n%s\n%s\n%s · sown %d%%" % [cn, int(footprint.x), int(footprint.y), Game.CROPS[crop]["note"], when, soil, int(sow_progress / work_needed * 100)]
			var stage := "Ripe, ready to harvest" if ripe else ("Dormant: nothing grows in winter" if Game.season_index() == 3 else ("Growing slowly in the autumn chill" if Game.season_index() == 2 else "Growing"))
			return "Field: %s · %dx%d m\n%s · growth %d%%\n%s%s" % [cn, int(footprint.x), int(footprint.y), stage, int(growth * 100), soil, " (rich: watch for blight)" if fertility > 1.2 else ""]
		if not built:
			s += " (blueprint)\n"
			if wood_needed > 0:
				s += "Wood delivered %d / %d\n" % [wood_delivered, wood_needed]
			s += "Built %d%%" % int(progress / work_needed * 100)
			return s
		match kind:
			"fire":
				return "Fire pit\n%s · firewood for %.1f more hours\n%s\nCooked meals in store: %d" % ["Burning" if fuel > 0 else "Out", fuel, PURPOSE["fire"], Game.food_kinds.get("meals", 0)]
			"woodshed":
				return "Woodshed\n%s\nFirewood %d (keeping %d split)" % [PURPOSE["woodshed"], Game.stock.firewood, Game.firewood_target]
			"workshop":
				return "Workshop\n%s\nTools in store: %d (keeping %d ready)" % [PURPOSE["workshop"], Game.stock.get("tools", 0), Game.tools_target]
			"study":
				var cur: String = Game.research["current"]
				return "Study\n%s\n%s" % [PURPOSE["study"], ("Researching: %s (%d%%)" % [Game.TECHS[cur]["name"], int(Game.research["progress"].get(cur, 0.0) / Game.TECHS[cur]["cost"] * 100)]) if cur != "" else "Nothing chosen to research."]
			"coop", "goatpen", "snares", "berryfield", "orchard":
				var note := ""
				if kind == "orchard" and age < 10.0:
					note = "\nYoung trees: first fruit in about %d days." % int(ceil(10.0 - age))
				return "%s\n%s\nWaiting to be collected: %d %s%s" % [label, PURPOSE[kind], goods, Game.FOOD_NAMES.get(goods_kind, goods_kind), note]
			"warehouse", "rack", "well", "dock", "hall", "church", "cemetery", "post", "kitchen", "forester":
				return "%s\n%s" % [label, PURPOSE[kind]]
		if PURPOSE.has(kind):
			s += "\n" + PURPOSE[kind]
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
