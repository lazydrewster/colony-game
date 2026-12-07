extends CanvasLayer
## Paper-and-ink HUD: clock and speed, stockpile and winter goal, build tools, inspector with
## "why" chains, work priorities grid, message feed, morning digest and letters.

const INK := Color(0.25, 0.18, 0.1)
const RED := Color(0.6, 0.15, 0.08)
const GREEN := Color(0.2, 0.42, 0.15)

const Settler := preload("res://scripts/settler.gd")
const Icons := preload("res://scripts/icons.gd")
const Terrain := preload("res://scripts/terrain.gd")
const E := preload("res://scripts/entities.gd")

var world: Node
var top_label: RichTextLabel
var goal_label: RichTextLabel
var speed_buttons: Array = []
var inspector: PanelContainer
var inspector_text: RichTextLabel
var prio_panel: PanelContainer
var prio_grid: GridContainer
var feed: VBoxContainer
var hover: Label
var modal: PanelContainer
var modal_title: Label
var modal_text: RichTextLabel
var modal_buttons: HBoxContainer
var digest: PanelContainer
var digest_text: RichTextLabel
var objectives_label: RichTextLabel
var tool_buttons := {}
var stock_labels := {}
var dock_panel: PanelContainer
var dock_pages := {}
var dock_tabs := {}
var people_box: VBoxContainer
var ship_button: Button
var soil_button: Button
var help: PanelContainer
var refresh := 0.0
var inspector_actions: HFlowContainer
var actions_key := ""
var crop_row: HBoxContainer
var crop_buttons := {}
var research_box: VBoxContainer
var research_key := ""
var build_items: Array = []
var research_tracker: Button
var guide_label: RichTextLabel
var guide_step := 0
var guide_hidden := false
var guide_box: VBoxContainer
var guide_buttons: HBoxContainer
var seen_tabs := {}

const GUIDE := [
	["Look around", "Pan with WASD, zoom with the wheel, turn with Q and E (or right-drag), tilt with right-drag up and down or Page Up/Down. Click anyone to see what they're doing and why."],
	["Shelter first", "Open Build, then Housing, and place a tent or two near the stockpile. Hold Shift to place several. The doors face you; R turns them."],
	["A fire pit", "Build, Food, Fire pit. The fire keeps people warm at night and is where raw food gets cooked into meals."],
	["Mark trees to chop", "Open Zones, pick Chop trees and drag over trees near camp. Woodcutters only fell trees you've marked."],
	["Food from the wild", "Zones: Pick berries over bushes, and paint a Hunting ground on a herd. Hunters stop when the herd gets small."],
	["Lay out a field", "Build, Food, Field. Choose a crop, then press and drag to size it. Check the soil map first: green is good ground."],
	["Firewood", "Build, Industry, Woodshed. Logs are split into firewood at its chopping block; set how much to keep in Zones."],
	["Start research", "Build, Industry, Study, then open the Research tab and pick a tech. The tracker at the top right blinks when it's time to choose again."],
	["Who does what", "Open People to give anyone a main job, or press P to fine-tune priorities. Anyone can do anything; skill sets the pace."],
	["Ready for winter", "Get the food and firewood totals above to their targets before the first frost. Cook raw food so it can be eaten, and build cabins before the cold."],
]


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# top bar: date and clock, stock with icons, speed
	var top := _panel()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 10
	top.offset_right = -10
	top.offset_top = 8
	root.add_child(top)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 14)
	top.add_child(th)
	top_label = _rich(false)
	top_label.custom_minimum_size = Vector2(420, 26)
	top_label.mouse_filter = Control.MOUSE_FILTER_STOP
	top_label.tooltip_text = "Click the temperature to switch between °C and °F."
	top_label.meta_underlined = false
	top_label.meta_clicked.connect(func(_m): Game.use_fahrenheit = not Game.use_fahrenheit)
	th.add_child(top_label)
	for k in ["food", "raw", "wood", "firewood", "furs", "tools"]:
		var icon := TextureRect.new()
		icon.texture = Icons.get_icon("meal" if k == "food" else ("meat" if k == "raw" else k), 32)
		icon.custom_minimum_size = Vector2(24, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.tooltip_text = k.capitalize()
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		th.add_child(icon)
		var l := Label.new()
		l.add_theme_color_override("font_color", INK)
		l.add_theme_font_size_override("font_size", 18)
		l.custom_minimum_size = Vector2(44, 0)
		l.tooltip_text = k.capitalize()
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		th.add_child(l)
		stock_labels[k] = l
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(spacer)
	var labels := ["II", "1x", "2x", "3x", "4x"]
	for i in labels.size():
		var b := Button.new()
		b.text = labels[i]
		b.toggle_mode = true
		b.tooltip_text = "Pause (Space)" if i == 0 else "Speed %d (key %d)" % [i, i]
		b.pressed.connect(func(): Game.set_speed(i))
		th.add_child(b)
		speed_buttons.append(b)
	Game.speed_changed.connect(_on_speed)
	_on_speed(Game.speed_level)

	# goal under the top bar
	var gp := _panel()
	gp.position = Vector2(10, 58)
	gp.custom_minimum_size = Vector2(330, 0)
	root.add_child(gp)
	var gv := VBoxContainer.new()
	gp.add_child(gv)
	goal_label = _rich(true)
	goal_label.custom_minimum_size = Vector2(320, 0)
	gv.add_child(goal_label)
	objectives_label = _rich(true)
	objectives_label.custom_minimum_size = Vector2(320, 0)
	gv.add_child(objectives_label)
	guide_box = VBoxContainer.new()
	gv.add_child(guide_box)
	guide_box.add_child(HSeparator.new())
	guide_label = _rich(true)
	guide_label.custom_minimum_size = Vector2(320, 0)
	guide_box.add_child(guide_label)
	var gb := HBoxContainer.new()
	guide_box.add_child(gb)
	guide_buttons = gb
	var gnext := Button.new()
	gnext.text = "Next tip"
	gnext.pressed.connect(func(): guide_step = mini(guide_step + 1, GUIDE.size() - 1))
	gb.add_child(gnext)
	var ghide := Button.new()
	ghide.text = "Hide guide"
	ghide.pressed.connect(func(): guide_hidden = true; guide_box.visible = false)
	gb.add_child(ghide)

	# research tracker, under the time controls
	research_tracker = Button.new()
	research_tracker.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	research_tracker.offset_left = -330
	research_tracker.offset_right = -10
	research_tracker.offset_top = 60
	research_tracker.offset_bottom = 92
	research_tracker.icon = Icons.get_icon("research", 32)
	research_tracker.add_theme_constant_override("icon_max_width", 20)
	research_tracker.alignment = HORIZONTAL_ALIGNMENT_LEFT
	research_tracker.clip_text = true
	research_tracker.pressed.connect(func(): _open_tab("Research"))
	root.add_child(research_tracker)

	_build_dock(root)

	# inspector, right side
	inspector = _panel()
	inspector.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	inspector.offset_left = -400
	inspector.offset_right = -10
	inspector.offset_top = 98
	inspector.visible = false
	root.add_child(inspector)
	var iv := VBoxContainer.new()
	inspector.add_child(iv)
	inspector_text = _rich(true)
	inspector_text.custom_minimum_size = Vector2(380, 0)
	iv.add_child(inspector_text)
	inspector_actions = HFlowContainer.new()
	iv.add_child(inspector_actions)

	# message feed, bottom left
	feed = VBoxContainer.new()
	feed.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	feed.offset_left = -640
	feed.offset_right = -12
	feed.offset_top = -260
	feed.offset_bottom = -40
	feed.custom_minimum_size = Vector2(620, 220)
	feed.alignment = BoxContainer.ALIGNMENT_END
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(feed)
	Game.message.connect(_on_message)

	hover = Label.new()
	hover.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hover.offset_top = -34
	hover.offset_left = -300
	hover.offset_right = 300
	hover.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hover.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
	hover.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.04))
	hover.add_theme_constant_override("outline_size", 6)
	root.add_child(hover)

	_build_priorities(root)
	_build_modal(root)
	_build_digest(root)
	_build_help(root)


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.9, 0.78, 0.93)
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _rich(fit: bool) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = fit
	r.scroll_active = false
	r.add_theme_color_override("default_color", INK)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _on_speed(level: int) -> void:
	for i in speed_buttons.size():
		speed_buttons[i].set_pressed_no_signal(i == level)


