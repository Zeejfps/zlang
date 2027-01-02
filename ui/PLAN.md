# An immediate-mode GUI framework in ctxlang: architecture and staged plan

Written 2026-11-23 (HEAD `cc3090a8`).
Inputs: `research-ctxlang.md`, `research-zgf.md`, `research-kotor-ui.md` (same scratchpad), plus the
sources they cite where a decision hinged on a claim.

**How to read the evidence marks.**

- **[compiled]**: I compiled and ran a probe with the scratch `CTX_HOME`. The probes are in
  `C:\Users\zeejf\AppData\Local\Temp\claude\613df46367a5c2b2\8a1fe282-b229-4acf-a4f6-415dcf773e73\scratchpad\ctxprobe\`
  (`a1` to `a10` and `spv`; the appendix says what each one shows).
- **[read]**: I read the source myself (not only the report).
- Everything else is design intent. No behaviour of the framework has been run: only the shape of its
  declarations and of code written against them, and that the native libraries can be called.

Nothing in the repository was modified (`git status` is clean), and nothing was installed.

**Decided by the owner.** These are settled and are not among the open decisions:

1. The seam is a limited set of high-level shapes whose purpose is batching: few instance kinds, each
   drawn by its own instanced shader, with textured quads from an atlas as the games path.
2. "Native APIs" are GPU APIs: OpenGL, Vulkan, Metal. Every backend consumes the staged instances.
3. A rectangle has a radius per corner and a border width and colour per side, as ZGF's `DrawRect`.
4. The shaders are ZGF's, ported, not new ones.
5. The core ships no font. The program registers the fonts it wants.
6. Real text is FreeType and HarfBuzz, as `ZGF.Fonts` does it.
7. The library is `ui/` at the top level, namespace `ui`. The SDL host is its own library, and nothing
   under `ui/` adds a `kotor/` directory. A program composes the core and the backend and host it needs.
8. Vulkan was to be the second backend, as a stage. The owner then decided to build OpenGL only ("can we
   just skip vulkan for now and only build opengl?"): stage 14 is excluded from this plan (section 1.2),
   and section 4.4 stays written as the Vulkan backend's specification for when it is taken up, as
   section 4.5 is Metal's. Metal is specified, not staged.
9. Functions, widgets included, have verb names.
10. **The unit is the device pixel, in whole numbers (i32).** Decided after stages 0 to 7 were built in
    fractional logical units, and the code was converted; section 2.0 ("Units") has the rule and its
    reasons, and every later stage is specified on it.
11. **kotor's renderer draws the staged instances itself** (section 8.1). The owner's words: "KOTOR's
    OpenGL backend gains the four ported shaders and the draw loop (about 400 lines, one new entry in
    render's contract). Everything looks the same in KOTOR as on the other backends, and the adapter
    shrinks to a call."
12. **The developer overlay goes into the game**, beside `fxhud` and behind the same option, with
    `fxhud` left in place and untouched, in a commit separate from the adapter (stage 15).

---

## 1. Goals, non-goals, name and location

### 1.1 Goals

1. **A general-purpose immediate-mode GUI library in ctxlang**, for ordinary desktop software (tools,
   editors, applications) as much as for games. The application describes its whole UI every frame,
   widgets return what happened, and there are no retained widget objects or callbacks. The core needs
   std alone.
2. **Rendering behind a seam of a few high-level shapes.** The core emits a list of shapes as plain data
   and never calls a backend. A shared CPU layer stages the list into ZGF's instance kinds (rounded
   rectangle, glyph, image, line), each drawn by one instanced shader ported from ZGF, in batches. A GPU
   backend uploads and draws them: OpenGL, and kotor's renderer with the same shaders; Vulkan and Metal
   are specified, not built.
3. **Real text for applications, glyph tables for games.** A font is either an outline font the program
   loaded (TrueType or OpenType bytes, shaped by HarfBuzz, rasterised by FreeType into the glyph atlas)
   or a glyph table the program built (KOTOR's byte-indexed bitmap fonts).
4. **One layout model for two kinds of UI**: tool and application UI that lays itself out (rows,
   columns, fit, grow), and screens whose every rectangle comes from data (KOTOR's `.gui` files).
5. **Deterministic and testable without a window**: time and input come only from the host, the draw
   list dumps to text for golden files, widgets are addressable by name, and screenshots come from a real
   backend rendering offscreen.
6. **Enough for the KOTOR UI to be rebuilt on it**, shown by one existing screen drawn through the
   framework and compared with the current renderer, and by a developer overlay in the game.

### 1.2 Non-goals, each with its reason

| Left out | Why |
|---|---|
| Rewriting the KOTOR screens | The owner put it outside this plan; one screen is proved (stage 16). |
| Backends on 2D drawing APIs (Direct2D, CoreGraphics) | The owner's "native APIs" are GPU APIs. |
| A Metal backend | It cannot be built or run on this Windows machine. Section 4.5 specifies it from ZGF's Metal backend. |
| A Vulkan backend (stage 14) | The owner's decision: OpenGL only. The Khronos validation layer is not installed on this machine, and a Vulkan backend written without it is wrong in ways that show only on another driver; and nothing consumes a second backend yet. Section 4.4 and stage 14 stay written as its specification for when it is taken up, as section 4.5 is Metal's. |
| Popups, tooltips or dialogs as separate OS windows | A game's UI lives in one surface, and separate windows need a windowing seam on every platform that is larger than the render seam. Popups are a top layer of the one surface. Floating dock windows are OS windows (section 12.5 and 12.6); nothing else is. |
| A font rasteriser or shaper written in ctxlang | FreeType and HarfBuzz do both, and ZGF uses them. |
| Bidirectional reordering (ZGF's `Bidi.cs`) | No program in this plan shows right-to-left text. A line that is wholly right-to-left still shapes correctly, because HarfBuzz orders the run; a line that mixes directions is not reordered. The port would be `Bidi.cs` (371 lines) and `ShapeBidi` in the font package, plus caret mapping in the text field. |
| Finding system fonts and fallbacks automatically (ZGF's `SystemFallbackFonts`) | The owner's rule is that the program loads the fonts it wants. The program registers its fallback fonts the same way, in the order to try them. |
| Synthetic bold | No widget asks for it. Bold is a bold face the program registers. An italic one may be the upright drawn slanted, where a monospace family has none (`add_slanted_face_file`: section 2.7, "Cells"). (OpenType features are selected per font: section 2.7, "Features".) |
| Inline display of an IME composition | Committed text arrives and the OS candidate window is placed at the caret. Drawing the composition inside the field is a second editing path (its own caret and underline) with no program here that needs it. |
| A web view, and HTML laid out as a page | No consumer needs a browser. Markdown, which zultree's transcript shows, is section 12.14 (ui/markdown over the md package), its code coloured by section 12.15 (ui/code over the syntax package); the HTML in it shows as text, and rich text is its runs of styled text broken as one (`ui::text::wrap_runs`). (Docking is section 12.4, selectable text 12.12, the multi-line editor 12.13.) |
| Blur shadows (ZGF's `DrawBoxShadow`) | A fifth instance kind: one more pipeline, instance buffer and upload in each GPU backend, one more kind for the batcher to interleave under every popup, and nothing kotor's renderer could draw. Popups and dialogs are set off by a border and a scrim. ZGF's shadow shader exists to port if the owner wants it. |
| Curves, dashes and line gradients | The ported line shader can draw them, but no widget does, so the seam does not expose them. |
| Gamepad and touch devices | kotor has no gamepad input path [read: only an init constant]. Navigation is already device-neutral (keys and designer links, section 2.5), so a device is a host mapping onto existing events. |
| Painter hooks in the theme (ZGF's `ButtonPainter`) | The way to replace a look is to write a widget over the public primitives. The KOTOR widget set is exactly that. |
| Growing buffers | Fixed capacities are what make every widget call infallible (section 2.10). Overflow is counted and reported. |
| Accessibility bridges (UI Automation, NSAccessibility) | The node list (section 2.5) holds what a bridge would need, but nothing consumes one. |
| Dragging out of a window (files or pictures to another program), and a dropped file's place while it is dragged | Section 12.16 takes files and pictures in. SDL2 tells a window of files only when they are let go (no place while dragged), so drop targets cannot follow the pointer during the drag on any platform the SDL host runs on; going past SDL to each OS's drag protocol (OLE's IDropTarget, NSDraggingDestination, XDND) is a host of its own three times over. Nothing here drags out. |
| Notifications that act, or that start the program | Section 12.17 shows a notification and reports its click while the program runs. Buttons on one and a reply typed into one are a second input path per OS (Windows' toast actions and their arguments, macOS's categories, the Linux server's actions as buttons) with nothing here to answer them: zultree's approvals are answered in its window (M4). A click after the program ended would need it registered to be started (a COM server on Windows, a .desktop file on Linux); the host takes its notifications back as it closes instead, where the OS lets it. |
| Animated pictures | A GIF's or a WebP's first frame is shown (section 12.16): nothing here plays them (zultree sends a GIF's file as it is, its frames and all). |
| Spring and tween animation | `ui::animate` (a rate towards a target) covers tooltips, slides and fades. |

### 1.3 Name and location

A top-level directory `ui/`, namespace `ui` (decided).

- `ui` is unused by std and by kotor [read: no `namespace ui` anywhere in `kotor/` or `ctxlang/`]. The
  sketches compile beside `kotor/lib/base` and `kotor/lib/platform` [compiled, a5].
- A context field named `ui` and the namespace `ui` coexist: `fn f { mut ui: ui::Ui }` with
  `ui::add_button{ &ui, .. }` [compiled, a4].
- Library namespaces: `ui_stage`, `ui_fonts`, `ui_gl`, `ui_sdl`, `ui_rec`, `ui_test`, and `ui_vk` in
  the Vulkan specification (section 4.4). On the
  kotor side: `ui_kotor` (adapter) and `kui` (the KOTOR widget set).

---

## 2. Architecture

### 2.0 Units, and the six tensions, decided

**Units (owner's decision): the core works in whole device pixels.**

The first seven stages were built with every coordinate an `f32` in logical units: layout was not
rounded, and emit put each edge on the device grid with `floor(v * scale + 0.5) / scale`, derived sizes
from the snapped edges, and divided back to logical units, which the staged level multiplied up again.
The owner's words on what that cost: "we sometimes have issues with coordinates and things snapping, I
think the conventional wisdom says to keep everything in pixel coordinates? And only use floating points
in some places?" What it cost, concretely:

- A widget's size depended on its position: 10.5 units wide was 11 pixels at x 0 and 10 at x 0.5, so a
  size wobbled while its element scrolled or slid.
- The divide and the later multiply are not exact in `f32`, so "is this edge on the grid" needed a
  tolerance, and the staged level's batching bounds asked exactly that question.
- At a fractional scale borders, gaps and paddings landed between pixels: one side of a box a pixel
  thicker than the opposite one.
- A fractional text width centred in a fractional box moved by a pixel from frame to frame.

The rule that replaces it (Dear ImGui's: positions and sizes are whole pixels at layout, and style
metrics are scaled once):

1. **The unit is the device pixel.** Element rectangles, clips, hit regions, host slots, node rectangles
   and the draw list's rectangle, image and text positions and text sizes are `i32`. Nothing is snapped
   when the frame is emitted and nothing is converted back to logical units anywhere. Ints and floats
   never mix implicitly in ctxlang, so a fractional value reaching layout is a compile error: that is
   the point of `i32` over whole-valued `f32`.
2. **One scale, applied at the input edge.** The host passes the surface's size in pixels and one scale
   (device pixels a logical unit) in `FrameInfo`. What an application declares (theme metrics, `Box`
   sizes, padding, gap, fixed sizes, placed offsets, font sizes, border widths, radii) is written in
   logical units (`f32`) and becomes pixels once, when its element is recorded:

   | What | Rule | Function |
   |---|---|---|
   | a length (size, `min`, `max`, padding, gap, border width, hit outset) | the nearest pixel, a half away from zero, and never 0 unless it is 0: a border of 1 unit is 1 pixel at scales 1 and 1.25 and 2 at 1.5, 1.75 and 2 | `ui::to_pixels{ ui, length } -> i32` |
   | a position (a placed offset) | the nearest pixel, a half up: `floor(v * scale + 0.5)`, which is kotor's `snap`; it may be 0 | `ui::to_pixel_position{ ui, position } -> i32` |
   | a font size | a whole pixel size (the nearest), at least 1: 13 units is 13, 16, 20, 23 and 26 pixels at scales 1, 1.25, 1.5, 1.75 and 2 | `ui::to_font_size{ ui, size } -> i32` |
   | a corner radius, a line's width and end points | scaled, not rounded | `ui::to_pixels_f32{ ui, length } -> f32` |

   A size never depends on a position: the two are converted separately, and the layout works out every
   size before any position.
3. **Declarations are logical, drawing is pixels.** `Box`, `Size`, `Place`, `Insets`, `TextStyle` and
   the theme are logical units. The `paint_*` calls, `ui::draw`, and everything the core answers with
   (`get_rect`, `measure_text`, the pointer, `Interaction.drag_x`, a node's rectangle) are device
   pixels, and only pixels: a widget converts a theme length it paints with by `ui::to_pixels` itself.
   One rule, no second set of paint calls.
4. **Exact pixel placement is first-class.** `ui::place_pixels{ rect }` puts an element on exactly the
   `i32` rectangle given, beside the logical `ui::place`, and `ui::fix_pixels{ size }` is a size in
   pixels. KOTOR's widget set applies the original game's own per-edge snap to its `.gui` design
   coordinates and hands the resulting pixels over (section 3.2).
5. **Integer layout.** Section 2.4: grow shares spare room in whole pixels with the pixels left over
   going one each to the first children; `take` and anchors round down; centring rounds down; `min` and
   `max` hold in pixels.
6. **Text.** A text's size is a whole number of pixels, converted once at record like any other
   length; there is no fractional text size anywhere. A measured width, a line's height and ascent, and
   a caret offset are whole pixels; a line starts on a pixel, and so does every glyph; inside a run the
   pen moves by fractional advances (section 2.7).
7. **What stays `f32`**, because it really is fractional: a line's end points and width, corner radii,
   rotation angles, opacity, colour maths, `animate` values, scroll velocity (an applied scroll offset is
   `i32`), slider-like values in `Values`, uv coordinates, the advances and the pen inside a text run,
   the staged instances (GPU data, built from the `i32` values exactly) and `dt`. Border widths are
   `i32` a side.
8. **Pointer input is device pixels.** The host converts its window system's coordinates (`ui_sdl`
   does); the scripted test driver speaks pixels.
9. **The draw list carries the surface's size in pixels and no scale.** Nothing downstream of the core
   needs the scale: the staged level's canvas is the surface, one unit a pixel, so its flip to y up and
   its batching bounds are exact.

**1. The seam level (owner's decision): a limited set of high-level shapes, staged into ZGF's instance
kinds and drawn by ZGF's shaders.**

*How ZGF's canvases are implemented* [read: `ZGF.Gui/ICanvas.cs`, `ZGF.Gui/RenderedCanvasBase.cs`,
`ZGF.Gui.OpenGL/OpenGlRenderedCanvas.cs` and all of its `canvas_rect`, `canvas_glyph`, `canvas_image`
and `canvas_shape` shaders, `ZGF.Gui.Metal/MetalRenderedCanvas.cs`]:

- `ICanvas` is the shape level: nine draw calls plus clip, opacity and transform stacks.
- `RenderedCanvasBase` is a shared CPU layer. Each draw call is *staged* as one of five plain instance
  structs (`RectInstance`, `GlyphInstance`, `ImageInstance`, `ShadowInstance`, `ShapeInstance`). Opacity
  is multiplied into the colours, edges are snapped to device pixels, and every instance carries an
  index into a per-frame table of at most 256 clips, interned by a linear scan. A clip is a rectangle
  and, optionally, one rounded rectangle.
- `BuildBatches` walks the instances in paint order and appends each to the most recent draw call of its
  own kind (and texture, for images) that it can reach without passing a draw call of another kind whose
  bounds it overlaps. The result paints the same picture as strict order with far fewer draw calls.
- A frame whose staged bytes equal the last frame's skips sorting, uploading and batching.
- A backend only uploads the instance arrays and the clip table and issues the draw calls: one program
  and one vertex array per kind, a unit quad drawn instanced from a base instance, the texture bound per
  image draw. The clip table is a uniform block tested per fragment, so there is no scissor and a clip
  never breaks a batch. The Metal backend is the same with pipelines in place of programs.

The plan keeps that structure, ports the shaders, and cuts the set where a cut has a reason of its own:

| ZGF | Here | Why |
|---|---|---|
| `DrawRect` (radius per corner, border size and colour per side) | **kept as it is**: `rect` | The shader-drawn primitive, with the shader ported unchanged. |
| `DrawCircle` (disc, ring) | **a case of `rect`** | A square with every radius `w / 2`, with or without a border. It then batches with the other rectangles. |
| `DrawLine` | **kept**: `line` with a width, a colour and a cap | ZGF's rectangle shader has no turn, and it is ported unchanged, so a line cannot be a turned rectangle. The stock widgets' marks (check, arrows, cross) are drawn as lines when the program has no icon font (section 12.8); with one they are text. Drawn by ZGF's `canvas_shape` shader. |
| `DrawImage` (string id, aspect fit, corner radius, rotation) | **kept**: `image` with an explicit rectangle, a UV region, tint, rotation and corner radius, plus exact quarter turns and a blend | The games primitive. Aspect fit belongs to layout. Images are numbers, not strings. |
| `DrawText` (shaped) | **kept**: `text`, one run | Staged to one glyph instance per glyph from the atlas, as ZGF does. |
| `DrawGlyphRun` (monospace grid) | dropped | A terminal's primitive; no widget here needs it. |
| `DrawBoxShadow` | dropped | A fifth instance kind: a pipeline, an instance buffer and an upload path in each GPU backend, one more kind for the batcher to interleave, and nothing kotor's renderer could draw. |
| `DrawBezier`, `DrawCubicBezier`, dashes | `curve` (section 12.21) | A stroke of four points with a cap and dashes, one shape of this package's own (type 4). ZGF's quadratic always has round ends, and two of them for an S overlap at the join; its shader code stays, unused. |
| line gradients | not exposed | The code comes with the ported shape shader, but no widget draws them. |
| `PushClip` as a table index, with the rounded clip | **both kept** | The ported shaders already test both in every kind; the rounded clip costs two more rows in the uniform block. ZGF's rule is kept too: one rounded level at a time. |
| `PushOpacity` | **kept in the core** | Baked into colours at emit, as ZGF bakes it at staging. |
| `PushTranslation`, `PushScale` | dropped as stacks; an element's `Box.transform` (section 11.2) moves and scales a subtree at emit, onto whole-pixel rectangles | The core has no transform stack. The shaders' edge-fading path for off-grid edges stays in the port, but nothing the core draws triggers it: rectangles, image shapes and every glyph of a glyph table (KOTOR's fonts included) are whole pixels, and the path is for unrotated quads only. |
| Z index and sort | dropped | The core emits in paint order, layer by layer. |
| Overlap-aware batching, idle-frame skip | **kept** | The point of the level. |
| Five instance kinds | **four** | `RectInstance`, `GlyphInstance`, `ImageInstance`, `ShapeInstance`, each with ZGF's fields in the order its shader reads them. |
| Y-up canvas space | **kept below the seam only** | The staged instances are in ZGF's canvas space so the shaders port unchanged. The shape list and everything above it are y-down; `stage` flips once. |
| Images by string id, silent clip overflow | dropped | Images are numbers; a full clip table drops the shape and counts it. |

*Glyph and image stay separate kinds*, as in ZGF, because their shaders differ in ways that matter: the
glyph shader reads one channel of coverage from the one glyph atlas and takes its colour from the
instance; the image shader reads RGBA from any texture, clamps to its region, and rounds corners. One
merged kind would be a new shader, which the owner ruled out.

*The games path is the image kind as ZGF has it.* `ImageInstance` already carries what kotor's
`render::Quad` does: rectangle, UV region, tint, rotation about the centre [read: `render.ctx:529`,
`canvas_image.vert.glsl`]. Two things are added, neither in the shader:

- **Additive blend** is a field of the draw, not of the instance. The backend sets the blend state per
  draw, and blend joins the batching key.
- **Quarter turns** are exact at the seam (`quarter`) and become `i_rotation` with a transposed
  rectangle when staged.
- An atlas region crosses the seam as an image number and a UV rectangle, which the `image` shape
  already carries. `ui::Region{ image, uv, width, height }` is the value a sprite or atlas entry is held
  as. kotor's rotated-corner, segmented-edge borders are runs of such images (sketch, section 3.2).
- A UI drawn from one atlas is one draw. A UI drawn from many small textures, as kotor's art is today,
  batches per texture, as kotor's `draw_ui` does now.

*Why the shape list is still what the core emits*, now that no backend draws it directly:

- It is the core's output in the UI's own terms: y down, whole device pixels, text as runs of bytes, a
  rectangle's look as one value. The core therefore needs no atlas, no rasteriser and no font library,
  and stays std-only.
- Golden files of layout and widgets are dumps of this list. They are readable (`text ... "Add"`) and
  stable. A dump of glyph instances would change whenever atlas packing or a font version changed.
- Staging holds state the core must not: the atlas, the glyph cache, the batcher. A program may also
  stage a list that no `Ui` made (kotor's minimap pass).
- It is ZGF's `ICanvas` level, as data instead of an interface, which ctxlang does not have.

**2. Backend selection: the program composes at build time; the core has no backend at all.** Because
the seam is data, the core never dispatches. A program's `build.ctx` adds the core, the widgets, the
staged level, one GPU backend, and the host it needs (section 2.1). Each frame it stages the draw list
and hands the result to the backend's `render`.

- Backends and hosts keep their own namespaces instead of kotor's one shared `gpu` namespace, so two
  can be in one program: the recorder beside OpenGL in the screenshot tests.
- Each backend has a contract file in kotor's manner that pins its function shapes [compiled, a4
  `ui_shapes::check`].
- The single runtime hook is the font provider for outline fonts: a struct of three `fn` values and an
  opaque state pointer, not generic [compiled, a1, a4, a10]. A program that uses only glyph tables has
  no hook at all.

**3. Layout: record, solve, emit (ZGF and Clay), with explicit placement as a first-class sizing mode.**
An element is either in its parent's flow or *placed*: out of flow, at an anchor fraction of the parent
plus an offset, with its own size.

- KOTOR's screens are placed elements throughout: a panel is placed at the centre of the screen, a
  control at its file rectangle inside the panel, each on the pixels kui worked out for it
  (`ui::place_pixels`). The HUD's thirds rule is anchor 0, 0.5 or 1.
- Tool UI uses flow (fit, grow, fixed, part of the parent). Both kinds mix freely in one tree.
- A cursor layout (Dear ImGui) cannot centre, right-align, or draw a background behind content of
  unknown size without a second pass, which is why it was not chosen.
- Interaction is answered from the previous frame's emitted rectangles by id, as ZGF does [read:
  `Ui.cs:455`]. On a static KOTOR screen last frame's rectangles are this frame's.

**4. KOTOR's needs without KOTOR in the framework.** Each need is met by a general feature, and the
KOTOR part lives in kotor:

| KOTOR need | General feature in `ui` | KOTOR part (in `kotor/lib/kui`) |
|---|---|---|
| Rotated-corner, segmented-edge borders | the `image` shape with a UV region, tint, exact quarter turns, free angle, additive blend; rectangles in whole device pixels, and placement and painting that take pixels as given (`ui::place_pixels`, `ui::paint_image`) | `kui::paint_border` works out each piece's pixels with the original's snap and emits the pieces (sketch, section 3.2) |
| 3D views inside the UI z-order | `ui::add_host_slot`: a `host` shape that ends a UI pass | the screen adds its view after the pass that ends at the slot, then the next pass (section 8.1) |
| Controls addressable by tag | names of id scopes are kept; `ui::find_node{ path }` | TAG is the id name |
| Hover is focus | `PressOpts.focus_on_hover` | kui widgets set it |
| Designer navigation links | `ui::set_links{ id, links }` | from `MOVETO` |
| cp1252 text in byte-indexed fonts | a glyph-table font with `Encoding::bytes` | kotor's fonts register as glyph tables on their own textures |
| Exact wrap and metric rules | `ui::paint_text` draws one run where it is told | kui keeps the original's layout rules and paints line by line |

**5. Language constraints.** All of these are in the compiled sketches unless marked.

- One widget call per statement: the API is statements by design, and containers return a `Scope`
  token closed by `ui::end` (with `defer` where a function returns early) [compiled, a1].
- No default arguments: every widget takes `opts: ui::Opts`, a struct whose fields all have defaults,
  and a call's trailing `..` fills `ui` and `opts` from the caller's own names, so a call is as short as
  `ui::add_label{ text = "Settings", .. }` [compiled, a4 `show_settings`].
- "Unset" versus zero: option fields are optionals with `null` defaults (`padding: ?Insets = null`),
  merged with `ifnull` [compiled, a1].
- Label text is copied into the frame's text arena at the call, because the escape check does not catch
  a stack slice stored through a call.
- Number formatting is the language's: `@fmt(&ui, "{:.1} %", v)` writes into the frame arena through the
  Ui's `#write` functions, which take every format spec (`fmt::Int`, `F32`, `Text`, ...) [compiled: prints
  `Volume 37.5 %`].
- libm is std's `std::math`, which the core names `libm` (`use std::math as libm`): a `use std::math`
  would collide with kotor's own `math` in a kotor build.
- `add_sources` is recursive: core, each backend, samples and tests are sibling directories.
- Per-widget state without a GC: plain values in a fixed table keyed by id (section 2.3).
- A block `{ ... }` is a statement of its own (spec section 11, rule 4): a scope whose locals and
  deferred bodies end at its `}`. A container's content can be grouped in one under its `begin`, or
  in its own function when it needs an early `return`. (The probes, a1, predate this: there a bare
  block was rejected.)
- Two libraries in one program may bind the same C symbol, each under its own capability and with its
  own opaque types [compiled, a9], so `ui/sdl`'s SDL binding and kotor's can coexist.

**6. Testing.** The tests' font is a glyph table built in code, every cell 8 by 16, so metrics are fixed
and no font file is committed (section 6.1). The recorder dumps a draw list as text for golden files;
names give stable identity for scripted input; screenshots come from the OpenGL backend with a hidden
window, the way kotor's tools do.

### 2.1 Packages and dependencies

Every row is a directory; `add_sources` takes exactly the ones a program needs.

```
ui/core      namespace ui         values, draw list, font table and text, ids, state, tree, layout,
                                  emit, input, interaction, focus, layers, scrolling    needs: std
ui/widgets   namespace ui         the stock widgets, their marks, the theme             needs: core
ui/stage     namespace ui_stage   draw list -> four instance kinds, clip table, batched draws,
                                  passes, the glyph atlas and glyph cache               needs: core
ui/fonts     namespace ui_fonts   outline fonts: FreeType rasterises, HarfBuzz shapes   needs: core;
                                                                                        links freetype, harfbuzz
ui/shaders   (GLSL, no ctxlang)   ZGF's four shader pairs, one source for OpenGL and (as SPIR-V) Vulkan
ui/gl        namespace ui_gl      OpenGL 4.1 core backend                               needs: core, stage
ui/gl/glsl   namespace ui_gl      the shaders' text (generated), in a directory of its own so kotor's
                                  renderer adds it without the backend's device       needs: nothing
ui/vulkan    namespace ui_vk      Vulkan backend: specified, not built (section 4.4)    needs: core, stage;
                                                                                        links vulkan-1
ui/sdl       namespace ui_sdl     the SDL2 host: its own SDL binding, a window with a GL context (a
                                  Vulkan surface: section 4.4), events -> ui::Event,
                                  requests -> SDL                                       needs: core; links SDL2
ui/record    namespace ui_rec     draw list, staged draws and node list as text         needs: core, stage
ui/test      namespace ui_test    scripted driver and its script reader, the test font
                                  (the samples add it too)                             needs: core, record
ui/tests/support  namespace ui_check  what the `#test` fns share and no program adds:
                                  golden compare, a test's heap, leaving out what the
                                  machine lacks                                         needs: core
ui/markdown  namespace ui_md      markdown laid out and drawn (section 12.14)          needs: core, widgets, md/core
md/core      namespace md         (outside ui/) markdown read into a tree, no UI        needs: std
ui/code      namespace ui_code    code coloured: syntax/'s kinds as the theme's code
                                  roles, ui_md's colouring hook (section 12.15)         needs: core, widgets, syntax/core
syntax/core  namespace syntax     (outside ui/) lexers: code into spans of token kinds,
                                  a text's spans kept line by line, no UI               needs: std
ui/picture   namespace ui_pic     a program's pictures shown: thumbnails and the view,
                                  each a texture of the pixels averaged to its size
                                  (section 12.16)                                       needs: core, widgets, image/core
image/core   namespace image      (outside ui/) decoders (PNG through png/, JPEG, GIF,
                                  BMP and DIB, WebP), the scaler, a JPEG writer, no UI  needs: std, png
ui/samples/gallery   namespace gallery   one UI that shows every widget (no main)       needs: core, widgets,
                                                                                        markdown, md/core, code, syntax/core,
                                                                                        picture, image/core, png
ui/samples/demo_gl                       program: the gallery on OpenGL (demo_vulkan: section 4.4)
ui/samples/tasks                         program: a desktop application
ui/tests/<name>                          `#test` packages run by `ctxc test`, one per area (section 6)

kotor/lib/ui_kotor   namespace ui_kotor  staged passes -> render::Frame, fonts, events      needs: core, stage, kotor render
                                         (kotor's lib/render_gl draws the passes with ui/gl/glsl's shaders)
kotor/lib/kui        namespace kui       the KOTOR widget set and .gui replay               needs: core, kotor gui data
```

A program composes what it needs. The OpenGL demo's build program:

```
fn build { mut b: Build } {
    let exe = build::exe{ &b, name = "demo_gl", root = "." }
    build::add_sources{ &b, exe, dir = "../../core" }
    build::add_sources{ &b, exe, dir = "../../widgets" }
    build::add_sources{ &b, exe, dir = "../../stage" }
    build::add_sources{ &b, exe, dir = "../../fonts" }       // only a program that wants outline fonts
    build::add_sources{ &b, exe, dir = "../../gl" }          // the backend it draws with
    build::add_sources{ &b, exe, dir = "../../sdl" }         // the host it runs on
    build::add_sources{ &b, exe, dir = "../gallery" }
    build::link{ &b, exe, lib = "SDL2" }
    build::link{ &b, exe, lib = "freetype" }
    build::link{ &b, exe, lib = "harfbuzz" }
}
```

Rules that keep this true:

- Nothing under `ui/` adds a directory under `kotor/`. `ui/sdl` carries its own SDL binding and
  pictures are written with the repository's root `png` package, which belongs to no project.
  The duplicated SDL binding is what lets `ui/` be used without kotor.
- `ui/core` uses std only, and names std's math `libm`, as kotor has a `math` of its own.
- `ui/widgets` calls only the public primitives of section 3.3, never the core's internals. The core's
  internals sit in nested namespaces (`ui::tree`, `ui::layout`, `ui::emit`), so the check is a grep with
  no matches: `grep -rn "ui::\(tree\|layout\|emit\)::" ui/widgets`.
- A backend never depends on a host: `ui_gl::open` takes a function that looks up GL symbols (and
  `ui_vk::open` would take a surface, section 4.4). The host supplies them.
- kotor's rule 2 (no native library beyond SDL2, OpenGL, libc and libm) is untouched: the game adds the
  core, the widgets, the staged level, `ui/gl/glsl` and its own adapter, never `ui/fonts`, and links
  nothing new. Its tool `kotor/tools/uispike` links FreeType and HarfBuzz to draw the gallery in an
  outline font for its comparison with the library's own picture (stage 15).

### 2.2 Frame lifecycle

```
host                                   core
----                                   ----
ui::push_event{ &ui, event } -> bool   queue it; answer "the UI takes this" from last frame's regions
ui::begin_frame{ &ui, frame }          seal input; pick the hot id from last frame's regions; route the
                                       wheel; advance clocks by frame.dt; empty the frame's buffers
(application records widgets)          each call: answer interaction now, append elements and paints
ui::end_frame{ &ui }                   close open scopes; solve; settle scrolls; place popups; emit the
                                       draw list, hit regions and nodes; move focus; sweep state; fill
                                       the requests
ui_stage::stage{ &staged, list, .. }   shapes -> instances, clip table, batched draws; glyphs into the atlas
backend render{ &dev, staged }         uploads and draws; knows nothing of widgets or fonts
ui::take_requests{ &ui }               host applies cursor, text input, clipboard
```

- The application's code runs exactly once per frame.
- A widget is interactive from its second frame, and geometry queries (`ui::get_rect`) return the
  previous frame's rectangles. After `end_frame` the current rectangles are in the draw list, which is
  how a host places a 3D view in the same frame (host slots carry their solved rectangle).
- `push_event` answers per event, which is kotor's contract (`gui::handle_event -> bool`): a pointer
  event is taken when the pointer is over a hit region, a widget holds the pointer, or a modal layer is
  up; a key or text event when a text field has focus or a layer takes keys.

### 2.3 Identity and state

- `type Id = distinct u64`: FNV-1a 64 of (enclosing scope's id, name bytes). Deterministic across runs,
  unlike ZGF's `HashCode.Combine`. Id 0 means anonymous: not hit-testable, not addressable.
- A widget's id name is its label unless `opts.id` is set. `ui::push_id{ name }` and
  `ui::push_key{ key: u64 }` open id scopes (a list row pushes its index or the item's own key).
- The names of open scopes are kept in the frame's text arena, so every identified element has a path
  (`optgameplay/BTN_BACK`, `items/#3/done`). That path is the stable identity for tests and scripts.
- Two elements with one id in a frame are counted in `ui.stats.duplicate_ids` and listed in the
  problems (section 2.11).
- **Application state stays in the application**, passed as `mut` fields: `value = &app.volume`,
  `text = &app.draft`, `open = &app.open`.
- **Widget state** (scroll offset, caret and selection, window position and size, tree node open,
  animation value) is plain data in a fixed table keyed by id:

```
struct Values { f: [6]f32, i: [2]i64 }                     // zero when new
fn load_state { mut ui: Ui, id: Id } -> Values
fn store_state { mut ui: Ui, id: Id, values: Values }
fn keep_state { mut ui: Ui, id: Id }                       // pin while its widget is not recorded (a hidden tab)
fn animate { mut ui: Ui, id: Id, target: f32, rate: f32 } -> f32
```

- State is copied in and out, so nothing holds a pointer into the table and nothing needs a destructor.
  An entry not asked for within `config.state_ttl` frames (default 600) is freed by a sweep every 64
  frames unless pinned.
- Variable-size state exists in one place only: the undo history of the focused text field, a single
  16 KiB ring in the `Ui`, emptied when focus moves. One field is edited at a time, so one ring is
  enough.

### 2.4 Layout

**Record.** Elements go into a flat array in pre-order, linked by indices (`parent`, `first_child`,
`last_child`, `next`), as ZGF's `LayoutTree` does [read: 929 lines of C#]. Paint items
(`ui::paint_rect` and friends) are leaf elements that take no part in layout, so emission is simply
pre-order and a widget chooses what draws over what by the order of its calls.

**Declaration.** `ui::Box` (section 3.3) carries the layout inputs, in logical units; an unset field
takes the widget's default. Every length of a box becomes whole pixels when its element is recorded
(section 2.0, "Units"), and the tree holds pixels only.

| Sizing | Meaning |
|---|---|
| `ui::FIT` | The content's size, clamped to `min..max`. |
| `ui::GROW` | Starts at content size and shares the parent's spare room along the main axis; fills the parent on the cross axis. When the parent is short, grow children shrink towards `min` first. |
| `ui::fix{ size }` | Exactly that size, in logical units. `ui::fix_pixels{ size }` is exactly that many pixels. |
| `ui::take{ part }` | That fraction of the parent's inner size (minus gaps on the main axis), rounded down. |

Plus `padding`, `gap`, `align_x`, `align_y` (start, center, end) for children, `clip`, `opacity`, and
`place` for an element out of the flow:
`top-left = parent.xy + floor(parent.wh * (anchor_x, anchor_y)) + (x, y)`, with the offset rounded to
the nearest pixel. `ui::place{ x, y, w, h }` is the explicit rectangle in logical units, its position
and its size converted separately; `ui::place_pixels{ rect }` is the explicit rectangle in pixels,
taken as it is. A placed element adds nothing to its parent's fitted size.

**Solve**, at `end_frame`, in ZGF's order [read: `LayoutTree.cs:239`], in integer arithmetic on
pixels. Sizes are worked out before any position, so the size of an element never depends on where it
stands.

1. Fit widths, last element to first (children before parents): a leaf's content is its measured text;
   a container's is the sum (main axis) or maximum (cross axis) of its flow children, plus padding and
   gaps.
2. Distribute widths, first to last: resolve `take`, fill cross-axis `grow`, share main-axis spare room
   among grow children equally with each capped at its `max` and the remainder re-shared; when room is
   short, shrink grow children equally towards `min`.
3. Wrap text at the widths now known; ellipsize single-line text marked `Overflow::ellipsis` when it is
   wider than its room at all (both are whole pixels).
4. Fit heights, then distribute heights, the same way.
5. Position, first to last: flow children from the padding edge, offset by the aligned part of the
   spare room (spare never negative), minus the scroll offset; placed children by their anchor.

Where a division leaves a remainder (the rules are the comment at the top of `ui/core/layout.ctx`):

| Where | Rule | Example |
|---|---|---|
| growing | every grow child gets the same whole share of the spare room, and the pixels left over go one each to the first children | 100 pixels among three: 34, 33, 33 |
| a child at its `max` | it stops there, and what it could not take is shared again among the rest, so the children that did not stop all grow by the same amount to the pixel | 101 among a GROW with max 30 and a GROW: 30 and 71 |
| shrinking | every grow child gives the same whole share, and the odd pixels come one each from the last children, so the first are never the smaller ones | three of 40 in 100: 34, 33, 33 |
| `take` | `floor(room * fraction)`, the product made in `f32` so that 0.7 of 100 is 70 | 0.5 of 101: 50 |
| an anchor | `floor(parent size * anchor)` | 0.5 of 101: 50 |
| centring | half the spare room, rounded down: the odd pixel is left after the content | 61 spare: 30 before |
| `min`, `max` | pixels, by the length rule; `min` wins over `max` | |

What a solve leaves for the stages that build on it:

- A box's `content_w` and `content_h` are what its flow children take once every size is final, without
  its padding: their sizes and gaps along its axis, the largest of them across it. A scroll region
  measures its range by them.
- `solve` may run again on the same tree (it starts from what was recorded), and `position` alone is
  enough after only offsets changed (a scroll offset, a layer moved).
- A scroll region needs its size from outside (fixed, `take`, or GROW in a sized parent): fitted, it is
  as large as its content and has nothing to scroll.
- Grow children share the *spare* room, so two that hold different content are not the same width.
- Text is top-aligned in its element; a text's lines are whole line heights apart.

**Emit**, layer by layer (section 2.5), pre-order within a layer:

- Nothing is rounded or converted. The tree is whole pixels, so an element's rectangle goes into the
  draw list as it was solved, and a paint's rectangle and a text's position are moved by their
  element's whole corner. Pieces that meet in layout meet on screen at any scale, because they are the
  same integers. A line's end points are moved the same way and stay fractional.
- An image's rectangle is the one it covers after its quarter turns, which is what kotor's `put_piece`
  takes [read: `draw.ctx:64`].
- A clipping element adds its absolute, already intersected rectangle to the draw list's clip table
  (or finds the equal entry), and every shape under it carries that index. A clipping element with a
  radius also makes its rectangle the entry's rounded rectangle. Elements wholly outside their clip are
  skipped.
- `opacity` multiplies the alpha of every shape in the subtree. No backend is involved.
- Each identified element adds a hit region: its rectangle (grown by `hit_outset`) intersected with the
  clip, in emission order. The topmost region under the pointer is the last one emitted that contains
  it, so "what is drawn on top takes the pointer" is one rule.

**Not in the layout**, each because no widget in the inventory needs it: wrapping of children onto
lines, margins, grid, aspect-ratio sizing, baseline alignment, ZGF's `Shrink` with priorities,
transforms.

### 2.5 Input, focus and navigation

**Events** are the framework's own, backend-neutral (declaration in section 2.8). The host converts
(`ui_sdl::to_event`, `ui_kotor::to_event`) and pushes them between frames. A frame's input is the
events since the last `begin_frame`: pointer position, per-button down, pressed and released, wheel, an
ordered list of key strokes, typed text.

**Hot, active, focus**: the Dear ImGui and ZGF model.

- `hot` is computed once at `begin_frame`: the topmost hit region under the pointer, ignoring regions
  below a modal layer.
- `ui::press{ &ui, id, opts } -> Interaction` is the one behaviour primitive. A left press on the hot
  id makes it `active` (pointer capture). While something is active nothing else is hovered. Release
  gives `clicked` only if the pointer is still over the same id. A widget that is active but not
  recorded for a frame loses capture.
- `Interaction` also reports `entered` (hover began this frame, for a hover sound), `clicks` (multi-click
  count), and `drag_x`, `drag_y` (pointer movement since the press, for sliders, thumbs and splitters).
- `ui::take_wheel{ &ui, id }` gives the wheel to a widget only while the pointer is over it or inside
  it. Two fingers on a Mac's trackpad are a wheel to whatever asks for no more; a canvas asks
  `take_slide` first (pixels to move by, both ways) and `take_pinch` (times to zoom by). `ui::take_key{ &ui, key, mods }` consumes a key stroke so later code does not see it.

**Focus.**

- One focused id. A focusable `press` is a tab stop in recording order. Unconsumed Tab and Shift+Tab
  move focus at `end_frame`. Focus is dropped when its owner is not recorded for a frame.
- **Links**: `ui::set_links{ &ui, id, links }` gives a widget up, down, left and right neighbours by id.
  An unconsumed arrow key moves focus along the focused widget's link. This is KOTOR's `MOVETO`, and any
  application may use it.
- **Hover is focus**: with `PressOpts.focus_on_hover` the hovered widget takes focus. The stock widgets
  use `ui.config.hover_focus` (false by default); kui passes true.
- Highlighting a parent with its focused child (KOTOR's `Obj_Parent`) is kui asking
  `ui::is_focused{ ui, id }` for the child and choosing the lit border itself.

**Layers**, back to front: back overlay, the base tree, windows (by last-focused order), modals,
popups, tooltips, front overlay.

- `ui::begin_overlay{ front }` is a full-surface layer with no hit testing, for raw drawing in the
  surface's pixels: world-attached labels, reticles, fades, a software cursor, a drag ghost.
- A modal layer blocks pointer and keys for everything below it and remembers the focus to restore.
- A popup closes on a press outside it or on Escape, and is placed below or beside its anchor, flipped
  and clamped to the surface.
- Layer content is recorded where the code is but emitted with its layer.

**Nodes: what tests and scripts see.** A widget calls
`ui::describe{ &ui, id, role, label, value, flags }`. At emit each described element becomes a
`ui::Node` with its path and solved rectangle. `ui::find_node{ ui, path }` finds one from the last
frame, by full path or by a suffix that matches exactly one node. kotor's `ui clickctl TAG` and
`ui ctl TAG` become `find_node` plus injected events. The list costs a few kilobytes a frame and is
switched by `config.nodes`.

### 2.6 The render seam

The seam has two faces, as ZGF's does: the **shape list** the core emits, and the **staged instances**
the shared CPU layer makes from it, which every backend draws. The declarations below are the code's
(`ui/core/types.ctx`, `ui/stage/types.ctx`); their first form, in `f32` logical units, was compiled in
the probe [compiled, a4].

#### The shape list

Everything in the list is device pixels. Rectangles, text positions, text sizes and border widths are
whole (`i32`); a line's end points and width, corner radii, angles and uv are `f32`.

```
namespace ui {
    struct Rect { x: i32 = 0, y: i32 = 0, w: i32 = 0, h: i32 = 0 }     // device pixels
    struct Color { r: u8 = 0, g: u8 = 0, b: u8 = 0, a: u8 = 255 }      // sRGB, straight alpha
    struct Uv { u0: f32 = 0.0, v0: f32 = 0.0, u1: f32 = 1.0, v1: f32 = 1.0 }
    struct Span { start: u32 = 0, len: u32 = 0 }                       // bytes of DrawList.text
    struct Image { id: u32 = 0, width: i32 = 0, height: i32 = 0 }      // made by a backend, its size in texels; id 0 is none
    struct Font { index: u16 = 0 }                                     // an index into DrawList.fonts
    enum Blend: u8 { alpha, additive }

    // A rectangle's look, as ZGF's DrawRect has it: a radius for each corner (pixels, may be fractional),
    // a border width (whole pixels) and colour for each side.
    struct Corners { top_left: f32 = 0.0, top_right: f32 = 0.0, bottom_right: f32 = 0.0, bottom_left: f32 = 0.0 }
    struct Sides { top: i32 = 0, right: i32 = 0, bottom: i32 = 0, left: i32 = 0 }
    struct SideColors {
        top: Color = Color{ a = 0, .. }, right: Color = Color{ a = 0, .. },
        bottom: Color = Color{ a = 0, .. }, left: Color = Color{ a = 0, .. },
    }
    struct RectStyle {
        fill: Color = Color{ a = 0, .. },
        radius: Corners = Corners{ .. },
        border: Sides = Sides{ .. },
        border_color: SideColors = SideColors{ .. },
    }
    fn round { radius: f32 } -> Corners               // the same radius at every corner
    fn stroke { width: i32 } -> Sides                 // the same width on every side
    fn color_sides { color: Color } -> SideColors     // the same colour on every side
    enum Cap: u8 { round, butt, square }

    union Cmd {
        rect{ rect: Rect, style: RectStyle, clip: u16 },
        image{ rect: Rect, image: Image, uv: Uv, tint: Color, quarter: u8, angle: f32, radius: Corners, blend: Blend, clip: u16 },
        text{ font: Font, size: i32, x: i32, y: i32, text: Span, color: Color, clip: u16 },
        line{ x0: f32, y0: f32, x1: f32, y1: f32, width: f32, color: Color, cap: Cap, clip: u16 },
        curve{ points: [4]CurvePoint, width: f32, color: Color, cap: Cap, dash: Dash, clip: u16 },      // section 12.21
        host{ slot: u32, rect: Rect },
        cells{ cells: Cells, rect: Rect, first: u32, count: u32, tint: Color, clip: u16 },     // section 2.7, "Cells"
    }
    // A piece of a picture: how a sprite or an atlas entry is named; its size in texels.
    struct Region { image: Image = Image{ .. }, uv: Uv = Uv{ .. }, width: i32 = 0, height: i32 = 0 }
    // What shapes are cut to: a rectangle, and optionally a rounded rectangle as well (radius 0: none).
    struct Clip { rect: Rect = Rect{ .. }, round: Rect = Rect{ .. }, radius: f32 = 0.0 }

    struct DrawList {
        cmds: []mut Cmd, count: u32,          // in paint order: a later shape draws over an earlier one
        text: []mut u8, text_len: u32,        // what the Spans point into
        fonts: []mut FontDef, font_count: u32,
        clips: []mut Clip, clip_count: u32,   // the clip table; clips[0] is the whole surface
        width: i32, height: i32,              // the surface, in device pixels
        dropped: u32,                         // shapes that did not fit
    }
}
```

| Shape | Meaning |
|---|---|
| `rect` | `rect` filled with `fill` (alpha 0: no fill), each corner rounded by its own radius, each side with its own border width and colour, drawn inside the edge. A disc or ring is a square with every radius `w / 2`. |
| `image` | The part `uv` of `image` over `rect`, multiplied by `tint`, corners rounded by `radius`. `uv` (0, 0) is the picture's top left. `rect` is where the picture ends up after `quarter` counterclockwise quarter turns; `angle` (radians, counterclockwise) then turns it about the rectangle's centre. `blend` is alpha or additive. |
| `text` | One line of `text` in `font` at `size` (the line height wanted, a whole number of pixels) with the line box's top left at the pixel (`x`, `y`). Wrapping and alignment are already done. An outline font is shaped and rasterised at `size`; a glyph table is magnified by `size / height` with each glyph put on whole pixels (section 2.7). |
| `line` | A straight segment `width` thick with the given cap, antialiased at any angle. |
| `cells` | A grid of cells: `count` runs of `DrawList.cells` from `first` (section 2.7, "Cells"). |
| `host` | A rectangle the host draws itself, in order: shapes before it are under it, shapes after are over it. |

- **Clips are a table**, as in ZGF: each shape names what it is cut to by index. An entry's rectangle
  is absolute and already the intersection of every enclosing clip. Its rounded rectangle, when it has
  one, is that of the nearest enclosing rounded clip (one rounded level at a time: an inner rounded clip
  replaces it, a plain one keeps it) [read: `RenderedCanvasBase.PushClip`]. Equal entries are shared. A
  full table (256) drops the shape and counts it; it never draws unclipped.
- Coordinates are device pixels, y down, origin top left. The list carries the surface's size and no
  scale: nothing below the core needs one. (ZGF and kotor snap each edge when they draw and derive
  sizes from the snapped edges [read: `RenderedCanvasBase.DrawRect`, `draw.ctx:56`]; here nothing is
  left to snap, and a size does not depend on a position.)
- Filtering and wrap are properties of an image, set when the backend creates it.

The draw list is usable without a `Ui`, for a surface with no widgets (kotor's minimap pass into a
render target):

```
namespace ui { namespace draw {
    fn make(S) { realloc: alloc::Fn(S), mut heap: S, cmds: u32, text: u32, clips: u32, fonts: u32 } -> !DrawList
    fn reset { mut list: DrawList, width: i32, height: i32 }      // the surface, in device pixels
    fn add { mut list: DrawList, cmd: Cmd }
    fn add_clip { mut list: DrawList, clip: Clip } -> ?u16        // the entry's index; null when the table is full
    fn add_rect { mut list: DrawList, rect: Rect, style: RectStyle, clip: u16 }
    fn add_image { mut list: DrawList, rect: Rect, region: Region, tint: Color, quarter: u8, angle: f32, radius: Corners, blend: Blend, clip: u16 }
    fn add_line { mut list: DrawList, x0: f32, y0: f32, x1: f32, y1: f32, width: f32, color: Color, cap: Cap, clip: u16 }
    // add_text, add_host: the same pattern
} }
```

#### The staged instances

Each struct is ZGF's, field for field in the order its shader's attributes read them [read: the four
`canvas_*.vert.glsl` files and the structs at the top of `RenderedCanvasBase.cs`].

```
namespace ui_stage {
    // canvas_rect: i_rect, i_borderRadius (tl, tr, br, bl), i_borderSize (top, right, bottom, left), five colours, i_clipIndex.
    struct RectInstance {
        x: f32, y: f32, w: f32, h: f32,
        radius_tl: f32, radius_tr: f32, radius_br: f32, radius_bl: f32,
        border_top: f32, border_right: f32, border_bottom: f32, border_left: f32,
        fill: u32, color_top: u32, color_right: u32, color_bottom: u32, color_left: u32,
        clip: u32,
    }
    // canvas_glyph: i_rect, i_atlasUV (u, v, w, h), i_color, i_clipIndex, i_rotation; then a distance-field
    // glyph's i_field (field, outline, glow), i_glowOffset, i_outlineColor, i_glowColor, all 0 for coverage (section 2.7).
    struct GlyphInstance {
        x: f32, y: f32, w: f32, h: f32, u: f32, v: f32, uw: f32, vh: f32, color: u32, clip: u32, angle: f32,
        field: f32 = 0.0, outline: f32 = 0.0, glow: f32 = 0.0, glow_x: f32 = 0.0, glow_y: f32 = 0.0, outline_color: u32 = 0, glow_color: u32 = 0,
    }
    // canvas_image: i_rect, i_srcUV (u, v, w, h), i_tint, i_clipIndex, i_rotation, i_cornerRadius (tl, tr, br, bl).
    struct ImageInstance {
        x: f32, y: f32, w: f32, h: f32, u: f32, v: f32, uw: f32, vh: f32, tint: u32, clip: u32, angle: f32,
        radius_tl: f32, radius_tr: f32, radius_br: f32, radius_bl: f32,
    }
    // canvas_shape: i_outerRect, i_shapeData, i_shapeData2, i_halfWidth, i_color, i_shapeType, i_clipIndex, i_color2, i_flags.
    struct ShapeInstance {
        x: f32, y: f32, w: f32, h: f32, data: [4]f32, data2: [4]f32,
        half_width: f32, color: u32, kind: u32, clip: u32, color2: u32, flags: u32,
    }
    const SHAPE_LINE: u32 = 2
    // The clip uniform block's three rows for one entry: (left, bottom, right, top), the rounded rectangle, its radius.
    struct ClipSlot { left: f32, bottom: f32, right: f32, top: f32, round_left: f32, round_bottom: f32, round_right: f32, round_top: f32, radius: f32 }
    enum Kind: u8 { rect, glyph, image, shape }
    struct Draw { kind: Kind, first: u32, count: u32, image: u32, blend: ui::Blend }     // image: for an image draw
    struct Pass { first: u32, count: u32, host: bool, slot: u32, rect: ui::Rect }        // draws up to a host slot
    // One byte of coverage a texel, bottom row first, as ZGF's glyph atlas is.
    struct Atlas { pixels: []mut u8, width: u32, height: u32, version: u32, dirty_x0: u32, dirty_y0: u32, dirty_x1: u32, dirty_y1: u32 }
    struct Staged {
        rects: []mut RectInstance, rect_count: u32,
        glyphs: []mut GlyphInstance, glyph_count: u32,
        images: []mut ImageInstance, image_count: u32,
        shapes: []mut ShapeInstance, shape_count: u32,
        clips: []mut ClipSlot, clip_count: u32,
        draws: []mut Draw, draw_count: u32,
        passes: []mut Pass, pass_count: u32,
        atlas: Atlas,
        width: i32, height: i32,    // the canvas in device pixels: u_canvasMetrics is (width, height, width, height)
        revision: u64,          // changes only when the staged bytes differ from the last frame's
        dropped: u32,
    }
    struct Capacity { rects: u32 = 4096, glyphs: u32 = 16384, images: u32 = 16384, shapes: u32 = 2048, draws: u32 = 1024, passes: u32 = 16, atlas_width: u32 = 2048, atlas_height: u32 = 2048 }
    fn make(S) { realloc: alloc::Fn(S), mut heap: S, cap: Capacity } -> !Staged
    fn stage { mut out: Staged, list: *ui::DrawList, provider: ?ui::TextProvider }
}
```

The default capacities for rectangles, glyphs and shapes are ZGF's (`MaxRects` 4096, `MaxGlyphs` 16384,
`MaxShapes` 2048). Images get 16384 instead of ZGF's 1024, because a KOTOR panel is thousands of image
pieces.

What `stage` does with each shape:

- Everything is flipped into ZGF's canvas space (y up, origin bottom left) as it is written. The canvas
  is the surface, one unit a pixel, so the shaders' "logical" and "device" sizes are the same two
  numbers and the flip of a whole-pixel rectangle is exact: the instances are `f32` (they are GPU data)
  holding whole numbers. Colours are packed as ARGB.
- `rect` becomes one `RectInstance`.
- `image` becomes one `ImageInstance`. A quarter turn becomes part of the rotation, with the rectangle
  transposed about its centre for odd turns. The V of the region is flipped, so backends keep images
  top row first.
- `text` in an outline font is shaped by the provider and becomes one `GlyphInstance` per glyph. A
  glyph not yet in the atlas is rasterised into it by the provider. The glyph cache is keyed as ZGF
  keys it: (sized face, glyph index) [read: `FreeTypeFontBackend.MakeKey`].
- `text` in a glyph table whose pixels the program supplied is packed into the atlas once and becomes
  `GlyphInstance`s. In a glyph table that lives on a backend image (KOTOR's fonts) it becomes
  `ImageInstance`s on that image, tinted.
- `line` becomes one `ShapeInstance` of type 2, as `RenderedCanvasBase.DrawLine` builds it: the padded
  bounding rectangle, the two end points, the half width, the cap in the flags.
- `cells` becomes one run of `GlyphInstance`s, kept apart and smaller (`Quad`) until the draws are laid
  out, and one item to the batcher.
- `host` ends a pass. Draws never span passes.
- The clip table is converted entry for entry.

**The atlas** is a port of ZGF's `GlyphAtlas` [read: 375 lines]: skyline packing with one texel of
padding, reuse of freed rectangles, a quarantine of four frames before freed space is reused, growth in
height up to a limit with `version` raised when the texture must be made again, and a dirty rectangle
so a backend uploads only what changed. Glyphs are freed when their font is released. When the atlas
is full at its limit, the frame's missing glyphs are counted as dropped, and the cache is emptied at
the end of the frame so the next frame refills it.

**Batching** is ZGF's rule: walking instances in paint order, each joins the most recent draw of its
kind (and, for images, its texture and blend) that it can reach without passing a draw of another kind
whose bounds (clipped, and widened for a rotation) it overlaps. A rectangle's, an image shape's and a
glyph's bounds are exactly their whole-pixel quads, so two that touch never overlap (no unrotated quad
lies between pixels, so the image shader never grows one), and a line's padded box is what its
instance carries. Instances
are then laid out per kind in draw order. A tool UI is a few draws; a KOTOR panel is one draw per
texture it uses.

**What a backend does with a `Staged`:**

1. Skip all uploads when `revision` is unchanged.
2. Upload the four instance arrays and the clip table; upload the atlas's dirty rectangle, or all of it
   when `version` changed.
3. For each pass, for each draw: bind the pipeline of its kind, the atlas for a glyph draw or the
   draw's image for an image draw, the blend, and draw `count` instances from `first` of a unit quad.

#### The shaders

They are ZGF's, kept as GLSL files in `ui/shaders/` and not rewritten. The instance structs above carry
exactly what they read.

| Shader pair (ZGF.Gui.OpenGL/Assets/Shaders) | Lines | Draws |
|---|---|---|
| `canvas_rect.vert.glsl`, `canvas_rect.frag.glsl` | 59 + 172 | `RectInstance` |
| `canvas_glyph.vert.glsl`, `canvas_glyph.frag.glsl` | 38 + 54 | `GlyphInstance` |
| `canvas_image.vert.glsl`, `canvas_image.frag.glsl` | 63 + 83 | `ImageInstance` |
| `canvas_shape.vert.glsl`, `canvas_shape.frag.glsl` | 42 + 192 | `ShapeInstance` |

What I checked in them before deciding to change nothing in their drawing:

- The rectangle shader **already** works out a rounded corner's coverage from the geometry and not from
  screen-space derivatives, and already rebuilds the fragment's position from `gl_FragCoord` so straight
  borders are even at any scale [read: the comments and code of `canvas_rect.frag.glsl`]. Nothing is
  redesigned.
- The image shader already does what the games quad needs: rotation about the centre, a UV region, a
  tint, and sampling clamped to the region [read: `canvas_image.vert.glsl`, `canvas_image.frag.glsl`].
  No field is added to it. It clamps to the region's edge, not to its texel centres, so an atlas keeps
  one texel of padding around each entry, as ZGF's glyph atlas does.
- The rounded clip's coverage uses `fwidth`, in every kind. It is ported as it is.

Deliberate changes, each with its reason:

| Change | Reason | Evidence |
|---|---|---|
| `u_projection` and `u_canvasMetrics` move from two plain uniforms into one `std140` block, the same in all eight files | Vulkan's GLSL does not allow plain non-opaque uniforms. A block is valid in OpenGL 4.1 too, so one source serves both backends. | With only this edit and the next, all eight files compile to SPIR-V with `glslc`, and the same files still validate as OpenGL GLSL 4.10 [compiled, `spv`]. |
| `canvas_rect.frag` flips `gl_FragCoord.y` under `#ifdef VULKAN` | Vulkan counts `gl_FragCoord.y` from the top; the shader assumes the bottom. | Same probe. |
| Explicit `layout(location = N)` on the values passed from vertex to fragment shader | SPIR-V matches them by location. The probe relied on `glslc` numbering them in declaration order, which holds today but is fragile. | Design intent. |
| A line's square and cut ends are a coverage of their own, outside the distance whose `fwidth` smooths its sides | The derivative jumped at the ends and softened the pixels beside them, so lines that go on from one another showed where they meet. | `ui/tests/shots/curve.ctx`, lane B: every row of pixels is the same. In `conformance-gl` the pixels at the ends of its butt and square lines changed, about 140 a scale, by up to 96 levels at a corner. engine/render_vk's Slang port has not got it. |
| Additive blend is a state of the draw | ZGF has one blend mode. kotor's art needs additive. No shader changes. | Design intent. |
| `canvas_glyph` gains a distance-field branch (fill, outline and glow in one pass) and four instance attributes, each section marked `distance field (ui)` | Titles and banners whose size and glow animate (section 2.7, "Distance fields"). A glyph whose `field` is 0 takes the old path, unchanged. | `ui/tests/shots`: every coverage picture is the same, and `sdf.ctx` draws the new branch. |
| `canvas_shape.frag` takes `fwidth(d)` before its clip discards (and a dash's gap is discarded with them, after it) | A derivative after a `discard` is undefined in GLSL: the quad's discarded neighbours have no `d`. The Vulkan port (Slang's `discard` is a demote) differed from ui/gl by up to 54 levels on 4 to 5 pixels where a round-capped line crosses a rounded clip's corner. | `engine/slice/tests/ui/backend.sh`, "scene against GL": those pixels now agree. Of the pictures `ui/tools/check` writes, only `conformance-gl` changed: 8 pixels at scale 1, 12 at 1.5, 8 at 2, each where a line's edge meets a round clip's (the butt line's four corners in the circle, the round-capped line at the rounded clip's corners); kotor's `uispike --against` still differs in 0 pixels. |
| The shadow shader is not ported | Section 1.2. | |

`ui/tools/build_shaders` (a script) validates each file as OpenGL GLSL, compiles it to SPIR-V with
`glslc` (so the one source stays valid for Vulkan), and writes the generated data file
`ui/gl/glsl/shaders_glsl.ctx` (the sources as literals, one a line). It has a directory of its own so
that kotor's renderer, which draws staged passes with these shaders (section 8.1), adds the text
without `ui_gl`'s device: there is one text, and no copy to drift. It is committed, so building a
program needs neither tool, in the way `ctxlang/bootstrap/ctxc.windows.c` is committed. The Vulkan
backend, when it is taken up, adds `ui/vulkan/shaders_spv.ctx` (the SPIR-V as byte strings) the same
way (section 4.4). The script's `--check` mode fails when the generated file does not match its source,
and the test runner calls it when `glslc` is present.

### 2.7 Text and fonts

The core ships no font. A program registers each font it wants with `ui::add_font` and names one in the
theme. Text drawn in a font that is not registered is skipped and reported (section 2.11).

```
namespace ui {
    enum Encoding: u8 { utf8, bytes }
    struct Glyph { uv: Uv = Uv{ .. }, width: f32 = 0.0, height: f32 = 0.0, left: f32 = 0.0, top: f32 = 0.0, advance: f32 = 0.0 }
    union FontKind {
        bitmap{ image: Image, glyphs: []Glyph, first: u32, pixels: []u8, pixels_width: u32, pixels_height: u32 },
        outline{ handle: u32 },
    }
    struct FontDef { kind: FontKind, encoding: Encoding, height: f32, ascent: f32 }
    fn add_font { mut ui: Ui, font: FontDef } -> ?Font            // null when the font table is full

    // What serves outline fonts (TrueType, OpenType): line metrics, shaping, and one glyph's coverage.
    struct Opaque {}
    struct LineMetrics { height: f32 = 0.0, ascent: f32 = 0.0 }
    struct Shaped { glyph: u32 = 0, face: u32 = 0, x_offset: f32 = 0.0, y_offset: f32 = 0.0, x_advance: f32 = 0.0, cluster: u32 = 0 }
    struct GlyphBitmap { pixels: []mut u8, width: u32, height: u32, left: i32, top: i32 }
    type MetricsFn = fn{ mut state: Opaque, handle: u32, pixels: u32 } -> LineMetrics
    type ShapeFn = fn{ mut state: Opaque, handle: u32, pixels: u32, text: []u8, out: []mut Shaped } -> usize
    type RasterFn = fn{ mut state: Opaque, face: u32, glyph: u32, mut out: GlyphBitmap } -> bool
    struct TextProvider { state: *mut Opaque, metrics: MetricsFn, shape: ShapeFn, rasterize: RasterFn }
    fn set_provider { mut ui: Ui, provider: TextProvider }

    // A glyph of a glyph table as it is laid out: its quad in whole pixels. `pen` is how far into
    // the run the text starts (0 for a whole text; a text laid out in pieces goes on from there).
    struct Placed { rect: Rect, uv: Uv }
    fn lay_glyphs { font: FontDef, size: i32, x: i32, y: i32, pen: f32, text: []u8, out: []mut Placed } -> usize
    // A line's height and where its baseline lies below its top, in whole pixels.
    struct LineBox { height: i32 = 0, ascent: i32 = 0 }
    fn measure_text { mut ui: Ui, font: Font, size: i32, text: []u8 } -> i32      // rounded up
    fn measure_line { mut ui: Ui, font: Font, size: i32 } -> LineBox
}
```

`Shaped` is ZGF's `ShapedGlyph`: the glyph's index, the sized face it came from (which may be a
fallback), its offsets and advance in device pixels, and the byte offset of its cluster in the text
[read: `ShapedGlyph.cs`].

**Text in whole pixels.** A text's `size` is always a whole number of device pixels (`i32`); a size
written in logical units becomes one with `ui::to_font_size` when its element is recorded (the
nearest pixel, at least 1). There is one rule for every font and every scale, and no flag.

| | Rule |
|---|---|
| inside a run | advances and offsets are fractional (`f32`), as the provider and the glyph table give them: the pen moves by them exactly, because adding rounded advances would drift |
| an outline font | shaped and rasterised at `size` pixels by the provider; nothing is divided by a scale. The staged level puts each glyph's bitmap on the pixel the pen rounds to |
| a glyph table | magnified by exactly `size / height`. Each glyph is put on whole pixels: its left edge at the pen plus its bearing and its top at its offset, each the nearest pixel, and its width and height its own magnified to the nearest pixel, at least 1. So a glyph is the same size wherever it stands, a table drawn at a whole multiple of its height draws texel for pixel, and the same text a pixel over is the same quads a pixel over |
| a measured width, a line's width | the sum of the advances rounded up, so a box as wide as the measure holds the text; a line fits a limit when its rounded-up width is no more than it |
| a line's height and ascent | whole: the height rounded up, the ascent to the nearest pixel, so every baseline is a pixel row |
| a line's position | a whole pixel (`Cmd::text` has `i32` `x`, `y`); a centred line's spare room is halved and rounded down |
| a caret offset | the advances before the caret, to the nearest pixel: offsets never go down, and the last is the measured width or the pixel before it |

**Outline fonts (`outline`): ordinary software.** The package `ui/fonts` is designed after `ZGF.Fonts`
[read: `FreeTypeFontBackend.cs`, `GlyphAtlas.cs`, `ShapedGlyph.cs`, `GlyphRef.cs`,
`GlyphRenderInfo.cs`, `SystemFallbackFonts.cs`]:

```
namespace ui_fonts {
    capability Fonts                 // main receives it; every FreeType and HarfBuzz call takes it
    struct Library { ... }           // FreeType's library, the faces, their sized variants, the shaped-run cache
    struct Face { id: u32 }
    fn open(S) { mut fonts: Fonts, realloc: alloc::Fn(S), mut heap: S, cap: Capacity } -> !Library
    fn add_face_file { mut lib: Library, path: []u8, index: u32 } -> !Face     // a TrueType or OpenType file, mapped by HarfBuzz
    fn add_face { mut lib: Library, data: []u8, index: u32 } -> !Face          // bytes the program holds, copied
    fn add_fallback { mut lib: Library, face: Face }                      // tried in this order when a face lacks a character
    fn make_font { mut lib: Library, mut ui: ui::Ui, face: Face } -> ?ui::Font     // registers FontKind::outline with the core
    fn make_font_with { mut lib: Library, mut ui: ui::Ui, face: Face, features: []Feature } -> ?ui::Font   // the same, shaped with OpenType features
    fn get_provider { lib: *mut Library } -> ui::TextProvider
    fn release_face { mut lib: Library, face: Face }
    fn close { mut lib: Library }
}
```

| ZGF.Fonts | `ui/fonts` |
|---|---|
| `LoadFontFromMemory(data, pixelSize)`: a FreeType face over pinned bytes | `add_face_file`: the program passes the file's path, HarfBuzz maps the file (`hb_blob_create_from_file_or_fail`), and `FT_New_Memory_Face` reads the mapping, so only the pages read are resident and the program holds no copy. `add_face` takes bytes a program holds in memory and copies them. |
| `GetSizedVariant(font, pixelSize)`: one face per pixel size, each with its own id | The same: a sized variant is made the first time a size is asked for, and its id is the `face` in `Shaped`. Sizes are device pixels (a text's whole pixel size), so text is rasterised at the pixels it is shown at. |
| `TryGetGlyph`: `FT_Load_Glyph` with `FT_LOAD_RENDER`, `FT_LOAD_NO_BITMAP`, `FT_LOAD_TARGET_NORMAL`; 8-bit coverage into the atlas | `rasterize`: the same call and flags, copied into the caller's buffer. The atlas and the glyph cache live in `ui_stage`, so glyph-table fonts share them. |
| `GetShapedText`: HarfBuzz per run, positions in 26.6 units divided by 64, results cached per font by text in two generations of 256 | `shape`: the same, with the same cache, so measuring and then staging a line shapes it once. |
| `ShapeWithFallback`: the line split into runs by which face covers each character (`FT_Get_Char_Index`), each run shaped by its face | The same, over the faces the program gave `add_fallback`. |
| `ShapeBidi`, `Bidi.cs` | Excluded (section 1.2). |
| `SystemFallbackFonts`, `SystemFonts/*` | Excluded (section 1.2). |
| Emboldened variants | Excluded (section 1.2). |
| `FontFeatureSet` | `make_font_with`: a font's features, given when it is made (below, "Features"). |
| `GetMetrics`: ascender, descender, line height of the sized face | `metrics`. |

- The core measures a run by shaping it and summing the advances, and rounds the sum up; a text field
  takes its caret positions from the clusters, each to the nearest pixel. The core caches a frame's
  sums by a hash of font, pixel size and bytes.
- The provider's functions get only the opaque state pointer, so the `Library` holds the `Fonts`
  capability itself [compiled, a10].
- **Verified on this machine** [compiled and run, a7]: a ctxlang program read `segoeui.ttf`, FreeType
  rasterised 'A' at 32 pixels (21 by 23, 138 covered pixels, line height 43) and HarfBuzz shaped two
  strings (kerned advances of 78 and 92 pixels). Both libraries are the MSYS2 packages already
  installed (FreeType 2.13.3, HarfBuzz 11.2.1), linked from `build.ctx` with
  `build::link{ lib = "freetype" }` and `"harfbuzz"`.
- FreeType has no accessor functions for a face's glyph slot and size, so the binding mirrors the heads
  of three C structs. Their offsets depend on the size of C's `long` (4 bytes on Windows, 8 elsewhere),
  so the mirrors are per platform, chosen in `build.ctx` as kotor chooses its backend directory. The
  probe's offsets came from a C program compiled against the installed headers.

**Features.** A font may be made with OpenType features (`make_font_with`, `describe_face_with`;
`Feature{ tag, value }`, `make_tag{ name = "lnum" }`, at most `MAX_FEATURES` a font): a game's key
caps want lining figures (`lnum`) of a face whose default figures are old-style, a clock tabular
ones (`tnum`). The font names a style of the face, a handle of its own (`MAX_STYLES` alive, the same
face and features one style), and every run of its text, a fallback's too, goes to `hb_shape` with
the features as `hb_feature_t`s over the whole text. The run cache keys a run by (sized face, style,
text), so a face's text with and without features never share a run; the sized variants, and so the
staged level's glyph cache, stay the face's, since a glyph id names one glyph whatever picked it. A
font with no features is the face's own handle and shapes, hashes and caches exactly as before.
`ui/tests/fonts/features.ctx` checks it on a face with old-style figures (`UI_OLDSTYLE_FONT`, else
the platform's: Constantia on Windows).

**Distance fields: the second provider.** Two kinds of outline face live side by side behind the one
`TextProvider` seam. A **coverage** face (above) is hinted and rasterised at each size: the sharpest
text below about 16 pixels, and what every widget uses. A **distance-field** (SDF) face is for large,
animated, outlined or glowing text, a game's titles and banners: one atlas entry a glyph for every
size. Its fields are FreeType's own (`FT_RENDER_MODE_SDF`, since 2.11): no new library.

```
namespace ui_fonts {
    struct SdfOpts { pixels: u32 = 64, spread: u32 = 16 }       // the size a field is made at; its reach each side, in those pixels
    fn add_sdf_face_file { mut lib: Library, path: []u8, index: u32, sdf: SdfOpts } -> !Face    // bad_field when out of range
    fn add_sdf_face { mut lib: Library, data: []u8, index: u32, sdf: SdfOpts } -> !Face
    fn is_sdf_face { lib: Library, face: Face } -> bool
}
namespace ui {
    struct GlyphBitmap { pixels: []mut u8, width: u32, height: u32, left: i32, top: i32, field: u32 = 0, spread: f32 = 0.0 }
    struct TextEffect {                                          // pixels in the list, logical units in a TextStyle
        outline: f32 = 0.0, outline_color: Color = Color{ a = 0, .. },
        glow: f32 = 0.0, glow_color: Color = Color{ a = 0, .. }, glow_x: f32 = 0.0, glow_y: f32 = 0.0,    // offset y down
    }
    // Cmd::text gains `effect: TextEffect`; TextStyle gains `effect` (default: none).
    fn paint_text_effect { mut ui: Ui, font: Font, size: i32, x: i32, y: i32, text: []u8, color: Color, effect: TextEffect }
    namespace draw { fn add_text_effect { mut list: DrawList, font: Font, size: i32, x: i32, y: i32, text: []u8, color: Color, clip: u16, effect: TextEffect } }
}
```

- **The face.** A face added as a field is shaped by HarfBuzz and measured exactly as the same file
  added as a coverage face: at the text's size, with the same sized variants, so the same text lays
  out the same through either (`ui/tests/fonts/sdf.ctx` checks glyphs, advances, offsets, clusters,
  line metrics and measured widths equal at 11 to 96 pixels). Only rasterising differs: a glyph of a
  field face is loaded unhinted (`FT_LOAD_NO_HINTING | FT_LOAD_NO_BITMAP`) at `SdfOpts.pixels` and
  rendered with `FT_Render_Glyph(FT_RENDER_MODE_SDF)` after setting the `sdf` module's `spread`
  property (one for the library, so it is set before each field). A `Shaped` of a field face names
  the sized variant at `SdfOpts.pixels` whatever size it was shaped at, so the staged level's glyph
  cache, keyed by (sized face, glyph) as before, holds one entry a glyph: the cache key needs no new
  part. The ink differs from the hinted coverage glyph's by what hinting moves: measured on Segoe UI,
  a field's distances are within 0.25 pixels of the bar the coverage bitmap of 'I' gives (mean 0.02),
  and 'H' at 48 pixels has its ink edges within 0.41 pixels of the coverage glyph's (its top, hinted
  onto a row).
- **Where the "it is a field" flag travels: in the bitmap.** `rasterize` says what it made
  (`GlyphBitmap.field`, the size; `spread`), the cache entry keeps it, and the staged glyph's `field`
  (its reach in pixels, 0 for coverage) tells the shader. So it is a property of the glyph, not of the
  font or the text: a field face's fallback faces stay coverage or fields as they were added, one text
  mixes both, `FontDef` and the core are unchanged, and a provider that is not ui_fonts can make
  fields by filling two fields of the bitmap.
- **Where the look travels: in the text command.** `Cmd::text` carries a `TextEffect` (an outline:
  width and colour; a glow or soft shadow: radius, colour, offset), so it is chosen per text and per
  frame without registering another font, and animates by changing a number. Considered and refused:
  the effect in the face or `FontDef` (a font a look, which cannot animate); a side table of effects
  indexed from the command (a second table to size, fill and dump for a value the command has room
  for: the image variant is larger, so `Cmd` did not grow). A union variant's field cannot have a
  default, so the four places that build a `Cmd::text` name it (`TextEffect{ .. }`). Emit fades the
  effect's colours with the element's opacity, and draws a text whose fill is clear when its effect
  has ink. Coverage glyphs and glyph tables ignore the effect: they draw the fill alone.
- **Staging.** A field made at `field` pixels is drawn at `k = size / field`: its quad is the
  field's bitmap times k, its bearings times k, from the pixel the pen rounds to on the baseline, as a
  coverage glyph's bitmap is put, so the two faces give a glyph the same origin. That quad is the one
  not on whole pixels: the field is resampled, not shown texel for pixel. Its reach is `spread * k`
  pixels, and the effect is held to it when staged (the outline first, then the glow's offset, then its
  radius), so a glow fades out inside the quad and never ends at its edge. A text with an effect is
  staged in two passes: first its field glyphs with the effect and a clear fill, then every glyph's
  fill; one pass a glyph would draw a glyph's outline or glow over the fill of the glyph before it
  wherever glyphs sit closer than their effect reaches. Fields share the one R8 atlas with coverage:
  it is already linearly filtered, and a coverage glyph, put texel for pixel, samples the same.
- **The instance and the shader.** `GlyphInstance` keeps its fields and order and gains `field`,
  `outline`, `glow` (location 6, a vec3), `glow_x`, `glow_y` (7, a vec2: canvas pixels, y up),
  `outline_color` (8) and `glow_color` (9), all 0 for a coverage glyph. The fragment shader's
  distance-field branch, taken when `field > 0`: the distance in pixels is `(texel * 255 / 128 - 1) *
  field`; the edge is one screen pixel wide whatever the scale or turn, its width the length of the
  distance's screen-space derivative; fill over outline over glow, premultiplied in one pass, then
  out as straight alpha, so the draw's blend is the coverage glyph's. The glow samples the field moved
  by its offset (turned into the glyph's own frame in the vertex shader, so a shadow falls the same
  way however the glyph is turned), held inside the glyph's own texels. The derivative is taken before
  any discard. The coverage branch is unchanged, and every existing picture with it.
- **Measured** (`ui/tests/shots/sdf.ctx`, Segoe UI, `ui/out/sdf-gl.png`): a field line against the
  coverage line at the same size differs by a mean of 22.9, 19.2, 24.5 and 5.2 levels (of 255, over
  the pixels either inks) at 16, 24, 48 and 96 pixels; at 48 most of it is hinting, which moves the
  coverage glyphs' x-height and baseline onto rows. A control with the edge threshold 8 levels off
  (0.75 pixels at 48) measures 54.4 and 58.1. The test asserts 32 at 48 and up.
- **Limits.** Above about twice `SdfOpts.pixels` (128 pixels with the defaults) corners round off:
  a field is a single distance, and bilinear filtering between texels cuts a sharp corner by about a
  texel of the field. Below about 16 pixels a field is softer than hinted coverage, which is why small
  text stays coverage. A feature thinner than a field texel is lost. An effect reaches no further than
  `spread * size / pixels` (16 pixels at 64 with the defaults). The glows of neighbouring glyphs are
  blended over each other, not merged, so where two overlap the glow is a little denser. FreeType's
  `sdf` renderer cannot handle a self-intersecting contour (FreeType's own note at the `spread`
  property): a font with overlapping contours, as some variable fonts have, can show artefacts there;
  its `bsdf` renderer, which works from a coverage bitmap, would avoid them at some cost in accuracy,
  and is not used because the faces this serves (static TrueType) measure as above with `sdf`.
- **MSDF is not built.** A multi-channel field keeps corners sharp at any magnification, but FreeType
  does not make one (it would be a new library, msdfgen, against the decision to use FreeType's own
  fields), it needs a three-channel atlas where every glyph now shares one R8 atlas, and the corners
  it saves are only lost past twice the field's size, beyond the 96-pixel titles this serves; a
  larger `SdfOpts.pixels` buys the same for a title drawn larger.

**Cells: text on a grid.** Asked for by zultree3's terminal, made for any program: every cell the same
whole pixels, whatever is in it (`ui/core/cells.ctx`, `ui/stage/cells.ctx`, `cell_shapes.ctx`,
`ui/fonts/mono_face.ctx`).

- **A cell** comes from the regular face alone, once: its width is an 'M's advance to the nearest pixel,
  its height and baseline the face's line's (`measure_line`: the height up, the ascent to the
  nearest). Cascadia Mono at 14 units is 8x17, 11x22, 12x25 and 16x33 at scales 1, 1.25, 1.5 and 2.
  `fit_cells` leaves the pixels over at the right and the bottom, so text stays put while a window
  is resized.
- **One command.** A grid is one element and one `Cmd::cells`; its runs are in `DrawList.cells`. A run is
  cells of one style: narrow, wide, or one cluster (a letter with its marks, a joined emoji). The
  selection, a hovered link's line and the cursor are entries of their own, so a program changes them
  without touching a line's runs. The staged level draws the grounds, the selection, a block cursor,
  underlines, characters (the one under the block in the cursor's own ink), lines through them, then
  the other cursors.
- **One draw.** Everything is coverage in the glyph atlas, a plain rectangle too (one solid texel
  stretched), so a grid is one run of glyph instances, and no backend or shader knows of it.
- **A character** is shaped alone, so nothing is ligated, and composed into one bitmap for its cell or
  two. A fallback face's, or a wider bold's, that is too wide or too high is shaped at the size that
  fits; ink past an edge is moved in, or else cut. A symbol of one cell (a dingbat, an arrow, a private
  use sign) that is wider goes on into the next cell at its own size where that one is blank, but not beside
  another symbol, so that several in a row are alike. A character no face has is a box. Emoji are in
  one colour: the atlas is coverage. A joined emoji is given the one face that makes the fewest
  glyphs of it, in every text (`ui/fonts/shape.ctx`); on Windows Segoe UI Emoji is the last fallback.
- **Shapes.** U+2500 to U+259F, Braille, sextants, octants, the eighths of U+1FB70 to U+1FB8B and
  powerline's U+E0B0 to U+E0B3 are drawn by code to the cell's size. What joins has one place: a light
  line is a tenth of the cell's width, a heavy one twice that, every part of a cell is cut at the same
  pixel from the same edge. Shades are even, not dotted. The wedges of U+1FB3C to U+1FB6F are left to
  the fonts.
- **Faces.** `add_mono_faces` adds a family's four faces, of the platform's or by the usual names of its files.
  Cascadia Mono, as Windows brings it, has bold as an instance of its variable file and no italic:
  its upright is drawn slanted. A family with no bold shows the regular face.
- **Cost**, of 200 by 60 cells at -O2 (`ui/tools/cells_bench`), in microseconds, the glyphs cached: a listing
  is recorded in 10 and staged in 83; every cell a run with an ink and a ground of its own, 160 and
  310. So a program records every line every frame: keeping what a line recorded would save a part
  of those 10, and there is no call for it.

**Glyph tables (`bitmap`): games, and tests.**

- `glyphs[c - first]` is the glyph of character `c`: its box in the picture, its size in font units, its
  offset from the pen, its advance. `height` is the line height in font units, so a text shape at `size`
  pixels draws at `size / height` pixels a font unit, fractional when the size is not a multiple of the
  height, with every glyph on whole pixels (the rule above). A pixel font drawn at a multiple of its
  height is crisp; at any other size each glyph is stretched to whole pixels, which is what a pixel
  font at a scale of 1.25 can be. There is no option to round the magnification instead: it would draw
  text larger or smaller than the size the layout measured it at.
- The picture is either a backend image (KOTOR's TPC textures), or 8-bit coverage in `pixels` with
  `image.id` 0, which the staged level packs into its atlas.
- **KOTOR fonts.** `ui_kotor::from_font` turns a `render::Font` into a glyph table with
  `Encoding::bytes` and `advance` equal to the glyph width (the original zeroes spacing
  when drawing [read: report 2.6]). kui keeps the original's wrapping, integer line widths and alignment
  rules and calls `ui::paint_text` once per line, so the general wrapping code never has to match the
  original engine. kotor's developer overlay uses the game's own console font this way, as `fxhud` does
  today [read: `fxhud.ctx`].
- **What kotor does with its fonts today** [read: `kotor/lib/gui/draw.ctx`, `text.ctx`,
  `kotor/lib/render/render.ctx:857`]. `lib/gui` lays text out in whole GUI pixels (integer glyph
  widths, integer line positions) and `render::draw_text` draws each glyph quad at its design size in
  GUI pixels; the UI pass then scales GUI pixels to the window by the quarter-step scale. Borders are
  snapped to device pixels piece by piece (`snap`, `put_piece`); text is not snapped at all. So at a
  fractional scale a line that starts at an odd GUI pixel starts half a device pixel in, and a glyph 7
  GUI pixels wide covers 10.5 device pixels. Text drawn through the framework is not made to match
  that. The owner's decision: "It's ok if it's not exact. I'd rather not add a special case if it's not
  good." So KOTOR's fonts follow the one rule above:
  - kui draws a font at its design height times the scale converted to a whole pixel size
    (`ui::scale_font_size`): a font 13 high is 13, 16, 20, 23 and 26 pixels at scales 1, 1.25, 1.5,
    1.75 and 2, where `lib/gui` draws 13, 16.25, 19.5, 22.75 and 26. At 1.25 a line is about 1.5 %
    narrower than the original's, at 1.5 about 2.5 % wider.
  - kui places a line at the pixel the original's snap formula gives its GUI coordinate, and each glyph
    lands on whole pixels, where `lib/gui` leaves glyphs between pixels at fractional scales.
  - So KOTOR text drawn through the framework need not match `lib/gui` pixel for pixel; its borders,
    fills and pictures still must (stage 16).
- **The test font** is a glyph table built in code (section 6.1).

**Where a sample gets a font file.** A sample takes `--font PATH` and otherwise tries a system path for
its platform (`C:\Windows\Fonts\segoeui.ttf`, `/System/Library/Fonts/Helvetica.ttc`,
`/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf`), adds the face from the file with
`ui_fonts::add_face_file` (it never reads the font itself), and exits with a message naming the path
it tried and the option when none is found. Nothing font-shaped is committed but the icon font,
Lucide's (`ui/icons/lucide`, section 12.8), which no system has.

**Encoding.** `bytes`: one byte is one character and indexes the glyph table (KOTOR's cp1252 text).
`utf8`: text is decoded by code point. The encoding also decides how a text field's caret steps in a
glyph table; in an outline font the caret steps by cluster.

**General wrapping** (for stock widgets): break at spaces and after hyphens, split an unbreakable word
at the width; `Overflow::ellipsis` cuts a single line and appends `...`. Widths come from the glyph
table or from the provider, so the same code wraps both kinds.

**Formatting numbers.** `ui::Ui` is an `@fmt` sink: the core has `#write` functions for integers, floats,
byte slices, literals and every format spec (`{:.2}`, `{:>6}`), and `ui::write_fixed{ v, digits, _ }` for a digit count known only at run time. `ui::take_text{ &ui }` returns
the formatted bytes, which live in the frame arena until the next `begin_frame`:

```
_ = @fmt(&ui, "{} of {} done", done, app.count)
ui::add_label{ &ui, text = ui::take_text{ &ui }, opts }          // the nested call is allowed [compiled, a6]
```

### 2.8 The host and platform seam

Everything on the OS side is either input the host pushes or a request the host applies after the
frame. The core calls nothing. Declarations [compiled, a4]:

```
namespace ui {
    enum Key: u8 { none, tab, enter, escape, backspace, delete, left, right, up, down, home, end, page_up, page_down, space, a, c, v, x, y, z, menu,
                   insert, b, d, ... w (every letter), digit_0 ... digit_9, f1 ... f12, minus, equals, plus, comma, period, slash,
                   backslash, semicolon, apostrophe, grave, left_bracket, right_bracket, alt }   // alt: Alt pressed and released alone
    struct Shortcut { key: Key = Key::none, mods: u8 = 0 }
    const MOD_SHIFT: u8 = 1
    const MOD_CTRL: u8 = 2
    const MOD_ALT: u8 = 4
    union Event {
        pointer_move{ x: i32, y: i32 },                    // device pixels
        pointer_button{ button: u8, down: bool, clicks: u8 },
        pointer_leave,
        wheel{ dx: f32, dy: f32 },                         // notches, fractional on a smooth wheel
        // Two fingers slid on a trackpad, where the host can tell them from a wheel: `dx` and `dy` are the same
        // movement in a wheel's notches, for what takes only a wheel; what is under the fingers goes `x` right and
        // `y` down, in device pixels. And two fingers pinched: what is under them grows `by` times.
        slide{ dx: f32, dy: f32, x: f32, y: f32 },
        pinch{ by: f32 },
        key{ key: Key, down: bool, repeat: bool, mods: u8 },
        text{ bytes: [32]u8, len: u8 },                    // committed text, in the focused font's encoding
        paste{ text: []u8 },                               // the host's answer to Requests.paste; copied at the push
        focus{ gained: bool },
        paste_image{ bytes: []u8, dib: bool },             // the answer to a paste that takes pictures (section 12.16)
        drop_begin, drop_file{ path: []u8 }, drop_end{ x: i32, y: i32 },   // files dropped on the window (section 12.16)
    }
    enum Cursor: u8 { arrow, text, hand, resize_h, resize_v, resize_nwse, resize_nesw, move,
                      crosshair, not_allowed, wait, progress, grab, grabbing, hidden }   // section 12.9
    struct Requests {
        cursor: Cursor = Cursor::arrow,
        wants_pointer: bool = false, wants_keys: bool = false,
        text_input: bool = false, text_rect: Rect = Rect{ .. },   // turn OS text input on; where the caret is, in device pixels
        copy: []u8 = "", paste: bool = false,                     // set the clipboard; send me a paste event
        paste_image: bool = false,                                // with paste: the clipboard's picture before its text (section 12.16)
        animating: bool = false,                                  // something moves with time: draw another frame
        wake: ?f32 = null,                                        // draw a frame this many seconds on (a caret's blink, a tip's delay)
    }
    // The surface in device pixels, device pixels a logical unit, seconds since the last frame.
    struct FrameInfo { width: i32, height: i32, scale: f32, dt: f32 }
}
```

- **DPI and scale.** The host states the surface's size in device pixels and one scale each frame:
  how many device pixels a logical unit is. A tool passes `monitor scale * zoom` (1.5 on a 150 %
  display). The core applies it in one place, when a declaration is recorded (section 2.0, "Units"),
  and holds it to what it can use: a scale that is not a positive number is 1, and it is kept between
  1/64 and 64. kotor passes its quarter-step scale; kui does not rely on it for its own art, whose
  pixels it works out from the design coordinates with the original's snap [read: `draw.ctx:44`,
  `draw.ctx:56`] and places with `ui::place_pixels`.
- **The pointer** arrives in device pixels, and so do the rectangles the core hands back. A host whose
  window system reports points converts them (`ui_sdl::to_event` multiplies by the drawable's pixels a
  window coordinate).
- **Who holds the keyboard.** `ui::is_keyboard_held{ ui }` says whether a text field or editor
  had the focus as the last frame ended (it asked for `text_input`), or a modal tree or a popup
  was up: what a program asks before it moves the focus by itself, so it never takes the keys from
  someone typing or from a dialog (added for zultree's approval cards, `zultree/DESIGN.md` M7 step 3,
  2026-12-13; `ui/tests/input`, `answers_the_frames_requests`). `ui::is_layer_up{ ui }` says only
  the second half (a modal tree or a popup), and `take_shortcut_stroke` is `take_first_shortcut`
  that says too whether the stroke was the key's repeat (`ShortcutStroke`): what a shortcut that
  must act once a press, and only on what the user sees, asks (zultree's approval keys;
  `says_a_shortcuts_repeat_and_a_popup_up`).
- **Clipboard** is two requests and one event, so no call leaves the core mid-frame: Ctrl+C sets
  `copy`, Ctrl+V sets `paste` and the host answers with `Event::paste` before the next frame. A
  paste that takes pictures adds `paste_image`, and the host answers with `Event::paste_image`
  when the clipboard holds a picture (section 12.16).
- **Dropped files and pictures as textures** (section 12.16): files dropped on a window are three
  events (`drop_begin`, a `drop_file` a path, `drop_end` at a point); a picture becomes a texture
  by a ticket the host answers after the frame (`ui::take_upload`, `finish_upload`), never by a call
  out of the core.
- **Text input.** `text_input` follows whether a text field has focus (the host calls
  `sdl::set_text_input`), and `text_rect` places the OS candidate window.
- **Time** is `frame.dt` only. The core reads no clock, so a scripted run with fixed `dt` repeats
  exactly.
- **Event-driven hosts** redraw when events arrived, `animating` is set or `wake` seconds have passed
  (`ui::ask_wake`: the soonest a widget asked for; `ui_sdl::get_wait` and `is_frame_due`); a game ignores them and draws
  every frame. Idle, they wait with no end; another thread wakes them (`ui_sdl::wake`, section 12.10).
- **The pointer's look** is `cursor`: what the pointer is over asks (`ui::set_cursor`, the last
  call wins), what holds the pointer wins over that (`ui::hold_cursor`, while a button is down),
  and a busy program shows `progress` for the arrow (`ui::show_busy`). The shapes, the rule each
  widget follows and how the host shows them are section 12.9.
- The test driver is a host with a fake clipboard, which is why the tests need no OS.

### 2.9 Theme

- `ui::Theme` is a plain struct in `ui.theme`, read when each widget is recorded, so assigning a field
  mid-frame changes what comes after. There is no style stack.
- Colours are named by role (ZGF's scheme): `background`, `surface`, `control`, `field`, `accent`,
  `on_accent`, `text`, `text_muted`, `text_disabled`, `border`, `selection`, `focus_ring`, `scrim`,
  `danger`. State colours (`control_hovered`, `control_pressed`, `accent_hovered`) are `?Color`,
  filled in from the base roles by `ui::derive_theme{ theme }` when null (section 12.1).
- Metrics: `font_size`, `gap`, `padding`, `control_height`, `row_height`, `radius`, `border_width`,
  `scrollbar`, `tip_delay`. They are logical units (`f32`): a widget passes them on in a `Box`, which
  the core converts when the element is recorded, and converts the ones it paints with itself
  (`ui::to_pixels`, `ui::to_font_size`).
- `font` is a font the program registered. The theme has no default for it: a program sets
  `ui.theme.font` from what `ui::add_font` or `ui_fonts::make_font` returned.
- `icons: ?Font` is the icon font the program registered the same way (section 12.8); null draws
  the stock marks as lines. `ui::set_theme` keeps both fonts.
- `ui::make_dark_theme{}` and `ui::make_light_theme{}` are the two built in.
- Section 12.1 adds the roles `success`, `warning`, `info`, the diff roles and `marks`, makes an
  unset role `?Color` instead of alpha 0, assigns a theme through `ui::set_theme`, and follows the
  system's dark or light choice.
- One widget's look is changed through `opts.box`: fill, a border width and colour per side, a radius
  per corner, padding, size. A different look altogether is a different widget over the primitives.

### 2.10 Memory

- `ui::make(S){ realloc, &heap, cap }` allocates every buffer once from the caller's allocator. `Ui`
  itself is not generic, so neither is any widget or any user function that takes `mut ui: ui::Ui`
  [compiled, a1 and a4]. This is the pattern of `render::make_frame` [read: `render.ctx:589`].
- `ui::Capacity` has a default for every count: elements 8192, text 256 KiB, shapes 32768, clips 256, hit
  regions 8192, states 2048, nodes 8192, fonts 16, scopes 128, layers 64. About 5 MB at the defaults; a
  program passes smaller or larger numbers.
- The staged level is made the same way (`ui_stage::make`), with its own capacities and the atlas
  (2048 by 2048 bytes to start). The font library allocates through FreeType and HarfBuzz, which use
  the C allocator, and HarfBuzz maps the font files `add_face_file` is given.
- Per frame nothing is allocated. `begin_frame` resets counts. Hit regions and nodes are kept in two
  buffers that swap, because this frame's interaction reads last frame's.
- Text lives in one frame arena: copies of labels, names of id scopes, formatted text. Slices from
  `take_text` and the `Span`s in the draw list are valid until the next `begin_frame`.
- A text field's text is the application's: `ui::TextBuf{ bytes: []mut u8, len: usize }`, edited in
  place, never reallocated.

### 2.11 Error handling

- Widget calls cannot fail, so there is no `try` on a widget. `ui::make` and a backend's `open` and
  `create_image` return `!T`.
- **Overflow** drops the item and counts it (`ui.stats`, `DrawList.dropped`, `Staged.dropped`), as
  `render::Frame` does.
- **Misuse** is recorded, never a panic: a scope left open at `end_frame` (closed for the caller, and
  counted), `ui::end` with a scope that is not open, a duplicate id, a state table that is full, text
  in a font that was never registered (it is skipped). `ui.problems` holds the first 16 of a frame with
  kind, id and path.
- The tests assert that `stats` shows no drops and `problems` is empty after every frame; the gallery
  shows both in a corner.
- `ui::end{ &ui, scope }` closes that scope and everything opened inside it that is still open, so an
  early `return` between a `begin` and its `end` cannot corrupt the tree (ZGF's depth rule).

---

## 3. API sketch

Both sketches below are compiled and run against stub declarations (real signatures, placeholder
bodies): `ctxprobe/a4/app.ctx` and `ctxprobe/a4/kotor_style.ctx` over `ui_stub.ctx` and `ui_stub2.ctx`
[compiled, a4], and again beside kotor's `lib/base` and `lib/platform` [compiled, a5]. The stub lays
nothing out, so this checks that the API can be written and called in today's ctxlang, not that it
behaves. That was the sketches' first form, in logical units throughout. They are shown here on the
units rule of section 2.0: 3.1 is unchanged but for its host loop (an application declares in logical
units, which is what it did), 3.2 is rewritten for pixel placement, and 3.3 is the surface the code has
after stages 0 to 7 and the conversion.

**Which unit a call takes** is one rule: what *declares* an element (`Box`, `Size`, `Place`, `Insets`,
`TextStyle`, `Opts`, `WindowOpts`, the theme, and so every stock widget's options) is logical units;
what *draws* or *answers* (`paint_*`, `ui::draw`, `get_rect`, `measure_text`, `get_pointer`,
`Interaction`, `Node`) is device pixels. A widget moves between the two with `ui::to_pixels`.

### 3.1 A frame of application code

```
struct Todo { title: [48]u8, len: usize, done: bool }
struct App { open: bool, draft: ui::TextBuf, items: [64]Todo, count: usize, selected: i32, menu_for: i32, volume: f32, dark: bool }

fn show_app { mut ui: ui::Ui, mut app: App } {
    let opts = ui::Opts{ .. }
    let win = ui::begin_window{ &ui, title = "Tasks", open = &app.open, window = ui::WindowOpts{ width = 420.0, height = 560.0, .. }, opts }
    if win.open {
        show_entry{ &ui, &app }
        show_settings{ &ui, &app }
        show_items{ &ui, &app }
        show_item_menu{ &ui, &app }
    }
    ui::end{ &ui, scope = win }
}

// A row: a text field that takes the spare width, and a button.
fn show_entry { mut ui: ui::Ui, mut app: App } {
    let opts = ui::Opts{ .. }
    let mut done: usize = 0
    let mut i: usize = 0
    while i < app.count {
        if app.items[i].done { done = done + 1 }
        i = i + 1
    }
    _ = @fmt(&ui, "{} of {} done", done, app.count)
    let summary = ui::take_text{ &ui }
    ui::add_label{ &ui, text = summary, opts }

    let row = ui::begin_row{ &ui, opts }
    defer ui::end{ &ui, scope = row }
    let entered = ui::add_text_field{
        &ui, label = "draft", text = &app.draft, rules = ui::TextRules{ hint = "What needs doing?", .. },
        opts = ui::Opts{ box = ui::Box{ width = ui::GROW, .. }, .. },
    }
    let add = ui::add_button{ &ui, label = "Add", opts = ui::Opts{ enabled = app.draft.len > 0, tip = "Add the task", .. } }
    if (entered or add) and app.draft.len > 0 and app.count < 64 {
        let n = if app.draft.len < 48 { app.draft.len } else { 48 }
        slice::copy(u8){ dst = app.items[app.count].title[..n], src = app.draft.bytes[..n] }
        app.items[app.count].len = n
        app.items[app.count].done = false
        app.count = app.count + 1
        app.draft.len = 0
    }
}

// A panel with a checkbox and a slider. `..` fills `ui` and `opts` from this function's own names:
// the short way to write a widget call.
fn show_settings { mut ui: ui::Ui, mut app: App } {
    let opts = ui::Opts{ .. }
    let panel = ui::begin_panel{ .. }
    ui::add_label{ text = "Settings", .. }
    _ = ui::add_checkbox{ label = "Dark mode", value = &app.dark, .. }
    let row = ui::begin_row{ .. }
    _ = @fmt(&ui, "Volume {:.1} %", app.volume * 100.0)
    let text = ui::take_text{ &ui }
    ui::add_label{ text, .. }
    _ = ui::add_slider{ label = "volume", value = &app.volume, range = ui::Range{ step = 0.05, .. }, .. }
    ui::end{ scope = row, .. }
    ui::end{ scope = panel, .. }
}

// A scroll area holding a virtual list: only the rows in view are recorded.
fn show_items { mut ui: ui::Ui, mut app: App } {
    let opts = ui::Opts{ .. }
    let scroll = ui::begin_scroll{ &ui, id = "tasks", opts = ui::Opts{ box = ui::Box{ height = ui::GROW, .. }, .. } }
    let list = ui::begin_list{ &ui, id = "items", count = @as(u32, app.count), row_height = 28.0, opts }
    let mut removed: i32 = -1
    let mut i = list.first
    while i < list.last {
        let item = &app.items[@as(usize, i)]
        let row = ui::begin_list_row{ &ui, list, index = i, selected = app.selected == @as(i32, i) }
        if row.clicked { app.selected = @as(i32, i) }
        if row.context {
            app.menu_for = @as(i32, i)
            ui::open_popup{ &ui, id = "item-menu" }
        }
        _ = ui::add_checkbox{ &ui, label = item.title[..item.len], value = &item.done, opts = ui::Opts{ id = "done", .. } }
        ui::add_spacer{ &ui }
        if ui::add_button{ &ui, label = "x", opts = ui::Opts{ id = "delete", tip = "Delete", .. } } { removed = @as(i32, i) }
        ui::end{ &ui, scope = row.scope }
        i = i + 1
    }
    ui::end{ &ui, scope = list.scope }
    ui::end{ &ui, scope = scroll }
    if removed >= 0 { remove_item{ &app, at = @as(usize, removed) } }
}

// A popup: recorded only while it is open, closed by the item that was picked.
fn show_item_menu { mut ui: ui::Ui, mut app: App } {
    let opts = ui::Opts{ .. }
    let menu = ui::begin_popup{ &ui, id = "item-menu", opts }
    if menu.open and app.menu_for >= 0 {
        let at = @as(usize, app.menu_for)
        if ui::add_menu_item{ &ui, label = "Toggle done", opts } {
            app.items[at].done = not app.items[at].done
            ui::close_popup{ &ui }
        }
        if ui::add_menu_item{ &ui, label = "Delete", opts } {
            remove_item{ &app, at }
            ui::close_popup{ &ui }
        }
    }
    ui::end{ &ui, scope = menu }
}
```

The host loop around it, as the probe's `main` has it:

```
let mut gui = ui::make{ realloc = arena::alloc, &heap, cap = ui::Capacity{ .. } } iferr { return 1 }
// The program registers the fonts it wants; here the tests' glyph table built in code.
let test_font = ui_test::make_test_font{ realloc = arena::alloc, &heap } iferr { return 1 }
gui.theme.font = ui::add_font{ ui = &gui, font = test_font } ifnull { return 1 }
let mut staged = ui_stage::make{ realloc = arena::alloc, &heap, cap = ui_stage::Capacity{ .. } } iferr { return 1 }
// each frame:
let used = ui::push_event{ ui = &gui, event = ui::Event::pointer_move{ x = 60, y = 90 } }      // device pixels
// A surface of 1200 by 900 pixels at 1.5 pixels a logical unit: the UI is laid out as 800 by 600 units.
ui::begin_frame{ ui = &gui, frame = ui::FrameInfo{ width = 1200, height = 900, scale = 1.5, dt = 0.016 } }
show_app{ ui = &gui, &app }
ui::end_frame{ ui = &gui }
let req = ui::take_requests{ ui = &gui }
ui_stage::stage{ out = &staged, list = &gui.draw, provider = null }     // null: glyph tables only
// then: a GPU backend's render{ &dev, staged = &staged }, and the host applies req
```

A program with outline fonts differs in three lines (design intent, with each call's shape compiled in
a4 or a7): it opens a `ui_fonts::Library`, adds a face from a font file (`add_face_file`), sets
`gui.theme.font = ui_fonts::make_font{ &lib, ui = &gui, face }`, and passes
`ui_fonts::get_provider{ lib = &lib }` to `ui::set_provider` and to `stage`.

Two things the sketch shows about writing against this API:

- With `..`, any local that has a widget field's name is passed too (`text`, `label`, `value`). That is
  the language's rule. Library code spells `&ui` and `opts` out; the short form is for application code.
- A container's content may be grouped in a block statement under its `begin`; content that needs
  an early `return` goes in its own function with `defer ui::end{ ... }`, since a `return` leaves
  the function, not the block.

### 3.2 An explicit-rectangle, data-driven screen in KOTOR's manner

`kui` is the KOTOR widget set. Its widgets are written over `ui`'s primitives exactly as the stock
widgets are. Controls come from a table the `.gui` loader filled once; a control's TAG is its id.

kui does not use logical units at all. A `.gui` file's coordinates are the original's design pixels,
and the original puts every piece on the device grid itself: each edge on its own with
`floor(v * scale + 0.5)`, the size the difference of the two snapped edges
[read: `kotor/lib/gui/draw.ctx:56`, `put_piece`]. kui does the same arithmetic in integers and hands
the framework the resulting device pixels: `ui::place_pixels` for elements, the `paint_*` calls for
pieces. The framework neither scales nor rounds them, so a panel lands on exactly the pixels the
original's formula gives. (The sketch was compiled in its first form, in logical units; this form
follows the units rule and is design intent.)

```
namespace kui {
    struct Art { image: ui::Image = ui::Image{ .. }, additive: bool = false }
    struct Border {
        corner: Art = Art{ .. }, edge: Art = Art{ .. }, fill: Art = Art{ .. },
        dimension: i32 = 0, tint: ui::Color = ui::Color{ r = 255, g = 255, b = 255, .. }, pulsing: bool = false,
    }
    struct Control {
        tag: []u8,
        x: i32, y: i32, w: i32, h: i32,                 // design pixels in the panel, as the file has them
        border: Border = Border{ .. }, hilight: Border = Border{ .. }, selected: Border = Border{ .. },
        font: ui::Font = ui::Font{ .. }, font_height: f32 = 16.0,              // the font's own height, in design pixels
        text_color: ui::Color = ui::Color{ r = 0, g = 168, b = 250, .. },
        up: []u8 = "", down: []u8 = "", left: []u8 = "", right: []u8 = "",      // MOVETO, by TAG
    }
    struct Panel { name: []u8, w: i32, h: i32, controls: []Control }
    // `scale` is device pixels a design pixel (the game's quarter-step scale); the screen is in design pixels.
    struct Skin { pulse: f32 = 1.0, lit_text: ui::Color = ui::Color{ r = 250, g = 255, b = 0, .. }, scale: f32 = 1.0, screen_w: i32 = 640, screen_h: i32 = 480 }

    // The original's snap: the device pixel a design coordinate lands on, floor(v * scale + 0.5).
    fn snap { v: i32, scale: f32 } -> i32 {
        return ui::scale_position{ position = @as(f32, v), scale }
    }

    // Where an element's design corner is on the screen. Pieces are snapped in the screen's
    // coordinates, edge by edge, and answered in the element's own pixels, which is what a
    // placement in a parent and a paint in an element take.
    struct Grid { scale: f32, x: i32, y: i32 }
    fn snap_rect { g: Grid, x0: i32, y0: i32, x1: i32, y1: i32 } -> ui::Rect {
        let left = snap{ v = g.x + x0, scale = g.scale }
        let top = snap{ v = g.y + y0, scale = g.scale }
        return ui::Rect{
            x = left - snap{ v = g.x, scale = g.scale }, y = top - snap{ v = g.y, scale = g.scale },
            w = snap{ v = g.x + x1, scale = g.scale } - left, h = snap{ v = g.y + y1, scale = g.scale } - top,
        }
    }

    // The panel's design corner: rigid, centred in the design screen.
    fn get_panel_grid { skin: Skin, panel: *Panel } -> Grid {
        return Grid{ scale = skin.scale, x = (skin.screen_w - panel.w) / 2, y = (skin.screen_h - panel.h) / 2 }
    }

    // The panel: placed on the pixels its design rectangle snaps to, its controls placed in it.
    fn begin_panel { mut ui: ui::Ui, skin: Skin, panel: *Panel } -> ui::Scope {
        let outer = ui::push_id{ &ui, name = panel.name }
        let g = get_panel_grid{ skin, panel }
        let screen = Grid{ scale = skin.scale, x = 0, y = 0 }
        let mut box = ui::place_pixels{ rect = snap_rect{ g = screen, x0 = g.x, y0 = g.y, x1 = g.x + panel.w, y1 = g.y + panel.h } }
        box.clip = true
        _ = ui::begin_element{ &ui, id = ui::make_id{ ui, name = "panel" }, axis = ui::Axis::column, box }
        return outer                                        // ending the id scope ends the element opened inside it
    }

    // CSWGuiBorder's scheme: one corner picture turned four ways, one edge picture in whole segments,
    // then the fill. Every piece is an ordinary image shape, one quad once staged; the quarter turns
    // are exact, and each piece's pixels are the original's: `g` is the control's design corner.
    fn paint_border { mut ui: ui::Ui, skin: Skin, g: Grid, b: Border, w: i32, h: i32 } {
        let tint = mul_alpha{ c = b.tint, a = if b.pulsing { skin.pulse } else { 1.0 } }
        let c = b.dimension
        let uv = ui::Uv{ .. }
        if b.corner.image.id != 0 and c > 0 {
            let blend = if b.corner.additive { ui::Blend::additive } else { ui::Blend::alpha }
            ui::paint_image{ &ui, rect = snap_rect{ g, x0 = 0, y0 = 0, x1 = c, y1 = c }, image = b.corner.image, uv, tint, quarter = 0, angle = 0.0, blend }
            ui::paint_image{ &ui, rect = snap_rect{ g, x0 = 0, y0 = h - c, x1 = c, y1 = h }, image = b.corner.image, uv, tint, quarter = 1, angle = 0.0, blend }
            ui::paint_image{ &ui, rect = snap_rect{ g, x0 = w - c, y0 = h - c, x1 = w, y1 = h }, image = b.corner.image, uv, tint, quarter = 2, angle = 0.0, blend }
            ui::paint_image{ &ui, rect = snap_rect{ g, x0 = w - c, y0 = 0, x1 = w, y1 = c }, image = b.corner.image, uv, tint, quarter = 3, angle = 0.0, blend }
        }
        // ... edge runs (quarter 0 and 2 along the top and bottom, 1 and 3 down the sides) and the fill,
        // each piece through snap_rect, so neighbours share the edge they meet on
    }

    // A button: hover is focus, the hilight border and yellow pulsing text while it has it, MOVETO links.
    fn add_button { mut ui: ui::Ui, skin: Skin, panel: *Panel, tag: []u8, text: []u8 } -> bool {
        let c = find_control{ panel, tag } ifnull { return false }
        let id = ui::make_id{ ui, name = tag }
        let it = ui::press{ &ui, id, opts = ui::PressOpts{ focus_on_hover = true, .. } }
        ui::set_links{ &ui, id, links = ui::Links{ up = link_of{ ui, tag = c.up }, down = link_of{ ui, tag = c.down }, left = link_of{ ui, tag = c.left }, right = link_of{ ui, tag = c.right } } }
        let lit = it.focused or it.hovered
        let in_panel = get_panel_grid{ skin, panel }
        let place = snap_rect{ g = in_panel, x0 = c.x, y0 = c.y, x1 = c.x + c.w, y1 = c.y + c.h }
        let el = ui::begin_element{ &ui, id, axis = ui::Axis::row, box = ui::place_pixels{ rect = place } }
        let g = Grid{ scale = skin.scale, x = in_panel.x + c.x, y = in_panel.y + c.y }
        paint_border{ &ui, skin, g, b = if lit { c.hilight } else { c.border }, w = c.w, h = c.h }
        // The font is drawn at its design height times the scale as a whole pixel size, and the
        // line starts on a whole pixel: its measured width and height are pixels.
        let size = ui::scale_font_size{ size = c.font_height, scale = skin.scale }
        let tw = ui::measure_text{ &ui, font = c.font, size, text }
        let line = ui::measure_line{ &ui, font = c.font, size }
        let color = if lit { mul_alpha{ c = skin.lit_text, a = skin.pulse } } else { c.text_color }
        ui::paint_text{ &ui, font = c.font, size, x = (place.w - tw) / 2, y = (place.h - line.height) / 2, text, color }
        ui::end{ &ui, scope = el }
        return it.clicked
    }

    // A list that scrolls by whole rows, as the original's do: its scroll position is the widget's own
    // state, the wheel is taken only while the pointer is over it, and rows are placed, never flowed.
    fn begin_rows { mut ui: ui::Ui, skin: Skin, panel: *Panel, tag: []u8, count: i32, row_h: i32 } -> ui::List {
        let c = find_control{ panel, tag } ifnull { return ui::List{ scope = ui::Scope{ .. }, first = 0, last = 0 } }
        let id = ui::make_id{ ui, name = tag }
        let mut st = ui::load_state{ &ui, id }
        let visible = @as(i64, c.h / row_h)
        let max = if @as(i64, count) > visible { @as(i64, count) - visible } else { 0 }
        st.i[0] = st.i[0] - @as(i64, ui::take_wheel{ &ui, id })
        if st.i[0] > max { st.i[0] = max }
        if st.i[0] < 0 { st.i[0] = 0 }
        ui::store_state{ &ui, id, values = st }
        ui::describe{ &ui, id, role = ui::Role::list, label = tag, value = @as(f32, st.i[0]), flags = 0 }
        let mut box = ui::place_pixels{ rect = snap_rect{ g = get_panel_grid{ skin, panel }, x0 = c.x, y0 = c.y, x1 = c.x + c.w, y1 = c.y + c.h } }
        box.clip = true
        let scope = ui::begin_element{ &ui, id, axis = ui::Axis::column, box }
        return ui::List{ scope, first = @as(u32, st.i[0]), last = @as(u32, st.i[0] + (if max > 0 { visible } else { @as(i64, count) })) }
    }

    // A 3D view inside the panel's z-order: the host draws it between the UI passes on either side,
    // in the slot's rectangle, which is device pixels.
    fn add_view { mut ui: ui::Ui, skin: Skin, panel: *Panel, tag: []u8, slot: u32 } {
        let c = find_control{ panel, tag } ifnull { return }
        ui::add_host_slot{ &ui, slot, box = ui::place_pixels{ rect = snap_rect{ g = get_panel_grid{ skin, panel }, x0 = c.x, y0 = c.y, x1 = c.x + c.w, y1 = c.y + c.h } } }
    }
}

// The Gameplay options screen: what kotor's tag-keyed glue becomes.
fn show_gameplay_options { mut ui: ui::Ui, skin: kui::Skin, panel: *kui::Panel, mut settings: Settings } -> Action {
    let mut action = Action::none
    let p = kui::begin_panel{ &ui, skin, panel }
    kui::add_label{ &ui, skin, panel, tag = "LBL_TITLE", text = "Gameplay" }
    kui::add_view{ &ui, skin, panel, tag = "LBL_3DVIEW", slot = 1 }
    _ = kui::add_check{ &ui, skin, panel, tag = "CB_AUTOSAVE", value = &settings.autosave }
    if kui::add_button{ &ui, skin, panel, tag = "BTN_DIFFICULTY", text = "Difficulty" } { action = Action::pick_difficulty }
    if kui::add_button{ &ui, skin, panel, tag = "BTN_BACK", text = "Close" } { action = Action::close }
    ui::end{ &ui, scope = p }
    return action
}
```

The host side of a 3D view inside the UI, as the probe's `walk_passes` does it: each run of shapes up
to a `host` shape is one UI pass (a `ui_stage::Pass` once staged), then the host draws its view in the
slot's rectangle.

```
// printed by the probe for the screen above:
//   ui pass: commands 0..1
//   host slot 1 at 340,70
//   ui pass: commands 2..7
```

### 3.3 The rest of the public surface

The first form of these was compiled in the stub [compiled, a4]; the declarations of stages 0 to 7 are
the code's. Common options, all in logical units:

```
struct Insets { left: f32 = 0.0, top: f32 = 0.0, right: f32 = 0.0, bottom: f32 = 0.0 }    // a length a side, logical
fn inset { by: f32 } -> Insets                                  // the same length on every side
struct Size { kind: SizeKind = SizeKind::fit, value: f32 = 0.0, min: f32 = 0.0, max: f32 = NO_LIMIT, pixels: i32 = 0 }
const FIT: Size = Size{ .. }
const GROW: Size = Size{ kind = SizeKind::grow, .. }
fn fix { size: f32 } -> Size                                    // logical units
fn fix_pixels { size: i32 } -> Size                             // exactly that many device pixels
fn take { part: f32 } -> Size
struct Place { anchor_x: f32 = 0.0, anchor_y: f32 = 0.0, x: f32 = 0.0, y: f32 = 0.0 }
struct Box {
    width: ?Size = null, height: ?Size = null,
    padding: ?Insets = null, gap: ?f32 = null,
    align_x: ?Align = null, align_y: ?Align = null,
    fill: ?Color = null, border: ?SideColors = null, border_width: ?Insets = null, radius: ?Corners = null,
    clip: ?bool = null, opacity: ?f32 = null,
    place: ?Place = null,
    pixels: ?Rect = null,                                       // a placement in device pixels; it wins over width, height and place
    hit_outset: ?Insets = null,
}
fn place { x: f32, y: f32, w: f32, h: f32 } -> Box              // logical units
fn place_pixels { rect: Rect } -> Box                           // device pixels, taken as they are
struct Opts { id: []u8 = "", box: Box = Box{ .. }, enabled: bool = true, tip: []u8 = "", tab_stop: bool = true, shortcut: Shortcut = Shortcut{ .. } }
// tab_stop false: Tab passes it by; shortcut: a key that works it (a menu item shows it) when no widget took the key
struct Range { min: f32 = 0.0, max: f32 = 1.0, step: f32 = 0.0, digits: u32 = 2 }
struct TextRules { hint: []u8 = "", max_chars: u32 = 0, password: bool = false, filter: ?fn{ c: u32 } -> bool = null }
struct WindowOpts { x: f32 = 40.0, y: f32 = 40.0, width: f32 = 360.0, height: f32 = 0.0, movable: bool = true, resizable: bool = true, closable: bool = true }
struct TextBuf { bytes: []mut u8, len: usize }
```

A clipping element with a radius clips its children to the rounded shape (the clip table's rounded
entry).

The conversions, which the core applies to every declaration and a widget calls for a length of its
own (the rules are section 2.0's table):

```
fn get_scale { ui: Ui } -> f32                                  // device pixels a logical unit this frame
fn to_pixels { ui: Ui, length: f32 } -> i32                     // a length: nearest pixel, never 0 unless 0
fn to_pixel_position { ui: Ui, position: f32 } -> i32           // a position: nearest pixel
fn to_pixels_f32 { ui: Ui, length: f32 } -> f32                 // a radius, a line: scaled, not rounded
fn to_font_size { ui: Ui, size: f32 } -> i32                    // a whole pixel size, at least 1
fn scale_font_size { size: f32, scale: f32 } -> i32             // the same rule at a scale, for code with no Ui (kui)
fn to_pixel_sides { ui: Ui, insets: Insets } -> Sides
fn to_pixel_corners { ui: Ui, corners: Corners } -> Corners
```

Primitives, which the stock widgets and kui are both built from. Everything a `paint_*` call takes is
device pixels in the open element's own coordinates, and everything the core answers is device pixels:

```
struct Scope { depth: u32 = 0, open: bool = false }
fn make_id { ui: Ui, name: []u8 } -> Id
fn push_id { mut ui: Ui, name: []u8 } -> Scope
fn push_key { mut ui: Ui, key: u64 } -> Scope
fn begin_element { mut ui: Ui, id: Id, axis: Axis, box: Box } -> Scope
fn end { mut ui: Ui, scope: Scope }
fn add_text { mut ui: Ui, text: []u8, style: TextStyle, box: Box }                 // flowed, wrapped or ellipsized
fn add_host_slot { mut ui: Ui, slot: u32, box: Box }
fn paint_rect { mut ui: Ui, rect: Rect, style: RectStyle }                         // relative to the open element; whole pixels
fn paint_image { mut ui: Ui, rect: Rect, image: Image, uv: Uv, tint: Color, quarter: u8, angle: f32, blend: Blend }
fn paint_region { mut ui: Ui, rect: Rect, region: Region, tint: Color }            // a sprite or an atlas entry
fn paint_rounded_image { mut ui: Ui, rect: Rect, region: Region, tint: Color, radius: Corners }
fn paint_text { mut ui: Ui, font: Font, size: i32, x: i32, y: i32, text: []u8, color: Color }   // a whole pixel size and position
fn paint_line { mut ui: Ui, x0: f32, y0: f32, x1: f32, y1: f32, width: f32, color: Color, cap: Cap }   // pixels, may be fractional
struct Icon { code: u32 = 0 }                                   // a character of the icon font: ui::lucide::x, ...
fn paint_icon { mut ui: Ui, icon: Icon, size: i32, rect: Rect, color: Color }      // at a pixel size, its em square centred in rect
fn add_icon { mut ui: Ui, icon: ?Icon, size: f32, color: Color }                   // an element `size` units square; empty with null
struct PressOpts { enabled: bool = true, focusable: bool = true, focus_on_hover: bool = false, button: u8 = 0, tab_stop: bool = true }
struct Interaction {
    id: Id,
    hovered: bool = false, entered: bool = false,
    pressed: bool = false, held: bool = false, clicked: bool = false, clicks: u8 = 0,
    focused: bool = false,
    drag_x: i32 = 0, drag_y: i32 = 0,                           // device pixels from where the press was
}
fn press { mut ui: Ui, id: Id, opts: PressOpts } -> Interaction
struct Links { up: ?Id = null, down: ?Id = null, left: ?Id = null, right: ?Id = null }
fn set_links { mut ui: Ui, id: Id, links: Links }
fn set_focus { mut ui: Ui, id: Id }
fn is_focused { ui: Ui, id: Id } -> bool
fn take_wheel { mut ui: Ui, id: Id } -> f32
struct Slide { x: f32 = 0.0, y: f32 = 0.0 }
fn take_slide { mut ui: Ui, id: Id } -> Slide
fn take_pinch { mut ui: Ui, id: Id } -> f32
fn take_key { mut ui: Ui, key: Key, mods: u8 } -> bool
fn get_pointer { ui: Ui } -> Point                                                 // Point{ x: i32, y: i32 }: device pixels
fn get_time { ui: Ui } -> f32
fn get_hover_time { ui: Ui, id: Id } -> f32
fn get_rect { ui: Ui, id: Id } -> ?Rect                                            // last frame's, in device pixels
fn measure_text { mut ui: Ui, font: Font, size: i32, text: []u8 } -> i32           // at a pixel size; whole pixels, rounded up
fn measure_line { mut ui: Ui, font: Font, size: i32 } -> LineBox                   // a line's height and ascent, whole pixels
fn begin_overlay { mut ui: Ui, front: bool } -> Scope
fn begin_modal { mut ui: Ui, id: []u8, opts: Opts } -> Scope
fn describe { mut ui: Ui, id: Id, role: Role, label: []u8, value: f32, flags: u8 }
struct Node { id: Id, role: Role, rect: Rect, flags: u8, value: f32, label: []u8, path: []u8 }
fn find_node { ui: Ui, path: []u8 } -> ?Node
```

How a widget is written on this, in three lines: it declares its element with a `Box` in logical units
(sizes and paddings from the theme go in as they are); for what it paints inside, it takes its pixels
from the core (`ui::to_pixels{ ui, length = ui.theme.padding }`, `measure_text`, last frame's
`get_rect`) and does its arithmetic in integers; and where it centres something it halves the spare
pixels and rounds down, as the layout does. `ui/tests/layout/placed.ctx` (`show_button`, `scale_rect`)
is that pattern in the tests.

**Icons.** The stock marks were lines, so that they needed no font and no picture; the owner then
chose Lucide's icon font for them and for every icon a program draws (section 12.8). An icon is a
character of the theme's icon font, drawn as text, centred in its rectangle by the text rule. A
program with no icon font (kotor's, whose text is glyph tables) still gets the stock marks: check,
x, the four chevrons and the vertical ellipsis are drawn as round-capped lines at fractions of the
icon's square, the one shape not on the pixel grid; any other icon draws nothing. A radio button's
dot and a slider's knob are rectangles with every radius half their size: Lucide's glyphs are
outlines, and a filled disc reads better at a mark's size.

**On names.** Every function is a verb or verb phrase (decided): `begin_*` and `end` for containers,
`add_*` for a widget or element that the call adds to this frame's tree, `paint_*` for drawing in the
open element, `take_*` for something consumed, and `make_*`, `push_*`, `set_*`, `get_*`, `find_*`,
`load_*`, `store_*`. `add_` matches `render::add_quad`.

---

## 4. Backends and the host

A backend is an ordinary library with its own namespace that draws a `ui_stage::Staged`. The
conventional shapes (compiled as a contract check in a4):

```
fn open ... -> !Device                                                     // per backend: what it needs to start
fn create_image { mut dev: Device, width: u32, height: u32, rgba: []u8, smooth: bool } -> !ui::Image
fn update_image / free_image
fn render { mut dev: Device, staged: *ui_stage::Staged } -> !
fn read_pixels { mut dev: Device, into: []mut u8 } -> !                    // RGBA8, top row first, for screenshots
```

| Backend | Shaders | Plan |
|---|---|---|
| Recorder | none: writes text | stage 0 (shapes), stage 2 (staged) |
| OpenGL 4.1 core | the four ported pairs, as GLSL | stage 3 |
| Vulkan | the same four pairs, as SPIR-V | specified in 4.4, not staged (the owner's decision) |
| Metal | ZGF's four `.gen.metal` files | specified in 4.5, not staged |
| kotor's renderer (`kotor/lib/render_gl`) | the four ported pairs, from `ui/gl/glsl` | stage 15 (section 8.1) |

### 4.1 Recorder (`ui/record`, `ui_rec`)

Writes a draw list as text, one shape a line, into its own byte sink (with its own `#write` functions,
so numbers are fixed-point and stable), then the clip table and the node list as an indented tree. From
stage 2 it also writes a `Staged`: the draws with their kinds, counts, images and blends, which is how
batching is pinned by golden files. It has no device. The format, in device pixels: what the list holds
as whole pixels is written as an integer (the frame's size, rectangles, text positions and sizes,
border widths) and cannot print a fraction; radii, a line's end points and width, uv and angles are
floats with up to four digits.

```
frame 1200x900
clip 1 24,24 600x450 round 24,24 600x450 r=12
rect 24,24 180x42 fill=30343EFF radius=6,6,0,0 border=2,2,0,2 404552FF,404552FF,00000000,404552FF clip=1
text 36,33 font=0 size=24 E4E7EDFF clip=1 "Add"
image 15,15 48x48 img=3 uv=0,0,1,1 tint=FFFFFFFF quarter=1 angle=0 radius=0,0,0,0 blend=alpha clip=0
line 60.5,90 78,108.25 width=1.5 cap=round E4E7EDFF clip=0
host 1 480,90 420x540
```

### 4.2 OpenGL 4.1 core (`ui/gl`, `ui_gl`)

A port of the structure of ZGF's `OpenGlRenderedCanvas` [read: 560 lines].

- `ui_gl::open{ get_proc, realloc, &heap, ... }` takes a bound function that looks up GL symbols, so
  the backend does not depend on a host. It holds its GL functions in a device-owned capability struct,
  as kotor's `gl::Gl` does [read], which is also ZGF's stated lesson about static GL entry points. Its
  own binding of about 45 functions lives in `ui_gl`.
- Four programs, each with the unit quad and one instance buffer whose attribute layout is the instance
  struct. The clip table and the canvas block are uniform blocks bound by `glUniformBlockBinding`,
  since GLSL 410 has no `binding` qualifier [read: `canvas_rect.frag.glsl`].
- Draws use a base instance where the driver has it and re-point the instance attributes per draw where
  it does not (GL 4.1 on macOS), as ZGF does [read: `OpenGlRenderedCanvas.cs:232`].
- Blending keeps destination alpha as real coverage (separate alpha factors) [read: the same file];
  an additive draw swaps the colour factors.
- The atlas is an R8 texture updated by dirty rectangle; a program's images are RGBA8.
- `ui_gl::render` draws every pass; `ui_gl::render_pass{ &dev, staged, pass }` draws one, for a program
  that draws its own 3D between them.

### 4.3 The SDL host (`ui/sdl`, `ui_sdl`)

Its own library, with its own SDL2 binding (decided). A program that runs on something else writes the
same three things for its platform and uses none of this.

- A window with an OpenGL 4.1 core context (`open_gl_window`, `get_gl_proc`, `swap`). A window with a
  Vulkan surface (`open_vulkan_window`, `get_vulkan_extensions`, `create_vulkan_surface`) belongs to
  the Vulkan specification (section 4.4).
- `to_event{ event, pointer_scale } -> ?ui::Event`: SDL's events as the core's, pointer positions in
  device pixels (SDL's window coordinates times the drawable's pixels a window coordinate, which is 1
  where the program is DPI aware and 2 on a Retina display), keys as `ui::Key`.
- `apply_requests{ &host, requests, pointer_scale }`: the system cursor, text input on and off with
  its rectangle (device pixels, back into window coordinates), the clipboard (set on `copy`, an
  `Event::paste` pushed on `paste`).
- `get_sizes{ zoom } -> Sizes{ width, height, scale, pointer_scale }`: the drawable in device pixels
  and the scale (the monitor's times the zoom), which `make_frame{ sizes, dt }` puts into a
  `ui::FrameInfo`; a clock for `dt`; and a wait-for-event call for programs that draw only when
  something happened.
- About 350 lines, written against SDL2's headers; kotor's `sdl.ctx` shows the binding style [read].
- Several windows, the pointer across them, owners, previews and monitors are section 12.5, which
  also has the desk (`ui/desk`): what every program on this host shares (options, the event-driven
  loop over a Ui a window, scripts, pictures).

### 4.4 Vulkan (`ui/vulkan`, `ui_vk`): specified, not staged

**Built since, outside `ui/`:** the game engine draws a `Staged` in its own Vulkan renderer
(`engine/render_vk/ui.ctx`; the four shader pairs ported to Slang in `engine/shaders/ui_*.slang`;
`engine/render_vk/PIPELINE.md`, UI pass), as section 8.1's kotor adapter does in OpenGL: a renderer that
owns its frame takes the staged level, not a backend package. What that port measured, for whoever
builds `ui/vulkan`: the same list gives the same colours as `ui/gl` to **1 level on a few antialiased
edge pixels a picture** and no closer, because a Vulkan framebuffer is top row first and the same
triangles are interpolated mirrored (drawn upside down and flipped back, 16 of 16 pictures were
identical); and it found one real difference, `canvas_shape.frag` taking `fwidth` after its clip
discards, which is fixed in the GLSL. `ui/vulkan` itself stays unbuilt: no program without a renderer
of its own needs it.

The owner decided to build OpenGL only ("can we just skip vulkan for now and only build opengl?"), so
stage 14 is excluded from this plan: the Khronos validation layer is not installed on this machine (the
table below), and nothing consumes a second backend yet. What follows is the backend's specification for
when it is taken up, as section 4.5 is Metal's: a second GPU backend, drawing the same `Staged` with the
same shader sources compiled to SPIR-V.

**What is on this machine** [run]:

| Present | |
|---|---|
| The loader | `vulkan-1.dll` 1.4.341 in System32; MSYS2's import library `libvulkan-1.dll.a`. A ctxlang program linked it, made an instance and listed the devices [compiled and run, a8]. |
| A device | NVIDIA GeForce RTX 4090, API 1.4.351, with `VK_KHR_surface` and `VK_KHR_win32_surface`. |
| The shader compiler | `glslc` (shaderc 2025.2), `glslangValidator` and `spirv-cross` in MSYS2. All eight ported shader files compile to SPIR-V [compiled, `spv`]. |
| SDL's Vulkan support | MSYS2's SDL2 import library exports `SDL_Vulkan_CreateSurface`, `SDL_Vulkan_GetInstanceExtensions` and `SDL_Vulkan_GetDrawableSize`. |
| A capture tool | The RenderDoc layer is installed. |

| Missing | What to install |
|---|---|
| The Khronos validation layer (`VK_LAYER_KHRONOS_validation` is not among the layers `vulkaninfo` lists) | MSYS2 package `mingw-w64-x86_64-vulkan-validation-layers`, or the LunarG Vulkan SDK. Stage 14 should not start without it: a Vulkan backend written without validation is wrong in ways that show only on another driver. |
| The Vulkan headers (no `include/vulkan`) | MSYS2 package `mingw-w64-x86_64-vulkan-headers`. ctxlang does not read them; they are the reference the hand-written binding is checked against. |

I installed neither.

**Design.**

- The program makes the instance with the extensions the host asks for, the host makes the surface,
  and `ui_vk::open{ instance, surface, ... }` picks a device and queue family and makes the device, the
  swapchain, one render pass with a colour attachment and no depth, and the framebuffers.
- Five pipelines: rectangle, glyph and shape with alpha blending, image with alpha and image with
  additive blending. Each has two vertex bindings: the unit quad per vertex, the instance struct per
  instance, with attribute formats that match the struct (colours as 32-bit unsigned integers).
- The viewport has a negative height (core since Vulkan 1.1), so ZGF's projection and y-up canvas
  space apply unchanged. `gl_FragCoord` is the one place that differs, handled in the shader source
  (section 2.6).
- Descriptor set 0 holds the canvas block and the clip block, rewritten each frame. Set 1 holds one
  sampled texture: the atlas for glyph draws, or an image for image draws. Each image gets its set when
  it is created.
- Instance buffers are host-visible and stay mapped, one per kind per frame in flight.
- A draw is `vkCmdDraw(6, count, 0, first)`: the first instance is part of core Vulkan, so there is no
  fallback path.
- `ui_vk::render` acquires, draws every pass and presents. `ui_vk::record{ &dev, staged, pass, cmd }`
  records one pass into a command buffer the program owns, inside its render pass, for a program with
  its own Vulkan renderer.
- An offscreen target with readback serves `read_pixels`.
- The swapchain and the offscreen target use a UNORM format, so colours match the OpenGL backend's.
- The binding is hand-written in `ui/vulkan/vulkan.ctx`: about 70 functions and 40 structs.

### 4.5 Metal: specified, not staged

Reason: it cannot be built or tested on this machine. The source to port is ZGF's own Metal backend:

- `ZGF.Gui.Metal/MetalRenderedCanvas.cs` (423 lines), `MetalSharedResources.cs` and
  `MetalImageManager.cs` for the structure: one render pipeline per kind, shared-storage instance
  buffers grown geometrically and bound at encode time, the clip table in a buffer bound to the fragment
  functions, `drawPrimitives:vertexStart:vertexCount:instanceCount:baseInstance:` per draw [read].
- `ZGF.Gui.Metal/Assets/Shaders/canvas_rect.gen.metal`, `canvas_glyph.gen.metal`,
  `canvas_image.gen.metal` and `canvas_shape.gen.metal` for the shaders. They are generated from Slang
  sources that live in ZGF's sandbox repository, so the generated files are what is ported.
  `canvas_shadow.gen.metal` is left out with the shadow.
- ZGF's plan records one open fault in that backend: shared-storage textures fail on Intel and AMD
  Macs. A port inherits it unless it uses managed storage there.
- The Objective-C runtime is called through `objc_msgSend` cast to a typed C function pointer per
  selector. Casting a C function pointer to a typed one and calling it works in ctxlang [compiled and
  run, a2].
- Fonts need nothing new: FreeType and HarfBuzz build on macOS, and the atlas is one R8 `MTLTexture`.

### 4.6 kotor's renderer (`kotor/lib/render_gl`, `kotor/lib/ui_kotor`)

Section 8.1: kotor's OpenGL backend draws a `Staged` with the four ported pairs, through its own GL
binding.

---

## 5. Widget inventory by stage

| Stage | Package | Widgets and primitives |
|---|---|---|
| 5 | core | `begin_element`, `end`, `add_text` (single line), `paint_rect`, `paint_image`, `paint_region`, `paint_rounded_image`, `paint_text`, `paint_line`, `add_host_slot`, `place`, `push_id`, `push_key` |
| 6 | core | flow sizing (`FIT`, `GROW`, `fix`, `take`), alignment, wrapped and ellipsized `add_text` |
| 7 | core | `press`, `take_wheel`, `take_key`, focus and tab order, `set_links`, hover-focus, `load_state`, `store_state`, `keep_state`, `animate`, `describe`, `find_node` |
| 8 | core | `begin_overlay`, `begin_modal`, popup layer, window layer order, tooltip layer, `begin_scroll` with bars, virtual range helper |
| 9 | widgets | `paint_icon` (the stock marks), `add_label`, `add_button`, `add_checkbox`, `add_radio`, `add_slider`, `add_progress`, `add_image`, `add_separator`, `add_spacer`, `begin_row`, `begin_column`, `begin_panel`, `add_tooltip`, the two themes |
| 10 | widgets | `add_text_field` (caret, selection, clipboard, undo, hint, password, filter, maximum length), `add_number` (type or drag) |
| 11 | widgets | `begin_window` (move, resize, collapse, close, bring to front), `begin_popup`, `open_popup`, `close_popup`, `begin_dialog` (modal card), `begin_menu_bar`, `begin_menu`, `add_menu_item`, context menu, `add_combo`, drag and drop (`begin_drag`, `accept_drop`, ghost in the front overlay) |
| 12 | widgets | `begin_list` and `begin_list_row` (virtual, selection, activation), `begin_tree_node`, `begin_tabs` and `begin_tab`, `begin_table` with `begin_table_row` and `next_cell` (fixed and grow columns, header, virtual rows), `add_plot` (line plot of `[]f32`), `add_color_edit` (swatch, channel sliders, hex field) |
| 12.1 | core, widgets, sdl | the new theme roles, `set_theme`, `get_system_theme`, `Event::theme_changed` |
| 12.2 | l10n | `.ftl` messages, `l10n::generate`, `tr::*` accessors, `Lang` and `pick`, CLDR plurals and numbers, `en-XA`, `get_preferred_languages` |
| 12.3 | widgets | `begin_split`, `next_split_part`, `SplitSize` (`keep` or `share`), `SplitOpts` |
| 12.4 | widgets | `DockLayout`, `DockPlace`, `DockOpts`, `begin_dock`, `next_dock` (`dock.step`), `set_dock_tab`, `begin_dock_tab_menu`, `focus_dock_tab`, the layout calls (`add_dock_tab`, `move_dock_tab`, `close_dock_tab`, `show_dock_tab`, `set_dock_size`, `set_keep_when_empty`, `keep_dock_tabs`, `find_dock_fault`, `place_dock_nodes`), `write_dock`, `read_dock`; core: `push_key_at`, `is_pressed` |
| 12.5 | sdl, desk | several windows, each with its `Ui` and scale (`Window`, `MAIN_WINDOW`, `add_window`, `remove_window`, `show_window`, `make_current`, `Routed`); `get_screen_pointer`, `find_window_at`, `to_window_pixels`, `to_screen_point`, `set_owner`, `open_preview_window`, `Monitor`, `Placement`, `place_window`, `get_window_placement`, `put_window`; ui_desk: `Options`, `open`, `run` (`Turn`, `Reply`), `add_window`, `write_shot` |
| 12.6 | widgets, sdl, desk | floating dock windows: `float_dock_tab`, `return_dock_tab`, `close_dock_root`, `move_dock_root`, last places (`tab_last`), `places`, save version 2; hidden tabs (`hide_dock_tab`, `reveal_dock_tab`, `keep_dock_tab_hidden`, save version 3); `DockWindows`, `DockCarry`, `DockOpts.windows`, `add_dock_outline`, `find_drag`, the menu's Open in a new window and Dock back; `ui::Placement`; ui_sdl: `watch_title_bar`, `follow_title_drag`, `find_window_below`; ui_desk: `Docks`, `open_docks`, `follow_docks`, `take_docks_event`, `follow_theme`, `write_dock_shots`; `ui_fonts::make_text_ui`, `ui_sdl::bring_window_forward` |
| 12.8 | widgets, fonts, tools | `ui::Icon`, `ui::lucide::*` (generated), `paint_icon`, `add_icon`, `Opts.icon`, `Theme.icons`; `ui_fonts::add_icon_face`, `ui_desk::add_icons` |
| 12.9 | core, widgets, sdl, desk | `ui::Cursor` (`resize_nwse`, `resize_nesw`, `crosshair`, `not_allowed`, `wait`, `progress`, `grab`, `grabbing`), `hold_cursor`, `show_busy`; every stock widget's look; ui_sdl: `Looks`, `show_cursor`, `decide_cursor_window`, `note_pointer`, `find_cursor_font`, `draw_cursor_image`, `measure_cursor`, `get_cursor_scale`, `get_system_cursor`, `get_cursor_icon` |
| 12.10 | sdl, desk | `ui_sdl::Waking`, `Waker`, `make_waker`, `wake`, `Event::woken`, `FOREVER`, `get_sooner`, `count_wait_ms`; ui_desk: the wait with no end (`Desk.most`), the wake as a turn's event, `ask_tick` |
| 12.11 | core, gallery | the row list: `RowCache` (`make_row_cache`, `insert_rows`, `remove_rows`, `sync_rows`, `touch_row`, `forget_row_heights`, `pin_rows`, `scroll_to_row`, `reveal_row`, `count_rows`, `get_row_height`, `find_row_top`), `begin_row_list` (`RowList`: `pinned`, `near_top`), `begin_list_item`; the long text: `TextLines` (`make_text_lines`, `count_text_lines`), `add_long_text`; the gallery's list page; widgets: `TreeGuides`, `add_tree_guides`, `add_tree_indent` (a tree drawn as rows: zultree's Threads, its transcript's foldouts of steps) |
| 12.13 | core, widgets, sdl, gallery | the multi-line editor: `TextEdit` (the program's: `make_text_edit`, `free_text_edit`, `get_edit_text`, `set_edit_text`, `insert_edit_text`, `select_edit_text`, `clear_edit_history`; `most`, `history_most`), `EditorRules` (`EnterKey`, `TabKey`), `add_text_editor` (`Editing`: `submitted`, `changed`, `up_at_top`, `down_at_end`), its context menu; core: `text::Change`, `note_change`, `text::find_line`, `splice_text_lines`, `break_long_text`, `add_edited_text` (`EditMarks`), `find_text_line`, `locate_text_caret` (`TextCaret`), `pick_text_line`, `get_hover`, `get_hot`, `count_typed`, `count_paste`, `get_typed`, `get_paste`, `carry_input`, `Capacity.paste`, `give_heap` (copy and paste buffers grown on demand), `copy_text` into the copy buffer, `copy_whole_text`; sdl: a paste of any length; the gallery's editor page |
| 12.14 | core, widgets, fonts, desk, sdl, markdown, gallery | markdown: `ui_md::Doc` (`make_doc`, `free_doc`; `colors`, `line_breaks`), `add_markdown`, `add_selectable_markdown` (`Shown`: `link`, `copied`), `Colors` (the colouring hook); core: `FontStyles`, `FontStyle`, `get_style_font`, `Theme.styles`, `text::Run`, `RunLine`, `Spot`, `Breaker`, `feed_unit`, `wrap_runs`, `LongPlace`, `LongView`, `find_long_place`, `begin_long_view`, `end_long_view`, `DrawnText`, `DrawnPoint`, `DrawnPick`, `begin_drawn_text`, `get_drawn_point`, `pick_drawn_text`, `take_drawn_range`, `add_drawn_part`, `end_drawn_text`; ui_fonts: `StyleFaces`, `add_style_faces`, `make_text_ui`'s `styles`; ui_desk: `add_styles`; ui_sdl: `open_url`; the gallery's markdown page |
| 12.15 | core, widgets, markdown, code, gallery | coloured code: `ui::CodeRole`, `CodeColors` (`Theme.code`), `CodeSpan`, `CodeState`, `get_code_color`, `get_seen_color`, `find_code_role`, `CODE_ROLES`, the code pairs of `list_contrast_pairs` (field and selection); ui_md: `Colors`, `set_colors`, `Coloring` (kept with the layout: `Line.color`, `Doc.colorings`, `Doc.code_spans`, `Doc.colored`); ui_code: `color_code_line`, `to_code_role`, `get_span_color`, `to_code_state`, `from_code_state`; md: `Doc.grown`; syntax (outside ui/): `Kind`, `Span`, `Lang`, `State`, `Resume`, `Lexed`, `lex_line`, `lex_line_from`, `collect_spans`, `find_lang`, `find_lang_for_path`, `get_kind_name`, `Text(S)` (`make_text`, `set_text`, `grow_text`, `edit_text`, `get_spans`, `get_line_range`, `get_line_state`, `count_lines`, `find_line_of`, `free_text`; `lexed`, `lexed_bytes`, `moved`); the gallery's markdown page's code |
| 12.16 | core, widgets, sdl, desk, test, picture, gallery | pictures in: `Event::paste_image`, `drop_begin`, `drop_file`, `drop_end`, `Requests.paste_image`; `PastedImage`, `ask_paste_image`, `has_paste_image`, `take_paste_image`, `EditorRules.images`, `Editing.image`; `FileDrop`, `FileTarget`, `accept_file_drop`, `take_file_drop`, `is_dragging_files`, `get_drop_path`, `MAX_DROP_TARGETS`; textures by ticket: `ask_image`, `take_image` (`ImageAnswer`), `cancel_image`, `release_image`, the host's `take_upload` (`Upload`), `finish_upload`, `take_release`, `MAX_UPLOADS`, `MAX_RELEASES`; ui_sdl: the clipboard's pictures (Windows, macOS, X11), the drop events; ui_desk: `make_images`; ui_test: `set_clipboard_image`, `drop_files`, the driver's stand-in textures, the script's `drop`; ui_pic: `Picture`, `Rendition`, `Fit`, `read_picture`, `free_picture`, `fit_picture`, `add_thumbnail`, `add_picture_view`; image (outside ui/): `Pixels`, `Kind`, `Limits`, `decode`, `find_kind`, `fit_size`, `scale_pixels`, `encode_jpeg`; png: `read_size`, `decode_rgba`, `encode_compressed`; the gallery's images page |
| 12.17 | sdl, desk, gallery | desktop notifications: ui_sdl `NoticeApp`, `Notice`, `Shown`, `name_app`, `start_notifications`, `show_notification`, `stop_notifications`, `count_notices` (`NoticeCounts`), `Event::notice_clicked`, the table (`Notices`, `NoticeSlot`, `NoticePick`, `pick_notice`, `commit_notice`, `keep_notice`, `find_notice`, `MAX_NOTICES`, `NOTICE_TAG_MOST`), the click as an SDL event (`make_notice_click`, `make_click_event`, `push_notice_click`, `find_notice_click`, `note_click`), `write_toast_xml`, `widen_utf8`, `narrow_utf16`, Windows' `ComBox`, `make_activator_clsid`, `write_guid_text`, the D-Bus messages (`write_notify_call`, `write_close_call`, `read_bus_message`, `BusMessage`, `take_bus_notice`), macOS's `list_osascript_args`, Windows' toasts through WinRT (notify_windows.ctx), macOS's (notify_macos.ctx), the Linux server's (notify_linux.ctx), `bring_window_forward` restoring a minimised window; ui_desk: `Options.notices`, `notify` (`Notified`), `decide_notice`, `is_app_focused`, a click's window brought forward, `get_time`; l10n: `# @arg n: u64` (`Arg::uint`); the gallery's notices page |
| 12.12 | core, widgets, desk, gallery | selectable text: `TextSpot` (`END_PART`, `END_AT`), `TextSelection` (`make_text_selection`, `has_selection`, `clear_selection`, `select_all`), `SelectOpts` (`focus`, `first`), `Selecting`, `begin_selection`, `end_selection`, `add_selectable_text`, `add_selectable_long_text`, `copy_selection`, `get_row_keys`, `Capacity.copy`, `ProblemKind::selection_misused`; `press_over`; `KeyStroke.after_press`; `text::pick_unit`, and the words and characters moved from the text field (`text::step_char`, `find_word`, `find_paragraph`, `snap_caret`, ...); widgets: `add_selection_menu`; the gallery's list page selectable |
| 16 | kui (kotor) | panel placement modes, border painter, label, button, check and toggle, slider, progress, list with prototype rows and scroll bar, text block with the original's wrap rules, 3D view slot, tooltip |

The stock set (stages 9 to 12) is what ordinary desktop software is built from: windows and dialogs,
a menu bar and context menus, text and number entry with selection and the clipboard, lists, trees,
tabs and tables. Rounded panels, tabs rounded on top only, and joined button groups come from the
per-corner radius; separators and underlined tabs from the per-side border. Two samples show the set.
The gallery shows every widget in both themes. The tasks application (stage 13) is a normal desktop
program: a font it loaded, a resizable DPI-aware window, menus, a dialog, and no frames drawn while
idle. kui (stage 16) is the games counterpart: the same primitives with every look taken from textures.

Excluded from the stock set, each with its reason:

- Table column resizing and sorting: the table is for inspectors and logs, which need neither.
- A colour picker square: it needs gradients, which are not in the seam.
- Range slider, segmented control, spinner: no consumer; each is a short composition of the primitives.

---

## 6. Testing

### 6.1 Strategy

Tests are the language's `#test` fns, checked with `@expect` and run by `ctxc test` (ctxlang
spec section 20), each in a process of its own: a failure is one line, `FILE:LINE: fail: NAME:
TEXT: LEFT OP RIGHT`, at the check. They live in a package per area under `ui/tests/<name>/`, a
program whose `build.ctx` adds the directories it tests, `ui/test` and `ui/tests/support`, and links
what they need (SDL2, FreeType, HarfBuzz). They are not beside the code they test: `add_sources`
adds a directory and everything below it, and a test is checked in every build of a program that
has its file, so tests and their helpers inside `ui/core` would be compiled into the samples, kotor
and its tools. One `#test` is one coherent case, named for what it checks; a case run at several
scales or in both themes is a test for each. The shared helpers that take a `Test` or exist only
for tests are `ui/tests/support` (namespace `ui_check`), which no program adds; `ui/test` keeps the
scripted driver, the script reader and the test font, which the samples use too.

**The test font.** `ui_test::make_test_font` builds a glyph table in code [compiled and run, a4]: 95
cells of 8 by 16 for the printable ASCII characters, each cell's coverage a frame with the character's
bits as marks inside it, so glyphs differ from one another. Every metric is fixed (advance 8, line
height 16), so layout goldens are the same on every machine, and no font file exists anywhere under
`ui/` for the core's tests. Text in it is not readable, which is why screenshots meant to be looked at
use an outline font from stage 4 on.

Four kinds of check:

1. **Unit checks** on pure functions: ids, formatting, wrapping, glyph placement, layout arithmetic,
   atlas packing, batching.
2. **Golden draw dumps.** A test builds a UI, runs frames, and compares `ui_rec`'s text of the draw
   list with a file under `ui/tests/<name>/golden/`. The staged level is pinned the same way: its dump
   lists the draws, so a change that breaks batching shows as a diff. On a mismatch the test prints the
   first differing line both ways and writes `<name>.actual.txt` beside the golden (ignored by git);
   the check is `@expect(&t, ui_check::compare_golden{ ... })`, so the failure's line is the test's.
   `ctxc test PACKAGE -- --update-goldens` rewrites the goldens after an intended change (the
   argument reaches every test through `test::args`); a golden is found from the test's own directory
   (`test::dir`), so a package runs from any working directory; the
   reviewer reads the git diff of the golden files. This pins a widget's look without pixels (ZGF's
   `StockLookTests`).
3. **Scripted interaction** through `ui_test::Driver`, which is a host: it steps frames with a fixed
   `dt`, pushes pointer, key and text events, and addresses widgets by node path
   (`click{ &d, path = "tasks/add" }` finds the node's rectangle from the last frame, then moves,
   presses and releases over three frames). Checks read application state, `find_node` flags and
   values, and the requests (cursor, clipboard, text input).
4. **Screenshots from a real backend.** The OpenGL backend with a hidden window renders a hand-built
   conformance list (every shape, radii and borders that differ per corner and side, a rounded clip,
   lines at angles, quarter turns, additive, text at scales 1, 1.5 and 2) and the gallery to PNG under
   `ui/out/` (ignored by git), written by the root `png` package. The implementing agent looks at
   the PNG with the Read tool, as kotor's rule 6 requires. PNGs are not compared byte for byte within
   one backend, because GPUs differ. The conformance check between backends, which ZGF's own plan lists
   as not built, is between `ui_gl` and kotor's renderer: `kotor/tools/uispike --against` counts the
   pixels of the gallery that differ from demo_gl's picture (stage 15). A Vulkan backend would be held
   to the same check (section 4.4).

Every test also asserts, after each frame, that nothing was dropped and no problem was recorded.

**What a machine may lack.** The font tests need a system font and the screenshots an OpenGL window.
A test that needs either finds out at its start and skips itself with `test::skip`
(`ui_check::get_latin_font`, `get_cjk_font` and the shots package's `skip_without_gl_window`): the
runner prints `FILE:LINE: skip: NAME: REASON` and counts it as skipped in its summary, never as
passed or failed, and exits 0 (`--no-skips` makes it 1, for a machine that must lack nothing). Only a
missing font file or a window SDL cannot open skips a test; a failure of `ui_gl` or `ui_fonts` is the
test's own.

Rules that keep the tooling honest: no Python in any test path (the driver, the script reader and the
golden compare are ctxlang). The one script that writes ctxlang is the shader embedder, which copies
bytes into data literals and never reads ctxlang.

### 6.2 Commands

In Git Bash (the wrapper builds the compiler on first use), from any working directory; the paths
below are from the repository root:

```
kotor/tools/ctxc test ui/tests/draw                    # stage 0: draw list, recorder, formatting
kotor/tools/ctxc run kotor/tools/uicompat              # stage 0 on: ui's libraries built beside kotor's
kotor/tools/ctxc test ui/tests/text                    # stage 1
kotor/tools/ctxc test ui/tests/stage                   # stage 2: instances, atlas, batching
ui/tools/build_shaders --check                         # stage 3: generated shader files match ui/shaders
kotor/tools/ctxc test ui/tests/shots                   # stages 3 and 4: ui/out/conformance-gl.png, text-gl.png (UI_SHOTS_DIR)
kotor/tools/ctxc test ui/tests/fonts                   # stage 4: FreeType and HarfBuzz (UI_FONT, UI_CJK_FONT)
kotor/tools/ctxc test ui/tests/layout                  # stages 5 and 6
kotor/tools/ctxc test ui/tests/input                   # stage 7
kotor/tools/ctxc test ui/tests/layers                  # stage 8
kotor/tools/ctxc test ui/tests/widgets                 # stages 9 to 12
kotor/tools/ctxc test md/tests                         # 12.14: md, the CommonMark spec's examples, GitHub's extensions, streaming
kotor/tools/ctxc test ui/tests/markdown                # 12.14: markdown shown: goldens, selection, links, code blocks, streaming, a megabyte; 12.15: code coloured
kotor/tools/ctxc test syntax/tests                     # 12.15: syntax (outside ui/): golden token dumps, edits read as whole, states over lines, names, a megabyte
kotor/tools/ctxc test image/tests                      # 12.16: image (outside ui/): each format's samples against references, malformed files, the writers, the scaler
kotor/tools/ctxc test ui/tests/picture                 # 12.16: pasted pictures, dropped files' routing, textures by ticket, thumbnails and the view at scales 1 and 1.5
kotor/tools/ctxc test ui/tests/widgets field_          # only the tests whose names contain a filter
kotor/tools/ctxc test ui/tests/widgets -- --update-goldens   # rewrite goldens after an intended change
kotor/tools/ctxc check ui/tests/widgets                # every error of a package from the front end alone, nothing built
kotor/tools/ctxc run ui/samples/demo_gl                # the gallery, interactive
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --script ui/samples/gallery/tour.txt --shot ui/out/tour.png
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page Markdown --script ui/samples/gallery/markdown.txt   # 12.14, 12.15: ui/out/gallery-Markdown-*.png
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --page Images --script ui/samples/gallery/images.txt   # 12.16: ui/out/gallery-Images-*.png
kotor/tools/ctxc run ui/samples/tasks                  # stage 13: the desktop application
kotor/tools/ctxc run kotor/tools/uispike -- --headless --out kotor/out/uispike.png   # stage 15: the gallery through kotor's renderer, console font
kotor/tools/ctxc run ui/samples/demo_gl -- --headless --shot ui/out/gallery-basic.png
kotor/tools/ctxc run kotor/tools/uispike -- --headless --font C:/Windows/Fonts/segoeui.ttf --against ui/out/gallery-basic.png   # stage 15: 0 pixels differ
kotor/tools/ctxc run kotor/tools/uiview -- optgameplay --scale 1.5 --out kotor/out/uiview   # stage 16
ui/tools/check                                         # everything: shaders, every package, both tours, uicompat
```

`ui/tools/check` runs the shader check, `ctxc test` on each directory under `ui/tests` with a
`build.ctx`, the two samples' scripted tours (demo_gl's `tour.txt` and tasks' `tour.txt`, headless),
and `kotor/tools/uicompat`, and exits non-zero if any of them failed. It neither lexes nor parses
ctxlang: the tests are found by the compiler. Measured on this machine: the whole check takes about
12 s cached and 25 s from a clean build, of which the tours are about 5 s.

---

## 7. Staged implementation plan

**Conventions for every stage.**

- A stage ends at a commit candidate: it builds, its tests pass, the earlier stages' tests still pass,
  and the agent reports what it ran. The agent does not commit; the owner decides.
- An agent touches only the files its stage lists. Where two stages may run together, the note says
  which files each owns.
- To make that possible, stage 5 creates every core subsystem file with its state struct and its
  `make_*` and `reset_*` functions as empty shells, and `Ui` gets one field per subsystem. Later core
  stages fill in their own file and never edit `ui.ctx`. Stage 9 does the same for the widget tests and
  the gallery pages.
- Model tiers are suggestions: **fable** for the stages where a subtle mistake is expensive, **opus**
  for stateful, geometric or native-library work, **sonnet** for well-specified work with goldens to
  check against.
- **Units, for every stage from 8 on** (section 2.0; stages 0 to 7 were converted to it after they were
  built, and their entries below describe them as they are now):
  - A widget's options and the theme are logical units (`f32`). Pass them on in a `Box` and the core
    converts them; never multiply by the scale yourself and never keep a pixel value in an option.
  - Everything a widget computes, stores per frame, paints with or reads back is device pixels in
    `i32`: rectangles, paint positions, measured text, the pointer, drags, scroll offsets (`scroll_x`,
    `scroll_y` of an element), popup and window positions once placed. Get a pixel from a logical
    length with `ui::to_pixels` (lengths), `ui::to_pixel_position` (offsets) or `ui::to_font_size`.
  - State that must survive a change of scale (a window's position, a split ratio) is kept in logical
    units or as a fraction in `Values.f`, and converted each frame; state that is a scroll offset is
    pixels (`Values.i`), held to its range each frame.
  - Where a widget divides pixels it says who gets the remainder, as the layout does: the first
    children when sharing, rounded down when centring.
  - A golden recorded at a scale other than 1 is in pixels: 16 units at scale 1.5 is 24. Record at
    least one scene of each widget at scale 1.5 and check that every border of it is the same number
    of pixels on all four sides.
  - No test may depend on `f32` tolerances for a rectangle: positions and sizes are compared with `==`.

### Stage 0: the seam, the recorder, the test harness

- **Scope.** Values, `RectStyle`, `Cmd`, `DrawList` with its clip table, `ui::draw::*`, the libm
  externs, small number helpers (min, max, clamp) and the conversions from logical units to pixels
  (`scale_length`, `scale_position`, `scale_font_size`, the held sums), fixed-point and hex number writing, the
  recorder's sink and `write_list`, the golden compare the tests check with, the agent guide, and a
  kotor-side build check.
- **Files.** `ui/AGENTS.md` (rules, commands, layout: this plan's sections 2.1, 6.2 and conventions),
  `ui/PLAN.md` (this plan), `ui/.gitignore` (`/out/`, `*.actual.txt`), `ui/core/types.ctx`,
  `ui/core/draw.ctx`, `ui/core/num.ctx`, `ui/core/format.ctx`, `ui/record/dump.ctx`,
  `ui/tests/support/golden.ctx`, `ui/tests/draw/{build.ctx, main.ctx, golden/list.txt}`, `ui/tools/check`,
  `kotor/tools/uicompat/{build.ctx, main.ctx}`.
- **Acceptance.** `ctxc test ui/tests/draw` passes: a hand-built list with all five shapes and three clips, one
  of them rounded, matches its golden; equal clips share a table entry; the overflow of a 4-shape list
  and of a full clip table is counted; fixed-point writing gives `10`, `0.5`, `-3.25`, `100` for the
  values std prints as `1e+01` and `1e+02`; a length of 1 unit is 1, 1, 2, 2 and 2 pixels at scales 1,
  1.25, 1.5, 1.75 and 2, a length that is not 0 never converts to 0, and a length or a scale that is
  not a number, or a sum past an `i32`, is held and never panics. `kotor/tools/uicompat` builds `ui/core` and `ui/record`
  beside `kotor/lib/base`, `lib/platform`, `lib/render` and `lib/gui` and runs. No `build.ctx` under
  `ui/` names a `kotor` path.
- **Agent.** sonnet, medium effort. **Depends on:** nothing. **Alone.**

### Stage 1: text

- **Scope.** The font table and `add_font`, the provider hook, measuring (glyph tables directly,
  outline fonts through `shape`, with the frame cache), `lay_glyphs` (exact magnification, every glyph
  on whole pixels), whole-pixel widths, line metrics and caret
  offsets, UTF-8 and byte stepping, wrapping into line ranges, ellipsis, the index under a pixel (from
  glyph advances or from clusters), and the test font.
- **Files.** `ui/core/font.ctx`, `ui/core/text.ctx`, `ui/test/font.ctx`,
  `ui/tests/text/{build.ctx, main.ctx, golden/*.txt}`.
- **Acceptance.** In the test font "Hello" measures 40 at size 16 and 80 at size 32; wrap goldens for
  spaces, hyphens, a word longer than the width and explicit newlines; ellipsis; a byte-encoded and a
  UTF-8 glyph table give different caret steps for `é`; the test font's glyphs at size 24 (16 units at
  scale 1.5) are 12 by 24 pixels at every pen position; a table with fractional metrics is magnified
  exactly and its glyphs put on the nearest pixels, its advances of 17.5 measure 18, its caret offsets
  are the nearest pixels, and a line of 20.5 fits 21 pixels and not 20; 13 units at scales 1, 1.25,
  1.5, 1.75 and 2 is a whole pixel size, and at each a text at eight places a pixel apart is the same
  glyph quads moved by exactly the offset. A fake provider (7 pixels a byte, one cluster
  a byte, and a two-byte ligature) measures an outline font, wraps with its widths, gives caret offsets
  that step over the ligature as one, and its line of 21.25 pixels is 22 high. Drawing in a font that
  was never registered is reported, not drawn.
- **Agent.** sonnet, medium effort. **Depends on:** stage 0. **Alone.**

### Stage 2: the staged level

- **Scope.** `ui_stage`: the four instance types, the flip into canvas space, staging of every shape,
  the clip table's conversion, the atlas (a port of ZGF's `GlyphAtlas`), the glyph cache, glyph-table
  pixels packed into the atlas, the overlap-aware batching, passes, the revision, and the recorder's
  dump of a `Staged`. Outline text is exercised with a fake provider that rasterises boxes.
- **Files.** `ui/stage/types.ctx`, `ui/stage/atlas.ctx`, `ui/stage/stage.ctx`, `ui/stage/batch.ctx`,
  `ui/record/staged.ctx`, `ui/tests/stage/{build.ctx, main.ctx, golden/*.txt}`.
- **Acceptance.** Golden dumps for the stage 0 list, with every field of every instance: per-corner
  radii and per-side borders arrive in the shader's order; a rectangle at the top left of a 100-high
  list has canvas y 90; a rounded clip fills all three rows of its slot. 200 buttons side by side (a
  rectangle and a text each) stage to 2 draws. A rectangle recorded between two texts and overlapping
  the first forces a third draw, and the dump shows paint order kept. Pictures from two textures that do
  not overlap stage to 2 draws however they are interleaved; an additive picture gets its own draw. A
  host slot gives two passes and no draw spans them. An odd quarter turn gives a transposed rectangle
  and the right rotation, on half pixels when its sides differ by an odd number, with bounds that are
  still exactly its rectangle. A rectangle's bounds are its rectangle (rectangles and pictures that
  only touch share draws); a glyph of a table with fractional metrics on a backend image is whole
  pixels, so its runs that only touch a picture share a draw. On random lists (rectangles,
  pictures, text in both kinds of table, lines on half pixels, turned pictures) every pair of
  overlapping instances is drawn in paint order. The same list twice gives the same revision; one
  changed colour, or another surface size, gives a new one. A glyph drawn twice is rasterised once; releasing its font frees its atlas space after four
  frames; a full atlas grows and raises `version`; at the limit the missing glyphs are counted and the
  next frame refills. Overflow of each array is counted. The atlas is written as a PNG and looked at.
- **Agent.** opus, high effort. **Depends on:** stage 1. **May run with stage 5** (it owns `ui/stage`,
  `ui/record/staged.ctx` and `ui/tests/stage` only).

### Stage 3: the shaders, the OpenGL backend, the SDL host, first pixels

- **Scope.** The four shader pairs copied from ZGF with the changes section 2.6 lists and no others;
  the script that validates, compiles and embeds them; `ui_gl` (GL subset binding, device, images, the
  four programs, the uniform blocks, `render`, `render_pass`, `read_pixels`); `ui_sdl` (its own SDL
  binding, the window with a GL context, events with the pointer in device pixels, requests, the
  surface's pixel size and scale); `ui_test`'s PNG writer; the screenshot tests with the conformance
  list, which is written in logical units and converted to pixels by the test at each scale, as a
  widget converts.
- **Files.** `ui/shaders/canvas_{rect,glyph,image,shape}.{vert,frag}.glsl`, `ui/tools/build_shaders`,
  `ui/tools/embed_shaders.py`, `ui/gl/gl.ctx`, `ui/gl/device.ctx`, `ui/gl/shaders_glsl.ctx`
  (generated; in `ui/gl/glsl/` since stage 15), `ui/gl/contract.ctx`, `ui/sdl/sdl.ctx`, `ui/sdl/host.ctx`, `ui/test/png.ctx`,
  `ui/tests/shots/{build.ctx, main.ctx}`.
- **Acceptance.** The agent shows the `diff` of each shader file against ZGF's: only the listed
  changes. `build_shaders --check` passes. `ui/tests/shots` writes `ui/out/conformance-gl.png` at scales
  1, 1.5 and 2 with a hidden window; the agent looks at each and confirms smooth rounded corners with
  no seam where a corner starts, four different radii on one rectangle, four different border widths
  and colours on one rectangle, a disc and a ring, lines at several angles with each cap, test-font
  glyphs on the pixel grid, nested clips and a rounded clip cutting every kind, the four quarter turns,
  an additive image, and a magnified atlas piece with no bleed. The draw count the device reports equals
  the staged draw count, and a second identical frame uploads nothing. The contract file compiles.
- **Agent.** opus, high effort. **Depends on:** stage 2. **May run with stages 6 and 7** (it owns
  `ui/shaders`, `ui/tools`, `ui/gl`, `ui/sdl`, `ui/test/png.ctx`, `ui/tests/shots`).

### Stage 4: outline fonts with FreeType and HarfBuzz

- **Scope.** `ui_fonts` (section 2.7): the two bindings, the library, faces and sized variants, the
  provider's `metrics`, `shape` (with the shaped-run cache and fallback runs) and `rasterize`; a real
  font in a screenshot.
- **Files.** `ui/fonts/freetype.ctx`, `ui/fonts/harfbuzz.ctx`, `ui/fonts/library.ctx`,
  `ui/fonts/shape.ctx`, `ui/tests/fonts/{build.ctx, main.ctx}`, `ui/tests/shots/text.ctx` and the two
  lines in stage 3's `ui/tests/shots/{build.ctx, main.ctx}` that add and call it.
- **Acceptance.** With a system font (UI_FONT, or the platform's default path; with none the package's
  every test is skipped, each on a `skip:` line with the reason): a face loads and a start-up check of the mirrored FreeType fields passes
  (units per em and glyph count in range), so wrong offsets fail at once; 'A' rasterises to a non-empty
  bitmap; "AV" is narrower than 'A' plus 'V' in a font with kerning; a second shaping of the same text
  is a cache hit; with a CJK font registered as fallback, a line mixing Latin and CJK comes back as runs
  from two faces; releasing a face frees its glyphs; in the core's walks over the real font a measured
  width is the advances rounded up, caret offsets are whole pixels that never go down and end at the
  measured width or the pixel before it, and no wrapped line is wider than its limit in whole pixels,
  at 16 pixels and at 24 (16 units at scale 1.5). `ui/out/text-gl.png` at scales 1 and 1.5 shows
  proportional, kerned, readable text on the pixel grid, every baseline on a pixel row, and a second
  identical frame uploads no atlas bytes. A face added from its file (`add_face_file`, mapped) is the
  face added from its bytes; a missing file, a directory, an empty file and one that is not a font are
  refused, each with its error, leaving nothing behind; a file named past ASCII opens; the mapping is
  released with the face or at `close`, as HarfBuzz's count of blobs freed shows.
- **Agent.** opus, high effort. **Depends on:** stage 3. **May run with stage 8** (it owns `ui/fonts`,
  `ui/tests/fonts`, `ui/tests/shots/text.ctx`).

### Stage 5: the tree, placed layout, emit

- **Scope.** `Ui`, `Capacity`, `make`, `begin_frame` and `end_frame` (without input), ids and scopes,
  element and paint recording with every declared length converted to whole pixels (section 2.0,
  "Units"), placement in logical units and in pixels, layout for fixed sizes and placed elements (flow
  children stacked along the axis with padding and gap), clips into the table (plain and rounded),
  opacity, emission order, hit regions, problems and stats. Shells for the later core subsystems.
- **Files.** `ui/core/ui.ctx`, `ui/core/id.ctx`, `ui/core/tree.ctx`, `ui/core/layout.ctx`,
  `ui/core/emit.ctx`, shells `ui/core/{input,interact,focus,state,nodes,layers,scroll}.ctx`,
  `ui/tests/layout/{build.ctx, main.ctx, placed.ctx, pixels.ctx, golden/*.txt}`.
- **Acceptance.** Goldens: a panel placed at the screen centre with five placed controls; anchors 0,
  0.5 and 1 on a resized parent; nested clips, and a rounded clip inside a plain one and the reverse;
  opacity; paint order (decoration, then paints and children as recorded); a host slot; the same input
  twice gives byte-identical dumps; at scale 1.5 hand-computed cases land on whole pixels by the
  conversion rules (a position at `floor(v * s + 0.5)`, a size as its own length rounded, two pieces
  1 unit wide 2 pixels each and meeting, a border of 1 unit 2 pixels on every side); an unclosed scope
  and a duplicate id are reported and nothing panics; a full element array drops and counts. The
  properties the units rule exists for (`pixels.ctx`), on seeded trees at scales 1, 1.25, 1.5, 1.75
  and 2: a subtree has identical sizes at every pixel offset from 0 to 7 and at logical positions
  between pixels, every edge moving by exactly the offset; scrolling by a pixel moves every edge by
  exactly a pixel; a border is the same number of pixels on all four sides and a padded child is
  inset equally on opposite sides; pieces side by side meet exactly; a pixel placement lands on
  exactly its pixels. A scale of 0, a negative one or NaN is 1; the largest surface and the largest
  rectangles an `i32` can name are held and nothing overflows.
- **Agent.** fable, high effort. **Depends on:** stage 1. **May run with stage 2.**

### Stage 6: flow layout

- **Scope.** The solver of section 2.4, in integer arithmetic on pixels: fit, grow, fix, take, min and
  max, alignment, wrapped text between the width and height passes, ellipsis, shrinking when short,
  and the remainder rules of section 2.4's table.
- **Files.** `ui/core/layout.ctx`, `ui/tests/layout/{flow.ctx, golden/flow-*.txt}`.
- **Acceptance.** Goldens: equal split of three grow children; grow capped by `max` with the remainder
  re-shared; `take` beside `fix`; centre and end alignment on both axes; a fit panel around wrapped
  text; text ellipsized when its row is short; overflow that starts at the start edge; a placed child
  inside a flow parent leaves the parent's size alone; and the cases that exist only in whole pixels
  (`flow-pixels`): 100 pixels among three grow children are 34, 33, 33; 101 among two with one capped
  at 30 are 30 and 71; three of 40 shrunk into 100 are 34, 33, 33; an odd spare is centred rounded
  down; `take` 0.5 of 101 is 50; 100 among seven are 15, 15, 14, 14, 14, 14, 14. On seeded trees at
  five scales the rules hold exactly, with no tolerance: children follow one another exactly the gap
  apart, room that is spare by a single pixel is taken by grow children up to their `max`, solving
  twice gives identical results.
- **Agent.** fable, high effort. **Depends on:** stage 5. **May run with stages 3 and 7** (it owns
  `layout.ctx` and the `flow` test files only).

### Stage 7: input, interaction, focus, state, nodes

- **Scope.** Events and frame input, `push_event`'s answer, hot and active, `press`, wheel and key
  taking, focus, tab order, links, hover-focus, the state table and sweep, `animate`, requests,
  `describe` and `find_node`, the scripted driver.
- **Files.** `ui/core/input.ctx`, `ui/core/interact.ctx`, `ui/core/focus.ctx`, `ui/core/state.ctx`,
  `ui/core/nodes.ctx`, `ui/test/driver.ctx`, `ui/tests/input/{build.ctx, main.ctx}`.
- **Acceptance.** Scripted: a press and release over a primitive-built button gives `clicked` exactly
  once; a release elsewhere gives none; press and release within one frame still clicks; a held widget
  hides hover from others; Tab and Shift+Tab walk recording order; an arrow key follows a link; hover-
  focus moves focus; state survives while asked for, is freed after the TTL and is kept when pinned;
  `push_event` answers true over a region and false over empty space; `find_node` by full path and by
  unique suffix. The pointer is device pixels: at scale 1.5 a spot declared at (10, 10) 100 by 40
  takes the pointer on exactly the pixels (15, 15) to (164, 74), a drag is counted in pixels, and the
  driver clicks a node's centre pixel.
- **Agent.** opus, high effort. **Depends on:** stage 5. **May run with stages 3 and 6.**

### Stage 8: layers and scrolling

- **Scope.** Overlays, modal blocking and focus restore, popup placement and dismissal, window layer
  order, the tooltip layer and hover timing, scroll regions (offset state, bars as placed children,
  wheel routing to the innermost region that can move, one re-solve when a bar appears), the virtual
  range helper.
- **Units.** A scroll offset is whole pixels: `scroll_x`, `scroll_y` of the region's element are `i32`,
  the offset is kept in `Values.i` and held to `0..content - inner` each frame (both are pixels the
  solver left: `content_w`, `content_h` and the element's size less its padding). The wheel arrives in
  notches (`f32`); a region multiplies it by a step in logical units converted with `ui::to_pixels`,
  and a velocity or a remainder of a smooth wheel may stay `f32` in `Values.f` while the applied offset
  is rounded. A thumb's position and length are integer shares of the track (say which pixel a
  remainder goes to), and a thumb drag maps `Interaction.drag_y` pixels to an offset by the ratio,
  rounded to the nearest pixel. A popup is placed in pixels from its anchor's `get_rect` (flipped and
  clamped against the surface's pixel size, `ui.draw.width` and `height`) with `ui::place_pixels`. The
  virtual range helper works in pixels: a row height converted once, the first and last row by integer
  division of the offset.
- **Files.** `ui/core/layers.ctx`, `ui/core/scroll.ctx`, `ui/tests/layers/{build.ctx, main.ctx, golden/*.txt}`.
- **Acceptance.** Goldens of emission order across layers; a modal swallows a click on what is under
  it; a popup at the right edge flips; Escape and an outside press close it; the wheel scrolls the inner
  region until its end and then the outer; a thumb drag moves the offset by the right ratio; a 10,000
  row virtual list records only the rows in view. Scrolling by one pixel moves every edge of the
  content by exactly one pixel and changes no size, at scales 1 and 1.5; an offset past either end is
  held; a bar is the same whole number of pixels thick at every offset.
- **Agent.** opus, high effort. **Depends on:** stages 6 and 7. **May run with stage 4.**

### Stage 9: stock widgets I, the theme, the marks, the gallery

- **Scope.** `Opts`, the theme and its two palettes, `paint_icon`, the stage 9 row of section 5, the
  gallery (page switcher and the first page), the OpenGL demo program with `--font`, `--headless`,
  `--script` and `--shot`, and shells for the later widget test files and gallery pages.
- **Units.** Every widget option and theme metric is logical units and goes into a `Box` as it is. A
  widget's own drawing is pixels: a mark's rectangle is cut from the element's pixel size (last frame's
  `get_rect`, or the same lengths converted with `ui::to_pixels`), a label is centred by integer
  halving of the spare pixels, a slider maps `Interaction.drag_x` pixels over the track's pixel width
  to its value, and a 1-unit separator or border is `ui::to_pixels{ length = 1.0 }` pixels, never a
  literal 1. `paint_icon` takes a pixel `Rect` and draws lines at fractions of it; a line's width is a
  theme length through `ui::to_pixels_f32`. `add_image` sizes a picture by its texel size taken as
  logical units unless the box says otherwise.
- **Files.** `ui/widgets/theme.ctx`, `ui/widgets/opts.ctx`, `ui/widgets/icons.ctx`,
  `ui/widgets/basic.ctx`, `ui/widgets/slider.ctx`, `ui/samples/gallery/{gallery.ctx, page_basic.ctx}`
  plus shells `page_text.ctx`, `page_windows.ctx`, `page_data.ctx`,
  `ui/samples/demo_gl/{build.ctx, main.ctx}`,
  `ui/tests/widgets/{build.ctx, main.ctx, basic.ctx, golden/basic-*.txt}` plus shells `field.ctx`,
  `windows.ctx`, `data.ctx`.
- **Acceptance.** Golden dumps (test font) of each widget at rest, hovered, pressed, focused and
  disabled in both themes; no golden of a widget's mark contains a `text` shape (section 12.8 made
  them icons: with the tests' icon font they are `text`, without one lines); node snapshots;
  scripted: a click toggles a checkbox, a drag moves a slider by the right amount and respects `step`,
  Enter and Space activate a focused button; the grep of section 2.1 finds no use of core internals;
  one golden of each widget at scale 1.5, in which every border is the same number of pixels on all
  four sides and every rectangle is the size the conversion rules give its declared length; a widget
  recorded at eight positions a pixel apart draws the same shapes moved by exactly the offset;
  `ui/out/gallery-basic.png` in an outline font looked at in both themes, at scales 1 and 1.5.
- **Agent.** sonnet, medium effort. **Depends on:** stages 4 and 8. **Alone.**

### Stage 10: text field

- **Scope.** `add_text_field` and `add_number`: caret, selection by keyboard and pointer, word steps,
  clipboard through requests, the undo ring, horizontal scroll of long text, hint, password, filter,
  maximum length, glyph tables in both encodings and outline fonts by cluster.
- **Units.** The caret, the selection and the field's horizontal scroll are whole pixels: caret offsets
  come from `ui::text::locate_caret` (`i32`, the advances before the caret to the nearest pixel, never
  past the measured width), a click maps the pointer's pixel to an index with `pick_index`, the scroll
  that keeps the caret in view is an `i32` in `Values.i`, the caret is a rectangle
  `ui::to_pixels{ length = 1.0 }` wide, and `set_text_input` gets the caret's rectangle in device
  pixels. The text is drawn at `ui::to_font_size` of the theme's size, and its line box is
  `ui::measure_line`'s whole height.
- **Files.** `ui/widgets/field.ctx`, `ui/samples/gallery/page_text.ctx`,
  `ui/tests/widgets/{field.ctx, golden/field-*.txt}`.
- **Acceptance.** Scripted: type, move, select, delete, cut, copy and paste against the driver's fake
  clipboard; undo and redo; a full buffer refuses input without corrupting; a click places the caret at
  the right character; double-click selects a word; with the fake provider's ligature the caret never
  stops inside a cluster; the requests show text input on with the caret rectangle while focused and
  off after; Enter returns true once.
- **Agent.** opus, high effort. **Depends on:** stage 9. **May run with stages 11 and 12.**

### Stage 11: windows, popups, menus, combo, tooltips, drag and drop

- **Scope.** The stage 11 row of section 5.
- **Units.** `WindowOpts` (position, size) is logical units. A window's position and size are kept as
  state in logical units (`Values.f`), so they survive a change of scale, and become pixels each frame
  through the window's `Box`; a drag adds `Interaction.drag_x` pixels divided by `ui::get_scale` to the
  logical position it had at the press, and the box rounds the result, so a dragged window follows the
  pointer to the pixel and never drifts. Popups, menus and tooltips are placed in pixels from the
  anchor's `get_rect` with `ui::place_pixels`, clamped to the surface's pixel size. The drag threshold
  is `ui.config.drag_start` through `ui::to_pixels`. A tooltip's card is no wider than `TIP_MOST`
  (400 units; added with the dock's tab most, 12.4, whose tooltip is a whole title), nor than the
  surface less a padding each side (`get_surface_room`, zultree M8 step 6's review: a 320-unit
  floating window's tooltip was 400 wide, its right side off the window, since placing moves only
  its origin): its text wraps inside it, so a long one stays on the surface; a short one is a
  line, as before.
- **Files.** `ui/widgets/window.ctx`, `ui/widgets/popup.ctx`, `ui/widgets/menu.ctx`,
  `ui/widgets/drag.ctx`, `ui/samples/gallery/page_windows.ctx`,
  `ui/tests/widgets/{windows.ctx, golden/windows-*.txt}`.
- **Acceptance.** Scripted: drag a window by its title, resize by its corner, collapse, close (the
  `open` flag goes false), click to bring to front (emission order changes); a menu opens, a submenu
  follows the pointer, an item click closes all and returns true once; a combo picks; a tooltip appears
  after `tip_delay` and not before; a drag passes the threshold, the ghost is in the front overlay, and
  the drop target reports the payload.
- **Agent.** opus, medium effort. **Depends on:** stage 9. **May run with stages 10 and 12.**

### Stage 12: lists, trees, tabs, tables, plot, colour

- **Scope.** The stage 12 row of section 5.
- **Units.** `row_height` and column widths are logical options, converted once a frame; a virtual
  list's first and last row come from integer division of the pixel scroll offset by the pixel row
  height, and its spacer is `count * row height` pixels (`ui::fix_pixels`, held by the core at a
  thousand million). Table columns are sized by the layout, so header and rows get the same integer
  widths because they are declared the same. The plot maps values to `f32` pixel points inside its
  element's pixel rectangle: lines are the one shape that is fractional.
- **Files.** `ui/widgets/list.ctx`, `ui/widgets/tree.ctx`, `ui/widgets/tabs.ctx`,
  `ui/widgets/table.ctx`, `ui/widgets/plot.ctx`, `ui/widgets/color.ctx`,
  `ui/samples/gallery/page_data.ctx`, `ui/tests/widgets/{data.ctx, golden/data-*.txt}`.
- **Acceptance.** Scripted: list selection by click and arrow keys, activation by Enter and
  double-click, the selection scrolls into view; a tree node's open state persists and survives a
  hidden tab with `keep_state`; table columns share widths between header and rows; the plot's golden
  is `line` shapes; the colour editor round-trips a hex value.
- **Agent.** sonnet, medium effort. **Depends on:** stage 9. **May run with stages 10 and 11.**

### Stage 13: a desktop application

- **Scope.** The task list of section 3.1 as a normal desktop program: a menu bar, a dialog, a
  resizable DPI-aware window, a font it loads from a path, a fallback font, the clipboard, and a loop
  that draws only when events arrive, `animating` is set or `wake` is due. DPI-aware means: each frame the program
  takes `ui_sdl::get_sizes{ zoom }` (the drawable in pixels, the monitor's scale times its zoom) and
  passes them on with `ui_sdl::make_frame`; nothing in the application mentions pixels.
- **Files.** `ui/samples/tasks/{build.ctx, main.ctx, app.ctx}`.
- **Acceptance.** A scripted run adds, checks and deletes tasks through the menu and the keyboard;
  `ui/out/tasks.png` is looked at, at scales 1, 1.25 and 1.5, and at each every border and separator
  is the same thickness along its length and on every side; the program draws no frame during two
  idle seconds of the script; resizing the window re-lays the content with nothing clipped.
- **Agent.** sonnet, medium effort. **Depends on:** stages 10, 11 and 12. **May run with stage 15.**

### Stage 14: the Vulkan backend (excluded)

- **Excluded from this plan** (the owner's decision, section 1.2): OpenGL only. The Khronos validation
  layer is not installed on this machine, and nothing consumes a second backend yet. The entry stays
  as the specification for when it is taken up, as section 4.5 is Metal's.
- **Scope.** Section 4.4: the binding, the device and swapchain, the five pipelines from the embedded
  SPIR-V, descriptor sets, instance buffers, the atlas and images, `render`, `record`, the offscreen
  target and `read_pixels`; `ui_sdl`'s Vulkan window and surface; the gallery on Vulkan.
- **Units.** The backend sees only a `Staged`, whose canvas is the surface in device pixels: the canvas
  block is the projection for (0, 0) to (`width`, `height`) and the metrics (`width`, `height`,
  `width`, `height`), the viewport and the swapchain extent are `staged.width` by `staged.height`, and
  there is no scale anywhere in it.
- **Files.** `ui/vulkan/vulkan.ctx`, `ui/vulkan/device.ctx`, `ui/vulkan/pipelines.ctx`,
  `ui/vulkan/shaders_spv.ctx` (generated), `ui/vulkan/contract.ctx`, `ui/sdl/vulkan.ctx`,
  `ui/samples/demo_vulkan/{build.ctx, main.ctx}`, `ui/tests/shots_vulkan/{build.ctx, main.ctx}`.
- **Before it starts.** The Khronos validation layer must be installed (section 4.4).
- **Acceptance.** Every run in the tests has the validation layer on and ends with no message.
  `ui/out/conformance-vulkan.png` at scales 1, 1.5 and 2 is compared with the OpenGL picture and the
  count of differing pixels is reported and explained (antialiased edges may differ by a level; nothing
  else may). The gallery in an outline font matches `gallery-basic.png` the same way. A second
  identical frame uploads nothing. Resizing recreates the swapchain without a validation message.
- **Agent.** fable, high effort. **Depends on:** stages 3 and 9.

### Stage 15: the kotor adapter and a developer overlay

- **Scope.** Section 8.1 as the owner decided it: kotor's OpenGL backend draws a `Staged` itself, with
  the library's four shader pairs (their one text, `ui/gl/glsl`) and `ui_gl`'s draw loop ported onto
  kotor's GL binding, reached through one new kind of step in `render::Frame` (`render::add_staged`);
  `ui_kotor`: the passes into the frame, a host slot's viewport, `from_font`, `to_event` (window
  coordinates to device pixels, SDL's buttons to the core's, cp1252 mapping of typed text), the
  requests, textures as images, and the `FrameInfo` kotor passes; a spike tool that shows the gallery
  through kotor's renderer, in the game's console font or in an outline font compared pixel for pixel
  with demo_gl's picture; and the GPU timing overlay drawn with the stock widgets beside the existing
  `fxhud`, behind the same option, in a commit of its own.
- **Units.** The UI pass is the screen target (`gpu::screen_size`, the drawable's size unless the game
  renders smaller), one unit a device pixel, not `ui_w` by `ui_h`. The `FrameInfo` is that size and the
  GUI's quarter-step scale; the pointer arrives in render pixels.
- **Files.** `kotor/lib/render/render.ctx` (`StepKind::staged`, `Step.staged`, `add_staged`),
  `kotor/lib/render_gl/canvas.ctx` (new) and `gpu.ctx` (the device's canvas, the step in `submit`),
  `kotor/lib/ui_kotor/{adapter.ctx, font.ctx, events.ctx}`, `kotor/tools/uispike/{build.ctx, main.ctx}`,
  `kotor/game/devui.ctx`, `kotor/game/play.ctx` (the overlay's state, its draw beside `fxhud`'s, its
  events in `pump_events`), `kotor/build.ctx` and the `build.ctx` of every tool that adds `lib/render`
  (they add `ui/core`, `ui/stage` and `ui/gl/glsl`), and `ui/gl/shaders_glsl.ctx` moved to
  `ui/gl/glsl/` (`ui/tools/build_shaders`, `embed_shaders.py` and `ui/.gitattributes` follow it).
- **Acceptance.** `uispike --headless --font PATH --against ui/out/gallery-basic.png` finds no pixel
  that differs from demo_gl's picture, rounded corners, smooth marks and outline text included, and
  the same at other pages, themes and scales; `uispike --headless` writes the gallery in the console
  font; `frame.dropped` is 0; the UI draws and quads `gpu::get_stats` reports are logged; the game
  with the timing option shows the overlay beside `fxhud` and its window takes the pointer (it moves
  and folds), while kotor's headless pictures (`rendertest`, `guiview`, the game's screenshots) are
  byte for byte what they were with the option off; `fxhud` is untouched; the game adds no `ui/fonts`
  and links nothing new.
- **Agent.** opus, medium effort. **Depends on:** stages 2 and 9. **May run with stage 13.**

### Stage 16: kui, and one KOTOR screen through the framework

- **Scope.** The KOTOR widget set over `ui`'s primitives, reading the control data that the existing
  loader produces (`gui::open` already resolves textures and fonts; kui reads those panels and does not
  load files itself); the replay of a whole panel; one screen's glue written against kui; a tool that
  draws a `.gui` both ways.
- **Units.** kui works in the original's design pixels and device pixels and never in logical units
  (section 3.2): it applies the original's per-edge snap, `floor(v * scale + 0.5)` with the size the
  difference of the snapped edges, to each control's and each border piece's design coordinates and
  hands the pixels to `ui::place_pixels` and the `paint_*` calls, which take them as they are. Text is
  painted a line at a time at the whole pixel size the font's design height times the scale comes to
  (`ui::scale_font_size`), with its origin on the pixel the snap gives.
- **Files.** `kotor/lib/kui/{skin.ctx, border.ctx, text.ctx, controls.ctx, list.ctx, panel.ctx}`,
  `kotor/tools/uiview/{build.ctx, main.ctx}`.
- **Acceptance.** `uiview optgameplay` writes the panel drawn by `lib/gui` and by kui and the count of
  differing pixels, counted apart for text and for everything else. Borders, fills and pictures must
  be 0 at scale 1.0 and at 1.5: they are the same pixels by the same formula. Text need not match
  `lib/gui` pixel for pixel: the owner decided that KOTOR text drawn through the framework follows the
  framework's one text rule (a whole pixel size, every glyph on whole pixels) rather than reproduce
  `lib/gui`'s unsnapped text with a special case (section 2.7). Its differing pixels are reported, not
  required to be 0, and a line must still wrap where `lib/gui` wraps it. A scripted run addresses
  `CB_AUTOSAVE` by tag, clicks it, and the setting flips; arrow keys follow `MOVETO`; hover lights a
  button and plays through `Interaction.entered`. A sweep over all `.gui` files prints how many panels
  already match, as the measure of the remaining work.
- **Agent.** fable, high effort. **Depends on:** stages 8 and 15. **Alone.**

### Order and concurrency

```
0 -> 1 -> { 2 | 5 } -> { 3 | 6 | 7 } -> { 4 | 8 } -> 9 -> { 10 | 11 | 12 } -> { 13 | 15 } -> 16
```

Braces are stages that may run together, never more than three. With two agents: run 6 and 7 together
and 3 after; 10 with 11, then 12; 13 with 15. Every stage in braces owns disjoint files, as its entry
says. Stage 14 (Vulkan) is excluded (section 1.2).

---

## 8. The path to KOTOR

### 8.1 The adapter

kotor's renderer draws the staged instances itself (the owner's decision): its OpenGL backend has
`ui_gl`'s four programs and draw loop, ported onto kotor's own GL binding
(`kotor/lib/render_gl/canvas.ctx`), with the shaders' text taken from `ui/gl/glsl`, not copied. So a UI
looks the same in KOTOR as on the library's backend (stage 15 compares the two pixel for pixel), and the
adapter, `kotor/lib/ui_kotor`, hands the staged passes to the frame and converts fonts and events.

**The seam.** A `render::Frame` is a list of steps that `gpu::submit` draws in order: a view's 3D
drawing, a run of `render::Quad`s (lib/gui's), and now a pass of a `ui_stage::Staged`:

- `render::add_staged{ &frame, staged, pass, target }` adds pass `pass` of `*staged`, drawn over what came
  before into `target` (null: the screen). The frame keeps the pointer, not a copy: the instances are
  read at submit, so the `Staged` must not change before. `ui_kotor::submit{ &frame, staged, target }`
  adds every pass; `add_pass` adds one.
- A step and not a function of its own beside `submit`, because a pass must take its place among the
  frame's other steps: under or over a view, before or after lib/gui's runs, under the game's pointer.
  So `render`'s change is the step kind (`StepKind::staged`, `Step.staged`, `add_staged`), and
  `render/contract.ctx` is unchanged: `gpu::submit` draws the new step. In exchange `render` names
  `ui_stage::Staged`, so every program that adds `lib/render` adds `ui/core` and `ui/stage`, and one
  that adds `lib/render_gl` adds `ui/gl/glsl`.

**Units.** The staged instances are device pixels, so a pass is drawn on the target's pixels, one unit a
pixel, its canvas anchored at the target's top left: on the screen that is the screen target
(`gpu::screen_size`), not kotor's GUI pixel space (`ui_w` by `ui_h`, the window over the quarter-step
scale), which lib/gui's own passes stretch. The `FrameInfo` kotor passes is that size and the GUI's
quarter-step scale (`ui_kotor::make_frame_info`); kui's pixels come from its own snap of design
coordinates (section 3.2), which is the same arithmetic lib/gui does with `Grid` [read: `draw.ctx:44`],
so a border piece lands on the same device pixels either way.

| `ui_stage` | kotor's renderer |
|---|---|
| `Pass` | one `render::add_staged` step |
| the four instance arrays, the clip table, the canvas block | uploaded once per revision of a `Staged`, as `ui_gl` does: four programs, each with the unit quad and an instance buffer laid out by `@offset_of`; `ClipRects` and `Canvas` bound to points 2 and 3, because the scene's `Frame` block has 0; GL 4.1 has no base instance, so a draw points the attributes at its first instance |
| `Draw.image` n | the texture whose id is n: `ui_kotor::to_image` makes a `ui::Image` of a `render::Texture` (kui of a `gui::Img`); an id the device does not have skips the draw and is counted |
| `ImageInstance` | as it is, but its V flipped as it is uploaded, because kotor's textures are stored bottom row first: above the seam a region's uv (0, 0) is the picture's top left, in kotor as everywhere |
| the glyph atlas | an R8 texture updated by its dirty rectangle, as `ui_gl`'s (bottom row first in both) |
| `Draw.blend` | the library's blending (separate alpha factors; additive adds the colour), not kotor's `render::Blend` states |
| `Pass.host` | `ui_kotor::get_slot` gives the slot and its rectangle as a `View`'s viewport: the screen adds its `render::add_view` there, then the next pass |
| a KOTOR font | `ui_kotor::from_font`: a glyph table on the font's texture with `Encoding::bytes`, a glyph's advance its width; staged as image instances, tinted |

- The step leaves GL as the rest of `lib/render_gl` expects it: program, vertex array, texture unit 0,
  depth, cull, offset and stencil go through the backend's cached setters, and its blend state is marked
  unknown after the pass.
- lib/gui's quads keep their own path (`draw_ui`); a frame holds both, in any order, which is how
  screens move one at a time (section 8.2).
- The stats count a staged draw as a UI draw and its instances as quads (`gpu::get_stats`).

The frame composition a screen with a 3D view uses today (`draw_panels_under_views`, the views,
`draw_overlay`) becomes a loop over passes: `add_pass`, and after a pass that ends at a host slot the
view in `get_slot`'s viewport. UI into a render target (minimap, map) is a second `ui::DrawList` built
with `ui::draw::*`, staged as a canvas the target's size, and added with that target.

**The atlas path for KOTOR's art.** kui holds every piece of border and picture art as a `ui::Region`.
Today a region is a whole texture, so a panel is a draw per texture, which is what kotor does now.
Packing the GUI's textures into atlas pages when a panel opens turns the same panel into a draw or two
and changes only where kui's regions point: no framework code, no seam change. It works because the
original stretches whole edge segments instead of relying on texture repeat [read: `draw.ctx:211`].
Excluded from this plan: it is an optimisation of kotor's material loading, and it can be measured only
once screens run on kui (stage 15 logs the draw counts it would improve).

Input: `ui_kotor::to_event` converts kotor's `sdl::Event` to the core's with the pointer in device
pixels (an event's coordinates times `pointer_scale`: 1 for the game's events, which `display::map_event`
has already put in render pixels; `gui::handle_event` divides by the scale into GUI pixels instead,
which the framework does not want), SDL's buttons as the core's (left 0, right 1, middle 2) and typed
UTF-8 as cp1252 bytes, the encoding of kotor's fonts. `ui_kotor::push_event` moves the pointer to a
button's position before the button, and answers with `ui::push_event`'s answer, which is what the game
loop already expects from `gui::handle_event`. `ui_kotor::apply_requests` turns OS text input on and
off; kotor draws its own pointer, and its SDL binding has no clipboard, so the cursor, copy and paste
requests are not applied (no screen built on it has a field that copies or pastes). kotor keeps its own
SDL binding and does not add `ui/sdl`.

### 8.2 Two ways to move a screen, both on kui

- **Replay.** kui draws a whole loaded panel from its control table each frame and reports what
  happened through a queue with the shapes of today's `gui::Event`. Properties the glue sets by tag
  (text, visibility, checked, picture) stay in the table. A screen moved this way changes `gui::` to
  `kui::` in its glue and nothing else. This is the route for the bulk of the 28k lines of glue.
- **Immediate.** The screen's code calls `kui::add_button{ tag = ... }` and friends itself and reads
  results, as in section 3.2. It suits screens that are mostly computed each frame anyway: the HUD,
  which today caches what it last set so as to set only what changed [read: report 2.1].

During the move both toolkits run: each screen belongs to one of them, the host's screen stack records
which, and the frame gets the old GUI's passes and the new one's in stack order.

### 8.3 Order in which screens could move

Simplest art and behaviour first, so each step adds one kui capability:

1. The developer overlay (stage 15): new UI, stock widgets, the game's console font.
2. Message boxes and the tooltip: one border, wrapped text, one or two buttons, modal.
3. Options panels: labels, buttons, checks, sliders, MOVETO, no lists. Stage 16 proves `optgameplay`.
4. Main menu and front end: the 3D background through a host slot.
5. Save and load: list boxes, scroll bars, row stretching, pictures set from code.
6. In-game menus: equipment and inventory (item entries), character sheet (3D view), abilities (cell
   rows), journal (text-mode list scrolled by lines), map (a render target as a picture), messages,
   party selection.
7. Store, container, level-up, galaxy map, upgrade bench.
8. Character generation: the edit box, 3D previews.
9. Conversation panels and barks: laid out by code, fades in an overlay.
10. The HUD: anchoring by thirds, the target block and reticles in an overlay, the minimap pass.
11. Pazaak: drag and drop.

`lib/gui`'s loader and types move into kui when the last screen has moved; until then kui reads them
where they are.

---

## 9. Open decisions for the owner

None is open. Already decided, and so not on this list: the seam level, GPU-only backends, the
rectangle's per-corner and per-side fields, ZGF's shaders, no built-in font, FreeType and HarfBuzz, the
location and the SDL library, OpenGL only (Vulkan, like Metal, specified and not staged: section 1.2),
verb names, the unit (whole device pixels, section 2.0), and the two decisions about how far the adapter
stage reaches into kotor:

- **The game.** The developer overlay goes into the game beside `fxhud`, behind the same option, with
  `fxhud` left in place and untouched, in a commit separate from the adapter. (The alternative was the
  spike tool only.)
- **kotor's renderer.** kotor's OpenGL backend draws a `Staged` itself with the library's four shader
  pairs and draw loop, so stock widgets look in KOTOR as they do on the library's backend (section 8.1).
  (The alternative was to leave the renderer alone and lower the instances to square `render::Quad`s:
  no rounded corners, lines without antialiasing.)

---

## 10. Risks, and language gaps

### 10.1 Risks

| Risk | Why it matters | What the plan does |
|---|---|---|
| Interaction lags layout by a frame | A widget cannot be clicked on its first frame; moving content is hit-tested where it was. Scripted tests must step frames. | One rule everywhere, stated in the guide; the driver steps for the caller; KOTOR's screens are static so last frame equals this frame. |
| The layout solver is the hardest code | A wrong pass order shows only in some trees. | Split in two stages (placed first, then flow), goldens before any widget exists, the strongest model. |
| Fixed capacities | A big screen silently loses widgets. | Never silent: counted, asserted zero in every test, shown in the gallery; capacities are a `make` argument. |
| The staged level is y up and everything above it is y down | A missed flip puts a corner radius or a border on the wrong side, and only asymmetric cases show it. | One function does the flip; stage 2's goldens and stage 3's picture use four different radii and four different borders on one rectangle. |
| Instance structs must match the shaders' attributes | A field out of order draws garbage. | The structs are ZGF's in ZGF's order; each backend sets attribute offsets from `@offset_of`; the conformance picture exercises every field. |
| Shader edits drift from ZGF | Later fixes in ZGF would be hard to take. | The files stay as files, the changes are few and listed, and stage 3 shows the diff. |
| Batching that reorders | A wrong overlap test paints in the wrong order, and only in some layouts. | ZGF's rule, taken as written; goldens with overlapping and non-overlapping interleavings; draws never span a pass. |
| The clip table fills (256) | A deep UI with many distinct clips loses shapes. | Equal clips share an entry; overflow drops and counts, never draws unclipped; asserted zero in tests. |
| The atlas fills | A program with many fonts, sizes or scripts exhausts it. | ZGF's atlas: growth to a limit, reuse of freed space; at the limit the frame's misses are counted and the cache refills next frame. |
| FreeType's struct layouts | The binding mirrors three C structs whose offsets depend on the platform's `long`. A wrong offset reads garbage. | Offsets chosen by `target::OS`; a start-up check of mirrored fields on every face; the probe's offsets came from a C program against the installed headers. |
| Vulkan without validation | A backend that works on one driver and breaks on another. | Stage 14 is excluded (section 1.2); its specification requires the validation layer and a clean run with it on before it starts, and the layer is not installed today. |
| Vulkan's size | It is the largest single backend (binding, swapchain, pipelines). | Not built (section 1.2). When it is taken up: its own stage with the strongest model, now that OpenGL has fixed what a backend does; nothing else depends on it. |
| Pixel parity with `lib/gui` | The proof screen must match the original's borders, wrap and snapping. | The core does not snap at all: kui applies kotor's own formula to its design coordinates and the core takes the resulting pixels as given (`ui::place_pixels`, the `paint_*` calls), so borders and pictures are the same integers; kui keeps kotor's wrap; text is not required to match: it is drawn at a whole pixel size with every glyph on whole pixels, where `lib/gui` draws fractional sizes between pixels (the owner's decision, section 2.7); `uiview` counts differing pixels and sweeps every `.gui`. |
| A value in the wrong unit | A logical length passed where pixels are taken, or the reverse, draws at the wrong size at any scale but 1, where the two are the same numbers and tests pass. | Most such mistakes do not compile: declarations are `f32` and pixels, text sizes included, are `i32`, and the language converts neither way. The ones that do (a radius, a line, `f32` in both worlds) are caught by recording goldens and screenshots at scale 1.5 as well as 1, which every widget stage must. |
| kotor's renderer keeps a port of `ui_gl`'s draw loop | `kotor/lib/render_gl/canvas.ctx` can drift from `ui/gl/device.ctx`, and a UI then looks different in KOTOR. | The shaders' text is one (`ui/gl/glsl`); `uispike --against` counts the gallery's pixels that differ from demo_gl's picture (0 at stage 15), to rerun when either backend changes. |
| Two SDL bindings in the repository | kotor's and `ui/sdl`'s can diverge. | They serve different programs and may even share one [compiled, a9]; `ui/sdl` is small and only what a UI host needs. |
| `..` forwarding binds any same-named local | `ui::add_label{ .. }` picks up a stray local called `text`. | Library code never uses it; the guide says to keep widget field names out of local names in functions that use it. |
| Frame-arena slices outlive the frame | `take_text` results kept across frames point at reused bytes; the escape check cannot see it. | Documented at the function; nothing in the library keeps one. |
| Two widget sets drift | Stock widgets and kui both grow. | Both use only the public primitives; kui lives in kotor and has its own parity tool. |
| Hover-as-focus one frame late | KOTOR's hover sound and highlight follow the pointer a frame behind. | 16 ms at 60 frames a second. Checked by eye in stage 16. |
| A machine without a system font | Samples and the font tests need a font file. | `--font PATH` for a sample, UI_FONT for the tests; without one the font tests are skipped, each on a `skip:` line with the reason and counted as skipped, never passed; the core's tests need no file at all. |

### 10.2 Language and std gaps

None of these blocks the plan. Each is either worked around inside `ui` with a few lines, or better
fixed in the language on its own branch, as kotor's rules require.

| Gap | In the plan | Better fixed in ctxlang or std? |
|---|---|---|
| Float formatting (`10.0` prints `1e+01`), no precision | Fixed in the language: `@fmt` has format specs and prints a short f32 plainly; the Ui and the recorder have the spec writers. `ui::write_fixed` stays for a digit count known at run time. | Done in std (`fmt`). |
| A program's `math` shadowed std's (kotor) | Fixed in the language: std is `namespace std`, and the core calls std's libm through `use std::math as libm`. | Done in ctxlang (`use`, and std as a namespace). |
| The escape check misses a stack slice stored through a call | All text is copied at the call. | **Yes: a compiler fix would turn this class of bug into an error.** It affects every library that keeps slices. |
| No C `long` type and no way to mirror a C struct from its header | `ui/fonts` computes FreeType's offsets from `target::OS` and checks them at start-up. | A `c::Long` in std would remove the per-platform arithmetic. Small, and other bindings would use it. |
| No `ctxc check` (front end only) | Done in the language: `ctxc check PATH` gives every error of a program, a test package included, with nothing built (about 3 s for `ui/tests/widgets`). | Done. |
| The test framework's gaps (`#test`, `@expect`, `@require` and the runner landed: spec section 20): no skip, no arguments to a test, no directory of a test's own file, no count of checks | All four are in the language and used: `test::skip` and `#test{ skip }` (a missing font or OpenGL window; the summary counts skips), `test::args` (`-- --update-goldens`), `test::dir` (goldens and scratch files found from the test's file, so a package runs from any working directory) and the summary's check count (the record of what a change kept). The custom `#test_main` fns, `ui_check::run_tests_without` and the `UI_UPDATE_GOLDENS` variable are gone (section 6.1). | Done. |
| A check in a helper reports the helper's line, not the caller's | A helper that decides returns a `bool` for the test's own `@expect` (`compare_golden`); one that checks takes `mut t: Test` and prints what it looked at first. | **Yes, if a check could name the line of the call it was made for** (spec section 13, Checks, rule 2 says the line is the `@expect`'s own): a golden or an invariant checked in a helper would then fail at the test. |
| No sort, no integer min and max | Only tiny insertion sorts (at most 64 layers) and three-line helpers. | No: not worth a std change for this. |
| No vector or rectangle math in std | `ui::Rect` and four helpers. | No: kotor's and ui's types differ for good reasons (f32 colours versus bytes). |
| No bare block statement | Closed: ctxlang now has block statements (spec section 11, rule 4). | Done in the language. |
| No default arguments | `Opts` with defaults and `..` forwarding [compiled]. | No: the workaround reads well. |
| No clock without `Threads` | The host passes `dt`. | No: it is the right design for determinism. |
| A build program cannot run a tool | The shader files are generated by a script and committed. | No: committed generated files have a precedent in `ctxlang/bootstrap`. |
| A build program cannot name build.ctx's directory (`CTX_BUILD_DIR` is the driver's own) | l10n's generator finds it from the executable's root files through `build::declarations` (section 12.2), which needs the root to hold a .ctx file. | Yes: a `build::dir{ &b }`, or paths `fs` reads resolved as rule 8 resolves the build's. |

---

## 11. Game UI additions

What a game's HUD needs of the library beyond the stock widgets, added to `ui/` itself so the game
and the tools share it. Each follows the units rule of section 2.0 and adds no draw command, no
staged instance kind and no shader. 11.2 says how a transform's scale meets the units rule.

### 11.1 9-slice pictures

- **What it is.** A picture cut by four lines into four corners, four edges and a centre, drawn into
  a rectangle of any size: the corners keep their size, the edges run along the sides (stretched, or
  repeated as tiles) and the centre fills the rest (stretched, tiled, or not drawn). It is how a
  game frame, a dialogue box or a framed button takes its look from art.
- **Built on the image shape.** Every piece is one `Cmd::image` of a part of the picture, so the
  staged level batches it with the other images of its texture and every backend draws it already.
  A tiled edge is more pieces, each a whole tile or the last one cut; nothing new crosses the seam.
- **Units.** `ui::Nine` is a declaration: the picture (`Region`, its size in texels), the four border
  widths in texels (`left`, `top`, `right`, `bottom`), `texel` (logical units a texel), `edges` and
  `center` (`NineFill`: `stretch`, `tile`, `none`) and a `tint`. `ui::scale_nine{ nine, scale }`
  (`ui::to_nine_pixels{ ui, nine }` at the frame's scale) makes `NinePixels`: each corner's pixels
  and a tile's pixels, each the length of its texels times `texel` by the length rule, so a 4-texel
  corner at a unit a texel is 4, 5, 6, 7 and 8 pixels at scales 1 to 2, and the padding of the
  same lengths (`ui::get_nine_insets`) is the same pixels. A frame's corners are one size at any
  panel size and grow with the UI scale.
- **The rules** (`ui::draw::add_nine`; the comment at the top of `ui/core/nine.ctx`):
  - Every piece is a whole-pixel rectangle and the pieces cover the rectangle exactly: no gap, no
    pixel drawn twice. A piece's size depends on the rectangle's size, never on its position.
  - A rectangle narrower than its two corners shrinks them to their shares: the left (top) one gets
    `ceil(w * left / (left + right))`, so of two alike the first gets the odd pixel, as the layout
    gives a remainder to the first children. A shrunk corner is the whole corner, squeezed.
  - Tiles are whole pixels from the corner they start at; the last one is cut short in its rectangle
    and its uv alike, never by a clip-table entry (the table has 256, and a frame may have hundreds
    of tiles). A tile size that is not positive stretches.
  - A picture with no texels between two borders has no edge or centre that way, which are then
    not drawn.
  - No area, no texels, or a `texel` or scale that is not a positive number: nothing drawn. Every
    number is held to `MAX_PIXELS` and sums are `i64`, so no `i32` extreme panics. Tiles wholly
    outside the clip are not added, so a tiled rectangle larger than the surface costs what shows;
    a full list counts every piece that did not fit.
- **The API.**

  ```
  namespace ui {
      enum NineFill: u8 { stretch, tile, none }
      struct Nine { region: Region, left: i32, top: i32, right: i32, bottom: i32, texel: f32 = 1.0,
                    edges: NineFill, center: NineFill, tint: Color }          // logical: texels and units a texel
      struct NinePixels { nine: Nine, border: Sides, tile_w: i32, tile_h: i32 }   // pixels
      fn scale_nine { nine: Nine, scale: f32 } -> NinePixels
      fn to_nine_pixels { ui: Ui, nine: Nine } -> NinePixels
      fn get_nine_insets { nine: Nine } -> Insets                             // a padding that clears the borders
      namespace draw { fn add_nine { mut list: DrawList, rect: Rect, nine: NinePixels, clip: u16 } }
      fn paint_nine { mut ui: Ui, rect: Rect, nine: NinePixels }              // in the open element's pixels
      // Box gains `nine: ?Nine`: the element's background, over its fill and border
      struct NineLooks { normal: Nine, hovered: ?Nine, pressed: ?Nine, disabled: ?Nine }
      fn begin_nine_panel { mut ui: Ui, nine: Nine, opts: Opts } -> Scope
      fn add_nine_button { mut ui: Ui, label: []u8, looks: NineLooks, opts: Opts } -> bool
  }
  ```

- **Why this shape.**
  - Two levels, as the rest of the library has: `draw::add_nine` on a bare list (a minimap pass, a
    tool that draws without a `Ui`), and the element level for widgets.
  - A nine is a decoration of a `Box`, as a fill and a border are: emit draws it over whatever size
    the layout gives the element and fades its tint with the opacity of every element around it, so
    no caller works out a rectangle and a framed panel fits its content. `merge_box` lays a caller's
    nine over a widget's like any field. `paint_nine` is a leaf placed on exactly its pixels
    (`place_pixels`) carrying the nine, so it is drawn in the order of the calls like a paint.
  - Frames come through the call, not the theme: a theme is colours and metrics made in code
    before a backend exists, a picture is an image a backend made at run time, and a theme field
    would be one frame for every panel. A button needs a frame a state, which one `Box` cannot say,
    hence `NineLooks`; a panel needs one, hence `begin_nine_panel{ nine }`. A state left null takes
    another's (hovered the normal, pressed the hovered, disabled the normal dimmed to 96 / 255).
  - Content padding is the frame's borders by default, given in `opts.box.padding` otherwise.
  - Blend is alpha and pieces are not turned: a frame is drawn upright; a turned or additive piece
    is `paint_image`.
- **Files.** `ui/core/nine.ctx` (new), `ui/core/tree.ctx` (`Box.nine`, `Element.nine`, one line in
  `make_element`), `ui/core/emit.ctx` (one line in `emit_element`), `ui/widgets/opts.ctx`
  (`merge_box`), `ui/widgets/nine.ctx` (new), `ui/test/frame.ctx` (a frame picture made in code),
  `ui/tests/nine/` (new package), `ui/tests/shots/nine.ctx`, `ui/samples/gallery/page_frames.ctx`,
  `gallery.ctx`, `ui/samples/demo_gl/main.ctx`.
- **Acceptance.** Goldens of `add_nine` (stretched, tiled with cut last tiles, shrunk, hollow) and of
  a Ui scene (a framed panel, a framed button, a tiled panel under opacity, a `paint_nine`) at scales
  1 and 1.5, each line checked by hand; `==` checks that the pieces cover every rectangle from 0 by
  0 to 40 by 40 exactly at four scales and every fill, that the corners are fixed at every size,
  that 64 positions draw the same pieces moved, the shrink rule, the cut tile's rectangle and uv,
  the extremes, culling and drop counts, opacity, the button's state frames, and the padding; each
  property was shown to fail against a broken implementation. `nine-gl-1x.png` and
  `nine-gl-1.5x.png` from the OpenGL backend, checked by colour at known places and looked at; the
  gallery's Frames page in both themes at scales 1 and 1.5.

### 11.2 Tweens

- **What it is.** A value that goes from one value to another over a time, eased by a curve, and
  a way to draw an element and everything in it moved, scaled, faded and tinted by such values: a
  toast that slides in, a dialogue panel that opens, a quest-complete banner that grows past its
  size and settles, a flash. Three parts: the curves (`ui::ease`), tweens (sampled and kept), and
  an element's transform (`Box.transform`), applied at emit.
- **Built on what is there.** A transform maps the shapes emit already makes: rectangles, image
  pieces, text, lines, nine pieces, host slots, clips and hit regions. Opacity is `Box.opacity`,
  which emit already multiplied down the tree. No draw command, instance kind or shader is added,
  and the layout never sees a transform: an element is laid out as declared and drawn moved.
- **Two kinds of tween, for two kinds of program.**
  - A *sampled* tween (`Tween`, `ColorTween`, `OffsetTween`) is plain data: from, to, a start time,
    a duration, a delay and a curve. `ui::tween::sample_*{ tween, at }` is a pure function of it and
    the time, so it is deterministic by construction. It is for a program whose own data says when
    something began: the game's toasts carry the tick they were raised at. `ui::sample_*{ ui, tween,
    at }` is the same through a Ui: it answers the end when motion is off, and asks for frames
    (`set_animating`) until the tween's end has passed, its delay included.
  - A *kept* tween (`animate_f32`, `animate_color`) keeps from, to, start and duration in the Ui
    under a widget's id. The first frame an id is asked for it starts at `from` (or rests at the
    target when `from` is null); a changed target starts a new tween from the value of that
    moment; an id that a frame does not ask for is dropped when that frame ends. That last rule is
    deliberate and differs from widget state's time to live: a kept tween is how something enters,
    and an element that left and comes back enters again (a panel shown again slides in again),
    where a scroll offset must survive a hidden tab. While one moves the frame asks to animate, so
    an event-driven host (the tasks sample) keeps drawing, and stops once all rest.
- **Time.** Kept tweens read the frame's time, the sum of the frames' `dt` (`ui::get_frame_time`,
  an `f64`; `get_time` is the same as an `f32`), never a clock, so a test steps them exactly and a
  picture depends on the frames' times alone. A sampled tween reads the time it is given.
- **Motion off.** `ui::set_motion{ &ui, on = false }` puts every kept tween at its end at once and
  keeps them there, makes every tween asked through the Ui answer its end, and puts the old
  rate-based `animate` at its target. The game builds settled screenshots and headless test frames
  with it, so a picture never depends on the frames before it; a tool's "reduced motion" is the
  same switch.
- **Units, and how scale meets them** (the decision; `ui/core/transform.ctx` has the rules).
  - An offset is a position by the position rule (`to_pixel_position`), so a slide moves in whole
    pixels, and a transform at scale 1 only moves its rectangles by whole pixels.
  - Under a scale, each rectangle edge is mapped on its own to the nearest pixel, a half up
    (`floor(v * scale + offset + 0.5)`), and a rectangle's size is the distance between its mapped
    edges. Two shapes that shared an edge share it after the transform: a panel and its border,
    the pieces of a nine, the children that filled a row. The alternative, a corner mapped and a
    size scaled on its own, keeps a size from depending on a position, but opens a gap of a pixel
    between neighbours at most scales (the test of 240 scales and offsets finds 168 frames with
    one). The units rule's "a size never depends on a position" is kept at rest; it is given up
    only while an element is scaled, where a pixel of wobble is not seen and a gap is.
  - A text's size is the nearest whole pixel size to its size times the scale; a text that would
    be below half a pixel is not drawn. Text stays on the one rule of section 2.0: no fractional
    size reaches the shape list, and the staged level and the shaders are unchanged.
  - Border widths and a nine's corners and tiles are lengths by the length rule (never 0 unless
    0), alike on opposite sides; they are drawn inside rectangles whose edges are mapped, so they
    leave no gap. Radii and a line's end points and width are `f32` and scale exactly.
  - Hit regions and node rectangles are the mapped rectangles: what is seen is what is pressed,
    and `get_rect` answers where an element is drawn.
  - A tint multiplies every colour drawn under it, channel by channel, alpha too:
    `(c * t + 127) / 255`, exact for white.
  - A transform of exactly nothing (offset 0, scale 1, white) composes to a mapping that is
    nothing, and emit takes the path it took before: every existing golden is the same to the
    byte, and a test compares the bytes.
- **Totality.** The curves are 0 at or before the start and exactly 1 at or after the end, and a
  progress that is not a number is the end. A scale that is not a positive number is 0 (nothing
  drawn, no hit area); a scale, alone or composed, is held to 16 (`MAX_TRANSFORM_SCALE`: a text is
  shaped and rasterised at its size). Offsets are held to `MAX_PIXELS` when converted and mapped
  edges again; a pivot is held to 0..1. A value that is not a number is 0, a colour channel that
  overshoots is held to 0..255, and a full tween table answers the target and counts a drop.
- **The API.**

  ```
  namespace ui {
      enum Ease: u8 { linear, quad_in, quad_out, quad_in_out, cubic_in, cubic_out, cubic_in_out,
                      back_in, back_out, back_in_out, bounce_out, elastic_out }
      fn ease { curve: Ease, t: f32 } -> f32
      struct Offset { x: f32, y: f32 }                                        // logical units
      struct Tween { from: f32, to: f32, start: f64, duration: f32, delay: f32 = 0.0, ease: Ease = Ease::linear }
      struct ColorTween { from: Color, to: Color, start: f64, duration: f32, delay: f32, ease: Ease }
      struct OffsetTween { from: Offset, to: Offset, start: f64, duration: f32, delay: f32, ease: Ease }
      namespace tween { fn sample_f32 { tween: Tween, at: f64 } -> f32       // pure; and sample_color,
                        fn get_progress { start: f64, duration: f32, delay: f32, ease: Ease, at: f64 } -> f32 }  // sample_offset
      fn sample_f32 { mut ui: Ui, tween: Tween, at: f64 } -> f32             // motion off: the end
      fn sample_color { mut ui: Ui, tween: ColorTween, at: f64 } -> Color
      fn sample_offset { mut ui: Ui, tween: OffsetTween, at: f64 } -> Offset
      fn animate_f32 { mut ui: Ui, id: Id, target: f32, from: ?f32, duration: f32, ease: Ease } -> f32
      fn animate_color { mut ui: Ui, id: Id, target: Color, from: ?Color, duration: f32, ease: Ease } -> Color
      fn get_frame_time { ui: Ui } -> f64
      fn set_motion { mut ui: Ui, on: bool }
      fn has_motion { ui: Ui } -> bool
      struct Transform { x: f32 = 0.0, y: f32 = 0.0, scale: f32 = 1.0, pivot_x: f32 = 0.5, pivot_y: f32 = 0.5,
                         tint: Color = white }                                // Box gains `transform: ?Transform`
      fn tint_color { c: Color, tint: Color } -> Color
  }
  ```

- **Why this shape.**
  - A transform is a decoration of a `Box`, as a nine and an opacity are, so `merge_box` lays a
    caller's over a widget's and any stock widget can be moved, grown or flashed through
    `opts.box` (the gallery's pulsing button is `add_button` with a transform). A push/pop stack
    (ZGF's `PushTranslation`, `PushScale`) would be a second way to scope things beside the tree.
  - Applied at emit, not in the layout: an entering panel must not push its neighbours about
    while it slides, and a banner that grows past its size must not reflow the screen. A program
    that wants its neighbours to move animates the `Box` sizes instead.
  - One scale, not one each way: a text has one size and a radius one length, so a scale that
    differed across and down could not be drawn by the shapes the list has. Excluded for that
    reason, as is a turn (a rectangle and a text are upright in the shape list; a turned picture is
    `paint_image`'s `angle`).
  - Kept tweens have a table of their own (`ui.tween`), not the widget state table: they are
    dropped a frame after they are not asked for, which the state table's time to live is not, and
    an `f32` and a colour need from, to and a start each. The table has `Capacity.states` entries
    (kept tweens are per-id state) because `Capacity` literals that name every field cannot take a
    new one (friction, `engine/slice/friction/ui_tween.md`).
  - A kept tween does not store its curve: the call gives it each frame, as a widget gives its
    look each frame.
- **Files.** `ui/core/ease.ctx`, `ui/core/tween.ctx` and `ui/core/transform.ctx` (new);
  `ui/core/ui.ctx` (the `tween` field and its three calls), `ui/core/state.ctx` (`animate` honours
  motion off), `ui/core/tree.ctx` (`Box.transform`, `Element.transform`, one line in
  `make_element`), `ui/core/emit.ctx` (the `Mapping` in `Level`, and every shape and hit region
  through it), `ui/widgets/opts.ctx` (`merge_box`); `ui/tests/tween/` (new package);
  `ui/samples/gallery/page_motion.ctx` (new), `gallery.ctx`, `tour.txt`.
- **Acceptance.** Every curve exact at its ends and outside them, steady where it never turns back,
  over and under where it should, with exact middle values; sampled tweens of a number, a colour
  and an offset at exact times (delay, jump, NaN, overshoot held); kept tweens stepped by the
  driver's clock frame by frame (start, middle, end, no `from`, retarget half way, dropped and
  seen again, a number and a colour on one id, NO_ID and a full table), motion off for kept,
  sampled and `animate`, and `set_animating` asked while moving and not at rest; goldens of a
  subtree moved, grown 1.5 times at UI scales 1 and 1.5, shrunk to 0.75, and faded and tinted,
  each line checked by hand; the identity bytes at both scales; 240 scales and offsets with no gap
  between neighbours and nine pieces that cover their panel; the position rule for offsets;
  composition; hits and a press where the button is drawn; the tint on every kind of shape; the
  extremes. Each property was shown to fail against a broken implementation (29 breaks). The
  gallery's Motion page in both themes at scales 1 and 1.5, and the tour's shots
  `ui/out/motion-mid.png` and `motion-rest.png`, looked at.

---

## 12. Desktop application additions

What a desktop program of several panels needs of the library: zultree's desktop app
(`zultree/DESIGN.md` section 6) is the first consumer, and its wireframes (the design artifact
"zultree desktop wireframes", boards Main and Docking) are the reference for how they behave. ZGF
(`ZGF.Gui.Immediate`, `ZGF.Gui.Immediate.Widgets`, `ZGF.Gui/Localization`, `ZGF.Desktop`) has a
version of most of them; each part below says what is taken from it and what is done differently.
The stages are 12.1 to 12.6, in that order, one at a time, each a commit candidate; 12.8, icons,
12.9, cursors, 12.10, waking the window from another thread, 12.11, the row list, and 12.12,
selectable text, 12.13, the multi-line editor, 12.14, markdown, 12.15, coloured code, 12.16,
pictures from the clipboard and dropped files, 12.17, desktop notifications, 12.18, the completion
list, and 12.19, the local time's offset from UTC, came after them. Each follows the
units rule of section 2.0 and the conventions of section 7.

### 12.1 Theme: more roles, zultree's palettes, the system's choice

- **Roles added to `ui::Theme`:** `success`, `warning`, `info` and `danger` (each with a
  `_surface`: the tinted fill a card or a row of that kind takes; `danger_surface` added for
  zultree's errors, M7 step 7, 2026-12-13, its text pair `danger on danger_surface` in
  `list_contrast_pairs`), `diff_added`, `diff_removed` (a line's fill) and
  `diff_added_text`, `diff_removed_text` (a count's colour), and `marks: [8]Mark`, a small set of
  distinct colours a program gives to things it tells apart (zultree's agents), each `Mark` its
  `color` (the mark itself: a dot, an avatar) and a fill, a border and a text colour that read on
  both the background and the fill (`MARK_COUNT` is 8). Added for zultree's main window (its M8
  step 1, 2026-12-14): `chrome`, the fill of a strip or a bar around content (a dock's tab strips,
  a status bar), derived as the surface 62% of the way to the background (with zultree's dark
  palette exactly the wireframes' `#17191e`), its pairs `text on chrome`, `text_muted on chrome`
  and `focus_ring on chrome` (the shown tab's line) in `list_contrast_pairs`. Its
  `border_focused` (the focused dock group's frame, the border 40% of the way to the focus ring)
  was taken out again in its M8 step 2 (2026-12-14), at the owner's word: a tinted frame round the
  main areas looked odd, and the focused group's tab shown has its accent line, which tells it
  apart already; nothing else used the role. Added for zultree's revert dialog (its M8 step 3,
  2026-12-14): `danger_fill`, a destructive button's fill with `on_accent` on it, where `danger`
  is text and marks (a dark palette's danger is a light red, which white does not read on: 2.1 on
  zultree's `#f2938d`). Derived (`get_danger_fill`) as the danger colour where `on_accent` has a
  text's contrast on it (a light palette's), else the danger colour moved towards the background
  a twentieth at a time until it has; zultree's dark palette sets the wireframes' `#b9443d`.
  Hovered and held, `get_danger_hovered` and `get_danger_pressed`: the fill a tenth and a fifth of
  the way away from `on_accent` (towards black under a light label), so a state never has less
  contrast than the rest (the review of that step found a hover a tenth towards white at 4.45 on
  `#b9443d`). Its pairs `on_accent on danger_fill`, `... hovered` and `... pressed` are in
  `list_contrast_pairs`; `ui/tests/widgets` (`theme.ctx`,
  `darkens_the_danger_fill_until_its_label_reads`,
  `keeps_the_danger_fills_contrast_hovered_and_pressed`).
  Added for zultree's approval cards (its M8 step 4, 2026-12-14): `ui::add_primary_button`, the
  button a view's main action is (an approval's Allow once), `add_button`'s size, label and
  behaviour on the accent with its label and icon `on_accent`; its border is its fill, so it is
  as large as a plain button, and not enabled it looks as a plain button not enabled does.
  Hovered and held it takes `get_primary_hovered` and `get_primary_pressed`, the accent a tenth
  and a fifth of the way away from `on_accent`, as a destructive button's fill is: never less
  contrast than at rest (`accent_hovered` lightens towards `on_accent`, a checkbox's hover, which
  takes zultree's white on `#2f6fe0` from 4.7 to 4.0). Its focus ring has a line of `on_accent`
  inside it, which tells the ring from the fill whatever their colours (zultree's light palette's
  focus ring is its accent). Its pairs `on_accent on primary hovered` and `... pressed` are in
  `list_contrast_pairs`; `ui/tests/widgets` (`basic.ctx`, goldens `basic-primary-dark`,
  `basic-primary-light`; `theme.ctx`, `keeps_the_primary_buttons_contrast_hovered_and_pressed`).
  Added for zultree's New thread and Add agent dialogs (its M8 step 6, 2026-12-14):
  `ui::add_segments`, one choice of a few as a bar of joined buttons of one width each (the
  wireframes' "Saved role · New role · Plain agent"): each segment `control_height` high and an
  equal part of the bar (`take`), one line apart, the bar's ends rounded; the chosen one `info` on
  `info_surface` framed in the accent (the line it shares with a neighbour the accent too), the
  others the text on the control, `control_hovered` hovered and `control_pressed` held; not
  enabled, every label `text_disabled`, the chosen one still on `info_surface`. It is one tab stop,
  the chosen segment (radio semantics: each segment a radio node, checked while chosen); Left,
  Right, Up, Down, Home and End move the choice and the focus with it, held at the ends; Space
  chooses; Enter is left for the view's main action (a dialog's primary button with an Enter
  shortcut). The pairs `text on control hovered` and `text on control pressed` (every button's
  and segment's label) joined `list_contrast_pairs`, whose room (`CONTRAST_PAIRS`) went from 120 to
  128; `ui/tests/widgets` (`basic.ctx`, goldens `basic-segments-dark`, `basic-segments-light`,
  `takes_a_segments_choice_by_the_pointer_and_the_keys`; `theme.ctx`,
  `keeps_a_controls_label_readable_hovered_and_pressed`).
- **Unset is `?Color`, not alpha 0.** Every role that `derive_theme` may fill in is `?Color`, null
  when unset; a role set to transparent stays transparent. The widgets read the derived theme, so
  `ui.theme` after `derive_theme` has no nulls; `derive_theme` runs when a theme is assigned
  through `ui::set_theme{ &ui, theme }`, which keeps the font, and nowhere else. Each derived role
  has a `get_*` fn (`get_control_hovered`, `get_success_surface`, `get_diff_added`,
  `get_mark_fill`, ...) that is its one rule: `derive_theme` fills the nulls through them, and the
  widgets read those roles through them, so a null a program puts in `ui.theme` mid-frame still
  draws. `ui::ThemeChoice` (dark, light, system) and `ui::is_choice_dark` are the setting.
- **Palettes.** The two built in stay ZGF's, with the new roles added. A program may ship its own:
  zultree's dark palette is the wireframes' colours (background `#121418`, surface `#1f2228`,
  border `#2c3039`, accent `#5b9bff`, success `#5cc98a`, warning `#e3b341`, the diff fills
  `#1d3325` and `#3a2023`, the agent colours `#e07a47`, `#3cc2b0`, ...), and its light palette is
  made to match it role for role. Each is a fn in the program, `make_zultree_dark{}` and
  `make_zultree_light{}` (`zultree/desktop/theme.ctx`); `ui/` ships no program's palette. The
  wireframes' filled button is `#2f6fe0` with white text, so that is zultree's `accent`, and
  `#5b9bff` its `focus_ring`.
- **The system's choice.** A setting of three: dark, light, system. `ui_sdl::get_system_theme`
  answers dark or light, and the host turns a change into `ui_sdl::Event::theme_changed`, which
  the program's loop handles by assigning the other palette:
  - Windows: `AppsUseLightTheme` under
    `HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize`, read again on
    `WM_SETTINGCHANGE` with `ImmersiveColorSet`, seen as an `SDL_SYSWMEVENT` that an event filter
    keeps (dropping every other window message). Not `SDL_SetWindowsMessageHook`: that hook sees
    only the messages SDL's loop takes from the queue, and `WM_SETTINGCHANGE` is sent to the window
    procedure; tried with a broadcast, the hook saw none.
  - macOS: `NSApp.effectiveAppearance`, and the distributed notification
    `AppleInterfaceThemeChangedNotification`.
  - Linux: the desktop portal's `org.freedesktop.appearance` `color-scheme` over D-Bus, and its
    `SettingChanged` signal; no portal is light. The host reads its own bus connection without
    blocking when it polls, and cuts a wait into 250 ms pieces to look at it, since SDL cannot wait
    on the bus's socket.
  - The OS's libraries (advapi32 and dwmapi, libobjc and CoreFoundation, libdbus-1) are opened
    with `SDL_LoadObject`, so a program links none of them and one that is missing answers light.
  - The native title bar follows the theme where the OS lets a program choose
    (`ui_sdl::set_window_theme{ &sdl, host, dark }`; Windows: `DWMWA_USE_IMMERSIVE_DARK_MODE`;
    macOS: the window's `appearance`; Linux: the window manager's, nothing to set).
- **Taken from ZGF:** roles named by use, state colours derived from base roles. **Different:**
  unset is null, not a colour value; info and diff roles are the library's, not each program's;
  the system's choice is followed live (ZGF has no detection).
- **Files.** `ui/core/ui.ctx` (`Theme`), `ui/widgets/theme.ctx`, `ui/sdl/{sdl.ctx, host.ctx,
  theme_windows.ctx, theme_macos.ctx, theme_linux.ctx}`, the gallery's theme switch (dark, light,
  system), `ui/tests/widgets/theme.ctx`; zultree's are `zultree/desktop/theme.ctx` and
  `theme_test.ctx`.
- **Acceptance.** `derive_theme` fills every null and keeps every set role, transparent ones too;
  every pair of roles drawn one on the other, as `ui::list_contrast_pairs` lists them, in both
  built-in palettes and both of zultree's has a contrast of at least 4.5 for text on what it is
  drawn on and 3 for marks, the accent, the focus ring and the outline a control shows when it
  answers (`get_border_strong`) (tests compute it: `ui::get_contrast`, `ui::find_low_contrast`).
  Not listed, with their reasons in `list_contrast_pairs`: `text_disabled` (WCAG asks nothing of an
  inactive control), the resting `border`, a mark's border and the rule (the wireframes' own are
  1.4 to 2.5, ZGF's 1.7 to 2.2: they set apart what fills and spacing already set apart), white on
  ZGF's dark `accent_hovered` (4.1; the palette stays ZGF's), the accent as text (text of that
  kind is `info`). The gallery in each palette at scales 1 and 1.5, looked at; switching the OS
  between dark and light while the gallery runs on "system" switches it within a frame of the
  event, on Windows.

### 12.2 Localization

A package of its own at the repository's root, `l10n/`, because programs without a UI use it too.
`ui/` uses it for its own words (the dock's menus and hints).

- **Messages are Fluent files.** One `.ftl` file a language in a program's `strings/` directory:
  `en.ftl` is the source, `de.ftl`, `ja.ftl`, ... translate it. The part of Fluent 1.0 used:
  messages, attributes, terms (`-brand`), variables, `NUMBER`, and select expressions on a
  plural category or a string. No other functions, no message references inside messages. A
  message is an id with a comment for translators:

  ```
  # The count of files a turn changed, after the turn's number.
  # @arg turn: i64
  turn-changed = Turn { $turn } changed { $count ->
      [one] one file
     *[other] { $count } files
  }
  ```

- **Compiled, with typed accessors.** `l10n::generate{ &b, &fs, &mem, exe, dir = "strings" }` in a
  build program reads every `.ftl` file and writes `strings.ctx` (`build::gen_file`):
  - one fn a message in namespace `tr`, and one an attribute (`tr::thread_new_tooltip`), its name
    the id with `_` for `-`: a message without variables is `tr::thread_new{ lang } -> []u8`, the
    text itself; a message with variables is a writer, like an `@fmt` without a put, so it writes
    into any sink and allocates nothing: a fn of a put, the language and the variables, bound with
    `_` where it is written, `ui::write_fmt{ &ui, text = tr::turn_changed{ lang, turn = 7, count =
    n, _ } }` (a fn cannot return a writer, which is a bound fn; the `_` makes one at the call);
  - a message whose text holds a number literal (`{ 12345.5 }`) is a writer too, even without
    variables, so the number is written by the chain's first language's rules;
  - a variable's type comes from its use: a plural selector's or `NUMBER`'s is `i64`, any other a
    `[]u8`; a `# @arg name: TYPE` line in the comment (`i64`, `f64`, `[]u8`) says otherwise. A
    number in a plain placeable is written as `NUMBER` writes it, as Fluent does; `NUMBER` takes
    `minimumFractionDigits`, `maximumFractionDigits`, `useGrouping` and `type` (`"ordinal"` for a
    select on ordinal categories); a select's keys may be exact numbers (`[0]`) besides categories;
  - every language's messages as tables of pieces, compiled in (l10n/runtime/message.ctx). Nothing
    is read at run time.
  - The generator finds build.ctx's directory, which `dir` is relative to, by the executable's
    root files through `build::declarations` (their path from the working directory against their
    path from build.ctx): the build API does not name it (section 10.2).
  - A library that many programs add checks its generated file in rather than have every build
    program run the generator: `ui/core/strings.ctx` (namespace `ui::tr`, from `ui/strings`) and
    the gallery's `ui/samples/gallery/strings.ctx` (`gallery::tr`), written by the same generator
    through `l10n/tools/strings`, and kept current by `ui/tests/draw` (strings.ctx). So a program
    that adds ui/core adds `l10n/runtime` and nothing more; every build.ctx that adds ui/core,
    kotor's and the engine's included, does.
- **Checks at build time.** The build fails on: a message in a translation that English lacks; a
  variable a translation uses that English does not have; a plural category a language needs and
  its message lacks; a translation older than its English (the translation carries
  `# @source HASH`, the hash of the English message it was made from, which the generator
  checks: FNV-1a of the entry's text, its lines' trailing blanks dropped, 8 hexadecimal digits,
  which the error gives). A message missing from a translation is not an error: that one message
  falls back (below), and the build lists it. Besides: a variable used as another type than
  English's, a term no file has, a variable in a term, a file not named by a tag, an id twice, two
  ids that make one accessor name, and what Fluent has and this subset does not; l10n/gen/check.ctx
  lists them.
- **Choosing the language.** `l10n::Lang` is a chain of languages, most wanted first, built from
  a list of BCP 47 tags by `l10n::pick{ tags }`: each tag, then its shorter forms (`pt-BR`, `pt`),
  with CLDR's parent exceptions (`zh-TW` to `zh-Hant`, `es-MX` to `es-419` to `es`), then `en`,
  which is always last and takes no room from the languages asked for. A tag is a language, an
  optional script and an optional region; variants (`ca-ES-valencia`) are left out, by the
  generator, the CLDR tool and `pick` alike, so such a tag falls back to `ca-ES`, then `ca`. A
  message comes from the first language in the chain that has it. The tags are the program's
  setting if it has one, else the OS's list: `ui_sdl::get_preferred_languages`, which gives the
  chain made of it (SDL's
  `SDL_GetPreferredLocales`, which reads `GetUserPreferredUILanguages` on Windows,
  `CFLocaleCopyPreferredLanguages` on macOS, `LANGUAGE` then `LC_ALL`, `LC_MESSAGES`, `LANG` on
  Linux).
- **Data from CLDR.** `l10n/tools/cldr` reads a pinned copy of the CLDR JSON files it needs
  (`l10n/cldr/`, its version in `l10n/cldr/VERSION`) and writes `l10n/runtime/cldr_tables.ctx`,
  checked in: the cardinal and ordinal plural rules of every CLDR language as plain fns, the
  parent exceptions, the likely scripts it needs (of the languages written in more than one
  script, and of Han, Kana and Hangul), and each locale's decimal and group separators, minus
  sign, grouping sizes (Indian 3;2, minimumGroupingDigits) and digits, which `NUMBER`,
  `l10n::write_number` and `l10n::write_decimal` use (the chain's first language's, whichever
  language the message came from). The copy is CLDR 49.0.0: `cldr-core/supplemental/`
  (plurals, ordinals, parentLocales, likelySubtags, numberingSystems) and every locale's
  `cldr-numbers-full/main/LOCALE/numbers.json`. Times like "2h" and "3 minutes ago" are messages,
  written by translators.
- **The test language.** `en-XA` is English turned by a rule as it is written, with no file:
  letters accented (`Ŝţåŕţ ţĥŕéåð`), the text made longer by 40% (short texts by more, up to
  twice), each message wrapped in `⟦ ⟧`. Variables are not changed. A text cut short loses its
  `⟧`, a sentence built from pieces shows brackets inside it, and text that was never a message
  shows plain. The generator makes it from every program's English as one more language. The
  `ui/` test packages whose frames hold ui's words run a scene in `en-XA` and check that no frame
  dropped anything (`ui_check::set_test_language`): widgets (the menus' shortcuts, the colour
  edit's channels) and input (`write_shortcut`). The others draw only their tests' own text,
  which no language changes, so a run of them in en-XA would draw the same frames.
- **`ui/` and the language.** `Ui` gets a field `lang: l10n::Lang`, set by the program; the stock
  widgets' words are `ui/strings/en.ftl`, through the same generator: the names of keys and the
  shortcuts a menu writes (`ui::get_key_name` and `ui::write_shortcut` take the language) and the
  colour edit's channel letters. `ui_sdl::set_window_title` gives a window a title in the
  language (`open_gl_window` takes a C literal).
- **Fonts by language.** A CJK fallback face is chosen by the chain's first CJK language (Japanese
  `Yu Gothic`, Simplified Chinese `Microsoft YaHei`, Traditional `Microsoft JhengHei`, Korean
  `Malgun Gothic` on Windows; the platform's counterparts elsewhere), so a shared character takes
  that language's shape: `l10n::get_script_for{ lang }` says which, and the program adds the
  faces with `ui_fonts::add_fallback_files{ &lib, script }` (ui/fonts/fallback.ctx), which adds
  the script's CJK face first, the other CJK faces, then a face of symbols that has `⟦ ⟧`.
- **Taken from ZGF:** stable dotted ids, compiled and typed accessors, a build error for a
  missing plural category, a test language made by rule. **Different:** plural rules from CLDR for
  every language (ZGF's are written by hand for six and wrong for Polish or Czech); variables
  typed and checked in every translation, plurals included (ZGF types them `object`, and a wrong
  name becomes literal text); the OS's languages and a fallback chain (ZGF has neither); numbers
  formatted by CLDR; CJK faces by language; the library's own words translated.
- **Files.** `l10n/build/generate.ctx` (the build's entry, and the package's documentation),
  `l10n/gen/{ftl.ctx, check.ctx, write.ctx, files.ctx}` (the generator: reading Fluent, the
  checks, writing `strings.ctx`; without `build::`, so the strings tool and the tests call it),
  in directories of their own because `#build::sources` takes a directory with its
  subdirectories and the tools have a `main`; `l10n/runtime/{lang.ctx, plural.ctx, number.ctx,
  pseudo.ctx, message.ctx, cldr_tables.ctx}` (what the generated code calls; a program adds it to
  its sources), `l10n/cldr/`, `l10n/tools/cldr/`, `l10n/tools/strings/`, `l10n/tests/`,
  `ui/strings/en.ftl`, `ui/core/strings.ctx`, `ui/core/ui.ctx` (`lang`), `ui/core/input.ctx`,
  `ui/widgets/color.ctx`, `ui/sdl/sdl.ctx` (`get_preferred_languages`), `ui/sdl/host.ctx`
  (`set_window_title`), `ui/fonts/fallback.ctx`, the samples' and zultree's `strings/` and their
  `--lang TAG`.
- **Acceptance.** The generator's tests: every check above fails a build that breaks it, and a
  message missing from a translation falls back. Plural rules checked against CLDR's own sample
  numbers for every language. Grouping checked for `en`, `de`, `fr`, `hi`. The fallback chain for
  `pt-BR`, `zh-TW`, `es-MX`, `en-GB`, `C`. The gallery and the tasks sample in `en-XA` at scale 1,
  looked at: nothing cut, nothing plain.

### 12.3 Splitter

- **What it is.** Two to eight parts side by side along a row or a column, with a bar between each
  two that drags to move room from one to the other: `ui::begin_split{ &ui, id, axis, sizes, opts }`,
  then a loop of `ui::next_split_part{ &ui, &split }`, which opens each part in turn (`split.part`)
  and answers false after the last, and `ui::end` of `split.scope`. The loop is the dock's (12.4),
  whose splits between groups are this widget, and it is what lets the bars be recorded after the
  parts' content, so they take the pointer over it on both sides.
- **The sizes are the program's.** `sizes: []mut ui::SplitSize`, one a part, each either
  `keep{ size }` (the part keeps its size in logical units when the room changes: a side panel) or
  `share{ fraction }` (it takes its fraction of what the kept parts leave). This is the plan's
  `keep` (first, second or neither) folded into each part's value: a kept size is stored as units,
  never recomputed into a fraction, so a side panel squeezed by a small window comes back to its
  width when the window grows. The widget writes a move into `sizes` the frame it happens (a kept
  part beside the bar its new units; every shared part its pixels' fraction, so they add up to 1),
  and says so in `split.changed`; `split.released` is the frame a bar's drag ended.
- **The rules.** A bar is 4 units thick and takes the pointer over 4 more on each side (`resize_h`
  or `resize_v` cursor). Each part has a least size in units (`SplitOpts.least`, a slice, one a
  part); a drag stops where either part beside the bar would be smaller, and when the room is
  smaller than all of them together, the parts share it by their least sizes. A double click puts
  the two parts beside the bar back to `SplitOpts.reset` (a slice of sizes), or, with none for them,
  makes the two the same size. `SplitOpts.share_least` (zultree's M8 step 1, 2026-12-14) is the
  part of the room the parts that share keep together at least, each by its fraction: their
  least sizes are raised to it (`raise_share_least`) before anything else, so kept parts (side
  panels) give room up in proportion to their sizes as the room narrows, a drag stops there, and
  the kept sizes stored are never changed by it (a wider room gives them back). The dock passes
  `DockLeast.share` to its splits and to `place_dock_nodes`, so its previews and least-size
  checks lay out what it draws. `ui/tests/widgets` (`split.ctx`):
  `keeps_the_shares_part_of_a_narrow_room`. With the bar focused (it is a tab stop), the arrow keys along the
  axis move it by 8 units. Each bar is a node, role `separator` as in WAI-ARIA, at `id/.bar1`,
  `id/.bar2`, ..., its value the fraction of the room before it. At rest a bar draws a rule down
  its middle, as a separator does; `SplitOpts.rule = false` leaves the gap alone (the dock's
  splits: its groups are framed cards, set apart by the gap). Hovered and held it fills as ever.
- **Pixels.** The parts' pixels come from the split's room in the last frame and are declared as
  `fix_pixels` in a holder that is `take{ 1.0 }` of the split. Kept parts are their sizes by the
  length rule; the shared parts divide the rest in proportion, every edge between them at the
  nearest pixel to its exact place (a half up), so the parts add up to the room and a bar a drag put
  on a pixel stays there; a part short of its least takes its least. A drag notes the two parts'
  pixels at the press and adds the pointer's pixels, as a window's does, so the bar never drifts.
- **Files.** `ui/widgets/split.ctx`, the gallery's split page (`page_split.ctx`),
  `ui/tests/widgets/split.ctx`.
- **Acceptance.** Scripted: a drag moves the bar to the pixel and stops at each least size; a kept
  part keeps its pixels through a resize of the window at scales 1 and 1.5; the share survives a
  change of scale; keys and double click.

### 12.4 Docking in one window

- **The layout is the program's data.** `ui::DockLayout` is plain data with fixed room: up to 64
  nodes, 256 tabs and 8 roots (the window and floating windows, 12.6). A node is a split (an axis
  and two to eight children, each with a share, or a size in units for a child docked at an edge)
  or a group (its tabs in order, the one shown, and a flag `keep_when_empty`). A tab is a `u64` the
  program chooses. The program keeps the layout, saves it and loads it; the widget changes it and
  says when it did.
- **Drawing it.** A loop, as with ZGF:

  ```
  let mut dock = ui::begin_dock{ &ui, id = "dock", layout = &app.layout, root = 0, opts }
  while ui::next_dock{ &ui, &dock } {
      match dock.step {
          tab{ id } => ui::set_dock_tab{ &ui, &dock, label = ..., dot = ..., closable = ... }
          panel{ id } => show_panel{ &ui, &app, id }
          empty{ group } => show_empty{ &ui, &app }
          none => {}
      }
  }
  ui::end{ &ui, scope = dock.scope }
  ```

  The language has no `while let`, so the step is a field of the dock, as a split's part is.
  The widget asks for each tab's header once a frame (`tab`) and for the content of each group's
  shown tab (`panel`), or of a kept group with no tab (`empty`). Each panel's widgets are in an id
  scope of the tab's id made from the dock's id (`ui::push_key_at`, added to the core for this),
  so their ids, and their state, go with the tab when it moves, and a hidden tab's state is kept
  (`keep_state`). `DockOpts` is the least group size (`least: DockLeast`, 200 by 120 units),
  the widest a tab is (`tab_most`, 220 units: Strips, below) and the box.
- **What the pointer does** (the Docking board):
  - A click on a tab shows it (a press would make every drag two changes). A tab drags once the
    pointer has moved `config.drag_start` (drag.ctx's `begin_drag`, its ghost and Escape);
    Escape puts it back.
  - Over a tab in a strip: the tab goes in that strip, before or after the tab by the pointer's
    half of it, its ghost drawn there (below). The places are tried in this order: a tab, the dock's edge, the
    rest of a strip (the strip's end), a group; so a top group's strip, which lies in the top
    edge zone, still takes tabs, and the top edge is reached beside the strip's tabs.
  - Over a group: in its middle the tab joins it at its strip's end; in its outer quarter on a
    side, the group splits in two, half each, and the tab gets that side.
  - Within 24 units of the dock's edge: the tab gets a new group along the whole side, a third of
    the dock deep, which keeps its size in units when the window is resized.
  - **The preview** (StickMotion's, ZGF's `PaintDockDrop`) is drawn over the dock as it is
    drawn now, from the last frame's rectangles: nothing moves or closes before the release, not
    even the group a lone tab leaves. A join draws the tab in the target group's strip where it
    will land (the strip's own header drawing, `add_dock_tab_look`, as a ghost: the strip's colour
    under the accent's tint, frameless, its label in the text colour), over the tabs after it,
    cut to the row; and veils the
    group's content: the surface faded (`DOCK_VEIL`) under the accent's tint (`DOCK_TINT`) and an
    accent border, saying "Release to add as tab". The owner's word on the preview (2026-12-12,
    kept through zultree's M8): StickMotion's, a ghost tab where the tab lands or the area it
    takes, shown before anything collapses; no insert line between tabs; a ghost tab is tinted,
    frameless, and has no line along its foot, though it will be the tab shown (`add_dock_tab_look`
    draws the line for a header, never for a ghost: M8 step 1's flat tabs had brought it back on
    the front ghost, and step 2 took it off again, `joins_a_group_at_scale_*` checking it). A reorder in the tab's own strip draws the ghost
    tab only. A split veils the side's half of the group (the left or top half takes the
    odd pixel), an edge the band along the dock's side a third deep; that veil has a strip of its
    own along its top with the tab in it (when it is three strips high or more) and says what
    letting go does, wrapped to its width ("Release to split right", "Release to dock at the
    bottom edge"; `dock-drop-*` in `ui/strings/en.ftl`). The drag's ghost, the tab's label on a
    raised card, follows the pointer in front of the preview (drag.ctx's `begin_drag_card`, which
    the dock draws after its preview, `follow_drag` being the drag without its card), across the
    pointer where it would run past the surface's right or bottom edge (`place_drag_card`). A
    floating window's title bar dragged over a window (12.6) draws every one of its tabs in the
    strip and in the veil's strip, its front tab shown. Ours over StickMotion's: the reorder is not veiled, the hint wraps instead of running out of the veil, and
    the chip stays on the surface at its bottom edge too.
  - A drop that would make any group smaller than its least size (200 by 120 units, the
    program's) is refused and shows nothing, and the pointer is `not_allowed`. The refusal is
    decided on the result itself, never on the picture: the move is made on a copy and laid out by
    `place_dock_nodes`, by the same rules as the splitters (`share_split`), the group the tab
    leaves closed if it was its last (`check_dock_move`, which the menus' Split right and Split
    down ask too). So a lone tab dropped beside its neighbour may be taken although the half drawn
    is short of the least size: the neighbour grows into its room. A drop that changes nothing
    shows nothing either.
  - Splits between groups are 12.3's splitter: a split node's children are `ui::SplitSize`s, and
    the dock draws the node with `begin_split` and its loop.
  - A group whose last tab leaves closes, and its neighbours take the room, unless it is
    `keep_when_empty`, which shows the program's empty content instead.
- **Groups are cards** (zultree's M8 step 1, 2026-12-14, after its wireframes' Main board): each
  group is the surface framed by a border all round, its corners rounded (`DOCK_RADIUS`, 6 units),
  its strip and content inside the frame, every group's frame the theme's border (zultree's M8 step
  2 dropped the focused group's tinted frame, `border_focused`: its tab shown's accent line, grey in
  the other groups, tells it apart). The splits' bars draw no rule (`SplitOpts.rule`): the groups stand apart
  by the bars' 4 units of the dock's colour, and the program's padding round the dock (zultree's
  4) gives the same gap at the window's edge.
- **Strips.** A strip is `get_dock_strip_height` high (a control and `DOCK_STRIP_MORE`, 6 units:
  34 at the stock 28), filled with the `chrome` and ruled along its foot. Tabs are flat in it: the
  shown tab's label in the text colour (the others muted) with a line `DOCK_LINE` (2 units) thick
  along its foot, over the rule, in the focus ring's colour when its group is focused and the
  strong border's when not; a hovered tab takes the hover fill. Each tab has its label, an
  optional dot (a colour), and a close button on hover and
  on the shown tab (Lucide's `x` at 12 units in a 20-unit square). A middle click on a tab
  closes it as its close button does (a tab the program said is not closable stays; one marked
  `keep_dock_tab_hidden` is hidden): its press and its release each over the same tab, its close
  button included, each judged where its event came (`get_press_point`, `get_release_point`,
  `get_hit_at`), so a press over one tab and a release over another in one frame's input close
  neither. It holds no pointer and never starts a drag, which is the left button's. A program may put a button
  right after a group's tabs (`set_dock_strip_button{ &ui, &dock, icon, tip }` in a `tab` step:
  zultree's "+", a new thread): it sits in the row right after the tabs while they fit with it,
  and outside the row, before ▾, while they do not. It is a tab stop: a click, or Enter or Space
  while it has the focus, is `dock.strip_clicked`, the group, with `dock.strip_key`, the key the
  program gave it as it drew it (so what the program meant then, whatever the keys of that frame
  showed in the group since), after the walk, and makes the group the focused one. The button
  coming or going changes the row's room, so the tab shown is brought whole into view again then
  (the button may follow the tab shown, which a click changes after the program was asked). Considered: ▾ shown always
  (the wireframes'); kept only while tabs overflow, so it says some are hidden. A strip too narrow for its tabs keeps every one of them, as StickMotion's
  does (ZGF's `UiTabStrip`: horizontal scrolling with faded edges and a list of every tab):
  - **The row.** The tabs, in order, each at its own width, are a row that scrolls across: a
    scroll region (`.tabs`) between the strip's start and ▾ and ⋮, which stay at the strip's end
    and do not scroll. A tab is never wider than the dock's most (`DockOpts.tab_most`, logical
    units, `DOCK_TAB_MOST` 220 unless the program says: the zultree wireframes' 220 px; the
    owner's word, 2026-12-14, "some of these thread tabs are insanely long"): a longer label is
    cut with dots inside it (the label is the core's `Overflow::ellipsis` text, GROW in the tab's
    fixed width), the dot and the close button keep their room, and the tab's tooltip is the
    whole label (only while it is cut, by the most or by the row). The width so held, in whole
    device pixels (`to_pixels` of the most, the header's measure held to it, never below what its
    controls need, its padding, dot, close button, gaps and the dots of a label cut to nothing,
    however small the most, nor below a control's height: zultree M8 step 6's review), is what
    everything measures by: the row's range and its fades, whether ▾
    shows, bringing the tab shown into view, the room a drag keeps at a row's end, a drop's ghost
    tab in a strip and the drag's card at the pointer (its label cut alike). Beyond that, only a
    tab wider than the whole row is cut to it, its label ellipsized (never
    below a control's height). The wheel over the strip scrolls it, by core/scroll.ctx's routing
    and its notch (40 units): the horizontal wheel or a trackpad's sideways move, and the vertical
    wheel too (down is right): the row asks for it (`ScrollLook.sideways`), so it takes the
    vertical wheel before a page around it that scrolls down, while it can move that way, and
    passes it on at its end; Shift and the wheel is the wheel across (core/scroll.ctx, every
    region's rule since zultree's M8 step 1), so it scrolls the strip alike. A
    smooth wheel's fractions of a pixel are kept and add up, as every region's do (12.11's list's
    too). **No bar**, as ZGF's strip has none: the strip is a control high and a bar would either
    cover the tabs' labels or make the strip taller; the fades and ▾ say there is more. The
    offset is the region's state, so it lasts as long as the group and goes with it (its ids are
    the group's); every frame holds it to its range, so a strip made wider gives up what it no
    longer needs and one made wide enough for its tabs is at 0 with no fade and no ▾; a change of
    scale keeps it in logical units (the pixels times the new scale over the last).
  - **The fades.** At an end of the row with tabs past it (the start while the offset is above 0,
    the end while it is below the largest), the tabs fade into the dock's colour over 24 units
    (`DOCK_FADE`); at an end with nothing past it there is none. A fade is drawn from shapes the
    core already has: one rectangle a pixel wide and the row high for each of its pixels, in the
    dock's colour, column d from the edge of W at the colour's alpha times (2(W - d) - 1) / 2W
    (the ramp sampled at each pixel's middle), so it is exact to the pixel at any scale and costs
    every backend nothing new. A gradient fill in the core was not added: every backend (the GL
    instance kinds, kotor's renderer, the uicompat stage) would need a new instance kind or
    shader input for one widget's 24-unit edge, and a gradient's interpolation would differ by
    backend where the rectangles are the same bytes in every golden. The fades are the region's
    (`ScrollLook{ bars = false, fade }`, `begin_scroll_look`): their elements are recorded with
    the region and placed after each solve, as bars are, so whether one shows is decided on the
    solved frame it is drawn in, never on the last frame's.
  - **▾ and the tab shown.** While the tabs overflow the row, ▾ lists every tab, in order, the
    shown one checked; it navigates: picking a tab shows it, and picking the shown one brings it
    into view. Its labels are the tabs' whole labels, cut more generously than the tabs: the list
    is at most `DOCK_LIST_MOST` (2) tabs' most wide (the menu's box, `Size.max`), and never wider
    than the surface less a padding each side (`get_surface_room`), and a label past that is cut
    with dots. The tab shown is brought whole into view, clear of the fades (a fade's depth from
    each end, but at the row's own ends), by the least scroll, whenever it changes: a click, the
    list, Ctrl+Tab, `focus_dock_tab`, a drop, a tab the program adds and shows; and when the strip
    takes the keyboard focus, so the focus ring on it is seen. A click on a tab partly hidden
    brings it whole into view too.
  - **Drags.** While a tab (or a floating root's tabs, 12.6) is dragged over the window, every
    row keeps room at its end as wide as what is dragged; a join previewed at a strip's end
    scrolls that row to its end, so the tab drawn there shows; and the pointer within a fade's
    depth of a row's end, or past it in the strip, scrolls the row that way frame by frame, at
    the speed a selection dragged past its region's edge scrolls (`select::get_autoscroll`). The
    drop's places and preview are worked out on the tabs as the last frame drew them, scrolled
    (a tab counts where it shows in its row), and the preview's tab in a strip is cut to its
    row.
  At the strip's end a ⋮ button opens the group's menu.
- **Menus.** Right-clicking a tab opens: Close, Close others in this group, Close tabs to the right,
  Split right, Split down, Open in a new window, Dock back (in a floating window), and the
  program's own items after a separator (`ui::begin_dock_tab_menu`, called in the tab's `tab`
  step, gives it the open menu; without it the stock items alone). The words come from
  `ui/strings/en.ftl`. Open in a new window and Dock back are 12.6's: a stage without floating
  windows does not show items that do nothing. Close shows no `Ctrl+W` in its shortcut column:
  an item's shortcut works from its menu while closed, so it would close the tab whose menu took
  the key first, not the focused group's. The group's menu (⋮, `menu.ctx`'s `begin_button_menu`):
  Close every tab in this group, Split right and Split down (of the tab shown), and, with
  windows (12.6), Open in a new window and Dock back for the group as a whole (zultree's M8 step
  2: `float_dock_group`, `return_dock_group`).
- **Keys.** Ctrl+Tab and Ctrl+Shift+Tab: the next and previous tab of the focused group. Ctrl+W:
  close the shown tab of the focused group. All three are shortcuts (`take_shortcut`), so a
  widget that takes the key keeps it. The focused group is the one last pressed anywhere (the
  core's `ui::is_pressed`, added for this), or whose strip (a tab stop) has the focus.
  `ui::focus_dock_tab{ &ui, &dock, tab }` brings a tab to the front and focuses its group,
  wherever it is (a program's Ctrl+1 to 3).
- **What changed.** `dock.changed` is true on the frame a drag ended in a drop, a tab was shown
  or closed, a splitter's drag that moved a bar ended (or its keys or double click moved one),
  or a menu item moved something: once a change, never each frame of a drag. `dock.closed` lists
  the tabs closed that frame, for the program to forget them. Both are known once `next_dock`
  answered false: what a click, a key or a drop asks for is done at the end of the walk, never
  while the layout is being walked.
- **Saving.** `ui::write_dock(S){ &writer, layout }` and `ui::read_dock{ &reader } -> !DockLayout`
  as JSON (std's reader and writer, `ui/widgets/dock_save.ctx` has the format), with a `version`
  field, the tree nested as it is (so no index can dangle) and every share and kept size the f32
  it is (a layout reads back the same). Reading checks every node and tab (`find_dock_fault`): a
  repeated tab, a split with fewer than two children or more than eight, a share outside 0 to 1, a
  node, tab or root past the room, an empty group that may not be, a tab shown that is not the
  group's, a value of the wrong kind; a layout that fails is refused with `bad_dock{ fault }` and
  the program uses its default. `ui::keep_dock_tabs{ &layout, keep }` (`keep: &fn{ tab: u64 } ->
  bool`) removes the tabs a program no longer has (a deleted thread) and closes the groups that
  empties. Named layouts are the program's: several saved `DockLayout`s.
- **Calls that cannot go wrong.** The layout's own changes are a few calls, each of which keeps
  the layout well formed or refuses and leaves it as it was: `ui::add_dock_tab{ &layout, tab, to:
  DockPlace }` (a place, not a group, so the first tab of an empty root has one),
  `ui::move_dock_tab{ &layout, tab, to }`, `ui::close_dock_tab`, `ui::show_dock_tab`,
  `ui::set_dock_size{ &layout, node, size }`, `ui::set_keep_when_empty{ &layout, group, keep }`,
  where `DockPlace` is one of `in_group{ group, index }`, `beside{ group, side }`, `at_edge{ root,
  side, size }` (the units the new edge group keeps). There is no call that takes a split and a
  centre. Beside a group whose split runs that way, the new group is one more child of that split
  (up to eight), so splits of two to eight children come from use. A node's index is its name for
  as long as it lives; the reading calls are `find_dock_group`, `list_dock_tabs`,
  `count_dock_tabs`, `find_dock_root`, `get_dock_least`, `place_dock_nodes`.
- **Taken from ZGF:** the layout as the program's data, tab ids from the program, state scoped by
  tab, the loop, kept sizes for edge groups, one change a drag. **Different:** splits of two to
  eight children; a least size for groups and refused drops; saving and checking built in (ZGF's
  layout cannot be saved as written and its ids are never checked); keyboard switching; menus and
  hints in the program's language; floating windows that are OS windows (12.6).
- **Files.** `ui/widgets/dock.ctx` (the widget), `ui/widgets/dock_layout.ctx` (the layout and its
  calls, no `Ui`), `ui/widgets/dock_save.ctx`, the gallery's `page_dock.ctx`, `ui/tests/dock/`.
  Besides: `ui::push_key_at` (core/id.ctx), `ui::is_pressed` and `ui::take_first_shortcut` (the
  earliest of several shortcuts, so queued keys apply in order; core/input.ctx), `has_dragged`
  (drag.ctx: a release that ends a drag, even a cancelled one, is no click), `SplitOpts.least_pixels`,
  `MAX_SPLIT_SIZE` and a double click reported as `released` (split.ctx),
  `begin_button_menu` (menu.ctx, the menu a button opens, sharing context menus' tail),
  `ScrollLook` and `begin_scroll_look` (core/scroll.ctx: a region with no bars, and fades placed
  after each solve as the bars are),
  `follow_drag`, `begin_drag_card` and `place_drag_card` (drag.ctx: a drag without its card, and
  the card where its source chooses), the `dock-drop-*` messages (`ui/strings/en.ftl`),
  a ⋮ mark (icons.ctx; Lucide's `ellipsis_vertical` since section 12.8), and `ui/tests/scene/` (the scripted widget tests' harness,
  moved out of `ui/tests/widgets/main.ctx` so the dock's tests share it).
- **Acceptance.** The layout calls tested without a `Ui`: every move keeps the layout well formed
  (a property test over random moves), and a saved layout reads back the same. Scripted, with
  goldens: reorder in a strip; join a group; split each side; dock at each edge; a refused drop;
  each preview's rectangles in the dock as drawn (the veil, the caret, the tab in the strip or in
  the veil's strip, the hint), a lone tab's join and its split taken by the result but drawn
  where things are, and across windows (12.6's tests); refused drops showing nothing;
  Escape; close a group's last tab, with and without `keep_when_empty`; the ▾ list; a strip that
  overflows (every tab in order, the wheel each way and smooth, held on resize and kept in units
  through a scale change, the fades only where tabs are hidden, the tab shown brought into view
  by each way it is shown, autoscrolling during a drag and the preview in a scrolled row); a tab
  of a 300-character label (`ui/tests/dock/long.ctx`: the most wide, its drawn label cut with
  dots, its dot and close button whole, its tooltip the whole label, the ghost tab and the drag's
  card held alike, the row's range and the tab shown brought into view by the held widths, the ▾
  list's most; goldens `dock-long-1x`, `-1.5x`); both menus;
  a tab's middle click (`ui/tests/dock/middle.ctx`: closed shown or not, kept when it cannot
  close, hidden when marked, a middle press moved across the dock dragging nothing);
  Ctrl+Tab and Ctrl+W; a splitter between groups; a panel's scroll offset kept through a move;
  all at scales 1 and 1.5; and in `en-XA`.

### 12.5 Several windows in the host

- **What it is.** `ui_sdl` opens more than one window. A `ui_sdl::Window` is a handle (a slot of
  the host's table and the slot's generation, so the handle of a closed window names none); the
  main window is `MAIN_WINDOW`, opened with the host (`open_gl_window`), the others with
  `add_window` (hidden until `show_window`, so a program sizes, places and owns it first) and
  closed with `remove_window`. Each window has its own `Ui` (the program's, `uis[window.slot]` on
  ui/desk) and its own scale: `get_sizes{ window }` reads the monitor it is on every frame, so a
  window moved to a monitor of another scale gets that scale on its next frame, and ui/desk keeps
  its logical size there. All windows draw with the host's one OpenGL context (one device, one
  staged level, one atlas), made current on each as it is drawn (`make_current`); only the main
  window waits for the display (swap interval 1), the others swap without waiting.
- **Events.** `ui_sdl::poll` and `wait_event` return a `Routed{ window, event }`: the window SDL's
  window id names (null for quit, the system's theme, the monitors, and a window since removed).
  New host events: `moved`, `display_changed`, `monitors_changed`. `get_event_window_id{ raw }` is
  the step from a raw event, tested from SDL's offsets.
- **The pointer across windows.** While a button is held the host keeps the pointer
  (`SDL_CaptureMouse`, let go when the last button comes up, or when the focus goes and no button
  is held): the window a drag started in goes on getting its motion outside it.
  `ui_sdl::get_screen_pointer` (`SDL_GetGlobalMouseState`), `find_window_at{ x, y }` (the topmost
  shown window, not a preview, whose area with its frame holds the point; the host keeps the order,
  since SDL keeps none: a window comes up when it opens or gains the focus, and an owned window is
  above its owner), `to_window_pixels` (a desktop point in a window's device pixels) and
  `to_screen_point` (back). An offscreen host's hidden windows count as shown, and ui/desk places
  and sizes them as they would be shown, so a headless script crosses windows as a real drag does.
- **Windows above another.** `ui_sdl::set_owner{ window, owner }` (null lets go) keeps a window
  above its owner without blocking it and out of the taskbar: Windows `SetWindowLongPtrW(
  GWLP_HWNDPARENT)` (a shown window is hidden and shown around it so the taskbar drops its
  button), macOS `addChildWindow:ordered:` (and `removeChildWindow:`), X11 `XSetTransientForHint`
  (and `XDeleteProperty`), each through `SDL_GetWindowWMInfo` and libraries opened by
  `SDL_LoadObject` (owner_windows.ctx, owner_macos.ctx, owner_x11.ctx), so no program links
  anything new. Wayland is left unowned (SDL2 gives no way to the xdg parent), and an owner that
  would make a ring is refused. A window is closed before the windows that own it.
  `ui_sdl::open_preview_window{ width, height, opacity }`: borderless, shown without taking the
  focus (`SDL_WINDOW_NO_ACTIVATION_WHEN_SHOWN`), never in the taskbar, above the others, never
  found under the pointer, `opacity` while shown (on Windows a hidden layered window is sent
  WM_PAINT at every look at the queue, so a hidden preview is made opaque again).
- **Monitors.** `get_monitors` (`Monitor`: name, bounds, usable area, window coordinates a unit,
  main). A saved place (`Placement`: monitor name, position from that monitor's top left and size,
  in units) goes by a pure rule (place.ctx: `place_window`, `fit_window_rect`, `center_window`,
  `to_placement`): the named monitor gives the rectangle; it goes to the monitor whose usable area
  it overlaps most (ties: the first listed), else the main one, centred; its size in units is kept
  on a monitor of another scale; it is shrunk to fit and moved the least to lie inside, frame and
  title bar too. `get_window_placement` and `put_window` take a window's place and give it back.
  When a monitor comes, goes or moves (`SDL_DISPLAYEVENT`), the host lists them again and puts each
  window that was on one that went by the same rule (`fit_window_rect`) before the program sees
  `monitors_changed`.
- **The desk (`ui/desk`, `ui_desk`).** What the hosts share, a sibling of core: the options every
  program takes (`Options`, `read_option`, `get_value`, `finish_options`), `open` and `close`
  (SDL, the main window, the device, the staged level; headless an offscreen target),
  `add_window`, `open_preview`, `remove_window`, `owe_frame`, `set_zoom`, `write_shot` (any
  window's last frame), `say_failure`, and the event-driven loop `run`, which calls the program's
  function with a window's Ui for each `Turn` (`frame`, `drawn`, `event`, `tick`) and draws a
  window only when an event came to it, the program's state changed, or its requests make a frame
  due: idle, no window draws. Scripts (`--script`) drive the main window's Ui; `resize` and `idle`
  work in every program on it. demo_gl, tasks and zultree's desktop app are on it.
- **Taken from ZGF:** one shared context, only the main window waiting for the display, a pure
  placement rule. **Different:** a `Ui` and a scale per window (ZGF's immediate host draws every
  window through one `Ui` at the main window's scale); windows owned without being modal; monitors
  that go away handled while the program runs.
- **Files.** `ui/sdl/{sdl.ctx, host.ctx, windows.ctx, place.ctx, owner_windows.ctx,
  owner_macos.ctx, owner_x11.ctx}`, `ui/desk/{options.ctx, desk.ctx, loop.ctx}`,
  `ui/samples/windows/` (two windows a card is dragged between, an owned tools window, a preview
  window that follows a drag outside both; `--second-zoom` puts the second at another scale),
  `ui/tests/sdl/{main.ctx, place.ctx}`; the three hosts moved onto the desk.
- **Acceptance.** The placement rule tested without SDL (monitors as rectangles: a property test
  over four layouts, frames, scales and a grid of positions off every edge, the round trip of a
  saved place, the extremes). The sample: two windows, each drawn at its own scale (one monitor
  here, so `--second-zoom`); a drag from one to the other is seen by the second, by the scripted
  tour and by a real mouse; the owned window stays above its owner and does not block it; a drag
  outside both shows the preview; idle, no window draws. Not run here: a second monitor at another
  scale, a monitor unplugged, the owner calls on macOS and X11.

### 12.6 Floating dock windows

- **Tear off.** Letting a tab go outside every window of the program opens a new window there, the
  size of the group it left, owned by the main window, with a dock of its own (a new root of the
  same `DockLayout`, `ui::float_dock_tab`); the group it left closes if it is empty and its
  neighbours take the room. While the pointer is outside the program's windows a preview window
  (12.5) shows the outline where the window would open (`ui::add_dock_outline`), the pointer on its
  tab. A tab alone in a floating window let go outside moves its window there.
- **A floating window is a dock.** It has a native title bar and the same strips: tabs join it,
  and it splits. Each window draws its own root (`begin_dock{ root }`) with its own `Ui`.
- **Back.** Dragging a floating window by its title bar over another window of the program shows the
  same drop places as a tab (`DockCarry.whole`), and on letting go its content moves there
  (`ui::move_dock_root`: into a group every tab joins it in order; beside a group or at an edge its
  node is put there as it is, splits and all) and the window closes. Dragging one of its tabs moves
  that one. "Dock back" (`ui::return_dock_tab`) puts a tab where it was last docked in the main
  window. Closing a floating window (`ui::close_dock_root`) sends each of its tabs to where it was
  last docked; tabs that had one last place for a new group go to the one group the first made.
- **Last places.** A tab that leaves root 0 keeps where it was beside it in the tab table
  (`tab_last`, a `?DockPlace`): `in_group` of the group it left, or, when that group closed as it
  left, its stand-in (`find_dock_stand_in`: at the root's edge with its size for a group docked at
  an edge, else beside the group of its neighbour that touched it, on its side, else into the empty
  root). When a group of root 0 closes, every last place that names it becomes its stand-in, so a
  last place always names a live group of root 0 (`find_dock_fault` checks it: `bad_last`). Where
  the layout refuses the last place, or a tab has none, it goes to the end of root 0's first group,
  or into root 0 when it is empty.
- **Across windows.** The docks of a program's windows share a `ui::DockWindows`
  (`DockOpts.windows`, a pointer; null keeps a dock to one window and its menu without the window
  items). A tab's drag is its source's (drag.ctx, in its window's `Ui`, which keeps the pointer
  while the button is held; `ui::find_drag` reads it wherever the pointer is): its dock publishes
  what is dragged (`carry`: the tab, its root, its group's size in units) every frame. The host
  (`ui_desk::Docks`, ui/desk/dock.ctx) finds the window under the pointer each turn from 12.5's
  screen pointer (in a script, the main window's pointer on the desktop) and says which root's and
  where in its device pixels (`over`, `x`, `y`), or that it is over none (`outside`, with the
  `place` a window would open at), and owes that window a frame. Over its own window the drop is
  as in one window; over another, that window's dock works out the drop place from the host's
  pointer by the same rules, draws the preview and the drag's ghost (the source's is out of
  sight in its own window) and keeps the place (`target`), which the source's dock moves the tab
  to when the button comes up; the headers of the dragged tabs, of another root, it asks its
  program for after its walk, as `tab` steps without a menu. Outside, the release tears it off. Only the
  window the pointer is over previews, so windows that overlap never both show one.
- **The title bar.** On Windows the OS moves a window by its title bar in a loop of its own
  (DefWindowProc's modal move loop, WM_ENTERSIZEMOVE to WM_EXITSIZEMOVE) that does not return to
  the program until the button is up, so nothing could be drawn while it moves. So `ui_sdl::
  watch_title_bar` subclasses a floating window's procedure (comctl32's SetWindowSubclass, opened
  by SDL_LoadObject): the title bar's left press (WM_NCLBUTTONDOWN on HTCAPTION) is noted and the
  pointer kept (SetCapture) instead of handed on, and the program's loop moves the window after the
  pointer (`ui_sdl::follow_title_drag`) until the button comes up, drawing every window as it goes.
  Every other message goes on to SDL: a double click still maximises, the menu, the buttons and
  resizing are the OS's. The trade-off: a floating window dragged by its title bar does not get
  Aero Snap (dragged to a monitor's edge it does not fill half of it, and shaking it does not
  minimise the others), since that is the OS's move loop's; the main window, which is never
  dragged onto another, keeps the OS's loop and Aero Snap. Elsewhere (macOS, X11) the window
  system moves windows while the loop runs, and a window SDL reports moved while the left button is
  held is taken as dragged until the button comes up (not run here). The host publishes the drag
  as a carry of the root's every tab, finds the window below the dragged one
  (`ui_sdl::find_window_below`), and on the release moves the root to the place that window's dock
  kept.
- **Saving.** Each floating root's window `Placement` (moved to `ui::Placement`, which
  `ui_sdl::Placement` names, so the layout holds it) is part of the layout (`places`), kept up to
  date by the host as the window moves; the save format's version 2 adds `places` and `last` (a
  group named by its number in the order the reader meets the nodes) and reads version 1. A
  layout read back opens its floating windows by 12.5's placement rule: a window whose monitor is
  gone opens on the main one.
- **Calls.** `float_dock_tab{ &layout, tab, place } -> ?u8` (the new root), `return_dock_tab`,
  `close_dock_root`, `move_dock_root{ &layout, root, to }`, and for a group's menu (zultree's M8
  step 2) `float_dock_group{ &layout, group, place } -> ?u8` (every tab of the group into one
  group of a new root, in order, the same one shown; refused for a floating root's only group)
  and `return_dock_group{ &layout, group }` (each tab Dock back, in order, those whose one last
  place is for a new group into the group the first made, as `close_dock_root` does), each keeping
  the layout well formed or refusing and leaving it as it was (the random walk takes both).
  Tabs docked back together (`return_dock_group`, `close_dock_root`: `return_dock_tabs`) come
  back in their order: each one's last place was counted without those that left before it, so
  one that lands in a group puts each later one whose last place is in that group, at its index
  or after, one further along (a kept group that stayed, every last place its front, gets its tabs
  back as they were, not reversed: `docks_a_kept_groups_tabs_back_in_their_order`, the review of
  zultree's M8 step 2). A node's `serial` is its name across time, given when it is made and never
  again in the layout (`find_dock_serial`, `get_dock_serial`; not saved: a layout read gives its
  own; `is_same_dock_shape` compares two layouts but for them): what keeps a group across frames
  or requests keeps its serial, never its index, which a group made later may take. The dock
  keeps its focused group and the group a join previewed at its strip's end by serial, and a
  strip whose node's serial changed starts afresh (its offset 0, its keyboard focus let go):
  `forgets_a_focused_group_whose_index_is_taken_again`. A node's `mark` is the program's
  (`set_dock_mark`, `find_dock_mark`; zultree's thread group), kept while the group lives and by
  copies of the layout, not saved; `find_dock_return`, `find_dock_stand_in`,
  `find_first_dock_group`, `list_dock_root_tabs`, `get_dock_place_root`. The widget: `DockWindows`,
  `DockCarry`, `DockOpts.windows`, the tab menu's Open in a new window (with windows: over its
  group, `DOCK_EDGE` units down and right, as large) and Dock back (in a floating window),
  `add_dock_outline`. The host: `ui_desk::open_docks`, `follow_docks` (a turn: the floating
  windows matched to the roots, the places, the drags; true when the layout changed),
  `take_docks_event` (a floating window's close, move, resize), `find_window_root`,
  `is_docks_preview`; `ui_sdl::watch_title_bar`, `follow_title_drag`, `find_window_below`;
  `ui::find_drag`.
- **Files.** `ui/widgets/dock.ctx`, `ui/widgets/dock_layout.ctx`, `ui/widgets/dock_save.ctx`,
  `ui/widgets/drag.ctx` (`find_drag`), `ui/core/types.ctx` (`Placement`), `ui/strings/en.ftl`,
  `ui/sdl/{title.ctx, host.ctx, windows.ctx, place.ctx}`, `ui/desk/dock.ctx`,
  `ui/desk/loop.ctx` (`Program`), the programs' turns (demo_gl, tasks, the windows sample,
  zultree/desktop: two fields more), `ui/samples/windows/` (`--dock`, `--layout`: dock.ctx, dock.txt, dock-over.txt, dock-out.txt;
  chosen over the gallery's Dock page because floating windows need the desk's windows, which the
  gallery's pages do not have), `ui/tests/dock/{float.ctx, windows.ctx, layout.ctx}`,
  `ui/tools/check` (the dock-out tour).
- **Acceptance, as run.** Layout tests: tear-off and back keep the layout well formed, every tab of
  a closed window goes to its last place, an edge group comes back at its edge with its size, a
  root's content moves as it is, the refusals, saving version 2 and reading version 1; the random
  walk of 12.4 takes the four calls too and finds no fault. Scripted (two Uis, the test playing
  the host): tear-off, a drop into another window with its preview there, a title bar's drop, the
  menu items, a drag over its own window. Headless tours: a tab torn off, another dropped into it,
  a third splitting it, the layout written, then read back by a second run with the window where it
  was. In real windows on Windows, driven through the Windows API: the outline outside, a tear-off,
  a tab into the floating window, a split, the window dragged by its title bar onto the main window
  and docked there splits and all, a floating window closed and its tab back where it was, quit and
  started again with the window where it was, and idle drawing nothing. Not run here: macOS and
  X11 (the title bar's drag there, the owner calls), a monitor unplugged while a layout is saved
  (the placement rule's tests cover it without a window).
- **Around it.** A program's turn of ui/desk's loop is given the console and the file system
  (`ui_desk::Program`: `mut io: Io, mut fs: Fs` beside the desk, SDL and the Ui), so it writes what
  changed as it changes: the windows sample writes its layout once a turn that changed it and when
  it ends, and a run killed mid-way restarts with the windows where they were (run so here). And
  `ui_sdl::init` sets SDL_MOUSE_FOCUS_CLICKTHROUGH: a press on a window that does not have the focus
  is a press too, so a drag starts on the first press in any of the program's windows (a tear-off
  focuses the new window, and the main window's next drag would otherwise need two presses).
- **Added for zultree's desktop app (zultree/DESIGN.md M6 step 7).** Hidden tabs: a panel that
  exists once (Threads, Changes, Todos) is hidden when closed, not removed, and comes back exactly
  where it was. A hidden tab keeps its entry in the layout's table, with no group and its home
  (`tab_hidden`): the group it was in, in any root, while that group lives, so it goes back in its
  order among that group's tabs. When the home closes, a hidden tab of root 0 takes the group's
  stand-in as its last place (12.6's, kept good by every later closing) with its size and its
  neighbour's in their split, which a group made there again takes back; panels whose last places
  are the same go back into one group; a floating root's keeps its last place in root 0.
  `hide_dock_tab`, `reveal_dock_tab`, `is_dock_tab_hidden`; the other calls take it as a tab in no
  group (`find_dock_index` too), and `close_dock_tab` forgets it. The dock hides a tab the program
  marked with `keep_dock_tab_hidden` (in its `tab` step) wherever it would close it, and lists it
  closed as ever. Saving version 3 lists a hidden tab at home among its group's `tabs` and in its
  `hidden`, and one whose home closed as a last place with `"hidden":true` and its sizes; those
  keys mean nothing in versions 1 and 2, which read as before. A tab moved into root 0 now drops its last place (a stale one could name the group
  it left, which no closing mends: the random walk found it once hidden tabs joined it).
  Shared by the windows sample and the app, out of the sample: `ui_fonts::make_text_ui` (a
  window's Ui with the text face and the language), `ui_desk::follow_theme` (a palette given to a
  window's Ui and title bar when it changes), `ui_desk::write_dock_shots` (`--shots`: every
  window's last frame), and `ui_sdl::bring_window_forward` (the window whose tab a program
  shows is raised, with the keyboard). OS text input is one for the program: only the window with
  the keyboard focus turns it on or off (`ui_sdl::decide_text_input`, the host following the focus
  with `note_focus`, `get_focused_window`), so a floating window's frame no longer stops it under
  the main window's field. Tests: `ui/tests/dock/hidden.ctx`, and the random walk takes the two calls.

### 12.7 What this changes elsewhere in this plan

- Section 1.2: docking is no longer left out; separate OS windows are used for dock windows only
  (popups, menus and tooltips stay inside their window). Right-to-left text stays out, so the
  right-to-left test language (`en-XB`) is out with it.
- Section 2.9: the roles of 12.1.
- Section 1.2: selectable text is no longer left out (12.12).
- Section 5: rows for 12.1 to 12.6 and 12.8 to 12.12.
- Sections 2.6, 2.7, 2.9 and 3.3: icons (12.8), the icon font in the theme, the one font committed.
- Section 2.8: the cursor's shapes, `hold_cursor` and `show_busy` (12.9); an event-driven host
  woken from another thread (12.10).

### 12.8 Icons: Lucide through an icon font

The owner's decision, after the dock's tab close (a title bar's button, its cross an eighth of the
text size thick) came out far too big: icons are Lucide's (lucide.dev, ISC), drawn from its font.

- **The font is vendored.** `ui/icons/lucide/`: `lucide.ttf` and `codepoints.json` from the npm
  package `lucide-static` (1.91.0), unchanged, with its `LICENSE` (ISC, and the MIT notice of
  Feather, which Lucide grew from) and a `VERSION` naming the package and its tarball. Nothing else
  of the package is kept. To take a newer one: replace the two files and VERSION, then run the
  generator below.
- **Names are generated.** `ui/tools/lucide` (ctxlang; it reads the map with std's JSON reader)
  writes `ui/widgets/lucide.ctx`, checked in: a `const NAME: Icon = Icon{ code = 0x... }` in
  `ui::lucide` for each of the map's 2,529 icons and `COUNT`. A name is Lucide's with `_` for `-`
  (`ui::lucide::ellipsis_vertical`); a ctxlang keyword takes a `_` after it, as the compiler
  suggests (`type_`), and a name that starts with a digit one before it; a name with another
  character, or two that come to one constant, stop it. `--check` says whether the file is what
  the map gives.
- **The API.** `ui::Icon{ code }` (core/types.ctx), so `Opts` can carry one; `Theme.icons: ?Font`;
  `ui::paint_icon{ &ui, icon, size, rect, color }` (pixels: `size` a whole pixel text size) and
  `ui::add_icon{ &ui, icon: ?Icon, size, color }` (logical units: an element `size` square, empty
  for null, which keeps a column aligned). An icon is the font's advance wide, and its em square
  stands on the baseline (`size` high above it; Lucide's ascent is its em, its descent 0, and its
  line a little higher by its line gap), so `paint_icon` centres the advance across and the em
  square down, the spare pixels halved and rounded down, and puts the text there: whole pixels,
  the text rule, nothing new to stage. `Opts.icon` is drawn by a button before its label (or alone,
  with an empty label) and by a menu item or submenu in its mark column, the check column, which
  every item keeps, so the labels line up whether an item has an icon, a check or neither.
- **Fonts in a program.** `ui_fonts::add_icon_face{ &lib, path }` adds the file at `path`, or
  Lucide's (`ICON_FONT`, `ui/icons/lucide/lucide.ttf` from the repository's root, the working
  directory the programs are documented to run from), mapped as every face is;
  `make_text_ui{ .., face, icons, lang, cap }` registers it as the Ui's `theme.icons`. ui/desk takes
  `--icons PATH` and `ui_desk::add_icons` adds the face and says on the console when there is none
  (the program goes on, its marks lines). demo_gl, tasks, the windows sample, zultree's desktop app
  and uispike's outline-font run (which must match demo_gl to the pixel) add it.
- **One icon system, with a fallback.** The `Icon` enum of line marks is gone: every icon is named
  by Lucide's codepoint, and the lines are only how `paint_icon` draws the stock subset when the
  theme has no icon font. Considered and refused: keeping the enum beside the codepoints (two names
  for one mark, and two ways to draw it everywhere); dropping the lines (kotor's overlay and every
  program on glyph tables would lose its checks and arrows, or have to link FreeType for them).
  Without a font another icon draws nothing and is no problem: a program that has no icon font is
  not misusing anything.
- **The stock widgets' icons.** Checkbox and menu check: `check`; tree, combo, submenu and window
  fold arrows: `chevron_right`, `chevron_down`; window and dialog close: `x`; a dock strip's ▾
  list and ⋮ menu: `chevron_down`, `ellipsis_vertical`; all at the mark size (`font_size + 2`)
  in their buttons (`get_title_button_side`, the mark and 4). A dock tab's close is quieter:
  Lucide's `x` at 12 units in a 20-unit square that takes the pointer, `text_muted`, with the
  hovered fill rounded (`DOCK_CLOSE_ICON`, `DOCK_CLOSE_SIDE`). The dock's menus: Close and Close
  every tab `x`, Split right `columns_2`, Split down `rows_2`, Open in a new window `app_window`,
  Dock back `panel_left_close`. A radio's dot, a slider's knob, a window's grip, the splitters and
  scroll bars stay shapes: no Lucide glyph is a filled disc or a resize corner.
- **Tests.** The scene harness gives every scripted test's Ui an icon font, a glyph table built in
  code over U+E000 to U+E8FF whose every glyph is a 16-pixel square on its baseline
  (`ui_test::make_test_icon_font`), so a mark in a golden is a `text` shape naming its character.
  `ui/tests/widgets/icons.ctx`: the names map to the map's characters, an icon is drawn at the
  pixel size asked and centred at scales 1 and 1.5, and without an icon font the stock icons are
  lines and the others nothing, with no problem; `basic.ctx` counts marks as texts with the font and
  as lines without. `ui/tests/fonts/icons.ctx` measures Lucide's own font through ui_fonts at every
  size a mark is drawn at, at scales 1 and 1.5: advance and ascent are the size.

### 12.9 Cursors

The owner's goal: the pointer behaves as the OS's own everywhere, in every window, with the OS's
arrows.

- **The shapes.** `ui::Cursor` is `arrow`, `text`, `hand`, `resize_h`, `resize_v`, `resize_nwse`,
  `resize_nesw` (a corner, named by the compass axis its arrows run along; `resize_diag` was
  renamed), `move`, `crosshair`, `not_allowed`, `wait` (the program cannot be used until it is
  done), `progress` (it works on and can be used), `grab`, `grabbing` and `hidden`;
  `ui::CURSOR_COUNT`. Every shape the OS has is the OS's own cursor, through SDL's system cursors
  (`ui_sdl::get_system_cursor`): `SDL_SYSTEM_CURSOR_ARROW`, `IBEAM`, `HAND`, `SIZEWE`, `SIZENS`,
  `SIZENWSE`, `SIZENESW`, `SIZEALL`, `CROSSHAIR`, `NO`, `WAIT`, `WAITARROW`; each is made the first
  time it is shown and kept until the host closes. `hidden` hides the pointer over the program's
  windows (`SDL_ShowCursor(0)`) and the next other shape shows it again.
- **Asking.** What the pointer is over asks with `ui::set_cursor` (the last call of a frame wins).
  What holds the pointer asks with `ui::hold_cursor`, which wins over every `set_cursor` of the
  frame, recorded before it or after, and holds only while a pointer button is down in the
  frame's input: a drag keeps its look over every widget until the button comes up, and the frame
  of the release shows what the pointer is over. `ui::show_busy` says the program works on while
  it can be used: the frame's arrow becomes `progress`, and a look a widget asked for stays. Each
  is a frame's, as every request is.
- **The rule a widget follows**, the desktop's on Windows, macOS and GNOME alike, so one rule and
  no platform's own: a control keeps the arrow, hovered and pressed (a button, a checkbox, a radio
  button, a slider, a combo, a tab, a dock tab, a menu item, a list row, a tree node, a title bar's
  button); the hand is a link's only (text that opens a page or a file), which no stock widget is.
  ZGF put the hand on every button, as the web does; that is the one thing not taken from it.

  | Where | Hovered | Held |
  |---|---|---|
  | text field, the colour edit's hex | `text` | `text` (selecting), wherever the pointer goes |
  | number entry | `resize_h` (`text` while typed in) | `resize_h` once it drags; `text` while typed in |
  | splitter bar (a row's, a column's) | `resize_h`, `resize_v` | the same, wherever the pointer goes |
  | window's grip | `resize_nwse` | `resize_nwse`, wherever the pointer goes |
  | window's title bar | `arrow` | `arrow`, then `move` once it has moved the window |
  | scroll bar's thumb | `arrow` | `arrow`, also over a text field |
  | a drag and drop (`begin_drag`) | the source's | `grabbing` where a target takes it, `not_allowed` where none does |
  | dock tab | `arrow` | `arrow`; dragging, `grabbing` where letting go would move it (a drop place, another window's dock that found one, outside every window: a tear-off) and `not_allowed` where it would stay |
  | a floating window's title bar dragged by the host (12.6) | the OS's | `move`, shown by the host |
  | the gallery's chips, the windows sample's cards | `grab` | `grabbing`; dragging, `not_allowed` where letting go does nothing |
  | zultree's thread rows | `arrow` | `arrow` |
  | zultree while it connects | `progress` for the arrow (`show_busy`) | |

  A drag and drop's target that is `over` marks the frame (drag.ctx), and the source looks at that
  frame's mark and the last one's, so a target recorded after its source shows its answer a frame
  later; the event-driven loop draws two frames an event, so it is never seen. A widget that knows
  better holds its own look after the source's (the dock).
- **The drawn hands.** No OS has `grab` and `grabbing` as standard shapes, so the host draws them
  from the theme's icon font: Lucide's `hand` and `hand_grab` (`ui_sdl::CURSOR_HAND`,
  `CURSOR_HAND_GRAB`; ui/sdl does not add the widgets, a test checks they are `ui::lucide`'s). The
  glyph comes from the fonts' own rendering, the Ui's `TextProvider` (shape, then rasterise: no
  second path to FreeType), at a text size of 24 units (Lucide's grid: 2-pixel lines at scale 1,
  about the OS's hand), its em square placed as `paint_icon` places it. Its lines are black; what
  they close is white (the pixels the picture's edge cannot reach between the lines); around it
  all is a white line 1 unit wide (the most of the inside and the lines' coverage within it), so it
  reads on dark and light alike, as the OS's hand does; the rest is clear (`draw_cursor_image`,
  pure, straight alpha). The picture is 24 units and the line's and a pixel more on each side for
  the glyph's antialiased edge: 28, 42 and 54 pixels square at scales 1, 1.5 and 2
  (`measure_cursor`); the hot spot is its middle. Windows and X11 show a cursor's picture pixel for
  pixel, so it is drawn at the monitor's scale without the program's zoom, held from 1 to 4
  (`get_cursor_scale`); macOS sizes a cursor in points, so it is drawn at 1 there. An SDL colour
  cursor (`SDL_CreateRGBSurfaceWithFormatFrom`, `SDL_CreateColorCursor`) is made once a shape and a
  size, eight kept. Without an icon font (or one that is a glyph table, or a glyph it lacks) `grab`
  is the OS's hand and `grabbing` its arrows to all sides.
- **Several windows.** The OS has one pointer for the program, and ui/desk applies each window's
  requests after its frame, so a window drawn after the one under the pointer (the target of a
  drag, a window whose caret blinks) put its arrow over the other's look, as OS text input was
  before 12.6. Now the host follows the pointer from its events (`note_pointer`: a motion is in its
  window, a leave left it; a press with no button held makes its window the holder until the last
  button is up), and only one window's frame sets the look (`decide_cursor_window`): the holder
  while a button is held, wherever the pointer is; else the window the pointer is in; none while
  the host moves a window by its title bar (it shows `move` itself, until the button is up); never
  a preview window. The look the host shows is kept (`Looks`), so nothing is set twice.
- **Taken from ZGF:** the shapes (its `MouseCursor`), the system cursors made once and cached, the
  hands drawn where the OS has none, sized per scale with macOS in points (`GlfwCursors`), the hand
  on a link. **Different:** the hands from Lucide's glyphs through the fonts' rendering, at any
  scale, instead of 16-pixel pixel art scaled by whole steps; a held look that wins over later
  asks (ZGF's last call wins, so a widget recorded after a drag could take its look);
  `not_allowed` for a refused drop; arrows on controls; one window sets the look.
- **Files.** `ui/core/host.ctx` (`Cursor`), `ui/core/input.ctx` (`hold_cursor`, `show_busy`),
  `ui/core/scroll.ctx`, `ui/widgets/{opts.ctx, tabs.ctx, window.ctx, split.ctx, field.ctx,
  color.ctx, drag.ctx, dock.ctx}`, `ui/sdl/{cursor.ctx (new), sdl.ctx, host.ctx, windows.ctx,
  title.ctx}`, `ui/desk/loop.ctx`, the gallery's Windows page, the windows sample,
  `zultree/desktop/{app.ctx, panels.ctx}`; tests `ui/tests/widgets/cursor.ctx`,
  `ui/tests/dock/cursor.ctx`, `ui/tests/sdl/cursor.ctx` (its build adds ui/fonts),
  `ui/tests/input/main.ctx`, `ui/tests/widgets/basic.ctx`.
- **Acceptance, as run.** Scripted, the look each widget asks for in each state, from
  `Requests.cursor`: the table above, the holds over a widget recorded after that asks for
  another, the release, busy (ui/tests/widgets, ui/tests/dock with two Uis for the drag across
  windows, ui/tests/input for the core's rule). Without SDL (ui/tests/sdl): the per-window rule over
  a script of events, every shape's OS cursor, and the hands from the vendored font at scales 1,
  1.5 and 2 (size, hot spot, a clear edge, the white line met before the black from the side, a
  white middle), with no font and a glyph table. In real windows on Windows, the mouse driven
  through the Windows API and the shown cursor read with `GetCursorInfo` against
  `LoadCursor(IDC_*)`: the gallery's splitter bars (`IDC_SIZEWE`, `IDC_SIZENS`), held off the bar
  over a panel and over the page's tabs, the arrow once let go; a window's grip held far over its
  body (`IDC_SIZENWSE`); a field selecting dragged out to the corner (`IDC_IBEAM`); the windows
  sample's card: a drawn open hand hovered, a drawn closed hand (another handle) pressed,
  `IDC_NO` outside every window, the closed hand over the second window while both windows draw
  (the main window's look, not the second's arrow), the arrow once let go; a floating dock
  window's title bar: the OS's arrow hovered, `IDC_SIZEALL` while the host drags it (SDL sets its
  cursor only while the pointer is in a client area, so `follow_title_drag` also tells the OS,
  user32's `SetCursor` through the title bar's calls), the arrow inside it once let go. Not run here: macOS and
  X11 (the system cursors' look, a colour cursor sized in points on macOS, the title bar's drag),
  a monitor of another scale (the hands at 1.5 and 2 are tested as pictures), and `hidden` and
  `wait`, which no program here asks for.

### 12.10 Waking the window from another thread

zultree's connection to its server runs on a task of its own, which puts what it receives in a
mailbox (`zultree/DESIGN.md` section 6.6). Until now the host could not be woken from that task, so
zultree's loop looked at the mailbox every 50 ms while it waited, and every desk program woke every
500 ms. Now the task wakes the window, and an idle loop waits with no end.

- **The waker.** `ui_sdl::Waker{ kind }` (ui/sdl/wake.ctx), made on the window's thread by
  `ui_sdl::make_waker{ &sdl }`, an event type of its own from `SDL_RegisterEvents`, before SDL
  starts too. `ui_sdl::wake{ waking, waker }`, from any thread, pushes one event of that type
  (`SDL_PushEvent`), which ends the host's `wait_event` at once; before SDL starts or after it
  quits SDL takes none, and nothing happens. The host decodes a user event it did not take for its
  own (the macOS theme's is taken before) as `Event::woken`, of no window.
- **Safe to share across tasks.** A `Waker` is a plain value with no state of its own: each task
  gets a copy. `wake` needs only `ui_sdl::Waking`, a capability without fields that `Sdl` includes,
  for the two calls SDL lets any thread make (`SDL_HasEvent`, `SDL_PushEvent`). It is not
  thread-bound, so a bind that runs on another thread may hold it, which the compiler checks
  (spec section 15, Tasks, rule 1): `client::run_link{ .., wake = ui_sdl::wake{ waking = &sdl,
  waker, _ }, _ }`. What the threads share is SDL's event queue, under SDL's lock; no pointer
  crosses a task.
- **Coalescing.** The flag is SDL's queue: `wake` pushes nothing while the waker's event still
  waits in it (`SDL_HasEvent`), so the wakes made before the loop takes the event leave one event,
  and the first wake after it is taken pushes the next. Two threads that wake at the same instant
  may each push one. The loop takes every waiting event before its turn and hands the program the
  first wake of a turn only, so many wakes cost one turn, whatever the number of windows.
  Considered and refused: a `sync::Atomic` flag that the loop clears as it takes the event. The
  desk is the loop's exclusive state, so a shared atomic cannot be in it; the program would hand
  the loop a second place or clear the flag itself, a step to forget. The queue is a flag SDL
  already keeps, behind the same lock its calls take.
- **The loop.** `ui_desk` hands a wake to the program as `Turn::event{ window = null, event =
  woken }`, at most once a turn, without pushing it to a Ui and without owing a frame: the
  program's `Reply.changed` says whether what it took changed anything. The turn's `tick` follows,
  where a program takes what the other task left (zultree takes its mailbox whole there).
- **Waiting with no end.** `ui_sdl::FOREVER` (-1) is a wait with no end: `wait_event` takes it
  (on Linux still in `LINUX_WATCH_MS` pieces while the portal is watched), and `get_wait` and
  `get_sooner` treat it as the longest wait; `count_wait_ms` rounds a time up to whole
  milliseconds. `Desk.most` is FOREVER by default (it was 500 ms). An idle loop waits until an
  event, a wake, the soonest `Requests.wake` of a shown window, or the program's own time:
  `ui_desk::ask_tick{ &desk, &sdl, after }` asks for a tick no later than `after` seconds from now;
  any tick answers it, so a program whose time has not come asks again (zultree, a settings write
  that failed, tried again in two seconds).
- **zultree.** `client::run_link` takes `wake: &thread fn{}`. The mailbox wakes the window only
  when it held nothing the window had not taken (`Mailbox.waiting`, cleared as the window takes it):
  a message into an empty inbox, or a change of the connection's state while nothing waited.
  core names no UI type. The desktop app makes the waker, gives the task `ui_sdl::wake` bound to
  it, and no longer sets `Desk.most`.
- **Files.** `ui/sdl/{wake.ctx (new), sdl.ctx, host.ctx, theme_macos.ctx}`,
  `ui/desk/{desk.ctx, loop.ctx}`, `zultree/core/{link.ctx, client.ctx}`,
  `zultree/desktop/main.ctx`; tests `ui/tests/desk` (new), `ui/tests/sdl/main.ctx`,
  `zultree/core/client_test.ctx`, `zultree/tests/e2e_test.ctx`.
- **Acceptance, as run.** `ui/tests/desk`, on a headless desk: a task that wakes 0.1 s on ends a
  `step` that waits with no end, about 0.6 ms after the wake, with one `woken`, one tick and no
  frame; a task's 1000 wakes before the loop runs, with two windows open, are one turn with one
  `woken`, the next turn has none, and a wake after it is a turn again; an `ask_tick` of 0.1 s ends
  a wait with no end at its time. `ui/tests/sdl`: a user event decodes as `woken` of no window,
  and the waits with FOREVER. zultree's core: three messages and a change of state before the
  window takes the mailbox wake it once; taken, the next change wakes it again; the end-to-end
  test's connection wakes its client. In a real window on Windows, zultree's desktop app against
  the local server, following a thread: no CPU time over 10 s idle (`TotalProcessorTime`), before
  and after; a message sent to the thread by another client, and the agent's reply, shown with no
  input to the window, in 9 frames for the whole run. Not run here: Linux and macOS (SDL's
  wake of the wait is its own on each).
- **A quit the program decides** (added for zultree's M8 step 7, 2026-12-14: a role's draft is
  kept in memory alone, and quitting with one unsaved asks first). `Desk.ask_quit` (default off):
  the main window's close button and the system's quit (`Event::quit`, of no window) come to the
  program as `Turn::event`, and only a reply's `quit` ends the loop; off, either ends it at once,
  as before. `ui/tests/desk` (`a_quit_is_the_programs_to_decide_when_it_asks`: asked, the loop goes
  on until a reply quits; `a_quit_ends_the_loop_when_the_desk_asks_none`).

### 12.11 The row list: rows of any height, only those in view

zultree's transcript (`zultree/DESIGN.md` sections 6.2 and 6.7) is the first consumer: thousands of
entries, any of them a long block of text, that stays at its end while an agent writes and stays
put once scrolled up. Until now a frame recorded the whole transcript, so its per-frame buffers
held every element and line drawn and the app showed only its last 200 KB.

- **The cache is the program's.** `ui::RowCache`, made on the program's heap
  (`make_row_cache{ heap, guess, follow }`) and grown only by the program's calls, never by a
  widget: a key a row (u64, the program's: what the row's id scope is, `id/#key`), the height it
  was last measured at (pixels, or none), the version it had, and two Fenwick trees over the
  heights (the sum of the measured ones and how many are measured, both i64, so no count of rows
  the cache takes, up to 2^32, overflows them), so the top of any row and the row at any height
  are log(n) steps. A row not measured counts the mean of those measured, or
  `guess` (logical units) before any is; a guess that is not a number is a pixel. The calls:
  `insert_rows{ &rows, at, keys }` (fails only for memory, leaving the cache as it was; at the
  end each new node of the trees is made in log(n), elsewhere the trees are made again in n),
  `remove_rows{ &rows, at, count }`, `sync_rows{ &rows, keys }` (a list a program makes again each
  frame: heights and versions kept by key, nothing done when the keys are the same),
  `touch_row{ &rows, index, version }`, `forget_row_heights`, `pin_rows`, `scroll_to_row`,
  `hold_row`, `count_rows`, `get_row_height`, `find_row_top`, `free_row_cache`.
- **Measured by the layout, a frame late.** A row's height is what the solve gave its element:
  `begin_list_item` notes the row (`ui.scroll.marks`, a fixed table of `hits / 32 + 16` rows a
  frame), `end_frame` notes each one's height, and the list's next frame takes them into the
  cache, found through the inserts and removes since (or by key, after `sync_rows` or more edits
  than are kept). A measure lands only if nothing newer says otherwise: not after
  `forget_row_heights` (the cache counts them, and a frame's rows carry the count it recorded at),
  and not on a row `touch_row` gave another version than the one measured. A height belongs to the
  width of the rows, the scale, the theme's font and every metric (font size, padding, gap, border,
  row and control heights, radius, scroll bar) and the language of the frame that measured it: when one of these is not what the cache's
  heights were measured at, every height is forgotten (once, in n), and the rows in view are
  measured again that frame. A row drawn with a new version is measured anew as any row is; one
  that changed out of view is told with `touch_row` and counts the estimate until it is drawn.
  Considered and refused: the cache kept inside the Ui (a per-frame or a fixed buffer is what the
  owner ruled out: the program's memory grows, the frame's does not); heights read back with
  `get_rect` (a scan of the hit regions a row; the marks are one table).
- **Scrolling kept by the content.** The list keeps an anchor, a row and how far the view's top is
  into it, in pixels. A list shown again after frames away (no last frame, so no view height but a
  guess) keeps its pin as it was and decides nothing from the guess. Each frame `begin_row_list{ &ui, id, &rows, opts }` takes the last frame's
  heights, finds where the view was (the anchor's top in this frame's pixels plus its offset, or
  the end when pinned), moves it by the frame's input, finds the anchor anew, and records the rows
  from a little above the view to a little below it (`OVERSCAN`, 120 units, at most `ROWS_MOST`,
  200). The region is opened with the anchor (`scroll::RowRegion`, one of `ROW_LISTS` a frame):
  once the frame is solved, `settle_regions` sets the offset so the anchor row's element is its
  offset above the view's top, whatever the rows recorded above it came to. So rows above that
  change height, rows inserted above (`insert_rows` moves the anchor with its row) and estimates
  replaced by measures never move what is in view. An anchor the layout cannot reach (past the
  end, or rows removed below it) is held to the end that frame (the rows recorded from the end,
  the offset the largest there is) without pinning the list, so no spacer shows. The content is a
  column: a spacer as high as the rows above the first recorded (estimated), the rows, a spacer
  for the rows below. Where the spacers and the rows would pass `MAX_PIXELS`, the two spacers are
  shrunk together (to at most `2 * ROWS_FAR`, 500 million pixels, and to what the recorded rows
  leave), so the bar keeps the view's place as a fraction of the whole, the thumb dragged maps back
  by the same fraction, and a last row as tall as the layout still has its bottom reachable.
- **Enough rows, however wrong the estimate.** The rows recorded are found by walking out from the
  anchor (from the end when pinned) by each row's height, a row not measured counted as the
  shortest the last frame measured (or the estimate when that is less): one very tall measured row
  skews the mean, never the rows chosen. When what was recorded did not cover the view once the
  frame was solved (rows shorter than their estimate), `end_frame` asks for another frame
  (`Requests.animating`), which has the measures it lacked; a list that stopped at `ROWS_MOST`
  asks for none.
- **Pinned to the end.** A list made with `follow` is pinned while its view is at its end: rows
  added at the end and a last row that grows keep it there (the offset is the largest there is
  once solved). Any move up unpins it; reaching the end again (the wheel, the thumb, End,
  `pin_rows`) pins it. A list without `follow` (zultree's Threads) is never pinned by itself.
- **Input, as a scroll region's.** The wheel is routed as every region's is (`route_wheel`) and
  moves the anchor by its pixels, a smooth wheel's leftover kept in the cache (dropped only where
  it would go past an end, so small turns up add up and unpin). The thumb is the bar of the
  estimated whole: dragged, the view goes to that fraction of it; back where it was pressed, to
  where it was then. The list is a tab stop (`opts.tab_stop`); a press anywhere on it (a row's
  text too) gives it the focus, and with it Up and Down move a wheel's step, Page Up and Page Down
  a view less a step, Home to the top, End to the end, in the order the keys came. `RowList.near_top`
  says the view's top is less than a view from the first row's: a program that loads older rows
  inserts them then, and the view does not move.
- **The long text.** `ui::add_long_text{ &ui, id, text, style, box, &lines, version }` is wrapped
  text whose line breaks are a cache the program owns, `ui::TextLines` (`make_text_lines{ heap }`,
  a growing list of `text::Line`), broken again only when the width, the font, its size, the
  version or the length changes. A version that only added to the end (the bytes broken before are
  still the text's start, by a 64-bit hash of them) is broken again from the last line that starts
  after a space or a newline: the breaks before it were decided by text that did not change, and
  a line there starts as a text of its own would, so the breaks are those a whole break gives
  (a test breaks random texts grown in random pieces, some cut inside a character, both ways), and
  streamed text costs about its last paragraph's line. Breaks that ran out of memory are not kept
  as ready, and are made again. The element is as high as all its lines (held to `MAX_PIXELS`;
  the lines past it are counted dropped, `lines_full`); it draws, as paints, only the lines in view
  and a view's height more above and below, foreseen at the frame's start from its own rectangle
  in the last frame moved by what its region moves this frame (`Region.moved_y`: the wheel and the
  thumb of a plain region, the anchor's move of a row list), or the first time from its row's
  foreseen place (`ListItem.top`). Its place and width are the layout's (`scroll::TextMark`, the
  last frame's kept by id), the view its region's area (cut to what is around it), and the check
  after the solve uses the same three: a long text that did not draw all of itself in view, or was
  broken at another width than it got (both held at 0), asks for another frame, and the next one
  covers it, under a transform and in a region shown in part too. A frame lays out `Capacity.long_texts`
  (1,024 by default) long texts this way; one past them is drawn as foreseen and counted as dropped. Only the
  drawn lines' bytes are copied into the frame's text; a line of more than 2,048 bytes (spaces that
  hang past the edge) is drawn only as far as its element is wide. Considered and refused: choosing the lines at emit (the
  frame would have to hold the program's text, or copy all of it); one element a line (a megabyte
  would be thousands of elements; a line is a paint, with nothing to lay out).
- **Per-frame buffers stay fixed.** A frame of a list of 100,000 rows records the same elements as
  one of 1,000, and a megabyte of text the same as ten kilobytes; nothing the list or the long
  text does grows with the content but the program's cache and the n-step work after a change of
  width or an insert in the middle.
- **A row brought into view, and a tree drawn as rows** (added for zultree's Threads tree,
  2026-12-12). `reveal_row{ &ui, id, &rows, index }`, called before `begin_row_list` in the same
  id scope, moves the view the least that shows the row: its top to the view's top when it is
  above, its bottom to the view's bottom when below (its top when it is taller than the view),
  nothing when it is in view; with no last frame, its top at the top (`ui/tests/rows`,
  `reveals_a_row_by_the_least_move`). A tree whose rows are a row list cannot nest its children in
  its rows, so its levels are drawn a row at a time, as VS Code's and JetBrains' trees draw them:
  `add_tree_guides{ &ui, depth, continues, last, guides }` (`ui/widgets/tree.ctx`, `TreeGuides`:
  `step` 18 units a level, the line `at` 7 in, the theme's border width and colour unless given,
  an elbow's `radius` 4 and the `gap` of 2 before the content, and `top`, the row's own padding
  above its content), recorded first in a row element with no gap and no padding across, is a
  column a level, as high as the row. Column k is the line of the nodes at depth k + 1: above the
  row's own level a line the whole height when bit k of `continues` says that level has a row
  below (the row's ancestor at depth k + 1 has a later sibling), else nothing; the row's own level
  a line the whole height when a sibling follows, else (`last`) an elbow: an element with a left
  and a bottom border of the line's width and a round bottom-left corner, from the row's top to
  the middle of what is below `top`, its stub ending `gap` before the content. No new draw
  command: the border and the radius are a rect's, converted by the length rule, so the elbow's
  left border lies on the lines' pixels at any scale and stacked rows join (`TREE_GUIDE_LEVELS`,
  64, levels have lines). The program says which levels go on: zultree's `mark_tree_lines` reads
  them off its rows as listed, after folds and the filter (`ui/tests/widgets`,
  `draws_a_trees_guides_and_elbows_at_scale_1` and `_1_5`: every line's and elbow's rectangle,
  borders and radius). Branches and a row's details (added for zultree's foldouts of steps,
  2026-12-14): with `TreeGuides.tick` (off by default; the Threads tree draws none), the own
  level of a row a sibling follows is the line and a branch beside it, an element with a bottom
  border alone of the line's width, from the line's right edge to where the elbow's stub ends,
  its room cut as the elbow's (`top`, then two shares alike) so it turns off at the elbow's
  height. A row that opens to details under its heading records them in a row element of their
  own after the heading's, `add_tree_indent{ &ui, depth, continues, guides }` first: its columns
  as the guides' with no elbow and no branch, column k a line the whole height when bit k of
  `continues` says level k + 1 goes on below, so the line passes down beside the details to the
  next sibling and a last row's elbow ends it above its details (`ui/tests/widgets`,
  `draws_a_trees_branches_and_details_at_scale_1` and `_1_5`).
- **A row's place against the view** (added for zultree's approval cards, `zultree/DESIGN.md` M7
  step 3, 2026-12-13). `find_row_place{ ui, id, rows, index }`, named in the same id scope as the
  list's `begin_row_list`, says where row `index` is against the list's view as the last frame
  left it, moved as the view has moved since (the pin, `reveal_row`, `scroll_to_row`): its top and
  bottom in pixels from the view's top, negative above it, and the view's height (`RowPlace`); a
  row not measured counts the estimate, and a program that needs the measure asks
  `get_row_height` first. Null when the list had no last frame or has no such row. What a program
  asks before it offers a way to a row out of view (`ui/tests/rows`,
  `finds_a_rows_place_against_the_view`: in view, below, above after a reveal, none past the last
  or before a first frame).
- **A row held where it is** (added for zultree's tool blocks, `zultree/DESIGN.md` M7 step 1,
  2026-12-13). `hold_row{ &rows, index, top }`, called before `begin_row_list`, puts the view so
  row `index`'s top is `top` pixels below the view's top (its `ListItem.top` in the frame it was
  clicked in; negative above it) and unpins the list. For that frame the row is the layout's
  anchor itself, so rows above it that change height in the same frame don't move it, and the
  list neither pins itself nor holds the view to the end, though the heights it knows put the view
  there: a row the program
  makes taller or shorter on purpose (a block opened or closed) keeps its top under the pointer and
  what is below it moves, at a pinned end too. The list pins itself again, as any list does, once
  the view reaches the end (`ui/tests/rows`, `holds_a_row_where_it_is_while_it_grows`: a row of a
  pinned list grown by 200 pixels in place, rows appended below it, `pin_rows`, and the row shrunk
  back at the end; `holds_a_row_where_it_is_while_rows_above_it_grow`: a row above it in view
  grown by 100 pixels in the same frame).
- **A diff's lines** (added for zultree's edit blocks, `zultree/DESIGN.md` M7 step 7, 2026-12-13).
  `ui::add_selectable_diff_text{ &ui, key, part, text, style, box, &lines, version }` records a
  text as `add_selectable_long_text` does (the same element, breaks, selection and copy:
  `select::record_long` is both), and draws each line whose paragraph starts with `+` on the
  theme's `diff_added` and with `-` on its `diff_removed`, the element's whole width, its padding
  too, a wrapped line's later rows as well (`EditMarks.diff`, painted before the line's selection
  and text by `draw_long`; the first drawn line's paragraph found by walking back its rows once a
  frame, then carried from line to line). Only the lines in view are drawn, as any long text's. `ui/tests/select`
  (`diff.ctx`, `fills_a_diffs_lines_at_scale_1` and `_1_5`): one fill for the removed line, at its
  row and as wide as the element, every row of a wrapped added line filled, none for the header and
  the context line, Ctrl+A and Ctrl+C copying the bytes as they are;
  `fills_the_middle_rows_of_a_long_added_line`: a `+` line of 300 rows scrolled into its middle,
  every row drawn filled.
- **A diff view's text** (added for zultree's Changes, `zultree/DESIGN.md` M7 step 5, 2026-12-13).
  `ui::add_selectable_diff_view{ &ui, key, part, text, style, box, &lines, version, look }`
  records a text as `add_selectable_long_text` does, its paragraphs described by the program
  (`ui::DiffLook`): each paragraph's start and look (`ui::DiffPara`, `ui::DiffLine`: context,
  added, removed, a hunk's header, a note) and its old and new line numbers; the text's code spans
  (`ui::CodeSpan`s of the whole text, in order); a gutter's width, added to the box's left padding;
  and a hunk header's fill. Each drawn line is on its paragraph's fill (added and removed on the
  theme's diff fills, a hunk on `look.hunk`), the element's whole width, a wrapped paragraph's
  later rows too; a paragraph's first row shows its numbers right-aligned in the gutter's two
  columns, in the muted text; its bytes are drawn in their spans' roles' colours (`Theme.code`,
  which `set_theme` works out; `find_code_role` moved into the core for it), the bytes of one
  colour in a row one paint (spaces between them too; spaces that start or end a run drawn as
  nothing), each put where the line shaped whole puts its first character; a note's in the muted
  text. The paragraph and the span of the first line drawn are
  found by halving, then carried from line to line, so a frame costs the lines in view whatever
  the text's length. A copy is the text's bytes: the numbers are not in it. `ui/tests/select`
  (`diff.ctx`): `draws_a_diff_views_lines_at_scale_1` and `_1_5` (each look's fill and width, the
  numbers on a paragraph's first row only and in their columns, a keyword's and the header's
  colours, a note muted, the text past the gutter, Ctrl+A and Ctrl+C the bytes as they are),
  `draws_the_middle_of_fifty_thousand_lines` (scrolled to line 25,000: a few dozen lines drawn,
  their keyword coloured, line 25,001's numbers).
- **Unwrapped, scrolling across** (zultree's M8 step 1, 2026-12-14: diffs never wrap).
  `DiffLook.wrap = false` breaks the text at its newlines only (at `NO_WRAP`, a width no line
  reaches), so a line is a paragraph however long, and the lines scroll across instead: the wheel
  turned across (or Shift and the wheel, below), Left and Right while the widget `DiffLook.keys`
  names has the focus (zultree's diff list), a notch (40 units) each; and a bar along the bottom
  of what shows of the element (foreseen as its lines are, `LongView.shown_hi`; under the last
  line when the text is shorter than the view; the element is a bar higher so it covers no line),
  its thumb as long as the view's part of the widest line, dragged as a region's is, its track
  clicked to move a view's width. The offset is the element's state (its part "\x00across"),
  held to the widest line (`TextLines.widest`) less the view. The gutter and the left padding
  stay: each line's code is drawn moved left by the offset, then the gutter's part of the line
  painted over it (`DiffLook.ground`, then the line's fill) and its numbers on it. Only the
  columns in view are drawn: a line's units from the view's left edge to its right
  (`text::find_units_in`), found from the line's last mark before the view (`LineColumn`: every
  `COLUMN_STEP`, 512 bytes, of a long line, its unit's start and its x, made once a break with
  the widest line, `mark_columns`), so a minified line of a megabyte costs what shows and 512
  bytes more, never the line, wherever it is scrolled. A pick and a selection go by the offset
  (`get_line_x`). Shaping from a mark rather than from the line's start can move a kerned pair
  across a mark by a fraction of a pixel; diffs are monospace, where it does not. `ui/tests/select`
  (`diff.ctx`): `scrolls_an_unwrapped_diff_across_and_draws_only_what_shows` (100,000 bytes on a
  line: four lines, a few hundred bytes drawn at its start and at its end; Shift and the wheel, the
  wheel across and Right each a notch, the numbers where they were; the bar under the last line).
- **The gutter's own fill and the gap after it** (zultree's M8 step 3, 2026-12-14: the gutter
  read as part of the code). `DiffLook.gutter_fill` (null: none) fills the gutter's width, from the
  box's own left padding, under the numbers of a line the same on both sides and of a note; an
  added, a removed and a hunk's line keep their fill across it, so a change reads from edge to
  edge. `DiffLook.gap` (units) is room between the gutter and the text, on the text's ground,
  added to the left padding with the gutter; the numbers keep their place against the gutter's
  end. Unwrapped, the gutter's fill is painted with the rest of the gutter over what scrolled
  under it. Both default to none, so a look that sets neither draws as before. The gutter's left
  edge is the padding's pixels less those of the gutter and the gap taken as one length, as they
  were added, never each rounded and taken off apart (at 1.5, gutter 61 and gap 1 are 93 pixels
  together and 92 and 2 apart, which put the edge a pixel left of the element). Unwrapped and
  scrolled across, a press left of the text (on the gutter or the gap, the element's padding)
  picks the view's left edge, not the bytes scrolled under the gutter. `ui/tests/select`
  (`diff.ctx`): `fills_a_diff_views_gutter_at_scale_1` and `_1_5`,
  `fills_an_unwrapped_diff_views_gutter_at_scale_1` and `_1_5` (the fill on the context line and
  the note only, at the padding and the gutter's width; the text past the padding, the gutter
  and the gap; the numbers inside the gutter; scrolled across, the fill and the numbers stay);
  from the review of that step, `keeps_the_gutter_inside_the_element_at_a_fractional_scale` and
  `picks_the_view_edge_for_a_press_left_of_a_scrolled_text`.
- **Behind a modal** (found by M7 step 5, 2026-12-13). A scroll region behind a modal takes no
  pointer (its hit area is empty), and a long text in it foresaw its view from that area, so it
  drew none of its lines while a dialog was up. A hit now also says where it shows (`Hit.drawn`,
  its rectangle cut to its clip, whether it takes the pointer or not), a region keeps it
  (`Region.drawn`), and a long text foresees its view and is checked after the solve by that; the
  pointer still goes by `area`. `ui/tests/rows` (`long.ctx`,
  `draws_the_lines_in_view_behind_a_modal`: the same lines drawn with a modal over the region as
  without, and no frame asked for).
- **The fixed-height list stays.** `begin_list` (stage 12) is a list of rows of one height with a
  selection and a cursor the keys move: the data page's and the table's. It shares the region and
  its bars with the row list and is not made a case of it: its rows are found by arithmetic, and
  its keys move a selection, not the view.
- **Review.** Codex's review of the first version found 25 issues; each is fixed with a test in
  `ui/tests/rows/review.ctx`, `zultree/desktop/transcript_test.ctx` or `zultree/core/client_test.ctx`
  that fails without its fix, but the i64 counts (a test would need 2^31 measured rows).
- **Files.** `ui/core/rows.ctx` (new: `RowCache`, the cache's calls, `begin_row_list`,
  `begin_list_item`), `ui/core/lines.ctx` (new: `TextLines`, `add_long_text`), `ui/core/scroll.ctx`
  (`open_region`, shared with `begin_scroll_with`; `Region.moved_y`, `RowRegion`, the anchor in
  `hold_region`, the marks, `is_covered`), the gallery's list page (`page_list.ctx`, `list.txt`, its
  words; `give_list_memory`, which demo_gl calls with the platform's heap; the page switcher on as
  many rows as fit), `ui/samples/demo_gl/main.ctx`; tests `ui/tests/rows` (new); zultree's
  `core/client.ctx` (`Entry.version`), `desktop/{app.ctx, panels.ctx, main.ctx, strings/en.ftl}`.
- **Acceptance, as run.** `ui/tests/rows`: a list of ten thousand rows of 20 pixels in a view of
  300 records 21 rows at the top and 27 in the middle, its content all of them high; the wheel; a
  height cached and kept out of view, the mean as the estimate; heights forgotten for another width
  and another scale, a touched row forgotten and measured at its new version; the view still to the
  pixel when rows in the margin above grow, rows far above grow and are measured, 300 rows are
  inserted above and 100 removed; pinned through 90 rows appended and a last row growing to 250
  units; unpinned by a notch up and still through appends and a growing last row, pinned again by
  the wheel, End and `pin_rows`; Page Down and Up, Down and Up with the focus and none without;
  `near_top` and older rows inserted with the view still; `sync_rows` keeping heights and the anchor
  by key; the bar from the estimate (a 16-unit thumb, a drag to half its travel landing on row
  492); no rows; a guess that is not a number; a hundred thousand rows of 100,000 pixels (10
  thousand million in all) and a row of `MAX_PIXELS`; the end covered in at most 3 frames when one
  measured row of 100,000 skews the mean. The long text: a megabyte (over 19,000 lines) draws
  fewer than 70 lines, each the right bytes, covering the view at the row's top and half way in,
  and after three notches of the wheel with no frame asked for, with fewer than 100 elements; text
  that grew broken again from its last line to the breaks a whole break gives, text that changed
  broken whole, the same version not broken again, another width broken again and settled in 3
  frames; a megabyte in a plain scroll region; a text taller than `MAX_PIXELS` holds its height and
  counts one drop. Goldens `rows-1x` and `rows-1.5x`: wrapped notes and a 30-line long text, at the
  top and five notches down. Cost, measured in the test build: 1,000 rows and 100,000 rows of mixed
  heights scrolled 200 frames, 28 and 26 microseconds a frame and 38 and 36 elements; a long text of
  10 KB and of 1 MB, 18 and 18 microseconds a frame, 70 elements, 24 shapes and 3,016 bytes of
  text each (the megabyte broken twice and settled in 21 ms; before the review's fixes 26 and 24,
  13 and 13 microseconds, 14 ms). The gallery's list page
  (`ui/out/gallery-List-*-1x.png`, `-1.5x.png` from `list.txt`): the top, twenty notches into the
  megabyte (144 elements), pinned while rows come every quarter second, and still when scrolled up
  while they come and a thousand are added above. zultree against the local server: the transcript
  shows every entry, opens at its end with an 80-line reply, scrolls up and back to the end; the
  Threads tree as a row list. Not run here: a reply watched as it streamed in a real window (the
  one message sent was answered after the run that sent it ended; a growing last row is the tests').

### 12.12 Selectable text

zultree's transcript (`zultree/DESIGN.md` section 6.2: "Text can be selected and copied anywhere in
the transcript") is the first consumer: a row list (12.11) whose entries are a heading and a long
text drawn a view at a time, of which a selection may cover any part, rows never recorded and rows
scrolled away during the drag included.

- **The ends are the program's places, never pixels.** `ui::TextSelection` is plain data the program
  keeps (`make_text_selection{}`, in zultree one a transcript view): its `anchor` and `caret` are
  `ui::TextSpot`s, a row's key (the row list's key, `u64`), a text of that row (`part`, 0 first in
  reading order) and a byte of that text (`at`). `END_PART` and `END_AT` are a row's last text and a
  text's end whatever they are, so a selection made with Ctrl+A keeps the end of a text that grows.
  The texts of a scope are ordered by their rows' places among the scope's rows, every row it
  has in order (`rows`: a row list's keys, `get_row_keys{ rows }`, when the list holds them all; a
  transcript passes every entry's key, the list holding only those loaded so far, and
  `SelectOpts.first` is the place of the list's first row among them), found again by key each
  frame from the place each end had last (a hint, so a frame is one look, and a scan only after
  rows came above); a scope that is no row list (`rows` null) orders its texts by key. A scope over
  rows whose rows are all gone has none: its ends are cleared, never taken as keys. Rows inserted above or below and the view scrolled leave
  the ends where they are; an end whose row is gone clears the selection; an end past the length of
  its text (the text changed) is held to it, on a character's start, when the text is recorded.
- **The scope.** `let sel = ui::begin_selection{ &ui, id, &select, rows, opts }`, the texts, then
  `let copy = ui::end_selection{ &ui, &select }` (true when Ctrl+C asked for a copy): one scope open
  at a time (a second, an end with none open, a
  scope left open at end_frame are `ProblemKind::selection_misused`). Its texts are
  `ui::add_selectable_text{ &ui, key, part, text, style, box }` (add_text's element, with an id, so a
  hit region) and `ui::add_selectable_long_text{ &ui, key, part, text, style, box, &lines, version }`
  (add_long_text's, its id from the key and part). In a scope over a row list a text is recorded
  inside its row's list item, whose index (and `first`) orders it (`begin_list_item` notes the
  item's index, key and element, and the text must be inside that element); one outside it, an item
  ended included, is drawn, not selectable, and reported. Outside a scope the two calls are add_text
  and add_long_text, a long text's id made from its key and part in the id scope open then. `SelectOpts.focus` is the id whose keyboard focus its keys follow: its
  own by default (a press on its texts gives it), a row list's (`RowList.id`) in zultree and the
  gallery, so a press anywhere on the list gives it.
- **Decided at the scope's start, from the last frame, the byte at the text.** `begin_selection`
  takes the pointer from the last frame's texts as laid out (`ui.select.last`: each text's lines' box
  in surface pixels, its region, the width its lines were broken at, kept by
  `select::finish_frame`), as every widget decides from the last frame. A press is taken through
  `ui::press_over` (press's behaviour for a widget that says itself whether the pointer is over it:
  here, over one of its texts), so the scope holds the pointer however far the drag goes and
  whatever text scrolls out. A press is placed where it was pressed (the pointer less
  `Interaction.drag_x`, `drag_y`), and a move and a release that came in the same frame drag from
  there to where the pointer went. A drag's far end is the text the pointer is beside: the one whose box
  it is level with (across, the nearest), else the first below it at its start, else the last above
  it at its end, each text as its region shows it (its box cut to the region's area: a text laid
  out past a region's edge is not beside the pointer); the text's row and part are known at once, so every text recorded before it this
  frame knows whether it is selected. The byte is found when that text is recorded, with its bytes
  and lines in hand: a plain text's lines broken again at the width the layout gave it in the last
  frame (`text::wrap_text` in chunks, the layout's own breaks), a long text's from its breaks; the
  line at the point's height, then `text::pick_index` across it (aligned as the layout aligns it; a
  single line cut short with dots by its kept bytes and their width with the dots, as drawn). A text
  that does not fit the frame is dropped before anything picks in it.
  So a text draws its own selection exactly in the frame that changes it. Considered and refused:
  the ends as pixels or element indices (they do not survive scrolling or a row never recorded);
  keeping the last frame's lines and bytes in the Ui to pick at the scope's start (a plain text's
  lines are cheap to break again, a long text's are the program's, and the bytes are there when it
  is recorded).
- **Behaviour**, as a native text view and a browser have it on Windows, macOS and GNOME. A press
  puts both ends at the place nearest it, so a click without a drag selects nothing and clears what
  was; held, the far end follows by character. A double click selects the word under the pointer
  (`text::pick_unit`, the character drawn under it, a unit ending at the pixel its pen rounds to as
  the glyphs are put, not the nearest caret place, then `text::find_word`:
  the text field's word rule, an ideograph or kana a word of its own) and the drag goes by words; a
  triple click selects the paragraph, the text between line breaks (`text::find_paragraph`): the
  convention of Windows, macOS and the browsers, and GNOME's line for text that wraps by itself; the
  drag goes by paragraphs. Shift and a press move the far end. A press elsewhere leaves the selection
  as it is (a press in the gap between entries starts none: what is under it is a row, not text).
  A right press on a text answers `Selecting.menu` and leaves the selection. The keys are taken in
  the order they came, each by what had the focus when it came: a key pushed before a left press of
  the frame by what had it when the frame began (`focus.started`), one pushed after it by what the
  press gave it to (`KeyStroke.after_press`), so a press on a field recorded after the scope takes
  the keys that follow it. Ctrl+A selects every text (`select_all`); Ctrl+C is taken at
  end_selection, and the keys after it wait for the next frame, when bytes turn out to be between
  the ends: with nothing selected (an empty text all selected, an end at a text's end and the other
  past it: `TextSelection.empty`, decided from the texts recorded) the key is left for others.
- **Autoscroll.** Held past its region's top or bottom while the region can still move that way, the
  region of the text the drag is in (the far end's, else the anchor's) is nudged (`scroll::nudge_region`: the next frame's wheel for that region, in pixels, so a
  plain region and a row list move by their own wheel rules, a row list unpinned going up and pinned
  reaching the end) by ten times the distance a second (and a unit's worth), by the frame's time, a
  pixel at least, the frame asking for the next; the far end follows the text at the edge. Once the
  region cannot move, or is not enabled (it takes no wheel), the pointer is taken where it is
  (above every text: the first's start; below them: the last's end) and no frame is asked for.
- **Copying is the program's data.** `ui::copy_selection{ &ui, &select, rows, text_of }` asks the
  program for each text's bytes by key and part (`text_of: &fn{ mut ui: Ui, key: u64, part: u32 } ->
  ?[]u8 from ui`, null past a row's last part; the Ui is given so a text the program formats, zultree's
  turn's end or a row's number, is formatted as it is drawn): over rows, every row between the ends,
  recorded this frame or not; with no rows, the texts the scope recorded this frame (so it is called
  after end_selection). The texts of a row are joined by a line break and rows by a blank line (two
  line breaks), only the texts with selected bytes; an end is put on a character's start of the text
  as it is then (`text::snap_char`, as the decoder walks it), so a text that changed out of view
  copies no part of a character. What `text_of` formats into the frame's arena is taken back after
  each text, so a copy of a hundred thousand rows needs the arena of one. The copy is made in the
  Ui's own copy buffer, `Capacity.copy` bytes at first (64 KiB), grown as far as it needs on the
  heap the program gives (`give_heap`, 12.13; without one, more is cut at a character's start and
  counted as dropped), which `Requests.copy` points at; the SDL host carries a copy longer than
  its own buffer through one of SDL's made for it (`ui_sdl::set_clipboard`), so the OS gets it whole
  whatever the Ui's capacity. Considered
  and refused: the copy in a buffer of the program's (the host's request would hold the program's
  memory, which every frame function would then have to say it keeps in the Ui); the frame's text
  arena (256 KB, where a selection of a megabyte must fit).
- **The look.** The selected bytes are drawn behind their glyphs in the theme's `selection`: a plain
  text's by emit, on the lines the layout gave it (`Element.select_lo`, `select_hi`,
  `emit::put_selection`, a rectangle from the caret place at the selection's start to the one at its
  end, a line high, before the line's text); a long text's as a paint before each drawn line's text.
  The pointer is the I-beam (`text`) over a selectable text and, held, wherever it goes (12.9's
  rules); elsewhere the arrow. A text as wide as its row (GROW) takes the pointer across all of it.
- **The menu.** `ui::add_selection_menu{ &ui, &select, rows, selecting, target }` (widgets) is the
  stock context menu, its popup named by the scope's id, so two panels' scopes have a menu each:
  opened by `selecting.menu` or a right press on `target` (the list), or the Menu key while it has
  the focus; Copy (enabled while something is selected) answers true, Select all calls
  `select_all`; either gives the focus back to the scope (`Selecting.focus`), so Ctrl+C works after
  it. Its words are ui's messages (`select-copy`, `select-all`). The items carry no
  shortcut: an item's shortcut works with its menu closed and whatever has the focus (stage 11), and
  Ctrl+C and Ctrl+A are the scope's only while it has the focus.
- **Shared with the text field.** The character, word and paragraph code moved from
  ui/widgets/field.ctx into `ui::text` (`step_char`, `step_back_char`, `snap_char`, `count_chars`,
  `classify`, `find_next_word`, `find_prev_word`, `find_word_at`, `Word`), with `snap_caret` (a place
  on a stop: a character's start, then a cluster's) and `find_word` (the word on stops), which the
  field's own calls now wrap for its mask; `find_paragraph` is the field's triple click too (its one
  line is one paragraph); and `pick_unit` chooses the field's word too, from the same making of its
  mask as the caret place, which fixes a double click on the right half of a word's last letter
  selecting what follows it. `snap_char` looks back at most three bytes, as the decoder reads them. A line break is a space to word
  steps.
- **Excluded, with the reason.** Keys that move the ends (Shift and the arrows): the transcript is
  read with the pointer and copied whole or by drag, and no consumer asks for a caret in read-only
  text. A selection drawn in another colour while its scope has no focus: one look is what the plan
  asked for, and zultree shows one transcript a tab. A selectable text under a transform
  (`Box.transform`) is hit where it is drawn but picked where it is laid out: no program moves
  selectable text, and the core has no inverse mapping. A press between texts starts no selection
  (above).
- **Files.** `ui/core/select.ctx` (new), `ui/core/{text.ctx, tree.ctx, emit.ctx, lines.ctx,
  interact.ctx, scroll.ctx, rows.ctx, ui.ctx, input.ctx, focus.ctx}`, `ui/sdl/{sdl.ctx, host.ctx}`, `ui/widgets/{selection.ctx (new), field.ctx}`,
  `ui/strings/en.ftl` and `ui/core/strings.ctx`, `ui/desk/desk.ctx` (the clipboard's size), the
  gallery's list page (`page_list.ctx`, `list.txt`), the tests' capacities (`copy` in each explicit
  `Capacity`, and `kotor/game/devui.ctx`'s); zultree's `desktop/{app.ctx, panels.ctx,
  transcript_test.ctx}`; tests `ui/tests/select` (new), `ui/tests/text`, `ui/tests/widgets/field.ctx`,
  `ui/tests/desk`.
- **Review.** Codex's review found 20 issues; each is fixed with a test that fails without its fix
  (`ui/tests/select/review.ctx`, `ui/tests/text`, `ui/tests/widgets/field.ctx`, `ui/tests/desk`,
  `zultree/desktop/transcript_test.ctx`), checked by undoing each fix.
- **Acceptance, as run.** `ui/tests/select` (32 tests, the review's among them): a press hits the byte under it in a wrapped
  text's first and second lines, left and right of a line, at scales 1 and 1.5; in a long text of 600
  lines scrolled to its middle, only the lines in view drawn, line 300's byte and its word; a drag
  from a body into a later row's heading and back up, copied exactly with the join rule; held below
  the list, it scrolls to its end and stops asking for frames, the far end on the last row, the copy
  holding the rows scrolled out above from the program's data, and back up past the top; words and
  paragraphs by clicks, a drag by words across rows; Shift and a press; Ctrl+A and Ctrl+C of every
  row; a click clearing it, Ctrl+C with nothing selected leaving the clipboard; the context menu's Copy
  and Select all, the selection left by the right press; the I-beam over text, the arrow past a
  heading and over no text, held over no text; kept through the wheel, three rows inserted above
  and two below (found again at their new places), the caret's text cut short (the caret held to its
  end), the anchor's row removed (cleared); a text outside its row reported; a scope by keys (texts
  recorded out of key order, copied in key order, its own focus); a copy longer than the buffer cut
  and counted; goldens `select-1x` and `select-1.5x` (a selection from a wrapped body through a row
  of two paragraphs into the long text) and `select-en-XA` (the menu's nodes in the test language);
  UTF-8 and CJK in Segoe UI and the platform's CJK face at scales 1 and 1.5 (a press past "café" at
  byte 5, a third into "é" at its start, past two ideographs at byte 6, a double click on a kana
  selecting it alone, on "naïve" the word). zultree's `transcript_test.ctx`: a click on an entry's
  text, Ctrl+A and Ctrl+C copy all thirty entries, the first ones never recorded. The gallery's list
  page (`ui/out/gallery-List-select.png`, `-select-menu.png`, `-megabyte-select.png` from
  `list.txt`). In a real window on Windows, zultree against the local server, the mouse and keys
  driven through the Windows API and the OS's clipboard read back: a drag from "75" in a reply of
  eighty lines into the turn's end entry, Ctrl+C: "75" to "80", a blank line, "Turn 3 done: 35,822
  tokens in, 161 out," (`ui/out/zultree-select-drag-window.png`); Ctrl+A and Ctrl+C: the whole
  transcript, its first entries scrolled out of view, 751 characters
  (`ui/out/zultree-select-all-window.png`). Not run here: macOS and X11 (the host's clipboard is
  SDL's on each).

### 12.13 The multi-line editor

zultree's composer (`zultree/DESIGN.md` sections 6.3 and 6.7: "Multi-line. Enter sends, Shift+Enter
starts a new line", "The multi-line editor's text can grow, using memory the app gives it") is the
first consumer; what the composer gains later (an agent picker, images, `@` completion, Up recalling
prompts, drafts kept on disk: M7 step 2) is built on its calls, not into it.

- **The text is the program's, in memory it gives.** `ui::TextEdit` (`make_text_edit{ heap }`) holds
  the bytes (a growing list on the program's heap), their line breaks (a `TextLines`, 12.11), the undo
  history (the text field's records, in a growing list), the caret and the anchor (bytes, on a
  character's start), `up` (below), the column Up and Down keep, and `version`, which every change
  moves. Nothing in it has a fixed size but what the program sets: `most` bytes of text (0: as many
  as memory holds) and `history_most` bytes of history (16 MiB by default). The history's list is
  grown before a frame's keys for the records they may make, never past `history_most` and never by
  taking records out; a record that does not fit takes out the oldest it needs to, and one larger
  than the most is not kept. Its records are u64 (offsets of any text) and keep the caret's side
  (`up`), so undo puts the caret back on its line. The program reads the text, the caret and
  the selection, and changes them through calls that record the change and tell the breaks:
  `set_edit_text` (all of it: one record, so Ctrl+Z after a composer sent its message brings it
  back), `insert_edit_text` (in place of the selection, the caret after: an `@` completion's),
  `select_edit_text`, `clear_edit_history`, `free_text_edit`. zultree keeps one a thread, so each
  draft has its own caret and history. Considered and refused: the text in the Ui (the owner's rule:
  big content lives in the program) and the field's fixed `TextBuf` (no fixed most).
- **Fast at any length.** A frame draws only the lines in view, as a long text does
  (`add_edited_text`: add_long_text's element with `EditMarks`, the selection behind the glyphs, the
  caret on its line and the hint while it is empty). The breaks are not made again whole: each edit
  says what it changed (`text::Change`: bytes `lo` to `old_hi` of the text before are `lo` to
  `new_hi` now, `note_change` adding one edit to another), and `splice_text_lines` breaks again from
  the last line before the change that starts after a space or a newline (the line before the
  change's own, whose break hangs on the change's first word) until a line starts after a space or a
  newline past the change where an old one did; the old lines from there on are moved by the
  difference. So an edit costs the lines near it and a move of those after it, wherever it is in a
  megabyte; breaks not made for the text before the change (their length says) are made whole by the
  next break. Every step of a splice goes on from its last line that starts fresh, and a step with
  none is made again twice as long (`wrap_step`, which the long text's whole break of 12.11 now
  steps by too: a step that began at a line after a hyphen lost the letter that made it a break), so
  its lines are those a whole break gives (a test of 400 random edits, hyphens among them, compares
  them). The caret's steps, words and
  clicks go by the line the byte is on (`text::find_line`, log(n)), never the whole text. Considered
  and refused: breaking again from the change to the text's end (a megabyte a keystroke) and a line
  cache keyed by paragraph (the long text's breaks are one list already, which the row list and a
  selection read).
- **Shared with the text field, not copied.** The editor edits through field.ctx's `Field`:
  `insert_text`, `delete_range`, the history's records, undo and redo, the key loop that keeps typed
  text and strokes in order (`edit_field`, which now takes the key handler as a `KeyFn`: the field's
  `apply_key`, or the editor's, which takes Up, Down, Page Up, Page Down, Home, End, Enter and Tab and
  gives the rest to the field's; before each stroke it tells the breaks the edits before it, and the
  lines stay where the frame's room put them, so the handler gives the field only their count and no
  memory of the program's), the pointer's press, double and triple click and word drag
  (`take_pointer`, split from the field's `run_pointer`), the caret's blink. The field gained what
  the editor needs, each a field of `Field`: `lines` and `line_count` (the caret's stops, a word's
  ends and the word steps go by the line a byte is on: `get_span`), `breaks` (typed and pasted line breaks kept as LF:
  CR LF and CR become LF), `tab_width` (how many spaces a tab becomes: one in the field, `tab_spaces`
  in the editor, any number), `read_only` and `change`; a word after a line break starts an undo record as one after a
  space does, and `drop_oldest` takes the oldest records out in one move. From `ui::text` it uses the
  characters, words and paragraphs of 12.12 (`snap_char`, `find_word_at`, `find_word`,
  `find_paragraph`, `snap_caret`, `step_caret`) and from 12.12 the selection's look. Before the keys
  are applied the text, its lines and the history are given the room the frame's input may need,
  once (`count_typed`, `count_paste`, a tab's spaces a key, the history's bytes for an undo key; a
  line a byte), so the field edits in place as it does its own buffer.
- **Keys**, as a native multi-line text box on Windows, macOS and GNOME: Left and Right by character
  (a line break one step), Ctrl by word (a line break a space), Up and Down by line as drawn at the
  column they began at (through a shorter line and back), Page Up and Page Down by the view's lines
  less one (a page past an end stops at the end line; from there to the text's start or end), Home
  and End to the line as drawn, with a second press to the line between line breaks, Ctrl to the
  text; Shift extends each. Backspace, Delete, Ctrl+Backspace, Ctrl+Delete, Ctrl+A, Ctrl+C, Ctrl+X,
  Shift+Delete, Ctrl+V, Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z are the field's. `EnterKey::newline` puts a
  line break; `submit` answers `Editing.submitted` and Shift+Enter puts it. `TabKey::spaces` puts
  `tab_spaces` spaces; `focus` leaves Tab to the focus (Shift+Tab and Ctrl+Tab always are). Up on the
  first line and Down on the last, without Shift, answer `up_at_top` and `down_at_end` and leave the
  caret: what recalling earlier prompts is built on. A key the program takes first (a completion
  list's Up and Down) it takes before the call while the editor has the focus (`is_focused{ ui,
  id = make_id{ ui, name } }`); the editor sees the keys left.
- **The pointer**: a press places the caret on the line under it (past a line's end at its end; above
  or below the text on its first or last line), Shift and a press extend, a double click selects the
  word and a triple click the line between line breaks, held the far end follows by character or by
  word; held above or below the view it goes to the line there, which the view follows, so the view
  scrolls the faster the farther the pointer is, and the frames go on while it is held there. The
  editor's box, its scroll region and its text are pressed as one (`press_over` with `get_hover` and
  `get_hot`). A word longer than a line is broken inside, the line's end and the next one's start
  the same byte: `TextEdit.up` puts the caret at the end of the first after End, a click past it, or
  Up and Down that land there, and at the start of the next otherwise.
- **As high as its lines, then a view.** The editor is the field's look (fill, border in the focus
  colour while focused, padding), as wide as its parent gives (six controls' heights at least) and
  as high as its lines from `min_lines` to `max_lines` (the composer: 2 to 12), broken before it is
  recorded (`break_long_text`, at the width the text gets: the last frame's, as a long text's), then
  a vertical scroll region of that many lines with a bar. When the caret moved or the text changed,
  by a key, the pointer or the program, or its lines were broken at another width (the window
  resized) or it shows another number of lines (`max_lines` changed), the view is held to the least
  offset that shows the caret's line whole, within the range the layout holds it to (which the IME's
  rectangle is placed by). The caret's x is from the line's run shaped whole, as the lines are drawn
  and picked in, so a kerned pair puts it where the glyphs meet; a selected line end (a line break,
  spaces after a wrapped line) shows as a block after the line's text (`EditMarks.line_ends`).
  Page Up and Page Down move a page however few lines it is; only Up and Down answer at the ends. The wheel scrolls the view (the innermost region that can move, as every region's).
- **The context menu**: a right press on it, or the Menu key, opens Undo, Redo, Cut, Copy, Paste,
  Delete and Select all (ui's messages `edit-*`), each enabled when it would do something while the
  editor is enabled; the item picked is applied as its key stroke at once, only if the editor is
  still enabled then (each key checks read-only and the selection as it runs), and the focus goes
  back to the editor.
- **The rest**: the I-beam over its text and held while it drags; focused, OS text input with the
  caret's rectangle (the IME's candidate window there; not while read-only) and the caret's blink
  (two frames a second); `read_only` moves, selects and copies and changes nothing; not enabled, it
  takes no input; its node is a text field's, its value the text's bytes and its text the first
  kilobyte.
- **Paste and copy of any length, memory only when used.** A paste was the frame's 64 KiB and the
  SDL host's 64 KiB. Now a Ui's paste and copy buffers start at `Capacity.paste` and `Capacity.copy`
  (64 KiB each) and grow as far as a paste or a copy needs on the heap the program gives
  (`ui::give_heap`, a heap that outlives the Ui; a grown buffer goes back to it when it grows again),
  so ten Uis of a floating-dock program cost no more than before and one of them still takes a
  megabyte; without a heap, more is dropped or cut and counted. The desk's programs (demo_gl, tasks,
  windows, zultree) give theirs. The host hands over a paste longer than its own buffer in SDL's
  (`read_clipboard`, freed at the next paste or at close), as it sets a long copy. `copy_text` copies
  into the Ui's copy buffer (12.12's) instead of the frame's text arena, and a cut asks
  `copy_whole_text` first: it takes out only what the copy holds, else nothing.
- **Input in its order, effects where they came.** A frame's strokes and typed text are applied one
  by one (field.ctx's `edit_field`), and what changes the focus or the program's text takes effect
  there: after Enter submits, or Tab left for the focus, the rest of the frame's input is put off to
  the next frame in its order (`ui::carry_input`), so the program has taken the text (and the
  composer's next words stay in its draft) and the focus has moved (and what follows Tab reaches the
  next control). A stroke pushed before the press that focused the widget this frame, and the text
  typed before it, are not its (`KeyStroke.after_press`). An edit ends the column Up and Down keep
  where it comes, so Down after typing in the same frame keeps its own.
- **Excluded, with the reason.** A tab character: the text's layout has no tab stops, so a typed or
  pasted tab becomes `tab_spaces` spaces (a tab in text the program sets draws as its font draws
  U+0009). Drawing the IME's composition inline, right-to-left text: section 1.2's reasons, the field's
  too. The selection drawn while the editor has no focus: the field draws none either, and zultree has
  one composer a tab. A triple click's drag by lines: the field's rule, which the editor shares
  (`take_pointer`). Dragging selected text to move it: no consumer. Text changed by writing the
  program's bytes directly: the calls above are how it changes, so the breaks and the history know.
- **Review.** Codex's review found 21 issues; each is fixed with a test in `ui/tests/edit/review.ctx`
  (`ui/tests/widgets/editor.ctx` for the kerned pair, `zultree/desktop/composer_test.ctx` for the
  drafts of threads no longer listed, freed with their editors), checked by undoing each fix.
- **Files.** `ui/widgets/editor.ctx` (new), `ui/widgets/field.ctx` (`Field.lines`, `line_count`, `breaks`, `tab`,
  `read_only`, `change`; `get_span`, `take_pointer`, `KeyFn`, `drop_oldest`, `load_marks`,
  `store_marks`), `ui/core/{lines.ctx, text.ctx, input.ctx, interact.ctx, select.ctx, ui.ctx,
  strings.ctx}`, `ui/strings/en.ftl`, `ui/sdl/host.ctx`, `ui/desk/desk.ctx` (its comment), the tests'
  capacities (`paste` in each explicit `Capacity`, and `kotor/game/devui.ctx`'s), the gallery's
  editor page (`page_editor.ctx`, `editor.txt`, its words; `give_editor_memory`, which demo_gl calls),
  `ui/samples/demo_gl/main.ctx`; tests `ui/tests/edit` (new); zultree's `desktop/{app.ctx,
  panels.ctx, strings/en.ftl, composer_test.ctx}`.
- **Acceptance, as run.** `ui/tests/edit` (36 tests): typing and Enter, a frame's typing and strokes
  each on the lines the edits before it left, the arrows by character and
  word across lines, Up and Down keeping the column through a short and a wrapped line, Home and End by
  line then paragraph and Ctrl, Page Up and Down (the view following), Backspace and Delete by
  character (é whole, a line break one), word and selection, typing over a selection of two lines,
  Ctrl+C, Ctrl+X and a paste of CR LF, CR and a tab, Enter submitting and Shift+Enter breaking, Tab as
  spaces and as focus, Up at the top and Down at the end answered, a key the program takes first,
  read-only, not enabled, the program's calls, text input at the caret, the blink, the I-beam; undo a
  word at a time (a line break with the word before it), a run of Backspace and a paste one record
  each, the program's calls undone, the history held to its most; a click on a line, past its end and
  below the text, Shift and a click, double and triple clicks and a drag by words, a drag across
  lines, a drag held below a view of three lines scrolling it to its end, the caret's side of a break
  inside a word, the context menu's Select all, Cut, Paste and Undo; growing from two lines to four,
  then scrolled with the caret in view, back to two when emptied; the wheel and typing bringing the
  caret back; wrapping again at a narrower and a wider width; goldens `edit-1x`, `edit-1.5x` (empty
  with its hint, a selection, the caret, grown past its most with a bar) and `edit-en-XA` (the menu's
  nodes); UTF-8 and CJK in Segoe UI and the platform's CJK face at scales 1 and 1.5 (é and an ideograph
  stepped and deleted whole, a click a third into é at its start, a double click on a kana selecting
  it alone, Down and Up through ideographs back to the same byte). A megabyte (over 20,000 lines)
  pasted in 15 ms, then typed after a character a frame: 11 microseconds a frame at its end, 299 in
  its middle (moving the half after the caret), 10 for a kilobyte, at most 43 elements and 12 texts a
  frame, every character in, nothing dropped; 400 random edits (typed and the program's, with line
  breaks, a hyphen, é and a word longer than a line) each broken as a whole break would, 371 of them
  from past the text's start. zultree's `composer_test.ctx`: Shift+Enter a new line, Enter sends
  `hello\nworld` and empties the draft, Ctrl+Z brings it back, another thread's draft its own. The
  gallery's editor page (`ui/out/gallery-Editor-*.png` from `editor.txt`, `-en-XA.png`, `-1.5x.png`).
  In a real window on Windows, zultree against the local server, the keys and the clipboard driven
  through the Windows API (nothing sent): three lines with Shift+Enter, the third wrapped
  (`ui/out/zultree-composer-window-lines.png`); twenty lines pasted with CR LF, past twelve, the view
  at the caret with a bar (`-paste.png`); the window narrowed, the lines wrapped again and the caret
  still in view (`-resized.png`). Found that way and fixed: a narrower width now keeps the caret in
  view (the test of widths checks it). Not run here: macOS and X11 (their clipboard and keys are
  SDL's, as on Windows).

### 12.14 Markdown

zultree's transcript (`zultree/DESIGN.md` section 6.2: "Markdown display for agent text, with
coloured code blocks"; M6 step 12) is the first consumer: an agent's answer, streaming in a few
bytes at a time, of any length, a row of the transcript's row list (12.11), selectable with the
rest of it (12.12). Colouring the code is M6 step 13 (`syntax/`); this step draws code in the
monospace face and leaves the hook it fills.

- **Two packages, and ui knows no markdown.** `md/core` (namespace `md`, a top-level package
  beside `ui/`, std only, no UI) reads markdown into a tree; `ui/markdown` (namespace `ui_md`) lays
  the tree out and draws it with ui's core and widgets. `ui/core` and `ui/widgets` name neither:
  what the core gained is neutral (runs of styled text broken into lines, a tall element drawn a
  view at a time, a selectable text its caller lays out, the theme's other faces), and a program
  that shows markdown adds `ui/markdown` and `md/core`. Considered and refused: the display in
  `ui/widgets` over a rich-text description of ui's own (a second tree as large as md's, filled
  from it each change, for a single consumer); the display inside `md` (md would then need a UI).
- **md reads CommonMark 0.31.2** (block structure line by line as the spec's appendix and
  commonmark.js do: containers by their markers, lazy continuations, tabs as four-column stops;
  inlines by a delimiter stack and a bracket stack: emphasis with the flanking, `_` and rule-of-three
  rules, code spans, links inline and by reference, images, autolinks, raw HTML, entities, escapes,
  hard and soft breaks; link reference definitions) **with GitHub's tables, task items,
  strikethrough and bare links**, each a `md::Rules` switch (bare links take `www.`, `http://`,
  `https://` and email addresses; a table any number of columns). Unicode punctuation for
  emphasis is Unicode 16's P and S categories (`md/core/punct.ctx`, written by `md/tools/punct`
  from UnicodeData.txt), not ranges of blocks. Its tree is flat lists on the program's
  heap: blocks in document order, each with `close` (the index past its subtree), a leaf's content
  lines (`Line`: source bytes, and the spaces left of a tab an indent took part of) and its inlines,
  likewise; every node has its source bytes (`start`, `end`, markers included), and a text shows
  its source bytes or, for an escape's or an entity's character, bytes of `extra`. md/tests runs
  the spec's 652 examples (spec/spec.json, vendored with its licence) through an HTML writer that
  writes commonmark.js's output: **651 pass**, every section whole but character references (16 of
  17); the one excluded, example 25, uses HTML5 names past HTML 4's 253 (`&HilbertSpace;`), whose
  table (2,231 names) would be the package's largest thing for characters no one types that way.
  Label matching folds ASCII, Latin-1, Greek and Cyrillic (and ẞ, ß to "ss"), not all of Unicode's
  case folding: the spec's examples pass, and no agent writes a label that needs more.
- **Streaming: read again from the last block.** `md::parse{ &doc, text }` takes the whole text each
  time. When it only grew (its old bytes are its start, by a hash of them) md reads it again from
  its last top-level block made on a complete line (`Top.made`: a table is made by its delimiter
  row, under its first line; a line cut short can change what it closed, "#" a heading that ended
  the paragraph above, "#hashtag" not): the blocks before were closed by complete lines, which more
  bytes cannot change. A definition can change links before it, so when the definitions after the
  restart differ every leaf's inlines are read again (the blocks kept; each definition's label,
  destination and title hashed apart). A table whose header was a line of a paragraph before it
  (`Top.fresh` false) is no place to read again from: that line was read in the paragraph's
  context (a `2.` there opens no list), so the paragraph is read again with it. `Doc.top_from` and
  `inlines_from` say what was made anew. A test grows 200 random documents (every kind of block,
  CR LF, tabs, UTF-8, definitions after their links, a table under a paragraph's lines, indented
  code in an item) in pieces of 1 to 40 bytes, cut anywhere, and
  compares every block, line, inline, extra byte and definition with a whole read after each piece:
  all equal, more than half of the reads from a later block. A megabyte reads whole in 15 ms and
  grows by 100 bytes in 0.8 ms (the old bytes' hash; the last block's read is microseconds).
- **The layout is the program's, made once.** `ui_md::Doc` (`make_doc{ heap }`) holds md's tree and
  what ui_md made of it at one width and one set of metrics (the faces, sizes, gaps, indents,
  paddings and the radius, in pixels from the theme at the frame's scale, hashed): `lines` (text
  lines, an item's mark, a code block's lines, a table's rows; each `y` from the text's top, its
  height and baseline, its pieces), `pieces` (a run of one style on a line: its source bytes, what
  it shows, its place, face, size, colour and flags), `frames` (what is drawn behind lines: a
  quote's bar, a code block's box, a table's grid, a rule), the links' destinations, a table's
  column edges. When md read again from block k, the layout is made again from block k (each
  top-level block's start in every list is kept, `TopMark`); another width, scale or theme lays it
  out whole. A paragraph's inlines become runs (`text::Run`: a font, a size, its bytes, room at its
  ends) that `ui::text::wrap_runs` breaks as one text: the text field's rules (a break at a space
  or after a hyphen inside a word, a word split where the width runs out, spaces hanging past the
  edge), in whichever run they fall, a run's `brk` ending a line. `wrap_paragraph` is the same
  machine over one run (`text::Breaker`, `feed_unit`), so the two cannot differ. Pieces are placed
  on a shared baseline; a line is as high as its tallest face plus a quarter of the font size.
- **What shows** (theme colours only, in both palettes): headings 1.6, 1.35, 1.15, 1.0, 0.9 and
  0.85 of the font size in the bold face, the sixth muted, the first two over a rule; emphasis in
  the italic face, strong in the bold, both in the bold italic; inline code in the monospace face a
  tenth smaller on a box of the control colour, room at its ends; strikethrough struck at the
  x-height; links in the accent, underlined; an image as its description in muted italic (nothing
  is fetched); raw HTML, inline or a block, as its text, muted; a list's number column as wide
  as its widest number needs; quotes indented by a font size
  beside a 3-unit bar of the border colour, their text muted; lists in a column of 1.75 font sizes,
  bullets drawn as shapes (a disc, a circle, a square by depth: no face lacks them) and numbers
  right-aligned a gap before the item's text, which hangs at the indent, a tight list's items a
  quarter of a font size apart and a loose one's a gap; a task item's box instead of its bullet,
  ticked in the accent with Lucide's check, read only; code blocks in a rounded box of the field
  colour with the border, never wrapped, tabs to four spaces' stops; tables with columns as wide as
  their widest cell on one line (24 font sizes at most, then wrapped), a cell's alignment from its
  delimiter row, the header bold on the raised colour, a grid of border lines; thematic breaks as a
  rule. A line feed inside a paragraph shows as a line break (`Doc.line_breaks`, the default: an
  agent's lines, as chat apps and GitHub's comments show them; off, CommonMark's space).
- **Faces the program registers; ui never makes one.** `Theme.styles` (`ui::FontStyles`: bold,
  italic, bold italic, monospace) are faces the program added; `ui::get_style_font` gives a style's
  face, or the closest registered (bold italic: bold, then italic), else the regular one, so a
  machine without them still shows the text (section 1.2's synthetic bold stays out).
  `ui_fonts::add_style_faces` adds the platform's (Windows: Segoe UI Semibold, Italic and Semibold
  Italic, Cascadia Mono or Consolas; macOS: SF's Semibold, Italic and Semibold Italic, Menlo; Linux: DejaVu
  Sans' and DejaVu Sans Mono, or Noto's), `make_text_ui` takes them (`styles`), and
  `ui_desk::add_styles` is the desk programs' (demo_gl, tasks, windows, zultree), saying on the
  console which the platform lacks. `set_theme` keeps them, as it keeps the font and the icons.
- **Only what is in view is drawn.** The text is one element as high as all its lines
  (`ui::begin_long_view`, the long text's foresight of 12.11 made public: the element's place in
  the last frame moved by its region's move this frame, a view's height more above and below,
  `end_long_view` noting what was drawn so a frame that fell short asks for the next; the long text
  draws through the same calls). The lines in view are found by halving their tops, the frames by
  halving `reach` (the lowest the first i frames reach); a line is paints. A code block or a table
  wider than its box is a horizontal scroll region of its own (its bar's room added under it), its
  content the lines in view and of a long line only the pieces the box shows at the offset the
  region has this frame (`ui::get_scroll_now`: a thumb dragged far in one frame draws what it
  shows); a code line is cut into pieces of at most 256 bytes, a tab a piece of its own (so a
  selection takes it). A line draws only its pieces in view down too (a table's row of a cell of
  thousands of lines), and a piece of more than 2,048 bytes only its units in view across
  (`ui::text::find_units_in`, what the long text's line cut is too). One that fits is a plain clipped element, which keeps no
  state. A link piece is a hit region of its own: the hand over it (12.9), its destination in a
  tooltip, a click answered in `Shown.link` (the program opens it: zultree through
  `ui_sdl::open_url`, SDL_OpenURL of SDL 2.0.14, for `http:`, `https:` and `mailto:` only:
  another scheme's link shows its destination and opens nothing). A code block's copy button shows at its top right
  while the pointer is over the block: its code (the source lines, as written) to the clipboard,
  then Lucide's check and "Copied" for a second and a half, a frame asked for when it goes. Its
  words are ui's messages (`markdown-copy-code`, `markdown-copied`); the markdown itself is content
  and stays as written in every language (en-XA too).
- **Selectable as one text, its bytes the source.** `add_selectable_markdown{ &ui, key, part, text,
  version, &doc, box }` is a drawn text of the scope open now (12.12's ends, picks and copies, for
  a text whose caller lays it out: `ui::begin_drawn_text`, `get_drawn_point`, `pick_drawn_text`,
  `take_drawn_range`, `end_drawn_text`; a code block's or a table's content element is a part of it,
  `add_drawn_part`, so a press there selects). A selection's ends are bytes of the markdown, so a
  drag from a paragraph into a code block, and Ctrl+A, copy the markdown of what is selected,
  markers, fences and all (the program's `text_of` gives the source), as a chat app's copy of a
  message does; a double click selects the word under it (found in the source, whatever lines or
  pieces it was cut into), a triple click its leaf's source (a table's cell's, a code line's: the
  line). A point is found by halving the lines' tops, then the piece across it (in a
  table's row the piece level with it too; in a scrolled block the region's offset counted), then
  ui's caret calls in the piece's face; a piece that shows other bytes than its source (an escape,
  an entity) gives its start or its end. The selected bytes of each piece in view are drawn behind
  it in the selection's colour.
- **The colouring hook.** `Doc.colors: ?ui_md::Colors`: a code line's spans and the state its
  next line starts in (a comment that goes on). The layout keeps each code line's state at its
  start, so a line drawn far into a block is coloured from its own state; without one, code is the
  theme's text. `syntax/` (step 13) gives one; 12.15 made the hook's spans roles of the theme's
  code colours, kept with the layout (`fn{ info, line, state: u64, out: []mut ui::CodeSpan } ->
  ui::CodeLine`; its review made it `put` spans and carry a `ui::CodeState`, 12.15).
- **zultree**: an agent's entry is markdown (a `ui_md::Doc` an entry, made when the entry is first
  shown, freed with the view); a person's message is shown as typed, plain (what they wrote is not a
  document: a `*` they typed is a `*`); a tool's output in the monospace face, plain. A link clicked
  is opened by the OS (`App.opened`, `ui_sdl::open_url` in the host's turn).
- **Review.** Codex's review found 21 issues; each is fixed with a test that fails without its fix
  (`md/tests/{grow, gfm}.ctx`, `ui/tests/markdown/review.ctx`, `ui/tests/text/runs.ctx`,
  `zultree/desktop/transcript_test.ctx`; the line breaks' key in `ui/tests/markdown/main.ctx`):
  texts with no block (empty, definitions alone) laid out as nothing; links opened by scheme;
  definitions hashed field by field; a table's restart; indented code's last line; `\|` in a cell's
  code; `wrap_runs` making no empty line where runs meet and fitting a run's room with its last
  unit (`wrap_paragraph`'s goldens unchanged); tall cells and huge pieces drawn as far as they show;
  list numbers kept in the Doc's memory, not the frame's; the jump of a thumb; tabs selectable;
  words from the source; a cell by a triple click; the number column; `line_breaks` in the layout's
  key; bare email links; tables of any width; held pixel sums in the layout; Unicode's own
  punctuation.
- **Excluded, with the reason.** Images: shown as their description, never fetched (the plan says
  so; a transcript's images would be the agent's files or the web's). HTML laid out: shown as text
  (a browser engine is section 1.2's non-goal). Footnotes, definition lists, math, emoji
  shortcodes: not CommonMark nor GitHub's four extensions, and no agent output here needs them.
  HTML5's named references past HTML 4's and full Unicode case folding of labels (above). A table's
  column resized by hand: the table widget's exclusion (section 5) holds. Text right to left:
  section 1.2.
- **Files.** `md/core/{md.ctx, blocks.ctx, inlines.ctx, entities.ctx, punct.ctx}` (new), `md/tools/punct` (new), `md/tests/{build.ctx,
  html.ctx, spec.ctx, gfm.ctx, ranges.ctx, grow.ctx, spec/}` (new); `ui/markdown/{doc.ctx, runs.ctx,
  show.ctx}` (new); `ui/core/{text.ctx (Breaker, feed_unit, Run, RunLine, wrap_runs), lines.ctx
  (LongPlace, LongView), select.ctx (drawn texts, parts), ui.ctx (FontStyles), strings.ctx}`,
  `ui/strings/en.ftl`, `ui/widgets/theme.ctx` (set_theme keeps the styles), `ui/fonts/text_face.ctx`
  (StyleFaces, add_style_faces, make_text_ui's styles), `ui/desk/desk.ctx` (add_styles),
  `ui/sdl/{sdl.ctx, host.ctx}` (SDL_OpenURL, open_url), the gallery's markdown page
  (`page_markdown.ctx`, `markdown.txt`, its words, `give_markdown_memory`; `gallery.ctx`), demo_gl,
  tasks and windows (their styles), `ui/tests/scene/scene.ctx` (`make_ui_with`), the tests that make
  a text Ui (`make_text_ui`'s styles); outside ui: `kotor/tools/uispike/build.ctx` and
  `engine/trials/ui_demo/build.ctx` (the gallery needs ui/markdown and md); tests `ui/tests/markdown`
  (new); zultree's `desktop/{app.ctx, panels.ctx, main.ctx, build.ctx, transcript_test.ctx}`.
- **Acceptance, as run.** `md/tests` (13 tests, 2 s): the spec's examples (651 of 652, above); 20
  cases of GitHub's extensions and the four switched off; every node's source bytes in a document
  of every kind; streaming (200 random documents in random pieces, a cut line that closed a
  paragraph, a definition after its link, a megabyte grown by its last block). `ui/tests/markdown`
  (27 tests): the faces by style; goldens `markdown-1x` and `markdown-1.5x` (a heading and its rule,
  every inline, a nested list, a task, a numbered item, a quote, a code block, a table with a
  right-aligned column, a rule, HTML as text; at 1.5 the rules and the circle's border 2 pixels by
  the length rule); a press on the byte under it in a paragraph, a code line and a cell; a drag
  from a paragraph into a code block copying the markdown between; Ctrl+A and Ctrl+C copying it all;
  a double and a triple click; a link's hand, its click answered, its tooltip, an autolink, nothing
  selected; a code block scrolled by its thumb, a line of 110,000 bytes drawn under 2,000 bytes a
  frame, the copy button over the block copying its lines (a tab as written), the tick and its frame
  asked, gone after; a table wider than its room scrolled; line feeds as breaks and as spaces; a text
  growing a few bytes a frame laid out exactly as whole at every step, never again from its first
  block once it has three; an answer growing in a row list that follows its end, pinned throughout.
  Cost, measured in the test build: a megabyte (67,744 lines) laid out in 95 ms (twice: the region's
  bar narrowed it), then 40 microseconds a frame scrolled 200 frames down it, at most 159 elements
  and 244 bytes of text a frame; grown at its end 1.2 ms a frame (md's hash of the megabyte).
  zultree's `transcript_test.ctx`: an agent's entry drawn as markdown (its words, no markers), a
  person's as typed; an answer streaming into a transcript of ten entries keeps it pinned, its last
  words in view. The gallery's markdown page (`ui/out/gallery-Markdown-*.png` from `markdown.txt`:
  the sample at its top and down, a code block scrolled and copied, everything selected, the stream
  part way and whole, the megabyte; `--scale 1.5 --theme light`, `--lang en-XA`). zultree against
  the local server: a thread's transcript with Claude's answers as markdown (inline code on its
  box, an answer of eighty lines one a line), pinned at its end (`ui/out/zultree-markdown-thread.png`).
  Not run here: macOS's and Linux's style faces, and SDL_OpenURL there.

### 12.15 Coloured code

zultree's transcript shows an agent's code blocks coloured by their fences' languages
(`zultree/DESIGN.md` M6 step 13, the hook 12.14 left); its diff view (M7: "Lines coloured as
added, removed or unchanged, with code colouring", "Handles very long diffs without slowing
down") colours a file's lines the same way, a frame at a time, from spans it keeps.

- **Two packages, and ui knows no lexer.** `syntax/core` (namespace `syntax`, a top-level package
  beside `ui/` and `md/`, std only, no UI) turns a line of code into spans (its bytes and a token's
  `syntax::Kind`) and keeps a whole text's spans (`syntax::Text`); `ui/code` (namespace `ui_code`)
  is the one place the two meet: a kind as the theme's role (`to_code_role`, `get_span_color`) and
  ui/markdown's colouring hook (`color_code_line`). What the core gained is neutral: code's colours
  by role (`ui::CodeRole`, `ui::CodeColors` in `Theme.code`, `ui::get_code_color`), a span of a
  line in a role (`ui::CodeSpan`) and the state a colouring carries, opaque (`ui::CodeState`). A program that
  colours code adds `ui/code` and `syntax/core`. Considered and refused: the lexers in
  `ui/markdown` (a diff view would need markdown to colour a file); one enum of kinds for both
  (syntax would need ui, or ui syntax); syntax sharing md's code (md reads markdown, syntax reads
  everything else: nothing they do is the same).
- **A line at a time, its state carried.** `syntax::lex_line{ lang, line, state, put }` reads one
  line (its line feed left out) from `state`, the state the line before it ended in (a zero
  `syntax::State` at a text's start), hands `put` its spans in order (never a plain one, never two
  that touch with one kind, never an end inside a UTF-8 character) and returns the state the next
  line starts in. A `State` (112 bytes): for the table lexer and the shell lexers a stack of what is
  open (a string, the code in its `${}` or `{}` and the brackets in it, a block comment and its
  nesting, a Rust raw string and its hashes, a `$(...)` and its parentheses), up to 32 frames of
  16 bits (a thirty-third opened on a line is not: the rest of that line is plain and the 32 are
  kept, a predictable end to absurd nesting); `special`, a heredoc's delimiter (its length, a
  52-bit hash, quoted or dashed) or a C++ raw string's (its length, a 54-bit hash); `host`, HTML's
  own place when a <script> or a <style> is read in it (the frames and the rest are then the
  JavaScript's or the CSS's, all of them); `own`, a hand-written lexer's fields (CSS's braces, value
  and open string; YAML's block scalar's node column and its flow brackets; a diff hunk's lines to
  go); `tok`, what a line's tokens tell the next (JavaScript's last value, carried over lines, so
  `a` then `/ b /` on the next line is division; TOML's open arrays); `pending`, a heredoc a line
  opened (in a `$(` too). Equal States are equal everywhere (popped frames zeroed). `collect_spans`
  is lex_line into a list that grows with the spans, not the line.
- **A long line read again from inside it.** `lex_line_from{ lang, line, from: Resume, put }`
  starts at a `Resume` (a byte and the whole State there) and gives back, with the next line's
  state, the last resume place it passed: a step's start (a token, or a string's or a comment's
  CHUNK of 1,024 bytes), SPACING (1,024) bytes after the last and LOOKAHEAD (4,096) plus 64 before
  the line's end. No decision looks further than LOOKAHEAD (a regular expression's close, 512 at
  most; a key's separator; a soft keyword's next byte; a `<file.h>`; a YAML key's `: `, past which a
  plain value is read in pieces), so bytes added at a line's end change nothing read before that
  place (the 64: a `</script` the added bytes complete). A megabyte grown on one line reads a few
  kilobytes a growth.
- **One lexer, a table a language.** Most languages are `lex_table` over their `syntax::Rules`
  (`syntax/core/tables.ctx`): words by kind (keywords; types; constants; soft keywords, a keyword
  only where a name could not be: not after a `.`, and followed by a name, a number, a string or
  `& * [ { $ @`, so ctxlang's `for c at i in xs` has two keywords and `at = 22` none; the keywords
  a function's, a type's or a label's name follows: `fn`, `struct`, `break`), found by a hash table
  made while compiling (`WORD_SLOTS`), in any case where the language folds (SQL, PowerShell);
  line, doc and block comments (nested in Rust; `/**/` no doc); quotes (escapes by a backslash or
  doubled, over lines or not, `{}` or `${}` code inside, a kind: SQL's "name" is plain); prefixes
  before a quote that make it raw, interpolated, verbatim, delimited (C++'s `R"x(...)x"`) or hashed
  (Rust's `r#"..."#`); characters and Rust's lifetimes; numbers (bases, `_` and `'` separators,
  exponents, suffixes; TOML's dates); a call's name (before `(`; ctxlang's before `{`, a capital's
  there a struct's literal), a macro's (`name!`), constants in capitals, types with a capital;
  attributes (`@name`, `#name`, `#[...]`), ctxlang's `@` builtins, SQL's `@` and `$` variables;
  JavaScript's regular expressions where no value is before them; a line's start: a preprocessor
  directive (and `<file.h>` a string), ctxlang's `\\` lines, a TOML table's header; JSON's and
  TOML's keys before `:` or `=`. That is ctxlang (spec.md's keywords, the words keywords in one
  place, its types and literal forms), C, C++, C#, Rust, Go, Python, JavaScript, TypeScript, JSON,
  TOML and SQL. Written by hand where a table cannot say it: the shell (a word's kind by its place:
  a command's name, `NAME=`, `$` expansions in "..." and heredocs, `$(...)` and backquotes read as
  code, heredocs to their delimiter) and PowerShell (`<# #>`, here-strings, `$(...)` in "...",
  `[Type]`, `-eq` and its kin, `$true`), sharing the frames with the table lexer; HTML and XML
  (tags, attributes, entities, comments, CDATA, declarations; HTML's <script> as JavaScript and
  <style> as CSS to their closing tags); CSS (selectors, at-rules, properties, values with units,
  colours, functions, `!important`); YAML (keys, anchors, tags, plain values as strings, numbers or
  constants, block scalars by indentation, quoted strings over lines); a unified diff (hunk headers
  counted, so a removed line that starts `--- ` is removed).
- **Names.** `syntax::find_lang{ info }` takes a fence's info string's first word (to a space, a
  comma, a brace or a colon; `{.rust}` too), in any case: `ctx`/`ctxlang`, `c`/`h`,
  `cpp`/`cc`/`cxx`/`hpp`/`hh`/`c++`, `cs`/`csharp`/`c#`, `rs`/`rust`, `go`/`golang`,
  `py`/`python`/`python3`/`pyi`, `js`/`javascript`/`mjs`/`cjs`/`jsx`, `ts`/`typescript`/`tsx`/`mts`/`cts`,
  `json`/`jsonc`, `toml`, `yml`/`yaml`, `sh`/`bash`/`shell`/`console`/`zsh`,
  `ps1`/`powershell`/`pwsh`, `sql`, `html`/`htm`, `xml`/`svg`/`xsd`/`xsl`, `css`, `diff`/`patch`;
  anything else is plain. `find_lang_for_path` is a file's extension in the same list.
- **A text kept, a frame drawing from it.** `syntax::Text(S)` (on the program's allocator; the
  bytes stay the program's) keeps every line's start, start state and spans: `set_text` reads it
  whole, `grow_text` (it only grew) its last line from that line's last resume place, line feeds
  looked for in the new bytes only, `edit_text` (bytes replaced) the lines the change touched and
  then the lines after only until one starts in the state it had (a word typed reads one line, a
  comment opened reads to where it closes), the rest moved by one splice of each list, nothing
  moved when the counts stay and no start shifted when the bytes' count stays (`Text.moved`). A
  change that finds no memory leaves the Text empty, its calls safe. `get_spans` is a line's spans:
  what the diff view draws its lines in view from. A megabyte of any language reads in 1 to 31 ms
  in a test build; a megabyte on one line grown 1,000 bytes at a time took 8.4 s before the
  resume places and takes 0.14 s (at most 1,000 + 6,208 bytes read a growth).
- **Colours: the theme's roles.** `Theme.code` holds a colour a role (keyword, type, function,
  string, escape, number, comment, doc comment, operator, punctuation, constant, attribute, label,
  preprocessor, tag, property, variable, a diff's added, removed and meta), each `?Color`; plain is
  the text. The built-in palettes set every one: One Dark's hues on the dark (its comment lightened
  to a text's contrast), One Light's deepened to it on the light; zultree's palettes start from
  them. A role left null is worked out (`get_code_color`, which `derive_theme` fills the nulls
  with): keywords and preprocessor lines the violet mark, types and attributes the gold, functions
  the blue, strings the green, escapes, operators and labels the teal, numbers and constants the
  orange, tags and variables the red, properties the pink, comments the muted text, a diff's lines
  its counts' colours, each moved towards the text a tenth at a time until it has 4.5 on the field.
  A colour is seen opaque over the field first (a transparent mark gives the field's colour, then
  the text's contrast), and held on the selection too, which selected code keeps its colours on.
  `list_contrast_pairs` lists every role on the field and on the selection over it, as seen (alpha
  composited), so a palette's test checks them; the built-in palettes' colours (One Dark's comment,
  keyword, number and red lightened, One Light's deepened) pass on both, theirs and zultree's: 4.51
  at least.
- **Drawn without reading the code again.** ui/markdown's hook (`ui_md::Colors`, `fn{ info,
  line, state: ui::CodeState, put: &fn{ span: ui::CodeSpan } } -> ui::CodeState`; `CodeState` is
  14 opaque words, ui_code packs syntax's State in them) is called when a code block is laid out,
  never when it is drawn. Each code line keeps a `Coloring` (`Line.color` into `Doc.colorings`: its
  bytes, its start and end states, its spans in `Doc.code_spans`); a layout made again (from a
  block, or whole when md read a grown text whole) keeps the colourings of the lines that come
  again with the same bytes and start state, so a fence streaming in colours each line about once
  (`Doc.colored` counts the hook's calls): streaming a 1,000-line fence a line a frame took 609 ms
  and takes 300 ms in the test build (147 uncoloured; the rest is drawing parts in their colours).
  `ui_md::set_colors` sets the hook and counts it in the layout's key, so another hook colours the
  text anew. A frame draws the pieces in view in their spans' roles' colours in the theme as it is
  (another palette needs no layout); a piece is cut at its spans (found by halving), each part put
  where the piece shaped whole puts its first character (`text::locate_caret`), so a kerned pair
  across two colours keeps the layout's, the selection's and the hits' places; spaces between
  tokens drawn as nothing. Inline code stays the text's colour.
- **zultree**: an agent's entry's Doc colours its code (`ui_md::set_colors{ &doc, colors =
  ui_code::color_code_line }`);
  a person's message stays plain, and so does a tool's output, a diff in it too: tool output is
  a selectable long text drawn a line at a time (12.11), and a diff the agent made is the M7 diff
  view's, coloured from the files as diffs; telling a diff from a command's text by its look
  (lines that start with `+` and `-`) would colour test output and logs that are not one. The
  demo (`--demo 1 --thread 9`) has a transcript with code blocks.
- **Review.** Codex's review found 36 issues; each is fixed with a test that fails without its fix:
  `syntax/tests/review.ctx` (32 frames then a plain rest, a line past 4 GiB, a Text out of memory,
  an equal-size edit moving nothing, a long line grown from its resume place, spans' memory with
  the spans), the samples' new lines and their goldens (a value keyword before `/`, a regular
  expression opening a `${}`, division over a line, strings carried by a backslash in JavaScript,
  C and CSS, templates five deep, Rust's nested doc comments, `/*!` and `////`, `'é'`, `0..10`, a
  hexadecimal float, C#'s `@""""`, Python's raw `r"\""` and an f-string's `{255:#04x}`, the shell's
  `\"`, `<<<`, quoted and backslashed delimiters, a heredoc in `$(`, `MODE=x cmd`, PowerShell's
  backtick before `é`, `</scripture>`, four frames of a script's JavaScript over a line, a YAML
  block in a sequence and a flow over lines, a TOML array of arrays, SQL's quoted name over lines),
  the property test's new pieces and long lines (with no span ending inside a character),
  `ui/tests/markdown/color.ctx` (a fence streaming once a line, another hook), `fonts.ctx` (a
  kerned `T.` in a real font), `ui/tests/widgets/theme.ctx` (the selection, a transparent mark).
  md reads a single-block text whole; `md::Doc.grown` now says the text only grew, so ui_md keeps
  its colourings then.
- **Excluded, with the reason.** Colouring by meaning (a name's declaration, a type checked): a
  lexer colours tokens, and that would be a compiler a language. Code inside code other than
  HTML's <script> and <style> (SQL in a string, CSS in JavaScript, a shell's heredoc as the program
  it feeds, markdown in code): nothing marks it but the reader's guess. C#'s `[Attr]` attributes
  (not told from an index without parsing), Python's docstrings as doc comments (a string's place
  in a body), labels but after `break`, `continue` and `goto` and Rust's lifetimes (a `name:` is a
  key as often). More than four things open at a line's end (a string in a `${}` in a string in a
  `${}`... 33 deep: the rest of the line is plain), a Rust raw string of more than 63 hashes, a
  second heredoc on one line, combined diffs (`@@@`, git's merge diffs): none is in an agent's
  code. A colour scheme the person picks: the theme's roles are the program's, as every colour.
- **Files.** `syntax/core/{syntax.ctx, langs.ctx, table.ctx, tables.ctx, shell.ctx, markup.ctx,
  css.ctx, yaml.ctx, diff.ctx, text.ctx}` (new), `syntax/tests/{build.ctx, golden.ctx, text.ctx,
  state.ctx, langs.ctx, cost.ctx, review.ctx, samples/, golden/}` (new), `syntax/.gitignore`;
  `ui/code/code.ctx` (new); `md/core/md.ctx` (`Doc.grown`); `ui/core/ui.ctx` (CodeRole,
  CodeColors, Theme.code, CodeSpan, CodeState),
  `ui/widgets/theme.ctx` (the palettes' code colours, get_code_color, find_code_role,
  put_code_role, hold_contrast, the code pairs); `ui/markdown/{doc.ctx, runs.ctx, show.ctx}` (the
  hook, the spans kept, drawn from them); the gallery's markdown page (`page_markdown.ctx`: the
  code and the megabyte of code, the stream with code; its words; `markdown.txt`; `gallery.ctx`'s
  comment), demo_gl's build;
  outside ui: `kotor/tools/uispike/build.ctx` and `engine/trials/ui_demo/build.ctx` (the gallery
  needs ui/code and syntax); tests `ui/tests/markdown/{color.ctx, fonts.ctx, build.ctx}` and the
  goldens,
  `ui/tests/widgets/theme.ctx`; zultree's `desktop/{panels.ctx, build.ctx, theme.ctx, demo.ctx,
  transcript_test.ctx}`.
- **Acceptance, as run.** `syntax/tests` (17 tests, 3 s; review.ctx's six): every language's sample as its golden
  token dump (`golden/*.txt`, read line by line); every language's sample changed 300 times at
  random (pieces of itself and openers and closers of everything that spans lines inserted, ranges
  deleted, the end grown), after each the Text equal to one read whole and every line read alone
  from its kept state giving its kept spans (most edits read fewer lines than the whole); states
  over lines (block comments nested and not, triple quotes, template literals and the code in their
  `${}`, raw strings by their hashes and their delimiters, verbatim strings, heredocs dashed and
  quoted, here-strings, a YAML block scalar, HTML's script and attributes, a hunk counted); the
  names and extensions; a megabyte of each language, and one streaming in. `ui/tests/markdown`
  (36 tests, 9 new): goldens `markdown-code-1x` and `markdown-code-1.5x` (Rust, C's comment over
  two lines, a diff, an unknown language plain, inline code plain); frames scrolled and in the
  light theme with a hook that panics if called, laid out no more; a line 300 lines into a block
  comment coloured from its kept state; a block growing a few bytes a frame coloured as whole at
  every step. `ui/tests/widgets/theme.ctx`: every code role of both palettes at 4.5 or more on the
  field, and every role worked out, for both palettes cleared and the core's grey defaults.
  zultree's `transcript_test.ctx`: an agent's Rust block's keyword and string in their roles'
  colours, its inline code and a tool's output plain; `theme_test.ctx` checks zultree's palettes'
  code pairs. The gallery's markdown page (`ui/out/gallery-Markdown-languages*.png`, `-megacode*`,
  `-streamed-code` from `markdown.txt`; `--scale 1.5 --theme light`); zultree's demo thread
  (`ui/out/zultree-code-thread.png`, `-light`).


### 12.16 Pictures from the clipboard and dropped files

zultree's composer takes pictures (`zultree/DESIGN.md` §6.3 "Paste or drop images", M6 step 14):
pasted from the clipboard or dropped on a thread's tab as files, shown as thumbnails above the
text, kept with the thread's draft in the form they are sent in (M7 step 2 sends them, as binary
WebSocket messages, §5.3). What ui gains is neutral: a picture pasted and files dropped as host
events, drop targets, and textures a widget asks for by ticket; decoding is a package of its own
outside ui/, and showing a program's picture is `ui/picture`.

- **Three packages, and the core decodes nothing.** `image/core` (namespace `image`, beside `png/`,
  `md/` and `syntax/`; std and png only, no UI) reads a file's or a clipboard's bytes into
  `image::Pixels` (8-bit RGBA, straight alpha, the top row first) and scales them down;
  `ui/picture` (namespace `ui_pic`) shows them; `ui/core` has the events, the drop targets and the
  tickets. Considered and refused: decoders in the core (a game's UI has its own assets and would
  carry five decoders for nothing); the OS's decoders (WIC, ImageIO, none on Linux: three ways to
  test, and a picture would decode differently on each); a vendored C library (the build system
  compiles no C, and stb_image has no WebP).
- **Decoders, written in ctxlang.** PNG: every colour type and depth (1 to 16 bits, palette with
  tRNS, gray and RGB with tRNS), Adam7, through png/'s reader (`png::decode_rgba`), whose inflate
  became table-driven. JPEG: baseline, extended and progressive Huffman-coded 8-bit, restart
  intervals, any sampling, gray, YCbCr, RGB, Adobe CMYK and YCCK, the EXIF orientation applied; it
  does what libjpeg-turbo 3.1 does at each step (the integer IDCT, the "fancy" upsampling, block
  smoothing of an incomplete progressive file), so every sample equals PIL's decode exactly. GIF: the first frame on the logical screen, local and global
  tables, transparency, interlacing, LZW with deferred clears and KwKwK codes (a frame past the
  screen grows the canvas). BMP and DIB: headers of 12 to 124
  bytes, 1 to 32 bits, bit fields, RLE4 and RLE8, both row orders; a 32-bit picture's fourth byte is
  alpha only when some pixel's is not 0 (Windows' rule, the clipboard's DIBs). WebP: lossy (VP8,
  its loop filters, segments, partitions; libwebp's fancy upsampling and fixed-point colour, so the
  output is dwebp's), lossless (VP8L: every transform, the colour cache, meta prefix codes), the
  alpha chunk raw and compressed with its filters, an animation's first frame. Refused, each with
  `unsupported` and why: arithmetic-coded, 12-bit, lossless and hierarchical JPEG, more than 100
  scans in one (a small file that would read a large picture again and again). Every decoder checks
  the size against `image::Limits` (16384 a side, 32 Mpx) before it allocates, holds its peak to 8
  bytes a pixel and a fixed amount (so 256 MB at the limit; measured: PNG 4 to 8.01 B/px by kind,
  JPEG 5.01 gray to 8.03 CMYK, 8.17 progressive CMYK, its coefficients allocated at a component's
  first scan and a refinement's walks bounded to 8 a block; WebP 4.04, its prefix-code tables within
  4 MB and a byte a pixel), and returns
  `malformed` for bad data, never a panic: the tests cut every sample at many lengths and change its
  bytes at random. A JPEG writer (`image::encode_jpeg`, baseline 4:2:0) and a compressing PNG writer
  (`png::encode_compressed`: a filter a row, LZ77 and dynamic Huffman blocks) are what zultree sends
  a picture as when its file will not do.
- **A pasted picture.** A widget that takes pictures asks with `ui::ask_paste_image` instead of
  `ask_paste` (`Requests.paste_image` with `paste`); the host answers `Event::paste_image{ bytes,
  dib }` when the clipboard holds a picture, its text otherwise. **The rule:** where a picture is
  taken, the clipboard's picture comes before its text, since a picture copied from a browser
  carries its address as text too; Ctrl+Shift+V pastes the text whatever else is there (a cell
  copied from a spreadsheet carries a picture of itself). The editor takes pictures with
  `EditorRules.images` (Ctrl+V and its menu's Paste): `Editing.image` says one came, and the program
  takes it (`take_paste_image`); the text is left alone. The bytes are copied at the push onto the
  heap the program gave (`give_heap`), one picture a frame; without a heap it is dropped and counted.
- **The clipboard's pictures, per OS** (`ui/sdl/clipboard_*.ctx`, their libraries opened by
  `SDL_LoadObject`, as 12.1's are: no program links anything new). Windows: the registered "PNG"
  format (browsers, Office and the Snipping Tool put it beside a bitmap: compressed, alpha kept),
  cut at its IEND (its memory is rounded up), else CF_DIBV5, else CF_DIB, handed over as the DIB it is (the program decodes it,
  `image::Kind::dib`), through user32 and kernel32. macOS: the general pasteboard's `public.png`,
  else its `public.tiff` made a PNG by `NSBitmapImageRep` (no TIFF reader is needed), through the
  Objective-C runtime of 12.1, in an autorelease pool of its own. X11: SDL2 reads only text and its
  connection answers only its own requests, so the host opens a connection of its own with a window
  nobody sees and asks the CLIPBOARD's owner for `TARGETS`, then `image/png`, `image/jpeg` or
  `image/bmp`, waiting a second at most and pumping SDL's events meanwhile (SDL answers for the text
  this program copied, on this thread), each answer matched by its selection and target after what
  earlier requests left is dropped, a large one read in INCR pieces into a buffer that doubles. Each
  window that asked for a paste in a round gets its own answer. Wayland: SDL2 runs
  through XWayland unless told otherwise, and XWayland carries the clipboard across; a session with
  no X server pastes text. Only Windows' has run.
- **Dropped files.** SDL's `SDL_DROPBEGIN`, `SDL_DROPFILE` and `SDL_DROPCOMPLETE` go to the window
  they name (12.5's routing; a window since closed takes none; the window under the pointer only
  when SDL names none) as
  `ui::Event::drop_begin`, a `drop_file{ path }` each (copied at the push, UTF-8) and
  `drop_end{ x, y }`. **Platform fact:** SDL2 sends all three when the files are let go and gives
  no place: the point is the pointer's place then (`SDL_GetGlobalMouseState` in the window's device
  pixels, read in the same pump of the OS's events as the drop; on Wayland, where a program has no
  desktop position, the pointer in the window that has it), and there is no place while files are
  dragged. Drops that end before a frame wait their turn, one a frame. A widget is a target with
  `ui::accept_file_drop{ &ui, id }`: from the next frame on, a drop whose point is in its region
  (last frame's, the topmost target there, what takes no files over it let through, nothing behind
  a modal) is its; `take_file_drop` takes a drop no target took. `FileTarget.hovering` is true
  between a begin and an end: a target shows it takes files. With SDL2 the three come in one frame,
  so it shows no hover; a host that sends the begin while files are dragged (OLE's IDropTarget on
  Windows, a host of its own: section 1.2) shows it with no change to a widget. Dropped text is not
  taken.
- **Textures by ticket.** The core calls nothing (section 2.8), so a widget asks for a texture of
  pixels with `ui::ask_image` (copied onto the program's heap; a ticket back) and the host makes it
  after the frame (`take_upload`, `finish_upload`) and draws another; the widget takes it in a later
  frame (`take_image`: `waiting`, `made{ image }`, `failed`, or `unknown` for a ticket another
  window's Ui gave: a ticket carries its window's key, `set_window_key`) and gives it back with
  `release_image`, which the host frees once that frame has been drawn (`take_release`: the frame
  may draw it a last time). A texture made and not taken in EXPIRE_FRAMES (120) of its Ui's frames
  is given back by the Ui (its picture was freed, or moved to another window and asked again
  there); an upload the host holds keeps its pixels through a cancel; past MAX_RELEASES a frame,
  textures given back wait on the program's heap, never lost. A thumbnail the Ui had no room for
  asks again each frame. ui/desk makes them in the one OpenGL device every window draws with
  (`ui_desk::make_images`); the scripted driver makes numbered stand-ins and counts them made and
  freed, which is how the tests see every texture given back. A host that makes none (kotor's
  renderer, the engine's) leaves the tickets waiting, and the widget draws its place. At most
  MAX_UPLOADS (64) wait; more is refused (ticket 0) and counted as dropped.
  Considered and refused: a store of the backend's the Ui calls (a pointer from the Ui into the
  desk, which the escape check rightly refuses where the desk is a local and the Uis outlive it, and
  a call out of the core); textures made at staging (the staged level would hold the program's
  pictures).
- **Shown at their pixels** (`ui/picture`). A `ui_pic::Picture` is the program's: the pixels and two
  renditions, a thumbnail (`add_thumbnail`: a square of `side` units, pressed as a button) and the
  view (`add_picture_view`: a modal over the window, the picture fitted in it less 32 units a side,
  closed by a click, Escape or its close button). A rendition is a texture of the pixels averaged
  down (`image::scale_pixels`: each pixel the mean of the area it covers, alpha weighted) to exactly
  the device pixels it is drawn at, made again only when that size changes (another scale, another
  window size) and its old texture released. A picture's pixel is a logical unit (section 2.0): a
  picture is drawn at most that large, so a small one at scale 1.5 is drawn half as large again from
  its own pixels, filtered, the one case where the GPU scales. `free_picture` gives everything back.
- **zultree.** The composer is a drop target over the whole thread tab, and its editor takes
  pictures. A picture is decoded for its thumbnail and kept in the form it is sent in
  (`zultree/desktop/attach.ctx`): Claude's limits (the Messages API's; `zultree/DESIGN.md` §10 has
  none, M0 sent no picture) are PNG, JPEG, GIF or WebP, 5 MB a picture and 20 a message, and it
  scales a picture down to 2576 pixels on its long side and 4784 tiles of 28 pixels, so a larger one
  is bytes and time for nothing. A file within all of that goes as its own bytes; any other (a BMP,
  a DIB, one too large) is scaled to Claude's size (`fit_for_claude`, its rule) and written as a
  PNG, or a JPEG at quality 90 over white when the PNG is over 5 MB; past that it is refused.
  Refused with a note under the thumbnails: a 21st picture, a file that is no picture (a file is
  not attached as a path: the path is the client's, the agent runs on the server's machine), one
  too large; a file's size is asked before it is read (over 64 MB: never read), and every note of
  one drop is shown. The thumbnails wrap at the composer's width. A thumbnail's tooltip says what is sent (name, kind, size, bytes); its corner button,
  or Delete or Backspace on it, removes it; a click shows it whole. Backspace at the start of the
  text removes nothing (a picture taken away unseen). Sending the text leaves the pictures in the
  draft for M7; a draft whose thread goes keeps its textures for the next frame to give back.
- **Taken from ZGF:** nothing; ZGF has no clipboard pictures or drops. **Different from Dear
  ImGui's textures (1.92):** the same ask-and-answer between core and backend, but a ticket for
  one picture rather than a texture's whole life of updates.
- **Files.** `image/core/{image.ctx, scale.ctx, jpeg.ctx, jpeg_output.ctx, jpeg_encode.ctx, gif.ctx, bmp.ctx,
  webp.ctx, vp8.ctx, vp8l.ctx}` and `image/tests/` (new, with `samples/` and their
  `LICENSE.txt`); `png/{api.ctx, png.ctx, read.ctx, inflate.ctx, deflate.ctx}` (the reader, inflate and
  the compressing writer, three files new); `ui/core/{transfer.ctx (new), host.ctx,
  input.ctx, ui.ctx}`; `ui/widgets/{field.ctx, editor.ctx}`; `ui/picture/picture.ctx` (new);
  `ui/strings/en.ftl` (`picture-close`) and `ui/core/strings.ctx`; `ui/sdl/{sdl.ctx, host.ctx,
  clipboard_windows.ctx, clipboard_macos.ctx, clipboard_x11.ctx}`; `ui/desk/{desk.ctx, loop.ctx}`;
  `ui/test/{driver.ctx, script.ctx}`; the gallery's images page (`page_images.ctx`, `images.txt`,
  its words, `gallery.ctx`), demo_gl's build and main; outside ui: `kotor/tools/uispike/build.ctx`
  and `engine/trials/ui_demo/build.ctx` (the gallery needs ui/picture and image); tests
  `ui/tests/picture/` (new), `ui/tests/sdl/main.ctx`; zultree's `desktop/{attach.ctx (new),
  attach_test.ctx (new), app.ctx, panels.ctx, main.ctx, build.ctx, strings/en.ftl, pictures.txt}`.
- **Acceptance, as run.** `image/tests` (each format's samples, made for this repository with PIL,
  cwebp and hand-made bytes, CC0, their commands in `samples/LICENSE.txt`, against a reference PNG
  each and a golden checksum of the output: PNG, GIF, BMP and lossless WebP exactly; JPEG exactly
  PIL's; lossy WebP exactly dwebp's; every sample cut at many lengths and changed at random hundreds
  of times with no panic; sizes past a small `Limits` refused inside a few kilobytes of memory; the
  writers read back: PNG exactly, within 1.3 times zlib's size, a 2576 by 1449 picture written in
  0.26 s; JPEG within 3 of the source at quality 90; the scaler's averages). `ui/tests/picture` (36
  tests, review.ctx a finding of the review each): drops on the topmost target, through a button, none behind a modal, the program's when no
  target took it, hovering between a begin and an end, paths over frames; the picture pasted before
  the text, Ctrl+Shift+V and an editor that takes none the text; tickets made, failed, cancelled,
  past the most; thumbnails at scales 1 and 1.5 at their exact pixels, made again at another scale
  with the old texture freed, a small picture a unit a pixel, the view fitted and closed, every
  texture made given back. `ui/tests/sdl`: the drop events from raw bytes, the pointer's place put
  on them, to the core; a clipboard PNG cut at its IEND. `ui/tests/desk/pictures.ctx`: a texture
  given back in the frame that last draws it is freed after that frame (fails with the release
  before the drawing); two windows' pastes each to its window. zultree's `attach_test.ctx` (6): Claude's size, a file kept as it is, a DIB
  made a PNG and a large picture made smaller within the bytes' limit, the 21st and a text file
  refused, a picture pasted into the composer, removed by its button and by Delete with every
  texture given back, dropped files read. Screenshots: `ui/out/gallery-Images*.png` (`images.txt`;
  `-1.5x-light`), `ui/out/zultree-pictures.png`, `-view` (`desktop/pictures.txt`). On Windows, in a
  window: a picture put on the clipboard by .NET's `Clipboard.SetImage` (a bitmap: Windows gives it
  as CF_DIBV5) pasted with Ctrl+V into zultree's composer
  (`ui/out/zultree-real-paste-drop-crop.png`). Not run: a drop from the OS into a window (a drag
  made by a script, .NET's `DoDragDrop` with synthesized mouse input, did not reach SDL's window,
  which accepts files; the route is tested from SDL's event bytes and in headless scripts), the
  macOS and X11 clipboards (as 12.1's, checked by the front end only).


### 12.17 Desktop notifications

zultree tells its user when a turn finishes or an agent needs an approval and the app is not what
they are looking at (`zultree/DESIGN.md` §2, §11 Defaults, M6 step 15): a desktop notification, one
a thread, which a click on takes them to that thread's tab. What ui gains is neutral: the host
shows a notification with a title, a body and a tag and reports its click; ui/desk keeps the rule
of when to; what to say, and what a tag names, is the program's.

- **The calls.** A program names itself in `ui_desk::Options.notices` (a `ui_sdl::NoticeApp`: an
  id of its own, its name as the user reads it, an icon or none); `ui_desk::open` names the process
  before its first window opens (`ui_sdl::name_app`) and starts the host's notifications
  (`start_notifications`: the click's SDL event type, the names, and what hears a click, so a
  notification shown before this run is heard too). `ui_desk::notify{ &desk, &sdl, notice }` shows
  a `ui_sdl::Notice{ tag, title, body }` by the rule below and answers `ui_desk::Notified`
  (`shown`, `kept`, `focused`, `refused`). A click comes as `ui_sdl::Event::notice_clicked{ tag }`,
  an event of no window. A program without `Options.notices` shows none (`refused`).
- **The rule.** A notification appears only while no window of the program has the keyboard focus
  (`ui_desk::decide_notice`, over `ui_sdl::get_focused_window`, which 12.5 and 12.6 keep across
  every window of the program; a preview never takes the focus). With one focused, the user sees
  the program, and nothing is shown, nor shown later. The host's idea of the focus starts from the
  OS's (`SDL_WINDOW_INPUT_FOCUS`), not from the main window: a window opened behind another
  program's never had it, and no focus event would say so; a window removed takes its focus with
  it (`remove_window`), since no focus event for it can come any more.
- **One a tag.** The host keeps the tags it showed (`ui_sdl::Notices`, MAX_NOTICES 32, on its heap):
  a newer notification of a tag replaces the older on screen and in the OS's list of them; a 33rd
  tag takes the slot used longest ago, and once its own is shown the old tag's notification is
  taken back (Windows: from the notification centre; Linux: CloseNotification), since nothing would
  name its click. The table changes only once the OS took a notification (`pick_notice`, then
  `commit_notice`): one refused leaves every slot, and what it would have replaced, as they were.
- **The click** is an SDL user event of the host's type, pushed from whatever thread the OS calls
  on (`push_notice_click`, through `Waking`; what it carries is let go by the pusher when SDL takes
  none), which `route` turns into `notice_clicked`: Windows' and macOS's carry the tag itself (an
  object of the host's, a retained NSString), Linux's the slot and its generation. A click of the
  tag handed over less than a second before is the same click (Windows reports a banner's twice).
  ui/desk then brings the main window forward with the focus (`bring_window_forward`, restoring a
  minimised window first), before the program's turn; the program takes the user to what the tag
  names, which may be another window.
- **An offscreen host** (headless runs, tests) shows nothing and opens nothing of the OS's: it keeps
  the notification in its table as it would show it and answers `kept`.
- **Taken back** (added for zultree's approvals, `zultree/DESIGN.md` M7 step 3, 2026-12-13).
  `ui_desk::take_back_notice{ &desk, &sdl, tag }` (over `ui_sdl::take_back_notification`) takes the
  notification of a tag back once what it said is over (an approval answered on another device),
  whatever window has the focus: from the OS's list where a program may (Windows: the toast of the
  tag and the run's group, from the notification centre; Linux: CloseNotification of its id, its
  Notify's answer waited for first as a show waits, and one still unanswered kept by its serial
  (`orphan_linux_notice`) so the id its answer gives is closed when it comes; macOS
  in a bundle: the delivered notification and any pending request of that identifier), and its
  slot freed, its generation moved on so a Linux click of it names nothing. macOS without a bundle
  shows Script Editor's notification, which no program takes back. It answers whether the host had
  a notification of the tag; `NoticeCounts.taken_back` counts them (`ui/tests/desk`,
  `a_notification_is_taken_back_by_its_tag`, on an offscreen host).
- **The desk's time.** A program's own times (the gallery's notification three seconds on) run on
  the loop's ticks (`ask_tick`) by `ui_desk::get_time`: SDL's clock in a window, and headless the
  time its steps and idle ticks came to, STEP_DT each, so a script's `wait` passes it. A window's
  frames would not do: a minimised window draws none.
- **Windows: toasts, through the Windows Runtime over COM** (notify_windows.ctx). Decided over a
  tray icon's balloon (Shell_NotifyIconW with NIF_INFO) on the merits: a balloon needs an icon in
  the notification area while the program runs, shows one at a time with no way to replace a
  thread's, and is the tray icon's; a toast has a tag and a group, the program's name in its
  header, and a click the program hears. WinRT from ctxlang is COM: a method is read from the
  object's function table and cast to its type; the objects of our own (`ComBox`: a table of
  `#c_callback{ any_thread = true }`s, references counted atomically, freed at none by HeapFree of
  the process's heap, so one COM still holds, or a click event still queued, outlives the host)
  are the Activated handler, the activator's class factory and the activator. combase's
  RoInitialize (SDL has made the thread an apartment already), RoGetActivationFactory for
  `ToastNotificationManager` and `ToastNotification`, RoActivateInstance of `XmlDocument`
  (IXmlDocumentIO::LoadXml of `write_toast_xml`'s toast: ToastGeneric, the title and body, `launch`
  the tag, the icon as `appLogoOverride`, a file URL with every byte not the path's own
  percent-encoded), `CreateToastNotifierWithId`, `IToastNotification2`'s Tag and Group, `Show`; a
  notifier the OS's settings turned off refuses. The click is heard two ways: each toast's
  Activated event (a handler of its own, agile, holding the tag; the slot and the toast hold a
  reference each), for a banner; and the activator, `INotificationActivationCallback`, whose class
  object is registered (CoRegisterClassObject, CLSCTX_LOCAL_SERVER) for the run and revoked when it
  closes: Windows calls it with the toast's `launch` for a click in the notification centre (and a
  banner's). Every IID and slot is the Windows SDK's headers' (10.0.26100). **What is written to
  the user's system:** the process's AppUserModelID (SetCurrentProcessExplicitAppUserModelID,
  before the window opens), and, as the notifications start, each run, the key
  `HKCU\Software\Classes\AppUserModelId\<id>` with `DisplayName` (the name), `IconUri` (the icon's
  path; the value deleted when the program gives none) and `CustomActivator` (the activator's CLSID,
  `{...}`, made from the id by `make_activator_clsid`, the same each run). That is one of the two
  registrations Microsoft documents for an unpackaged program, the one the Windows App SDK's and
  the Windows Community Toolkit's notification libraries write. Tried here, an id with no
  registration was kept in the notification centre and shown in no banner; with the key the banner
  shows, and no Start-menu shortcut (the older registration) is made. No COM server is registered
  (no `HKCU\Software\Classes\CLSID\{...}`): Windows reaches the activator while the program runs
  (tried: CoCreateInstance of the CLSID found the running class object), and a toast clicked after
  it ended starts nothing; the host takes its toasts back as it closes. Windows keeps its own
  record of every id that notifies (`HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\<id>`).
  Each run's toasts are in a group of its own (`p` and the process's id), so two instances of one
  id neither replace nor take back each other's; zultree's id names its server
  (`zlang.zultree.<hash>`), so instances on two servers keep apart altogether.
- **macOS** (notify_macos.ctx). UNUserNotificationCenter needs an application bundle: its centre
  raises an exception in a process with no bundle identifier. In a bundle the host uses it, set up
  as the notifications start: the delegate (a class of the Objective-C runtime's, made at run
  time) installed then, so a click on a notification of an earlier run is heard; permission asked
  then. Each notification is a request whose identifier is the tag. Nothing the system calls on
  its queues points into the host: the delegate holds copies of what it calls and the event type;
  the permission's and the requests' completion blocks and the answer they keep are one allocation
  of the C library's, never freed; a refusal (permission denied, a request that failed) refuses
  every notification after it. The click's identifier is retained, pushed and released by the
  window's thread (or at once when SDL takes no event). At close the centre's delegate is cleared
  and released. Without a bundle the best working path is `osascript`'s `display notification`,
  the title and the body after `--` as its arguments (`list_osascript_args`: never inside the
  script, never read as its options): it shows, as Script Editor's; a click opens Script Editor and
  is not reported, and a newer one does not replace the older (the system's limits). Its children
  are reaped as the host polls (waitpid with WNOHANG; no SIGCHLD handler, the program's children
  stay its own) and waited for when it closes.
- **Linux** (notify_linux.ctx): org.freedesktop.Notifications on the session bus (the Desktop
  Notifications Specification 1.2), over 12.1's connection. Notify with `replaces_id` the server's
  id of the tag's last one, the icon's path, one action, `default`, and the server's own time on
  screen; it is sent without waiting, and its answer, however late, is matched to the tag by the
  call's serial (`take_bus_notice`); a tag shown again while its last call has no answer waits up to
  half a second for it, reading the bus. Signals count only from the server that answered (its
  unique name) on the spec's path: ActionInvoked(id, "default") is a click, NotificationClosed
  forgets the id, and NameOwnerChanged of the server's name forgets every id. CloseNotification
  takes back an evicted tag's and, at close, every one still known. The messages are D-Bus's wire
  format built from bytes here and handed to libdbus as they are (dbus_message_demarshal); what
  comes is read from its bytes (dbus_message_marshal, `read_bus_message`), so both are tested
  without a bus.
- **ui/desk** (`ui/desk/notify.ctx`): `notify`, `decide_notice`, `is_app_focused`, the click's
  routing in the loop's pump (`follow_notice_click`); `get_time` (loop.ctx).
- **zultree** (`zultree/desktop/notices.ctx`). The client's turn-done event: a turn that ended in a
  thread it follows, past the events the server had listed when it began to follow it
  (`Transcript.live_after`, `bounded`: from the list it had then, else from the first list after,
  so history replayed before any list is never announced), into `client.finished`. A thread nobody
  opened is not followed and its events do not come (`zultree/DESIGN.md` §5.3). An approval: a
  thread whose `approvals` rose since the last thread list (test data's and `--demo-notice`'s until
  M4 step 4); what waited before the app's first turn (`start_notices`) or when the first list came
  is not news. One notification a thread a turn, the last, tagged `thread-ID`; its title is the
  thread's, its body the transcript's own line for the turn ("Turn 4 done: 18,234 tokens in, 2,210
  out, $0.0612", the counts u64s, written whole) or "An agent is waiting for your approval", written
  into a buffer of the app's (a window's frame text would not be reset while it is minimised). A
  click shows the thread's tab, focused, its window brought forward (`show_thread`). Settings:
  Notifications, on by default, kept in settings.json (`"notifications"`); off, what comes is
  dropped, never shown late. `--demo-notice S` makes the demo's running thread end a turn and
  another's agent ask for an approval S seconds in.
- **l10n** gains `# @arg name: u64` (`l10n::Arg::uint`): a count past i64's most, written whole and
  selected by its plural category, for the token counts.
- **The gallery's notices page** (`page_notices.ctx`): Notify in 3 s and Replace the last in 3 s
  (the same tag); demo_gl keeps the three seconds on the desk's time and shows it at that tick
  (`ui_desk::notify`), so the gallery may be minimised meanwhile; what the desk answered; the clicks
  received. A host that shows no notifications (kotor's renderer, the engine's) leaves it waiting.
- **Taken from ZGF:** nothing.
- **Files.** `ui/sdl/{notify.ctx, notify_windows.ctx, notify_macos.ctx, notify_linux.ctx}` (new),
  `ui/sdl/{host.ctx (Event::notice_clicked, the focus from the OS, Host.notices, the children
  reaped as it polls), sdl.ctx (SDL_RestoreWindow, WINDOW_INPUT_FOCUS), windows.ctx
  (bring_window_forward restores, remove_window takes the focus), theme_linux.ctx (the bus read
  for the theme and the notifications both)}`; `ui/desk/notify.ctx` (new), `ui/desk/{options.ctx,
  desk.ctx, loop.ctx (get_time)}`; the gallery's `page_notices.ctx` and `notices.txt` (new),
  `gallery.ctx`, `strings/en.ftl`, `strings.ctx`; demo_gl's `main.ctx`; tests
  `ui/tests/sdl/notify.ctx`, `ui/tests/desk/notify.ctx` (new); outside ui: `l10n/{gen/check.ctx,
  gen/write.ctx, runtime/message.ctx, runtime/number.ctx, build/generate.ctx, tests/main.ctx,
  tests/gen.ctx}` (u64), zultree's `core/client.ctx` (`finished`, `live_after`, `bounded`),
  `core/client_test.ctx`, `desktop/notices.ctx` and `notices_test.ctx` (new), `app.ctx`,
  `panels.ctx` (`write_turn_end`), `settings.ctx`, `main.ctx`, `demo.ctx`, `strings/en.ftl`,
  `tour.txt`, `transcript_test.ctx` (a field's default).
- **Acceptance, as run.** `ui/tests/sdl/notify.ctx` (16): the toast's XML escaped, its icon's file
  URL percent-encoded (`#`, space, `%`, `?`, UTF-8, `&`), refused one byte short; UTF-8 to UTF-16
  and back (an activation's argument); Notify and CloseNotification byte for byte what jeepney 0.9
  writes for the same arguments, a body ending off the 4-byte boundary among them (fails without
  the alignment fix), CloseNotification within its room; the server's answers matched by serial
  (late, and an error's), its signals counted only from the server that answered on its path, ids
  forgotten when the name's owner changes; every cut inside a header read as none and 6,000 random
  changes without a panic; the table (picking changes nothing, a tag's slot kept, the oldest given
  away); a click's event back to its tag, a stale one to none, a repeat within a second once; the
  activator's CLSID the same each run and another for another id, as the registry writes it;
  osascript's arguments after `--`. `ui/tests/desk/notify.ctx` (5, headless): none while a window
  has the focus, kept when none has, refused without a name; a click through the loop to the
  program with the main window focused first; a removed window's focus gone with it; the desk's
  time passing on idle ticks with no frame. zultree's `notices_test.ctx` (8): wanted turn ends and
  approvals, one a thread, the last; nothing with the setting off; the baseline before the first
  turn; the setting saved; the text in English and en-XA in the app's buffer; token counts past
  i64's most; tags; a click's tab shown and focused in the main window and in a floating one.
  `client_test.ctx`: a turn's end past the listed events news once; history replayed before any
  list none. `l10n/tests`: a u64 past i64's most written and selected. Screenshots:
  `ui/out/gallery-Notices*.png`, `ui/out/zultree-settings-notify.png`. On Windows 11 (build 26300),
  in a window, started behind another program's and minimised: the gallery's Notify showed its
  toast at the desk's tick three seconds on (`ui/out/notify-real-gallery-toast.png`); `zultree
  --demo 1 --demo-notice 3` showed thread 12's turn and thread 3's approval, both in the history in
  the run's group; then each program's activator was called as Windows calls it for a click in the
  notification centre (CoCreateInstance of the key's CustomActivator CLSID, then Activate with the
  toast's launch): the gallery came back from minimised in front and listed "Clicked: gallery-1"
  (`ui/out/gallery-Notices-real-after.png`), and zultree came back in front with thread 3's tab
  focused (its window titled by it). Each program's toasts were gone from the history once it
  closed, and an `IconUri` left from before was deleted. **Not run:** a click with the mouse on a
  real toast: Windows takes no synthesized click on one (mouse_event at its place reaches the
  desktop beneath, and UI Automation finds no element of it there); the activator's call above is
  what that click makes. The Activated handler's call (a banner's) is checked to register, not to
  be called. macOS and Linux are compile-checked only, as 12.1's and 12.16's; Focus Assist's quiet
  hours (Windows then keeps a toast in the notification centre, its own rule).

### 12.18 The completion list, a menu item's dot, popups above

zultree's composer (`zultree/DESIGN.md` §6.3, M7 step 2) completes a file's path after `@` from a
list over its editor, and picks the agent a message goes to from a menu that tells the agents apart
by their colours. What ui gains is neutral, in `ui/widgets/complete.ctx`, `menu.ctx` and
`ui/core/layers.ctx`:

- **The completion list.** The program owns what is offered and which row is lit. While the list is
  open and its field has the focus, the program takes the list's keys before the field records
  (`take_completion_keys`, as 12.13 says a program does; `CompletionKey`): Up and Down move the lit
  row, round from one end to the other; Page Up and Page Down by a page, held at the ends; Enter and
  Tab accept it. Then it records the list (`add_completion_list`: its popup's name, its anchor, the
  side, the items, the lit row, whether it moved, its width): a row an item, at most
  `COMPLETION_ROWS` (8) shown and the rest scrolled to, the lit row brought into view when it moved;
  a click on a row picks it (`Completion.picked`). The list takes no focus: a press on a row gives
  it back to the anchor (`claim_focus`), so the caret stays in the field. Escape, and a press outside
  it and its anchor, close it as every popup closes, and the list says so once (`Completion.closed`)
  on the frame after, so the program stops offering until what is typed changes; a list the
  program stops recording closes, and opens afresh when it is recorded again.
- **Popups above.** `PopupSide::above` puts a popup above its anchor, lined up with its left edge
  (its right one where the left would run off), and below it where there is no room above but room
  below: a list over a field at a window's bottom, as the composer's.
- **A menu item's dot.** `add_menu_dot_item{ label, dot, check, opts }`: an item whose mark column
  holds a dot of `dot`'s colour (what it stands for told apart by colour), with a check mark in the
  arrow's column where `check`. Its row is the other items' (`add_menu_row`'s `dot`).
- **A radio item** (zultree's M8 step 2: the View menu's layouts). `add_menu_radio{ label,
  &value, choice, opts }`: one of a set of which one is chosen (`value == choice`), the chosen one
  marked by a round mark in the mark column (`MENU_RADIO`, 0.4 of the column, in the text colour),
  its node checked; picking it sets `value` to `choice` and is true once, also when it was chosen.
  Its row is the others' (`add_menu_row`'s `radio`). `ui/tests/widgets/windows.ctx`:
  `chooses_one_radio_item_at_scale_1`, `_1_5`.
- **Excluded, with the reason.** Matching and ranking what is offered: the program's (zultree ranks
  a path whose file name starts with what was typed first), as what is offered is. A list that
  follows the caret's x: a popup goes by an element's rectangle, and the composer's list is as wide
  as its own room under the editor's left edge.
- **Files.** `ui/widgets/complete.ctx` (new), `ui/widgets/menu.ctx`, `ui/core/layers.ctx`; tests
  `ui/tests/widgets/complete.ctx` (new), `ui/tests/layers/main.ctx`.
- **Acceptance, as run.** `ui/tests/widgets/complete.ctx` (5 tests): Down and Up round the ends and
  never move the caret, Page Down by eight, Enter accepts in place of the word and the editor
  doesn't submit, the list closes and the editor keeps the focus; Tab accepts; a click on a row
  picks it, the focus staying in the editor; Escape closes it, said once, not reopened by a key,
  reopened when the text changes; eight rows of 24 shown, the twelfth brought into view by Down;
  opened above an editor at the bottom, and below one at the top when asked for above; a menu's dot
  items, the chosen one checked, each dot its colour, a click picking one. `ui/tests/layers`: a
  popup above its anchor, and below it at the top edge, lined up with its right edge at the right.
  zultree's composer tests (`zultree/desktop/composer_parts_test.ctx`) and its tour
  (`ui/out/zultree-composer-at.png`, `-agents.png`).

### 12.19 The local time's offset from UTC

zultree's transcript shows when each turn started in the local time (`zultree/DESIGN.md` §6.2, M7
step 7). std's clock is UTC only.

- **The call.** `ui_sdl::read_utc_offset{ &sdl, unix_ms }` (`ui/sdl/clock.ctx`) is the minutes east
  of UTC of the local time at `unix_ms`, by the zone's rules at that time (daylight time then),
  0 where the OS can't say, held to a zone's reach (UTC-14 to UTC+14, else 0), and 0 for a time
  past 9999-12-31 (`TIME_MOST`), so no arithmetic of it overflows.
  - Windows: `unix_ms` as a FILETIME, then a SYSTEMTIME (`FileTimeToSystemTime`), to local time
    through the time zone in force at that time (`SystemTimeToTzSpecificLocalTime`), back to a
    FILETIME (`SystemTimeToFileTime`): the difference, daylight time included.
  - macOS and Linux: `localtime_r`'s `tm_gmtoff` (struct tm's eleventh field, at byte 40 on a
    64-bit system), from `/usr/lib/libSystem.B.dylib` or `libc.so.6`.
  - The library is opened by `SDL_LoadObject` for the call and closed after, as the theme's are
    (12.1): a program links none of them.
- **Who calls it.** The program, with the time it shows; zultree once a tick for now
  (`App.utc_offset`) and once for each quarter hour the transcript shows a time in
  (`App.zones`).
- **Files.** `ui/sdl/clock.ctx` (new), `ui/tests/sdl/clock.ctx` (new).
- **Acceptance, as run.** `ui/tests/sdl` (`reads_the_local_offset_from_utc`): the offsets at noon
  UTC on 2026-01-15 and 2026-07-15 are whole quarter hours within a zone's reach, the same twice
  for the same moment, and at most an hour apart; the largest u64 answers 0. On Windows in US Central time the transcript's
  times were the clock's (`ui/out/zultree-uipass-*.png`). Not run here: macOS and Linux.

### 12.20 The folder picker

zultree's Add project dialog takes a folder's path (`zultree/DESIGN.md` §6.1, M8 step 6); typing or
pasting it was the only way. Now the host opens the OS's own folder picker for a window, and the
program gets the folder picked. What ui gains is neutral: a host call and its answer; when to offer
it, where it starts and what the folder is for are the program's.

- **The calls.** `ui_sdl::ask_folder{ &sdl, host, window, title, start }` asks for a folder for
  `window`, titled `title` (cut at a character past `FOLDER_TITLE_MOST`, 256 bytes), starting in
  `start` (an absolute path to a folder that exists; empty for the OS's own choice; one past
  `FOLDER_PATH_MOST`, 4096 bytes, is none, since a cut path names another folder). It answers
  `ui_sdl::FolderAsk`: `asked` (the OS's picker is open), `kept` (no picker: below), `busy` (the
  window has one out already: one at a time a window) or `refused` (no such window, no event type
  left, the OS's library missing, no thread, every record in use). It never blocks the frame loop.
  `get_folder_ticket{ host, window }` is the ask's ticket. The answer comes later as
  `Event::folder_answered{ ticket, path }` to the window that asked (`Routed.window`): the ask's
  ticket, and the folder picked as UTF-8, or null for Cancel (and for a picker that failed after it
  opened, or a folder whose path is longer than FOLDER_PATH_MOST); the path is the host's until the
  next ask. A window
  may ask again once its answer came. ui/desk hands it to the program as `Turn::event{ window,
  event }` and owes the window its frames, as for any event of a window.
- **The records.** The host keeps one record a picker (`ui_sdl::Picker`, MAX_PICKERS 16, in
  `ui_sdl::Folders` on its heap): the window, the ticket, what it asked, the answer, and everything
  the picker owns (Windows' and macOS's box, Linux's portal request, zenity's process and pipe).
  A record is not a window's slot: it outlives it. It is ended when its window is removed
  (`end_folder_asks`, which `remove_window` calls before the window goes), when its answer is
  handed over, and when the host closes (`stop_folder_asks`); a new window given a closed one's
  slot asks with a record of its own. An answer is handed over at the host's next `poll` or
  `wait_event` (`take_folder_answer`, after a paste), which first reads the boxes the pickers'
  threads and blocks marked done. Those wake the loop with an SDL user event of a type the host
  registers at the first ask, pushed through push_event's guard (12.10) and read by `route`
  (`take_folder_event`) before anything decodes it as a wake; the event carries nothing, so one SDL
  does not take (its queue full) loses no answer, and one still queued as SDL quits owns no memory
  (`stop_folder_asks` drops them, `SDL_FlushEvent`). `count_folder_asks` counts asked, kept, busy,
  refused and answered, each wrapping.
- **Never on a scripted screen.** An offscreen host (headless runs, tests), and a host told
  `keep_folder_asks` (ui/desk tells it when it runs a `--script`, in a window too), shows no picker:
  it keeps the ask (`kept`), `find_folder_ask` says what it asked, and `answer_folder{ host,
  window, path }` (a path, or null for Cancel) gives the answer, which comes as a real one does.
  A script answers with `folder PATH` or `folder cancel` (`ui/test/script.ctx`, a new
  `ScriptAction::answer_folder`; ui/desk answers the first window, the main one first, that has a
  kept ask, and the line fails when none has).
- **Windows: IFileOpenDialog on a thread of its own** (`ui/sdl/folder_windows.ctx`). Show runs a
  modal message loop until the user is done; on the window's thread that loop would hold the
  program's, whose frames would stop (Windows would still dispatch its windows' messages inside
  Show, but no frame of the program's would run). So the picker runs on a thread the host starts
  (`CreateThread`, its handle closed at once), as Chromium runs its file dialogs: the thread enters
  a single-threaded apartment of its own (`CoInitializeEx`, `COINIT_APARTMENTTHREADED`), makes the
  dialog (`CoCreateInstance(CLSID_FileOpenDialog)`), asks for folders of the file system that exist
  (`SetOptions` over its own options: `FOS_PICKFOLDERS`, `FOS_FORCEFILESYSTEM`,
  `FOS_PATHMUSTEXIST`, `FOS_NOCHANGEDIR`), sets the title and the folder it starts in
  (`SHCreateItemFromParsingName` of the start, its `/`s made `\`s, then `SetFolder`, which wins
  over the folder the user picked last), and shows it owned by the window that asked (its HWND,
  `SDL_GetWindowWMInfo`). Windows makes the dialog modal to its owner across threads: the window is
  disabled while the dialog is up, so it takes no input then, and the window's thread goes on
  drawing it. Right before Show the owner is checked: a window the host removed since (the box's
  `owner_gone`), a handle that names no window (`IsWindow`) or a window of another process (a
  handle given to another once its own was destroyed: `GetWindowThreadProcessId`) is no owner, and
  the dialog is shown owned by nothing. The item picked is read as a file system path (`GetResult`,
  `IShellItem::GetDisplayName(SIGDN_FILESYSPATH)`, freed with `CoTaskMemFree`) and made UTF-8.
  Cancel is Show's `HRESULT_FROM_WIN32(ERROR_CANCELLED)`. Everything the thread touches is one box
  on the process's heap (`FolderBox`: the calls, loaded by the window's thread, since a thread the
  host did not make takes no capability and calls through pointers it was handed; the title and the
  start as UTF-16; the owner; the answer), shared: the record holds a reference and the thread one,
  counted atomically, and the last to let go frees it. The thread writes the answer, marks it done
  and wakes the loop; the host reads it as it polls. A record ended (its window removed, the host
  closed) gives its reference back and marks the owner gone, and the thread frees the box when it
  is done. Nothing of the host's is pointed to, so a picker still open as the host closes ends on
  its own or with the process; the libraries it calls stay loaded once a picker has run.
  Considered and refused: the dialog modal on the window's thread, which is what Windows' samples
  do, and stops the program's frames for as long as it is up.
- **macOS: NSOpenPanel as a sheet** (`ui/sdl/folder_macos.ctx`): folders only
  (`canChooseDirectories` on, `canChooseFiles` off, one at a time, new folders allowed), the title
  as its message (a sheet shows no title), the start as `directoryURL`, shown with
  `beginSheetModalForWindow:completionHandler:` on the window that asked (`beginWithCompletionHandler:`
  without one). AppKit runs a sheet from the run loop SDL drives as it pumps, so nothing
  blocks; the completion block reads `[[panel URL] path]` on NSModalResponseOK into the ask's box,
  releases the panel, marks the box done and wakes the loop. The block is made as the compiler makes
  one that captures a pointer: a stack block (`_NSConcreteStackBlock`, `BLOCK_HAS_COPY_DISPOSE`)
  whose capture is the box, which AppKit copies to the heap and owns; the copy helper adds a
  reference to the box, and the dispose helper, which the Blocks runtime calls as it frees the
  copy, gives it back. The box (the C library's) counts its references atomically (the record's and
  each copy's), and the last to let go frees it, so no storage the runtime may still read is freed
  under it. The box holds copies of what the function calls, so it points into nothing of the
  host's. (A global block inside the box, the first way, was refused: the runtime reads a global
  block's flags as it releases it, after the box could have been freed.)
- **Linux: the desktop portal, zenity without one** (`ui/sdl/folder_linux.ctx`).
  `org.freedesktop.portal.FileChooser.OpenFile(parent_window, title, options)` over the host's
  session bus connection (theme_linux.ctx's, which the notifications share): the parent `x11:XID`
  on X11 and empty elsewhere (Wayland names a window to another process only through xdg-foreign,
  which SDL2 does not give), and the options `handle_token` (the ask's own), `modal` and
  `directory` true, and `current_folder` (the start's bytes, NUL-terminated). Nothing waits on the bus: the call is
  sent without waiting, and two match rules are added once, at the first portal ask, with
  `dbus_bus_add_match` given no error, which sends the request and does not wait for its answer
  (removed the same way as the host closes): every `Response` under the caller's part of the
  portal's request paths (`path_namespace`), so a request is heard whatever handle the portal gives
  it, and `NameOwnerChanged` of the portal's name. OpenFile's answer gives the request's path (the
  token's, expected from the start, or an older portal's own) and the portal's unique name, which a
  Response must come from; a Response that comes before that answer, for a path no record knows yet,
  is kept (`EARLY_MOST`, 4) and answers its record when the answer names its path. The portal
  changing owner (it ended or restarted) or the connection's `Disconnected` ends every portal ask
  with no folder, so Browse… is never held by a Response that cannot come. `Response(0, results)`
  is a folder, the first of `results["uris"]` read as a `file://` URI with its `%XX` bytes decoded;
  1 and 2 are none; results of other types are skipped by their signatures. An error answer (no
  portal, no FileChooser) runs zenity instead (`zenity --file-selection --directory --title=T
  --filename=START/`, posix_spawnp, its output a pipe of the host's read as it polls after `poll()`
  says a read will not wait, reaped with WNOHANG: exit 0 and a line is the folder, only the line
  feed zenity ends it with taken off); with no session bus at all zenity runs from the start. While
  zenity runs, a waiting host looks every `LINUX_WATCH_MS`, as it looks at the bus. A picker ended
  closes its portal request (`org.freedesktop.portal.Request.Close`) and sends zenity SIGTERM, its
  record kept `ending` until zenity is reaped as the host polls; the host closing kills zenity
  (SIGKILL) and waits for it. The messages are
  built and read as bytes (`write_open_file_call`, `write_request_close`, `read_portal_response`,
  over notify_linux.ctx's writer, now `write_bus_method` for any destination, and
  `read_bus_message`, which keeps a message's body, signature and byte order and reads an object
  path as its text).
- **Libraries** are opened by `SDL_LoadObject` (kernel32, combase and shell32; libSystem; libc,
  and libdbus's `dbus_bus_get_unique_name` and `dbus_bus_add_match`/`remove_match`), so a program
  links nothing new, and each platform's file compiles on every platform.
- **What std lacked.** No COM helpers (GUIDs, a method by its place in the table, `CoTaskMemFree`):
  notify_windows.ctx's are used (`Guid`, `get_com_method`, `narrow_utf16`, `widen_utf8`). No
  thread a program starts and lets run on by itself (std's tasks are waited for by the one that
  starts them, and a detached thread is not in std): the picker's thread is kernel32's
  `CreateThread`, through a pointer, its start a `#c_callback{ any_thread = true }`.
- **zultree** (`zultree/desktop/add_project.ctx`, `main.ctx`). Add project's path has Browse…
  beside it (Lucide's `folder-open`), Tab's next stop. Only This machine's folders can be picked:
  the picker shows this machine's, so Browse… is on only for the server that is This machine (the
  one reached with the local token on this machine's loopback address, `Server.local`); a paired
  server is another machine even at a loopback address (a tunnel's), so for it Browse… is off and
  its tooltip says the folder is on the other machine and to type its path. Browse… asks the host at
  its frame (`App.browse_wanted`), starting in the folder typed when it is an absolute path to a
  folder here, its links followed (`fs::resolve`, then `fs::get_kind`: a link to a file or to
  nothing is none), else in the home folder (`USERPROFILE`, `HOME`); it is off while the picker is
  out. The answer counts only for the ask's ticket, in the dialog it was asked from (each opening of
  the dialog is its own, `App.add_opened`) and for the server Browse… was pressed for: one that
  comes after the dialog closed or the server changed ends the wait and changes nothing. A folder
  picked fills the path (the field holds FOLDER_PATH_MOST, 4096 bytes, the host's most), and the
  checks that follow a typed one follow it (where the slots go, a project there already); it is
  sent exactly as picked, never trimmed (a folder's name may end in a space), until the path is
  edited, which makes it a typed path again. Cancel leaves the path as it was. The dialog keeps
  its size; Browse… fits in en-XA and at 760 by 480.
- **Files.** `ui/sdl/{folder.ctx, folder_windows.ctx, folder_macos.ctx, folder_linux.ctx}` (new),
  `ui/sdl/{host.ctx, notify_linux.ctx, theme_linux.ctx}`, `ui/test/script.ctx`,
  `ui/desk/{desk.ctx, loop.ctx}`; tests `ui/tests/sdl/folder.ctx`, `ui/tests/desk/folder.ctx` (new);
  zultree's `desktop/{add_project.ctx, app.ctx, main.ctx, strings/en.ftl, dialogs.txt,
  dialogs_test.ctx}`.
- **The review** (Codex, 2026-12-14): twelve findings, each fixed, each with a test where one
  reaches it: an answer of another dialog or server (1, `dialogs_test.ctx`); a closed window's
  picker lost to its slot's next window (2, `ui/tests/desk`); macOS's block freed under AppKit (3,
  the stack block's copy and dispose, `ui/tests/sdl`); a queued answer's box leaked at shutdown (4:
  the event carries nothing now, and the queue's are dropped); a lost push wedging the window (5,
  `ui/tests/sdl` and `ui/tests/desk`); a destroyed or recycled owner (6, `ui/tests/sdl`); match
  rules that blocked on the bus (7: sent without waiting; no test reaches libdbus here); a portal
  that ended (8) and an older portal's early Response (9, `ui/tests/sdl` from jeepney's bytes); a
  field shorter than the host's paths (10) and picked paths trimmed (11, `dialogs_test.ctx`, and
  zenity's line in `ui/tests/sdl`); links not followed (12, `dialogs_test.ctx`: a file and a missing
  path are no folder; this machine makes no link without the privilege, so a link itself is not
  tested).
- **Acceptance, as run.** `ui/tests/sdl` (`folder.ctx`): the dialog driven through its table against
  objects of the test's own (GetOptions, SetOptions with the four flags over the dialog's own,
  SetTitle as UTF-16, SetFolder, Show with the owner, GetResult, GetDisplayName with
  SIGDN_FILESYSPATH, the item released; Cancel: no folder and no GetResult; a path one past
  FOLDER_PATH_MOST none, one at it whole); the CLSID and IIDs as the SDK writes them; OpenFile with
  and without a start and Request.Close byte for byte against jeepney 0.9's; jeepney's Response
  read past `a(ss)` and `(sa(us))` results to its URI, a Cancel in big-endian order, OpenFile's
  answer; every cut of a Response read without a panic; file URIs; the request's path, rule and
  token; X11's parent; zenity's words; the tickets. `ui/tests/desk` (`folder.ctx`, headless): kept
  with what it asked, `busy`, answered to its window once, Cancel, two windows, a closed window
  refused; Windows' event with its box through SDL's queue to the program, an older ticket's to
  nothing; a script's `folder` lines. zultree (`dialogs_test.ctx`): Browse… Tab's next stop, the
  ask, its answer filling the path and its line, Cancel leaving it, off for a paired server with its
  tooltip, one size; `dialogs.txt` photographs it (`ui/out/zultree-dialogs-project-picked*.png`,
  `-remote*`, `-narrow-project*`, in dark, light and en-XA). By hand on Windows 11, in a window of
  `--demo 3` (driven through user32, the windows listed by EnumWindows): Browse… opened the shell's
  folder picker titled as asked, owned by the app's window, which was disabled while it was up, in
  the folder typed (`G:\Dev\zlang\ui`); the app's window, resized while the picker was up, drew
  at its new size (the loop ran on); a folder picked (`desk`) filled the path as
  `G:\Dev\zlang\ui\desk`, the window enabled again, the path focused and its line following it;
  Browse… again started in that folder, and Cancel left the path as it was; a path that is no
  folder here started the picker in the home folder; the app closed cleanly after. That was the first
  version, before the review's fixes; the reworked picker (the shared box, the owner check) has run
  only through the tests and the scripted runs here.
  Not run here: macOS and Linux (checked by ctxc's front end and C emission, and Linux's messages
  against jeepney's).

### 12.21 Resized columns, several rows selected, curves

Asked for by zultree3 (its History is a table with a graph in one cell), made for any program.

- **Columns.** `ui::begin_sized_table{ &ui, id, columns, widths, count, row_height, look, opts }` takes
  the columns' widths as the program's data: logical units it may save, 0 for the column's own.
  `begin_table` is as it was. A divider in the header moves with the pointer, and only the two
  columns beside it change: a fixed one is set, one that grows takes the room or gives it. Where no
  column grows, those after the divider move, and the last one has a divider too. A double click
  puts the column back to its own width. It does not fit the column to its text: a frame knows
  only the rows in view, so the width would depend on where the list is scrolled. `Table.changed`
  and `released` say when to save. The input is the splitter's (`move_split_bar`).
- **Rows.** `ui::RowSelection` is the program's, on its heap: the keys of the rows selected, the
  anchor and the cursor. `begin_select_list` and `begin_select_table` take it with the keys of all the
  rows, in order. Click, Ctrl and click, Shift and click, Shift and the keys that move, Ctrl and
  those keys (the cursor alone) and Ctrl+Space, Ctrl+A, Escape, and a right press, which leaves a
  selection it is inside of; the top of `row_selection.ctx` has each. `sync_row_selection` is
  called when the rows change: what is gone is forgotten, and a cursor whose row is gone goes to
  the one in its place. A frame costs the rows in view, of a hundred or of a hundred thousand.
- **A cell painted by the program.** `TableRow.height` is the row's pixels, the cell's too, and rows
  stand edge to edge. What was missing was the stroke: a line's edges were softer beside its ends,
  so rows of lines showed their joints (mended since: section 2.6, "The shaders"); and there was no
  curve. `ui::paint_curve{ &ui, points, width, color, cap, dash }`
  strokes a quadratic B-spline of four points in one shape (`Cmd::curve`, `SHAPE_CURVE`), with butt,
  square or round ends and dashes that fade over a pixel. Its ends are a coverage of their own,
  outside the derivative.
- **A backend.** `canvas_shape`'s type 4 is this package's. A port of that shader (the engine's Slang
  one in `engine/render_vk`) draws a curve only once it has the branch.
- **Tests.** `ui/tests/widgets/rows.ctx`; `ui/tests/shots/curve.ctx` reads the pixels of lanes across rows
  at scales 1, 1.25, 1.5 and 2 in a translucent colour: a straight lane's rows are all the same,
  an S is nowhere darker than one stroke; `stages_a_curve_as_one_shape` in `ui/tests/stage`. The gallery's
  Data page has the table; a script holds modifiers for its clicks with `hold`.

---

## Appendix: the probes

All under `scratchpad\ctxprobe\`, built with `ctxc0.exe` and `CTX_HOME=ctxprobe\home`.

| Probe | Shows |
|---|---|
| `a1` | Scope tokens closed by `defer` across an early return; optional option fields with `null` defaults merged by `ifnull`; a non-generic `Ui` made by a generic `make`; an opaque-state hook (the font provider's shape) called through a `fn` value; a `?fn{ mut ui: Ui }` stored in a theme inside `Ui`; a pointer into the context's own buffer returned; `distinct u64` ids hashed with wrapping multiply; libm externs declared in `ui` beside a program `math` that binds the same symbol. Also that a bare block is rejected. |
| `a2` | C function pointers read from a table, cast to typed `extern fn` pointers and called (Windows COM methods). The evidence for the `objc_msgSend` technique in the Metal specification. |
| `a3` | A 4 KiB constant table as an array literal and as a byte-string literal, which is how the generated SPIR-V is embedded. |
| `a4` | Every declaration of sections 2.6, 2.7, 2.8 and 3.3 as written: the shape list with `RectStyle`, the `line` shape and the clip table; the four instance structs, `Draw`, `Pass`, `Atlas`, `Staged`; the font provider; the test font built in code; both sketches of section 3; the recorder's dump loop; the pass split at a host slot; a trivial `stage` that fills rectangle, image and line instances; the backend and provider contract check. 1,178 lines, builds and runs. Rebuilt after each of the owner's decisions. |
| `a5` | `a4` again with `kotor/lib/base` and `kotor/lib/platform` added: no name clashes, kotor's `math` present. |
| `a6` | A widget call whose argument is another call on the same context (`text = ui::take_text{ &ui }`); an extern function declared under another namespace's capability. |
| `a7` | FreeType and HarfBuzz linked from `build.ctx` and called: a font file read by the program, a glyph rasterised, two strings shaped. |
| `a8` | Vulkan linked and called: the loader's version, an instance, the device list. |
| `a9` | Two namespaces binding the same C symbol, each under its own capability and with its own opaque type, in one program. |
| `a10` | A capability stored in a library struct and used by a `fn` value that gets only an opaque pointer to it. |
| `spv` | ZGF's eight shader files with the two edits of section 2.6: all compile to SPIR-V with `glslc` and still validate as OpenGL GLSL 4.10 with `glslangValidator`. |
| `ccheck` | A C program against the installed FreeType and HarfBuzz headers printing the struct offsets `a7` uses. |
