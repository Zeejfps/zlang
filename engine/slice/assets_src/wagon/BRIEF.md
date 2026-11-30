# Brief: the caravan wagon (`wagon`)

Art director's brief for one modeller. Binding, in this order: this file, [../STYLE.md](../STYLE.md) (the look; its Do and Do-not lists are your checklist), [../PIPELINE.md](../PIPELINE.md) (export, pivots, budgets, geometry, collision, records), [../README.md](../README.md) (lib, materials). Imitate `../props.py` (crate, barrel: planks, bevels, paint) and `../lib.py`'s primitives (`plank`, `box`, `lathe`, `tube`).

## Purpose and where it is seen
- The trader's covered wagon of the caravan that travels the road from the valley's pass to Redbrook. Parked at the outpost, at the crossroads and in Redbrook's square; seen from 3 to 30 m in daylight, walked around, never entered.
- It must read at 50 m as "a covered wagon": a pale hooped canvas over a wooden bed on four big spoked wheels, the tongue out front.

## Shape and dimensions (metres, engine axes: +X forward = the way it rolls, +Y left, Z up)
- **Four wheels**, iron tyres, 10 spokes each (spokes 4 to 5 cm, chamfered or 6-sided), a hub (lathe) and an axle bar through both hubs. Front wheels 0.90 m across, rear 1.10 m. Axles at x = +1.05 (front) and x = −1.05 (rear). Track: wheel centres at y = ±0.78. Wheels touch z = 0.
- **Bed:** a box of boards 3.0 m long (x −1.55 .. +1.45), 1.30 m wide outside (y ±0.65), floor top at z 0.95, sides 0.45 m tall (to 1.40), side boards 3 cm thick with dark battens (`wood_dark`) every 0.7 m; the bed sits on two bolsters over the axles.
- **Canvas cover:** 4 bent hoops (`wood_dark`, 4 cm) from side to side over the bed, crown at z 2.50 to 2.60; the canvas (`cloth`, undyed linen per STYLE.md, 2 to 3 cm thick so it is a closed solid) drapes over them, sagging 4 to 6 cm between hoops, its sides flaring slightly out to the bed's top edge. The front end is open above the bench; the back is gathered into a puckered oval opening, so the load shows. One canvas patch a step darker. Rope ties (`rope`) at the back opening.
- **Load** visible inside: 2 or 3 sacks and a small crate under the canvas, seen through the back opening and over the bench.
- **Driver's bench** across the front at z 1.35 to 1.45, its footboard at 1.0, a brake lever (`iron` + `wood_dark`) at the right side.
- **Tongue:** a pole from the front axle forward, its tip resting on the ground at x ≈ +3.3 (unhitched), with a crossbar (singletree) 0.7 m wide near its tip. It must touch the front axle's assembly and the ground (PIPELINE, Geometry: no floating parts).
- Hanging extras (pick two, no more): a lantern hook with a bucket under the bed at the back, a spare spoke bundle, a water barrel strapped to the side (`barrel.glb`'s look, smaller: 0.35 m across).
- Wear: a darker base on the bed's lowest boards, lighter worn edges on the bench and the tongue's grip, the tyres darker where they meet the ground.

## Budget, materials, nodes
- **Class `vehicle`**, budget 8 000 triangles; aim for 5 000 to 7 000. Spend on the wheels and the canvas silhouette.
- Materials: `wood`, `wood_dark`, `iron`, `cloth`, `rope` (and `leather` if you add a strap). Nothing else.
- **Nodes:** root `wagon` at the origin (base centre between the axles: x = 0, y = 0, z = 0). Each wheel its own node, `wheel_fl`, `wheel_fr`, `wheel_rl`, `wheel_rr` (f/r = front/rear, l = +Y, r = −Y), origin at its hub centre (so a wheel can spin about its local Y). An empty `socket_hitch` at the tongue's tip with extras `{"socket": "hitch"}` (`m.node("socket_hitch", origin=..., empty=True, props={"socket": "hitch"})`).

## Collision intent (static)
- Static scenery: the player walks around it, never on it. Two boxes: the bed with the wheels (about 3.2 × 1.75 × 1.45 at z 0.725) and the canopy (about 3.0 × 1.4 × 1.15 centred at its middle height). The tongue has none (it is low; the player walks over it). Fit the boxes to your model with `m.bounds_vs`.

## Files you write (only these)
- `engine/slice/assets_src/wagon/wagon.py`: `MODELS = {"wagon": wagon}`, the generator, its `bounds_vs` checks, a 3/4 view from the back left that looks into the opening (`m.view`).
- `engine/slice/assets_src/wagon/records.rec`: these three records, with these IDs and names:
  - `mesh #9101 mesh_wagon { model = "wagon.glb" parts = [ ...3 to 6 coarse boxes and cylinders: bed, canopy, wheels... ] }` (the format of content/defs/meshes.rec)
  - `collision #9201 col_wagon { mesh = @mesh_wagon body = "static" shapes = [ ...the two boxes... ] }`
  - `asset #a080 asset_wagon { mesh = @mesh_wagon class = "vehicle" size = (X, Y, Z) }`: the measured size of your model's bounds.
- Comments in the records say what each shape covers.

## Build and self-check
- `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/wagon` (Git Bash, from `G:/Dev/zlang-world`). It must end `CHECK OK wagon`, with no FAIL line.
- Look at every preview it writes in `engine/slice/out/assets/check/wagon/` (3/4, front, side, top, capsule) and fix what reads wrong.

## Acceptance (what the art director checks)
1. `CHECK OK wagon`: budget, scale, ground, origin, degenerate, non_manifold, open, floating, sliver, lod, material, collision, collision_fit, root all PASS; no KNOWN or EXCEPT lines.
2. Front, side, top views: wheels round and upright, spokes evenly spaced but not identical in tone, the canvas reads as cloth over hoops (sag between hoops), not a smooth tube.
3. Beside the capsule: the bed's top edge at the capsule's chest, the canopy's crown well above its head.
4. Tongue on the ground; wheels on z = 0; nothing floats.
5. STYLE.md: chunky, chamfered, toned per board, no baked shadow, palette colours.

## Rules of the house
- Write only inside `engine/slice/assets_src/wagon/`. Never edit lib.py, build.py, other assets, anything under `content/`, `ctxlang/` or engine code. Never run git (no add, commit, stash, checkout, reset, restore).
- Blender 5.2: `"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe"`, run only through `build_assets.sh --check`.
- End with a short report: triangles, bytes, the CHECK line, the collision boxes, what you could not meet and why.
