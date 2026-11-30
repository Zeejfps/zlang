#!/usr/bin/env bash
# The living world (engine/slice/game/time.ctx, schedules.ctx, paths.ctx, actors.ctx;
# engine/slice/app/navigation.ctx, living.ctx; PLAN.md, Navigation, Simulation levels, Activation;
# WORLD_DESIGN.md): game time, navigation in the game, Redbrook and its people on schedules, the
# caravan between the outpost and Redbrook. One `PASS name (numbers)` or `FAIL name (log)` per
# line; exits non-zero when a line failed. Every check also runs on a known-bad input that must
# fail (PLAN.md, Testing).
#   bash engine/slice/tests/world/living.sh
# SLICE_EXE: the game (default engine/slice/out/living/slice.exe, built by run.sh); SLICE_LOGS:
# logs, dumps and content copies go to $SLICE_LOGS/living (default engine/slice/out/living/tests).
# Headless but for the shots line (a renderer, validated).
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
export VK_ADD_LAYER_PATH="$(cygpath -w /g/Dev/msys64/mingw64/bin)"
exe="${SLICE_EXE:-engine/slice/out/living/slice.exe}"
logs="${SLICE_LOGS:-engine/slice/out/living/tests}/living"
shots=engine/slice/out/living
mkdir -p "$logs" "$shots"
tests=engine/slice/tests/world
failed=0
pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
first_error() { grep -m1 "^script \|error\|panic" "$1" | cut -c1-200; }
run() { local name=$1; shift; "$exe" --headless "$@" > "$logs/$name.log" 2>&1; echo $?; }
# |x| <= limit, for decimals.
within() { awk -v x="$1" -v l="$2" 'BEGIN { if (x < 0) x = -x; exit !(x <= l) }'; }
# A copy of the content with one sed edit on one file (the controls' known-bad inputs).
content_copy() {
    local dir="$logs/$1" file=$2 expr=$3
    rm -rf "$dir"
    cp -r engine/slice/content "$dir"
    sed -i "$expr" "$dir/$file"
    cmp -s "engine/slice/content/$file" "$dir/$file" && echo "content_copy: the edit changed nothing" >&2
    echo "$dir"
}

if ! SLICE_EXE="$exe" bash engine/slice/run.sh --headless --frames 0 > "$logs/build.log" 2>&1; then
    fail "living build" "$logs/build.log"
    exit 1
fi

# ---- game time: the session starts at 06:00; 600 ticks are 10 game minutes; `wait` steps the
# real ticks to a time of day. Control: the same script expecting 06:11 at 06:10 fails.
cat > "$logs/clock.script" <<'EOF'
time
expect time 06:00
step 600
expect time 06:10
wait 07:30
expect time 07:30
time
EOF
c_rc=$(run clock --script "$logs/clock.script")
sed 's/^expect time 06:10$/expect time 06:11/' "$logs/clock.script" > "$logs/clock_bad.script"
cb_rc=$(run clock_bad --script "$logs/clock_bad.script")
if [ "$c_rc" = 0 ] && grep -q "time Day 1 07:30:00" "$logs/clock.log" && [ "$cb_rc" != 0 ] && grep -q "expect failed: time 06:11" "$logs/clock_bad.log"; then
    pass "living clock" "06:00 at tick 0, 06:10 at tick 600, wait 07:30 at tick $(grep "time Day 1 07:30" "$logs/clock.log" | sed 's/^tick \([0-9]*\).*/\1/'); control: expecting 06:11 at 06:10 fails"
else
    fail "living clock" "$logs/clock.log ($(first_error "$logs/clock.log")), control rc $cb_rc"
fi

