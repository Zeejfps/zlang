#!/usr/bin/env bash
# Simulation levels and activation (engine/slice/game/levels.ctx, actors.ctx, sight.ctx; PLAN.md,
# Simulation levels, Activation; WORLD_DESIGN.md, Simulation levels). One `PASS name (numbers)` or
# `FAIL name (log)` per line; exits non-zero when a line failed. Every check also runs on a
# known-bad input that must fail (PLAN.md, Testing).
#   bash engine/slice/tests/world/levels.sh
# SLICE_EXE: the game (default engine/slice/out/levels/slice.exe, built by run.sh); SLICE_LOGS:
# logs, dumps and generated content go to $SLICE_LOGS/levels (default engine/slice/out/levels/tests).
# Headless but for the frames line (a window, validated) and the shots line (a renderer, validated).
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
# The validation layer (msys2's) for the lines that draw.
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
exe="${SLICE_EXE:-engine/slice/out/levels/slice.exe}"
logs="${SLICE_LOGS:-engine/slice/out/levels/tests}/levels"
mkdir -p "$logs" engine/slice/out/levels
tests=engine/slice/tests/world
failed=0
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
first_error() { grep -m1 "^script \|error\|panic" "$1" | cut -c1-160; }

if ! SLICE_EXE="$exe" bash engine/slice/run.sh --headless --frames 0 > "$logs/build.log" 2>&1; then
    fail "levels build" "$logs/build.log"
    exit 1
fi

