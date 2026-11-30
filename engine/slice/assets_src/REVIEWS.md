# Art reviews

The art director's log: one entry per asset and round, the verdict, the notes, the shots. The look: [STYLE.md](STYLE.md); the technical bar: [PIPELINE.md](PIPELINE.md). Each asset's brief is its folder's `BRIEF.md`; revision notes go to the modeller as `REVIEW_<n>.md` in the same folder.
Doc style: PLAN.md's (bullets, one idea per line).

## Approved (for the gameplay stages)
| asset | definition | model | class | triangles | footprint (x × y, m) | collision | suggested use |
|---|---|---|---|---|---|---|---|
| wagon | `fixture_wagon` | wagon.glb | vehicle | 7 788 | 4.91 × 1.87 (tongue on +X; bed 3.4 × 1.9) | static, 2 boxes (bed and wheels, canopy); tongue walk-over | the caravan's wagon: parked by the outpost, the crossroads, Redbrook's square; a mule in front of its tongue (`socket_hitch` at the tip) |
| sack_a | `prop_sack_a` | sack_a.glb | prop | 674 | 0.46 × 0.38 | dynamic box, 35 kg | single sacks to knock over: by the wagon, the stall, doorways |
| chest | `fixture_chest` | chest.glb | prop | 2 980 | 0.60 × 1.01 (front +X: lock) | static box | the trader's strongbox; `lid` node hinged at the back |
| sack_pile | `fixture_sack_pile` | sack_pile.glb | prop | 3 452 | 1.25 × 0.95 | static, 2 boxes | heaped grain sacks by the wagon, the barn, the market |
| mule | `fixture_mule` | mule.glb | character (static pose) | 8 528 | 2.20 × 1.06 | static, 2 boxes (body, neck and head) | the caravan's pack animal: before the wagon's tongue, alone at a hitching post; `head` node (face, 40 degrees) |
| redbrook_house | `fixture_redbrook_house` | redbrook_house.glb | building | 19 916 | 6.68 × 8.15 (walls 5 × 7; door +X) | static, 7 boxes (walls and footing, 3 roof tiers, chimney, 2 steps); closed: no Interior | Redbrook's dwellings: 3 to 5 along the lanes, turned and mirrored; door node `door` |
| redbrook_barn | `fixture_redbrook_barn` | redbrook_barn.glb | building | 23 924 | 11.66 × 8.69 (walls 10 × 7; doors +X) | static, 9 boxes (walls and footing, 4 roof tiers, 4 steps); closed: no Interior | the barn and storehouse by the square, its doors to the road; nodes `door_l`, `door_r` |
| well | `fixture_well` | well.glb | prop | 3 884 | 1.64 × 2.11 | static, 3 boxes (wall, two posts) | the centre of Redbrook's square |
| market_stall | `fixture_market_stall` | market_stall.glb | prop | 3 774 | 1.77 × 2.75 (counter +X) | static, 5 boxes (counter, four posts) | the trader's stall on the square; open behind, not an interior; the caravan's goods stacked beside it |
| notice_board | `fixture_notice_board` | notice_board.glb | kit | 1 952 | 0.51 × 1.80 (board faces +X) | static box | by the square or the road's end: where a quest notice would hang |
| fence_a | `fixture_fence_a` | fence_a.glb | kit | 244 | 2.61 × 0.15 (one post at x −1.25, rails to +1.30) | static box | lanes and gardens: sections every 2.5 m along their +X; the last section of a run wants a lone post (any section's post, its rails hidden in the next building or hedge) |
| signpost | `fixture_signpost` | signpost.glb | kit | 1 572 | 1.59 × 1.17 (arms at 0, 120, 215 degrees) | static box (post only; arms above head height) | the Crossroads (cell (3,2)); turn it so the arms point down the roads |
| waystone | `fixture_waystone` | waystone.glb | kit (landmark piece) | 1 678 | 0.55 × 0.90 (mark faces +X) | static box | the Waystone landmark (cell (1,0) local (102,78)), its mark toward the road |
| cairn | `fixture_cairn` | cairn.glb | kit | 872 | 0.90 × 0.90 | static box | way marks along the road, every 100 to 200 m on the high stretches; beside the pass |
| watchtower_ruin | `fixture_watchtower_ruin` | watchtower_ruin.glb | building (landmark) | 26 606 | 7.91 × 7.18, 13.0 m tall (tower 5 × 5; blocked door +X) | static, 5 boxes (four walls, the doorway's rubble); closed: no Interior | the Old Watchtower's knoll (cell (4,3) local (76,108)); reads on the skyline from the road |
| npc_villager | (rig: the animation stage defines it) | content/rigs/npc_villager.glb | character (skinned) | 9 436 | 1.80 m crown | the npc's capsule (col_player's 0.7 × 1.8) | Redbrook's farmers; plays humanoid_locomotion's `idle`, `walk` |
| npc_trader | (rig) | content/rigs/npc_trader.glb | character (skinned) | 9 924 | 1.80 m crown | as above | the caravan's trader, beside the wagon and the stall |
| npc_guard | (rig) | content/rigs/npc_guard.glb | character (skinned) | 11 884 | 1.80 m crown (kettle hat to about 1.95) | as above | road guards at the pass, the crossroads and Redbrook's gate |
| npc_mara | (rig) | content/rigs/npc_mara.glb | character (skinned) | 11 774 | 1.80 m crown, hat 1.94 | col_mara (0.6 × 1.8 capsule) | Warden Mara on the skeleton: replaces mesh_mara's static model when the animation runtime draws skinned meshes |
| crate_bundle | `fixture_crate_bundle` | crate_bundle.glb | prop | 3 840 | 1.25 × 0.66 | static, 2 boxes | lashed cargo beside the wagon, the storehouse, the stall |

## Log

### wagon, round 1: approved
- Brief: `wagon/BRIEF.md`. Codex, one run (17 min, 86 k tokens). `CHECK OK wagon`: 6 956 triangles (budget 8 000), 845 720 bytes, 151 parts, LOD1 50 %.
- Blender previews (`out/assets/check/wagon/`): four 10-spoke wheels, iron tyres, plank bed with battens, canvas over four hoops with a gathered rear opening showing a sack, water keg, bench, brake, tongue resting on the ground with a singletree.
- In the game (`out/art/review/wagon_near.png` 3.5 m, `wagon_mid.png` 14 m, beside a Mara-sized figure and a crate; validation 0 errors, 0 warnings): reads as a covered wagon at once; the bed is at the figure's chest; colours sit with the crate and the cabin.
- Not sent back (the silhouette and the materials read; a fourth round of time is better spent on Redbrook): the hoops don't show as ribs on the outside, so the canvas reads as one smooth tube; the sun-side canvas is near the top of the value range.

### goods, round 1: `sack_a`, `chest`, `crate_bundle` approved; `sack_pile` sent back
- Brief: `goods/BRIEF.md`. Codex, one run (after a failed start, friction A1). `CHECK OK goods`: sack_a 674, sack_pile 3 210, chest 2 980, crate_bundle 3 840 triangles.
- chest: dark boards, iron bands and corner caps, brass lock, leather handles: reads at 10 m and at 1 m. crate_bundle: matches crate.glb's build, ropes thick and wrapping. sack_a: lumpy tied sack; its patch stands off a little (optional fix).
- sack_pile: the sacks read as eggs, the heap is loose, the patch is a flat plane off the surface. Notes: `goods/REVIEW_1.md`.

### goods, round 2: `sack_pile` approved
- Notes of round 1 addressed in one run: five pillow-shaped sacks with pinched corners and tied necks, three below and two nested on top, one brown hessian; 1.25 × 0.95 × 0.62 m. `CHECK OK goods`; the three approved models rebuilt byte-identical (the script is deterministic).
- Preview `out/assets/check/goods/sack_pile.png`; in the game with the review scene (`out/art/review/sack_pile_near.png`, `_mid.png`).
- The brown sack stays rounder than the others: accepted (a different, fuller sack reads as variety).

### mule, round 1: sent back
- Brief: `mule/BRIEF.md`. Codex, one run (59 k tokens). `CHECK OK mule`: 7 720 triangles, 577 344 bytes, 2.20 × 1.06 × 1.75 m. Codex flagged a contradiction in my brief (ears at 1.75 m cannot rise above the 1.80 m capsule): the brief was wrong; 1.75 m kept.
- In the game (`out/art/review/mule_near.png`, `mule_mid.png`): unmistakably a mule with a good pack (sawbuck saddle, red blanket, panniers, bedroll, halter and lead), static resting pose with a cocked hind hoof.
- Sent back (`mule/REVIEW_1.md`): stick legs without knees or hocks, black box hooves, a thin painted mane, a coat too warm and a near-white muzzle, ears without an inner face.

### mule, round 2: approved
- Codex, one run on `mule/REVIEW_1.md` (66 k tokens): legs 30 to 40 % thicker with knees and hocks, tapered octagonal hooves with pale coronets, a tufted brush mane and forelock, a greyer coat, ears with dark inner faces splayed 14 degrees; the pack and pose kept. `CHECK OK mule`: 8 528 triangles, 617 052 bytes; bounds and collision unchanged.
- Preview `out/assets/check/mule/mule.png`; in the game `out/art/review/mule_near.png`, `mule_mid.png` (art.sh).
- Static pose: RIG.md has no quadruped skeleton (records' comment). Over the 8 000 aim by 528: accepted (budget 12 000).

### redbrook, round 1: `redbrook_house` and `redbrook_barn` approved
- Brief: `redbrook/BRIEF.md`. Codex, one run (142 k tokens). `CHECK OK redbrook`: house 18 332 triangles, 2 301 044 bytes, 6.66 × 8.20 × 6.85 m; barn 23 924, 2 756 296 bytes, 11.66 × 8.69 × 7.23 m; every step 0.18 m (probed).
- One kit: fieldstone footing with corner stones, red ochre board and batten, lime-white trim, shuttered windows with curtains behind glass, plank doors on strap hinges. House: steep thatch with a ridge roll, fieldstone chimney, bench, firewood stack. Barn: shingle rows, Z-braced double doors, hayloft door with hay and a hoist beam and pulley, a cart wheel against the wall.
- Previews: `out/assets/check/redbrook/*` (3/4, rear, 60 m, front, side, top, capsule). In the game: `out/art/review/redbrook_house_{near,mid,far}.png`, `redbrook_barn_{near,mid,far}.png`: the red, the thatch and the shingles read from the valley floor; the house reads as a house and the barn as a barn in silhouette.
- Approved as they are, so the gameplay stage can place them now. A polish round on the house only (`redbrook/REVIEW_1.md`): the thatch reads as a thin sheet (wants 0.3 m of rounded edge, courses), the chimney as regular bricks (wants fieldstone). The barn is frozen (must rebuild byte-identical).

### village, round 1: `well`, `market_stall`, `notice_board`, `fence_a` approved
- Brief: `village/BRIEF.md`. Codex, one run (126 k tokens). `CHECK OK village`: well 3 884, market_stall 3 774, notice_board 1 952, fence_a 244 triangles; fence rails meet the next section's post exactly at 2.5 m.
- Previews `out/assets/check/village/*`. In the game (`out/art/review/{well,market_stall,notice_board,fence_a}_{near,mid}.png`): the striped awning and red counter read as a market stall at 20 m; the well's fieldstone wall, shingle roof, windlass and bucket read; the notice board's notes read as paper with dark strokes, no letters; four fence sections join with no gap or overlap.
- Accepted with one reservation: in Blender the well's wall is regular grey blocks (STYLE.md forbids perfect regularity); in the game the `stone` fieldstone detail breaks it up, so it passes there.

### redbrook, round 2: `redbrook_house` polish approved
- Codex, one run on `redbrook/REVIEW_1.md`: the thatch now four wavy overlapping courses with rounded 0.3 m eaves and verges, the ridge roll kept; the chimney tapered fieldstone with jutting corner stones and an overhanging cap. 19 916 triangles, 2 091 092 bytes, 6.68 × 8.15 × 6.85 m. The barn rebuilt byte-identical (`cmp`).
- The chimney's collision box narrowed to 0.70 m to match (art_collision.rec), the asset size updated. In the game: `out/art/review/redbrook_house_{near,mid,far}.png`.

### road_kit, round 1: `signpost`, `cairn` approved; `waystone` sent back
- Brief: `road_kit/BRIEF.md`. Codex, one run. `CHECK OK road_kit`: waystone 1 000, signpost 1 572, cairn 872 triangles.
- signpost: three pointed arms at three heights and bearings, dark strokes for writing, stone footing: reads at 20 m (`out/art/review/signpost_{near,mid}.png`). cairn: flat stacked stones tapering to an upright top, moss on a few (`out/art/review/cairn_{near,mid}.png`).
- waystone: two boxes on a narrow neck read as a tombstone or a robot, not a raised stone; band and mark otherwise good. Notes: `road_kit/REVIEW_1.md`.
- Seen in the review scene: the terrain's scatter rocks and pines don't know about the review placements (a boulder stands beside the signpost): the real placements need the scatter kept off them (the terrain tool's site pads do that for the settlements and landmarks).

### watchtower, round 1: approved for use, a second round asked
- Brief: `watchtower/BRIEF.md`. Codex, one run (104 k tokens). `CHECK OK watchtower`: 17 240 triangles, 3 167 716 bytes, 7.79 × 7.12 × 13.03 m.
- In the game (`out/art/review/watchtower_ruin_{near,mid,far}.png`, 14, 35, 140 m): a battered square tower with a stepped broken crown and a tall corner, quoins, a string course; the `stone` fieldstone detail over the modelled blocks reads well. Placed in the review scene and approved so the landmark stage has it.
- Not met: the breach shows no sky from the side, the rubble is pebbles, the arrow slits barely read, the blocks sit on an even grid. Notes: `watchtower/REVIEW_1.md`.

### npcs, round 1: `npc_villager`, `npc_trader` approved; `npc_guard` sent back
- Brief: `npcs/BRIEF.md`. Codex, one run. Blender: `CHECK OK npcs: 27 joints each; normalized weights; <=4 influences; closed parts; no degenerate triangles`. Codex could not run asset_check (its sandbox can't write `ctxlang/build`: friction A5); I ran it: three `PASS rig` (27 joints; 8 264, 9 143, 8 624 skinned vertices, at most 2 influences; 9 436, 9 924, 9 488 triangles), 0 errors.
- Blender renders (`out/art/npcs_r1/`: rest beside the capsule, walk frames 0 and 9 side and 3/4, idle 15, head close-up): crowns 1.80 m; knees and elbows bend cleanly, the trader's coat skirt follows the legs; faces in Mara's style (eyes, brows, nose, mouth line, ears).
- Villager (straw hat, cream shirt, red waistcoat, neckerchief) and trader (blue-grey long coat, felt hat, grey-brown beard, satchel, brass buckle) read as their roles; approved, copied to `content/rigs/`.
- Guard: reads as a villager in a green shirt and a bowler hat; sword hidden. Notes: `npcs/REVIEW_1.md`.
- Not in the game: the animation runtime has not landed (RIG.md: nothing in the game reads `content/rigs/`).

### road_kit, round 2: `waystone` approved
- Codex, one run on `road_kit/REVIEW_1.md`: one faceted monolith tapering to a slanted rounded top, the band carved 3 to 4 cm into it, the ring-and-cross mark at reading height, lichen on the weather side, packing stones at the foot; 0.55 × 0.90 × 2.65 m as briefed, 1 678 triangles. `CHECK OK road_kit`.
- The cairn rebuilt byte-identical; the signpost geometry-identical (Blender's run-dependent index order, PIPELINE.md, Determinism): the approved GLB stays.
- In the game: `out/art/review/waystone_{near,mid,far}.png` (art.sh).

### watchtower, round 2: approved
- Codex, one run on `watchtower/REVIEW_1.md`: the breach opened to a sky notch from 6 to 10 m on the −Y side (the side view shows sky through the tower), twelve tumbled 0.3 to 0.7 m blocks and the beam at its foot, slits through the wall with 0.35 m splayed reveals, block lengths 0.4 to 0.9 m and course heights 0.25 to 0.4 m. `CHECK OK watchtower`: 26 606 triangles (budget 30 000), 4 849 500 bytes, 7.91 × 7.18 × 13.03 m.
- Its handoff applied: the north wall's collision lowered to 7.85 m (the notch is open), its fallback part likewise, the asset size updated.
- In the game: `out/art/review/watchtower_ruin_{near,mid,far}.png`: the broken crown and the notch read at 140 m in the haze from the outpost's pad.
- Heavier than I aimed (10 to 20 k): accepted, inside the building budget; its LOD1 is 50 %.

### npcs, round 2: `npc_guard` approved
- Codex, one run on `npcs/REVIEW_1.md`: a quilted gambeson split front and back with a high collar, padded shoulder rolls, an iron kettle hat with a downturned brim and rivets, a sword in a scabbard on the left hip angled back with a crossguard hilt (0 mm sampled penetration in the walk). Blender check OK. asset_check (mine): `PASS rig ... npc_guard.glb: 27 joints, 10898 skinned vertices (at most 2 influences), 11884 triangles`.
- Renders (`out/art/npcs_r2/`): reads as a guard in silhouette at 20 m (hat, coat, sword).
- The villager and trader rebuilt with the same triangle and vertex counts and file sizes (index order only: geometry-identical); the approved files stay.

### mara_rig, round 1: `npc_mara` approved
- Brief: `mara_rig/BRIEF.md`. Codex, one run (108 k tokens): Mara rebuilt in the A-pose from mara.py's shapes on the `humanoid` skeleton; the static model's defects (zero-area triangles, open borders) closed. Blender check: `CHECK OK mara_rig: 27 joints; normalized weights; <=4 influences; closed parts; no degenerate triangles`. asset_check (mine): `PASS rig ... npc_mara.glb: 27 joints, 11239 skinned vertices (at most 2 influences), 11774 triangles`.
- Renders (`out/art/mara_rig_r1/`): beside the static `mara.glb` she is the same character (green coat, red scarf, hat with its brass pin, satchel strap, belt, boots, face); walk frames bend cleanly, the satchel moved back for clearance, at most 17 mm of arm through the coat (under the brief's 2 cm). Her coat is a little shorter than the static one's (above the knee, so the legs walk): accepted.
- `content/models/mara.glb` stays the game's Mara until the runtime draws skinned meshes; `npc_mara.glb` is in `content/rigs/`.

### wagon, round 2: canvas polish approved
- Codex, one run on `wagon/REVIEW_1.md`: four rounded ribs 2.5 cm proud over the hoops with a 5 cm sag between, the linen a step darker (0.72, 0.65, 0.50) with a darker hem. 7 788 triangles, 883 364 bytes, 2.585 m tall (+2.5 cm); collision unchanged. `CHECK OK wagon`. Preview `out/assets/check/wagon/wagon_rear_left.png`; in the game `out/art/review/wagon_{near,mid}.png`.