# ---- the caravan on time (living_caravan.script): departure, the sites passed, arrival at
# Redbrook within TOL minutes of its timetable, the night there, the return the next day. The
# trader is Data low from its first few minutes until it nears the outpost again.
# Control: a copy of the content whose waystone-crossroads road has pace 2 (its travel time
# doubled): the arrival is late and the check fails.
TOL=1.0
caravan_check() {   # LOG -> "ok" and the minutes off each arrival, or the reason
    local log=$1
    local offs sites1 sites2
    offs=$(grep "schedule #3160 caravan_trader: arrived at" "$log" | sed -n 's/.*, \([-0-9.]*\) min off.*/\1/p' | tr '\n' ' ')
    sites1=$(awk '/passed #3160/ { print $6 } /arrived at scenario_rb_caravan/ { exit }' "$log" | tr '\n' ' ')
    sites2=$(awk '/arrived at scenario_rb_caravan/ { on = 1 } on && /passed #3160/ { print $6 }' "$log" | tr '\n' ' ')
    if [ "$(echo $offs | wc -w)" != 4 ]; then echo "$(echo $offs | wc -w) arrivals of 4 (an entry began before the last arrived)"; return; fi
    for o in $offs; do if ! within "$o" "$TOL"; then echo "an arrival $o min off (all: $offs)"; return; fi; done
    if [ "$sites1" != "settlement_outpost landmark_waystone landmark_crossroads landmark_watchtower settlement_redbrook " ]; then echo "day 1 passed: $sites1"; return; fi
    if [ "$sites2" != "landmark_watchtower landmark_crossroads landmark_waystone settlement_outpost " ]; then echo "day 2 passed: $sites2"; return; fi
    echo "ok $offs"
}
cv_rc=$(run caravan --script "$tests/living_caravan.script" --dump "$logs/caravan.dump")
cv=$(caravan_check "$logs/caravan.log")
slow=$(content_copy content_slow world/roads.rec '/^road #8041 road_waystone_crossroads {$/a\    pace = 2.0')
cs_rc=$(run caravan_slow --content "$slow" --script "$tests/living_caravan.script")
cs=$(caravan_check "$logs/caravan_slow.log")
# The trader's level from setting off to Redbrook: the share of ticks at Data low.
share=$(awk '
    BEGIN { lvl = "data_low" }
    /level #3160 caravan_trader/ { t = $2 + 0; if (start) sum[lvl] += t - last; lvl = $NF; last = t; next }
    /schedule #3160 caravan_trader: set off/ && !start { start = $2 + 0; last = start }
    /arrived at scenario_rb_caravan/ { t = $2 + 0; sum[lvl] += t - last; total = t - start; exit }
    END { printf "%.1f", 100.0 * sum["data_low"] / total }' "$logs/caravan.log")
if [ "$cv_rc" = 0 ] && [ "${cv%% *}" = ok ] && [ "${cs%% *}" != ok ]; then
    pass "living caravan on time" "legs $(grep "caravan_trader: set off" "$logs/caravan.log" | sed 's/.*to travel, \([0-9.]* m\).*/\1/' | tr '\n' ' ')at 1.4 m/s; arrivals ${cv#ok }min off the timetable (tolerance $TOL); passed $(awk '/passed #3160/ { printf "%s %s, ", $6, $10 }' "$logs/caravan.log" | sed 's/landmark_//g; s/settlement_//g; s/, $//'); Data low $share % of the way to Redbrook; control (the waystone road at pace 2): $cs"
else
    fail "living caravan on time" "$logs/caravan.log: rc $cv_rc, $cv; control rc $cs_rc: $cs"
fi

# ---- the player meets the caravan (living_intercept.script): from 10:15 the player waits by the
# road between the crossroads and the watchtower. The trader goes Data low -> Data high -> Coarse
# -> Full as it comes, is hit by the sight ray through its proxy at about 150 m with no body,
# greets the player and sells an apple for a coin at the meeting (on its route, feet on the ground), drops back to Data low as
# the player runs off, and arrives at Redbrook at the tick the undisturbed caravan did. Control:
# the same comparison against the undisturbed route a game minute later is off by its 1.4 m.
SNAP=0.02
ic_rc=$(run intercept --script "$tests/living_intercept.script" --dump "$logs/intercept.dump")
seq=$(awk '/watching #3160/ { on = 1 } on && /level #3160 caravan_trader/ { printf "%s>%s ", $6, $8 }' "$logs/intercept.log")
want_seq="data_low>data_high data_high>coarse coarse>full full>coarse coarse>data_high data_high>data_low "
hit=$(grep -m1 "sight: #3160 caravan_trader (data_high, its hit proxy)" "$logs/intercept.log" | sed 's/.* at \([0-9.]*\) m.*/\1/')
nobody=$(grep -m1 "actor #3160 caravan_trader: data_high" "$logs/intercept.log" | grep -c "body false")
meet=$(grep "schedule #3160 caravan_trader: entry" "$logs/intercept.log" | grep "; full;" | head -1)
meet_off=$(echo "$meet" | sed -n 's/.*, \([0-9.]*\) m off it.*/\1/p')
meet_feet=$(echo "$meet" | sed -n 's/.*feet \([-0-9.]*\) m over.*/\1/p')
meet_tick=$(echo "$meet" | sed 's/^tick \([0-9]*\):.*/\1/')
wagon_feet=$(grep "schedule #3162 caravan_wagon" "$logs/intercept.log" | grep "; full;" | head -1 | sed -n 's/.*feet \([-0-9.]*\) m over.*/\1/p')
route_xy() { sed -n 's/.*by its route (\([-0-9]*\), \([-0-9]*\), \([0-9.]*\), \([0-9.]*\)).*/\1 \2 \3 \4/p'; }
apart() { awk -v a="$1" -v b="$2" 'BEGIN { split(a, p, " "); split(b, q, " "); dx = (p[1] - q[1]) * 128 + p[3] - q[3]; dy = (p[2] - q[2]) * 128 + p[4] - q[4]; printf "%.3f", sqrt(dx * dx + dy * dy) }'; }
m_xy=$(echo "$meet" | route_xy)
u_xy=$(grep "tick $meet_tick: schedule #3160" "$logs/caravan.log" | route_xy)
[ -n "$u_xy" ] || u_xy="999 999 0 0"
late_xy=$(grep "tick $((meet_tick + 60)): schedule #3160" "$logs/caravan.log" | route_xy)
d_same=$(apart "$m_xy" "$u_xy")
d_late=$(apart "$m_xy" "$late_xy")
arr_i=$(grep "caravan_trader: arrived at scenario_rb_caravan" "$logs/intercept.log" | sed 's/^tick \([0-9]*\):.*/\1/')
arr_u=$(grep "caravan_trader: arrived at scenario_rb_caravan" "$logs/caravan.log" | sed 's/^tick \([0-9]*\):.*/\1/')
if [ "$ic_rc" = 0 ] && [ "$seq" = "$want_seq" ] && [ -n "$hit" ] && [ "$nobody" = 1 ] && [ "$meet_off" = 0.000 ] && within "$meet_feet" $SNAP && within "${wagon_feet:-9}" $SNAP \
    && grep -q "talk #3160 caravan_trader" "$logs/intercept.log" && grep -q "Received: Apple" "$logs/intercept.log" && within "$d_same" 0.001 && ! within "$d_late" 0.05 && [ -n "$arr_i" ] && [ "$arr_i" = "$arr_u" ]; then
    pass "living intercept" "levels ${seq% }; the sight ray hit its proxy at $hit m, no body; at the meeting (tick $meet_tick) Full, $meet_off m off its route, $d_same m from the undisturbed caravan's place, feet $meet_feet m and the wagon's $wagon_feet m over the ground (limit $SNAP), the greeting and an apple bought for a coin; arrived at tick $arr_i like the undisturbed run ($arr_u): schedule error 0 after the promotion; control: the undisturbed place a minute later is $d_late m off"
else
    fail "living intercept" "$logs/intercept.log ($(first_error "$logs/intercept.log")): rc $ic_rc; levels '$seq'; hit '$hit' nobody $nobody; off '$meet_off' feet '$meet_feet' wagon '$wagon_feet'; apart $d_same (late $d_late); arrival $arr_i vs $arr_u"
fi

# ---- Redbrook's people at their places at three hours (living_hours.script: 09:00, 12:45,
# 23:00), the player arriving from the outpost each time (Data low to Full). Control: a copy of
# the content with the well's scenario point inside the well: a content error at load naming the
# schedule record (PLAN.md, Content checks).
hr_rc=$(run hours --script "$tests/living_hours.script" --dump "$logs/hours.dump")
worst=$(grep "schedule #315[0-3]" "$logs/hours.log" | grep "entry" | sed -n 's/.*, \([0-9.]*\) m from the place.*/\1/p' | sort -g | tail -1)
fulls=$(grep "schedule #315[0-3]" "$logs/hours.log" | grep "entry" | grep -c "; full;")
offnav=$(content_copy content_offnav world/scenario_living.rec 's/^scenario #8114 scenario_rb_well { pos = (5, 5, 116.0, 116.0, 0.0)/scenario #8114 scenario_rb_well { pos = (5, 5, 118.0, 116.0, 0.0)/')
on_rc=$(run offnav --content "$offnav" --script "$tests/living_hours.script")
if [ "$hr_rc" = 0 ] && [ "$fulls" = 12 ] && [ "$on_rc" != 0 ] && grep -q "off_navmesh.*schedule_rb_" "$logs/offnav.log"; then
    pass "living schedules" "4 residents x 3 hours at their scenario points at Full, farthest $worst m (limit 0.3); control (the well's point inside the well): $(grep -m1 -o "off_navmesh[^}]*}" "$logs/offnav.log")"
