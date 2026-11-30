#!/usr/bin/env bash
# The game's UI driven by widget path (engine/slice/README.md, Script commands: `ui press`, `ui list`,
# `expect ui*`; UI_STATUS.md step 6). Short headless runs from the spot (tests/state_start.delta,
# `near mara 2`), a few hundred ticks at most, no GPU but for the one shot line:
#   - the quest's end by path (drive_end.script); the quest's start by path (drive_start.script),
#     the same dump as the key; the inventory opened and closed by path (drive_inventory.script);
#   - `ui list` of the dialogue against golden/dialogue_list.txt (rectangles left out);
#   - overflow: every dialogue and inventory node inside the screen and its panel, its text whole,
#     at 1280x720, 1920x1080 and 2560x1440;
#   - determinism (two runs, and `ui press` against the key); no renderer made for a path-driven run;
#   - a hovered choice shot at 1920x1080 and 2560x1440, validated (engine/slice/out/ui/drive/);
#   - windowed (not with --quick): drive_end.script in a window at 1920x1080, its dump the headless one.
# One `PASS name (numbers)` or `FAIL name (log)` per line; every line runs its known-bad control.
#   SLICE_EXE=engine/slice/out/NAME/slice.exe SLICE_LOGS=engine/slice/out/NAME/tests bash engine/slice/tests/ui/drive.sh [--quick]
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
exe="${SLICE_EXE:-engine/slice/out/slice.exe}"
logs="${SLICE_LOGS:-engine/slice/out/tests}/ui_drive"
src=engine/slice/tests/ui
start=engine/slice/tests/state_start.delta
shots=engine/slice/out/ui/drive
quick=0; [ "${1:-}" = "--quick" ] && quick=1
mkdir -p "$logs" "$shots/1080" "$shots/1440"
failed=0
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }
validation_ok() { validated "$1" | grep -q "^validation: 0 errors, 0 warnings"; }
# run NAME ARGS...: the exe headless with ARGS, its log in $logs/NAME.log; its exit code.
run() { local name=$1; shift; "$exe" --headless "$@" > "$logs/$name.log" 2>&1; echo $?; }
# The first `script ...` line of a log (what failed), for a FAIL line.
why() { grep -m1 "^script " "$1" || echo "no script line"; }
# The `ui list` lines of a log as paths, roles, flags and texts: rectangles left out.
list_of() { sed -n 's/^tick [0-9]*: ui \([^ ]*\) \([a-z]*\) \[[-0-9 ]*\]/\1 \2/p' "$1"; }

if ! SLICE_EXE="$exe" SLICE_LOGS="${SLICE_LOGS:-engine/slice/out/tests}" bash engine/slice/run.sh --headless --frames 1 > "$logs/build_run.log" 2> "$logs/build.log"; then
    if [ -f "$exe" ]; then echo "drive: the build failed ($logs/build.log): using the existing $exe"
    else fail "ui drive builds" "$logs/build.log"; exit 1; fi
fi

# ---- the quest's end by path. Controls: a path that isn't shown fails naming it; a wrong text
# fails printing the actual one.
e=$(run end --state "$start" --script "$src/drive_end.script" --dump "$logs/end.rec")
pressed=$(grep -c "ui press dialogue/choice_1: choice 1" "$logs/end.log")
sed 's/^ui press dialogue\/choice_1$/ui press dialogue\/choice_7/' "$src/drive_end.script" > "$logs/end_missing.script"
c1=$(run end_missing --state "$start" --script "$logs/end_missing.script")
sed 's/^expect ui_text dialogue\/speaker Warden Mara$/expect ui_text dialogue\/speaker Warden Marta/' "$src/drive_end.script" > "$logs/end_text.script"
c2=$(run end_text --state "$start" --script "$logs/end_text.script")
if [ "$e" = 0 ] && [ "$pressed" = 1 ] && [ "$c1" = 1 ] && grep -q "ui dialogue/choice_7: no widget at this path is shown" "$logs/end_missing.log" \
    && [ "$c2" = 1 ] && grep -q 'expect failed: ui_text dialogue/speaker Warden Marta (actual "Warden Mara")' "$logs/end_text.log"; then
    pass "ui drive quest end by path" "speaker, line, 1 choice read; choice_1 pressed: stage 30, 5 coins, the toast by path; controls: choice_7 fails 'no widget at this path is shown', 'Warden Marta' fails with the actual 'Warden Mara': FAIL"
else
    fail "ui drive quest end by path" "$logs/end.log: exit $e, $(why "$logs/end.log"); controls exit $c1 $c2"
fi

# ---- the quest's start by path: the second offer pressed by path makes the dump `press 2` makes.
# Control: the first offer by path makes another.
s=$(run start --script "$src/drive_start.script" --dump "$logs/start.rec")
sed 's/^ui press dialogue\/choice_2$/press 2/' "$src/drive_start.script" > "$logs/start_key.script"
k=$(run start_key --script "$logs/start_key.script" --dump "$logs/start_key.rec")
sed 's/^ui press dialogue\/choice_2$/ui press dialogue\/choice_1/' "$src/drive_start.script" > "$logs/start_first.script"
f=$(run start_first --script "$logs/start_first.script" --dump "$logs/start_first.rec")
if [ "$s" = 0 ] && [ "$k" = 0 ] && [ "$f" = 0 ] && cmp -s "$logs/start.rec" "$logs/start_key.rec" && ! cmp -s "$logs/start.rec" "$logs/start_first.rec"; then
    pass "ui drive quest start by path" "3 offers read by path; choice_2 by path = press 2, dumps byte-identical ($(wc -l < "$logs/start.rec") lines); control: choice_1 gives another dump: FAIL"
