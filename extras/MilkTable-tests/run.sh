#!/bin/bash
# Runs every MilkTable test.  bash extras/MilkTable-tests/run.sh
cd "$(dirname "$0")"
HARN=${HARN:-../../dev/harness}
pass=0; fail=0
for t in test_*.lua; do
  log="${TMPDIR:-/tmp}/mt-$t.log"
  if lua5.1 "$t" ../MilkTable "$HARN" > "$log" 2>&1; then pass=$((pass+1))
  else fail=$((fail+1)); echo "FAILED: $t"; grep -E "FAIL|error|lua5.1:" "$log" | head -5; fi
done
echo "$pass passed, $fail failed"
[ $fail -eq 0 ]
