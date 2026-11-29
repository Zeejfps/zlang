# Building-asset workflow (research summary, 2026-11-29)

How studios make a game-ready building like the outpost log cabin, condensed for modelling it in Arcform. [S] = sourced, [C] = common practice, not sourced in this pass.

## Stages, in order
1. **Reference and intent.** Decide how it is used: walk-in interior, first-person close-ups, one hero instance. One unique cabin is a bespoke asset, not a modular kit; kits pay off only for repeated architecture [S: Burgess, GDC 2013 "Skyrim's Modular Approach"].
2. **Blockout (graybox) at real scale.** Untextured boxes that pin the footprint, wall thickness, door, ceiling, roof pitch and pivot before any detail [S: Burgess]. Player metrics first: door ≥ 1.1 × 2.1-2.2 m, walls 0.1-0.3 m (log walls thicker), interior height ~2.5-3 m [S: World of Level Design]. Pivot: ground plane at footprint centre, agreed at blockout [S: Burgess].
3. **Primary forms.** Walls, floor, roof, chimney, door and window openings, on the blockout. Geometry stays inside the agreed footprint/collision [S: Burgess].
4. **Secondary forms.** Log courses, notched corners, log ends, roof trim (fascia, barge boards, ridge cap), chimney cap, door/window frames. Logs: 6-8-sided cylinders, courses alternate between walls by half a log, ends stick past the corner with a cut-end face [C; notching per Wikipedia "log house" S]. Roofs: shingle field plus modelled trim; stylised artists model a few shingle rows/variants for silhouette [S: 80.lv ghost house, Viking house].
5. **Tertiary detail and wear.** Irregularity, chamfers that catch edge highlights, a few unique touches. Repeated detail is noticed before repeated architecture, so vary small things [S: Burgess].
6. **Surface.** Realistic pipelines: tiling textures + trim sheets, bakes only for unique props [S: Frozenbyte]. **Stylised vertex-colour pipelines** (ours): no bakes; edges come from geometry (chamfers), per-piece colour variation, darker end grain and bases, read the asset without textures first [S: Game Developer "textureless 3D", 80.lv low-poly tips, Polycount].
7. **UVs** for detail textures: straight strips / box projection at a consistent texel density [S: Frozenbyte, Ian London].
8. **Collision**: simple boxes per wall section, floor, roof planes; door clear [S].
9. **Quality checks**: scale against a 1.8 m capsule; walk door and interior; no coplanar faces / z-fighting; no floating or intersecting pieces; interior and exterior consistent; geometry inside the footprint [S/C].
10. **Budget/LOD**: stylised hero cabin with interior about 5k-15k triangles [C].

## Sources read
gamedeveloper.com/design/skyrim-s-modular-approach-to-level-design · 80.lv/articles/building-huge-open-worlds-modularity-kits-art-fatigue · ianlondon.github.io/posts/modular-level-kit-geometry · worldofleveldesign.com/categories/ue4/ue4-guide-to-scale-dimensions.php · wiki.frozenbyte.com (Tile Textures and Trimsheets) · 80.lv/articles/how-to-make-cozy-wooden-3d-house-with-blender · 80.lv/articles/stylized-ghost-house-breakdown · 80.lv/articles/breakdown-building-lived-in-stylized-viking-environment-in-3d · 80.lv/articles/tips-on-low-poly-game-environments · gamedeveloper.com/design/making-textureless-3d-work-a-how-to-making-of-guide-
