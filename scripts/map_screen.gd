extends Control
## The navigator's parchment chart: choose one of five landing sites, then pick the first 5 settlers.

signal landed

const Portrait := preload("res://scripts/portrait.gd")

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
var rivers: Array = []       # PackedVector2Array each, from inland to the coast
var forests: Array = []      # tree glyph positions
var ranges: Array = []       # mountain peaks [pos, size]
var islets: Array = []
var soundings: Array = []

var info_panel: PanelContainer
var info_label: RichTextLabel
var roster_panel: PanelContainer
var roster_box: VBoxContainer
var count_label: Label
var land_button: Button
var checks: Array = []
var paper_rect: ColorRect
var wob := FastNoiseLite.new()
var washes: Array = []       # watercolour blots [pos, radius, colour]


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
	_layout_detail(r, w, h)
	wob.seed = Game.world_seed + 3
	wob.frequency = 0.05
	if paper_rect:
		paper_rect.size = size
		(paper_rect.material as ShaderMaterial).set_shader_parameter("screen_size", size)
	washes.clear()
	for q in forests:
		if r.randf() < 0.35:
			washes.append([q, r.randf_range(16, 30), Color(0.45, 0.55, 0.3, 0.07)])
	for pk in ranges:
		washes.append([pk[0], pk[1] * 1.6, Color(0.55, 0.42, 0.28, 0.07)])
	for i in 40:
		var q := Vector2(r.randf_range(w * 0.45, size.x), r.randf() * h)
		if _land_at(q):
			washes.append([q, r.randf_range(30, 80), Color(0.62, 0.6, 0.36, 0.045)])
	hills.clear()
	for i in 70:
		var p := Vector2(r.randf_range(w * 0.5, w * 0.98), r.randf() * h)
		if _land_at(p) and _far_from_sites(p, 70.0):
			hills.append([p, r.randi_range(0, 2)])
	queue_redraw()


func _coast_x(y: float) -> float:
	var idx := int(float(coast.size() - 1) * (y + 10.0) / (size.y + 20.0))
	return coast[clampi(idx, 0, coast.size() - 1)].x


func _layout_detail(r: RandomNumberGenerator, w: float, h: float) -> void:
	# rivers wander down from the interior and reach the sea; the delta and bay sites sit at a mouth
	rivers.clear()
	for i in 5:
		var kind: String = Game.sites[i]["kind"]
		if kind in ["flats", "bay", "hills"] or r.randf() < 0.3:
			var mouth := Vector2(_coast_x(site_pos[i].y + 30.0), site_pos[i].y + 30.0)
			var pts := PackedVector2Array()
			var p := Vector2(w * r.randf_range(0.9, 1.05), mouth.y + r.randf_range(10, 110))
			var steps := 48
			var ph := r.randf() * TAU
			for k in steps + 1:
				var t := float(k) / steps
				var target := p.lerp(mouth, t)
				target.y += (sin(t * 14.0 + ph) * 12.0 + sin(t * 31.0 + ph * 2.0) * 4.0) * (1.0 - t * 0.9)
				pts.append(target)
			rivers.append(pts)
	forests.clear()
	for c in 9:
		var centre := Vector2(r.randf_range(w * 0.55, w * 0.97), r.randf_range(80, h - 40))
		if not _land_at(centre) or not _far_from_sites(centre, 60.0):
			continue
		for k in r.randi_range(10, 22):
			var q := centre + Vector2(r.randf_range(-40, 40), r.randf_range(-28, 28))
			if _land_at(q) and _far_from_sites(q, 45.0):
				forests.append(q)
	ranges.clear()
	var start := Vector2(w * r.randf_range(0.78, 0.9), h * r.randf_range(0.05, 0.2))
	for k in 14:
		var q := start + Vector2(r.randf_range(-10, 10) + sin(k * 0.7) * 20.0, k * h * 0.06)
		if _land_at(q) and _far_from_sites(q, 60.0) and q.y < h - 20:
			ranges.append([q, r.randf_range(12, 22)])
	islets.clear()
	for k in 7:
		var y := r.randf_range(60, h - 60)
		var q := Vector2(_coast_x(y) - r.randf_range(30, 120), y)
		if _far_from_sites(q, 50.0):
			islets.append([q, r.randf_range(4, 10)])
	soundings.clear()
	for k in 26:
		var y := r.randf_range(90, h - 30)
		var cx := _coast_x(y)
		var dist := r.randf_range(25, maxf(cx - 30.0, 30.0))
		soundings.append([Vector2(cx - dist, y), str(int(2 + dist / 14.0 + r.randf_range(0, 4)))])