func _process(delta: float) -> void:
	refresh += delta
	if refresh < 0.2:
		return
	refresh = 0.0
	var temp := Game.temperature()
	var night := " · Night" if Game.is_night() else ""
	top_label.text = "[b]%s[/b] · %s%s · [url=temp]%s[/url]" % [Game.date_string(), Game.clock_string(), night, Game.temp_text(temp)]
	for k in stock_labels:
		stock_labels[k].text = str(Game.stock.get(k, 0))
	stock_labels["food"].text = str(Game.ready_food())
	stock_labels["raw"].text = str(Game.raw_food())
	stock_labels["food"].tooltip_text = "Ready to eat: %d\nMeals, stew, berries, cabbage, eggs, milk, fruit and ship's stores.\nAll food: %s" % [Game.ready_food(), Game.food_breakdown()]
	stock_labels["raw"].tooltip_text = "Raw food: %d\nMeat, fish, grain, potatoes and beans must be cooked first (fire pit or kitchen).\nPeople only eat it raw when starving, and it can make them sick." % Game.raw_food()
	stock_labels["wood"].tooltip_text = "Logs: for building. Split at a woodshed's chopping block to make firewood."
	stock_labels["tools"].tooltip_text = "Tools: axes, saws, hoes and hammers. Each settler carries a set; it wears out with work. Without tools, work goes about a third slower. The workshop keeps %d spare." % Game.tools_target
	stock_labels["firewood"].tooltip_text = "Firewood: split logs that burn in fires and for cooking. Keeping %d split (Zones tab)." % Game.firewood_target
	_refresh_build()
	if dock_pages["Research"].visible:
		_rebuild_research()
	if ship_button:
		ship_button.visible = world.ship != null and world.ship_wreck == null
	if dock_pages.has("People") and dock_pages["People"].visible:
		_refresh_people()
	var fg := Game.food_goal()
	var wg := Game.firewood_goal()
	var days_left := Game.FIRST_FROST_DAY - Game.day
	goal_label.text = "[b]Before the first frost[/b] (%s)\nStock four months of food and firewood.\n%s Food %d / %d\n%s Firewood %d / %d" % [
		"in %d days" % days_left if days_left > 0 else "it has come",
		_check(Game.stock.food >= fg), Game.stock.food, fg, _check(Game.stock.firewood >= wg), Game.stock.firewood, wg]
	var o: Dictionary = world.objectives
	objectives_label.text = "[color=#5a4630]%s Put up tents\n%s Build a fire pit\n%s Mark trees to chop\n%s Plant and harvest a field\n%s Build a log cabin[/color]" % [
		_check(o.has("tent")), _check(o.has("fire")), _check(o.has("chop")), _check(o.has("harvest")), _check(o.has("cabin"))]
	_update_guide()
	_update_tracker()
	if inspector.visible:
		show_inspector(world.selected)
	if prio_panel.visible:
		_refresh_priorities()


