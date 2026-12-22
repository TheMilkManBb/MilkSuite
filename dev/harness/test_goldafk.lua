-- The game can hide the AFK status (a "secret value"). Any test of a real one is an
-- error, which plain Lua can't imitate, so this checks what GoldTrail does with it:
-- a hidden value must never be read as "AFK" or "not AFK", only skipped.
dofile(arg[2] .. "/mockwow.lua")
local HIDDEN = {}
local AFK = false
issecretvalue = function(v) return v == HIDDEN end
UnitIsAFK = function() return AFK end
UnitName = function() return "Milkman" end

local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN"); Fire("PLAYER_ENTERING_WORLD", true, false); RunTimers(); Tick(0.6)

local fails = 0
local function out(s) io.stdout:write(s .. "\n") end
local function check(c, w) if not c then fails = fails + 1 end; out((c and "ok:   " or "FAIL: ") .. w) end
local GT = Suite.modules.gold
check(GT.IsCounting(), "counting while not AFK")
AFK = HIDDEN; GT.Heartbeat()
check(GT.IsCounting(), "hidden after not AFK: still counting")
local n = #GT.char.events
MONEY = MONEY + 500; GT.Heartbeat()
check(#GT.char.events == n + 1, "the balance check still runs while hidden")
AFK = true; GT.Heartbeat()
check(not GT.IsCounting(), "AFK: paused")
AFK = HIDDEN; GT.Heartbeat()
check(not GT.IsCounting(), "hidden after AFK: still paused")
GT.db.settings.pauseAFK = false; GT.Heartbeat()
check(GT.IsCounting(), "pause turned off: counting")
GT.db.settings.pauseAFK = true; AFK = false; GT.Heartbeat()
check(GT.IsCounting(), "back from AFK: counting")
for _, e in ipairs(ERRORS) do out("  " .. e) end
out(fails == 0 and #ERRORS == 0 and next(Suite.errors) == nil and "ALL GOOD" or ("PROBLEMS: " .. fails))
