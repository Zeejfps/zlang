#!/usr/bin/env bash
# The streaming core (WORLD_DESIGN.md, Tests; engine/stream/README.md): engine/stream's unit tests,
# then engine/trials/stream_demo on the synthetic 16 x 16-cell world. One `PASS name (numbers)` or
# `FAIL name (log)` per line; exits non-zero when a line failed. Every check also runs its control,
# a known-bad variant that the same check must fail (PLAN.md, Testing).
#   bash engine/slice/tests/world/stream.sh
# SLICE_LOGS: the demo's exe and the logs go to $SLICE_LOGS/stream (default engine/slice/out/tests).
# SLICE_EXE isn't run: nothing here needs the game. The world and the traces go to
# engine/slice/out/stream/.
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$root"
export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
logs="${SLICE_LOGS:-engine/slice/out/tests}/stream"
out=engine/slice/out/stream
mkdir -p "$logs" "$out"
demo="$logs/stream_demo.exe"
failed=0

pass() { echo "PASS $1 ($2)"; }
fail() { echo "FAIL $1 ($2)"; failed=1; }
# The value of KEY in a key=value line.
val() { echo "$1" | tr ' ' '\n' | sed -n "s/^$2=//p" | head -1; }
mib() { echo $(( $1 / 1048576 )); }
# Runs the demo; the result line (starting with WORD) goes to stdout, everything to LOG.
run() {
    local word="$1" log="$2"; shift 2
    "$demo" "$@" > "$log" 2>&1
    grep -E "^$word " "$log" | tail -1
}

# ---- build, unit tests
if ! kotor/tools/ctxc exe engine/trials/stream_demo -o "$demo" > "$logs/build.log" 2>&1; then
    fail "world_stream builds" "$logs/build.log"
    exit 1
fi
kotor/tools/ctxc test engine/trials/stream_demo > "$logs/unit.log" 2>&1
summary=$(grep -E "^tests:" "$logs/unit.log" | tail -1)
if echo "$summary" | grep -q " 0 failed" && ! echo "$summary" | grep -q " 0 run"; then
    pass "world_stream unit" "$summary"
else
    fail "world_stream unit" "$logs/unit.log"
fi

# ---- the derived cache: the world is written once; a stale stamp rewrites it (control)
"$demo" world > "$logs/world.log" 2>&1
"$demo" world > "$logs/world_again.log" 2>&1
cp "$out/world/world.key" "$logs/world.key.saved"
printf '0000000000000000' > "$out/world/world.key"
"$demo" world > "$logs/world_stale.log" 2>&1
if grep -q "up to date" "$logs/world_again.log" && grep -q "wrote" "$logs/world_stale.log"; then
    pass "world_stream cache" "second run up to date; a stamp with another key rewrites the world, as it must"
else
    fail "world_stream cache" "$logs/world_again.log, $logs/world_stale.log"
fi

# ---- budget: resident bytes never pass the budget over a whole walk (walking and vehicle)
budget_ok() {   # LINE -> 0 when the check holds
    local l="$1"
    [ -n "$l" ] && [ "$(val "$l" peak)" -le "$(val "$l" budget)" ] && [ "$(val "$l" sim_peak)" -le "$(val "$l" sim_budget)" ] \
        && [ "$(val "$l" over)" = 0 ] && [ "$(val "$l" corrupt)" = 0 ] && [ "$(val "$l" leaks)" = 0 ]
}
walk=$(run walk "$logs/walk.log" walk --backend worker --trace "$out/walk_trace.txt")
car=$(run walk "$logs/vehicle.log" walk --backend worker --route long --speed 25 --trace "$out/vehicle_trace.txt")
no_evict=$(run walk "$logs/no_evict.log" walk --backend sync --no-evict --no-verify)
small=$(run walk "$logs/small_budget.log" walk --backend sync --budget 24 --no-verify)
if budget_ok "$walk" && budget_ok "$car" && ! budget_ok "$no_evict" && ! budget_ok "$small"; then
    pass "world_stream budget" "walk 1.5 m/s: peak $(mib "$(val "$walk" peak)") of $(mib "$(val "$walk" budget)") MiB, sim $(val "$walk" sim_peak) of $(val "$walk" sim_budget) B, $(val "$walk" loads) loads, $(val "$walk" evictions) evictions, $(val "$walk" read_mib) MiB read, every asset's bytes checked; vehicle 25 m/s: peak $(mib "$(val "$car" peak)") MiB, $(val "$car" loads) loads; controls fail as they must: no eviction peaks at $(mib "$(val "$no_evict" peak)") MiB, a 24 MiB budget below the held ring at $(mib "$(val "$small" peak)") MiB with $(val "$small" over) over-budget reports; curves in $out/walk_trace.txt, $out/vehicle_trace.txt"
