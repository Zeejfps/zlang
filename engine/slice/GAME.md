# The Lost Lantern: game spec

The content and rules of the slice's game. Shared contract between the game-logic package (`slice/game`), the shell (`slice/` main loop, physics sync, render prep) and the terrain tool.

## World layout
- Worldspace `valley`: **16×16 cells**, `cx, cy ∈ [−8, 7]`, 2048 m × 2048 m. Z up. The valley is cells (−1,−1), (0,−1), (−1,0), (0,0), 256 m × 256 m, its placements and heights as before (within 3.4 mm of the committed tiles away from the road).
- Coordinates below are `cell (cx, cy) local (x, y)`. Heights come from the terrain, which is derived data: the terrain tool's commands and the road records (content/world/roads.rec) are the source (trials/terrain_tool/README.md).
- **Valley floor:** gentle, z ≈ 10–16. **Rim:** hills rising to z ≈ 45–60 along the outer 30 m, too steep to climb (> 50°), but for **the pass** in the east rim, where the road leaves (cell (1, 0) local (0, 78)).
- **The country:** hills and ridges around a base of about 52 m, a lowland east of the valley, meadows, woods with clearings (no forest above 115–165 m), the quarry's hill and the watchtower's rise. Heights 12.6 to 332.4 m.
- **The landmark peak:** centred at world (−420, 480) (meters from the world's origin), summit about 300 m, with ridged spurs.
- **The mountain ring:** the world's edge: foothills from 220 m in, a cliff band 120 m high between 150 and 95 m in (far over 50°), an upper slope to the crest. The player cannot leave the world.
- **Sites** (settlements and landmarks: records in content/world/roads.rec; each a level pad; z measured on the built terrain):

  | Site | cell, local | z | pad radius |
  |---|---|---|---|
  | The Outpost (`settlement_outpost`, the valley's own pad) | (0, 0) (40, 30) | 13.73 | 18 |
  | The Waystone (`landmark_waystone`) | (1, 0) (102, 78) | 42.98 | 8 |
  | The Crossroads (`landmark_crossroads`) | (3, 2) (36, 2) | 37.95 | 10 |
  | The Old Watchtower (`landmark_watchtower`) | (4, 3) (76, 108) | 67.70 | 8 |
  | Redbrook (`settlement_redbrook`) | (5, 5) (112, 112) | 39.26 | 34 |
  | The Old Quarry (`landmark_quarry`, cut into a hill's flank) | (4, −2) (91, 98) | 78.68 | 12 |
- **Roads** (4 m wide, a Catmull-Rom curve through authored way points, the grade held to 11.3°; measured at most 11.5° on the stored terrain): outpost → waystone 187 m (through the pass), waystone → crossroads 262 m, crossroads → watchtower 288 m, watchtower → Redbrook 308 m, crossroads → quarry 459 m (the branch south); 1504 m in all. Redbrook is 1014 m from the outpost in a straight line.
- **Dressing:** two cairns on the road through the pass, the waystone stone, the crossroads' signpost, the watchtower's ruin; crates and barrels at the waystone, Redbrook and the watchtower (content/cells/living.rec, world_levels.rec).
- **Outpost pad:** cell (0,0) local (40, 30), flat disc radius 18 m.
- **Player start:** cell (0,0) local (24, 12), looking north-east at the outpost.
- **Mine pad:** cell (−1,0), flat rectangle local x ∈ [34, 80], y ∈ [36, 52], one level. The hill rises steeply around it on the west, north and south. Open to the east.
- **Mine kit** (static placement, origin at cell (−1,0) local (72, 44), floor on the pad):
  - Corridor: runs west (−X) from the origin. Inner size 3 m wide (Y), 3 m tall, 18 m long (local x 72 → 54).
  - Chamber: inner size 10 m × 10 m × 4 m, centered at local (48, 44).
  - Walls, roof and floor are thick static boxes. Rock coloured outside. The roof keeps the sun out.
  - Entrance faces east. Timber frame around the mouth.
- **Path:** outpost → west across the cell border → mine mouth. About 100 m. Marked by a few lamp posts or cairns.
- **Vegetation:** pines and rocks scattered by deterministic rules (seeded), kept off the pads, the path and the roads. Static, with collision. Derived data, not entities: 16 144 instances over the world.

## Redbrook (cell (5, 5); content/cells/living.rec)
- A village on its 34 m pad at the road's end, inside a Territory volume titled "Redbrook" (the HUD's location).
- Buildings (closed: no walk-in interior): four houses at (90, 126), (126, 98), (124, 126), (92, 100); a barn (122, 84); the well (118, 116); a market stall (100, 118); a fire with its light (122, 108); three lamp posts; a notice board; sacks and cargo by the stall.
- Scenario points (content/world/scenario_living.rec): each house's door (lean), the well (lean), the stall (sell), the barn (lean), four places round the fire (warm hands), the caravan's stand (104, 106) (sell).

## People (content/cells/living.rec)
| Name | Where | Day (its `schedule` record) |
|------|-------|-----------------------------|
| `rb_farmer` (1.3 m/s) | Redbrook | 06:00 work at the barn; 12:00 eat at the fire; 13:00 the barn; 19:00 supper at the fire; 21:00 sleep at house A's door |
| `rb_baker` (1.2 m/s) | Redbrook | 06:00 the stall; 12:00 the fire; 13:00 the stall; 19:00 the fire; 21:00 house B's door |
| `rb_drawer` (1.4 m/s) | Redbrook | 06:30 the well; 12:30 the fire; 13:30 the well; 19:00 the fire; 22:00 house C's door |
| `rb_elder` (0.9 m/s) | Redbrook | 07:00 house D's door; 11:30 the fire; 14:00 the well; 18:30 the fire; 20:30 house D's door |
| `outpost_cook` (1.2 m/s) | the outpost | 06:00 sitting at the campfire; 12:00 warming at it; 13:00 sitting; 21:00 the cabin's hearth |
| `outpost_scout` (1.4 m/s) | the outpost | 06:00 leaning on lamp post 1; 12:00 at the campfire; 13:00 the lamp post; 20:00 leaning on the cabin |
- A person's "sleep" place is at its door: the houses are closed.
- Each is placed where its previous entry put it at 06:00, the session's start; at a new entry it walks a planned path (engine/nav) to the entry's place.
- **Along the road and at the sites** (content/cells/world_levels.rec): `carter` walks the road between the outpost and the waystone all day (3 m north of its centre line); `ranger` circles 10 m south-east of the crossroads; `hermit` stands by the watchtower; dormant people, each woken by another kind of trigger (Activation, below).
- People draw skinned on the shared 27-bone humanoid: villagers `rig_villager`, the trader `rig_trader`, Redbrook's guard `rig_guard`, Mara `rig_mara` (content/defs/rigs.rec). They idle and walk, feet on the ground; a head turns to a viewer who comes near.

## The caravan
- Trader Oswin (`caravan_trader`, 1.4 m/s) leads; a pack mule 2 m behind on his route, a covered wagon 6.3 m behind (escorts, kinematic bodies).
- Two days, out and back (`schedule_caravan`, `days = 2`); the timetable's arrivals are the road's length at his pace:

  | Day | Leaves | Rests at the Crossroads | Arrives |
  |---|---|---|---|
  | 1 | the outpost's stand (60, 28) 06:00 | 11:31 to 11:45 | Redbrook's caravan stand 18:42 |
  | 2 | Redbrook 06:00 | 12:57 to 13:40 | the outpost's stand 19:11 |
- He runs at every simulation level: met anywhere on the road, he is where the timetable puts him.
- **Trade** (`dlg_trader`): "Well met on the road. Oswin, out of Redbrook and back again, every other day. Apples, cloth, lamp oil." Choices: "An apple, for a coin." (only with a coin: takes it, gives an apple; "Picked last week in Redbrook. Mind the pass after dark.") or "Safe travels."

## Game time
- 60 ticks a second; **1 game minute = 1 real second**: a game day is 24 real minutes. `Clock.tick` is the only clock; game time = the session's `start` (06:00 on day 1) + the ticks.
- The HUD shows it top-left, under the place: "Day 1, 06:00".
- The sky does not follow it: the sun stays the afternoon one (README.md, Out of scope).
- No sleep or wait key in play; a script's `wait HH:MM` runs the ticks to that time.

## Entities (authored placements)
| Name | Where | What |
|------|-------|------|
| `player` | start | the player; has an inventory |
| `mara` | outpost, by the fire | NPC, static capsule; quest giver |
| `campfire` | outpost centre | static; warm point light |
| `cabin` | outpost | static box kit with a door opening and a roof |
| crates ×5, barrels ×3 | outpost | dynamic props, stacked so they can be knocked over |
| `coin` ×3, `apple` ×2 | outpost and along the path | pick-up items |
| `mine_kit` | mine pad | static structure (above) |
| `lantern` | chamber, on a crate | pick-up, quest item, emits light |
| `sentinel` | chamber | dormant orb; wakes on the trigger; kinematic body |
| crates ×3 | chamber | dynamic props |
| lamp posts ×4 | along the path | static; point lights |

## Volumes
| Name | Shape | Properties |
|------|-------|-----------|
| `mine_interior` | box over corridor + chamber; a portal at the mouth | Interior (lit by GI through its portal) |
| `cabin_interior` | the cabin's room, attached to the cabin, cut by its roof; portals at the door and both windows | Interior (no title: the outpost's name stays) |
| `mine_trigger` | box across the corridor, 9 m in | Trigger |
| `outpost_ground` | box over the pad | Territory (shown as the HUD location name) |
| `territory_redbrook` | box 80 m × 80 m over Redbrook's pad | Territory ("Redbrook") |
| `waystone_trigger` | box 10 m × 10 m over the waystone's pad | Trigger (wakes the waystone's keeper) |