func _guide_done(i: int) -> bool:
	var has := func(k): return world.structures.any(func(s): return s.kind == k)
	match i:
		0: return Game.day > 1 or Game.time_of_day > 9.0
		1: return has.call("tent")
		2: return has.call("fire")
		3: return world.trees.any(func(t): return t.marked)
		4: return world.bushes.any(func(b): return b.marked) or world.hunt_zones.size() > 0
		5: return has.call("field")
		6: return has.call("woodshed")
		7: return has.call("study") and Game.research["current"] != ""
		8: return seen_tabs.has("People")
	return false


func _update_guide() -> void:
	if guide_hidden:
		return
	while guide_step < GUIDE.size() - 1 and _guide_done(guide_step):
		guide_step += 1
	var g: Array = GUIDE[guide_step]
	# the open build or zones panel would cover the buttons, so tuck them away meanwhile
	guide_buttons.visible = not dock_pages.values().any(func(pg): return pg.visible)
	guide_label.text = "[b]Getting started %d/%d: %s[/b]\n[color=#5a4630]%s[/color]" % [guide_step + 1, GUIDE.size(), g[0], g[1]]


func _update_tracker() -> void:
	var cur: String = Game.research["current"]
	if world.has_built("study") == 0 and Game.research["done"].is_empty():
		research_tracker.text = "Research: build a study to begin"
		research_tracker.modulate = Color(1, 1, 1, 0.8)
		return
	if cur == "":
		var any := Game.TECHS.keys().any(func(id): return Game.tech_available(id))
		research_tracker.text = "Research done! Click to choose the next" if any else "Everything researched for now"
		var blink := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0)
		research_tracker.modulate = Color(1, 0.75 + 0.25 * blink, 0.5 + 0.5 * blink) if any else Color.WHITE
		return
	var t: Dictionary = Game.TECHS[cur]
	research_tracker.text = "Researching %s: %d%%" % [t["name"], int(Game.research["progress"].get(cur, 0.0) / t["cost"] * 100)]
	research_tracker.modulate = Color.WHITE


func _check(b: bool) -> String:
	return "[color=#2f6b20]✔[/color]" if b else "☐"


func hover_text(t: String) -> void:
	hover.text = t


func _on_message(text: String, kind: String) -> void:
	var l := Label.new()
	l.text = "%s %s · %s" % ["D%d" % Game.day, Game.clock_string(), text]
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(620, 0)
	var c := Color(1, 0.97, 0.88)
	if kind == "warn":
		c = Color(1, 0.75, 0.55)
	elif kind == "good":
		c = Color(0.8, 1, 0.7)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.04))
	l.add_theme_constant_override("outline_size", 6)
	feed.add_child(l)
	while feed.get_child_count() > 7:
		feed.get_child(0).free()
	var tw := create_tween()
	tw.tween_interval(14.0)
	tw.tween_property(l, "modulate:a", 0.0, 2.0)
	tw.tween_callback(l.queue_free)


func show_inspector(o: Node) -> void:
	if o == null or not is_instance_valid(o):
		inspector.visible = false
		return
	inspector.visible = true
	if o.has_method("mood_reasons"):
		inspector_text.text = _settler_text(o)
	elif o.has_method("describe"):
		var lines: PackedStringArray = o.describe().split("\n", true, 1)
		inspector_text.text = "[font_size=19][b]%s[/b][/font_size]\n%s" % [lines[0], lines[1] if lines.size() > 1 else ""]
	else:
		inspector.visible = false
		return
	_refresh_actions(o)


func _bar(v: float) -> String:
	var n := int(round(clampf(v, 0, 1) * 10))
	var col := "#2f6b20" if v > 0.5 else ("#a06010" if v > 0.25 else "#a02010")
	return "[color=%s]%s[/color][color=#b0a080]%s[/color]" % [col, "■".repeat(n), "■".repeat(10 - n)]


