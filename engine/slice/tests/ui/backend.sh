#!/usr/bin/env bash
# The UI pass (engine/render_vk/PIPELINE.md, UI pass): ui/'s staged draw list drawn by the engine's
# renderer (render::Frame.ui), proven by engine/trials/ui_demo against ui/'s OpenGL backend.
#   - gallery: each gallery page (Basic, Text, Windows, Data, Frames, Titles, Motion) at scale 1
#     and 1.5, dark and light, drawn by ui_demo against ui/samples/demo_gl's shot of the same page
#     (Titles: text in a distance-field face, the glyph shader's field branch); control: another
#     theme and another page fail;
#   - scene twice: ui_demo's scene shot twice is pixel-identical; control: one line moved differs;
#   - scene against GL: the scene (its distance-field text outlined, glowing, shadowed and turned
#     among it) against ui_demo/gl's picture of the same draw list (ui/gl), at scale 1 and 1.5;
#     controls: GL's picture with one line moved fails, and ui_demo's with the outlined text's
#     outline a logical unit wider (--variant 3) fails;
#   - revision skip: an unchanged draw list's fourth frame writes nothing; control: a list that
#     changes every frame writes every frame;
#   - validation: every ui_demo run above draws under the validation layer, 0 errors and 0
#     warnings; control: --fault ui_no_barrier (the atlas copy without its barrier) is reported;
#   - the game's UI pass: tests/ui/shots_end.script at 1920x1080 (from tests/state_start.delta,
#     beside Mara; nothing walks or streams far) and a 30-frame bench where it ends, under the
#     validation layer: 0 errors, 0 warnings; the bench's pass table has a `ui` column and no
#     `hud` column (the old HUD pass is gone: render_vk/PIPELINE.md, UI pass); control: --no-hud
#     times no `ui` pass;
#   - timing: the `ui` pass's GPU ms for the gallery at 1920x1080 and 2560x1440 (printed, no
#     limit); control: without Frame.ui no `ui` pass is timed.
# One `PASS name (numbers)` or `FAIL name (log)` per line; exits 1 when one failed.
#   SLICE_EXE=engine/slice/out/vk/slice.exe SLICE_LOGS=engine/slice/out/vk/tests bash engine/slice/tests/ui/backend.sh
# Shots and logs: $SLICE_LOGS/ui_backend/; the programs are built beside $SLICE_EXE (ui_backend/).
#
# Limits, measured (RTX 4090, NVIDIA 616.92):
#   gallery: 14 of the 28 pictures identical (Frames and Motion all 8), the others differ in 1 to 8
#     antialiased pixels by 1 level (Titles: 1 at scale 1, 4 at 1.5, its field text's edges). Every
#     one of them is the rasterizer: Vulkan's framebuffer is top row first and GL's bottom row
#     first, so the same triangles are interpolated mirrored; with the UI pass drawn upside down
#     (positive viewport, unflipped gl_FragCoord) and the picture flipped back, the first 16 were
#     identical. Limit: max 1 level, at most 0.001 % of pixels (7 at scale 1, 16 at 1.5).
#   scene against GL: 10 pixels at scale 1, each by 1 level (3 of them the turned field glyph's);
#     100 at 1.5, by 1 to 4 levels (71 along two rows of the glowing field text's glow, 15 of those
#     by 3 or 4: every pixel over 2 levels). All are the mirror's but 2 at 1.5, by 1 level, that
#     differ with the raster flipped too; drawn upside down and flipped back, no field text pixel
#     differs. The round-capped line where it crosses the rounded clip's
#     corner agrees since ui/shaders/canvas_shape.frag.glsl takes fwidth(d) before its clip
#     discards (before, GL's derivative there was undefined: 4 and 5 pixels differed by up to 54
#     levels, and the limits were max 64 and 0.005 % over 0). Limits: max 4; at most 0.001 % of
#     pixels over 2 levels (7 at scale 1, 16 at 1.5) and 0.007 % over 0 (52, 117). The controls: a
#     12.5-pixel line 6 pixels longer moves 0.011 % by up to 204; the outline a logical unit wider
#     0.118 % over 2 levels by up to 92.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
exe="${SLICE_EXE:-engine/slice/out/slice.exe}"
logs="${SLICE_LOGS:-engine/slice/out/tests}/ui_backend"
bin="$(dirname "$exe")/ui_backend"
mkdir -p "$logs" "$bin"
failed=0
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }
validation_ok() { validated "$1" | grep -q "^validation: 0 errors, 0 warnings"; }
# The numbers of an image_diff line: "mean M, max D, P%".
numbers() { echo "$1" | grep -o 'mean [0-9.]*, max [0-9]*, [0-9.]*%' | head -1; }

