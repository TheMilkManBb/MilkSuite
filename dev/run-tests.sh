#!/usr/bin/env bash
# Runs every MilkSuite test. Needs lua5.1 (apt install lua5.1).
#   ./run-tests.sh [AddOns folder with MilkSuite + MilkSuite_* parts]
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ADDONS="${1:-$HERE/../addons}"
H="$HERE/harness"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
pass=0; fail=0
run() {
    local name="$1"; shift
    local out; out="$(lua5.1 "$@" 2>&1)"
    if echo "$out" | tail -1 | grep -q "ALL GOOD"; then pass=$((pass+1)); echo "PASS  $name"
    else fail=$((fail+1)); echo "FAIL  $name"; echo "$out" | grep -E "FAIL|rror" | head -20 | sed 's/^/      /'; fi
}
for f in $(find "$ADDONS" -name '*.lua'); do luac5.1 -p "$f" || { fail=$((fail+1)); echo "FAIL  syntax $f"; }; done
run "saved-data rules (manifest)"  "$H/test_manifest.lua" "$ADDONS" "$H" "$HERE/saved-variables-history.txt"
run "suite: upgrade from old addons" "$H/test_suite.lua" "$ADDONS" "$H" legacy
run "suite: fresh install"        "$H/test_suite.lua" "$ADDONS" "$H" fresh
for sc in all off guard warn import; do run "split/safeguards: $sc" "$H/test_split.lua" "$ADDONS" "$H" $sc; done
run "GoldTrail (enter world first)" "$H/test_gold.lua" "$ADDONS" "$H" pew-first
run "GoldTrail (login first)"     "$H/test_gold.lua" "$ADDONS" "$H" login-first
run "GoldTrail logout: session 1"  "$H/test_goldlogout.lua" "$ADDONS" "$H" 1 "$TMP/gl.lua"
run "GoldTrail logout: next login"  "$H/test_goldlogout.lua" "$ADDONS" "$H" 2 "$TMP/gl.lua"
run "GoldTrail logout: gold loads late" "$H/test_goldlogout.lua" "$ADDONS" "$H" 3 "$TMP/gl.lua"
run "GoldTrail: repair old history" "$H/test_goldlogout.lua" "$ADDONS" "$H" r "$TMP/gr.lua"
run "GoldTrail: hidden AFK status"  "$H/test_goldafk.lua" "$ADDONS" "$H"
run "GoldTrail mini ticker"        "$H/test_goldticker.lua" "$ADDONS" "$H"
run "Journey path line style"     "$H/test_journeyline.lua" "$ADDONS" "$H"
run "MilkMan-ager leaves game frames alone" "$H/test_managertaint.lua" "$ADDONS" "$H"
run "Whatsit4 whole recipes"      "$H/test_whatsitrecipes.lua" "$ADDONS" "$H"
run "Whatsit4"                    "$H/test_whatsit.lua" "$ADDONS" "$H"
run "MemeBoard shuffle"        "$H/test_shuffle.lua" "$ADDONS" "$H"
run "old game functions missing"  "$H/test_missingglobals.lua" "$ADDONS" "$H"
run "FrameTune"                   "$H/test_frametune.lua" "$ADDONS" "$H"
run "FrameTune headroom & cap"   "$H/test_headroom.lua" "$ADDONS" "$H"
run "MemeBoard kill switch"       "$H/test_killswitch.lua" "$ADDONS" "$H"
run "MemeBoard sound file names"   "$H/test_soundnames.lua" "$ADDONS" "$H"
run "2.2.0 new parts, secret, keys, resizing" "$H/test_newparts.lua" "$ADDONS" "$H"
run "only the parts you chose"     "$H/test_choose_parts.lua" "$ADDONS" "$H"
run "OneBagSort"                  "$H/test_bagsort_part.lua" "$ADDONS/MilkSuite_BagSort" "$H"
run "Quest Journal"               "$H/test_journal_part.lua" "$ADDONS/MilkSuite_Journal" "$H"
run "Extras: games"               "$H/test_arcade_part.lua" "$ADDONS/MilkSuite_Arcade" "$H"
run "Extras: pinball"             "$H/test_pinball_part.lua" "$ADDONS/MilkSuite_Arcade" "$H"
run "saved log, session 1"        "$H/test_savedlog.lua" "$ADDONS" "$H" "" "$TMP/log1.lua"
run "saved log, session 2"        "$H/test_savedlog.lua" "$ADDONS" "$H" "$TMP/log1.lua" "$TMP/log2.lua"
run "upgrade: play on 1.4.0"      "$H/test_upgrade.lua" "$HERE/baseline/MilkSuite-1.4.0" "$H" "" "$TMP/up1.lua"
run "upgrade: load it on this version" "$H/test_upgrade.lua" "$ADDONS" "$H" "$TMP/up1.lua" "$TMP/up2.lua"
run "upgrade: and again"          "$H/test_upgrade.lua" "$ADDONS" "$H" "$TMP/up2.lua" "$TMP/up3.lua"
echo "----"; echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
