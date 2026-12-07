# Colony Sim: first playable prototype

A god's-eye-view frontier colony sim, built in **Godot 4.7** (GDScript). This prototype covers the
design doc's "first 30 minutes": choose a landing site, get eight settlers through their first
nights, and prepare for the first winter. All art is placeholder (primitive shapes with toon shading).

## How to play

- **Windows build:** run `ColonySim.exe` (no install needed).
- **From source:** install [Godot 4.7](https://godotengine.org/download), open `project.godot`, press F5.

### The loop

1. **The chart.** Hover the five circled landing sites to read the navigator's notes (terrain,
   climate, twist), click one, then pick 8 of 14 settlers (or "Pick a balanced crew for me").
2. **Landfall.** Crates of rations sit on the beach. Settlers haul them by hand to the stockpile.
3. **Make camp.** Place tents and a fire pit from the left panel. Mark trees to chop.
4. **First night.** At dusk settlers eat, feed the fire and go to bed. Anyone sleeping far from a
   fire, or without a tent, gets cold. Click them to see the cause chain. Each morning brings a digest.
5. **First work.** Woodcutters fell marked trees; logs are hauled one at a time; firewood is split at
   the stockpile. Hunters track deer, foragers pick berries, the farmer sows a field (only settlers
   with Farming can). Builders carry wood to the cabin blueprint and put it up.
6. **Friction.** The first cabin causes a quarrel over who gets it. Let them sort it out, or step in.
7. **The ship is yours.** Keep it at anchor or break it up for about 45 logs. On day 3 a letter
   from the homeland says the Company's ship calls in autumn. Lay in four months of food and
   firewood before the first frost (day 14). A storm or an injury adds a scare. On day 14 you get a verdict.

### Round 2 additions

- **Skills 1 to 20.** Everyone can do every job; skill sets speed and quality and grows with practice.
  Each settler starts mostly balanced with two stronger areas. Pick a **main job** in the People tab.
- **Level buildings on foundations.** On a slope a building sits level on a foundation that reaches
  down to the ground; past 2.2 m of fall it can't be placed. The ghost turns red and says why.
- **Construction stages.** A placed building starts as staked-out dirt, scaffolding goes up, and
  parts appear bottom-up as builders work.
- **Soil fertility.** Shown while placing a field (or toggle it in Zones). Rich bottom land by the
  stream floods in spring and can get blight; hilltops and dry ground are thin.
- **New buildings:** warehouse (stops food spoiling), woodshed (keeps firewood dry), drying rack
  (more food per deer), well (mood).
- **Zones:** chop, harvest berries, replant saplings, unmark, clear.
- **Detail pass, all generated in code:** merged-mesh trees with swaying painterly leaves, grass,
  rocks, foam and shallows along the shore, log-built cabins, a rigged ship, jointed settlers.

### Round 3 additions

- **Research.** Build a study (a workbench in round 3); anyone with Research in their priorities works there. Pick the
  next tech in the Research tab. Tier 1: Storehouses (warehouse), Drying and smoking (drying rack),
  Kitchen gardens (beans, cabbage), Sharpened axes, Hearth cooking. Tier 2: Timber framing
  (timber houses). Milling, Smithing and Carts are shown for later.
- **Crops.** Fields grow wheat, potatoes, beans or cabbage (pick when placing, or in the field's
  panel before sowing). Each has its own ripening time, yield and soil needs; beans enrich the soil
  for the next crop; frost kills potatoes left in the ground. All food counts toward one store;
  hover the food number for a breakdown.
- **Cooking.** Cooks turn 4 raw food into 5 meals at the fire pit (7 with Hearth cooking). Meals
  are eaten first and lift mood.
- **Upgrades in place.** Click a tent or log cabin and press Upgrade: you pay the difference, and
  the residents keep their beds until it's done.
- **Firewood is a visible step.** Logs are split at the woodshed's chopping block. Set how much to
  keep split in the Zones tab.
- **Marked work only.** Foragers only pick marked bushes (Pick berries zone). Hunters only hunt in
  painted hunting grounds and stop when a herd is down to the limit you set. Herds slowly regrow.
- **Life at home.** Settlers go indoors to sleep, and windows glow at night. Food goes into the
  warehouse and firewood into the woodshed.
- **Clearer world:** colour-correct lighting, a banded soil map with a legend, grainy sand, wider
  rivers that run out to sea, an axe over trees marked for felling, and an icon for every building.

### Round 4 additions

- **Start with 5.** The ship's roll shows ten portrait cards (rendered from the real 3D model) with a
  bar per skill; choose five. The rest follow: a wanderer on day 4, then two on each Company ship
  (from day 8, every six days).
- **Study and Workshop.** Research happens in the study. The workshop turns 2 wood into a set of
  tools. Everyone's tools wear out (about a week of steady work); without them building, chopping,
  farming and crafting run about 30% slower. A spare is fetched from the store automatically.