func _settler_text(s: Node) -> String:
	var d: Dictionary = s.data
	var t := "[font_size=19][b]%s[/b][/font_size]\n" % d["name"]
	t += "Trait: %s · [i]%s[/i]\nMain job: %s\n" % [d["trait"], Game.TRAITS[d["trait"]], d.get("job", "") if d.get("job", "") != "" else "auto (best skills)"]
	var lv: Dictionary = d["levels"]
	var sk := []
	for k in Game.SKILLS:
		sk.append(("[b]%s %d[/b]" if lv[k] >= 9 else "%s %d") % [k, lv[k]])
	t += "Skills (1-20): %s\n\n" % ", ".join(sk)
	t += "[b]Now:[/b] %s\n" % s.activity
	if s.injured_hours > 0:
		t += "[color=#a02010]Injured: working slowly for %d more hours[/color]\n" % int(s.injured_hours)
	t += "\nFood   %s\nRest    %s\n" % [_bar(s.food), _bar(s.rest)]
	var w: Dictionary = s.warmth_breakdown()
	var cold: bool = w["temp"] < 6.0
	t += "Warmth %s  [color=%s]%s (feels %s)[/color]\n" % [_bar(clampf((w["temp"] + 5.0) / 25.0, 0, 1)), "#a02010" if cold else "#2f6b20", "Cold" if cold else "Warm enough", Game.temp_text(w["temp"])]
	t += "[color=#6a5640]   why: %s[/color]\n" % ", ".join(w["parts"])
	t += "\n[b]Mood %d[/b]\n" % s.mood()
	for r in s.mood_reasons():
		if r[0] == "Baseline":
			continue
		var c := "#2f6b20" if r[1] > 0 else "#a02010"
		t += "[color=%s]%+d[/color]  %s\n" % [c, r[1], r[0]]
	t += "\n[b]Bed:[/b] %s\n" % (s.bed.label if s.bed else "none, sleeps on the ground by the fire")
	t += "\n[color=#6a5640]F to follow · Right-click a tree, deer, crate, blueprint or the ground to give a direct order (costs mood).[/color]"
	return t


# ------------------------------------------------------------------ priorities grid

func _build_priorities(root: Control) -> void:
	prio_panel = _panel()
	prio_panel.set_anchors_preset(Control.PRESET_CENTER)
	prio_panel.offset_left = -390
	prio_panel.offset_right = 390
	prio_panel.offset_top = -230
	prio_panel.visible = false
	root.add_child(prio_panel)
	var v := VBoxContainer.new()
	prio_panel.add_child(v)
	var t := Label.new()
	t.text = "Work priorities: 1 = do first, 4 = do last, blank = never.  Click a cell to change it. Skilled jobs are in bold."
	t.add_theme_color_override("font_color", INK)
	v.add_child(t)
	prio_grid = GridContainer.new()
	prio_grid.columns = 8
	v.add_child(prio_grid)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(toggle_priorities)
	v.add_child(close)


func toggle_priorities() -> void:
	prio_panel.visible = not prio_panel.visible
	if prio_panel.visible:
		_rebuild_priorities()