- Point query: an index of the volumes (`volume_index`, rebuilt at build and every load; game/README.md, World): 0.65 us a query against 84 us scanned over 2 000 volumes (levels.sh).
- Overlap: per property type, the innermost (smallest) volume wins.

## Activation
- `sentinel` is **dormant**: no logic runs, its light is off, it sits still.
- Wake record: `sentinel` wakes when `player` enters `mine_trigger`. One way.
- **Wake triggers in use** (content/cells/world_levels.rec), one of each kind PLAN names:

  | Target | Trigger |
  |---|---|
  | `waystone_keeper` (then paces by the waystone) | the player enters the waystone's Trigger volume |
  | `crossroads_trader` | the player discovers the Crossroads (comes within its radius) |
  | `courier` (then runs the road to the waystone at 4 m/s, once) | the quest `lost_lantern` reaches stage 10 |
  | `night_watch` (by the watchtower) | the game time reaches day 1, 06:02 |
  | `redbrook_guard` | the courier's event `arrived` |
  | `mine_echo` (in cell (−1, 0)) | the sentinel's event `woken` |
  | `outpost_helper` | the lantern's event `picked_up` |
  | `never_wakes` | the quest's stage 99, which never comes (the test's control) |
- **Pins:** `pin_mara` (a `level_pin` record) keeps Mara at least Data high wherever the player goes.
- Awake: glows, hovers, follows the player at about 3 m (kinematic), stays inside the mine or follows outside (free choice; it must never trap the player).