else
    fail "world_stream budget" "$logs/walk.log $logs/vehicle.log $logs/no_evict.log $logs/small_budget.log"
fi

# ---- bounded work: the most bytes handed over in one update stays inside the bound
bound_ok() { [ -n "$1" ] && [ "$(val "$1" handed_most)" -le "$(val "$1" handover_bound)" ]; }
unbounded=$(run walk "$logs/unbounded.log" walk --backend sync --no-bounds --no-verify)
if bound_ok "$walk" && bound_ok "$car" && ! bound_ok "$unbounded"; then
    pass "world_stream bounded" "most handed over in one update: walk $(val "$walk" handed_most) B, vehicle $(val "$car" handed_most) B, bound $(val "$walk" handover_bound) B; reads started per update at most $(val "$walk" issued_most) B; control without bounds hands over $(val "$unbounded" handed_most) B at once, failing as it must"
else
    fail "world_stream bounded" "$logs/walk.log $logs/vehicle.log $logs/unbounded.log"
fi

# ---- refcounts: held survives pressure, released goes, comes back equal; a leak is named
refs=$(run refs "$logs/refs.log" refs)
leak=$(run refs "$logs/refs_leak.log" refs --leak)
refs_ok() {
    [ -n "$1" ] && [ "$(val "$1" survived)" = true ] && [ "$(val "$1" evicted_after_release)" = true ] \
        && [ "$(val "$1" reloaded_equal)" = true ] && [ "$(val "$1" leaks)" = 0 ] && [ "$(val "$1" leak_key)" = 0:0 ]
}
if refs_ok "$refs" && ! refs_ok "$leak" && [ "$(val "$leak" leak_key)" = 9:5 ]; then
    pass "world_stream refcounts" "held through $(val "$refs" pressure_evictions) evictions of others; released, evicted; held again, reloaded with equal bytes; control leaks one reference and shutdown names it ($(val "$leak" leak_key))"
else
    fail "world_stream refcounts" "$logs/refs.log $logs/refs_leak.log"
fi

# ---- async = sync: every read equals the synchronous bytes; past the end is an error
reads_ok() {
    [ -n "$1" ] && [ "$(val "$1" mismatched)" = 0 ] && [ "$(val "$1" other_errors)" = 0 ] \
        && [ "$(val "$1" eof_errors)" = "$(val "$1" eof_spanning)" ] && [ "$(val "$1" equal)" -gt 0 ] \
        && [ $(( $(val "$1" equal) + $(val "$1" eof_errors) )) = "$(val "$1" count)" ]
}
rw=$(run reads "$logs/reads_worker.log" reads --backend worker)
rs=$(run reads "$logs/reads_scrambled.log" reads --backend scrambled)
roff=$(run reads "$logs/reads_off.log" reads --backend worker --off-by-one)
if reads_ok "$rw" && reads_ok "$rs" && ! reads_ok "$roff"; then
    pass "world_stream async_equals_sync" "worker and scrambled: $(val "$rw" equal) of $(val "$rw" count) reads equal the synchronous bytes ($(val "$rw" exact_end) end exactly at the end), $(val "$rw" eof_spanning) spanning the end fail with past_end; control compared one byte off: $(val "$roff" mismatched) mismatches, failing as it must"
else
    fail "world_stream async_equals_sync" "$logs/reads_worker.log $logs/reads_scrambled.log $logs/reads_off.log"
fi