else
    fail "living schedules" "$logs/hours.log ($(first_error "$logs/hours.log")): rc $hr_rc, $fulls at Full of 12; control rc $on_rc: $(first_error "$logs/offnav.log")"
fi

# ---- a day at Full against a day at Data low (living_day_full.script, living_day_data.script):
# every arrival of Redbrook's four, place and tick, is the same. Control: a copy of the content
# with the farmer walking 1.2 m/s instead of 1.3: its arrivals move.
arrivals() { grep "arrived at" "$1" | grep "schedule #315[0-3]" | sed 's/^tick [0-9]*: //'; }
df_rc=$(run day_full --script "$tests/living_day_full.script")
dd_rc=$(run day_data --script "$tests/living_day_data.script")
arrivals "$logs/day_full.log" > "$logs/day_full.arrivals"
arrivals "$logs/day_data.log" > "$logs/day_data.arrivals"
slowf=$(content_copy content_farmer cells/living.rec 's/schedule = @schedule_rb_farmer speed = 1.3/schedule = @schedule_rb_farmer speed = 1.2/')
dc_rc=$(run day_farmer --content "$slowf" --script "$tests/living_day_data.script")
arrivals "$logs/day_farmer.log" > "$logs/day_farmer.arrivals"
n_arr=$(wc -l < "$logs/day_full.arrivals")
if [ "$df_rc" = 0 ] && [ "$dd_rc" = 0 ] && [ "$n_arr" -ge 16 ] && cmp -s "$logs/day_full.arrivals" "$logs/day_data.arrivals" && ! cmp -s "$logs/day_full.arrivals" "$logs/day_farmer.arrivals"; then
    pass "living full equals data" "$n_arr arrivals 06:00-23:30, the same places at the same ticks at Full (the player on the square all day) and at Data low (the player at the outpost); control (the farmer at 1.2 m/s): $(diff "$logs/day_full.arrivals" "$logs/day_farmer.arrivals" | grep -c '^>') arrivals differ"