## Quest: `lost_lantern`
| Stage | Meaning | Objective text |
|-------|---------|----------------|
| 0 | not started | — |
| 10 | accepted | Find Mara's lantern in the old mine, west of the outpost. |
| 20 | lantern in inventory | Bring the lantern back to Mara. |
| 30 | done | — (toast: "Quest complete: The Lost Lantern") |

- Stage 10 → 20 happens when the lantern enters the player's inventory (a quest record rule, not code naming the lantern).
- Picking the lantern up before talking to Mara is allowed: the dialogue handles it (stage 0 with lantern → she is surprised, quest completes).
- Reward at stage 30: Mara gives 5 coins.

## Dialogue (data records)
- A dialogue is a set of nodes. Node: speaker line, optional condition, choices. Choice: text, optional condition, effects, next node (or end).
- Conditions: quest stage compare, has item.
- Effects: set quest stage, give item, take item.
- Mara: greeting varies by stage (0: asks for help; 10: "any luck?"; 20: thanks, takes the lantern, completes; 30: small talk).
- Dialogue state (who, which node) is a component on the player. While talking, movement input is ignored.

## Controls
| Key | Action |
|-----|--------|
| W A S D | move |
| mouse | look |
| Space | jump |
| Shift | run |
| E | interact (talk, pick up) |
| 1–4 | dialogue choice |
| Tab | inventory |
| F5 / F9 | save / load (`saves/quick.delta`) |
| Esc | quit |

## Player numbers
- Capsule: radius 0.35 m, height 1.8 m. Eye height 1.65 m.
- Walk 4.5 m/s, run 7.5 m/s, jump 1.1 m high. Air control 30 %.
- Interact range 2.6 m, within a 25° cone of the view direction; nearest to the centre wins.

