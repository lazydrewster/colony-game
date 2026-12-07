extends Node
## Global game state: seed, chosen landing site, roster, clock, stockpile and log.

signal day_started(day: int)
signal hour_changed(hour: int)
signal speed_changed(level: int)
signal message(text: String, kind: String)

const DAY_SECONDS := 360.0          # real seconds per in-game day at 1x speed (a year is about 2 hours)
const DAYS_PER_SEASON := 5
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const SPEEDS := [0.0, 1.0, 2.0, 3.0, 4.0]  # index 0 is paused
const FIRST_FROST_DAY := 14
const START_HOUR := 7.0

const SKILLS := ["Woodcutting", "Building", "Farming", "Hunting", "Foraging", "Cooking", "Research", "Scouting"]
const TRAITS := {
	"Hardy": "Shrugs off the cold.",
	"Quick": "Walks faster than most.",
	"Strong back": "Carries twice as much.",
	"Big eater": "Gets hungry sooner.",
	"Light sleeper": "Sleeps badly away from others.",
	"Cheerful": "Mood is a little higher.",
	"Gloomy": "Mood is a little lower.",
	"Night owl": "Goes to bed late, rises late.",
}
const GIVEN_F := ["Ada", "Elin", "Wren", "Mara", "Sefa", "Ilse", "Nell", "Tilde", "Petra", "Maud",
	"Brin", "Isolde", "Rosalind", "Hedda", "Lina"]
const GIVEN_M := ["Tomas", "Bram", "Hollis", "Jory", "Odo", "Corin", "Ansel", "Rook", "Lev", "Edric",
	"Garret", "Fen", "Silas", "Oren", "Caspar"]
const SUR_A := ["Ash", "Thorn", "Mill", "Fen", "Hart", "Brook", "Wex", "Cold", "Marl", "Rye", "Stone", "Haw"]
const SUR_B := ["ford", "well", "wick", "by", "ley", "more", "ton", "hurst", "dale", "croft", "low", "mere"]

const ARCHETYPES := {
	"flats": {"title": ["Rivermouth Flats", "Delta Reach", "Reedmouth"], "terrain": "Flat, wide river delta",
		"climate": "Mild", "twist": "Best farmland; spring floods", "note": "good soil, floods?",
		"hills": 0.25, "trees": 0.45, "temp": 0.0, "stream_dist": 0.25, "fertile": 1.4},
	"hills": {"title": ["Pine Hills", "Timber Rise", "Ridgewood"], "terrain": "Rolling hills, thick forest",
		"climate": "Mild", "twist": "Rich timber and stone; slow hauling uphill", "note": "trees! steep though",
		"hills": 1.6, "trees": 1.0, "temp": -1.0, "stream_dist": 0.35, "fertile": 0.9},
	"inlet": {"title": ["Cold Inlet", "Grey Sound", "Sealrock Fjord"], "terrain": "Rocky fjord",
		"climate": "Cold, long winters", "twist": "Rich game and furs; short growing season", "note": "cold. many deer",
		"hills": 1.2, "trees": 0.6, "temp": -5.0, "stream_dist": 0.3, "fertile": 0.7},
	"bay": {"title": ["Warm Bay", "Sunward Cove", "Marsh Haven"], "terrain": "Sandy bay, marsh behind",
		"climate": "Warm, wet", "twist": "Long growing season; storms and fever", "note": "warm. marshy",
		"hills": 0.4, "trees": 0.55, "temp": 4.0, "stream_dist": 0.3, "fertile": 1.2},
	"cliff": {"title": ["Cliff Meadow", "Gull Headland", "Windy Point"], "terrain": "High headland, open grass",
		"climate": "Windy, dry", "twist": "Open grazing; thin dry soil; fresh water a long walk", "note": "fine view. water far",
		"hills": 0.8, "trees": 0.3, "temp": -2.0, "stream_dist": 0.6, "fertile": 0.8},
}

var world_seed: int = 0
var sites: Array = []              # generated landing sites
var site: Dictionary = {}          # chosen site
var roster: Array = []             # 10 candidates on the ship's roll
var chosen: Array = []             # settlers in the colony (5 at landfall, more arrive later)
const START_CREW := 5