# ---- build: the shaders, the programs, the game.
build_ok=1
bash engine/shaders/build.sh > "$logs/shaders.log" 2>&1 || build_ok=0
kotor/tools/ctxc exe engine/trials/ui_demo -o "$bin/ui_demo.exe" > "$logs/build_ui_demo.log" 2>&1 || build_ok=0
kotor/tools/ctxc exe engine/trials/ui_demo/gl -o "$bin/ui_demo_gl.exe" > "$logs/build_ui_demo_gl.log" 2>&1 || build_ok=0
kotor/tools/ctxc exe ui/samples/demo_gl -o "$bin/demo_gl.exe" > "$logs/build_demo_gl.log" 2>&1 || build_ok=0
kotor/tools/ctxc exe engine/trials/image_diff -o "$bin/image_diff.exe" > "$logs/build_image_diff.log" 2>&1 || build_ok=0
if [ $build_ok = 0 ]; then fail "ui backend builds" "$logs/build_*.log, shaders.log"; exit 1; fi
if ! SLICE_EXE="$exe" SLICE_LOGS="${SLICE_LOGS:-engine/slice/out/tests}" bash engine/slice/run.sh --headless --frames 1 > "$logs/slice_build_run.log" 2> "$logs/slice_build.log"; then
    fail "ui backend builds the game" "$logs/slice_build.log"; exit 1
fi
ui_demo="$bin/ui_demo.exe"
diff_exe="$bin/image_diff.exe"

# Every ui_demo run that draws, with the validation layer; the logs whose count is not 0 / 0.
runs=0
unvalidated=""
run_ui_demo() {
    local log=$1
    shift
    runs=$((runs + 1))
    ENGINE_VALIDATE=1 "$ui_demo" --headless "$@" > "$log" 2>&1
    local st=$?
    validation_ok "$log" || unvalidated="$unvalidated $log"
    return $st
}

# ---- the gallery against demo_gl: 7 pages, 2 themes, 2 scales.
gallery_limits="--threshold 0 --max-mean 0.001 --max-diff 1 --max-over 0.001"
g_ok=1; g_n=0; g_same=0; g_worst=""
for page in Basic Text Windows Data Frames Titles Motion; do
    for theme in dark light; do
        for scale in 1 1.5; do
            n="${page}_${theme}_$scale"
            run_ui_demo "$logs/vk_$n.log" --page "$page" --theme "$theme" --scale "$scale" --shot "$logs/vk_$n.png" || { g_ok=0; echo "    ui_demo $n: $logs/vk_$n.log"; }
            "$bin/demo_gl.exe" --headless --page "$page" --theme "$theme" --scale "$scale" --shot "$logs/gl_$n.png" > "$logs/gl_$n.log" 2>&1 || { g_ok=0; echo "    demo_gl $n: $logs/gl_$n.log"; }
            line=$("$diff_exe" "$logs/vk_$n.png" "$logs/gl_$n.png" $gallery_limits 2>&1) || { g_ok=0; echo "    $n: $line"; }
            g_n=$((g_n + 1))
            echo "$line" | grep -q "max 0," && g_same=$((g_same + 1))
            echo "$line" | grep -q "max 0," || g_worst="$g_worst $n $(numbers "$line" | sed 's/mean [0-9.]*, //');"
        done
    done
done
ctl_theme=$("$diff_exe" "$logs/vk_Basic_dark_1.png" "$logs/gl_Basic_light_1.png" $gallery_limits 2>&1) && g_ok=0
ctl_page=$("$diff_exe" "$logs/vk_Basic_dark_1.png" "$logs/gl_Text_dark_1.png" $gallery_limits 2>&1) && g_ok=0
if [ $g_ok = 1 ] && [ $g_n = 28 ]; then
    pass "ui gallery against demo_gl" "$g_n pictures, $g_same identical; the others within max 1, 0.001 %:$g_worst control: another theme $(numbers "$ctl_theme"): FAIL, another page $(numbers "$ctl_page"): FAIL"
else
    fail "ui gallery against demo_gl" "$logs/vk_*.png against gl_*.png: limits $gallery_limits; control theme: $(numbers "$ctl_theme"), page: $(numbers "$ctl_page")"
fi