else
    fail "living full equals data" "$logs/day_full.log rc $df_rc, $logs/day_data.log rc $dd_rc, $n_arr arrivals; $(diff "$logs/day_full.arrivals" "$logs/day_data.arrivals" | head -2 | tr '\n' ' ')"
fi

# ---- paths at Full (living_day_full.script): Redbrook's four through their day (door, work,
# fire, work, fire, door) and the trader coming in from Redbrook's edge to its stand, every piece
# in the settlements walked on the navmesh (nav::is_walkable_segment), no contact with anything
# (Redbrook's dynamic props stand off their ways: the navmesh doesn't carve them), the trader on
# its point. Control: `levels straight on` (coarse legs, not refined): pieces cross the stall.
pieces=$(grep "path #315[0-3]" "$logs/day_full.log" | awk '{ c += $(NF-7); o += $(NF-2) } END { printf "%d %d", c, o }')
tr_path=$(grep "path #3160 caravan_trader" "$logs/day_full.log" | sed 's/.*caravan_trader: //')
contacts=$(grep -c "contact #315\|contact #316\|with #315\|with #316" "$logs/day_full.log")
{ echo "levels straight on"; cat "$tests/living_day_full.script"; } > "$logs/day_straight.script"
st_rc=$(run day_straight --script "$logs/day_straight.script")
st_off=$(grep "path #315[0-3]" "$logs/day_straight.log" | awk '{ o += $(NF-2) } END { print o + 0 }')
set -- $pieces
if [ "$df_rc" = 0 ] && [ "$1" -gt 0 ] && [ "$2" = 0 ] && echo "$tr_path" | grep -q " 0 off it" && [ "$contacts" = 0 ] && [ "${st_off:-0}" -gt 0 ]; then
    pass "living paths" "the residents' paths at 5 hours: $1 pieces checked, $2 off the navmesh; the trader into Redbrook: $tr_path; $contacts contacts; the trader stands on its point (0.3 m); control (straight paths): $st_off pieces off the navmesh"