var time_of_day := START_HOUR      # hours 0..24
var day := 1
var speed_level := 1
var prev_speed_level := 1
var game_over := false

var stock := {"food": 0, "wood": 0, "firewood": 0, "furs": 0, "tools": 0}
var tools_target := 3             # spare tools the workshop keeps ready
var log_lines: Array = []
var stats := {}                  # totals by source, for tuning
var food_kinds := {}
var firewood_target := 60        # keep this much firewood split
var fish_until := 120            # fishers and woodland foragers stop when the store holds this much food
var hunt_limit := 3              # stop hunting when no more than this many deer remain nearby

# ---------------------------------------------------------------- crops and research

const CROPS := {
	"wheat": {"name": "Wheat", "days": 8.0, "yield": 1.0, "soil": 1.0, "tech": "",
		"note": "Steady yield; does best on good soil. Keeps well."},
	"potatoes": {"name": "Potatoes", "days": 7.0, "yield": 1.25, "soil": 0.4, "tech": "",
		"note": "Big yield and forgiving of poor soil, but a hard frost kills them in the ground."},
	"beans": {"name": "Beans", "days": 6.0, "yield": 0.8, "soil": 0.7, "tech": "garden",
		"note": "Smaller yield, but they feed the soil: the field grows better next time."},
	"cabbage": {"name": "Cabbage", "days": 5.0, "yield": 0.75, "soil": 1.2, "tech": "garden",
		"note": "Quickest to ripen. Hungry for rich soil."},
}

const TECHS := {
	"storehouse": {"name": "Storehouses", "cost": 20.0, "needs": [], "tier": 1,
		"unlocks": "Warehouse: keeps food safe from spoilage and damp."},
	"fishing": {"name": "Fishing", "cost": 16.0, "needs": [], "tier": 1,
		"unlocks": "Fishing dock: steady food from the sea."},
	"drying": {"name": "Drying and smoking", "cost": 16.0, "needs": [], "tier": 1,
		"unlocks": "Drying rack: each deer gives 2 more food."},
	"garden": {"name": "Kitchen gardens", "cost": 20.0, "needs": [], "tier": 1,
		"unlocks": "Beans and cabbage for fields."},
	"axes": {"name": "Sharpened axes", "cost": 18.0, "needs": [], "tier": 1,
		"unlocks": "Felling and splitting go 25% faster."},
	"hearth": {"name": "Hearth cooking", "cost": 16.0, "needs": [], "tier": 1,
		"unlocks": "Each pot cooked at the fire makes 2 more meals."},
	"trade": {"name": "Company trade", "cost": 20.0, "needs": [], "tier": 1,
		"unlocks": "Trading post: trade with the Company ship when she calls."},
	"commons": {"name": "Common hall", "cost": 30.0, "needs": ["hearth"], "tier": 2,
		"unlocks": "Mess hall: eat together for a bigger mood lift."},
	"faith": {"name": "Parish", "cost": 28.0, "needs": [], "tier": 2,
		"unlocks": "Church and cemetery: a weekly service, and a proper place to mourn."},
	"timber": {"name": "Timber framing", "cost": 36.0, "needs": ["storehouse"], "tier": 2,
		"unlocks": "Upgrade log cabins to timber houses: sleeps 6, warmest."},
	"trapping": {"name": "Trapping", "cost": 14.0, "needs": [], "tier": 1,
		"unlocks": "Snare line: catches rabbits in the woods while nobody watches."},
	"woodlore": {"name": "Woodland lore", "cost": 16.0, "needs": [], "tier": 1,
		"unlocks": "Foragers gather mushrooms, nuts and herbs in the forest (spring to autumn)."},
	"husbandry": {"name": "Animal husbandry", "cost": 30.0, "needs": ["storehouse"], "tier": 2,
		"unlocks": "Chicken coop (eggs) and goat pen (milk). Animals need feeding over winter."},
	"berries": {"name": "Berry growing", "cost": 22.0, "needs": ["garden"], "tier": 2,
		"unlocks": "Berry fields: planted bushes that fruit every summer."},
	"forestry": {"name": "Forestry", "cost": 22.0, "needs": ["axes"], "tier": 2,
		"unlocks": "Forester's lodge: plants and tends trees. Birch grows fast; oak gives the most wood."},
	"kitchen": {"name": "Kitchens", "cost": 30.0, "needs": ["hearth"], "tier": 2,
		"unlocks": "Kitchen: cooks twice as fast as the fire pit and makes stew that goes further."},
	"orchards": {"name": "Orchards", "cost": 40.0, "needs": ["berries"], "tier": 3,
		"unlocks": "Orchards of apple and plum: slow to start, then fruit every autumn."},
	"mill": {"name": "Milling", "cost": 0.0, "needs": ["garden", "timber"], "tier": 2, "later": true,
		"unlocks": "Watermill: grain into flour, bread and pies."},
	"smithing": {"name": "Smithing", "cost": 0.0, "needs": ["axes"], "tier": 2, "later": true,
		"unlocks": "Smithy: tools, nails, and iron fittings."},
	"carts": {"name": "Carts", "cost": 0.0, "needs": ["timber"], "tier": 3, "later": true,
		"unlocks": "Handcarts and ox carts: haul far more at once."},
}

