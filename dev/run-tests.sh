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
run "GoldTrail: same-name characters, All characters, sorting" "$H/test_goldsame.lua" "$ADDONS" "$H"
run "GoldTrail: last AH sale on tooltips" "$H/test_ahlast.lua" "$ADDONS" "$H"
run "Journey path line style"     "$H/test_journeyline.lua" "$ADDONS" "$H"
run "MilkMan-ager leaves game frames alone" "$H/test_managertaint.lua" "$ADDONS" "$H"
run "Whatsit4 whole recipes"      "$H/test_whatsitrecipes.lua" "$ADDONS" "$H"
run "Whatsit4"                    "$H/test_whatsit.lua" "$ADDONS" "$H"
run "Whatsit4 recipe panel: pictures and resizing" "$H/test_whatsitpanel.lua" "$ADDONS" "$H"
run "MemeBoard shuffle"        "$H/test_shuffle.lua" "$ADDONS" "$H"
run "old game functions missing"  "$H/test_missingglobals.lua" "$ADDONS" "$H"
run "FrameTune"                   "$H/test_frametune.lua" "$ADDONS" "$H"
run "FrameTune: busy places"     "$H/test_ftplaces.lua" "$ADDONS" "$H"
run "FrameTune: WoW in the background" "$H/test_ftbackground.lua" "$ADDONS" "$H"
run "FrameTune headroom & cap"   "$H/test_headroom.lua" "$ADDONS" "$H"
run "MemeBoard kill switch"       "$H/test_killswitch.lua" "$ADDONS" "$H"
run "MemeBoard sound file names"   "$H/test_soundnames.lua" "$ADDONS" "$H"
run "2.2.0 new parts, secret, keys, resizing" "$H/test_newparts.lua" "$ADDONS" "$H"
run "only the parts you chose"     "$H/test_choose_parts.lua" "$ADDONS" "$H"
run "OneBagSort"                  "$H/test_bagsort_part.lua" "$ADDONS/MilkSuite_BagSort" "$H"
run "Finder: the part"            "$H/test_finder_part.lua" "$ADDONS" "$H"
run "Finder: the starter list"   "$H/test_finder_starter.lua" "$ADDONS" "$H"
run "Finder: the item list"       "$H/test_finder_list.lua" "$ADDONS" "$H"
run "Finder: answers, quiet names, refusals (2.4.2)" "$H/test_finder_answers.lua" "$ADDONS" "$H"
run "Finder: items you have seen"  "$H/test_finder_seen.lua" "$ADDONS" "$H"
run "Finder: search order"         "$H/test_finder_search.lua" "$ADDONS" "$H"
run "Finder: the window"           "$H/test_finder_window.lua" "$ADDONS" "$H"
run "Finder: never floods the server" "$H/test_finder_gentle.lua" "$ADDONS" "$H"
run "Emote bar: the part"          "$H/test_emotes_part.lua" "$ADDONS" "$H"
run "Emote bar: the emote list"     "$H/test_emotes_list.lua" "$ADDONS" "$H"
run "Emote bar: button and bar"     "$H/test_emotes_bar.lua" "$ADDONS" "$H"
run "Emote bar: the wheel"          "$H/test_emotes_wheel.lua" "$ADDONS" "$H"
run "Emote bar: Edit and the tab"   "$H/test_emotes_edit.lua" "$ADDONS" "$H"
run "Quest Journal"               "$H/test_journal_part.lua" "$ADDONS/MilkSuite_Journal" "$H"
run "Quest Journal: same-name characters" "$H/test_journalsame.lua" "$ADDONS/MilkSuite_Journal" "$H"
run "Quest Journal: completed on top"     "$H/test_journaltop.lua" "$ADDONS/MilkSuite_Journal" "$H"
run "Extras: games"               "$H/test_arcade_part.lua" "$ADDONS/MilkSuite_Arcade" "$H"
run "Extras: pinball"             "$H/test_pinball_part.lua" "$ADDONS/MilkSuite_Arcade" "$H"
run "saved log, session 1"        "$H/test_savedlog.lua" "$ADDONS" "$H" "" "$TMP/log1.lua"
run "saved log, session 2"        "$H/test_savedlog.lua" "$ADDONS" "$H" "$TMP/log1.lua" "$TMP/log2.lua"
run "upgrade: play on 1.4.0"      "$H/test_upgrade.lua" "$HERE/baseline/MilkSuite-1.4.0" "$H" "" "$TMP/up1.lua"
run "upgrade: load it on this version" "$H/test_upgrade.lua" "$ADDONS" "$H" "$TMP/up1.lua" "$TMP/up2.lua"
run "upgrade: and again"          "$H/test_upgrade.lua" "$ADDONS" "$H" "$TMP/up2.lua" "$TMP/up3.lua"
run "app games: the arcade runs in the app" "$HERE/../app/test/test_arcade_runs.lua" "$HERE/.."
run "app games: sharing high scores with WoW" "$HERE/../app/test/test_score_sync.lua" "$HERE/.."
run "app games: Murloc Massacre weapons" "$HERE/../app/test/test_murloc_weapons.lua" "$HERE/.."
run "app games: co-op, a host and a friend" "$HERE/../app/test/test_coop.lua" "$HERE/.."
run "Mini Screen: the dot strip code" "$H/test_screenstrip.lua" "$ADDONS/MilkSuite_MiniScreen" "$H" "$TMP/strip_sample.txt"
run "Mini Screen: bags, gold and page, nothing lost" "$H/test_screenstate.lua" "$ADDONS/MilkSuite_MiniScreen" "$H"
run "Mini Screen: the part, strip, pages and button" "$H/test_screenpart.lua" "$ADDONS" "$H"
run "Stream Dock: the part, its strip, session, keys and place" "$H/test_dockpart.lua" "$ADDONS" "$H" "$TMP/dock_strip_sample.txt"
run "Consumables: the part, its filters, Best for me and prices" "$H/test_consumables_part.lua" "$ADDONS" "$H"
run "Consumables: the newer auction house tab and prices" "$H/test_consumables_newah.lua" "$ADDONS" "$H"
run "Price Check: scan, usual price and tooltip lines" "$H/test_prices_part.lua" "$ADDONS" "$H"
run "Price Check: crafting profit and stack value" "$H/test_prices_craft.lua" "$ADDONS" "$H"
run "A part the game hasn't found still answers its command" "$H/test_new_part_hint.lua" "$ADDONS" "$H"
run "Consumables: the built-in list from the game's tables" "$HERE/consumables/test_data.lua" "$ADDONS/MilkSuite_Consumables"
# Build the app first, so its checks always run on the code as it is now (never an old build).
if command -v dotnet >/dev/null && [ -d "$HERE/../app/src" ]; then
    if (cd "$HERE/../app/src" && dotnet build -c Release -o ../build > "$TMP/appbuild.log" 2>&1); then pass=$((pass+1)); echo "PASS  the app builds"
    else fail=$((fail+1)); echo "FAIL  the app builds"; grep -E " error " "$TMP/appbuild.log" | sort -u | head -10 | sed 's/^/      /'; fi