func _rebuild_priorities() -> void:
	for c in prio_grid.get_children():
		c.free()
	var head := Label.new()
	head.text = "Settler"
	head.add_theme_color_override("font_color", INK)
	prio_grid.add_child(head)
	for wt in Settler.WORK_TYPES:
		var l := Label.new()
		l.text = wt
		l.custom_minimum_size = Vector2(72, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", INK)
		prio_grid.add_child(l)
	for s in world.settlers:
		var nl := Button.new()
		nl.text = s.data["name"]
		nl.flat = true
		nl.add_theme_color_override("font_color", INK)
		nl.pressed.connect(func(): world.select(s); world.cam.follow = s)
		prio_grid.add_child(nl)
		for wt in Settler.WORK_TYPES:
			var b := Button.new()
			b.custom_minimum_size = Vector2(72, 28)
			b.set_meta("s", s)
			b.set_meta("wt", wt)
			b.pressed.connect(func():
				var p: int = s.priorities[wt]
				s.priorities[wt] = (p + 1) % 5
				_refresh_priorities())
			prio_grid.add_child(b)
	_refresh_priorities()


func _refresh_priorities() -> void:
	for b in prio_grid.get_children():
		if not b.has_meta("wt"):
			continue
		var s = b.get_meta("s")
		var wt: String = b.get_meta("wt")
		var p: int = s.priorities[wt]
		b.text = str(p) if p > 0 else ""
		var skilled: bool = Settler.WORK_SKILL.has(wt) and s.has_skill(Settler.WORK_SKILL[wt])
		b.add_theme_font_size_override("font_size", 18 if skilled else 14)
		b.modulate = Color(1, 0.9, 0.7) if skilled else Color(1, 1, 1)


# ------------------------------------------------------------------ letters, digest, choices

func _build_modal(root: Control) -> void:
	modal = _panel()
	modal.set_anchors_preset(Control.PRESET_CENTER)
	modal.offset_left = -300
	modal.offset_right = 300
	modal.offset_top = -200
	modal.visible = false
	root.add_child(modal)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	modal.add_child(v)
	modal_title = Label.new()
	modal_title.add_theme_font_size_override("font_size", 24)
	modal_title.add_theme_color_override("font_color", INK)
	v.add_child(modal_title)
	modal_text = _rich(true)
	modal_text.custom_minimum_size = Vector2(580, 0)
	v.add_child(modal_text)
	modal_buttons = HBoxContainer.new()
	modal_buttons.add_theme_constant_override("separation", 10)
	v.add_child(modal_buttons)


func show_letter(title: String, text: String) -> void:
	show_choice(title, text, ["Continue"], func(_i): pass)


func show_choice(title: String, text: String, options: Array, cb: Callable) -> void:
	if world.autoplay:
		cb.call(0)
		return
	var was := Game.speed_level
	Game.set_speed(0)
	modal_title.text = title
	modal_text.text = text
	for c in modal_buttons.get_children():
		c.free()
	for i in options.size():
		var b := Button.new()
		b.text = options[i]
		b.custom_minimum_size = Vector2(0, 38)
		b.pressed.connect(func():
			modal.visible = false
			cb.call(i)
			Game.set_speed(maxi(was, 1)))
		modal_buttons.add_child(b)
	modal.visible = true


func _build_digest(root: Control) -> void:
	digest = _panel()
	digest.set_anchors_preset(Control.PRESET_CENTER_TOP)
	digest.offset_left = -330
	digest.offset_right = 330
	digest.offset_top = 70
	digest.visible = false
	root.add_child(digest)
	var v := VBoxContainer.new()
	digest.add_child(v)
	var t := Label.new()
	t.text = "Morning digest"
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", INK)
	v.add_child(t)
	digest_text = _rich(true)
	digest_text.custom_minimum_size = Vector2(640, 0)
	v.add_child(digest_text)
	var b := Button.new()
	b.text = "Got it"
	b.pressed.connect(func(): digest.visible = false)
	v.add_child(b)


func show_digest(head: String, lines: Array) -> void:
	var t := "[b]%s[/b]\n" % head
	for l in lines:
		t += "• %s\n" % l
	digest_text.text = t
	digest.visible = true
	var tw := create_tween()
	tw.tween_interval(25.0)
	tw.tween_callback(func(): digest.visible = false)


func _build_help(root: Control) -> void:
	help = _panel()
	help.set_anchors_preset(Control.PRESET_CENTER)
	help.offset_left = -280
	help.offset_right = 280
	help.offset_top = -200
	root.add_child(help)
	var v := VBoxContainer.new()
	help.add_child(v)
	var r := _rich(true)
	r.custom_minimum_size = Vector2(540, 0)
	r.text = """[font_size=20][b]Landfall[/b][/font_size]
Your settlers have rowed the supplies ashore. Get them through their first nights and ready for winter.

[b]Camera[/b]  WASD or arrows to pan · mouse wheel to zoom · Q and E to rotate a full circle · Page Up/Down or right-drag to tilt and orbit · middle-drag to pan · F follows the selected settler. Buildings between you and what you're looking at turn see-through
[b]Time[/b]  Space pauses · 1 to 4 set the speed
[b]Select[/b]  Left-click a settler or object to see what it is doing and why
[b]Orders[/b]  With a settler selected, right-click a tree, deer, crate, blueprint or the ground. Direct orders cost them a little mood.
[b]Build[/b]  Open Build at the bottom left, pick a building, click to place (Shift for several, R to rotate). Red means it can't go there.
[b]Zones[/b]  Paint areas to chop, harvest berries or replant. Toggle the soil map for farming.
[b]People[/b]  Give each settler a main job. Anyone can do anything; skill (1 to 20) grows with practice.
The ship is yours: break it up for timber from the Build menu if you need wood.

Fog of war: the land beyond what your people have seen is still the navigator's chart. Walk it back by scouting.
Press H to close this."""
	v.add_child(r)
	var b := Button.new()
	b.text = "Start"
	b.pressed.connect(func(): help.visible = false)
	v.add_child(b)
	help.visible = not world.autoplay


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode == KEY_H:
		help.visible = not help.visible


# ------------------------------------------------------------------ bottom dock: Build / Zones / People

func _build_dock(root: Control) -> void:
	var dock := VBoxContainer.new()
	dock.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	dock.offset_left = 10
	dock.offset_bottom = -10
	dock.offset_top = -10
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(dock)
	dock_panel = _panel()
	dock_panel.visible = false
	dock.add_child(dock_panel)
	var pages := VBoxContainer.new()
	dock_panel.add_child(pages)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	dock.add_child(tabs)
	for name in ["Build", "Zones", "People", "Research"]:
		var b := Button.new()
		b.text = name
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(96, 36)
		b.pressed.connect(func(): _open_tab(name))
		tabs.add_child(b)
		dock_tabs[name] = b
		var page := VBoxContainer.new()
		page.visible = false
		page.add_theme_constant_override("separation", 4)
		pages.add_child(page)
		dock_pages[name] = page
	var hb := Button.new()
	hb.text = "Help (H)"
	hb.custom_minimum_size = Vector2(80, 36)
	hb.pressed.connect(func(): help.visible = not help.visible)
	tabs.add_child(hb)

	# Build
	var bp: VBoxContainer = dock_pages["Build"]
	bp.add_child(_heading("Buildings (click, then place; Shift places several; R rotates)"))
	var cat_row := HBoxContainer.new()
	bp.add_child(cat_row)
	var cats := {
		"Food": [["field", "Field"], ["berryfield", "Berry field"], ["orchard", "Orchard"], ["fire", "Fire pit"],
			["kitchen", "Kitchen"], ["rack", "Drying rack"], ["dock", "Fishing dock"], ["snares", "Snare line"],
			["coop", "Chicken coop"], ["goatpen", "Goat pen"]],
		"Housing": [["tent", "Tent"], ["cabin", "Log cabin"]],
		"Industry": [["woodshed", "Woodshed"], ["workshop", "Workshop"], ["study", "Study"], ["forester", "Forester's lodge"]],
		"Community": [["hall", "Mess hall"], ["church", "Church"], ["cemetery", "Cemetery"]],
		"Infrastructure": [["well", "Well"], ["warehouse", "Warehouse"], ["post", "Trading post"]],
	}
	var grids := {}
	var cat_buttons := {}
	for cat in cats:
		var cb := Button.new()
		cb.text = cat
		cb.toggle_mode = true
		cat_row.add_child(cb)
		cat_buttons[cat] = cb
		var g := GridContainer.new()
		g.columns = 2
		g.visible = cat == "Food"
		bp.add_child(g)
		grids[cat] = g
	for cat in cats:
		cat_buttons[cat].button_pressed = cat == "Food"
		cat_buttons[cat].pressed.connect(func():
			for c2 in cats:
				grids[c2].visible = c2 == cat
				cat_buttons[c2].set_pressed_no_signal(c2 == cat))
	var items := []
	for cat in cats:
		for it in cats[cat]:
			items.append(it + [cat])
	for it in items:
		var grid: GridContainer = grids[it[2]]
		var key: String = it[0]
		var c: Dictionary = world.COSTS[key]
		var b := Button.new()
		b.icon = Icons.get_icon(key, 48)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 30)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s   %s" % [it[1], ("%d wood · %sh" % [c["wood"], str(c["hours"]).trim_suffix(".0")]) if c["wood"] > 0 else ("%sh" % str(c["hours"]).trim_suffix(".0"))]
		b.custom_minimum_size = Vector2(240, 40)
		b.pressed.connect(func(): _on_build(key))
		grid.add_child(b)
		tool_buttons[key] = b
		build_items.append([key, it[1]])
	# crop choice for fields
	crop_row = HBoxContainer.new()
	crop_row.visible = false
	bp.add_child(crop_row)
	var cl := Label.new()
	cl.text = "Crop:"
	cl.add_theme_color_override("font_color", INK)
	crop_row.add_child(cl)
	for c in Game.CROPS:
		var cb := Button.new()
		cb.text = Game.CROPS[c]["name"]
		cb.icon = Icons.get_icon(c, 32)
		cb.add_theme_constant_override("icon_max_width", 22)
		cb.toggle_mode = true
		cb.pressed.connect(func(): _pick_crop(c))
		crop_row.add_child(cb)
		crop_buttons[c] = cb
	var fh := Label.new()
	fh.text = "Fields: press and drag on the map to make a field any size (4 to 24 m a side)."
	fh.add_theme_color_override("font_color", INK.lightened(0.25))
	fh.autowrap_mode = TextServer.AUTOWRAP_WORD
	fh.custom_minimum_size = Vector2(480, 0)
	bp.add_child(fh)
	var up := Label.new()
	up.text = "Upgrades: click a tent or cabin and use the button in its panel."
	up.add_theme_color_override("font_color", INK.lightened(0.25))
	bp.add_child(up)
	ship_button = Button.new()
	ship_button.text = "Break up the ship for timber (about 45 logs)"
	ship_button.icon = Icons.get_icon("wood", 32)
	ship_button.add_theme_constant_override("icon_max_width", 22)
	ship_button.pressed.connect(func(): world.break_up_ship())
	bp.add_child(ship_button)

	# Zones
	var zp: VBoxContainer = dock_pages["Zones"]
	zp.add_child(_heading("Paint zones (drag on the map; right-click to stop)"))
	var zg := GridContainer.new()
	zg.columns = 2
	zp.add_child(zg)
	for z in [["chop", "Chop trees", "axe"], ["harvest", "Pick berries", "berries"], ["hunt", "Hunting ground", "hunt"], ["replant", "Replant trees", "soil"], ["unchop", "Unmark trees", "axe"], ["clear", "Clear marks", ""]]:
		var key: String = z[0]
		var b := Button.new()
		b.text = z[1]
		if z[2] != "":
			b.icon = Icons.get_icon(z[2], 32)
			b.add_theme_constant_override("icon_max_width", 22)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(200, 34)
		b.pressed.connect(func(): world.set_tool(key))
		zg.add_child(b)
	var fw := HBoxContainer.new()
	zp.add_child(fw)
	var fwl := Label.new()
	fwl.text = "Keep this much firewood split:"
	fwl.add_theme_color_override("font_color", INK)
	fw.add_child(fwl)
	var fws := SpinBox.new()
	fws.min_value = 0
	fws.max_value = 300
	fws.step = 10
	fws.value = Game.firewood_target
	fws.value_changed.connect(func(v): Game.firewood_target = int(v))
	fw.add_child(fws)
	var hl := HBoxContainer.new()
	zp.add_child(hl)
	var hll := Label.new()
	hll.text = "Stop hunting a herd when this few are left:"
	hll.add_theme_color_override("font_color", INK)
	hl.add_child(hll)
	var hls := SpinBox.new()
	hls.min_value = 0
	hls.max_value = 12
	hls.value = Game.hunt_limit
	hls.value_changed.connect(func(v): Game.hunt_limit = int(v))
	hl.add_child(hls)
	var fl := HBoxContainer.new()
	zp.add_child(fl)
	var fll := Label.new()
	fll.text = "Fish and forage the woods until food reaches:"
	fll.add_theme_color_override("font_color", INK)
	fl.add_child(fll)
	var fls := SpinBox.new()
	fls.min_value = 0
	fls.max_value = 600
	fls.step = 10
	fls.value = Game.fish_until
	fls.value_changed.connect(func(v): Game.fish_until = int(v))
	fl.add_child(fls)
	var rl := HBoxContainer.new()
	zp.add_child(rl)
	var rll := Label.new()
	rll.text = "Replant and forester plant:"
	rll.add_theme_color_override("font_color", INK)
	rl.add_child(rll)
	var ro := OptionButton.new()
	for sp in ["Mixed (pine and oak)", "Pine", "Oak", "Birch (needs Forestry)"]:
		ro.add_item(sp)
	ro.item_selected.connect(func(i):
		var spc: String = ["", "pine", "oak", "birch"][i]
		if spc == "birch" and not Game.tech_done("forestry"):
			Game.post("Birch needs the Forestry research first.", "warn")
			ro.select(0)
			spc = ""
		world.replant_species = spc)
	rl.add_child(ro)
	soil_button = Button.new()
	soil_button.text = "Show soil fertility"
	soil_button.toggle_mode = true
	soil_button.icon = Icons.get_icon("soil", 32)
	soil_button.add_theme_constant_override("icon_max_width", 22)
	soil_button.toggled.connect(func(on): world.toggle_soil(on))
	zp.add_child(soil_button)
	var legend := _rich(true)
	legend.custom_minimum_size = Vector2(300, 0)
	var parts := []
	for b in Terrain.FERT_BANDS:
		parts.append("[color=#%s]■[/color] %s" % [b[1].to_html(false), b[2]])
	legend.text = "  ".join(parts) + "\nRich bottom land by the stream floods in spring and can get blight. Hilltops, slopes, sand and dry ground are thin. A well waters the ground around it."
	zp.add_child(legend)

	# People
	var pp: VBoxContainer = dock_pages["People"]
	pp.add_child(_heading("Main jobs: a settler does their main job first and anything else when it's done"))
	people_box = VBoxContainer.new()
	pp.add_child(people_box)
	var pb := Button.new()
	pb.text = "Fine-tune priorities (P)"
	pb.pressed.connect(toggle_priorities)
	pp.add_child(pb)

	# Research
	var rp: VBoxContainer = dock_pages["Research"]
	rp.add_child(_heading("Research: settlers work on it at a study. Click a tech to research it next."))
	research_box = VBoxContainer.new()
	rp.add_child(research_box)