var research := {"done": [], "current": "", "progress": {}}
const RESEARCH_RATE := 0.5   # research takes twice as long as the listed hours of study


func tech_done(id: String) -> bool:
	return id == "" or id in research["done"]


func tech_available(id: String) -> bool:
	var t: Dictionary = TECHS[id]
	if t.get("later", false) or tech_done(id):
		return false
	for n in t["needs"]:
		if not tech_done(n):
			return false
	return true


func add_research(hours: float) -> void:
	var cur: String = research["current"]
	if cur == "" or not tech_available(cur):
		return
	research["progress"][cur] = research["progress"].get(cur, 0.0) + hours * RESEARCH_RATE
	if research["progress"][cur] >= TECHS[cur]["cost"]:
		research["done"].append(cur)
		research["current"] = ""
		post("Research finished: %s. %s Choose what to study next." % [TECHS[cur]["name"], TECHS[cur]["unlocks"]], "good")


func add_food(kind: String, n: int) -> void:
	stock.food += n
	food_kinds[kind] = food_kinds.get(kind, 0) + n


const READY_KINDS := ["meals", "stew", "berries", "cabbage", "stores", "eggs", "milk", "fruit", "forage"]


func is_ready_kind(k: String) -> bool:
	## Ready food can be eaten as it is; everything else (meat, fish, grain, potatoes, beans) needs cooking.
	return k in READY_KINDS


func ready_food() -> int:
	var n := 0
	for k in food_kinds:
		if is_ready_kind(k):
			n += food_kinds[k]
	return n


func take_kind_from(n: int, ready: bool) -> String:
	## Take n food of the ready (or raw) group, the best or most plentiful first. Returns the first kind taken.
	var took := ""
	while n > 0:
		var k := ""
		if ready:
			for pref in ["stew", "meals"]:
				if food_kinds.get(pref, 0) > 0:
					k = pref
					break
		if k == "":
			var most := 0
			for kk in food_kinds:
				if is_ready_kind(kk) == ready and food_kinds[kk] > most:
					most = food_kinds[kk]
					k = kk
		if k == "":
			break
		var m: int = mini(n, food_kinds[k])
		food_kinds[k] -= m
		stock.food -= m
		n -= m
		if took == "":
			took = k
	return took


func take_food(n: int, prefer: String = "meals") -> String:
	## Take n food from store; meals first when there are any, else the most plentiful kind.
	## Returns the kind taken from (for thoughts).
	n = mini(n, stock.food)
	var took := ""
	while n > 0:
		var k := prefer if food_kinds.get(prefer, 0) > 0 else ""
		if k == "":
			var most := 0
			for kk in food_kinds:
				if food_kinds[kk] > most and kk != "meals":
					most = food_kinds[kk]
					k = kk
			if k == "" and food_kinds.get("meals", 0) > 0:
				k = "meals"
		if k == "":
			stock.food -= n
			break
		var m: int = mini(n, food_kinds[k])
		food_kinds[k] -= m
		stock.food -= m
		n -= m
		if took == "":
			took = k
	return took


