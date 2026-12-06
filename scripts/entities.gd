extends RefCounted
## Simple world objects settlers interact with: trees, bushes, items, deer, structures, landmarks.

const M := preload("res://scripts/models.gd")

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
	var marker: MeshInstance3D

	func setup(rng: RandomNumberGenerator, pine: bool) -> void:
		kind = "tree"
		label = "Pine tree" if pine else "Oak tree"
		var s := rng.randf_range(0.8, 1.35)
		var trunk_c := Color(0.36, 0.26, 0.18)
		var leaf := Color.from_hsv(rng.randf_range(0.22, 0.3), rng.randf_range(0.4, 0.6), rng.randf_range(0.3, 0.5))
		if pine:
			M.part(M.cyl(0.12, 0.22, 2.0), trunk_c, Vector3(0, 1.0, 0), self)
			M.part(M.cyl(0.0, 1.5, 2.6, 7), leaf, Vector3(0, 2.6, 0), self)
			M.part(M.cyl(0.0, 1.1, 2.2, 7), leaf.lightened(0.08), Vector3(0, 3.7, 0), self)
		else:
			M.part(M.cyl(0.16, 0.26, 2.6), trunk_c, Vector3(0, 1.3, 0), self)
			M.part(M.sphere(1.5, 8), leaf, Vector3(0, 3.4, 0), self)
			M.part(M.sphere(1.0, 8), leaf.lightened(0.1), Vector3(0.7, 3.9, 0.4), self)
		scale = Vector3.ONE * s
		rotation.y = rng.randf() * TAU
		marker = M.part(M.box(Vector3(0.5, 0.18, 0.5)), Color(0.8, 0.15, 0.1), Vector3(0, 1.4, 0), self)
		marker.visible = false

	func set_marked(on: bool) -> void:
		marked = on and not felled
		marker.visible = marked

	func describe() -> String:
		return "%s\n%s" % [label, "Marked for chopping" if marked else "Not marked (use the Chop tool)"]


class BushObj extends WorldObj:
	var berries := 3
	var regrow := 0.0
	var dots: Array = []

	func setup(rng: RandomNumberGenerator) -> void:
		kind = "bush"
		label = "Berry bush"
		M.part(M.sphere(0.7, 8), Color(0.28, 0.42, 0.2), Vector3(0, 0.5, 0), self)
		for i in 6:
			var a := rng.randf() * TAU
			dots.append(M.part(M.sphere(0.12, 6), Color(0.75, 0.1, 0.18), Vector3(cos(a) * 0.62, 0.5 + rng.randf_range(-0.2, 0.35), sin(a) * 0.62), self))
		scale = Vector3.ONE * rng.randf_range(0.8, 1.2)

	func update_look() -> void:
		for i in dots.size():
			dots[i].visible = i < berries * 2

	func describe() -> String:
		return "Berry bush\n%s" % ("%d handfuls of berries" % berries if berries > 0 else "Picked clean; regrowing")


class ItemObj extends WorldObj:
	var amount := 1
	var resource := ""   # stock key it turns into: food, wood, furs

	func setup(item_kind: String) -> void:
		kind = item_kind
		match item_kind:
			"log":
				label = "Log"
				resource = "wood"
				amount = 1
				var m := M.part(M.cyl(0.18, 0.18, 1.6), Color(0.45, 0.32, 0.2), Vector3(0, 0.18, 0), self)
				m.rotation.z = PI / 2
			"crate":
				label = "Crate of ship's rations"
				resource = "food"
				amount = 5
				M.part(M.box(Vector3(0.7, 0.55, 0.55)), Color(0.6, 0.45, 0.25), Vector3(0, 0.28, 0), self)
				M.part(M.box(Vector3(0.74, 0.08, 0.6)), Color(0.35, 0.25, 0.15), Vector3(0, 0.4, 0), self)
			"bundle":
				label = "Bundle of ship's firewood"
				resource = "firewood"
				amount = 6
				for i in 3:
					M.part(M.cyl(0.08, 0.08, 0.9, 5), Color(0.5, 0.36, 0.22), Vector3(-0.15 + i * 0.15, 0.1, 0), self).rotation.x = PI / 2
			"meat":
				label = "Venison and hide"
				resource = "food"
				amount = 6
				M.part(M.box(Vector3(0.8, 0.35, 0.45)), Color(0.55, 0.25, 0.2), Vector3(0, 0.18, 0), self)
			"grain":
				label = "Sheaf of grain"
				resource = "food"
				amount = 5
				M.part(M.cyl(0.2, 0.3, 0.8), Color(0.85, 0.72, 0.35), Vector3(0, 0.4, 0), self)

	func describe() -> String:
		return "%s\nWaiting to be hauled to the stockpile" % label