func _on_build(key: String) -> void:
	if not world.unlocked(key):
		Game.post("%s: %s." % [key.capitalize(), world.needs_text(key)], "warn")
		return
	world.set_tool(key)
	crop_row.visible = key == "field"
	_pick_crop(world.field_crop)


func _pick_crop(c: String) -> void:
	if not Game.tech_done(Game.CROPS[c]["tech"]):
		Game.post("%s: needs research: %s." % [Game.CROPS[c]["name"], Game.TECHS[Game.CROPS[c]["tech"]]["name"]], "warn")
		c = world.field_crop
	world.field_crop = c
	for k in crop_buttons:
		crop_buttons[k].set_pressed_no_signal(k == c)


func _refresh_build() -> void:
	for it in build_items:
		var key: String = it[0]
		var b: Button = tool_buttons[key]
		var ok: bool = world.unlocked(key)
		b.modulate = Color(1, 1, 1, 1) if ok else Color(1, 1, 1, 0.45)
		b.tooltip_text = "%s\nCost: %s%s" % [E.StructureObj.PURPOSE.get(key, ""), world.cost_text(key), "" if ok else "\n" + world.needs_text(key)]
	for c in crop_buttons:
		var ok := Game.tech_done(Game.CROPS[c]["tech"])
		crop_buttons[c].modulate = Color(1, 1, 1, 1) if ok else Color(1, 1, 1, 0.45)
		crop_buttons[c].tooltip_text = "%s\n%d days to ripen%s" % [Game.CROPS[c]["note"], int(Game.CROPS[c]["days"]), "" if ok else "\nNeeds research: %s" % Game.TECHS[Game.CROPS[c]["tech"]]["name"]]
	if crop_row.visible and world.tool != "field":
		crop_row.visible = false