# ---- an NPC through all the levels and back: the hermit by the watchtower as the player walks
# the road from the crossroads and back (tests/world/levels_walk.script), the zoom at 290 m, the
# pacing across the full threshold. Each change at its threshold (up 200, 80, 30 m; down 40, 100,
# 240 m), within the 0.13 m a run covers in a tick. Control: margin 0 (up and down at the same
# distance) flip-flops while pacing and fails `expect changes 1`.
walk=$tests/levels_walk.script
"$exe" --headless --script "$walk" --dump "$logs/walk.dump" > "$logs/walk.log" 2>&1
walk_rc=$?
# Each watched change: "from to distance"; the zoom's two are at 289 m.
grep "watched hermit" "$logs/walk.log" | sed 's/.*watched hermit \([a-z_]*\) -> \([a-z_]*\) at \([0-9.]*\) m.*/\1 \2 \3/' > "$logs/walk_changes.txt"
off=$(awk '
    $1=="data_low" && $2=="data_high" && $3 < 280 { t=200 }
    $1=="data_high" && $2=="coarse" { t=80 } $1=="coarse" && $2=="full" { t=30 }
    $1=="full" && $2=="coarse" { t=40 } $1=="coarse" && $2=="data_high" { t=100 }
    $1=="data_high" && $2=="data_low" && $3 < 280 { t=240 }
    { if (t > 0) { d = $3 - t; if (d < 0) d = -d; if (d > m) m = d; n++ } t = 0 }
    END { printf "%d %.2f", n, m }' "$logs/walk_changes.txt")
at_thresholds=$(echo "$off" | awk '{print $1}')
worst_off=$(echo "$off" | awk '{print $2}')
zoom_up=$(awk '$1=="data_low" && $2=="data_high" && $3 > 280' "$logs/walk_changes.txt" | wc -l)
sed 's/^teleport 3 2 36 2 ground$/levels margin 0\nteleport 3 2 36 2 ground/' "$walk" > "$logs/walk_margin0.script"
"$exe" --headless --script "$logs/walk_margin0.script" > "$logs/walk_margin0.log" 2>&1
m0_rc=$?
m0_changes=$(grep "expect failed: changes 1" "$logs/walk_margin0.log" | grep -o "actual [0-9]*" | awk '{print $2}')
if [ $walk_rc = 0 ] && [ "$at_thresholds" = 6 ] && awk -v w="$worst_off" 'BEGIN { exit !(w <= 0.6) }' && [ "$zoom_up" = 1 ] \
    && [ $m0_rc != 0 ] && [ -n "$m0_changes" ] && [ "$m0_changes" -gt 1 ]; then
    pass "levels walk" "data_low -> data_high -> coarse -> full and back: $(awk '{printf "%s%s->%s %.2f m", (NR>1?", ":""), $1, $2, $3}' "$logs/walk_changes.txt"); 6 changes at their thresholds within $worst_off m; the zoom x4 raised it at 289 m and only then; pacing 26 to 34 m five times: 1 change; control: margin 0 flip-flops ($m0_changes changes while pacing) and fails"
else
    fail "levels walk" "$logs/walk.log ($(first_error "$logs/walk.log")), walk_margin0.log: rc $walk_rc, $at_thresholds at thresholds within $worst_off, zoom $zoom_up, control rc $m0_rc changes ${m0_changes:-none}"
fi

# ---- visible means hittable: the walk's sight at 139 m hit the hermit's proxy (Data high); 4
# degrees aside, nothing. Control: proxies off, the same sight misses it and the expect fails.
hit=$(grep -m1 "sight: #3052 hermit (data_high, its hit proxy)" "$logs/walk.log" | sed 's/^tick [0-9]*: //')
aside=$(grep "sight:" "$logs/walk.log" | sed -n 2p | sed 's/^tick [0-9]*: //')
sed 's/^face hermit$/levels proxies off\nface hermit/' "$walk" | awk '/expect sight hermit/ && !d {print; d=1; exit} {print}' > "$logs/walk_noproxy.script"
"$exe" --headless --script "$logs/walk_noproxy.script" > "$logs/walk_noproxy.log" 2>&1
np_rc=$?
if [ $walk_rc = 0 ] && [ -n "$hit" ] && echo "$aside" | grep -q "nothing\|ground or scenery" && [ $np_rc != 0 ] && grep -q "expect failed: sight hermit" "$logs/walk_noproxy.log"; then
    pass "levels hittable" "$hit; 4 degrees aside: ${aside#sight: }; control: proxies off, $(grep -m1 "expect failed: sight" "$logs/walk_noproxy.log" | sed 's/.*expect failed: //')"
else
    fail "levels hittable" "$logs/walk.log, walk_noproxy.log: hit '$hit' aside '$aside' control rc $np_rc"
fi

# ---- bodies follow levels: the walk's `expect bodies_match` at each stage (moving bodies = full
# and coarse dynamic and kinematic entities), and promoted walkers on the ground: the carter and
# the ranger, Data low with the coarse terrain's z, promoted beside the player (tests/world/
# levels_promote.script) within 2 cm of physics' ground. Control: snap off, the error is larger.
prom=$tests/levels_promote.script
"$exe" --headless --script "$prom" > "$logs/promote.log" 2>&1
pr_rc=$?
sed 's/^levels mark$/levels mark\nlevels snap off/' "$prom" > "$logs/promote_nosnap.script"
"$exe" --headless --script "$logs/promote_nosnap.script" > "$logs/promote_nosnap.log" 2>&1
pn_rc=$?
matches=$(grep -c "^expect bodies_match" "$walk")
if [ $pr_rc = 0 ] && [ $walk_rc = 0 ] && [ $pn_rc != 0 ] && grep -q "expect failed: promoted_ground" "$logs/promote_nosnap.log"; then
    pass "levels bodies" "bodies = full and coarse actors at all $matches stages of the walk; $(grep "levels:" "$logs/promote.log" | tail -1 | grep -o "[0-9]* promoted walkers, worst feet [0-9.]* m off the ground"); control: snap off, $(grep -m1 "expect failed: promoted_ground" "$logs/promote_nosnap.log" | grep -o "actual [0-9.]*") m"
else
    fail "levels bodies" "$logs/promote.log ($(first_error "$logs/promote.log")), promote_nosnap.log: rc $pr_rc $pn_rc"
fi

# ---- the ring rule: every actor forced to full gets a body only inside the physics ring (the
# 3 x 3 cells around the Origin row); outside it the rule keeps them at data_high, and the bodies
# match. Control: the rule off, the sync meets a full actor outside the ring and the run fails.
printf 'step 2\nlevels force full\nstep 2\nlevels\nexpect bodies_match\n' > "$logs/ring.script"
"$exe" --headless --script "$logs/ring.script" > "$logs/ring.log" 2>&1
rg_rc=$?
sed 's/^levels force full$/levels ring off\nlevels force full/' "$logs/ring.script" > "$logs/ring_off.script"
"$exe" --headless --script "$logs/ring_off.script" > "$logs/ring_off.log" 2>&1
ro_rc=$?
if [ $rg_rc = 0 ] && [ $ro_rc != 0 ] && grep -q "level_outside_ring" "$logs/ring_off.log"; then
    pass "levels ring" "forced full: $(grep "levels:" "$logs/ring.log" | grep -o "full [0-9]* coarse [0-9]* data_high [0-9]* data_low [0-9]*; moving bodies [0-9]*"), the rest held at data_high outside the ring; control: the rule off, $(grep -o "level_outside_ring{[^}]*}" "$logs/ring_off.log" | head -1)"
