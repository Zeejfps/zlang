# Style guide: The Lost Lantern

The look every model of the living-world build matches, written from the existing models (Mara, the Arcform cabin, crate, barrel, campfire, lamp post, pines, rocks). Binds the art director and every modeller. The technical rules (export, scale, pivots, budgets, collision, records): [PIPELINE.md](PIPELINE.md); rigs: [RIG.md](RIG.md); the pipeline and materials table: [README.md](README.md). Reviews: [REVIEWS.md](REVIEWS.md).
Doc style: PLAN.md's (bullets, one idea per line, decisions carry a `Why:`).

## The look in one line
- Stylised, chunky, hand-made: a toy-like frontier valley in warm afternoon light. Big readable shapes, slightly crooked, carpentry you could build, colour from paint and wear, never from baked light.

## Shape language
- **Chunky:** parts are thicker than real. Boards 2.8 to 4 cm (crate), posts 7.5 to 20 cm square, logs 25 to 32 cm across (cabin), rails 8 to 10 cm. A part thinner than 2 cm exists only as trim on a prop seen within 3 m (the lantern's cage).
- **Flat facets and one-segment chamfers** on carpentry and stone (bevel 0.8 to 1.2 cm on props, 2 to 4 cm on buildings); the chamfer is painted lighter (worn edge). Organic parts (cloth, bodies, hair, trunks) shade smooth up to 50 to 75 degrees and split above.
- **Nothing perfectly regular** (lib's `jitter`, `end_jitter`, hashed per part):
  - plank ends uneven by 1 to 2 cm, board tones vary ±10 % per board;
  - posts and trunks lean up to 2 degrees and taper 5 to 15 %;
  - a roof ridge sags or kinks 2 to 5 cm over its length; eaves are not dead straight;
  - stones are faceted rocks (`lib.faceted_rock`), no two alike, set 1 to 3 cm proud of one another.
- **Big, medium, small:** each asset has one dominant mass (the barrel's body, the cabin's roof), two or three medium forms (hoops, door, chimney) and small detail only where the eye rests (the door's handle, the lantern's cage). Ratio about 60 / 30 / 10 of the silhouette.
- **Exaggerate what reads:** roof overhangs 0.4 to 0.6 m (cabin 0.5), log ends past the corner 0.15 to 0.25 m, hat brims and wheel rims a third thicker than real.

## Proportions
- **People** (against the player's 1.8 m capsule, r 0.35): crown 1.70 to 1.85 m; head large, about 1 : 6 of the height (Mara's head 0.30 m, neck at 1.50 m); hands mitt-like (no separate fingers), 12 to 14 cm; feet in boots 26 to 30 cm; shoulders 0.40 to 0.46 m wide; clothes stand off the body 2 to 6 cm (coats flare to the knee). Rig figures keep RIG.md's joints: proportions change through clothes and padding, never joint positions.
- **Animals:** a mule stands 1.35 to 1.45 m at the withers, 2.0 to 2.2 m nose to tail, head and ears to about 1.75 m; legs a little thick, hooves 12 cm, ears long (25 to 30 cm). Same chunky facets as people.
- **Buildings:** storey 2.6 to 2.8 m wall height; doors 1.1 to 1.3 m × 2.1 to 2.2 m (PIPELINE: at least 1.0 × 2.1); windows 0.6 to 0.9 m, sill at 0.9 to 1.0 m; roofs 30 to 45 degrees; a stone footing 0.3 to 0.6 m high wherever wood meets ground.
- **Vehicles:** wheels 0.9 to 1.2 m across with 8 to 12 spokes; bed at 0.9 to 1.1 m (a person's hip); the tongue (shaft) as long as the bed is wide plus 1 m.

## Palette (COLOR_0, sRGB, `lib.PALETTE` names)
- **Woods:** `wood` (0.60, 0.43, 0.26) new timber; `wood_light` (0.70, 0.53, 0.33) worn edges and fresh cuts; `wood_dark` (0.36, 0.24, 0.14) frames, battens, end grain; `wood_grey` (0.50, 0.44, 0.37) weathered boards (fences, old roofs, the ruin's timbers).
- **Stone:** `rock` (0.47, 0.45, 0.42), `rock_dark` (0.33, 0.31, 0.29) bases and joints, `rock_warm` (0.50, 0.45, 0.39) sunlit faces and the valley's sandstone; `moss` (0.33, 0.39, 0.22) on up-facing stone near the ground or on ruins.
- **Metal:** `iron` (0.30, 0.29, 0.28) hoops, hinges, tyres; `brass` (0.86, 0.66, 0.30) only small fittings.
- **Cloth and leather:** `coat` (0.22, 0.34, 0.27) Mara's green; `scarf` (0.68, 0.17, 0.13) accent red; `trousers` (0.30, 0.25, 0.20); `leather` (0.45, 0.29, 0.16), `leather_dark` (0.26, 0.17, 0.10); `rope` (0.66, 0.55, 0.36); canvas and sacking: undyed linen (0.78, 0.71, 0.56) to (0.68, 0.60, 0.45), patched a step darker.
- **Redbrook's colour** (new, by name in each script; same value everywhere): **red ochre paint** (0.55, 0.20, 0.14), weathered to (0.62, 0.30, 0.22) on sunward boards and at edges; **lime white** trim (0.82, 0.79, 0.72); **thatch** (0.68, 0.58, 0.36) darkening to (0.52, 0.43, 0.27) at the eaves. Why: "Redbrook" reads at once as red-painted barns and white trim, and it is a different settlement from the outpost's bare logs while sharing its wood, stone and iron.
- **Value range:** albedo between 0.08 and 0.86 in each channel. Pure black and pure white never appear (eyes are 0.10). Why: the renderer lights albedo physically; above 0.86 sunlit faces clip to cream (wood was retuned to 0.86 for that: view/README.md, Gallery).
- **Variation, not noise:** tone changes per part (board, stave, stone, shingle: ±8 to 12 %), a darker base (`base_dark` 0.10 to 0.20 over the lowest 20 to 30 cm), lighter worn edges. Inside a part, colour is smooth.
- **No baked light:** no painted shadow, AO, highlight or sky tint. Darker bases and joints are dirt and wear, so they stay as they are in any light.

## Materials (the shared names: README.md, Materials)
| name | used for | never for |
|---|---|---|
| `wood` | boards, planks, posts, wheels' felloes, painted boards (the paint is COLOR_0) | bark-covered logs |
| `wood_dark` | frames, battens, shingles, the darker of two woods on one asset | |
| `bark` | trunks, unhewn poles, rail fences of round poles | sawn timber |
| `rock` | natural rock, boulders, rough stone heaps | laid masonry |
| `stone` | laid fieldstone masonry: footings, chimneys, the well's wall, the ruined tower | a single stone seen alone |
| `stone_plain` | single modelled stones: cairn stones, the waystone, quoins, hearth flags, a stone set into `stone` | large walls (no detail texture: flat at 5 m) |
| `iron` | tyres, hoops, hinges, chains, the windlass crank, tools | |
| `brass` | small fittings only (a lock, buttons, a bell) | anything larger than 10 cm |
| `cloth` | clothes, canvas covers, sacks, awnings, banners | |
| `leather` | belts, boots, harness, satchels, the chest's straps | |
| `rope` | rope, lashing, the well's rope | |
| `thatch` | thatched roofs (Redbrook's house) | |
| `skin`, `hair` | people; `hair` also an animal's coat, mane and tail | |
| `grass`, `gravel` | only where a model's ground must match the terrain (the mine's hill and floors) | |
| `glass`, `flame`, `glow_warm`, `glow_cool` | panes, fire, lamp cores, magic | |
- **No new material names in this build.** Every look above is a shared name plus vertex colour. Why: a new name needs a `lib.MATERIALS` line, a record and possibly a detail set (PIPELINE.md, Naming); the twenty names cover all of it. If one is ever needed, its record goes in `content/defs/art_materials.rec`, IDs **#9a00 to #9aff** (below).
- Detail tiles: `wood` 2.5 m (box UVs, grain along the long axis of each part: lib does this), `rock` 4 m, `stone` 1.5 m triplanar. A modelled board is never narrower than 8 cm, so the texture's own planks never fight it.

## Detail density by class and viewing distance
| class | seen at | smallest modelled detail | examples |
|---|---|---|---|
| prop | 1 to 10 m | 1 to 2 cm (bevels, nail heads as 2 cm bumps only on hero props) | crate, chest, sacks |
| kit piece | 3 to 30 m, by the dozen | 3 cm | fence, signpost, cairn |
| vehicle | 2 to 30 m | 2 cm (spokes 4 to 5 cm) | wagon |
| building | 5 to 200 m | 4 cm (window frames, shutter boards, shingles as rows) | house, barn |
| landmark | 10 to 500 m | 8 cm; the silhouette is the design | watchtower, waystone |
| character | 1 to 30 m | 1 cm on the face, 2 cm elsewhere | Mara, NPCs |
- Spend triangles on the silhouette (round parts get 12 to 16 sides on props and wheels, 8 on posts, 24 on a body) and on the parts nearest the player's eye height; flat faces get none.

## Silhouette: read at three distances
- **At 50 m (and 500 m for a landmark):** the type is clear from its outline alone in flat black: a house is a steep roof over a box with a chimney; the barn is wider and taller with a big door; the wagon is a hooped canvas on two big wheels; the tower is a tall broken column that does not end flat. Check: the modeller's side and front previews.
- **At 10 m:** the medium forms and the colour blocks read: red boards, white trim, thatch, stone footing; the wagon's load, spokes and tongue; a person's hat, coat and belt.
- **At 1 m (props and people only):** edges are chamfered, boards have gaps, faces have eyes and a nose, straps have buckles. Buildings are not inspected at 1 m beyond their door.

## Wear and irregularity
- Wear where hands and weather reach: lighter edges on handles, corners, steps, door frames; darker bases where the rain splashes (lowest 20 to 30 cm); moss only on stone, up-facing and near the ground or on ruins.
- Damage is shape, not paint: a missing board, a chipped stone, a sagging rail, a broken top on the tower. At most one or two such stories per asset.
- Redbrook is lived-in and kept: paint weathered, not peeling off; the watchtower is a ruin: broken crown, stones fallen at the foot, moss.

## Forbidden
- Perfect regularity: identical boards, dead-straight ridges, mirrored stones, identical spokes in tone.
- Noise for noise's sake: random vertex colour speckle, per-vertex jitter inside a flat face, bumps nobody asked for.
- Tiny detail that shimmers: anything under 2 cm wide seen beyond 10 m (fine rails, thin ropes, stitching); slivers (PIPELINE.md, LODs).
- Baked shadow or AO in COLOR_0; black or white albedo; saturated colours outside the palette (Mara's scarf red is the most saturated colour in the game).
- Floating parts, open borders, overlapping coplanar faces (z-fighting); text or letters in geometry (a sign's board is plain, its "writing" is dark strokes of a darker paint, or nothing).

## Do (a modeller checks its work against this list)
1. Read PIPELINE.md and the asset's BRIEF.md; build with `lib` (props.py, mara.py are the models to imitate).
2. Block out the dominant mass at the briefed size first; check it beside the capsule preview.
3. Chunky parts, chamfered, jittered per part, tone varied per part, bases darker, edges worn lighter.
4. Only the shared material names; palette colours from this file.
5. Origin, front (+X) and node names as the brief says; sockets as empties `socket_<what>`.
6. Close every part; every part touches the ground through others.
7. `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/<asset>` ends `CHECK OK`.
8. Look at every preview (3/4, front, side, top, capsule) with the Read tool and fix what reads wrong.

## Do not
1. Model what is under 2 cm wide on anything but a hero prop or a face.
2. Use a material for what another is named for (no `rock` masonry, no `wood` for bark).
3. Paint light, shadow or AO into the vertex colour.
4. Go over the class budget, or spend triangles on faces nobody sees (the underside of a roof that is closed, the inside of a closed building).
5. Leave a part straight, flat-toned and identical to its neighbour.
6. Edit lib.py, build.py, records under `content/`, another asset's folder, or run git.

## ID ranges for the art team's records
- `content/defs/art_meshes.rec`: meshes **#9100 to #91ff**; `art_collision.rec`: collision **#9200 to #92ff**; `art_entities.rec`: definitions **#9300 to #93ff**; `art_materials.rec`: materials **#9a00 to #9aff**; `content/cells/art_review.rec`: placements **#9400 to #94ff**. Asset records (engine/trials/asset_check/assets.rec): **#a080 to #a0bf**. Why: #9000 to #9fff is used by nothing (content/world.rec lists game #1 to #6fff, terrain #7000 to #7fff, roads #8000 to #80ff); one block per record kind, as the game's #11xx / #12xx / #13xx.
- Names: `mesh_<model>`, `col_<model>`, definitions `fixture_<model>`, `prop_<model>`, `npc_<model>`; placements `art_<model>`.