# ---- timing never changes the simulation: one hash under every backend and order
ref=$(run walk "$logs/det_sync.log" walk --backend sync --no-verify)
hashes="sync $(val "$ref" sim_hash)"
same=1
for args in "scrambled --seed 1" "scrambled --seed 2" "scrambled --seed 3" "worker"; do
    tag=$(echo "$args" | tr -d ' -' )
    l=$(run walk "$logs/det_$tag.log" walk --backend $args --no-verify)
    h=$(val "$l" sim_hash)
    hashes="$hashes, $(echo "$args" | sed 's/ --seed /:/') $h waits $(val "$l" waits)"
    [ -n "$h" ] && [ "$h" = "$(val "$ref" sim_hash)" ] || same=0
done
carsync=$(run walk "$logs/det_car_sync.log" walk --backend sync --route long --speed 25 --no-verify)
carscr=$(run walk "$logs/det_car_scrambled.log" walk --backend scrambled --seed 2 --route long --speed 25 --no-verify)
[ -n "$(val "$carsync" sim_hash)" ] && [ "$(val "$carsync" sim_hash)" = "$(val "$carscr" sim_hash)" ] && [ "$(val "$carsync" sim_hash)" = "$(val "$car" sim_hash)" ] || same=0
peek=$(run walk "$logs/det_peek.log" walk --backend scrambled --seed 1 --peek --no-verify)
if [ $same = 1 ] && [ -n "$(val "$ref" sim_hash)" ] && [ "$(val "$peek" sim_hash)" != "$(val "$ref" sim_hash)" ]; then
    pass "world_stream determinism" "walk: $hashes; vehicle: sync, worker, scrambled:2 all $(val "$carsync" sim_hash) (waits $(val "$carsync" waits), $(val "$car" waits), $(val "$carscr" waits)); control: ticks that go on without the read give $(val "$peek" sim_hash) ($(val "$peek" missing) cell-ticks missing), failing as it must"
else
    fail "world_stream determinism" "$logs/det_*.log: $hashes; peek $(val "$peek" sim_hash)"
fi

# ---- numbers: the chosen backend's frame-thread cost against the others (README.md, Why)
"$demo" bench > "$logs/bench.log" 2>&1
line_of() { grep -E "^bench io backend=$1 cache=$2 " "$logs/bench.log" | tail -1; }
sw=$(line_of sync warm); ww=$(line_of worker1 warm); iw=$(line_of ioring warm)
sc=$(line_of sync cold); wc=$(line_of worker1 cold); ic=$(line_of ioring cold)
up=$(grep -E "^bench update " "$logs/bench.log" | tail -1)
# The decision's claim: a worker's submit costs the frame under 1 % of a synchronous read's, warm.
# Its control: IoRing's buffered submit, measured the same way, must fail it.
cheap() { [ -n "$1" ] && [ -n "$2" ] && [ $(( $(val "$1" submit_us) * 100 )) -lt "$(val "$2" submit_us)" ]; }
if cheap "$ww" "$sw" && cheap "$wc" "$sc" && ! cheap "$iw" "$sw" && [ -n "$up" ] && [ "$(val "$ww" equal)" = true ] && [ "$(val "$wc" equal)" = true ]; then
    pass "world_stream numbers" "64 x 1 MiB, warm: worker $(val "$ww" mib_s) MiB/s, submit $(val "$ww" submit_us) us; sync $(val "$sw" mib_s) MiB/s, $(val "$sw" submit_us) us on the caller; ioring $(val "$iw" mib_s) MiB/s, submit $(val "$iw" submit_us) us (the control: not under 1 %); cold (HDD): worker $(val "$wc" mib_s) MiB/s, submit $(val "$wc" submit_us) us; sync $(val "$sc" mib_s) MiB/s; ioring $(val "$ic" mib_s) MiB/s, submit $(val "$ic" submit_us) us; 256 KiB latency warm worker $(val "$ww" latency_us_mean) us, cold $(val "$wc" latency_us_mean) us; update with 5000 assets: steady $(val "$up" steady_ns_mean) ns, 300 wishes $(val "$up" wishes_ns_mean) ns, churn $(val "$up" churn_ns_mean) ns mean, $(val "$up" churn_us_most) us most"
else
    fail "world_stream numbers" "$logs/bench.log"
fi

exit $failed