else
    fail "levels ring" "$logs/ring.log ($(first_error "$logs/ring.log")), ring_off.log: rc $rg_rc $ro_rc"
fi

# ---- pins: Mara at data_high or better at the world's corners; a talk holds her Full 120 m away
# and she drops when it ends (tests/world/levels_pins.script). Controls: unpinned, she drops to
# data_low; without the talk, the teleport drops her to data_high.
pins=$tests/levels_pins.script
"$exe" --headless --script "$pins" > "$logs/pins.log" 2>&1
pi_rc=$?
sed 's/^watch mara$/unpin mara\nwatch mara/' "$pins" > "$logs/pins_unpinned.script"
"$exe" --headless --script "$logs/pins_unpinned.script" > "$logs/pins_unpinned.log" 2>&1
pu_rc=$?
sed '/^press e$/d; /^expect talking$/d; /^step 2$/{n;/^expect level mara full$/d}' "$pins" | sed '/^press esc$/,$d' > "$logs/pins_notalk.script"
"$exe" --headless --script "$logs/pins_notalk.script" > "$logs/pins_notalk.log" 2>&1
pt_rc=$?
if [ $pi_rc = 0 ] && [ $pu_rc != 0 ] && grep -q "expect failed: lowest data_high (actual data_low)" "$logs/pins_unpinned.log" \
    && [ $pt_rc != 0 ] && grep -q "expect failed: level mara full (actual data_high)" "$logs/pins_notalk.log"; then
    pass "levels pins" "$(grep -c "watched mara" "$logs/pins.log") changes of Mara's: $(grep "watched mara" "$logs/pins.log" | sed 's/.*watched mara //; s/ from the eye//' | paste -sd ';' | sed 's/;/; /g'); controls: unpinned she drops to data_low, without the talk the teleport drops her to data_high"
else
    fail "levels pins" "$logs/pins.log ($(first_error "$logs/pins.log")), pins_unpinned.log, pins_notalk.log: rc $pi_rc $pu_rc $pt_rc"
fi

# ---- rate independence: the ranger's minute on its ring at Full (the player 6 to 26 m away),
# Data high (150 m) and Data low (the outpost, 500 m): where the route puts it after 3600 ticks
# (tests/world/levels_rate.script), and at Full its body's Transform. Tolerance 1 cm. Control: the
# Data-low run one tick longer is 2.3 cm off and the comparison sees it.
for v in "full:teleport 3 2 60 14 ground" "data_high:teleport 2 2 38 30 ground" "data_low:step 1" "late:step 2"; do
    n=${v%%:*}
    sed "s/^PLACE\$/${v#*:}/" "$tests/levels_rate.script" > "$logs/rate_$n.script"
    "$exe" --headless --script "$logs/rate_$n.script" > "$logs/rate_$n.log" 2>&1 || echo "rc $n" >> "$logs/rate_failures.txt"
done
rate_pos() { grep "actor #3051 ranger" "$logs/rate_$1.log" | sed 's/.*now at (\([-0-9]*\), \([-0-9]*\), \([0-9.]*\), \([0-9.]*\)).*/\1 \2 \3 \4/'; }
rate_level() { grep "actor #3051 ranger" "$logs/rate_$1.log" | sed 's/.*ranger: \([a-z_]*\) .*/\1/'; }
body_pos() { grep "actor #3051 ranger" "$logs/rate_$1.log" | sed 's/.*ranger: [a-z_]* at (\([-0-9]*\), \([-0-9]*\), \([0-9.]*\), \([0-9.]*\), .*/\1 \2 \3 \4/'; }
gap() { echo "$1 $2" | awk '{dx = ($1 - $5) * 128 + $3 - $7; dy = ($2 - $6) * 128 + $4 - $8; printf "%.5f", sqrt(dx * dx + dy * dy)}'; }
g_high=$(gap "$(rate_pos full)" "$(rate_pos data_high)")
g_low=$(gap "$(rate_pos full)" "$(rate_pos data_low)")
g_body=$(gap "$(rate_pos full)" "$(body_pos full)")
g_late=$(gap "$(rate_pos full)" "$(rate_pos late)")
levels_seen="$(rate_level full) $(rate_level data_high) $(rate_level data_low)"
if [ ! -f "$logs/rate_failures.txt" ] && [ "$levels_seen" = "full data_high data_low" ] \
    && awk -v a="$g_high" -v b="$g_low" -v c="$g_body" -v d="$g_late" 'BEGIN { exit !(a < 0.01 && b < 0.01 && c < 0.01 && d > 0.01) }'; then
    pass "levels rate independence" "the ranger after 3600 ticks: Data high $g_high m and Data low $g_low m from where Full's route put it, Full's body $g_body m from its route (tolerance 0.01 m); control: one tick later is $g_late m off"
