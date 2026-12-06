extends Control
## The navigator's parchment chart: choose one of five landing sites, then pick 8 settlers.

signal landed

const INK := Color(0.29, 0.2, 0.12)
const INK_LIGHT := Color(0.29, 0.2, 0.12, 0.35)
const PAPER := Color(0.91, 0.85, 0.7)
const SEA := Color(0.78, 0.8, 0.72)

var coast: PackedVector2Array = PackedVector2Array()
var site_pos: Array = []
var hovered := -1
var selected := -1
var speckles: Array = []
var hills: Array = []

var info_panel: PanelContainer
var info_label: RichTextLabel
var roster_panel: PanelContainer
var roster_box: VBoxContainer
var count_label: Label
var land_button: Button
var checks: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	size = get_viewport_rect().size
	get_viewport().size_changed.connect(func(): size = get_viewport_rect().size)
	resized.connect(_layout)
	_build_ui()
	_layout()


func _layout() -> void:
	var r := Game.rng
	r.seed = Game.world_seed + 17
	var w := size.x * 0.62
	var h := size.y
	coast.clear()
	var noise := FastNoiseLite.new()
	noise.seed = Game.world_seed
	noise.frequency = 0.008
	noise.fractal_octaves = 2
	var steps := 160
	for i in steps + 1:
		var y := -10.0 + (h + 20.0) * float(i) / steps
		var x := w * 0.42 + noise.get_noise_1d(y) * w * 0.16 + noise.get_noise_1d(y * 3.0 + 99.0) * w * 0.015
		coast.append(Vector2(x, y))
	site_pos.clear()
	for i in 5:
		var y := h * (0.14 + 0.18 * i)
		var idx := int(float(steps) * (y + 10.0) / (h + 20.0))
		site_pos.append(coast[clampi(idx, 0, steps)] + Vector2(10, 0))
	speckles.clear()
	for i in 600:
		speckles.append([Vector2(r.randf() * size.x, r.randf() * size.y), r.randf_range(0.5, 2.0), r.randf_range(0.03, 0.1)])
	hills.clear()
	for i in 70:
		var p := Vector2(r.randf_range(w * 0.5, w * 0.98), r.randf() * h)
		if _land_at(p) and _far_from_sites(p, 70.0):
			hills.append([p, r.randi_range(0, 2)])
	queue_redraw()


func _land_at(p: Vector2) -> bool:
	var idx := int(float(coast.size() - 1) * (p.y + 10.0) / (size.y + 20.0))
	idx = clampi(idx, 0, coast.size() - 1)
	return p.x > coast[idx].x + 25.0


func _far_from_sites(p: Vector2, d: float) -> bool:
	for s in site_pos:
		if p.distance_to(s) < d:
			return false
	return true


