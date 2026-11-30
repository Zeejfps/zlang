# UI style guide: The Lost Lantern

The look of the HUD's frames, type and colour. Sits beside the 3D art's [STYLE.md](../STYLE.md). The pictures are made by `make_art.py` (the drawing kit is `uiart.py`); the contract the programmers read is `engine/slice/content/ui/frames.txt`, written by the same script. Previews: `preview.py` (out: `engine/slice/out/ui_art/`).

## The idea
- **A warden's kit by lamplight.** Panels are smoked timber, nearly black, with a thin brass band round the edge. Their corners are bolted brass plates, and in each corner a small amber diamond stands for the lantern's flame. Notices are the same band without the plates. The one celebration, "Quest complete", is a brass-trimmed plaque on a red-ochre ribbon: Redbrook's paint colour.
- **Readability over the bright valley comes first.** Sand, pale cliff and sky fill most of the frame. Panels are dark enough (82 % fill) for body text to reach 10.6:1 on the brightest sand, and the toast (76 %) reaches 9:1. Dim text reaches 5.8:1 in a panel. The frame is a thin band, so the only ornament (the corner plates) sits where no text goes.
- **Chunky, warm, a little worn.** It is the same world as the models: bevel-lit metal (one light, top left), ink rims round every part so it reads on any background, and no glossy gradients, glass or neon.

## Palette (sRGB)
| role | hex | where |
|---|---|---|
| text | `#F2EADB` | body text, choice text, labels on the world |
| dim text | `#B9AE9A` | empty states ("Nothing yet"), secondary lines inside a panel |
| world sub-line | `#DED4C2` | the clock under the location (on the world, with shadow) |
| accent (lantern amber) | `#F0B65C` | counts, the "QUEST" label, bullets, the crosshair's target tint |
| title | `#F6C878` | speaker names, quest titles, panel titles, the banner's title |
| panel fill | `#17120E` at 82 % (toast 76 %, banner 90 %) | every panel's centre |
| frame ink | `#140D08` | rims round metal, key-cap outlines, the title's outline |
| brass | `#B4843F`, lit `#EDC57E`, shaded `#5C3F1A` | frame band, corner plates, rivets, rules |
| flame | `#F0B65C` with a `#FFD58A` core | the corner diamonds, divider ends, the hovered choice's bar |
| ribbon (red ochre) | `#8C3324`, lit `#A8472F`, shaded `#5E2017` | the banner only |
| key-cap face | `#EBD6A6`, lip `#A88A57`, glyph `#2B1D12` | key caps |
| shadow | `#0B0806` | drop shadows of frames and text |
- Never pure black or white in a frame; the brightest pixel is the flame core. The crosshair is the exception: its core is white so that the HUD's tint gives the exact colour.

## The pictures (all `texel` 0.5 units: 1 px at 1440 lines, 0.75 px at 1080)
- **panel** (160², borders 56): the dialogue, inventory and quest tracker frame. A 3-texel brass band with ink rims, a faint amber hairline inside it, and the centre darkening slightly towards the band. In each corner: an L plate with pointed arms, a large rivet at the nose, two small rivets and the flame. Edges and centre stretch (they are uniform along their length). *Why:* ornate corners, quiet edges, so a long dialogue line never runs against ornament.
- **toast** (64², borders 20): notices and the interaction prompt. The same band, thinner (2 texels), a brass diamond stud at each corner and a lighter fill. *Why:* it is the same family as the panel, a step down for short messages.
- **banner** (320×160, borders 84 / 78): "Quest complete". The plaque has corner plates, a double rule top and bottom with a flame at each rule's end, and a red-ochre ribbon with swallowtail ends behind it. Drawn at its own height (80 units); its width stretches to the title.
- **choice_normal / _hovered / _pressed** (64×48, borders 14): a dialogue choice's row. Normal is a faint wash and a brass rule under the row, like lines in a ledger. Hovered is an amber wash, a bright brass band, a soft glow and a flame-coloured bar on the left. Pressed is darker and sunk (a shadow along the top inside), with a dimmed band and bar.
- **keycap** (40×44, borders 14 12 14 16): a parchment key with a darker lip below and an ink rim, for `E`, `1`, `Tab`, `Shift`. It stretches across for longer labels and is never taller than its picture.
- **divider** (192×16, a 3-slice, borders 56 0 56 0): a brass rule that stretches. Each end tapers to a tip and carries a flame and a stud.
- **crosshair_dot** (12²), **reticle_tl/tr/bl/br** (16² each): light cores in a dark rim, drawn at their own size. The HUD tints them: white when idle, accent amber on a target. The reticle corners stand 11 units out from the centre.