else
    fail "levels rate independence" "$logs/rate_*.log: levels '$levels_seen', gaps $g_high $g_low $g_body, late $g_late"
fi
rm -f "$logs/rate_failures.txt"

# ---- wake triggers, each kind at its tick and once (tests/world/levels_wakes.script): time
# (tick 120), quest stage (Mara's quest), entity events (arrived, woken, picked up), a Trigger
# volume, a discovered location. Control: a wake on a quest stage that never comes never wakes.
"$exe" --headless --script "$tests/levels_wakes.script" > "$logs/wakes.log" 2>&1
wk_rc=$?
tick_of() { grep -m1 "$1" "$logs/wakes.log" | sed 's/^tick \([0-9]*\):.*/\1/'; }
woke_at() { tick_of "woke #[0-9a-f]* $1\$"; }
woke_count() { grep -c "woke #[0-9a-f]* $1\$" "$logs/wakes.log"; }
wk_ok=1
check_wake() {   # NAME TICK-WANTED WHAT
    local got; got=$(woke_at "$1")
    if [ -z "$got" ] || [ "$got" != "$2" ] || [ "$(woke_count "$1")" != 1 ]; then wk_ok=0; echo "    $1 woke at '${got}' (wanted $2: $3), $(woke_count "$1") times"; fi
    wk_list="$wk_list${wk_list:+, }$1 at $got ($3)"
}
wk_list=""
check_wake night_watch 120 "minute 2"
check_wake courier "$(tick_of "quest #1501 lost_lantern stage 0 -> 10")" "the quest's stage 10"
check_wake redbrook_guard "$(tick_of "arrived #[0-9a-f]* courier")" "the courier arrived"
check_wake waystone_keeper "$(tick_of "entered trigger #[0-9a-f]* waystone_trigger")" "the waystone's trigger"
check_wake crossroads_trader "$(tick_of "discovered #[0-9a-f]* landmark_crossroads")" "the crossroads discovered"
check_wake mine_echo "$(tick_of "woke #[0-9a-f]* sentinel\$")" "the sentinel woke"
check_wake outpost_helper "$(tick_of "picked up #[0-9a-f]* lantern")" "the lantern picked up"
never=$(woke_count never_wakes)
if [ $wk_rc = 0 ] && [ $wk_ok = 1 ] && [ "$never" = 0 ] && grep -q "^expect dormant never_wakes" "$tests/levels_wakes.script"; then
    pass "levels wakes" "$wk_list; each once; control: the wake on stage 99 never held ($(tail -1 "$logs/wakes.log" | sed 's/^tick \([0-9]*\):.*/\1/') ticks)"
else
    fail "levels wakes" "$logs/wakes.log ($(first_error "$logs/wakes.log")): rc $wk_rc, never woke $never"
fi

# ---- generated content: the game's records and one more file (copied into $logs/content_*)
make_content() {   # NAME: a copy of the content directory, records go to $logs/content_NAME/scale.rec
    rm -rf "$logs/content_$1"
    cp -r engine/slice/content "$logs/content_$1"
    echo "$logs/content_$1/scale.rec"
}
# Routes: one 20 m square loop in the middle of each world cell, #6000 + cell index.
write_routes() {
    for cy in $(seq -8 7); do for cx in $(seq -8 7); do
        k=$(( (cy + 8) * 16 + cx + 8 ))
        printf 'route #%x scale_route_%d { points = [ (%d, %d, 54.0, 54.0, 0.0), (%d, %d, 74.0, 54.0, 0.0), (%d, %d, 74.0, 74.0, 0.0), (%d, %d, 54.0, 74.0, 0.0) ] loop = true }\n' \
            $((0x6000 + k)) $k $cx $cy $cx $cy $cx $cy $cx $cy
    done; done
}

# ---- dormant at scale: 500 dormant walkers on Redbrook's cells' routes, each with a wake that
# doesn't hold in the run (a quest stage that never comes, or day 3): their rows identical over
# 10 000 ticks, and what they cost a tick (react's wake pass) against the same world without them.
# Control: the same 500 awake (no Dormant) walk, and the dumps differ.
f=$(make_content dormant)
write_routes > "$f"
for i in $(seq 0 499); do
    cx=$(( 4 + i % 3 )); cy=$(( 4 + (i / 3) % 3 )); k=$(( (cy + 8) * 16 + cx + 8 ))
    printf 'placement #%x scale_d_%d { def = @npc_local pos = (%d, %d, 54.0, 54.0, 0.0) route = @scale_route_%d start = %d.0 dormant = true }\n' $((0x4000 + i)) $i $cx $cy $k $(( i % 80 ))
    if [ $((i % 2)) = 0 ]; then
        printf 'wake #%x scale_wake_%d { target = @scale_d_%d quest = @lost_lantern stage = 99 }\n' $((0x6200 + i)) $i $i
    else
        printf 'wake #%x scale_wake_%d { target = @scale_d_%d at = { day = 3 } }\n' $((0x6200 + i)) $i $i
    fi