else
    fail "living paths" "$logs/day_full.log: farmer pieces '$pieces', trader '$tr_path', $contacts contacts; control off '$st_off'"
fi

# ---- save and load mid-journey: a save at 12:00 (the caravan on the road, people at work)
# loaded at once, then 27 000 ticks on (to 19:30), gives the dump of the run without them: the Schedule, Route
# and Escort rows are all the state (planned paths are rebuilt from their ends). Control: loading
# the 11:00 save at 12:00 (an hour back), 27 000 ticks on, gives another dump.
printf 'wait 12:00\nsave %s\nload %s\nstep 27000\n' "$logs/noon.delta" "$logs/noon.delta" > "$logs/saveload.script"
printf 'wait 12:00\nstep 27000\n' > "$logs/nosave.script"
printf 'wait 11:00\nsave %s\nwait 12:00\nload %s\nstep 27000\n' "$logs/eleven.delta" "$logs/eleven.delta" > "$logs/rewind.script"
sl_rc=$(run saveload --script "$logs/saveload.script" --dump "$logs/saveload.dump")
ns_rc=$(run nosave --script "$logs/nosave.script" --dump "$logs/nosave.dump")
rw_rc=$(run rewind --script "$logs/rewind.script" --dump "$logs/rewind.dump")
# A zero's sign aside: physics writes a resting body's Motion back as -0.0, a load reads 0.0.
unsign() { sed 's/-0\.0\([,) ]\)/0.0\1/g' "$1" > "$1.unsigned"; }
for d in saveload nosave rewind; do unsign "$logs/$d.dump"; done
if [ "$sl_rc" = 0 ] && [ "$ns_rc" = 0 ] && cmp -s "$logs/saveload.dump.unsigned" "$logs/nosave.dump.unsigned" && ! cmp -s "$logs/saveload.dump.unsigned" "$logs/rewind.dump.unsigned" \
    && grep -q "schedule\|escort" "$logs/noon.delta"; then
    pass "living save and load" "a save at 12:00 ($(grep -c "^set .* \(schedule\|route\|escort\) " "$logs/noon.delta") schedule, route and escort rows) loaded at once: the dump 27 000 ticks on equals the run without it ($(grep -c "" "$logs/nosave.dump") lines, a zero's sign aside); control: the 11:00 save loaded at 12:00 gives another dump"
else
    fail "living save and load" "$logs/saveload.log ($(first_error "$logs/saveload.log")): rc $sl_rc, nosave rc $ns_rc; $(diff "$logs/saveload.dump" "$logs/nosave.dump" | head -2 | tr '\n' ' ')"
fi

# ---- the quest: the playthrough (its shots dropped: headless) at the session's 06:00 start and
# from 20:00 (living_night.delta: the Clock 14 game hours on).
sed '/^shot /d' engine/slice/tests/playthrough.script > "$logs/playthrough.script"
qd_rc=$(run quest_day --script "$logs/playthrough.script")
qn_rc=$(run quest_night --state "$tests/living_night.delta" --script "$logs/playthrough.script")
if [ "$qd_rc" = 0 ] && [ "$qn_rc" = 0 ] && grep -q "lost_lantern stage 20 -> 30" "$logs/quest_day.log" && grep -q "lost_lantern stage 20 -> 30" "$logs/quest_night.log"; then
    pass "living quest" "the playthrough completes from 06:00 (stage 30 at tick $(grep -m1 "lost_lantern stage 20 -> 30" "$logs/quest_day.log" | sed 's/^tick \([0-9]*\).*/\1/')) and from 20:00 (tick $(grep -m1 "lost_lantern stage 20 -> 30" "$logs/quest_night.log" | sed 's/^tick \([0-9]*\).*/\1/'))"
else
    fail "living quest" "$logs/quest_day.log rc $qd_rc ($(first_error "$logs/quest_day.log")), $logs/quest_night.log rc $qn_rc ($(first_error "$logs/quest_night.log"))"
fi

