extends Node3D
## One settler: needs, mood with reasons, work priorities, and a simple task runner.

const E := preload("res://scripts/entities.gd")
const M := preload("res://scripts/models.gd")

const WORK_TYPES := ["Haul", "Build", "Chop", "Forage", "Hunt", "Farm", "Scout"]
const WORK_SKILL := {"Build": "Building", "Chop": "Woodcutting", "Forage": "Foraging",
	"Hunt": "Hunting", "Farm": "Farming", "Scout": "Scouting"}
const ROLE_COLORS := {
	"Woodcutting": Color(0.7, 0.2, 0.15), "Building": Color(0.75, 0.55, 0.2), "Farming": Color(0.45, 0.6, 0.2),
	"Hunting": Color(0.35, 0.3, 0.2), "Foraging": Color(0.55, 0.25, 0.5), "Scouting": Color(0.2, 0.4, 0.65),
}
const WALK_SPEED := 32.0   # metres per game hour

var world: Node
var data: Dictionary
var priorities := {}
var food := 1.0
var rest := 1.0
var felt_temp := 15.0
var cold_hours := 0.0
var cold_reason := ""
var thoughts: Array = []     # {text, value, hours}
var task: Dictionary = {}
var carrying: Dictionary = {}
var bed: Node = null
var sleeping := false
var injured_hours := 0.0
var orders_today := 0
var activity := "Idle"
var anim_t := 0.0
var working_anim := false
var lying := 0.0

var body: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_tool: Node3D
var carry_mesh: MeshInstance3D
var name_label: Label3D
var select_ring: MeshInstance3D


func setup(w: Node, d: Dictionary) -> void:
	world = w
	data = d
	name = d["name"].replace(" ", "_")
	for wt in WORK_TYPES:
		priorities[wt] = 3
	priorities["Scout"] = 0
	for s in d["skills"]:
		for wt in WORK_SKILL:
			if WORK_SKILL[wt] == s:
				priorities[wt] = 1 if s != "Scouting" else 2
	if not has_skill("Farming"):
		priorities["Farm"] = 0
	_build_model()


func has_skill(s: String) -> bool:
	return s in data["skills"]


func skill_mult(work: String) -> float:
	if not WORK_SKILL.has(work):
		return 1.0
	var m := 1.6 if has_skill(WORK_SKILL[work]) else 0.75
	if injured_hours > 0.0:
		m *= 0.5
	return m