fi
# The app reads the very sample the addon's test just wrote (needs mono and a built app).
if command -v mono >/dev/null && [ -f "$HERE/../app/build/MilkSuiteLog.exe" ] && [ -f "$TMP/strip_sample.txt" ]; then
    if cmp -s "$TMP/strip_sample.txt" "$HERE/fixtures/strip_sample.txt" && (cd "$HERE/../app/build" && mono MilkSuiteLog.exe --striptest "$TMP/strip_sample.txt" > "$TMP/strip.log" 2>&1)
    then pass=$((pass+1)); echo "PASS  Mini Screen: the app reads the addon's strip"
    else fail=$((fail+1)); echo "FAIL  Mini Screen: the app reads the addon's strip (or dev/fixtures/strip_sample.txt is out of date)"; tail -5 "$TMP/strip.log"; fi
    if (cd "$HERE/../app/build" && mono MilkSuiteLog.exe --minitest "$TMP/strip_sample.txt" > "$TMP/mini.log" 2>&1)
    then pass=$((pass+1)); echo "PASS  Mini Screen: the app keeps the bags, live or not"
    else fail=$((fail+1)); echo "FAIL  Mini Screen: the app keeps the bags"; grep FAIL "$TMP/mini.log"; fi
    if (cd "$HERE/../app/build" && mono MilkSuiteLog.exe --icontest > "$TMP/icons.log" 2>&1)
    then pass=$((pass+1)); echo "PASS  Mini Screen: item icons looked up once"
    else fail=$((fail+1)); echo "FAIL  Mini Screen: item icons"; grep FAIL "$TMP/icons.log"; fi
    if (cd "$HERE/../app/build" && mono MilkSuiteLog.exe --goldtest > "$TMP/gold.log" 2>&1)
    then pass=$((pass+1)); echo "PASS  Mini Screen: the Gold page's history"
    else fail=$((fail+1)); echo "FAIL  Mini Screen: the Gold page's history"; grep FAIL "$TMP/gold.log"; fi
fi
# The mini screen page in a real browser (needs node and Playwright).
if command -v node >/dev/null && node -e "require('playwright')" 2>/dev/null; then
    if node "$HERE/ui-tests/mini.test.js" > "$TMP/miniui.log" 2>&1; then pass=$((pass+1)); echo "PASS  Mini Screen: the page (bags, gold, minimap)"
    else fail=$((fail+1)); echo "FAIL  Mini Screen: the page"; grep FAIL "$TMP/miniui.log"; tail -3 "$TMP/miniui.log"; fi
    if node "$HERE/ui-tests/mini-settings.test.js" > "$TMP/minisettings.log" 2>&1; then pass=$((pass+1)); echo "PASS  Mini Screen: the app's settings page"
    else fail=$((fail+1)); echo "FAIL  Mini Screen: the app's settings page"; grep FAIL "$TMP/minisettings.log"; tail -3 "$TMP/minisettings.log"; fi
