# The Lost Lantern: game spec

The content and rules of the slice's game. Shared contract between the game-logic package (`slice/game`), the shell (`slice/` main loop, physics sync, render prep) and the terrain tool.

## World layout
- Worldspace `valley`: cells (−1,−1), (0,−1), (−1,0), (0,0). 256 m × 256 m. Z up.
- Coordinates below are `cell (cx, cy) local (x, y)`. Heights come from the terrain.
- **Valley floor:** gentle, z ≈ 10–16. **Rim:** hills rising to z ≈ 45–60 along the outer 30 m, too steep to climb (> 50°). The player cannot leave.
- **Outpost pad:** cell (0,0) local (40, 30), flat disc radius 18 m.
- **Player start:** cell (0,0) local (24, 12), looking north-east at the outpost.
- **Mine pad:** cell (−1,0), flat rectangle local x ∈ [34, 80], y ∈ [36, 52], one level. The hill rises steeply around it on the west, north and south. Open to the east.
- **Mine kit** (static placement, origin at cell (−1,0) local (72, 44), floor on the pad):
  - Corridor: runs west (−X) from the origin. Inner size 3 m wide (Y), 3 m tall, 18 m long (local x 72 → 54).
  - Chamber: inner size 10 m × 10 m × 4 m, centered at local (48, 44).
  - Walls, roof and floor are thick static boxes. Rock coloured outside. The roof keeps the sun out.
  - Entrance faces east. Timber frame around the mouth.
- **Path:** outpost → west across the cell border → mine mouth. About 100 m. Marked by a few lamp posts or cairns.
- **Vegetation:** pines and rocks scattered by deterministic rules (seeded), kept off the pads and the path. Static, with collision. Derived data, not entities.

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

- Point query: a linear scan over the worldspace's volumes. Spatial index is excluded: the slice has four volumes.
- Overlap: per property type, the innermost (smallest) volume wins.

## Activation
- `sentinel` is **dormant**: no logic runs, its light is off, it sits still.
- Wake record: `sentinel` wakes when `player` enters `mine_trigger`. One way.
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
- **scatter** (vegetation rule): `def`, `cell`, `count`, `seed`, `min_slope`/`max_slope`, exclusion discs. Expanded at load into static instances.