done >> "$f"
g=$(make_content awake)
sed 's/ dormant = true }/ }/' "$f" > "$g"
cat > "$logs/dormant.script" <<'EOF'
step 10
dump DUMP_A
levels mark
step 10000
levels
dump DUMP_B
EOF
dormant_run() {   # NAME CONTENT
    sed "s#DUMP_A#$logs/dormant_$1_a.dump#; s#DUMP_B#$logs/dormant_$1_b.dump#" "$logs/dormant.script" > "$logs/dormant_$1.script"
    "$exe" --headless --content "$2" --script "$logs/dormant_$1.script" > "$logs/dormant_$1.log" 2>&1
}
# A dump's records of the scale walkers (IDs #4000..#41f3), each block whole.
scale_rows() { awk '/^set #4[01][0-9a-f][0-9a-f] / {on=1} /^set / && !/^set #4[01][0-9a-f][0-9a-f] / {on=0} on' "$1"; }
dormant_run dormant "$logs/content_dormant"; dd_rc=$?
dormant_run awake "$logs/content_awake"; da_rc=$?
dormant_run none engine/slice/content; dn_rc=$?
scale_rows "$logs/dormant_dormant_a.dump" > "$logs/dormant_rows_a.txt"
scale_rows "$logs/dormant_dormant_b.dump" > "$logs/dormant_rows_b.txt"
scale_rows "$logs/dormant_awake_a.dump" > "$logs/awake_rows_a.txt"
scale_rows "$logs/dormant_awake_b.dump" > "$logs/awake_rows_b.txt"
react() { grep "levels:" "$logs/dormant_$1.log" | tail -1 | grep -o "react [0-9.]* us" | awk '{print $2}'; }
rows=$(grep -c "^set" "$logs/dormant_rows_a.txt")
if [ $dd_rc = 0 ] && [ $da_rc = 0 ] && [ $dn_rc = 0 ] && [ "$rows" -ge 1500 ] && cmp -s "$logs/dormant_rows_a.txt" "$logs/dormant_rows_b.txt" \
    && ! cmp -s "$logs/awake_rows_a.txt" "$logs/awake_rows_b.txt"; then
    pass "levels dormant at scale" "500 dormant walkers with wakes: their $rows rows identical over 10 000 ticks; react $(react dormant) us a tick with them, $(react none) us without; control: awake, $(diff "$logs/awake_rows_a.txt" "$logs/awake_rows_b.txt" | grep -c '^<') of their row lines changed"
else
    fail "levels dormant at scale" "$logs/dormant_*.log: rc $dd_rc $da_rc $dn_rc, rows $rows"
fi

# ---- relevance at scale: 5 000 walkers over the whole world (about 20 a cell on each cell's
# route), the player running the road from the outpost to the waystone: the pick's mean and
# worst time a tick. Control: the same run with every pass a full one (`levels force data_low`
# turns the far cells' skip off) costs more: the skip is what the measurement sees.
f=$(make_content crowd)
write_routes > "$f"
for i in $(seq 0 4999); do
    c=$(( i % 256 )); cx=$(( c % 16 - 8 )); cy=$(( c / 16 - 8 ))
    printf 'placement #%x scale_w_%d { def = @npc_local pos = (%d, %d, 54.0, 54.0, 0.0) route = @scale_route_%d start = %d.0 }\n' $((0x4000 + i)) $i $cx $cy $c $(( (i / 256) * 4 ))