## Type
- **Body:** Alegreya Sans Medium, 17 units (dialogue), 15 to 16 (quest objective, inventory rows), line height 1.4 × size.
- **Small:** Alegreya Sans Medium, 13 to 14 units: control hints, the clock line.
- **Titles:** Alegreya SC Bold (a distance field): 24 units for speaker names and panel titles, 21 for the quest title, 19 for the location, 30 for the banner's title. Label caps ("QUEST", "QUEST COMPLETE") are Alegreya SC Bold at 12 units in accent.
- **Key caps:** Alegreya Sans Bold, 13 units, glyph `#2B1D12`, centred on the face (not on the lip) by the glyph's own ink bounds. Digits are lining figures: Alegreya's default old-style figures sit low (`1`, `2`) or hang below the line (`3`, `5`, `9`), so a cap centred on the line height looks unbalanced.
- **Effects:** text inside a panel has none, because the panel is its contrast. Text on the world (location, clock, control labels) has a soft shadow: `#0B0806`, offset 1 unit down, blur 0.9 units, strength 1.0. Speaker names and panel titles get the shadow at 0.6. The banner's title has an outline (1 unit, `#0B0806` at 92 %) and an amber glow (`#F0B65C`, radius about 0.15 × size, 20 %). Over the dark plaque a wider or stronger glow mixes into a muddy brown haze (seen in game at 0.22 × size, 35 %). Nothing else glows. The world shadow is soft: a hard offset copy reads as doubled letters on bright ground.

## Spacing (units)
- Screen margin 20. The quest tracker is 300 wide at the top right. The inventory is 300 wide on the left, centred vertically. The dialogue is 860 wide, 20 above the bottom. The toast is centred at 202 (28 % down). The prompt is centred 54 below the crosshair. The control hint's key caps sit 20 above the bottom, 18 between items.
- Content padding is in `frames.txt` (`pad_*`), measured from the picture's outer edge. The outer 3 units of a panel (2 of a toast, 1.5 of a choice) are its soft shadow, so the visible band starts inside the rectangle and two frames placed edge to edge show a 6-unit dark gap between their bands.
- Inside the dialogue: the name, then the line, then the divider (8 units tall, 4 units wider each side than the text), then the choice rows, each 30 tall with 3 between. The choice row is 6 units wider each side than the text column, and its key cap sits at the row's left pad.

## Rules every artist after this keeps
1. Every picture comes from a script here; no painted or downloaded files. The same script gives the same bytes. `frames.txt` is written by `make_art.py`, never by hand.
2. Whatever lies between two border lines is uniform along the stretch direction (shapes there are defined per axis), and nothing that varies comes within 3 texels of a cut. Corner art stays inside its corner.
3. Texel 0.5 units for every frame. Lines are at least 1.5 texels wide (2 or more for anything that must survive 1080), and every metal part has an ink rim.
4. Transparent texels carry the colour of their nearest solid neighbours (`uiart.bleed`), so linear filtering of straight alpha never draws a dark fringe.
5. Text panels keep at least 76 % fill. Body text is never drawn straight onto the world without a shadow. Amber is for accents and titles, never body text.
6. One light, from the top left. No baked scene light, no gradients across a stretched centre, no saturated colour beyond the ribbon's ochre and the flame.
7. Check every change with `preview.py`: look at both sizes, crop into the corners and the text, and look at the contact sheet and the stretch sheets.