func _rebuild_research() -> void:
	var key := "%s|%s|%d" % [Game.research["current"], ",".join(Game.research["done"]), int(Game.research["progress"].get(Game.research["current"], 0.0) * 4)]
	if key == research_key:
		return
	research_key = key
	for c in research_box.get_children():
		c.free()
	if world.has_built("study") == 0:
		var w := _rich(true)
		w.custom_minimum_size = Vector2(520, 0)
		w.text = "[color=#8a3020]Build a study first.[/color] Anyone with Research in their priorities works there when they're free."
		research_box.add_child(w)
	for tier in [1, 2, 3]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var tl := Label.new()
		tl.text = "Tier %d" % tier
		tl.custom_minimum_size = Vector2(50, 0)
		tl.add_theme_color_override("font_color", INK)
		row.add_child(tl)
		var flow := HFlowContainer.new()
		flow.custom_minimum_size = Vector2(560, 0)
		row.add_child(flow)
		var any := false
		for id in Game.TECHS:
			var t: Dictionary = Game.TECHS[id]
			if t["tier"] != tier:
				continue
			any = true
			var b := Button.new()
			b.icon = Icons.get_icon("research", 32)
			b.add_theme_constant_override("icon_max_width", 20)
			b.custom_minimum_size = Vector2(180, 36)
			var state := ""
			if Game.tech_done(id):
				state = "done"
				b.text = "✔ " + t["name"]
				b.modulate = Color(0.75, 1.0, 0.7)
			elif t.get("later", false):
				state = "later"
				b.text = t["name"]
				b.modulate = Color(1, 1, 1, 0.4)
			elif not Game.tech_available(id):
				state = "locked"
				b.text = t["name"]
				b.modulate = Color(1, 1, 1, 0.55)
			else:
				var pct := int(Game.research["progress"].get(id, 0.0) / t["cost"] * 100)
				b.text = "%s  %d%%" % [t["name"], pct]
				if Game.research["current"] == id:
					b.text = "▶ " + b.text
					b.modulate = Color(1.0, 0.92, 0.6)
			var needs := []
			for n in t["needs"]:
				needs.append(Game.TECHS[n]["name"])
			b.tooltip_text = "%s\nUnlocks: %s%s%s" % [t["name"], t["unlocks"],
				"\nResearch time: %d hours at the bench" % int(t["cost"]) if not t.get("later", false) else "\nComes in a later version",
				"\nNeeds: %s" % ", ".join(needs) if needs.size() > 0 else ""]
			b.disabled = state != ""
			b.pressed.connect(func(): Game.research["current"] = id; research_key = ""; _rebuild_research())
			flow.add_child(b)
		if any:
			research_box.add_child(row)