func raw_food() -> int:
	return stock.food - ready_food()


const FOOD_NAMES := {"stores": "ship's stores", "berries": "berries", "meat": "meat", "wheat": "wheat",
	"potatoes": "potatoes", "beans": "beans", "cabbage": "cabbage", "meals": "cooked meals", "fish": "fish",
	"stew": "kitchen stew", "eggs": "eggs", "milk": "goat's milk", "fruit": "fruit", "forage": "mushrooms and nuts", "rabbit": "rabbit"}


var use_fahrenheit := false


func temp_text(c: float) -> String:
	return "%d°F" % roundi(c * 9.0 / 5.0 + 32.0) if use_fahrenheit else "%d°C" % roundi(c)


func food_breakdown() -> String:
	var parts := []
	for k in food_kinds:
		if food_kinds[k] > 0:
			parts.append("%s %d" % [FOOD_NAMES.get(k, k), food_kinds[k]])
	return ", ".join(parts) if parts.size() > 0 else "none"
var night_report: Array = []       # filled overnight, shown in morning digest

var rng := RandomNumberGenerator.new()


func new_world(seed_value: int = -1) -> void:
	if seed_value < 0:
		seed_value = randi() % 1000000
	world_seed = seed_value
	rng.seed = seed_value
	_generate_sites()
	_generate_roster()
	time_of_day = START_HOUR
	day = 1
	speed_level = 1
	game_over = false
	stock = {"food": 0, "wood": 0, "firewood": 0, "furs": 0, "tools": 2}
	food_kinds = {}
	research = {"done": [], "current": "storehouse", "progress": {}}
	log_lines.clear()
	stats.clear()
	night_report.clear()


