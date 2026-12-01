#!/usr/bin/env bash
# The components generator's (engine/data_gen) refusals. Each bad case is a directory with a
# case.ctx, an executable of this directory's build.ctx, which runs the generator for every
# one: one `ctxc check` of this directory reports them all, and each case.ctx says, on a line
# `// expect: TEXT`, the error the check must report in that file. `good` is a program of its
# own that must check clean, so the bad ones fail for their own reasons and not because a case
# can't build at all. Run from the repository's root:
#   bash engine/trials/data_gen_cases/run_cases.sh LOGDIR
# Prints one line per case that went wrong, then `cases: N bad refused, good builds` or
# `cases: FAILED`, and exits 1 if any went wrong.
set -uo pipefail
logs="${1:-engine/trials/data_gen_cases/out}"
mkdir -p "$logs"
cases=engine/trials/data_gen_cases
bad=0
wrong=0

good_log="$logs/data_gen_case_good.log"
kotor/tools/ctxc check "$cases/good" > "$good_log" 2>&1
if [ $? -ne 0 ] || ! grep -q "^check: no errors" "$good_log"; then
    echo "  good case doesn't check clean ($good_log)"
    wrong=1
fi

log="$logs/data_gen_cases_check.log"
kotor/tools/ctxc check "$cases" > "$log" 2>&1
status=$?
for dir in "$cases"/*/; do
    name="$(basename "$dir")"
    [ "$name" = good ] && continue
    [ -f "$dir/case.ctx" ] || continue
    expect="$(sed -n 's|^// expect: ||p' "$dir/case.ctx")"
    if [ -z "$expect" ]; then
        echo "  $name: case.ctx has no // expect: line"
        wrong=1
    elif [ $status -ne 0 ] && grep -F -- "$cases/$name/case.ctx:" "$log" | grep -F -- "error: " | grep -qF -- "$expect"; then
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