else
    fail "ui drive quest start by path" "$logs/start.log: exits $s $k $f, $(why "$logs/start.log"); key dump equal: $(cmp -s "$logs/start.rec" "$logs/start_key.rec" && echo yes || echo no)"
fi

# ---- the inventory by path: opened by hud/hint/inventory, read, closed by inventory/close.
# Control: `expect ui inventory/title` while it is closed fails.
i=$(run inventory --state "$start" --script "$src/drive_inventory.script")
item=$(grep -c "ui text inventory/item_1: Mara's lantern" "$logs/inventory.log")
printf 'step 10\nexpect ui inventory/title\n' > "$logs/inventory_closed.script"
c=$(run inventory_closed --state "$start" --script "$logs/inventory_closed.script")
if [ "$i" = 0 ] && [ "$item" = 1 ] && [ "$c" = 1 ] && grep -q "expect failed: ui inventory/title (actual not shown)" "$logs/inventory_closed.log"; then
    pass "ui drive inventory by path" "opened by hud/hint/inventory, item_1 'Mara's lantern' read by ui text, closed by inventory/close; control: expect ui inventory/title while closed: FAIL"
else
    fail "ui drive inventory by path" "$logs/inventory.log: exit $i, $(why "$logs/inventory.log"); control exit $c"
fi

# ---- `ui list` of the dialogue against its golden (paths, roles, flags, texts). Control: the
# inventory's list against the same golden differs.
l=$(run list --state "$start" --script "$src/drive_list.script")
list_of "$logs/list.log" > "$logs/dialogue_list.txt"
list_of "$logs/inventory.log" > "$logs/inventory_list.txt"
# The golden as checked out (a Windows checkout may give it CRLF line ends), as LF.
tr -d '\r' < "$src/golden/dialogue_list.txt" > "$logs/golden_dialogue_list.txt"
if [ "$l" = 0 ] && [ -s "$logs/dialogue_list.txt" ] && cmp -s "$logs/dialogue_list.txt" "$logs/golden_dialogue_list.txt" \
    && [ -s "$logs/inventory_list.txt" ] && ! cmp -s "$logs/inventory_list.txt" "$logs/golden_dialogue_list.txt"; then
    pass "ui drive list golden" "$(wc -l < "$logs/dialogue_list.txt") nodes equal to golden/dialogue_list.txt; control: the inventory's $(wc -l < "$logs/inventory_list.txt") nodes against it: FAIL"
else
    fail "ui drive list golden" "$logs/list.log: exit $l; diff $logs/dialogue_list.txt $src/golden/dialogue_list.txt"
fi

# ---- overflow: every dialogue and inventory node inside the screen and its panel, its text whole,
# at three sizes. Controls: a narrow screen puts the inventory's close past its edge; a content
# copy with an over-long choice pushes the dialogue over the screen's top, and with an over-long
# item name cuts the inventory's line with dots.
ok=1; sizes=""
for size in 1280x720 1920x1080 2560x1440; do
    d=$(run "overflow_dialogue_$size" --size "$size" --state "$start" --script "$src/drive_overflow_dialogue.script")
    v=$(run "overflow_inventory_$size" --size "$size" --state "$start" --script "$src/drive_overflow_inventory.script")
    if [ "$d" = 0 ] && [ "$v" = 0 ]; then sizes="$sizes $size"; else ok=0; fi
done
long="$logs/content_long"
rm -rf "$long"; cp -r engine/slice/content "$long"
words="far too long a choice for any panel to hold"
choice=$(for n in $(seq 1 150); do printf '%s ' "$words"; done)
sed -i "s/text = \"Here. It's yours.\"/text = \"${choice}end.\"/" "$long/dialogue/mara.rec"
name=$(for n in $(seq 1 12); do printf 'very long '; done)
sed -i "s/title = \"Mara's lantern\"/title = \"Mara's ${name}lantern\"/" "$long/defs/entities.rec"
n1=$(run overflow_narrow --size 400x1080 --state "$start" --script "$src/drive_overflow_inventory.script")
n2=$(run overflow_long_choice --content "$long" --state "$start" --script "$src/drive_overflow_dialogue.script")
n3=$(run overflow_long_name --content "$long" --state "$start" --script "$src/drive_overflow_inventory.script")
if [ $ok = 1 ] && [ "$n1" = 1 ] && grep -q "expect failed: ui_inside inventory/close (actual .* is not inside the screen at 400x1080)" "$logs/overflow_narrow.log" \
    && [ "$n2" = 1 ] && grep -q "expect failed: ui_inside dialogue/.* is not inside the screen" "$logs/overflow_long_choice.log" \
    && [ "$n3" = 1 ] && grep -q "expect failed: ui_fits inventory/item_1 (actual cut short with dots" "$logs/overflow_long_name.log"; then
    pass "ui drive overflow" "3 dialogue and 3 inventory nodes inside and whole at$sizes; controls: 400x1080 puts inventory/close off the screen, a $(echo -n "$choice" | wc -c)-byte choice pushes the dialogue off the top, a long item name gets dots: FAIL"
