dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
-- previous session data, as if loaded from disk
if arg[3] and arg[3] ~= "" then dofile(arg[3]) end
local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN"); RunTimers()
Fire("PLAYER_ENTERING_WORLD", (arg[3] or "") == "", (arg[3] or "") ~= "")
Tick(0.6)
local L = MilkSuite_Log
check(type(L) == "table" and L.id and #L.entries > 0, "saved log created: " .. #L.entries .. " lines, seq " .. L.seq)
local sid = L.nextSession - 1
local h = L.sessions[sid]
check(h and h.char == "Milkman" or (h and h.char), "session header: " .. (h and (tostring(h.char) .. " " .. tostring(h.realm) .. " " .. tostring(h.zone) .. " " .. tostring(h.how) .. " toc " .. tostring(h.toc)) or "none"))
-- repeated errors collapse
for i = 1, 5 do Suite:Error("Manager", "attempt to compare local 'spellName' (a secret string value)") ; Tick(1) end
local last = L.entries[#L.entries]
check(last.c == 5 and last.t2, "repeat error counted once with c=5")
-- uncaught Lua error from our files
geterrorhandler()("Interface/AddOns/MilkSuite/Modules/Manager.lua:291: attempt to compare")
geterrorhandler()("Interface/AddOns/SomeoneElse/x.lua:1: boom")
last = L.entries[#L.entries]
check(last.src == "Lua error" and last.msg:find("Manager.lua:291") and last.st, "uncaught MilkSuite Lua error saved with stack")
check(ERRORS_SHOWN == 2, "game's own error handler still called")
local seen = 0
for _, e in ipairs(L.entries) do if e.msg:find("SomeoneElse") then seen = seen + 1 end end
check(seen == 0, "other addons' errors ignored")
Fire("ADDON_ACTION_BLOCKED", "MilkSuite", "CastSpellByName()")
check(L.entries[#L.entries].src == "Blocked", "blocked action logged")
local okSeq = true
for i = 2, #L.entries do if L.entries[i].n <= L.entries[i-1].n then okSeq = false end end
check(okSeq, "numbers only go up")
check(not L.entries[1].msg:find("|c"), "color codes stripped")
WriteSavedVariables(arg[4], { "MilkSuiteDB", "MilkSuite_Log" })
out(fails == 0 and "ALL GOOD" or "PROBLEMS")
