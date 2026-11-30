#!/usr/bin/env bash
# Polish and playability (stage 6): the game as a player meets it, start to finish.
#   - the valley in play has no art review props (the scene is tests/world/art_review.rec, art.sh's);
#   - places have names: the tour's HUD locations in order (valley, country, waystone, crossroads,
#     watchtower, Redbrook, mine, outpost);
#   - everyone answers: E on each person opens a dialogue; a prop opens none;
#   - the tour (polish_tour.script): twice headless with identical dumps; headless with its 8 shots
#     under the validation layer, its dump equal to the run without a renderer; windowed (not
#     validated: the layer disturbs timing) with its dump equal too, the quest done, and the frame
#     times of each `frames` segment within the limits view_stream.sh settled on for the road run.
# One `PASS name (numbers)` or `FAIL name (log)` per line; every check runs its known-bad control.
#   SLICE_EXE=engine/slice/out/polish/slice.exe SLICE_LOGS=engine/slice/out/polish/tests bash engine/slice/tests/world/polish.sh [--quick]
# --quick: no windowed runs. Shots: engine/slice/out/polish/tour/ (windowed), tour_headless/.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
exe="${SLICE_EXE:-engine/slice/out/polish/slice.exe}"
logs="${SLICE_LOGS:-engine/slice/out/tests}/polish"
src=engine/slice/tests/world
content=engine/slice/content
out=engine/slice/out/polish
quick=0; [ "${1:-}" = "--quick" ] && quick=1
mkdir -p "$logs" "$out/tour" "$out/tour_headless"
failed=0
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
validated() { grep -o "^validation: [0-9]* errors, [0-9]* warnings" "$1" | tail -1; }
validation_ok() { validated "$1" | grep -q "^validation: 0 errors, 0 warnings"; }

if ! SLICE_EXE="$exe" SLICE_LOGS="${SLICE_LOGS:-engine/slice/out/tests}" bash engine/slice/run.sh --headless --frames 1 > "$logs/build_run.log" 2> "$logs/build.log"; then
    if [ -f "$exe" ]; then echo "polish: the build failed ($logs/build.log): using the existing $exe"
    else fail "polish builds" "$logs/build.log"; exit 1; fi
fi

# ---- the valley has no review props: no art review placement (#9400..#94ff, art_*) in the game's
# content. Control: the review scene's own file is found by the same search.
review_in() { grep -rhE "^placement #94[0-9a-f]{2} art_" "$@" 2>/dev/null | wc -l; }
in_game=$(review_in "$content"); in_scene=$(review_in "$src/art_review.rec")
if [ "$in_game" = 0 ] && [ "$in_scene" -gt 0 ]; then
    pass "polish no review props" "0 art review placements in $content; control: $src/art_review.rec has $in_scene: FAIL"
else
    fail "polish no review props" "$in_game review placements in $content (control found $in_scene)"
fi