done >> "$f"
cat > "$logs/crowd.script" <<'EOF'
step 2
levels mark
hold shift
goto_pos 0 0 57.5 32 2 2000
goto_pos 0 0 74 44 2 2000
goto_pos 0 0 92 58 2 2000
goto_pos 0 0 110 70 2 2000
goto_pos 1 0 0 78 2 2000
goto_pos 1 0 22 82 2 2000
release shift
levels
expect bodies_match
EOF
"$exe" --headless --content "$logs/content_crowd" --script "$logs/crowd.script" > "$logs/crowd.log" 2>&1
cr_rc=$?
sed 's/^levels mark$/levels force data_low\nlevels mark/' "$logs/crowd.script" | sed '/^expect bodies_match$/d' > "$logs/crowd_full_pass.script"
"$exe" --headless --content "$logs/content_crowd" --script "$logs/crowd_full_pass.script" > "$logs/crowd_full_pass.log" 2>&1
cf_rc=$?
cr=$(grep "levels:" "$logs/crowd.log" | tail -1)
cf=$(grep "levels:" "$logs/crowd_full_pass.log" | tail -1)
pick() { echo "$1" | grep -o "pick [0-9.]* us" | awk '{print $2}'; }
actors=$(echo "$cr" | grep -o "full [0-9]* coarse [0-9]* data_high [0-9]* data_low [0-9]*" | awk '{print $2 + $4 + $6 + $8}')
if [ $cr_rc = 0 ] && [ $cf_rc = 0 ] && [ -n "$cr" ] && [ -n "$cf" ] && awk -v a="$(pick "$cr")" -v b="$(pick "$cf")" 'BEGIN { exit !(a < b) }'; then
    pass "levels relevance at scale" "$actors actors, the player running 190 m: pick $(echo "$cr" | grep -o "pick [0-9.]* us (most [0-9.]*)" | sed 's/pick //') us a tick, actors $(echo "$cr" | grep -o "actors [0-9.]* us" | awk '{print $2}') us, the whole tick $(echo "$cr" | grep -o "tick [0-9.]* ms" | awk '{print $2}') ms; $(echo "$cr" | grep -o "full [0-9]* coarse [0-9]* data_high [0-9]* data_low [0-9]*"); control: without the far cells skipped (every pass a full one) pick $(pick "$cf") us"
else
    fail "levels relevance at scale" "$logs/crowd.log ($(first_error "$logs/crowd.log"))"
fi

# ---- tick cost per level: 200 walkers on Redbrook's square (their route), the player beside
# them, forced to each level in turn for 600 ticks: physics and actors' time a tick. Control: at
# data_low none of them has a body (the count says so) and physics costs least.
f=$(make_content cost)
for i in $(seq 0 199); do
    printf 'placement #%x cost_w_%d { def = @npc_local pos = (5, 5, 100.0, 100.0, 0.0) route = @route_redbrook_square speed = 1.4 start = %d.%d }\n' $((0x4000 + i)) $i $(( (i * 72) / 200 )) $(( (i * 72) % 200 / 20 ))
done > "$f"
{
    echo "teleport 5 5 110 90 ground"
    echo "step 30"
    for l in full coarse data_high data_low; do
        echo "levels force $l"; echo "step 60"; echo "levels mark"; echo "step 600"; echo "log cost $l"; echo "levels"; echo "expect bodies_match"
    done
} > "$logs/cost.script"
"$exe" --headless --content "$logs/content_cost" --script "$logs/cost.script" > "$logs/cost.log" 2>&1
co_rc=$?
cost_of() { awk -v n="log cost $1" 'index($0, n) {f=1; next} f && /levels:/ {print; exit}' "$logs/cost.log"; }
cost_line() { local c; c=$(cost_of "$1"); echo "$1 $(echo "$c" | grep -o "tick [0-9.]* ms" | awk '{print $2}') ms (physics $(echo "$c" | grep -o "physics [0-9.]* ms" | awk '{print $2}'), actors $(echo "$c" | grep -o "actors [0-9.]* us" | awk '{print $2}') us, $(echo "$c" | grep -o "moving bodies [0-9]*" | awk '{print $3}') bodies)"; }
phys_full=$(cost_of full | grep -o "physics [0-9.]*" | awk '{print $2}')
phys_low=$(cost_of data_low | grep -o "physics [0-9.]*" | awk '{print $2}')
bodies_low=$(cost_of data_low | grep -o "moving bodies [0-9]*" | awk '{print $3}')
if [ $co_rc = 0 ] && [ -n "$phys_full" ] && awk -v a="$phys_full" -v b="$phys_low" 'BEGIN { exit !(b < a) }' && [ "$bodies_low" -lt 200 ]; then
    pass "levels tick cost" "$(cost_of full | grep -o "full [0-9]* coarse [0-9]* data_high [0-9]* data_low [0-9]*" | awk '{print $2 + $4 + $6 + $8}') actors, 200 of them walkers on Redbrook's square forced to each level: $(cost_line full); $(cost_line coarse); $(cost_line data_high); $(cost_line data_low)"
else
    fail "levels tick cost" "$logs/cost.log ($(first_error "$logs/cost.log")): rc $co_rc"