class DeerObj extends WorldObj:
	var home := Vector3.ZERO
	var target := Vector3.ZERO
	var alive := true
	var wait := 0.0
	var speed := 30.0

	func setup() -> void:
		kind = "deer"
		label = "Deer"
		var brown := Color(0.55, 0.38, 0.22)
		M.part(M.capsule(0.28, 1.2), brown, Vector3(0, 0.95, 0), self).rotation.x = PI / 2
		M.part(M.sphere(0.2, 8), brown, Vector3(0, 1.35, 0.65), self)
		for p in [Vector3(0.18, 0.4, 0.4), Vector3(-0.18, 0.4, 0.4), Vector3(0.18, 0.4, -0.4), Vector3(-0.18, 0.4, -0.4)]:
			M.part(M.cyl(0.05, 0.05, 0.8, 5), brown.darkened(0.3), p, self)
		M.part(M.box(Vector3(0.3, 0.25, 0.04)), Color(0.4, 0.3, 0.2), Vector3(0, 1.6, 0.6), self)

	func describe() -> String:
		return "Deer\nHunters will track it when Hunt is on their priorities"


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
	var ghost_parts: Array = []
	var built_parts: Array = []
	var light: OmniLight3D
	var flames: Array = []
	# field
	var growth := 0.0
	var sown := false
	var ripe := false
	var crop_parts: Array = []
	var sow_progress := 0.0

	func setup(t: String) -> void:
		kind = t
		match t:
			"tent":
				label = "Tent"
				work_needed = 1.5
				beds = 2
				shelter_warmth = 4.0
				footprint = Vector2(2.4, 2.8)
				var p := M.part(M.prism(2.4, 1.6, 2.6), Color(0.76, 0.66, 0.48), Vector3(0, 0.8, 0), self)
				built_parts.append(p)
			"fire":
				label = "Fire pit"
				work_needed = 0.75
				footprint = Vector2(1.6, 1.6)
				for i in 7:
					var a := TAU * i / 7.0
					built_parts.append(M.part(M.sphere(0.2, 6), Color(0.5, 0.48, 0.45), Vector3(cos(a) * 0.65, 0.12, sin(a) * 0.65), self))
				for i in 3:
					var f := M.part(M.cyl(0.0, 0.25 - i * 0.05, 0.7 - i * 0.12, 6), Color(1.0, 0.55 + i * 0.15, 0.15), Vector3(0, 0.35, 0), self)
					f.material_override = f.material_override.duplicate()
					f.material_override.emission_enabled = true
					f.material_override.emission = Color(1.0, 0.45, 0.1)
					f.material_override.emission_energy_multiplier = 2.5
					f.visible = false
					flames.append(f)
				light = OmniLight3D.new()
				light.light_color = Color(1.0, 0.62, 0.3)
				light.omni_range = 11.0
				light.light_energy = 0.0
				light.position = Vector3(0, 1.0, 0)
				add_child(light)
			"cabin":
				label = "Log cabin"
				work_needed = 9.0
				wood_needed = 16
				beds = 4
				shelter_warmth = 14.0
				footprint = Vector2(4.5, 5.0)
				built_parts.append(M.part(M.box(Vector3(4.2, 2.2, 4.8)), Color(0.48, 0.34, 0.22), Vector3(0, 1.1, 0), self))
				var roof := M.part(M.prism(5.0, 1.6, 5.2), Color(0.36, 0.26, 0.2), Vector3(0, 3.0, 0), self)
				built_parts.append(roof)
				built_parts.append(M.part(M.box(Vector3(0.9, 1.6, 0.1)), Color(0.25, 0.17, 0.1), Vector3(0, 0.8, 2.42), self))
				built_parts.append(M.part(M.box(Vector3(0.6, 1.6, 0.6)), Color(0.5, 0.48, 0.45), Vector3(1.4, 3.2, -1.2), self))
			"field":
				label = "Field"
				work_needed = 5.0
				footprint = Vector2(8, 8)
				var soil := M.part(M.box(Vector3(8, 0.12, 8)), Color(0.4, 0.3, 0.2), Vector3(0, 0.02, 0), self)
				built_parts.append(soil)
				for zx in 8:
					for zz in 4:
						var c := M.part(M.cyl(0.05, 0.1, 0.6, 5), Color(0.5, 0.65, 0.25), Vector3(-3.5 + zx, 0.3, -3 + zz * 2), self)
						c.visible = false
						crop_parts.append(c)
			"stockpile":
				label = "Stockpile"
				built = true
				footprint = Vector2(6, 6)
				var mark := M.part(M.box(Vector3(6, 0.05, 6)), Color(0.55, 0.47, 0.32), Vector3(0, 0.02, 0), self)
				built_parts.append(mark)
				for c in [Vector3(-3, 0.5, -3), Vector3(3, 0.5, -3), Vector3(-3, 0.5, 3), Vector3(3, 0.5, 3)]:
					M.part(M.cyl(0.06, 0.06, 1.0, 5), Color(0.35, 0.25, 0.15), c, self)
		_ghost_look()

	func _ghost_look() -> void:
		if kind == "stockpile" or kind == "field":
			return
		for p in built_parts:
			var m: StandardMaterial3D = p.material_override.duplicate()
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = 0.35
			p.set_meta("final_mat", p.material_override)
			p.material_override = m

	func finish() -> void:
		built = true
		progress = work_needed
		for p in built_parts:
			if p.has_meta("final_mat"):
				p.material_override = p.get_meta("final_mat")

	func set_build_fraction(f: float) -> void:
		# blueprints grow upward as they are built
		if kind == "field":
			return
		for p in built_parts:
			if p.has_meta("final_mat"):
				p.material_override.albedo_color.a = 0.3 + 0.5 * f

	func is_lit() -> bool:
		return kind == "fire" and built and fuel > 0.0

	func update_fire(lit: bool, night: float) -> void:
		for f in flames:
			f.visible = lit
			if lit:
				f.scale = Vector3.ONE * randf_range(0.85, 1.15)
		light.light_energy = (0.6 + night * 2.4) * randf_range(0.9, 1.1) if lit else 0.0

	func update_crops() -> void:
		for i in crop_parts.size():
			var c: MeshInstance3D = crop_parts[i]
			c.visible = sown
			if sown:
				c.scale = Vector3(1, clampf(growth, 0.15, 1.0), 1)
				c.material_override = M.mat(Color(0.5, 0.65, 0.25).lerp(Color(0.85, 0.72, 0.35), clampf((growth - 0.6) * 2.5, 0, 1)))

	func describe() -> String:
		var s := label
		if kind == "stockpile":
			return "Stockpile\nFood %d · Wood %d · Firewood %d · Furs %d" % [Game.stock.food, Game.stock.wood, Game.stock.firewood, Game.stock.furs]
		if kind == "field":
			if not sown:
				return "Field (not sown)\nOnly a settler who knows Farming can sow it. Progress %d%%" % int(sow_progress / work_needed * 100)
			return "Field\n%s · growth %d%%" % ["Ripe, ready to harvest" if ripe else "Growing", int(growth * 100)]
		if not built:
			s += " (blueprint)\n"
			if wood_needed > 0:
				s += "Wood delivered %d / %d\n" % [wood_delivered, wood_needed]
			s += "Built %d%%" % int(progress / work_needed * 100)
			return s
		if kind == "fire":
			return "Fire pit\n%s · firewood for %.1f more hours\nWarms anyone within about 7 m" % ["Burning" if fuel > 0 else "Out", fuel]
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