func _build_ui() -> void:
	var title := Label.new()
	title.text = "Chart of the Eastern Shore, as sighted from the ship"
	title.position = Vector2(30, 18)
	title.add_theme_color_override("font_color", INK)
	title.add_theme_font_size_override("font_size", 26)
	add_child(title)

	var hint := Label.new()
	hint.text = "Hover a circled landing site to read the navigator's notes. Click one to choose it."
	hint.position = Vector2(32, 56)
	hint.add_theme_color_override("font_color", INK_LIGHT.lerp(INK, 0.6))
	add_child(hint)

	info_panel = _paper_panel()
	info_panel.visible = false
	info_panel.custom_minimum_size = Vector2(300, 0)
	add_child(info_panel)
	info_label = RichTextLabel.new()
	info_label.bbcode_enabled = true
	info_label.fit_content = true
	info_label.custom_minimum_size = Vector2(300, 0)
	info_label.add_theme_color_override("default_color", INK)
	info_panel.add_child(info_label)

	roster_panel = _paper_panel()
	roster_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	roster_panel.offset_left = -560
	roster_panel.offset_right = -20
	roster_panel.offset_top = 20
	roster_panel.offset_bottom = -20
	add_child(roster_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	roster_panel.add_child(v)
	var rt := Label.new()
	rt.text = "Ship's roll: choose 8 of 14 to go ashore"
	rt.add_theme_font_size_override("font_size", 20)
	rt.add_theme_color_override("font_color", INK)
	v.add_child(rt)
	roster_box = VBoxContainer.new()
	v.add_child(roster_box)
	for i in Game.roster.size():
		var s: Dictionary = Game.roster[i]
		var cb := CheckBox.new()
		var lv: Dictionary = s["levels"]
		cb.text = "%s   ·   %s %d, %s %d   ·   %s" % [s["name"], s["skills"][0], lv[s["skills"][0]], s["skills"][1], lv[s["skills"][1]], s["trait"]]
		var all := []
		for sk in Game.SKILLS:
			all.append("%s %d" % [sk, lv[sk]])
		cb.tooltip_text = "%s\nSkills (1-20): %s" % [Game.TRAITS[s["trait"]], ", ".join(all)]
		cb.add_theme_color_override("font_color", INK)
		cb.add_theme_color_override("font_hover_color", INK)
		cb.add_theme_color_override("font_pressed_color", Color(0.45, 0.12, 0.08))
		cb.add_theme_color_override("font_hover_pressed_color", Color(0.45, 0.12, 0.08))
		cb.toggled.connect(func(_on): _update_count())
		roster_box.add_child(cb)
		checks.append(cb)
	var h := HBoxContainer.new()
	v.add_child(h)
	count_label = Label.new()
	count_label.add_theme_color_override("font_color", INK)
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(count_label)
	var auto := Button.new()
	auto.text = "Pick a balanced crew for me"
	auto.pressed.connect(_auto_pick)
	h.add_child(auto)
	var tip := Label.new()
	tip.text = "Anyone can do any job, but skill (1 to 20) sets how fast and how well. Skills grow with practice.\nA good crew has a strong farmer, builder, woodcutter, hunter and scout. Hover a name for all their skills."
	tip.add_theme_color_override("font_color", INK_LIGHT.lerp(INK, 0.5))
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(tip)
	land_button = Button.new()
	land_button.text = "Choose a landing site first"
	land_button.disabled = true
	land_button.custom_minimum_size = Vector2(0, 46)
	land_button.pressed.connect(_land)
	v.add_child(land_button)
	_update_count()


func _paper_panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.9, 0.78, 0.96)
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(14)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _auto_pick() -> void:
	var need := Game.SKILLS.duplicate()
	var picked := {}
	for skill in need:
		for i in Game.roster.size():
			if not picked.has(i) and Game.roster[i]["skills"][0] == skill:
				picked[i] = true
				break
	var i := 0
	while picked.size() < 8 and i < Game.roster.size():
		picked[i] = true
		i += 1
	for j in checks.size():
		checks[j].set_pressed_no_signal(picked.has(j))
	_update_count()


func _chosen_indices() -> Array:
	var out := []
	for i in checks.size():
		if checks[i].button_pressed:
			out.append(i)
	return out


func _update_count() -> void:
	var n := _chosen_indices().size()
	count_label.text = "Chosen: %d / 8" % n
	for cb in checks:
		cb.disabled = n >= 8 and not cb.button_pressed
	if selected < 0:
		land_button.text = "Choose a landing site first"
		land_button.disabled = true
	elif n != 8:
		land_button.text = "Choose exactly 8 settlers (%d chosen)" % n
		land_button.disabled = true
	else:
		land_button.text = "Make landfall at %s" % Game.sites[selected]["name"]
		land_button.disabled = false


func _land() -> void:
	Game.site = Game.sites[selected]
	Game.chosen = []
	for i in _chosen_indices():
		Game.chosen.append(Game.roster[i])
	landed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _site_at(event.position)
		if h != hovered:
			hovered = h
			queue_redraw()
		if hovered >= 0:
			var s: Dictionary = Game.sites[hovered]
			info_label.text = "[b][font_size=20]%s[/font_size][/b]\n[i]\"%s\"[/i]\n\nTerrain: %s\nClimate: %s\n[b]%s[/b]" % [
				s["name"], s["note"], s["terrain"], s["climate"], s["twist"]]
			info_panel.visible = true
			info_panel.position = site_pos[hovered] + Vector2(40, -40)
		else:
			info_panel.visible = false
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var h := _site_at(event.position)
		if h >= 0:
			selected = h
			_update_count()
			queue_redraw()