func _build_model() -> void:
	var role: String = data["skills"][0]
	var shirt: Color = ROLE_COLORS.get(role, Color(0.5, 0.5, 0.5))
	var h: float = data["height"]
	body = Node3D.new()
	add_child(body)
	leg_l = Node3D.new()
	leg_l.position = Vector3(0.12, 0.8, 0)
	body.add_child(leg_l)
	M.part(M.capsule(0.09, 0.8), Color(0.25, 0.22, 0.2), Vector3(0, -0.4, 0), leg_l)
	leg_r = Node3D.new()
	leg_r.position = Vector3(-0.12, 0.8, 0)
	body.add_child(leg_r)
	M.part(M.capsule(0.09, 0.8), Color(0.25, 0.22, 0.2), Vector3(0, -0.4, 0), leg_r)
	M.part(M.capsule(0.24, 0.85), shirt, Vector3(0, 1.15, 0), body)
	M.part(M.sphere(0.17), data["skin"], Vector3(0, 1.72, 0), body)
	M.part(M.sphere(0.175, 8), data["hair"], Vector3(0, 1.78, -0.03), body).scale = Vector3(1, 0.7, 1)
	# role hats make jobs readable at a glance
	match role:
		"Farming":
			M.part(M.cyl(0.36, 0.36, 0.03, 10), Color(0.88, 0.78, 0.45), Vector3(0, 1.86, 0), body)
			M.part(M.cyl(0.14, 0.17, 0.14, 8), Color(0.88, 0.78, 0.45), Vector3(0, 1.93, 0), body)
		"Hunting":
			M.part(M.cyl(0.3, 0.3, 0.03, 10), Color(0.3, 0.22, 0.15), Vector3(0, 1.86, 0), body)
			M.part(M.cyl(0.13, 0.16, 0.18, 8), Color(0.3, 0.22, 0.15), Vector3(0, 1.95, 0), body)
		"Woodcutting":
			M.part(M.sphere(0.18, 8), Color(0.75, 0.15, 0.12), Vector3(0, 1.84, 0), body).scale = Vector3(1, 0.6, 1)
		"Scouting":
			M.part(M.cyl(0.02, 0.2, 0.25, 8), Color(0.2, 0.3, 0.55), Vector3(0, 1.95, 0), body)
		"Building":
			M.part(M.sphere(0.19, 8), Color(0.55, 0.42, 0.25), Vector3(0, 1.82, 0), body).scale = Vector3(1, 0.55, 1)
	arm_tool = Node3D.new()
	arm_tool.position = Vector3(0.3, 1.35, 0)
	body.add_child(arm_tool)
	M.part(M.capsule(0.07, 0.6), shirt.darkened(0.2), Vector3(0, -0.25, 0), arm_tool)
	var tool_c := Color(0.4, 0.4, 0.42) if role in ["Woodcutting", "Building"] else Color(0.45, 0.32, 0.2)
	M.part(M.box(Vector3(0.06, 0.7, 0.06)), Color(0.45, 0.32, 0.2), Vector3(0, -0.55, 0.25), arm_tool).rotation.x = PI / 2.5
	M.part(M.box(Vector3(0.05, 0.18, 0.22)), tool_c, Vector3(0, -0.45, 0.55), arm_tool)
	carry_mesh = M.part(M.box(Vector3(0.6, 0.4, 0.45)), Color(0.6, 0.45, 0.25), Vector3(0, 2.2, 0), body)
	carry_mesh.visible = false
	name_label = Label3D.new()
	name_label.text = data["name"]
	name_label.position = Vector3(0, 2.5, 0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.font_size = 40
	name_label.pixel_size = 0.006
	name_label.outline_size = 8
	name_label.no_depth_test = true
	name_label.visible = false
	add_child(name_label)
	select_ring = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.55
	t.outer_radius = 0.68
	select_ring.mesh = t
	select_ring.material_override = M.mat(Color(1.0, 0.9, 0.4), false)
	select_ring.position.y = 0.05
	select_ring.visible = false
	add_child(select_ring)
	body.scale = Vector3.ONE * h


# ------------------------------------------------------------------ needs and mood

func add_thought(text: String, value: int, hours: float) -> void:
	for t in thoughts:
		if t["text"] == text:
			t["hours"] = maxf(t["hours"], hours)
			return
	thoughts.append({"text": text, "value": value, "hours": hours})


func mood_reasons() -> Array:
	var r := []
	r.append(["Baseline", 55])
	if data["trait"] == "Cheerful":
		r.append(["Cheerful by nature", 8])
	elif data["trait"] == "Gloomy":
		r.append(["Gloomy by nature", -8])
	if food < 0.25:
		r.append(["Hungry", -12])
	if rest < 0.2:
		r.append(["Exhausted", -8])
	if felt_temp < 6.0 and not sleeping:
		r.append(["Cold right now", -6])
	if bed == null and Game.day > 1:
		r.append(["No bed of their own", -4])
	elif bed and bed.kind == "cabin":
		r.append(["Has a cabin bed", 8])
	for t in thoughts:
		r.append([t["text"], t["value"]])
	return r


func mood() -> int:
	var m := 0
	for r in mood_reasons():
		m += r[1]
	return clampi(m, 0, 100)


func warmth_breakdown() -> Dictionary:
	## Returns felt temperature and the reasons, so the inspector can show the cause chain.
	var air := Game.temperature()
	var parts := ["air %d°C" % roundi(air)]
	var t := air
	if sleeping and bed and bed.global_position.distance_to(global_position) < 4.0:
		t += bed.shelter_warmth
		parts.append("%s +%d" % [bed.label.to_lower(), roundi(bed.shelter_warmth)])
	elif sleeping:
		parts.append("sleeping in the open +0")
	var fire = world.nearest_lit_fire(global_position)
	if fire:
		var d: float = fire.global_position.distance_to(global_position)
		if d < 9.0:
			var bonus := 12.0 * clampf(1.0 - (d - 2.0) / 7.0, 0.0, 1.0)
			t += bonus
			parts.append("fire %d m away +%d" % [roundi(d), roundi(bonus)])
		else:
			parts.append("nearest fire %d m away, too far to warm" % roundi(d))
	else:
		parts.append("no fire burning")
	if data["trait"] == "Hardy":
		t += 5.0
		parts.append("hardy +5")
	if not sleeping and task.size() > 0:
		t += 3.0
		parts.append("working +3")
	return {"temp": t, "parts": parts}


func update_needs(hours: float) -> void:
	var hunger_rate := 1.0 / 16.0 if data["trait"] == "Big eater" else 1.0 / 20.0
	food = maxf(0.0, food - hours * hunger_rate)
	if sleeping:
		rest = minf(1.0, rest + hours / 7.0)
	else:
		rest = maxf(0.0, rest - hours / 17.0)
	if injured_hours > 0.0:
		injured_hours = maxf(0.0, injured_hours - hours)
	var w := warmth_breakdown()
	felt_temp = w["temp"]
	if felt_temp < 6.0:
		cold_hours += hours
		cold_reason = "Cold (felt %d°C): %s" % [roundi(felt_temp), ", ".join(w["parts"])]
	for t in thoughts:
		t["hours"] -= hours
	thoughts = thoughts.filter(func(t): return t["hours"] > 0.0)


func morning() -> void:
	orders_today = 0
	if cold_hours > 1.5:
		add_thought("Slept cold", -8, 14.0)
		Game.night_report.append("%s slept cold. %s" % [data["name"], cold_reason])
	elif bed == null:
		add_thought("Slept on the ground", -3, 12.0)
	cold_hours = 0.0


# ------------------------------------------------------------------ simulation

func sleep_hours() -> Vector2:
	if data["trait"] == "Night owl":
		return Vector2(23.0, 7.5)
	return Vector2(21.0, 6.0)


func should_sleep() -> bool:
	var sh := sleep_hours()
	var t := Game.time_of_day
	var night := t >= sh.x or t < sh.y
	return night or rest < 0.08


func tick(hours: float) -> void:
	update_needs(hours)
	if sleeping:
		if not should_sleep() and rest > 0.5:
			sleeping = false
			activity = "Waking up"
		else:
			activity = "Sleeping" + (" in the %s" % bed.label.to_lower() if bed else " by the fire")
			_animate(hours, false, false)
			return
	# needs come before work
	if task.get("type", "") not in ["sleep", "eat", "haul"] or (task.get("type", "") == "haul" and carrying.is_empty()):
		if should_sleep() and task.get("type", "") != "sleep":
			_drop_task()
			task = {"type": "sleep"}
		elif food < 0.35 and Game.stock.food > 0 and task.get("type", "") != "eat":
			_drop_task()
			task = {"type": "eat"}
	if task.is_empty():
		task = world.find_task(self)
	var moving := false
	working_anim = false
	if not task.is_empty():
		moving = _run_task(hours)
	else:
		activity = "Idle"
	_animate(hours, moving, working_anim)


func _drop_task() -> void:
	var tgt = task.get("target")
	if tgt and is_instance_valid(tgt) and tgt.reserved_by == self:
		tgt.reserved_by = null
	if task.get("type", "") == "deliver" and task.get("took", false) and tgt and is_instance_valid(tgt):
		tgt.set_meta("incoming", maxi(0, tgt.get_meta("incoming", 0) - task["n"]))
	if not carrying.is_empty():
		world.drop_item(carrying, global_position)
		carrying = {}
		carry_mesh.visible = false
	task = {}


func cancel_task() -> void:
	_drop_task()


func _done() -> void:
	var tgt = task.get("target")
	if tgt and is_instance_valid(tgt) and tgt.reserved_by == self:
		tgt.reserved_by = null
	task = {}


func move_to(p: Vector3, hours: float, reach := 1.2) -> bool:
	var flat := Vector3(p.x - position.x, 0, p.z - position.z)
	var dist := flat.length()
	if dist <= reach:
		return true
	var spd := WALK_SPEED
	if data["trait"] == "Quick":
		spd *= 1.25
	if injured_hours > 0.0:
		spd *= 0.6
	if not carrying.is_empty():
		spd *= 0.75
	# uphill is slow (Pine Hills), wading the stream is slow
	var ahead := position + flat.normalized() * 1.0
	var rise: float = world.terrain.height_at(ahead.x, ahead.z) - world.terrain.height_at(position.x, position.z)
	if rise > 0.0:
		spd *= clampf(1.0 - rise * 1.2, 0.35, 1.0)
	if world.terrain.in_stream(position.x, position.z):
		spd *= 0.5
	var step := minf(spd * hours, dist - reach * 0.5)
	position += flat.normalized() * step
	position.y = maxf(world.terrain.height_at(position.x, position.z), 0.0)
	var look := Vector3(p.x, position.y, p.z)
	if look.distance_to(position) > 0.1:
		var target_yaw := atan2(flat.x, flat.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 0.3)
	world.reveal(position, 12.0 if task.get("type", "") == "scout" else 6.5)
	return false


func face(p: Vector3) -> void:
	var d := p - position
	if Vector2(d.x, d.z).length() > 0.1:
		rotation.y = atan2(d.x, d.z)


func _carry(kind: String, res: String, amount: int, col: Color) -> void:
	carrying = {"kind": kind, "resource": res, "amount": amount}
	carry_mesh.visible = true
	carry_mesh.material_override = M.mat(col)
	carry_mesh.scale = Vector3(1.4, 0.5, 0.5) if kind == "log" else Vector3.ONE


func _deposit_at_stockpile(hours: float) -> bool:
	var sp: Node3D = world.stockpile
	if move_to(sp.global_position, hours, 2.5):
		Game.stock[carrying["resource"]] = Game.stock.get(carrying["resource"], 0) + carrying["amount"]
		Game.stats[carrying["kind"]] = Game.stats.get(carrying["kind"], 0) + carrying["amount"]
		if carrying.has("furs"):
			Game.stock.furs += carrying["furs"]
		carrying = {}
		carry_mesh.visible = false
		return true
	return false


func _run_task(hours: float) -> bool:
	var t: String = task["type"]
	var tgt = task.get("target")
	if tgt != null and not is_instance_valid(tgt):
		_drop_task()
		return false
	match t:
		"sleep":
			var spot: Vector3 = bed.global_position if bed else world.ground_sleep_spot(self)
			activity = "Heading to bed"
			if move_to(spot, hours, 1.5 if bed else 1.0):
				sleeping = true
				task = {}
			return true
		"eat":
			activity = "Going to eat"
			if move_to(world.stockpile.global_position, hours, 2.5):
				task["t"] = task.get("t", 0.0) + hours
				activity = "Eating"
				if task["t"] >= 0.5:
					if Game.stock.food > 0:
						Game.stock.food -= 1
						Game.stats["eaten"] = Game.stats.get("eaten", 0) + 1
						food = 1.0
					else:
						add_thought("Went hungry: stockpile empty", -10, 12.0)
					task = {}
				return false
			return true
		"goto":
			activity = "Following your order"
			if move_to(task["pos"], hours, 0.8):
				task = {}
				return false
			return true
		"haul":
			if carrying.is_empty():
				activity = "Fetching %s" % tgt.label.to_lower()
				if move_to(tgt.global_position, hours, 1.0):
					var col := Color(0.45, 0.32, 0.2) if tgt.kind == "log" else Color(0.6, 0.45, 0.25)
					if tgt.kind == "meat":
						col = Color(0.55, 0.25, 0.2)
					elif tgt.kind == "bundle":
						col = Color(0.5, 0.36, 0.22)
					elif tgt.kind == "grain":
						col = Color(0.85, 0.72, 0.35)
					_carry(tgt.kind, tgt.resource, tgt.amount, col)
					if tgt.kind == "meat":
						carrying["furs"] = 1
					# a strong back takes a second log or crate along
					if data["trait"] == "Strong back":
						var extra = world.nearby_item(tgt.kind, tgt.global_position, 4.0, tgt)
						if extra:
							carrying["amount"] += extra.amount
							world.remove_item(extra)
					world.remove_item(tgt)
					task.erase("target")
				return true
			activity = "Hauling %s to the stockpile" % carrying["kind"]
			if _deposit_at_stockpile(hours):
				task = {}
				return false
			return true
		"chop":
			activity = "Walking to a tree"
			if move_to(tgt.global_position, hours, 1.4):
				face(tgt.global_position)
				activity = "Chopping a tree"
				working_anim = true
				tgt.chop_progress += hours * skill_mult("Chop")
				if tgt.chop_progress >= 2.0:
					world.fell_tree(tgt)
					_done()
				return false
			return true
		"split":
			activity = "Going to split firewood"
			if move_to(world.stockpile.global_position + Vector3(3.5, 0, 0), hours, 1.0):
				activity = "Splitting firewood"
				working_anim = true
				if not task.get("took", false):
					if Game.stock.wood <= 0:
						task = {}
						return false
					Game.stock.wood -= 1
					task["took"] = true
				task["t"] = task.get("t", 0.0) + hours * skill_mult("Chop")
				if task["t"] >= 0.6:
					Game.stock.firewood += 3
					task = {}
				return false
			return true
		"fuel":
			if not task.get("took", false):
				activity = "Fetching firewood"
				if move_to(world.stockpile.global_position, hours, 2.5):
					var n := mini(mini(4, int(ceil((12.0 - tgt.fuel) / 3.0))), Game.stock.firewood)
					if n <= 0:
						_done()
						return false
					Game.stock.firewood -= n
					task["took"] = true
					task["n"] = n
					_carry("firewood", "firewood", n, Color(0.5, 0.36, 0.22))
				return true
			activity = "Feeding the fire"
			if move_to(tgt.global_position, hours, 1.3):
				tgt.fuel += task["n"] * 3.0
				carrying = {}
				carry_mesh.visible = false
				_done()
				return false
			return true
		"deliver":
			if not task.get("took", false):
				activity = "Fetching wood for the %s" % tgt.label.to_lower()
				if move_to(world.stockpile.global_position, hours, 2.5):
					var cap := 8 if data["trait"] == "Strong back" else 4
					var n := mini(mini(cap, tgt.wood_needed - tgt.wood_delivered - tgt.get_meta("incoming", 0)), Game.stock.wood)
					if n <= 0:
						_done()
						return false
					Game.stock.wood -= n
					tgt.set_meta("incoming", tgt.get_meta("incoming", 0) + n)
					task["took"] = true
					task["n"] = n
					_carry("log", "wood", n, Color(0.45, 0.32, 0.2))
				return true
			activity = "Carrying wood to the %s" % tgt.label.to_lower()
			if move_to(tgt.global_position, hours, 2.8):
				tgt.wood_delivered += task["n"]
				tgt.set_meta("incoming", tgt.get_meta("incoming", 0) - task["n"])
				carrying = {}
				carry_mesh.visible = false
				_done()
				return false
			return true
		"build":
			activity = "Walking to the %s" % tgt.label.to_lower()
			if move_to(tgt.global_position, hours, maxf(tgt.footprint.x, tgt.footprint.y) * 0.6 + 0.4):
				face(tgt.global_position)
				activity = "Building the %s" % tgt.label.to_lower()
				working_anim = true
				tgt.progress += hours * skill_mult("Build")
				tgt.set_build_fraction(tgt.progress / tgt.work_needed)
				task["t"] = task.get("t", 0.0) + hours
				if tgt.progress >= tgt.work_needed:
					world.structure_finished(tgt)
					_done()
				elif task["t"] > 3.0:
					_done()   # give others a chance; re-pick
				return false
			return true
		"forage":
			if carrying.is_empty():
				activity = "Walking to a berry bush"
				if move_to(tgt.global_position, hours, 1.2):
					activity = "Picking berries"
					working_anim = true
					task["t"] = task.get("t", 0.0) + hours * skill_mult("Forage")
					if task["t"] >= 0.6:
						if tgt.berries > 0:
							tgt.berries -= 1
							tgt.update_look()
							_carry("berries", "food", 3, Color(0.7, 0.15, 0.25))
						if tgt.reserved_by == self:
							tgt.reserved_by = null
						if carrying.is_empty():
							task = {}
					return false
				return true
			activity = "Carrying berries to the stockpile"
			if _deposit_at_stockpile(hours):
				task = {}
				return false
			return true
		"hunt":
			if not tgt.alive:
				if carrying.is_empty():
					activity = "Butchering the deer"
					if move_to(tgt.global_position, hours, 1.2):
						_carry("meat", "food", 6, Color(0.55, 0.25, 0.2))
						carrying["furs"] = 1
						world.remove_deer(tgt)
						task.erase("target")
						task["type"] = "haul"
					return true
			activity = "Stalking a deer"
			if move_to(tgt.global_position, hours, 14.0):
				face(tgt.global_position)
				activity = "Aiming at a deer"
				task["t"] = task.get("t", 0.0) + hours
				if task["t"] >= 0.4:
					var chance := 0.75 if has_skill("Hunting") else 0.3
					if randf() < chance:
						world.kill_deer(tgt, self)
						task["t"] = 0.0
					else:
						world.scare_deer(tgt)
						Game.post("%s missed a deer." % data["name"])
						_done()
				return false
			return true
		"sow", "harvest":
			activity = "Walking to the field"
			if move_to(tgt.global_position, hours, 3.5):
				working_anim = true
				if t == "sow":
					activity = "Sowing the field"
					tgt.sow_progress += hours * skill_mult("Farm")
					if tgt.sow_progress >= tgt.work_needed:
						tgt.sown = true
						tgt.growth = 0.05
						tgt.update_crops()
						Game.post("%s sowed the field. It needs about eight days to ripen." % data["name"], "good")
						_done()
				else:
					activity = "Harvesting"
					task["t"] = task.get("t", 0.0) + hours * skill_mult("Farm")
					if task["t"] >= 2.5:
						world.harvest_field(tgt)
						_done()
				return false
			return true
		"scout":
			activity = "Tracking game" if task.get("tracking", false) else "Scouting the interior"
			if task.get("tracking", false) and world.deer.any(func(d): return d.alive and d.visible and d.position.distance_to(position) < 25.0):
				task = {}
				return false
			if move_to(task["pos"], hours, 1.5):
				task = {}
				return false
			return true
	task = {}
	return false


func _animate(hours: float, moving: bool, working: bool) -> void:
	var dt := get_process_delta_time()
	anim_t += dt * (1.0 + Game.SPEEDS[Game.speed_level])
	var target_lie := 1.0 if sleeping else 0.0
	lying = lerpf(lying, target_lie, clampf(dt * 4.0, 0.0, 1.0))
	body.rotation.x = -lying * PI / 2
	body.position.y = lying * 0.25
	if moving and not sleeping:
		var s := sin(anim_t * 9.0)
		leg_l.rotation.x = s * 0.6
		leg_r.rotation.x = -s * 0.6
		body.position.y = absf(s) * 0.06
		arm_tool.rotation.x = -s * 0.4
	elif working:
		leg_l.rotation.x = 0
		leg_r.rotation.x = 0
		arm_tool.rotation.x = -1.2 + absf(sin(anim_t * 5.0)) * 1.8
	else:
		leg_l.rotation.x = 0
		leg_r.rotation.x = 0
		arm_tool.rotation.x = lerpf(arm_tool.rotation.x, 0.0, 0.2)
