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

### Controls

| Action | Input |
| --- | --- |
| Pan | WASD / arrow keys, or middle-drag |
| Rotate | Q / E, or Shift + middle-drag |
| Zoom (tilts toward eye level when close) | Mouse wheel |
| Pause / speeds | Space / 1 to 5 |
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