# ---- the scene twice: pixel-identical. Control: one line moved.
s_ok=1
run_ui_demo "$logs/scene_a.log" --page scene --shot "$logs/scene_a.png" || s_ok=0
run_ui_demo "$logs/scene_b.log" --page scene --shot "$logs/scene_b.png" || s_ok=0
run_ui_demo "$logs/scene_moved.log" --page scene --variant 1 --shot "$logs/scene_moved.png" || s_ok=0
twice=$("$diff_exe" "$logs/scene_a.png" "$logs/scene_b.png" 2>&1) || s_ok=0
moved=$("$diff_exe" "$logs/scene_a.png" "$logs/scene_moved.png" 2>&1) && s_ok=0
if [ $s_ok = 1 ]; then
    pass "ui scene twice" "two runs' shots: $(numbers "$twice"); control: one line moved $(numbers "$moved"): FAIL"
else
    fail "ui scene twice" "$logs/scene_a.log, scene_b.log: $twice; control: $moved"
fi

# ---- the scene against ui/gl's picture of the same list, at scale 1 and 1.5. Controls: GL's with
# one line moved; ui_demo's with the outlined field text's outline a logical unit wider.
scene_limits="--threshold 2 --max-mean 0.01 --max-diff 4 --max-over 0.001"
scene_noise="--threshold 0 --max-mean 0.01 --max-diff 4 --max-over 0.007"
c_ok=1; c_values=""
for scale in 1 1.5; do
    [ "$scale" = 1 ] && vk="$logs/scene_a.png" || { vk="$logs/scene_$scale.png"; run_ui_demo "$logs/scene_$scale.log" --page scene --scale "$scale" --shot "$vk" || c_ok=0; }
    "$bin/ui_demo_gl.exe" --scale "$scale" --shot "$logs/scene_gl_$scale.png" > "$logs/scene_gl_$scale.log" 2>&1 || c_ok=0
    line=$("$diff_exe" "$vk" "$logs/scene_gl_$scale.png" $scene_limits 2>&1) || { c_ok=0; echo "    scene $scale: $line"; }
    noise=$("$diff_exe" "$vk" "$logs/scene_gl_$scale.png" $scene_noise 2>&1) || { c_ok=0; echo "    scene $scale: $noise"; }
    c_values="$c_values scale $scale over 2 levels $(numbers "$line" | sed 's/mean [0-9.]*, //'), over 0 $(echo "$(numbers "$noise")" | grep -o '[0-9.]*%$');"
done
"$bin/ui_demo_gl.exe" --variant 1 --shot "$logs/scene_gl_moved.png" > "$logs/scene_gl_moved.log" 2>&1 || c_ok=0
c_ctl=$("$diff_exe" "$logs/scene_a.png" "$logs/scene_gl_moved.png" $scene_limits 2>&1) && c_ok=0
c_ctl_noise=$("$diff_exe" "$logs/scene_a.png" "$logs/scene_gl_moved.png" $scene_noise 2>&1) && c_ok=0
run_ui_demo "$logs/scene_outline.log" --page scene --variant 3 --shot "$logs/scene_outline.png" || c_ok=0
c_field=$("$diff_exe" "$logs/scene_outline.png" "$logs/scene_gl_1.png" $scene_limits 2>&1) && c_ok=0
if [ $c_ok = 1 ]; then
    pass "ui scene against GL" "max 4, at most 0.001 % of pixels over 2 levels and 0.007 % over 0:$c_values control: GL's with one line moved $(numbers "$c_ctl") over 2, $(numbers "$c_ctl_noise" | grep -o '[0-9.]*%$') over 0: FAIL; the outline a unit wider $(numbers "$c_field") over 2: FAIL"
else
    fail "ui scene against GL" "$logs/scene_*.png against scene_gl_*.png: limits $scene_limits; controls: $(numbers "$c_ctl"), outline $(numbers "$c_field")"
fi

# ---- uploads skipped while a slot holds the revision: the scene's 4th frame writes 0 bytes (each
# of the 2 frame slots filled once). Control: a list that changes every frame writes every frame.
bytes_of() { grep -o "[0-9]* bytes written" "$1" | grep -o "^[0-9]*"; }
run_ui_demo "$logs/skip.log" --page scene --frames 4; k_st=$?
run_ui_demo "$logs/skip_control.log" --page scene --frames 4 --variant 2; kc_st=$?
k_bytes=$(bytes_of "$logs/skip.log"); kc_bytes=$(bytes_of "$logs/skip_control.log")
if [ $k_st = 0 ] && [ $kc_st = 0 ] && [ "$k_bytes" = 0 ] && [ "${kc_bytes:-0}" -gt 0 ]; then
    pass "ui revision skip" "an unchanged list's 4th frame writes $k_bytes bytes; control: a list changing every frame writes $kc_bytes: FAIL"