fi
# Stream Dock (N4): the app's side, the plugin against a stand-in for VSD Craft (also on a file the
# app wrote), and the app's settings for it. Needs mono + a built app, node, and npm install in streamdock/.
if command -v mono >/dev/null && [ -f "$HERE/../app/build/MilkSuiteLog.exe" ] && [ -f "$TMP/dock_strip_sample.txt" ]; then
    cp "$HERE/fixtures/strip_sample.txt" "$TMP/strip_sample.txt" 2>/dev/null; cp "$HERE/fixtures/key_cases.txt" "$TMP/key_cases.txt"
    if cmp -s "$TMP/dock_strip_sample.txt" "$HERE/fixtures/dock_strip_sample.txt" && (cd "$HERE/../app/build" && mono MilkSuiteLog.exe --docktest "$TMP/dock_strip_sample.txt" "$TMP/dock_sample.json" > "$TMP/dock.log" 2>&1)
    then pass=$((pass+1)); echo "PASS  Stream Dock: the app reads the game's strip; its link, pictures and keys"
    else fail=$((fail+1)); echo "FAIL  Stream Dock: the app's link"; grep FAIL "$TMP/dock.log"; fi
fi
if command -v node >/dev/null && [ -d "$HERE/../streamdock/node_modules/ws" ]; then
    if (cd "$HERE/../streamdock" && DOCK_SAMPLE=$([ -f "$TMP/dock_sample.json" ] && echo "$TMP/dock_sample.json") node --test test/plugin.test.js test/keys.test.js test/inspector.test.js > "$TMP/dockplugin.log" 2>&1)
    then pass=$((pass+1)); echo "PASS  Stream Dock: the plugin's buttons and knobs"
    else fail=$((fail+1)); echo "FAIL  Stream Dock: the plugin"; grep -E "^not ok|Error" "$TMP/dockplugin.log" | head -5; fi
fi
if command -v node >/dev/null && node -e "require('playwright')" 2>/dev/null; then
    if node "$HERE/ui-tests/dock-settings.test.js" > "$TMP/docksettings.log" 2>&1; then pass=$((pass+1)); echo "PASS  Stream Dock: the app's settings"
    else fail=$((fail+1)); echo "FAIL  Stream Dock: the app's settings"; grep FAIL "$TMP/docksettings.log"; tail -3 "$TMP/docksettings.log"; fi
fi
# MilkSuite Phone (its own program and zip, in phone/)
if command -v dotnet >/dev/null && command -v mono >/dev/null; then
    PEXE="$TMP/phone/MilkSuite Phone.exe"
    if (cd "$HERE/../phone" && dotnet build -c Release -o "$TMP/phone" > "$TMP/phonebuild.log" 2>&1) && mono "$PEXE" --test "$TMP/phoneqr" > "$TMP/phone.log" 2>&1
    then pass=$((pass+1)); echo "PASS  MilkSuite Phone: web server, private code, QR code, WoW's files"
    else fail=$((fail+1)); echo "FAIL  MilkSuite Phone"; grep -E "FAIL| error " "$TMP/phone.log" "$TMP/phonebuild.log" | head -5; fi
    # the QR codes read back with a real reader, when one is installed
    if python3 -c "import cv2" 2>/dev/null; then
        if python3 - "$TMP/phoneqr" <<'PY'
import cv2, sys, os
d = sys.argv[1]; texts = open(os.path.join(d, 'qr.txt')).read().split('\n')
bad = [i for i, t in enumerate(texts) if t and cv2.QRCodeDetector().detectAndDecode(cv2.imread(os.path.join(d, 'qr%d.png' % i)))[0] != t]
sys.exit(1 if bad else 0)
PY
        then pass=$((pass+1)); echo "PASS  MilkSuite Phone: its QR codes scan"
        else fail=$((fail+1)); echo "FAIL  MilkSuite Phone: a QR code didn't scan"; fi
    fi
    if command -v node >/dev/null && node -e "require('playwright')" 2>/dev/null; then
        if node "$HERE/ui-tests/phone.test.js" > "$TMP/phonepage.log" 2>&1 && node "$HERE/ui-tests/phone-live.test.js" "$PEXE" >> "$TMP/phonepage.log" 2>&1
        then pass=$((pass+1)); echo "PASS  MilkSuite Phone: the phone page, and the real program serving it"
        else fail=$((fail+1)); echo "FAIL  MilkSuite Phone: the phone page"; grep FAIL "$TMP/phonepage.log"; tail -3 "$TMP/phonepage.log"; fi
    fi
fi
# MilkTable (a separate addon in extras/, shipped in the same zip)
if bash "$HERE/../extras/MilkTable-tests/run.sh" > "$TMP/milktable.log" 2>&1; then pass=$((pass+1)); echo "PASS  MilkTable: rules and window ($(tail -1 "$TMP/milktable.log"))"
else fail=$((fail+1)); echo "FAIL  MilkTable"; cat "$TMP/milktable.log"; fi
echo "----"; echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
