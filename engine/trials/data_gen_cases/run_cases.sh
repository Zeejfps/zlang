#!/usr/bin/env bash
# The components generator's (engine/data_gen) refusals: each directory here is a small program
# whose build runs the generator. Each bad case's case.ctx says, on a line `// expect: TEXT`,
# the error its `ctxc check` must fail with; `good` must check clean, so the bad ones fail for
# their own reason and not because a case can't build at all. Run from the repository's root:
#   bash engine/trials/data_gen_cases/run_cases.sh LOGDIR
# Prints one line per case that went wrong, then `cases: N bad refused, good builds` or
# `cases: FAILED`, and exits 1 if any went wrong.
set -uo pipefail
logs="${1:-engine/trials/data_gen_cases/out}"
mkdir -p "$logs"
cases=engine/trials/data_gen_cases
bad=0
wrong=0
for dir in "$cases"/*/; do
    name="$(basename "$dir")"
    [ -f "$dir/build.ctx" ] || continue
    log="$logs/data_gen_case_$name.log"
    kotor/tools/ctxc check "$dir" > "$log" 2>&1
    status=$?
    if [ "$name" = good ]; then
        if [ $status -ne 0 ] || ! grep -q "^check: no errors" "$log"; then
            echo "  good case doesn't check clean ($log)"
            wrong=1
        fi
        continue
    fi
    expect="$(sed -n 's|^// expect: ||p' "$dir/case.ctx")"
    if [ -z "$expect" ]; then
        echo "  $name: case.ctx has no // expect: line"
        wrong=1
    elif [ $status -ne 0 ] && grep -qF -- "error: " "$log" && grep -F -- "$expect" "$log" | grep -q "error: "; then
        bad=$((bad + 1))
    else
        echo "  $name: not refused with \"$expect\" ($log)"
        wrong=1
    fi
done
if [ $wrong = 0 ]; then
    echo "cases: $bad bad refused, good builds"
else
    echo "cases: FAILED"
    exit 1
fi
