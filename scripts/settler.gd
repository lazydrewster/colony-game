extends Node3D
## One settler: needs, mood with reasons, work priorities, and a simple task runner.

const E := preload("res://scripts/entities.gd")
const M := preload("res://scripts/models.gd")

const WORK_TYPES := ["Haul", "Build", "Chop", "Forage", "Hunt", "Fish", "Farm", "Cook", "Craft", "Research", "Scout"]
const TOOL_WORK := ["Build", "Chop", "Farm", "Craft"]   # slower without tools, and wears them
const WORK_SKILL := {"Build": "Building", "Chop": "Woodcutting", "Forage": "Foraging", "Fish": "Hunting", "Craft": "Building",
	"Hunt": "Hunting", "Farm": "Farming", "Cook": "Cooking", "Research": "Research", "Scout": "Scouting"}
const ROLE_COLORS := {
	"Woodcutting": Color(0.58, 0.22, 0.17), "Building": Color(0.64, 0.49, 0.24), "Farming": Color(0.41, 0.5, 0.23),
	"Hunting": Color(0.35, 0.3, 0.2), "Foraging": Color(0.46, 0.28, 0.42), "Scouting": Color(0.26, 0.38, 0.52),
	"Cooking": Color(0.8, 0.77, 0.68), "Research": Color(0.3, 0.3, 0.42),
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
	if not data.has("tool"):
		data["tool"] = 0.5 + float(hash(d["name"]) % 50) / 100.0   # the tools they came with
	name = d["name"].replace(" ", "_")
	set_main_job("")
	_build_model()


const JOBS := {"Woodcutter": "Chop", "Builder": "Build", "Farmer": "Farm", "Hunter": "Hunt",
	"Forager": "Forage", "Cook": "Cook", "Researcher": "Research", "Scout": "Scout", "Hauler": "Haul"}


func set_main_job(job: String) -> void:
	## A main job puts that work first; everything else stays possible at normal priority.
	## With no job given, the settler's two best skills come first.
	data["job"] = job
	for wt in WORK_TYPES:
		priorities[wt] = 3
	priorities["Scout"] = 4
	if job == "":
		for s in data["skills"]:
			for wt in WORK_SKILL:
				if WORK_SKILL[wt] == s:
					priorities[wt] = 1 if s != "Scouting" else 2
	elif JOBS.has(job):
		priorities[JOBS[job]] = 1


func level(skill: String) -> int:
	return int(data["levels"].get(skill, 1))


func has_skill(s: String) -> bool:
	return level(s) >= 9


func work_level(work: String) -> int:
	return level(WORK_SKILL[work]) if WORK_SKILL.has(work) else 10


func skill_mult(work: String) -> float:
	# level 1 = 0.46x, level 10 = 1.0x, level 20 = 1.6x
	var m := 0.4 + work_level(work) * 0.06 if WORK_SKILL.has(work) else 1.0
	if injured_hours > 0.0:
		m *= 0.5
	if work in TOOL_WORK and not has_tools():
		m *= 0.7
	if data.get("child", false):
		m *= 0.5
	return m


var rod: Node3D


func _show_rod(on: bool) -> void:
	if on and rod == null:
		rod = Node3D.new()
		add_child(rod)
		var pole := M.part(M.cyl(0.012, 0.025, 2.6, 5), Color(0.55, 0.42, 0.25), Vector3(0, 0, 1.2), rod)
		pole.rotation.x = PI / 2
		var line := M.part(M.cyl(0.004, 0.004, 1.6, 3), Color(0.9, 0.9, 0.85), Vector3(0, -0.8, 2.5), rod)
		line.name = "line"
		rod.position = Vector3(0.25, 1.15 * float(data["height"]), 0.2)
		rod.rotation.x = -0.45
	if rod:
		rod.visible = on
		if on:
			rod.rotation.x = -0.45 + sin(Time.get_ticks_msec() / 600.0) * 0.05


func _land_fish(dock: Node) -> void:
	var fish := M.part(M.sphere(0.12, 6), Color(0.6, 0.66, 0.72), Vector3.ZERO, null)
	fish.scale = Vector3(0.6, 0.6, 1.6)
	world.add_child(fish)
	var from: Vector3 = global_transform * Vector3(0, 0, 3.0)
	from.y = 0.0
	var to: Vector3 = dock.global_transform * Vector3(-0.6, 0.9, 3.6)
	fish.global_position = from
	var mid := (from + to) * 0.5 + Vector3(0, 2.5, 0)
	var tw := world.create_tween()
	tw.tween_property(fish, "global_position", mid, 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(fish, "global_position", to, 0.35).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		fish.queue_free()
		if is_instance_valid(dock):
			dock.goods += 1 + (1 if level("Hunting") >= 13 and randf() < 0.3 else 0)
			dock.update_goods())


func set_child_scale(f: float) -> void:
	if body:
		body.scale = Vector3.ONE * f


func has_tools() -> bool:
	return float(data.get("tool", 0.0)) > 0.0


func wear_tools(work: String, hours: float) -> void:
	## Tools wear with use: a set lasts roughly a week of steady work.
	if not work in TOOL_WORK or not has_tools():
		return
	data["tool"] = float(data["tool"]) - hours * 0.012
	if not has_tools():
		Game.post("%s's tools are worn out. Work goes slower until they get a new set%s." % [data["name"], "" if Game.stock.get("tools", 0) > 0 else " (none in store: build a workshop)"], "warn")


func practice(work: String, hours: float) -> void:
	## Skills grow with use; each level takes longer than the last.
	if not WORK_SKILL.has(work):
		return
	wear_tools(work, hours)
	var sk: String = WORK_SKILL[work]
	var lv := level(sk)
	if lv >= 20:
		return
	var xp: float = data["xp"].get(sk, 0.0) + hours
	var need := 2.0 + lv * 0.8
	if xp >= need:
		xp -= need
		data["levels"][sk] = lv + 1
		if lv + 1 in [9, 13, 17, 20]:
			Game.post("%s is getting better at %s (now %d, %s)." % [data["name"], sk.to_lower(), lv + 1, Game.skill_word(lv + 1)], "good")
	data["xp"][sk] = xp


func _build_model() -> void:
	## A small jointed figure: boots, trousers, shirt in the colour of their best skill,
	## a role hat, a face, and arms that swing; the right hand holds their tool.
	var role: String = data["skills"][0]
	var shirt: Color = ROLE_COLORS.get(role, Color(0.5, 0.5, 0.5))
	var skin: Color = data["skin"]
	var hair: Color = data["hair"]
	var r := RandomNumberGenerator.new()
	r.seed = hash(data["name"])
	var trousers: Color = [Color(0.28, 0.25, 0.22), Color(0.35, 0.3, 0.22), Color(0.22, 0.25, 0.3), Color(0.4, 0.36, 0.3)][r.randi() % 4]
	var boots := Color(0.2, 0.14, 0.1)
	var leather := Color(0.32, 0.21, 0.12)
	var h: float = data["height"]
	var female: bool = data.get("female", r.randf() < 0.45)
	body = Node3D.new()
	add_child(body)
	# pelvis joins the legs to the body
	M.part(M.capsule(0.17, 0.4), trousers, Vector3(0, 0.86, 0), body).scale = Vector3(1.15, 0.6, 0.85)
	for side in [1, -1]:
		var leg := Node3D.new()
		leg.position = Vector3(0.1 * side, 0.84, 0)
		body.add_child(leg)
		M.part(M.sphere(0.09, 8), trousers, Vector3.ZERO, leg)
		M.part(M.capsule(0.088, 0.46), trousers, Vector3(0, -0.2, 0), leg)
		var knee := Node3D.new()
		knee.position = Vector3(0, -0.4, 0)
		leg.add_child(knee)
		M.part(M.sphere(0.08, 7), trousers.darkened(0.05), Vector3.ZERO, knee)
		M.part(M.capsule(0.078, 0.42), trousers.darkened(0.06), Vector3(0, -0.17, 0), knee)
		# boots with a cuff and a sole
		M.part(M.cyl(0.085, 0.08, 0.2, 8), boots, Vector3(0, -0.31, 0), knee)
		M.part(M.cyl(0.092, 0.092, 0.04, 8), leather.lightened(0.1), Vector3(0, -0.21, 0), knee)
		M.part(M.box(Vector3(0.14, 0.09, 0.26)), boots, Vector3(0, -0.39, 0.05), knee)
		M.part(M.box(Vector3(0.15, 0.025, 0.28)), Color(0.1, 0.07, 0.05), Vector3(0, -0.435, 0.05), knee)
		leg.set_meta("knee", knee)
		if side == 1:
			leg_l = leg
		else:
			leg_r = leg
	# torso: shirt, a waistcoat or apron by role, collar, buttons, belt with buckle and pouch
	M.part(M.capsule(0.2, 0.62), shirt, Vector3(0, 1.13, 0), body).scale = Vector3(1.05, 1, 0.78)
	if female:
		M.part(M.cyl(0.21, 0.3, 0.42, 12), shirt.darkened(0.12), Vector3(0, 0.78, 0), body).scale = Vector3(1, 1, 0.85)
	for i in 3:
		M.part(M.sphere(0.017, 5), Color(0.85, 0.8, 0.65), Vector3(0, 1.02 + i * 0.11, 0.158), body)
	M.part(M.cyl(0.11, 0.13, 0.06, 10), shirt.lightened(0.25), Vector3(0, 1.44, 0.01), body)
	for sx in [-1, 1]:
		M.part(M.box(Vector3(0.09, 0.05, 0.02)), shirt.lightened(0.25), Vector3(sx * 0.05, 1.42, 0.115), body).rotation.z = sx * 0.5
	M.part(M.cyl(0.195, 0.195, 0.07, 12), leather, Vector3(0, 0.95, 0), body).scale = Vector3(1.05, 1, 0.82)
	M.part(M.box(Vector3(0.07, 0.06, 0.02)), Color(0.75, 0.65, 0.35), Vector3(0, 0.95, 0.165), body)
	M.part(M.box(Vector3(0.1, 0.12, 0.06)), leather.lightened(0.08), Vector3(0.15, 0.88, 0.1), body).rotation.y = -0.5
	match role:
		"Building", "Woodcutting":
			M.part(M.box(Vector3(0.3, 0.46, 0.03)), Color(0.55, 0.42, 0.28), Vector3(0, 0.98, 0.165), body)
			M.part(M.box(Vector3(0.12, 0.08, 0.02)), Color(0.45, 0.34, 0.22), Vector3(0.06, 0.92, 0.185), body)
		"Hunting", "Scouting":
			for sx in [-1, 1]:
				M.part(M.box(Vector3(0.14, 0.44, 0.04)), shirt.darkened(0.3), Vector3(sx * 0.1, 1.14, 0.15), body).rotation.z = sx * -0.06
		"Cooking":
			M.part(M.box(Vector3(0.32, 0.55, 0.03)), Color(0.9, 0.88, 0.82), Vector3(0, 0.98, 0.165), body)
		"Research":
			for sx in [-1, 1]:
				M.part(M.box(Vector3(0.14, 0.5, 0.04)), Color(0.22, 0.22, 0.3), Vector3(sx * 0.1, 1.1, 0.15), body)
	# neck and head
	M.part(M.cyl(0.06, 0.07, 0.12, 8), skin, Vector3(0, 1.5, 0), body)
	var head := Node3D.new()
	head.position = Vector3(0, 1.66, 0)
	body.add_child(head)
	M.part(M.sphere(0.15, 12), skin, Vector3.ZERO, head).scale = Vector3(0.93, 1.08, 1.0)
	M.part(M.sphere(0.1, 8), skin, Vector3(0, -0.07, 0.04), head).scale = Vector3(1.0, 0.8, 1.0)
	for sx in [-1, 1]:
		# ears, eyes with whites, brows, cheeks
		M.part(M.sphere(0.035, 6), skin.darkened(0.05), Vector3(sx * 0.14, 0.0, 0.0), head).scale = Vector3(0.6, 1.0, 0.8)
		M.part(M.sphere(0.026, 6), Color(0.95, 0.94, 0.9), Vector3(sx * 0.052, 0.025, 0.128), head).scale = Vector3(1.2, 0.85, 0.6)
		M.part(M.sphere(0.015, 5), Color(0.15, 0.1, 0.06) if r.randf() < 0.6 else Color(0.2, 0.32, 0.45), Vector3(sx * 0.052, 0.025, 0.142), head)
		M.part(M.box(Vector3(0.05, 0.012, 0.02)), hair.darkened(0.2), Vector3(sx * 0.054, 0.068, 0.135), head).rotation.z = sx * -0.12
		M.part(M.sphere(0.025, 5), skin.lerp(Color(0.85, 0.4, 0.35), 0.25), Vector3(sx * 0.075, -0.03, 0.115), head)
	M.part(M.cyl(0.0, 0.026, 0.06, 5), skin.darkened(0.08), Vector3(0, -0.005, 0.15), head).rotation.x = PI / 2
	M.part(M.box(Vector3(0.05, 0.012, 0.02)), Color(0.5, 0.22, 0.2), Vector3(0, -0.065, 0.135), head)
	# hair: cap of hair, then a style
	M.part(M.sphere(0.157, 12), hair, Vector3(0, 0.05, -0.025), head).scale = Vector3(1.0, 0.85, 1.0)
	if female:
		M.part(M.sphere(0.13, 8), hair, Vector3(0, -0.06, -0.1), head).scale = Vector3(1.05, 1.3, 0.75)
		if r.randf() < 0.5:
			M.part(M.sphere(0.06, 6), hair, Vector3(0, 0.02, -0.17), head)
	else:
		if r.randf() < 0.45:
			# a beard
			M.part(M.sphere(0.09, 7), hair, Vector3(0, -0.1, 0.07), head).scale = Vector3(1.05, 0.8, 0.7)
			M.part(M.box(Vector3(0.08, 0.02, 0.02)), hair, Vector3(0, -0.045, 0.14), head)
	# role hats make jobs readable at a glance
	match role:
		"Farming":
			M.part(M.cyl(0.32, 0.32, 0.025, 12), Color(0.88, 0.78, 0.45), Vector3(0, 0.11, 0), head)
			M.part(M.cyl(0.12, 0.15, 0.13, 10), Color(0.88, 0.78, 0.45), Vector3(0, 0.18, 0), head)
			M.part(M.cyl(0.152, 0.152, 0.03, 10), Color(0.6, 0.2, 0.15), Vector3(0, 0.14, 0), head)
		"Hunting":
			M.part(M.cyl(0.27, 0.27, 0.025, 12), Color(0.3, 0.22, 0.15), Vector3(0, 0.11, 0), head)
			M.part(M.cyl(0.11, 0.15, 0.17, 10), Color(0.3, 0.22, 0.15), Vector3(0, 0.2, 0), head)
			M.part(M.box(Vector3(0.02, 0.16, 0.05)), Color(0.85, 0.85, 0.8), Vector3(0.13, 0.22, 0), head).rotation.z = -0.3
		"Woodcutting":
			M.part(M.sphere(0.165, 8), Color(0.75, 0.15, 0.12), Vector3(0, 0.07, 0), head).scale = Vector3(1, 0.65, 1)
			M.part(M.sphere(0.05, 5), Color(0.9, 0.85, 0.8), Vector3(0, 0.18, 0), head)
		"Scouting":
			M.part(M.cyl(0.01, 0.18, 0.22, 10), Color(0.2, 0.3, 0.55), Vector3(0, 0.2, 0), head)
			M.part(M.box(Vector3(0.02, 0.18, 0.03)), Color(0.85, 0.3, 0.2), Vector3(0.1, 0.28, 0), head).rotation.z = -0.5
		"Building":
			M.part(M.sphere(0.165, 8), Color(0.55, 0.42, 0.25), Vector3(0, 0.06, 0), head).scale = Vector3(1, 0.6, 1)
			M.part(M.box(Vector3(0.3, 0.02, 0.1)), Color(0.55, 0.42, 0.25), Vector3(0, 0.04, 0.15), head)
		"Foraging":
			M.part(M.sphere(0.165, 8), Color(0.55, 0.3, 0.5), Vector3(0, 0.05, -0.02), head).scale = Vector3(1.05, 0.75, 1.05)
	# arms: shoulder, upper arm, elbow, forearm with a rolled cuff, hand; the right one carries the tool
	var arms := []
	for side in [-1, 1]:
		var arm := Node3D.new()
		arm.position = Vector3(0.235 * side, 1.37, 0)
		body.add_child(arm)
		M.part(M.sphere(0.085, 8), shirt.darkened(0.05), Vector3.ZERO, arm)
		M.part(M.capsule(0.068, 0.32), shirt.darkened(0.08), Vector3(0, -0.13, 0), arm)
		var elbow := Node3D.new()
		elbow.position = Vector3(0, -0.28, 0)
		arm.add_child(elbow)
		M.part(M.sphere(0.064, 7), shirt.darkened(0.08), Vector3.ZERO, elbow)
		M.part(M.capsule(0.058, 0.24), shirt.darkened(0.1), Vector3(0, -0.09, 0), elbow)
		M.part(M.cyl(0.066, 0.066, 0.05, 8), shirt.lightened(0.2), Vector3(0, -0.16, 0), elbow)
		M.part(M.capsule(0.045, 0.14), skin, Vector3(0, -0.21, 0), elbow)
		M.part(M.sphere(0.052, 7), skin, Vector3(0, -0.29, 0.01), elbow).scale = Vector3(0.9, 1.1, 0.75)
		arm.set_meta("elbow", elbow)
		arms.append(arm)
	var arm_l: Node3D = arms[0]
	arm_l.set_meta("arm", true)
	body.set_meta("arm_l", arm_l)
	arm_tool = arms[1]
	var tool := Node3D.new()
	tool.position = Vector3(0, -0.29, 0.05)
	tool.rotation.x = PI / 2.3
	arm_tool.get_meta("elbow").add_child(tool)
	var handle := Color(0.48, 0.34, 0.2)
	var metal := Color(0.45, 0.46, 0.5)
	match role:
		"Woodcutting", "Building":
			M.part(M.cyl(0.02, 0.025, 0.75, 5), handle, Vector3(0, 0.3, 0), tool)
			M.part(M.box(Vector3(0.04, 0.12, 0.2) if role == "Woodcutting" else Vector3(0.06, 0.08, 0.14)), metal, Vector3(0, 0.62, 0.06), tool)
		"Hunting":
			M.part(M.cyl(0.02, 0.02, 1.0, 5), Color(0.3, 0.22, 0.15), Vector3(0, 0.3, 0), tool)
			M.part(M.cyl(0.03, 0.03, 0.3, 5), handle, Vector3(0, -0.1, 0), tool)
		"Farming":
			M.part(M.cyl(0.02, 0.025, 1.1, 5), handle, Vector3(0, 0.45, 0), tool)
			M.part(M.box(Vector3(0.04, 0.04, 0.22)), metal, Vector3(0, 1.0, 0.1), tool)
		"Foraging":
			M.part(M.cyl(0.12, 0.09, 0.16, 8), Color(0.65, 0.52, 0.3), Vector3(0, 0.0, 0.0), tool)
		_:
			M.part(M.cyl(0.025, 0.03, 1.3, 5), handle, Vector3(0, 0.4, 0), tool)
	carry_mesh = M.part(M.box(Vector3(0.6, 0.4, 0.45)), Color(0.6, 0.45, 0.25), Vector3(0, 2.05, 0), body)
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
	elif bed and bed.kind == "house":
		r.append(["Lives in a timber house", 12])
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
	var parts := ["air %s" % Game.temp_text(air)]
	var t := air
	if sleeping and bed and bed.global_position.distance_to(global_position) < 4.0:
		t += bed.shelter_warmth
		parts.append("%s +%d" % [bed.label.to_lower(), roundi(bed.shelter_warmth)])
		if bed.kind in ["cabin", "house"] and air < 8.0:
			if bed.house_fuel > 0.0:
				t += 6.0
				parts.append("stove lit +6")
			else:
				t -= 4.0
				parts.append("stove cold, no firewood -4")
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
		cold_reason = "Cold (felt %s): %s" % [Game.temp_text(felt_temp), ", ".join(w["parts"])]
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
			visible = true
			if bed:
				position = Vector3(bed.door_point().x, position.y, bed.door_point().z)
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
		elif food < 0.35 and (Game.ready_food() > 0 or (food < 0.2 and Game.stock.food > 0)) and task.get("type", "") != "eat":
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
	if task.get("inside", false):
		visible = true
	_show_rod(false)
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
	_show_rod(false)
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
	spd *= 1.0 + 0.35 * world.path_at(position)    # worn paths are quicker going
	var step := minf(spd * hours, dist - reach * 0.5)
	position += flat.normalized() * step
	world.tread(position, step)
	position.y = maxf(maxf(world.terrain.height_at(position.x, position.z), 0.0), world.deck_at(position))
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


func _go_inside(st: Node, hours: float, stay: float) -> bool:
	## Walk to a building's door, step inside for a moment, come back out. True when done.
	if not task.get("inside", false):
		if move_to(st.door_point(), hours, 0.6):
			task["inside"] = true
			task["in_t"] = 0.0
			visible = false
		return false
	task["in_t"] += hours
	if task["in_t"] >= stay:
		visible = true
		task.erase("inside")
		return true
	return false


func _go_inside_stay(st: Node, hours: float) -> bool:
	## Walk in through the door and stay inside (for work done indoors). True once inside.
	if not task.get("inside", false):
		if move_to(st.door_point(), hours, 0.6):
			task["inside"] = true
			visible = false
		return false
	return true


func _finish_inside() -> void:
	if task.get("inside", false):
		task.erase("inside")
		visible = true


func _deposit_at_stockpile(hours: float) -> bool:
	## Food goes into the warehouse, firewood into the woodshed, the rest to the stockpile.
	var store: Node = world.store_for(carrying["resource"], position)
	var arrived := false
	if store != null:
		arrived = _go_inside(store, hours, 0.12)
	else:
		arrived = move_to(world.stockpile.global_position, hours, 2.5)
	if arrived:
		world.store_carry(carrying)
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
			var spot: Vector3 = bed.door_point() if bed else world.ground_sleep_spot(self)
			activity = "Heading home to bed" if bed else "Heading to bed"
			if move_to(spot, hours, 0.6 if bed else 1.0):
				sleeping = true
				if bed and bed.built:
					visible = false
				task = {}
			return true
		"eat":
			activity = "Going to eat"
			if not task.has("hall"):
				var h0: Node = world.nearest_built("hall", position) if Game.food_kinds.get("meals", 0) + Game.food_kinds.get("stew", 0) > 0 else null
				task["hall"] = h0 if h0 and h0.position.distance_to(position) < 90.0 else null
			var hall: Node = task["hall"] if is_instance_valid(task["hall"]) else null
			var fs: Node = hall if hall else world.store_for("food", position)
			if hall:
				activity = "Going to the mess hall"
				if not task.get("inside", false):
					if move_to(hall.door_point(), hours, 0.6):
						task["inside"] = true
						visible = false
					return true
			if hall or move_to(fs.door_point() if fs else world.stockpile.global_position, hours, 1.0 if fs else 2.5):
				task["t"] = task.get("t", 0.0) + hours
				activity = "Eating"
				if task["t"] >= 0.5:
					var k := Game.take_kind_from(1, true)
					if k == "" and food < 0.2:
						# starving: raw food will do, at a price
						k = Game.take_kind_from(1, false)
						if k != "":
							add_thought("Starving: ate raw %s" % Game.FOOD_NAMES.get(k, "food"), -6, 16.0)
							if randf() < 0.25:
								injured_hours = maxf(injured_hours, 16.0)
								add_thought("Sick from raw food", -8, 20.0)
								Game.post("%s is sick from eating raw %s." % [data["name"], Game.FOOD_NAMES.get(k, "food")], "warn")
					if k != "":
						Game.stats["eaten"] = Game.stats.get("eaten", 0) + 1
						food = 1.0
						if k in ["meals", "stew"]:
							add_thought("Ate a hot meal" if k == "meals" else "Ate a hearty kitchen stew", 4 if k == "meals" else 6, 10.0)
							if hall:
								add_thought("Ate with everyone at the mess hall", 4, 14.0)
						elif k == "stores":
							add_thought("Ate ship's biscuit again", -1, 8.0)
						elif not k in ["eggs", "milk", "fruit"]:
							add_thought("Ate cold %s" % Game.FOOD_NAMES.get(k, "food"), 0, 8.0)
					elif Game.stock.food > 0:
						add_thought("Hungry: only raw food left, nobody has cooked", -6, 10.0)
					else:
						add_thought("Went hungry: stores empty", -10, 12.0)
					if task.get("inside", false):
						visible = true
					task = {}
				return false
			return true
		"graze":
			activity = "Desperate: eating berries off a bush"
			if move_to(tgt.global_position, hours, 1.2):
				working_anim = true
				task["t"] = task.get("t", 0.0) + hours
				if task["t"] >= 0.4:
					if tgt.berries > 0:
						tgt.berries -= 1
						tgt.update_look()
						food = minf(1.0, food + 0.6)
					add_thought("Starving: ate berries off a bush", -6, 12.0)
					_done()
				return false
			return true
		"cook":
			activity = "Going to cook"
			var kitchen: bool = tgt.kind == "kitchen"
			if (kitchen and _go_inside_stay(tgt, hours)) or (not kitchen and move_to(tgt.global_position + Vector3(1.2, 0, 0.6), hours, 0.6)):
				if not kitchen:
					face(tgt.global_position)
				activity = "Cooking stew in the kitchen" if kitchen else "Cooking a pot of food at the fire"
				working_anim = true
				if not task.get("took", false):
					if Game.raw_food() < 4:
						_done()
						return false
					if kitchen or tgt.fuel <= 0.0:
						if Game.stock.firewood <= 0:
							_finish_inside()
							_done()
							return false
						Game.stock.firewood -= 1
						tgt.fuel += 2.0
					Game.take_kind_from(4, false)
					task["took"] = true
				task["t"] = task.get("t", 0.0) + hours * skill_mult("Cook")
				practice("Cook", hours)
				if task["t"] >= (0.5 if kitchen else 1.0):
					var n := 5 + (2 if Game.tech_done("hearth") else 0) + (1 if level("Cooking") >= 13 else 0) + (1 if kitchen else 0)
					Game.add_food("stew" if kitchen else "meals", n)
					_finish_inside()
					Game.stats["meals"] = Game.stats.get("meals", 0) + n
					_done()
				return false
			return true
		"research":
			activity = "Walking to the study"
			if move_to(tgt.global_position + Vector3(0, 0, 1.3), hours, 0.6):
				face(tgt.global_position)
				var cur: String = Game.research["current"]
				if cur == "":
					_done()
					return false
				activity = "Researching %s" % Game.TECHS[cur]["name"].to_lower()
				working_anim = true
				Game.add_research(hours * skill_mult("Research"))
				practice("Research", hours)
				task["t"] = task.get("t", 0.0) + hours
				if task["t"] >= 3.0 or Game.research["current"] != cur:
					_done()
				return false
			return true
		"play":
			activity = "Playing near camp"
			if move_to(task["pos"], hours * 0.6, 0.8):
				task["t"] = task.get("t", 0.0) + hours
				if task["t"] > 1.0:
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
					carrying["food"] = tgt.food_kind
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
			activity = "Hauling %s to %s" % [carrying["kind"], world.store_name(carrying["resource"])]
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
				tgt.chop_progress += hours * skill_mult("Chop") * (1.25 if Game.tech_done("axes") else 1.0)
				practice("Chop", hours)
				if tgt.chop_progress >= 2.0:
					world.fell_tree(tgt)
					_done()
				return false
			return true
		"plant":
			activity = "Going to plant a sapling"
			if move_to(tgt.global_position, hours, 1.0):
				activity = "Planting a sapling"
				working_anim = true
				task["t"] = task.get("t", 0.0) + hours * skill_mult("Chop")
				practice("Chop", hours * 0.5)
				if task["t"] >= 0.4:
					tgt.plant()
					_done()
				return false
			return true
		"split":
			activity = "Going to split firewood"
			var shed: Node = world.nearest_built("woodshed", position)
			var block: Vector3 = (shed.global_transform * (shed.chop_spot + Vector3(-0.7, 0, 0.3))) if shed else world.stockpile.global_position + Vector3(3.5, 0, 0)
			if move_to(block, hours, 0.5):
				if shed:
					face(shed.global_transform * shed.chop_spot)
				activity = "Splitting firewood at the chopping block" if shed else "Splitting firewood"
				working_anim = true
				if not task.get("took", false):
					if Game.stock.wood <= 0:
						task = {}
						return false
					Game.stock.wood -= 1
					task["took"] = true
				task["t"] = task.get("t", 0.0) + hours * skill_mult("Chop") * (1.25 if Game.tech_done("axes") else 1.0)
				practice("Chop", hours)
				if task["t"] >= 0.6:
					Game.stock.firewood += 3
					Game.stats["split"] = Game.stats.get("split", 0) + 3
					task = {}
				return false
			return true
		"fuel":
			if not task.get("took", false):
				activity = "Fetching firewood"
				var ws: Node = world.store_for("firewood", position)
				if (ws != null and _go_inside(ws, hours, 0.08)) or (ws == null and move_to(world.stockpile.global_position, hours, 2.5)):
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
				practice("Build", hours)
				tgt.set_build_fraction(tgt.progress / tgt.work_needed)
				task["t"] = task.get("t", 0.0) + hours
				if tgt.progress >= tgt.work_needed:
					world.structure_finished(tgt)
					_done()
				elif task["t"] > 3.0:
					_done()   # give others a chance; re-pick
				return false
			return true
		"get_tool":
			activity = "Fetching a new set of tools"
			var shop: Node = world.nearest_built("workshop", position)
			if move_to(shop.global_position + Vector3(0, 0, 1.4) if shop else world.stockpile.global_position, hours, 1.4 if shop else 2.5):
				if Game.stock.get("tools", 0) > 0:
					Game.stock.tools -= 1
					data["tool"] = 1.0
				task = {}
				return false
			return true
		"craft":
			activity = "Walking to the workshop"
			if move_to(tgt.global_position + Vector3(0, 0, 1.3), hours, 0.7):
				face(tgt.global_position)
				if not task.get("paid", false):
					if Game.stock.wood < 2:
						_done()
						return false
					Game.stock.wood -= 2
					task["paid"] = true
				activity = "Making tools at the workshop"
				working_anim = true
				task["t"] = task.get("t", 0.0) + hours * skill_mult("Craft")
				practice("Craft", hours)
				if task["t"] >= 2.5:
					Game.stock["tools"] = Game.stock.get("tools", 0) + 1
					Game.stats["tools"] = Game.stats.get("tools", 0) + 1
					_done()
				return false
			return true
		"fish":
			if carrying.is_empty():
				activity = "Walking to the fishing dock"
				var end: Vector3 = tgt.global_transform * Vector3(0.4, 0.8, 3.6)
				if move_to(end, hours, 0.8):
					position.y = end.y
					face(tgt.global_transform * Vector3(0.4, 0.8, 8.0))
					activity = "Fishing off the dock"
					_show_rod(true)
					task["t"] = task.get("t", 0.0) + hours * skill_mult("Fish")
					practice("Fish", hours)
					if task["t"] >= 0.7:
						# a bite: haul the fish out of the water and onto the pile on the dock
						task["t"] = 0.0
						_land_fish(tgt)
						if tgt.goods >= 4:
							var n: int = tgt.goods
							tgt.goods = 0
							tgt.update_goods()
							if tgt.reserved_by == self:
								tgt.reserved_by = null
							_show_rod(false)
							_carry("fish", "food", n, Color(0.55, 0.62, 0.68))
							carrying["food"] = "fish"
					return false
				return true
			activity = "Carrying fish to %s" % world.store_name("food")
			if _deposit_at_stockpile(hours):
				task = {}
				return false
			return true
		"collect":
			if carrying.is_empty():
				activity = "Going to the %s" % tgt.label.to_lower()
				if move_to(tgt.global_position, hours, maxf(tgt.footprint.x, tgt.footprint.y) * 0.45):
					activity = {"coop": "Collecting eggs", "goatpen": "Milking the goats", "snares": "Checking the snares", "berryfield": "Picking berries", "orchard": "Picking fruit"}.get(tgt.kind, "Collecting")
					working_anim = true
					task["t"] = task.get("t", 0.0) + hours * skill_mult("Farm" if tgt.kind != "snares" else "Hunt")
					if task["t"] >= 0.5:
						var n: int = mini(tgt.goods, 8)
						tgt.goods -= n
						tgt.update_goods()
						if tgt.reserved_by == self:
							tgt.reserved_by = null
						if n <= 0:
							task = {}
							return false
						var cols := {"eggs": Color(0.95, 0.9, 0.8), "milk": Color(0.92, 0.9, 0.85), "rabbit": Color(0.55, 0.45, 0.35), "berries": Color(0.7, 0.15, 0.25), "fruit": Color(0.85, 0.25, 0.15)}
						_carry(tgt.goods_kind, "food", n * (2 if tgt.goods_kind == "rabbit" else 1), cols.get(tgt.goods_kind, Color.WHITE))
						carrying["food"] = tgt.goods_kind
					return false
				return true
			activity = "Carrying %s to %s" % [Game.FOOD_NAMES.get(carrying.get("food", ""), "food"), world.store_name("food")]
			if _deposit_at_stockpile(hours):
				task = {}
				return false
			return true
		"forage_wood":
			if carrying.is_empty():
				activity = "Looking for mushrooms and nuts in the woods"
				if move_to(tgt.global_position, hours, 1.4):
					activity = "Gathering under the trees"
					working_anim = true
					task["t"] = task.get("t", 0.0) + hours * skill_mult("Forage")
					practice("Forage", hours)
					if task["t"] >= 1.0:
						tgt.set_meta("foraged", Game.day)
						if tgt.reserved_by == self:
							tgt.reserved_by = null
						_carry("forage", "food", 2 + (1 if level("Foraging") >= 12 else 0), Color(0.6, 0.45, 0.3))
						carrying["food"] = "forage"
					return false
				return true
			activity = "Carrying mushrooms and nuts to %s" % world.store_name("food")
			if _deposit_at_stockpile(hours):
				task = {}
				return false
			return true
		"stoke":
			if not task.get("took", false):
				activity = "Fetching firewood for the %s stove" % tgt.label.to_lower()
				var ws: Node = world.store_for("firewood", position)
				if (ws != null and _go_inside(ws, hours, 0.08)) or (ws == null and move_to(world.stockpile.global_position, hours, 2.5)):
					var n := mini(2, Game.stock.firewood)
					if n <= 0:
						_done()
						return false
					Game.stock.firewood -= n
					task["took"] = true
					task["n"] = n
					_carry("firewood", "firewood", n, Color(0.75, 0.6, 0.4))
				return true
			activity = "Stocking the %s stove" % tgt.label.to_lower()
			if move_to(tgt.door_point(), hours, 0.8):
				tgt.house_fuel += task["n"] * 4.0
				carrying = {}
				carry_mesh.visible = false
				_done()
				return false
			return true
		"worship":
			activity = "Going to the service"
			if _go_inside(tgt, hours, 1.0):
				add_thought("Went to the service at the church", 5, 100.0)
				data["worshipped"] = Game.day
				task = {}
				return false
			if not visible:
				activity = "At the church service"
			return true
		"dismantle":
			activity = "Walking to the %s" % tgt.label.to_lower()
			if not tgt.dismantle:
				_done()
				return false
			if move_to(tgt.global_position, hours, maxf(tgt.footprint.x, tgt.footprint.y) * 0.6 + 0.4):
				face(tgt.global_position)
				activity = "Taking down the %s" % tgt.label.to_lower()
				working_anim = true
				tgt.dismantle_progress += hours * skill_mult("Build")
				practice("Build", hours)
				tgt.set_build_fraction(1.0 - tgt.dismantle_progress / (tgt.work_needed * 0.35))
				if tgt.dismantle_progress >= tgt.work_needed * 0.35:
					_done()
					world.finish_dismantle(tgt)
				return false
			return true
		"forage":
			if carrying.is_empty():
				activity = "Walking to a berry bush"
				if move_to(tgt.global_position, hours, 1.2):
					activity = "Picking berries"
					working_anim = true
					task["t"] = task.get("t", 0.0) + hours * skill_mult("Forage")
					practice("Forage", hours)
					if task["t"] >= 0.6:
						if tgt.berries > 0:
							tgt.berries -= 1
							tgt.update_look()
							_carry("berries", "food", 3, Color(0.7, 0.15, 0.25))
							carrying["food"] = "berries"
						if tgt.reserved_by == self:
							tgt.reserved_by = null
						if carrying.is_empty():
							task = {}
					return false
				return true
			activity = "Carrying berries to %s" % world.store_name("food")
			if _deposit_at_stockpile(hours):
				task = {}
				return false
			return true
		"hunt":
			if not tgt.alive:
				if carrying.is_empty():
					activity = "Butchering the deer"
					if move_to(tgt.global_position, hours, 1.2):
						_carry("meat", "food", world.meat_yield(), Color(0.55, 0.25, 0.2))
						carrying["food"] = "meat"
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
					var chance := clampf(0.15 + level("Hunting") * 0.045, 0.15, 0.95)
					practice("Hunt", 1.0)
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
					practice("Farm", hours)
					if tgt.sow_progress >= tgt.work_needed:
						tgt.sown = true
						tgt.growth = 0.05
						tgt.update_crops()
						Game.post("%s sowed the field with %s. It needs about %d days to ripen." % [data["name"], Game.CROPS[tgt.crop]["name"].to_lower(), int(Game.CROPS[tgt.crop]["days"])], "good")
						_done()
				else:
					activity = "Harvesting"
					task["t"] = task.get("t", 0.0) + hours * skill_mult("Farm")
					practice("Farm", hours)
					if task["t"] >= 2.5:
						world.harvest_field(tgt, self)
						_done()
				return false
			return true
		"scout":
			activity = "Tracking game" if task.get("tracking", false) else "Scouting the interior"
			if task.get("tracking", false) and world.deer.any(func(d): return d.alive and d.visible and d.position.distance_to(position) < 25.0):
				task = {}
				return false
			practice("Scout", hours * 0.5)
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
	var arm_l: Node3D = body.get_meta("arm_l")
	var carrying_now := not carrying.is_empty()
	var knee_l: Node3D = leg_l.get_meta("knee")
	var knee_r: Node3D = leg_r.get_meta("knee")
	var elbow_l: Node3D = arm_l.get_meta("elbow")
	var elbow_r: Node3D = arm_tool.get_meta("elbow")
	if moving and not sleeping:
		var s := sin(anim_t * 9.0)
		leg_l.rotation.x = s * 0.6
		leg_r.rotation.x = -s * 0.6
		knee_l.rotation.x = maxf(0.0, -cos(anim_t * 9.0)) * 0.9
		knee_r.rotation.x = maxf(0.0, cos(anim_t * 9.0)) * 0.9
		elbow_l.rotation.x = -0.35
		elbow_r.rotation.x = -0.35
		body.position.y = absf(s) * 0.05
		if carrying_now:
			arm_l.rotation.x = -2.6
			arm_tool.rotation.x = -2.6
		else:
			arm_l.rotation.x = -s * 0.5
			arm_tool.rotation.x = s * 0.4
	elif working:
		leg_l.rotation.x = 0.15
		leg_r.rotation.x = -0.1
		knee_l.rotation.x = 0.2
		knee_r.rotation.x = 0.1
		elbow_l.rotation.x = -0.5
		elbow_r.rotation.x = -0.3 - absf(sin(anim_t * 5.0)) * 0.6
		arm_l.rotation.x = -0.6
		arm_tool.rotation.x = -1.6 + absf(sin(anim_t * 5.0)) * 1.9
	else:
		leg_l.rotation.x = lerpf(leg_l.rotation.x, 0.0, 0.2)
		leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.0, 0.2)
		knee_l.rotation.x = lerpf(knee_l.rotation.x, 0.0, 0.2)
		knee_r.rotation.x = lerpf(knee_r.rotation.x, 0.0, 0.2)
		elbow_l.rotation.x = lerpf(elbow_l.rotation.x, -0.6 if carrying_now else -0.1, 0.2)
		elbow_r.rotation.x = lerpf(elbow_r.rotation.x, -0.6 if carrying_now else -0.1, 0.2)
		arm_l.rotation.x = lerpf(arm_l.rotation.x, -2.6 if carrying_now else 0.0, 0.2)
		arm_tool.rotation.x = lerpf(arm_tool.rotation.x, -2.6 if carrying_now else 0.0, 0.2)