func _refresh_actions(o: Node) -> void:
	var acts: Array = world.actions_for(o)
	var key := str(o.get_instance_id()) + "|"
	for a in acts:
		key += "%s%s;" % [a[0], a[2]]
	if key == actions_key:
		return
	actions_key = key
	for c in inspector_actions.get_children():
		c.free()
	for a in acts:
		var b := Button.new()
		b.text = a[0]
		b.disabled = not a[2]
		b.tooltip_text = a[3]
		var cb: Callable = a[1]
		b.pressed.connect(func(): cb.call(); actions_key = "")
		inspector_actions.add_child(b)
		if a[0].begins_with("Upgrade") and not a[2]:
			var why := Label.new()
			why.text = a[3]
			why.add_theme_color_override("font_color", Color(0.55, 0.2, 0.1))
			inspector_actions.add_child(why)


func _heading(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", INK)
	return l


func _open_tab(name: String) -> void:
	seen_tabs[name] = true
	var was: bool = dock_pages[name].visible
	for k in dock_pages:
		dock_pages[k].visible = false
		dock_tabs[k].set_pressed_no_signal(false)
	if not was:
		dock_pages[name].visible = true
		dock_tabs[name].set_pressed_no_signal(true)
		if name == "People":
			_rebuild_people()
		if name == "Research":
			research_key = ""
			_rebuild_research()
	dock_panel.visible = not was


func _rebuild_people() -> void:
	for c in people_box.get_children():
		c.free()
	var jobs := ["Auto (best skills)"] + Settler.JOBS.keys()
	for s in world.settlers:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		people_box.add_child(row)
		var nb := Button.new()
		nb.flat = true
		nb.custom_minimum_size = Vector2(170, 0)
		nb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		nb.text = s.data["name"]
		nb.add_theme_color_override("font_color", INK)
		nb.pressed.connect(func(): world.select(s); world.cam.follow = s)
		row.add_child(nb)
		var ob := OptionButton.new()
		for j in jobs:
			ob.add_item(j)
		var cur: String = s.data.get("job", "")
		ob.select(0 if cur == "" else jobs.find(cur))
		ob.custom_minimum_size = Vector2(160, 0)
		ob.item_selected.connect(func(i):
			s.set_main_job("" if i == 0 else jobs[i])
			s.cancel_task())
		row.add_child(ob)
		var info := Label.new()
		info.add_theme_color_override("font_color", INK)
		info.set_meta("s", s)
		row.add_child(info)
	_refresh_people()


func _refresh_people() -> void:
	for row in people_box.get_children():
		var info: Label = row.get_child(2)
		var s = info.get_meta("s")
		var lv: Dictionary = s.data["levels"]
		var best := Game.SKILLS.duplicate()
		best.sort_custom(func(a, b): return lv[a] > lv[b])
		info.text = "mood %d · %s %d, %s %d" % [s.mood(), best[0], lv[best[0]], best[1], lv[best[1]]]