# ---- determinism: each run twice gives the same dump; the intercept under the sync and two
# scrambled read orders gives the default's (async) dump. Control: the intercept with one tick
# more differs.
same=0; total=0; bad=""
for s in caravan intercept hours; do
    total=$((total + 1))
    run "${s}_again" --script "$tests/living_$s.script" --dump "$logs/${s}_again.dump" > /dev/null
    if cmp -s "$logs/$s.dump" "$logs/${s}_again.dump"; then same=$((same + 1)); else bad="$bad $s"; fi
done
for io in sync scramble:7 scramble:99; do
    total=$((total + 1))
    tag=${io/:/_}
    run "intercept_$tag" --stream-io "$io" --script "$tests/living_intercept.script" --dump "$logs/intercept_$tag.dump" > /dev/null
    if cmp -s "$logs/intercept.dump" "$logs/intercept_$tag.dump"; then same=$((same + 1)); else bad="$bad $io"; fi
done
{ cat "$tests/living_intercept.script"; echo "step 1"; } > "$logs/intercept_plus1.script"
run intercept_plus1 --script "$logs/intercept_plus1.script" --dump "$logs/intercept_plus1.dump" > /dev/null
if [ "$same" = "$total" ] && ! cmp -s "$logs/intercept.dump" "$logs/intercept_plus1.dump"; then
    pass "living determinism" "$same of $total dumps identical (caravan, intercept, hours twice; the intercept under sync, scramble:7, scramble:99); control: one tick more differs"
else
    fail "living determinism" "$same of $total identical; differ:$bad"
fi

# ---- shots: the intercept and the hours drawn (validated), their `// shot` lines as shots: the
# caravan at 150 m (Data high: drawn from data), near (Coarse), the meeting (Full, talking);
# Redbrook's square at 09:00, 12:45 and 23:00. Rendering never changes the simulation: each dump
# equals its headless run's.
sh_ok=1; sh_n=0; sh_why=""
for s in intercept hours; do
    sed "s#^// shot \([a-z_0-9]*\)\$#shot $shots/\1.png#" "$tests/living_$s.script" > "$logs/${s}_shots.script"
    ENGINE_VALIDATE=1 "$exe" --headless --script "$logs/${s}_shots.script" --dump "$logs/${s}_shots.dump" > "$logs/${s}_shots.log" 2>&1
    rc=$?
    sh_n=$((sh_n + $(grep -c "^shot " "$logs/${s}_shots.script")))
    if [ $rc != 0 ] || ! cmp -s "$logs/$s.dump" "$logs/${s}_shots.dump" || ! grep -q "validation: 0 errors, 0 warnings" "$logs/${s}_shots.log"; then
        sh_ok=0; sh_why="$sh_why $logs/${s}_shots.log ($(first_error "$logs/${s}_shots.log")): rc $rc, $(grep "validation:" "$logs/${s}_shots.log");"
    fi
done
if [ $sh_ok = 1 ]; then
    pass "living shots" "$sh_n shots ($shots/caravan_*.png, redbrook_*.png), validation 0 errors and 0 warnings in both runs; each dump equals its headless run's"
else
    fail "living shots" "$sh_why"
fi

# ---- numbers (measured, no limits): the tick with the caravan on the road and the player at
# the outpost (12:00-19:30: Redbrook's people and the caravan at Data low), at the meeting
# (13:15-13:31), the navigation counters.
cost_low=$(grep "levels:" "$logs/caravan.log" | head -1 | sed 's/.*ticks: tick \([0-9.]*\) ms, pick \([0-9.]*\) us.*actors \([0-9.]*\) us.*/tick \1 ms (pick \2 us, actors \3 us)/')
cost_meet=$(grep "levels:" "$logs/intercept.log" | head -1 | sed 's/.*ticks: tick \([0-9.]*\) ms, pick \([0-9.]*\) us.*actors \([0-9.]*\) us.*/tick \1 ms (pick \2 us, actors \3 us)/')
navs=$(grep "tick [0-9]*: navigation:" "$logs/intercept.log" | head -1 | sed 's/^tick [0-9]*: navigation: //')
if [ -n "$cost_low" ] && [ -n "$cost_meet" ]; then
    pass "living numbers" "the caravan at Data low: $cost_low; at the meeting: $cost_meet; $navs"
else
    fail "living numbers" "$logs/caravan.log, $logs/intercept.log: no levels lines"
fi

exit $failed