func _site_at(p: Vector2) -> int:
	for i in site_pos.size():
		if p.distance_to(site_pos[i]) < 34.0:
			return i
	return -1


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	# sea, left of the coast
	var sea := PackedVector2Array([Vector2(-10, -10)])
	sea.append_array(coast)
	sea.append(Vector2(-10, size.y + 10))
	draw_colored_polygon(sea, SEA)
	for s in speckles:
		draw_circle(s[0], s[1], Color(0.4, 0.3, 0.15, s[2]))
	# wave hatches
	for i in 40:
		var y := 40.0 + i * (size.y / 40.0)
		var idx := int(float(coast.size() - 1) * (y + 10.0) / (size.y + 20.0))
		var cx := coast[clampi(idx, 0, coast.size() - 1)].x
		var x := fmod(i * 97.0, maxf(cx - 60.0, 10.0)) + 10.0
		draw_arc(Vector2(x, y), 8.0, PI * 1.1, PI * 1.9, 6, INK_LIGHT, 1.0)
		draw_arc(Vector2(x + 14, y), 8.0, PI * 1.1, PI * 1.9, 6, INK_LIGHT, 1.0)
	# coast lines: a heavy one and a faint offshore echo
	draw_polyline(coast, INK, 2.5, true)
	var echo := PackedVector2Array()
	for p in coast:
		echo.append(p - Vector2(12, 0))
	draw_polyline(echo, INK_LIGHT, 1.0, true)
	# sketched hills and trees inland
	for hdata in hills:
		var p: Vector2 = hdata[0]
		match hdata[1]:
			0:
				draw_polyline(PackedVector2Array([p + Vector2(-12, 6), p + Vector2(0, -8), p + Vector2(12, 6)]), INK_LIGHT, 1.5)
			1:
				draw_line(p + Vector2(0, 8), p + Vector2(0, -2), INK_LIGHT, 1.5)
				draw_polyline(PackedVector2Array([p + Vector2(-6, 2), p + Vector2(0, -10), p + Vector2(6, 2), p + Vector2(-6, 2)]), INK_LIGHT, 1.2)
			_:
				draw_arc(p, 5.0, 0, TAU, 10, INK_LIGHT, 1.2)
	# unexplored interior label
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(size.x * 0.4, size.y * 0.5), "UNCHARTED INTERIOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK_LIGHT)
	# compass rose
	var c := Vector2(70, size.y - 80)
	draw_arc(c, 30, 0, TAU, 32, INK, 1.5)
	draw_line(c + Vector2(0, -42), c + Vector2(0, 42), INK, 1.5)
	draw_line(c + Vector2(-42, 0), c + Vector2(42, 0), INK, 1.5)
	draw_string(font, c + Vector2(-5, -46), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	# the ship
	var ship := Vector2(coast[0].x * 0.4 + 20, size.y * 0.5)
	draw_colored_polygon(PackedVector2Array([ship + Vector2(-16, 0), ship + Vector2(16, 0), ship + Vector2(10, 8), ship + Vector2(-10, 8)]), INK)
	draw_line(ship, ship + Vector2(0, -24), INK, 2.0)
	draw_colored_polygon(PackedVector2Array([ship + Vector2(1, -22), ship + Vector2(14, -6), ship + Vector2(1, -6)]), INK_LIGHT)
	# landing sites
	for i in site_pos.size():
		var p: Vector2 = site_pos[i]
		var s: Dictionary = Game.sites[i]
		var col := Color(0.55, 0.12, 0.08) if i == selected else INK
		var rad := 26.0 if i == hovered else 22.0
		draw_arc(p, rad, 0.2, TAU + 0.5, 40, col, 3.0 if i == selected else 2.0, true)
		draw_string(font, p + Vector2(34, -4), s["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
		draw_string(font, p + Vector2(34, 16), "\"" + s["note"] + "\"", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK_LIGHT.lerp(INK, 0.5))