# ---- everyone answers: every placement of an npc definition but the sentinel (an orb, not a
# person) woken by a delta (the dormant ones), then for each: `near` it, E, a Talk row, Esc.
# Control: a crate and the well: E opens nothing (`expect talking` must fail).
placements() { cat "$content"/cells/*.rec | awk '/^placement /{n=$3} match($0,/def = @[a-z_0-9]+/){ if(n!=""){print n, substr($0,RSTART+7,RLENGTH-7); n=""} } /^[a-z]/ && !/^placement /{n=""}'; }
people=$(placements | awk '$2 ~ /^npc_/ && $2 != "npc_sentinel" { print $1 }')
npeople=$(echo "$people" | grep -c .)
{
    echo "header { schema = 2 runtime_ids = 0 }"
    cat "$content"/cells/*.rec | awk '/^placement /{ if ($0 ~ /dormant = true/) print "remove " $2 " dormant {}" }'
} > "$logs/everyone.delta"
{
    echo "step 30"
    # Route walkers slowed to a stroll first (`pace`): the courier runs at 4 m/s, past a player who stops to talk.
    for p in $people; do grep -qE "^placement #[0-9a-f]+ $p \{.*route = @" "$content"/cells/*.rec && printf 'pace %s 0.3\n' "$p"; printf 'near %s 3\nstep 30\nhold shift\ngoto %s 1.0 600\nface %s\npress e\nrelease shift\nstep 2\nexpect talking\nlog answered %s\npress esc\nstep 2\nexpect not_talking\n' "$p" "$p" "$p" "$p"; done
} > "$logs/everyone.script"
"$exe" --headless --state "$logs/everyone.delta" --script "$logs/everyone.script" > "$logs/everyone.log" 2>&1; e_exit=$?
answered=$(grep -c "answered" "$logs/everyone.log")
talks=$(grep -cE "^tick [0-9]+: talk #" "$logs/everyone.log")
ctl_ok=1
for prop in redbrook_crate_1 rb_well; do
    printf 'step 30\nnear %s 1.6\nstep 2\nface %s\nstep 1\npress e\nstep 2\nexpect talking\n' "$prop" "$prop" > "$logs/everyone_control_$prop.script"
    "$exe" --headless --script "$logs/everyone_control_$prop.script" > "$logs/everyone_control_$prop.log" 2>&1
    st=$?
    { [ $st = 1 ] && grep -q "expect failed: talking" "$logs/everyone_control_$prop.log"; } || ctl_ok=0
done
if [ $e_exit = 0 ] && [ "$answered" = "$npeople" ] && [ "$talks" -ge "$npeople" ] && [ $ctl_ok = 1 ]; then
    pass "polish everyone answers" "$npeople people, each opens a dialogue on E ($talks talk lines); control: E on a crate and on the well opens none: FAIL"
else
    fail "polish everyone answers" "$logs/everyone.log: exit $e_exit, $answered of $npeople answered; $(grep -m1 '^script ' "$logs/everyone.log"); control ok $ctl_ok"
fi

# ---- the tour headless, twice, without a renderer: identical dumps; the quest done; the HUD's
# places in order. Control: one tick more gives another dump.
tour="$src/polish_tour.script"
sed '/^shot_now /d' "$tour" > "$logs/tour_noshot.script"
{ cat "$logs/tour_noshot.script"; echo "step 1"; } > "$logs/tour_noshot_plus1.script"
"$exe" --headless --script "$logs/tour_noshot.script" --dump "$logs/tour_a.dump" > "$logs/tour_a.log" 2>&1; a_exit=$?
"$exe" --headless --script "$logs/tour_noshot.script" --dump "$logs/tour_b.dump" > "$logs/tour_b.log" 2>&1; b_exit=$?
"$exe" --headless --script "$logs/tour_noshot_plus1.script" --dump "$logs/tour_plus1.dump" > "$logs/tour_plus1.log" 2>&1
quest_done() { grep -q "quest #[0-9a-f]* lost_lantern stage 20 -> 30" "$1"; }
if [ $a_exit = 0 ] && [ $b_exit = 0 ] && quest_done "$logs/tour_a.log" && cmp -s "$logs/tour_a.dump" "$logs/tour_b.dump" && ! cmp -s "$logs/tour_a.dump" "$logs/tour_plus1.dump" \
    && ! grep -q "^view: models:" "$logs/tour_a.log"; then
    pass "polish tour headless twice" "$(grep -o 'time Day [0-9] [0-9:]*' "$logs/tour_a.log" | tail -1 | sed 's/time //') at the end, the quest done; $(wc -l < "$logs/tour_a.dump") dump lines of two runs identical; control: one tick more differs"
else
    fail "polish tour headless twice" "$logs/tour_a.log, tour_b.log: exits $a_exit $b_exit; $(grep -m1 '^script ' "$logs/tour_a.log")"
fi

# Places: the HUD's location changes, in order. Control: the same tour in a content copy without the
# road's Territories (content/volumes/road.rec) must fail its `expect location The Waystone`.
places() { grep -oE '^tick [0-9]+: location "[^"]*"' "$1" | sed -E 's/.*location "(.*)"/\1/' | paste -sd'>' | sed 's/>/ > /g'; }
want="The Valley > Warden's Outpost > The Valley > The Hill Country > The Waystone > The Hill Country > The Crossroads > The Hill Country > The Old Watchtower > The Hill Country > Redbrook > The Hill Country > The Old Watchtower > The Hill Country > The Crossroads > The Hill Country > The Waystone > The Hill Country > The Valley > Warden's Outpost > The Valley > The Old Mine > The Valley > Warden's Outpost"
got=$(places "$logs/tour_a.log")
noroad="$logs/content_noroad"
rm -rf "$noroad"; cp -r "$content" "$noroad"; rm -f "$noroad/volumes/road.rec"
"$exe" --headless --content "$noroad" --script "$logs/tour_noshot.script" > "$logs/tour_noroad.log" 2>&1; nr_exit=$?
if [ "$got" = "$want" ] && [ $nr_exit = 1 ] && grep -q "expect failed: location The Waystone" "$logs/tour_noroad.log"; then
    pass "polish places named" "$(echo "$got" | awk -F' > ' '{print NF}') changes: $got; control: without the road's Territories the waystone is $(grep -o 'actual [^)]*' "$logs/tour_noroad.log" | head -1): FAIL"
else
    fail "polish places named" "got: $got; control exit $nr_exit ($logs/tour_noroad.log)"
fi

# ---- the tour headless with its 8 shots, validated: the dump equals the run without a renderer.
sed "s#engine/slice/out/polish/tour/#$out/tour_headless/#" "$tour" > "$logs/tour_shots.script"
rm -f "$out"/tour_headless/*.png
ENGINE_VALIDATE=1 "$exe" --headless --script "$logs/tour_shots.script" --dump "$logs/tour_shots.dump" > "$logs/tour_shots.log" 2>&1; s_exit=$?
nshots=$(ls "$out"/tour_headless/*.png 2> /dev/null | wc -l)
if [ $s_exit = 0 ] && validation_ok "$logs/tour_shots.log" && [ "$nshots" = 8 ] && cmp -s "$logs/tour_a.dump" "$logs/tour_shots.dump"; then
    pass "polish tour shots validated" "$nshots shot_now pictures in $out/tour_headless; dump equals the run without a renderer; $(validated "$logs/tour_shots.log")"
else
    fail "polish tour shots validated" "$logs/tour_shots.log: exit $s_exit, $nshots shots, $(validated "$logs/tour_shots.log"); dumps $(cmp -s "$logs/tour_a.dump" "$logs/tour_shots.dump" && echo equal || echo differ)"
fi

[ $quick = 1 ] && { echo "polish: windowed runs skipped (--quick)"; exit $failed; }

# ---- the tour windowed at 1280x720, as played (not validated: the layer disturbs timing). Per
# `frames` segment: median, worst, frames over 1.5x the median. Limits (view_stream.sh's road run):
# worst at most 2x the median, at most 0.5 % of the segment's frames over 1.5x. A segment over them
# names its worst frame's parts from the frame trace (CPU ticks, the GPU's largest pass).
rm -f "$out"/tour/*.png
"$exe" --size 1280x720 --script "$tour" --dump "$logs/tour_window.dump" --frame-trace "$logs/tour_frames.csv" > "$logs/tour_window.log" 2>&1; w_exit=$?
segs=$(grep -oE "^frames [a-z_]+: frame time median [0-9.]+ ms, worst [0-9.]+ ms \([0-9.]+x the median\), [0-9]+ frames over 1.5x the median; trace frames [0-9]+\.\.[0-9]+" "$logs/tour_window.log")
nseg=$(echo "$segs" | grep -c .)
seg_ok=1; seg_list=""
worst_parts() {   # FRAME: its trace row's parts: ticks' CPU, the frame thread's build and draw_frame, the GPU's largest pass
    awk -v f="$1" 'NR == 1 { for (i = 2; i <= NF; i++) h[i - 1] = $i; next } $1 == f { best = ""; bv = -1; for (i = 1; i <= NF; i++) { if (h[i] ~ /^gpu_/ && $i != "-" && $i + 0 > bv) { bv = $i + 0; best = h[i] } if (h[i] == "build_ms") b = $i; if (h[i] == "draw_ms") d = $i } printf "frame %s: raw %s ms, %s ticks: CPU %s ms; build %s ms, draw_frame %s ms; largest GPU pass %s %.3f ms", f, $2, $4, $13, b, d, best, bv }' "$logs/tour_frames.csv"
}
while read -r line; do
    [ -n "$line" ] || continue
    name=$(echo "$line" | awk '{print $2}' | tr -d :)
    med=$(echo "$line" | awk '{print $6}'); worst=$(echo "$line" | awk '{print $9}'); over=$(echo "$line" | awk '{print $14}')
    first=$(echo "$line" | grep -oE "[0-9]+\.\.[0-9]+$" | cut -d. -f1); last=$(echo "$line" | grep -oE "[0-9]+$")
    n=$((last - first + 1))
    if awk -v m="$med" -v w="$worst" -v o="$over" -v n="$n" 'BEGIN { exit !(m > 0 && w <= 2 * m && o <= 0.005 * n) }'; then
        seg_list="$seg_list $name $n frames median $med worst $worst over $over;"
    else
        wf=$(grep -oE "^frames $name: [0-9]+ frames; raw [0-9.]+ ms mean, [0-9.]+ max \(frame [0-9]+\)" "$logs/tour_window.log" | grep -oE "frame [0-9]+\)" | grep -oE "[0-9]+")
        seg_list="$seg_list $name $n frames median $med worst $worst over $over OVER THE LIMIT [$(worst_parts "$wf")];"
        seg_ok=0
    fi
done <<< "$segs"
wplaces=$(places "$logs/tour_window.log")
nwin=$(ls "$out"/tour/*.png 2> /dev/null | wc -l)
if [ $w_exit = 0 ] && quest_done "$logs/tour_window.log" && [ "$nseg" = 6 ] && [ $seg_ok = 1 ] && [ "$wplaces" = "$want" ] && [ "$nwin" = 8 ] \
    && cmp -s "$logs/tour_a.dump" "$logs/tour_window.dump"; then
    pass "polish tour windowed" "1280x720, the quest done, places in order, $nwin shots in $out/tour, dump equals the headless run's; limits a segment: worst 2x the median, 0.5 % over 1.5x:$seg_list $(grep -o 'frame time median .*' "$logs/tour_window.log" | tail -1)"
else
    fail "polish tour windowed" "$logs/tour_window.log: exit $w_exit, $nseg segments, $nwin shots, dump $(cmp -s "$logs/tour_a.dump" "$logs/tour_window.dump" && echo equal || echo differs), places $( [ "$wplaces" = "$want" ] && echo 'in order' || echo "$wplaces");$seg_list $(grep -m1 '^script ' "$logs/tour_window.log")"
fi
# Control: the valley segment with the view's jobs on the frame thread (--view-inline) must break
# the same limits (view_stream.sh's control).
sed -n '1,/^frames end/p' "$tour" | sed '/^shot_now /d' > "$logs/tour_inline.script"
"$exe" --size 1280x720 --view-inline --script "$logs/tour_inline.script" > "$logs/tour_inline.log" 2>&1
cl=$(grep -oE "^frames valley: frame time median [0-9.]+ ms, worst [0-9.]+ ms \([0-9.]+x the median\), [0-9]+ frames over 1.5x the median; trace frames [0-9]+\.\.[0-9]+" "$logs/tour_inline.log" | tail -1)
cm=$(echo "$cl" | awk '{print $6}'); cw=$(echo "$cl" | awk '{print $9}'); co=$(echo "$cl" | awk '{print $14}')
cn=$(( $(echo "$cl" | grep -oE "[0-9]+$") - $(echo "$cl" | grep -oE "[0-9]+\.\.[0-9]+$" | cut -d. -f1) + 1 ))
if [ -n "$cl" ] && ! awk -v m="$cm" -v w="$cw" -v o="$co" -v n="$cn" 'BEGIN { exit !(m > 0 && w <= 2 * m && o <= 0.005 * n) }'; then
    pass "polish tour windowed control" "the valley segment with the view's jobs on the frame thread: median $cm ms, worst $cw ms, $co of $cn frames over 1.5x: FAIL"
else
    fail "polish tour windowed control" "$logs/tour_inline.log: ${cl:-no segment line} (must break the limits)"
fi
exit $failed