fi

# ---- saves: a save with actors at every level loads back to the same levels and bodies, and
# 120 ticks on matches the run that went on. Control: compared 30 ticks late, it fails.
cat > "$logs/save.script" <<'EOF'
step 2
teleport 4 3 30 50 ground
step 60
levels
save engine/slice/out/levels/tests/levels/every_level.delta
step 120
mark
levels
load engine/slice/out/levels/tests/levels/every_level.delta
levels
expect bodies_match
step 120
expect matches_mark 0.001 0.0
EOF
sed -i "s#engine/slice/out/levels/tests/levels#$logs#g" "$logs/save.script"
"$exe" --headless --script "$logs/save.script" > "$logs/save.log" 2>&1
sv_rc=$?
sed 's/^expect matches_mark 0.001 0.0$/step 30\nexpect matches_mark 0.001 0.0/' "$logs/save.script" > "$logs/save_late.script"
"$exe" --headless --script "$logs/save_late.script" > "$logs/save_late.log" 2>&1
sl_rc=$?
counts() { grep "levels:" "$logs/save.log" | sed -n "$1p" | grep -o "full [0-9]* coarse [0-9]* data_high [0-9]* data_low [0-9]*; moving bodies [0-9]*"; }
if [ $sv_rc = 0 ] && [ "$(counts 1)" = "$(counts 3)" ] && [ $sl_rc != 0 ] && grep -q "expect failed: matches_mark" "$logs/save_late.log"; then
    pass "levels save and load" "saved with $(counts 1); loaded: the same; 120 ticks on: $(grep "against the mark" "$logs/save.log" | sed 's/^tick [0-9]*: against the mark: //' | cut -c1-90); control: 30 ticks late fails"
else
    fail "levels save and load" "$logs/save.log ($(first_error "$logs/save.log")), save_late.log: rc $sv_rc $sl_rc; '$(counts 1)' vs '$(counts 3)'"
fi

# ---- determinism: the walk again, and under sync, async and scrambled reads: identical dumps.
# Control: --stream-nowait under slow scrambled reads changes the run (or fails).
det_ok=1
"$exe" --headless --script "$walk" --dump "$logs/walk_2.dump" > "$logs/walk_2.log" 2>&1 || det_ok=0
cmp -s "$logs/walk.dump" "$logs/walk_2.dump" || det_ok=0
for io in sync scramble:11 scramble:22; do
    n=$(echo "$io" | tr ':' '_')
    "$exe" --headless --script "$walk" --stream-io "$io" --stream-delay 40 --dump "$logs/walk_$n.dump" > "$logs/walk_$n.log" 2>&1 || { det_ok=0; echo "    $io failed"; }
    cmp -s "$logs/walk.dump" "$logs/walk_$n.dump" || { det_ok=0; echo "    $io: another dump"; }
done
"$exe" --headless --script "$walk" --stream-nowait --stream-io scramble:5 --stream-delay 400 --dump "$logs/walk_nowait.dump" > "$logs/walk_nowait.log" 2>&1
nw_rc=$?
nw_seen=0
if [ $nw_rc != 0 ] || ! cmp -s "$logs/walk.dump" "$logs/walk_nowait.dump"; then nw_seen=1; fi
if [ $det_ok = 1 ] && [ $nw_seen = 1 ]; then
    pass "levels determinism" "the walk's $(wc -l < "$logs/walk.dump") dump lines identical twice and under sync and 2 scrambled read orders; control: --stream-nowait $( [ $nw_rc != 0 ] && echo "failed" || echo "gave another dump")"
else
    fail "levels determinism" "$logs/walk_*.log: identical $det_ok, control seen $nw_seen"
fi

# ---- rendering never changes the simulation: the walk with three shots (the hermit at Data
# high, Coarse, Full), validated, gives the walk's dump. Control: one tick more differs.
sed 's#^// shot \([a-z_]*\)$#shot engine/slice/out/levels/shot_\1.png#' "$walk" > "$logs/walk_shots.script"
ENGINE_VALIDATE=1 "$exe" --headless --script "$logs/walk_shots.script" --dump "$logs/walk_shots.dump" > "$logs/walk_shots.log" 2>&1
ws_rc=$?
{ cat "$walk"; echo "step 1"; } > "$logs/walk_plus1.script"
"$exe" --headless --script "$logs/walk_plus1.script" --dump "$logs/walk_plus1.dump" > "$logs/walk_plus1.log" 2>&1
if [ $ws_rc = 0 ] && cmp -s "$logs/walk.dump" "$logs/walk_shots.dump" && grep -q "validation: 0 errors, 0 warnings" "$logs/walk_shots.log" && ! cmp -s "$logs/walk.dump" "$logs/walk_plus1.dump"; then
    pass "levels shots" "$(grep -c "^shot " "$logs/walk_shots.script") shots (engine/slice/out/levels/shot_*.png), $(grep "validation:" "$logs/walk_shots.log"); the dump equals the headless walk's; control: one tick more differs"
