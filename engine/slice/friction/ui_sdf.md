# Friction: distance-field text in ui/

Entries: **Area** · what happened · workaround · suggested real fix.

## 1. A union variant's field cannot have a default
- **Area:** ctxlang.
- **What happened:** `Cmd::text` needed one more field (`effect`). Struct fields take defaults and a literal ending in `..` keeps compiling; a union variant's do not (`a union variant's field can't have a default: only a struct's can`), so every place that builds a `Cmd::text` had to change, four of them in files other branches edit (`tree.ctx`, `emit.ctx`, `draw.ctx`).
- **Workaround:** each site names `effect = TextEffect{ .. }`.
- **Suggested real fix:** let variant fields declare defaults and variant literals take `..`, as structs do.

## 2. Adding a field breaks every literal that named all the others
- **Area:** ctxlang.
- **What happened:** `ui::GlyphBitmap`, `ui_stage::GlyphInstance`, `Cached` and `FaceSlot` gained defaulted trailing fields, but literals written without `..` (five in `ui/tests/fonts`, two in the stage) stopped compiling: "without `..` every field is named, defaults or not".
- **Workaround:** added `..` to each.
- **Suggested real fix:** none for the language (the rule is deliberate); a style note in `kotor/AGENTS.md`: write `..` in literals of structs that other packages own.

## 3. FreeType's SDF bitmap has 255 grays, not 256
- **Area:** FreeType, docs.
- **What happened:** the binding refuses a bitmap whose `num_grays` is not 256 (coverage's). FreeType's `sdf` renderer sets 255, so every field came back refused as `bad_bitmap` with a 0 by 0 bitmap; nothing in `ftdriver.h` or the render-mode docs says so.
- **Workaround:** a field accepts 255, coverage still 256 (`rasterize_glyph`).
- **Suggested real fix:** say it at `FT_RENDER_MODE_SDF` in FreeType's docs; here, the comment at the check says it.

## 4. A passing test's output is dropped, so measuring meant failing on purpose
- **Area:** ctxc test.
- **What happened:** the tolerances (field against coverage, ink edges, the shots' mean difference) had to be measured; a passing test's printed lines are thrown away and `--json` carries none of them, so each measurement was taken by setting the bound to -1, reading the failure's output, and setting it back.
- **Workaround:** as said.
- **Suggested real fix:** a runner option that prints every test's output (`ctxc test PATH --show-output`), or the output in `--json`'s test objects.

## 5. Backquotes and backslashes in an inline edit script
- **Area:** tools (the agent's shell).
- **What happened:** Python edit scripts passed inline to Git Bash (`python -c "..."`, heredocs) lost text: a comment's `` `under` `` became a command substitution, and `\n` inside a ctxlang string literal became a real newline in one pass, so a replacement silently wrote a broken file or failed to match.
- **Workaround:** edit scripts written to files in the scratchpad and run from there; small changes with the Edit tool.
- **Suggested real fix:** none in the repository; a habit: never inline an edit whose text holds backquotes or backslashes.