else
    fail "ui drive overflow" "sizes passed:$sizes; controls exit $n1 $n2 $n3: $(why "$logs/overflow_narrow.log"); $(why "$logs/overflow_long_choice.log"); $(why "$logs/overflow_long_name.log")"
fi

# ---- determinism: the quest's end by path twice, byte-identical; and with `press 1` for the
# `ui press`, the same again (the UI makes the key's input). Control: one tick more differs.
e2=$(run end_again --state "$start" --script "$src/drive_end.script" --dump "$logs/end_again.rec")
sed 's/^ui press dialogue\/choice_1$/press 1/' "$src/drive_end.script" > "$logs/end_key.script"
k=$(run end_key --state "$start" --script "$logs/end_key.script" --dump "$logs/end_key.rec")
{ cat "$src/drive_end.script"; echo "step 1"; } > "$logs/end_longer.script"
m=$(run end_longer --state "$start" --script "$logs/end_longer.script" --dump "$logs/end_longer.rec")
if [ "$e2" = 0 ] && [ "$k" = 0 ] && [ "$m" = 0 ] && cmp -s "$logs/end.rec" "$logs/end_again.rec" && cmp -s "$logs/end.rec" "$logs/end_key.rec" \
    && ! cmp -s "$logs/end.rec" "$logs/end_longer.rec"; then
    pass "ui drive determinism" "two runs byte-identical ($(wc -l < "$logs/end.rec") lines), equal to press 1's; control: one tick more differs: FAIL"
else
    fail "ui drive determinism" "exits $e2 $k $m; again equal $(cmp -s "$logs/end.rec" "$logs/end_again.rec" && echo yes || echo no), key equal $(cmp -s "$logs/end.rec" "$logs/end_key.rec" && echo yes || echo no)"
fi

# ---- the shots: a hovered choice beside the same dialogue unhovered, settled, validated, at
# 1920x1080 and 2560x1440. Control: the two pictures differ (a hover nobody sees fails).
ok=1; detail=""
for size in 1920x1080 2560x1440; do
    dir="$shots/${size#*x}"
    sed "s|OUT|$dir|" "$src/drive_hover.script" > "$logs/hover_$size.script"
    h=$(export ENGINE_VALIDATE=1; run "hover_$size" --size "$size" --state "$start" --script "$logs/hover_$size.script")
    if [ "$h" = 0 ] && validation_ok "$logs/hover_$size.log" && [ -s "$dir/dialogue_hover.png" ] && ! cmp -s "$dir/dialogue.png" "$dir/dialogue_hover.png"; then
        detail="$detail $size: $(validated "$logs/hover_$size.log");"
    else
        ok=0; detail="$detail $size: exit $h, $(validated "$logs/hover_$size.log"), $(why "$logs/hover_$size.log");"
    fi
done
if [ $ok = 1 ]; then
    pass "ui drive hover shots" "$shots/{1080,1440}/dialogue_hover.png;$detail control: hovered and unhovered pictures differ"
else
    fail "ui drive hover shots" "$detail"
fi

# ---- no renderer for a path-driven run: the quest's end's log has no `view: models:` line.
# Control: the shot run's log has it.
if ! grep -q "^view: models:" "$logs/end.log" && grep -q "^view: models:" "$logs/hover_1920x1080.log"; then
    pass "ui drive headless without a GPU" "$logs/end.log has no view: models: line; control: the shot run's has one"
else
    fail "ui drive headless without a GPU" "$logs/end.log: $(grep -c '^view: models:' "$logs/end.log") view lines; shot run: $(grep -c '^view: models:' "$logs/hover_1920x1080.log")"
fi

# ---- windowed: the quest's end by path in a window at 1920x1080 (the window's size and motion),
# its dump the headless one. Control: the quest's start's dump differs from it.
if [ $quick = 0 ]; then
    "$exe" --size 1920x1080 --state "$start" --script "$src/drive_end.script" --dump "$logs/end_window.rec" > "$logs/end_window.log" 2>&1; w=$?
    if [ $w = 0 ] && cmp -s "$logs/end.rec" "$logs/end_window.rec" && ! cmp -s "$logs/end_window.rec" "$logs/start.rec"; then
        pass "ui drive windowed" "$(grep -m1 -o '^slice: [0-9]* frames in [0-9.]* s' "$logs/end_window.log"); dump equal to headless; control: the start's dump differs: FAIL"
    else
        fail "ui drive windowed" "$logs/end_window.log: exit $w, $(why "$logs/end_window.log"); equal $(cmp -s "$logs/end.rec" "$logs/end_window.rec" && echo yes || echo no)"
    fi
fi

exit $failed