else
    fail "levels shots" "$logs/walk_shots.log ($(first_error "$logs/walk_shots.log")): rc $ws_rc, $(grep "validation:" "$logs/walk_shots.log")"
fi

# ---- a Data-high mover drawn smoothly: the carter walking the road 150 m off (Data high, updated
# every 6 ticks), the camera still, in the window (validated): its per-frame step on screen.
# Control: drawn at its Transforms (`levels smooth off`), it stands still five ticks in six and
# jumps on the sixth: the frames off the mean are counted and the segment fails.
cat > "$logs/frames.script" <<'EOF'
teleport 1 0 60 80 ground
step 60
face carter
step 2
actor carter
track - carter
frames carter
step 300
frames end - -
EOF
ENGINE_VALIDATE=1 "$exe" --script "$logs/frames.script" > "$logs/frames.log" 2>&1
fr_rc=$?
sed 's/^frames carter$/levels smooth off\nframes carter/' "$logs/frames.script" > "$logs/frames_rough.script"
ENGINE_VALIDATE=1 "$exe" --script "$logs/frames_rough.script" > "$logs/frames_rough.log" 2>&1
mover() { grep "tracked mover step" "$1" | tail -1 | sed 's/^frames carter: //'; }
off_of() { mover "$1" | grep -o "[0-9]* of [0-9]* off" | awk '{print $1}'; }
of_n() { mover "$1" | grep -o "[0-9]* of [0-9]* off" | awk '{print $3}'; }
smooth_off=$(off_of "$logs/frames.log"); rough_off=$(off_of "$logs/frames_rough.log"); n_fr=$(of_n "$logs/frames.log")
if [ $fr_rc = 0 ] && [ -n "$smooth_off" ] && [ -n "$rough_off" ] && grep -q "validation: 0 errors, 0 warnings" "$logs/frames.log" \
    && awk -v s="$smooth_off" -v r="$rough_off" -v n="$n_fr" 'BEGIN { exit !(s * 20 <= n && r > 5 * s && r * 4 > n) }'; then
    pass "levels frames" "$(grep -o "carter: data_high" "$logs/frames.log" | head -1), $(mover "$logs/frames.log"); control: at its Transforms $(mover "$logs/frames_rough.log")"
else
    fail "levels frames" "$logs/frames.log, frames_rough.log: rc $fr_rc, off $smooth_off of $n_fr, rough $rough_off ($(first_error "$logs/frames.log"))"
fi

# ---- the game around it still works with levels on: the playthrough (no shots), the save
# scripts, the soak.
old_ok=1
for s in playthrough saveload bark_after_load props soak; do
    sed '/^shot /d; /^shot_now /d' engine/slice/tests/$s.script > "$logs/old_$s.script"
    "$exe" --headless --script "$logs/old_$s.script" > "$logs/old_$s.log" 2>&1 || { old_ok=0; echo "    $s: $(first_error "$logs/old_$s.log")"; }
done
if [ $old_ok = 1 ]; then
    pass "levels old game" "playthrough (no shots), saveload, bark_after_load, props and the soak ($(grep -c "^fuzz" "$logs/old_soak.script") fuzz runs) pass with levels on: $(grep -c ": level #" "$logs/old_soak.log") level changes in the soak"
else
    fail "levels old game" "$logs/old_*.log"
fi

# ---- the data-level pieces without a window or physics: the volume index against the scan with
# 2 000 volumes, its cost before and after, and the relevance pass over 5 000 actors
# (engine/trials/game_logic bench). Control: an index built before a volume moved answers
# differently from the scan, and the bench says so.
kotor/tools/ctxc run engine/trials/game_logic -- bench > "$logs/bench.log" 2>&1
bn_rc=$?
if [ $bn_rc = 0 ] && grep -q "^bench volumes:" "$logs/bench.log" && grep -q "control: the stale index differs" "$logs/bench.log"; then
    pass "levels bench" "$(grep "^bench" "$logs/bench.log" | sed 's/^bench //' | paste -sd ';' | sed 's/;/; /g')"
else
    fail "levels bench" "$logs/bench.log ($(first_error "$logs/bench.log"))"
fi

exit $failed