## Definition record shapes (shared by game logic and shell)
- **mesh:** `parts = [ { shape = box|sphere|cylinder|capsule|cone, size = (x, y, z), at = (x, y, z), rot = (w, x, y, z), color = (r, g, b), emissive = 0.0 } ... ]`, optional `model = "crate.glb"` (a GLB in `content/models/`, drawn instead of the parts), `glow = [ { node, level } ]`, `face`, `face_limit`, `socket` (GLB node names). The parts stay: the fallback and the shapes each model was fitted to.
- **material:** `name` (the GLB material name it matches), `shading = default|foliage|skin|unlit`, `color`, `opacity`, `roughness`, `metallic`, `emissive`, `emissive_strength`, `alpha = opaque|mask|blend`, `cutoff`, `two_sided`, `detail` (texture set), `detail_scale`, `triplanar`, `wind`, `translucency`. One per material name the models use.
- **terrain_layer:** `material` (terrain material ID), `texture` (texture set), `scale`, `triplanar`, `sharpness`. One per terrain material ID.
- **collision:** `body = static|dynamic|kinematic`, `shapes = [ { shape = box|sphere|capsule, size, at, rot } ... ]`, `mass`, `friction`, `restitution`. A separate record that names its mesh (PLAN, Collision).
- **light:** on a definition: `light = { color = (r, g, b), radius = 8.0, at = (x, y, z) }`.
- **placement:** `def`, `pos` (cell + local), `rot`, optional `on_ground = true`: `pos.z` is then height above the terrain, resolved at load.
- **terrain** (one per cell): `cell = (cx, cy)`, `heights = "<16-bit PNG>"`, `min_z`, `max_z`, optional `materials`, `holes` PNGs.
- **scatter** (vegetation rule): `def`, `cell`, `count`, `seed`, `min_slope`/`max_slope`, exclusion discs. Expanded into static instances; in the world, rules per cell from the terrain tool, expanded when the cell is prepared for the collision ring.
- **mesh** adds `rig = @rig` (a rig record): every actor drawn with that mesh gets an Anim row; its `model` stays the fallback, drawn past the skinning cap.
- **settlement**, **landmark** (content/world/roads.rec, IDs #8000–#80ff): `title`, `center = (cx, cy, x, y, z)` (z unused: the ground decides), `radius` (meters: the level pad, and where it counts as discovered), optional `blend` (meters the pad blends into the ground; default 36 for a settlement, 14 for a landmark), optional `flatten` (default true; false: the tool leaves the ground alone).
- **road**: `from`, `to` (a settlement or landmark), `width` (meters), `points = [(cx, cy, x, y, z), ...]` (way points from `from` to `to`), optional `pace` (default 1: its travel time is its length / speed times this).
- **scenario** (content/world/scenario*.rec, #8100–#81ff): `pos`, `facing` (radians about Z from east), `actions` (`lean`, `sit`, `warm_hands`, `sell`). At least 0.53 m from what it leans on or faces.
- **schedule**: `days` (the cycle), `entries = [ { day at do place due } ]`: from `at` ("HH:MM") on day `day`, `do` (work, eat, sleep, travel, rest) at `place` (a scenario point, settlement or landmark); `due` ("HH:MM", optional): the timetable's arrival there.
- **route**: `points = [(cx, cy, x, y, z), ...]` (at least 2; z unused), `loop` (closes the last to the first).
- **placement** adds `schedule = @name`, `speed` (m/s, default 1.4), `route = @route`, `start` (meters along the route), `escort = @leader`, `gap` (meters behind it on its route), `pin = "LEVEL"`.
- **level_pin**: `target`, `min` (`full`, `coarse`, `data_high`, `data_low`): a Pin row on the target.
- **wake**: `target` and exactly one trigger: `enter = @volume who = @player`; `discover = @location`; `quest = @quest stage = N` (reached or passed); `at = { day hour minute }` (game time); `after = @entity event = "woken" | "picked_up" | "arrived"`.
- **session** adds `start = { day hour minute }`: the game time at the first tick.
- **rig** (content/defs/rigs.rec, #9610–#961f): `skeleton` (a GLB: the shared 27-bone `humanoid`), `clips` (its clip set), `graph` (an `anim_graph` record), `mesh` (the skinned GLB the view draws). Files relative to the content directory.
- **anim_graph** (content/rigs/anim_graphs.rec, #9600–#960f): `params` (the inputs set each tick), `speed` (the parameter that is the ground speed), `start` (a state), `states = [ { name clip } | { name param points = [ { at clip } ] } ]` (a clip, or a 1D blend space), `transitions = [ { from to param above|below blend } ]` (`from` "" for any; `blend` seconds of inertialization).