## A line as if inked by hand: points nudged by noise, drawn twice with a faint second pass.
func _wobbly(pts: PackedVector2Array, amp: float, step: float = 6.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var n := maxi(1, int(a.distance_to(b) / step))
		for j in n:
			var q := a.lerp(b, float(j) / n)
			out.append(q + Vector2(wob.get_noise_2d(q.x, q.y + 50.0), wob.get_noise_2d(q.x + 90.0, q.y)) * amp)
	if pts.size() > 0:
		out.append(pts[pts.size() - 1])
	return out


func _ink(pts: PackedVector2Array, col: Color, w: float, amp: float = 1.2) -> void:
	if pts.size() < 2:
		return
	draw_polyline(_wobbly(pts, amp), col, w, true)
	var faint := col
	faint.a *= 0.35
	var shifted := PackedVector2Array()
	for q in pts:
		shifted.append(q + Vector2(0.8, 0.6))
	draw_polyline(_wobbly(shifted, amp * 1.6), faint, maxf(w * 0.6, 0.8), true)


func _shifted_coast(dx: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in coast.size():
		var q := coast[k]
		out.append(Vector2(q.x + dx + wob.get_noise_1d(q.y * 0.6 + dx * 7.0) * absf(dx) * 0.25, q.y))
	return out


func _band(a: PackedVector2Array, b: PackedVector2Array, col: Color) -> void:
	var poly := PackedVector2Array(a)
	for k in range(b.size() - 1, -1, -1):
		poly.append(b[k])
	draw_colored_polygon(poly, col)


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
	# paper texture, multiplied over the drawn chart (UI panels sit above it)
	paper_rect = ColorRect.new()
	paper_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/parchment.gdshader")
	pm.set_shader_parameter("seed", float(Game.world_seed % 1000))
	paper_rect.material = pm
	add_child(paper_rect)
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
	rt.text = "Ship's roll: choose %d of %d to go ashore first" % [Game.START_CREW, Game.roster.size()]
	rt.add_theme_font_size_override("font_size", 20)
	rt.add_theme_color_override("font_color", INK)
	v.add_child(rt)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	for i in Game.roster.size():
		var card := _settler_card(i)
		grid.add_child(card)
		checks.append(card)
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
	tip.text = "Anyone can do any job, but skill (1 to 20) sets how fast and how well. Skills grow with practice.\nThe rest stay aboard and follow later with the Company ship. Click a card to choose or drop someone."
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


func _card_style(on: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.98, 0.93, 0.8) if on else Color(0.9, 0.85, 0.72, 0.6)
	sb.border_color = Color(0.55, 0.12, 0.08) if on else INK_LIGHT
	sb.set_border_width_all(3 if on else 1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(6)
	return sb


func _settler_card(i: int) -> PanelContainer:
	## Portrait from the real 3D model, name, trait, and a bar for each skill (1-20).
	var s: Dictionary = Game.roster[i]
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.set_meta("on", false)
	card.tooltip_text = "%s: %s" % [s["trait"], Game.TRAITS[s["trait"]]]
	card.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			var on: bool = card.get_meta("on", false)
			if on or _chosen_indices().size() < Game.START_CREW:
				card.set_meta("on", not on)
				_update_count())
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(hb)
	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(left)
	var pic := TextureRect.new()
	pic.texture = Portrait.make(self, s, 144)
	pic.custom_minimum_size = Vector2(72, 72)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := PanelContainer.new()
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.78, 0.72, 0.58)
	fsb.border_color = INK
	fsb.set_border_width_all(1)
	frame.add_theme_stylebox_override("panel", fsb)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	left.add_child(frame)
	var tr := Label.new()
	tr.text = s["trait"]
	tr.add_theme_font_size_override("font_size", 11)
	tr.add_theme_color_override("font_color", INK_LIGHT.lerp(INK, 0.7))
	tr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tr.custom_minimum_size = Vector2(72, 0)
	tr.autowrap_mode = TextServer.AUTOWRAP_WORD
	left.add_child(tr)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 0)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(right)
	var nm := Label.new()
	nm.text = s["name"]
	nm.add_theme_font_size_override("font_size", 15)
	nm.add_theme_color_override("font_color", INK)
	right.add_child(nm)
	var lv: Dictionary = s["levels"]
	var bars := Control.new()
	bars.custom_minimum_size = Vector2(150, Game.SKILLS.size() * 12)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.draw.connect(func():
		var font := ThemeDB.fallback_font
		for k in Game.SKILLS.size():
			var sk: String = Game.SKILLS[k]
			var y := k * 12.0
			var strong: bool = sk in s["skills"]
			var col := Color(0.55, 0.12, 0.08) if strong else INK
			bars.draw_string(font, Vector2(0, y + 10), sk, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
			var bx := 72.0
			var bw := bars.size.x - bx - 18.0
			bars.draw_rect(Rect2(bx, y + 3, bw, 7), Color(0.4, 0.3, 0.18, 0.18))
			bars.draw_rect(Rect2(bx, y + 3, bw * float(lv[sk]) / 20.0, 7), col.lerp(Color(0.75, 0.55, 0.25), 0.0 if strong else 0.45))
			bars.draw_string(font, Vector2(bars.size.x - 15, y + 10), str(lv[sk]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col))
	right.add_child(bars)
	return card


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
	var picked: Array = Game.auto_crew()
	for j in checks.size():
		checks[j].set_meta("on", picked.has(j))
	_update_count()


func _chosen_indices() -> Array:
	var out := []
	for i in checks.size():
		if checks[i].get_meta("on", false):
			out.append(i)
	return out


func _update_count() -> void:
	var n := _chosen_indices().size()
	count_label.text = "Chosen: %d / %d" % [n, Game.START_CREW]
	for c in checks:
		c.add_theme_stylebox_override("panel", _card_style(c.get_meta("on", false)))
		c.modulate.a = 0.55 if n >= Game.START_CREW and not c.get_meta("on", false) else 1.0
	if selected < 0:
		land_button.text = "Choose a landing site first"
		land_button.disabled = true
	elif n != Game.START_CREW:
		land_button.text = "Choose exactly %d settlers (%d chosen)" % [Game.START_CREW, n]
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
	# watercolour: shallow water washes hugging the shore, deeper blue bleeding out to sea
	for dx in [-70.0, -44.0, -26.0, -12.0]:
		_band(_shifted_coast(dx), coast, Color(0.48, 0.64, 0.66, 0.09))
	_ink(_shifted_coast(-70.0), Color(0.36, 0.5, 0.55, 0.25), 1.0, 2.0)
	# land: ochre-green wash along the shore, blots inland
	for dx in [10.0, 30.0, 60.0]:
		_band(coast, _shifted_coast(dx), Color(0.6, 0.62, 0.38, 0.07))
	for wsh in washes:
		var c0: Vector2 = wsh[0]
		var rr: float = wsh[1]
		var poly := PackedVector2Array()
		for k in 14:
			var a := TAU * k / 14.0
			poly.append(c0 + Vector2(cos(a), sin(a) * 0.8) * rr * (0.75 + 0.5 * (wob.get_noise_2d(c0.x + k * 13.0, c0.y) + 0.5)))
		draw_colored_polygon(poly, wsh[2])
		poly.append(poly[0])
		var rim: Color = wsh[2]
		rim.a *= 1.6
		draw_polyline(poly, rim, 1.2, true)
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
	_ink(coast, INK, 2.4, 1.5)
	_ink(_shifted_coast(-12.0), INK_LIGHT, 1.0, 1.5)
	# short shore hatching just inland, like a pen shading the beach
	for k in range(0, coast.size(), 2):
		var q := coast[k]
		draw_line(q + Vector2(3, 0), q + Vector2(9, 2), INK_LIGHT, 1.0)
	# sketched hills and trees inland
	for hdata in hills:
		var p: Vector2 = hdata[0]
		match hdata[1]:
			0:
				_ink(PackedVector2Array([p + Vector2(-12, 6), p + Vector2(0, -8), p + Vector2(12, 6)]), INK_LIGHT, 1.5, 0.8)
			1:
				draw_line(p + Vector2(0, 8), p + Vector2(0, -2), INK_LIGHT, 1.5)
				draw_polyline(PackedVector2Array([p + Vector2(-6, 2), p + Vector2(0, -10), p + Vector2(6, 2), p + Vector2(-6, 2)]), INK_LIGHT, 1.2)
			_:
				draw_arc(p, 5.0, 0, TAU, 10, INK_LIGHT, 1.2)
	var font := ThemeDB.fallback_font
	# soundings and offshore rocks
	for sd in soundings:
		draw_string(font, sd[0], sd[1], HORIZONTAL_ALIGNMENT_CENTER, -1, 10, INK_LIGHT)
	for isl in islets:
		var c0: Vector2 = isl[0]
		var rr: float = isl[1]
		var poly := PackedVector2Array()
		for k in 9:
			var a := TAU * k / 9.0
			poly.append(c0 + Vector2(cos(a), sin(a) * 0.7) * rr * (0.8 + 0.3 * sin(a * 3.0 + rr)))
		draw_colored_polygon(poly, PAPER.darkened(0.05))
		poly.append(poly[0])
		draw_polyline(poly, INK, 1.2, true)
	# mountain range: peaks with hatching on the shaded side
	for pk in ranges:
		var q: Vector2 = pk[0]
		var sz: float = pk[1]
		var a := q + Vector2(-sz, sz * 0.5)
		var top := q + Vector2(0, -sz * 0.7)
		var b := q + Vector2(sz, sz * 0.5)
		draw_colored_polygon(PackedVector2Array([a, top, b]), PAPER.lightened(0.05))
		_ink(PackedVector2Array([a, top, b]), INK, 1.6, 0.9)
		for k in 4:
			var t := 0.25 + float(k) * 0.17
			var s0 := top.lerp(b, t)
			draw_line(s0, s0 + Vector2(-sz * 0.18, sz * 0.32), INK_LIGHT, 1.0)
	# forests: little round-topped trees
	for q in forests:
		draw_line(q + Vector2(0, 5), q + Vector2(0, 1), INK_LIGHT.lerp(INK, 0.4), 1.2)
		draw_circle(q + Vector2(0, -2), 4.0, Color(0.42, 0.45, 0.28, 0.45))
		draw_arc(q + Vector2(0, -2), 4.0, 0, TAU, 10, INK_LIGHT.lerp(INK, 0.4), 1.0)
	# rivers, widening toward the mouth
	for rv in rivers:
		var wv := _wobbly(rv, 1.0, 4.0)
		for k in wv.size() - 1:
			var t := float(k) / float(wv.size() - 1)
			draw_line(wv[k], wv[k + 1], Color(0.48, 0.62, 0.66, 0.35), 4.0 + t * 6.0, true)
		for k in wv.size() - 1:
			var t := float(k) / float(wv.size() - 1)
			draw_line(wv[k], wv[k + 1], Color(0.3, 0.36, 0.4, 0.9), 0.8 + t * 2.0, true)
	# rhumb lines from the compass
	var c := Vector2(70, size.y - 80)
	for k in 16:
		var a := TAU * k / 16.0
		draw_line(c, c + Vector2(cos(a), sin(a)) * 900.0, Color(INK.r, INK.g, INK.b, 0.06), 1.0)
	# unexplored interior label
	draw_string(font, Vector2(size.x * 0.4, size.y * 0.5), "UNCHARTED INTERIOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK_LIGHT)
	# compass star: eight points, each half shaded
	draw_circle(c, 34, PAPER.lightened(0.04))
	draw_arc(c, 34, 0, TAU, 40, INK, 1.5)
	draw_arc(c, 30, 0, TAU, 40, INK_LIGHT, 1.0)
	for k in 8:
		var a := TAU * k / 8.0 - PI / 2
		var ln := 46.0 if k % 2 == 0 else 28.0
		var tip := c + Vector2(cos(a), sin(a)) * ln
		var l := c + Vector2(cos(a - PI / 2), sin(a - PI / 2)) * 6.0
		var rr := c + Vector2(cos(a + PI / 2), sin(a + PI / 2)) * 6.0
		draw_colored_polygon(PackedVector2Array([c, tip, l]), INK)
		draw_colored_polygon(PackedVector2Array([c, tip, rr]), PAPER)
		draw_polyline(PackedVector2Array([l, tip, rr]), INK, 1.0, true)
	draw_circle(c, 3, INK)
	draw_string(font, c + Vector2(-6, -50), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	# scale bar in leagues
	var sb0 := Vector2(140, size.y - 40)
	for k in 4:
		var rect := Rect2(sb0 + Vector2(k * 30, 0), Vector2(30, 6))
		draw_rect(rect, INK if k % 2 == 0 else PAPER)
		draw_rect(rect, INK, false, 1.0)
	draw_string(font, sb0 + Vector2(0, -6), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
	draw_string(font, sb0 + Vector2(112, -6), "4 leagues", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
	# cartouche behind the title
	var cr := Rect2(18, 10, 680, 72)
	draw_rect(cr, Color(0.96, 0.92, 0.8, 0.92))
	draw_rect(cr, INK, false, 2.0)
	draw_rect(cr.grow(-4), INK_LIGHT, false, 1.0)
	for corner in [cr.position, cr.position + Vector2(cr.size.x, 0), cr.position + Vector2(0, cr.size.y), cr.end]:
		draw_circle(corner, 5, PAPER)
		draw_arc(corner, 5, 0, TAU, 12, INK, 1.2)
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