else
    fail "ui revision skip" "$logs/skip.log: exit $k_st, $k_bytes bytes; control $logs/skip_control.log: exit $kc_st, $kc_bytes bytes"
fi

# ---- timing: the gallery's `ui` pass at 1920x1080 and 2560x1440, 200 frames (the first 8 left out).
# Control: drawn without Frame.ui, no `ui` pass is timed.
ms_of() { grep -o "ui pass [0-9.]* ms (mean of [0-9]* frames)" "$1"; }
t_ok=1; t_values=""
for size in 1920x1080 2560x1440; do
    run_ui_demo "$logs/times_$size.log" --size "$size" --frames 200 --times || t_ok=0
    m=$(ms_of "$logs/times_$size.log")
    echo "$m" | grep -q "mean of 0 frames" && t_ok=0
    [ -z "$m" ] && t_ok=0
    t_values="$t_values $size: $(echo "$m" | sed 's/ui pass //');"
done
run_ui_demo "$logs/times_no_ui.log" --size 1920x1080 --frames 40 --times --no-ui || t_ok=0
ms_of "$logs/times_no_ui.log" | grep -q "mean of 0 frames" || t_ok=0
if [ $t_ok = 1 ]; then
    pass "ui pass timed" "GPU time of the gallery's ui pass:$t_values no limit; control: without Frame.ui $(ms_of "$logs/times_no_ui.log" | sed 's/ui pass //'): no ui pass"
else
    fail "ui pass timed" "$logs/times_*.log"
fi

# ---- validation: every run above; control: the fault the layer must report.
ENGINE_VALIDATE=1 "$ui_demo" --headless --page scene --fault ui_no_barrier > "$logs/fault.log" 2>&1; f_st=$?
if [ -z "$unvalidated" ] && [ $f_st = 3 ] && ! validation_ok "$logs/fault.log"; then
    pass "ui validation" "$runs ui_demo runs under the validation layer, each 0 errors, 0 warnings; control: --fault ui_no_barrier $(validated "$logs/fault.log" | sed 's/validation: //'), exit $f_st: FAIL"
else
    fail "ui validation" "not 0 / 0:${unvalidated:- none}; control $logs/fault.log: exit $f_st, $(validated "$logs/fault.log")"
fi

# ---- the game's UI pass: shots_end.script's shots (into $logs/game_shots/) and a bench where it
# ends, validated; the pass table names `ui` and no `hud`. Control: --no-hud has no `ui` pass.
passes_of() { grep -o "^slice: GPU ms per pass at [0-9x]* over [0-9]* frames:.*" "$1" | tail -1; }
has_pass() { echo " $1 " | grep -q " $2 [0-9.]* "; }
game() {
    local log=$1
    shift
    mkdir -p "$logs/game_shots"
    sed -e "s#engine/slice/out/ui/shots/#$logs/game_shots/#" engine/slice/tests/ui/shots_end.script > "$log.script"
    ENGINE_VALIDATE=1 "$exe" --headless --size 1920x1080 --state engine/slice/tests/state_start.delta --script "$log.script" --bench 30 "$@" > "$log" 2>&1
}
game "$logs/game_ui.log"; u_st=$?
game "$logs/game_no_hud.log" --no-hud; n_st=$?
u_passes=$(passes_of "$logs/game_ui.log"); n_passes=$(passes_of "$logs/game_no_hud.log")
u_shots=$(grep -c "^tick [0-9]*: shot " "$logs/game_ui.log")
u_ms=$(echo " $u_passes " | grep -o " ui [0-9.]* " | sed 's/ ui \([0-9.]*\) /\1/')
if [ $u_st = 0 ] && [ $n_st = 0 ] && validation_ok "$logs/game_ui.log" && validation_ok "$logs/game_no_hud.log" && [ "$u_shots" = 3 ] \
    && has_pass "$u_passes" ui && ! has_pass "$u_passes" hud && [ -n "$n_passes" ] && ! has_pass "$n_passes" ui && ! has_pass "$n_passes" hud; then
    pass "ui game pass" "shots_end.script's $u_shots shots and a 30-frame bench at 1920x1080: $(validated "$logs/game_ui.log" | sed 's/validation: //'); the pass table has \`ui\` ($u_ms ms) and no \`hud\`; control: --no-hud $(validated "$logs/game_no_hud.log" | sed 's/validation: //'), no \`ui\` pass: FAIL"
else
    fail "ui game pass" "$logs/game_ui.log: exit $u_st, $(validated "$logs/game_ui.log"), $u_shots shots, passes: ${u_passes:-none}; control $logs/game_no_hud.log: exit $n_st, passes: ${n_passes:-none}"
fi

exit $failed