func _generate_sites() -> void:
	sites.clear()
	var kinds := ARCHETYPES.keys()
	# shuffle archetype order along the coast with our rng
	for i in range(kinds.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = t
	for i in kinds.size():
		var a: Dictionary = ARCHETYPES[kinds[i]]
		var titles: Array = a["title"]
		sites.append({
			"kind": kinds[i],
			"name": titles[rng.randi_range(0, titles.size() - 1)],
			"seed": rng.randi(),
			"index": i,
		}.merged(a))


func _generate_roster() -> void:
	roster.clear()
	var used := {}
	var skill_cycle := SKILLS.duplicate()
	for i in 10:
		var female := rng.randf() < 0.45
		var names: Array = GIVEN_F if female else GIVEN_M
		var given: String = names[rng.randi_range(0, names.size() - 1)]
		while used.has(given):
			given = names[rng.randi_range(0, names.size() - 1)]
		used[given] = true
		var sur: String = SUR_A[rng.randi_range(0, SUR_A.size() - 1)] + SUR_B[rng.randi_range(0, SUR_B.size() - 1)]
		# guarantee every skill appears at least twice in the roster
		var s1: String = skill_cycle[i % skill_cycle.size()]
		var s2: String = SKILLS[rng.randi_range(0, SKILLS.size() - 1)]
		while s2 == s1:
			s2 = SKILLS[rng.randi_range(0, SKILLS.size() - 1)]
		var traits := TRAITS.keys()
		# everyone can do everything: mostly balanced 3-7, with two stronger areas 10-14 and 7-11
		var levels := {}
		for sk in SKILLS:
			levels[sk] = rng.randi_range(3, 7)
		levels[s1] = rng.randi_range(10, 14)
		levels[s2] = rng.randi_range(7, 11)
		roster.append({
			"name": "%s %s" % [given, sur],
			"skills": [s1, s2],
			"levels": levels,
			"xp": {},
			"trait": traits[rng.randi_range(0, traits.size() - 1)],
			"skin": Color.from_hsv(rng.randf_range(0.04, 0.09), rng.randf_range(0.25, 0.6), rng.randf_range(0.35, 0.95)),
			"hair": Color.from_hsv(rng.randf_range(0.02, 0.12), rng.randf_range(0.2, 0.8), rng.randf_range(0.1, 0.8)),
			"height": rng.randf_range(0.92, 1.08) * (0.95 if female else 1.0),
			"female": female,
		})


func auto_crew(n: int = START_CREW) -> Array:
	## A balanced crew: cover the most needed skills first, taking the best at each.
	var order := ["Building", "Farming", "Woodcutting", "Hunting", "Cooking", "Foraging", "Research", "Scouting"]
	var picked: Array = []
	for sk in order:
		if picked.size() >= n:
			break
		var covered := false
		for i in picked:
			if sk in roster[i]["skills"]:
				covered = true
		if covered:
			continue
		var best := -1
		for i in roster.size():
			if i in picked:
				continue
			if best < 0 or int(roster[i]["levels"][sk]) > int(roster[best]["levels"][sk]):
				best = i
		if best >= 0:
			picked.append(best)
	var j := 0
	while picked.size() < n and j < roster.size():
		if not j in picked:
			picked.append(j)
		j += 1
	picked.sort()
	return picked


static func skill_word(level: int) -> String:
	if level >= 17:
		return "master"
	if level >= 13:
		return "expert"
	if level >= 9:
		return "skilled"
	if level >= 5:
		return "fair"
	return "novice"


func season_index() -> int:
	return int((day - 1) / DAYS_PER_SEASON) % 4


func season_name() -> String:
	return SEASONS[season_index()]


func day_of_season() -> int:
	return (day - 1) % DAYS_PER_SEASON + 1


func is_night() -> bool:
	return time_of_day < 6.0 or time_of_day >= 20.0


func daylight() -> float:
	# 0 at night, 1 at midday, smooth dawn and dusk
	var t := time_of_day
	if t < 5.0 or t > 21.0:
		return 0.0
	if t < 7.0:
		return (t - 5.0) / 2.0
	if t > 19.0:
		return (21.0 - t) / 2.0
	return 1.0


func temperature() -> float:
	var season_base: float = [11.0, 19.0, 8.0, -4.0][season_index()]
	# slide toward the next season within a season
	var next_base: float = [19.0, 8.0, -4.0, 11.0][season_index()]
	var f := float(day_of_season() - 1) / DAYS_PER_SEASON
	var base := lerpf(season_base, next_base, f * 0.6)
	var site_off: float = site.get("temp", 0.0)
	var daily := -cos((time_of_day - 3.0) / 24.0 * TAU) * 6.0
	return base + site_off + daily


func clock_string() -> String:
	var h := int(time_of_day)
	var m := int((time_of_day - h) * 60.0)
	return "%02d:%02d" % [h, m]


func date_string() -> String:
	return "%s, day %d (day %d of the year)" % [season_name(), day_of_season(), day]


func advance(real_delta: float) -> float:
	## Advance the clock; returns game-hours elapsed this frame.
	if game_over:
		return 0.0
	var scale: float = SPEEDS[speed_level]
	var hours := real_delta * scale * 24.0 / DAY_SECONDS
	var old_hour := int(time_of_day)
	time_of_day += hours
	if time_of_day >= 24.0:
		time_of_day -= 24.0
		day += 1
		day_started.emit(day)
	if int(time_of_day) != old_hour:
		hour_changed.emit(int(time_of_day))
	return hours


func set_speed(level: int) -> void:
	level = clampi(level, 0, SPEEDS.size() - 1)
	if level != 0:
		prev_speed_level = level
	speed_level = level
	speed_changed.emit(level)


func toggle_pause() -> void:
	if speed_level == 0:
		set_speed(prev_speed_level)
	else:
		set_speed(0)


func post(text: String, kind: String = "info") -> void:
	log_lines.append("[%s %s] %s" % ["D%d" % day, clock_string(), text])
	message.emit(text, kind)


func food_goal() -> int:
	# four months of food for the colony; a month is 1/12 of a 20-day year, about 1.25 food per person per day
	return int(ceil(chosen.size() * 4.0 * 20.0 / 12.0 * 1.25))


func firewood_goal() -> int:
	return 40