- **New buildings:** fishing dock (built at the shore reaching into the sea; Fish work), mess hall
  (eat meals together for extra mood), church (a service every fifth morning) and cemetery, and a
  trading post (trade furs or wood for tools and ship's stores while the Company ship is in).
- **Fields:** drag out a field to any size from 4 to 24 m a side; yield and work scale with area.
  Once sown, pick the next crop for after harvest, or "Dig it up now" (loses the crop).
- **More farmland:** flat river plains and open meadows, with fewer trees.
- **Dismantle** any building for half its wood back; cancel a plan to get delivered wood back.
- **Worn paths** appear where people walk often, and walking on them is about a third quicker.
- **Also:** doors on every walled building, facing the camera by default (R to turn); more detailed
  settlers (faces, clothes, jointed limbs); the river ends at the shore in a widening mouth; a more
  detailed landing chart; distinct log and firewood icons; builders fell trees on their own site.

### Round 5 additions

- **Slower and harder.** A day is 6 minutes at 1x (a year about 2 hours); speeds are 1x to 4x.
  Sowing only in spring and summer, crops grow slowly in autumn and not at all in winter, yields
  are about 20% lower, deer come back more slowly and research takes about twice as long.
- **Raw and ready food.** The top bar shows ready food (meals, stew, berries, eggs, milk, fruit,
  stores) and raw food (meat, fish, grain, potatoes) separately. Raw food must be cooked; people eat
  it raw only when starving, which costs mood and can make them sick.
- **New food:** snare lines (rabbits, best away from camp), chicken coop (eggs) and goat pen (milk)
  after Husbandry, forest foraging with Woodlore (mushrooms, nuts and herbs, spring to autumn),
  berry fields and orchards (Berries, then Orchards research). Fishing now lands fish onto a pile on
  the dock. "Fish and forage the woods until food reaches" (Zones tab) stops it at a threshold.
- **Kitchen** (research): cooks stew, which goes further and lifts mood more, using firewood.
- **Families.** Happy adult couples can have a baby when there is a free bed and food above the
  winter goal, at most one birth every 5 days. Children grow up in a year and help with light
  chores from about halfway.
- **Forester's lodge** (Forestry research) tends and replants nearby trees; choose pine, oak or
  birch to replant.
- **Warm homes.** On cold nights cabins and houses burn firewood (chimney smoke shows it); a cold
  stove costs mood.
- **Interface:** build menu in category tabs, research tracker under the speed buttons (blinks when
  a project is done), a getting-started guide, painted zone colours while a zone tool is selected,
  a hammer sign over buildings marked for dismantling, a °C/°F toggle (click the temperature).
- **Camera:** right-drag to turn all the way around and tilt (Page Up/Down also tilt); buildings
  between the camera and what you are looking at fade out.
- **Also:** stairs up to doors on raised foundations, slower path wear, a hand-drawn landing chart,
  and the river now flows into the sea instead of stopping on the sand.

### Controls

| Action | Input |
| --- | --- |
| Pan | WASD / arrow keys, or middle-drag |
| Rotate | Q / E, or right-drag |
| Tilt | Page Up / Page Down, or right-drag up and down |
| Zoom (tilts toward eye level when close) | Mouse wheel |
| Pause / speeds | Space / 1 to 4 |
| Select and inspect | Left-click |
| Direct order (costs the settler mood) | Right-click with a settler selected |
| Follow selected settler | F |
| Work priorities grid | P |
| Rotate a building before placing | R |
| Place several buildings | Shift + click |
| Help | H |
| Build / Zones / People menus | Tabs at the bottom left |

## What the prototype is testing

From the design doc:

1. Can the player tell settlers apart by job and look at a glance? (Shirt colour and hat by main skill.)
2. Is walking back the fog fun on its own, or does it need rewards? (Landmarks: a giant oak, a salt
   lick that draws deer, a stone spire, wolf tracks.)
3. Is hand hauling satisfying to watch, or tedious by minute 20?
4. Is the winter goal clear and scary enough to drive the next hour?

## Tuning notes

- Time: one day is 3 minutes at 1x, a season is 5 days, a year is 20 days (about an hour at 1x,
  matching the design target). Landing is spring day 1; first frost is day 14.
- Food goal: 4 months for 8 settlers at about 1.25 food per person per day = 67.
- An automated run (`--autoplay`) plays a sensible build order at top speed and prints daily stock,
  so balance changes can be checked without playing:

```
godot --headless -- --autoplay --seed=7 --site=2
```

## Code map

| File | What it does |
| --- | --- |
| `scripts/game.gd` | Global state (autoload): seed, sites, roster, clock, stockpile, goals |
| `scripts/map_screen.gd` | Parchment chart: landing sites and crew picker |
| `scripts/terrain.gd` | Heightmap per site archetype, stream, coastline, picking |
| `scripts/world.gd` | The 3D colony: fog of war, objects, events, job board, player tools |
| `scripts/settler.gd` | Settler model, needs, mood with reasons, warmth cause chain, task runner |
| `scripts/entities.gd` | Trees, bushes, items, deer, structures, landmarks |
| `scripts/hud.gd` | Top bar, goals, build menu, inspector, priorities, digest, letters |
| `shaders/terrain.gdshader` | Painted land vs. parchment-map fog of war with inked edge |
