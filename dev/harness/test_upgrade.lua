-- Play a session on one version, save, then load the saved files on another.
-- lua5.1 test_upgrade.lua <AddOns dir> <harness dir> <in file or ""> <out file>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
UnitName = function() return "Milkman" end
local T0 = time()
local VARS = { "MilkSuiteDB", "MilkSuite_ThreatDB", "MilkSuite_BufferDB", "MilkSuite_BufferPlayers", "MilkSuite_ManagerDB",
               "MilkSuite_MemeDB", "MilkSuite_GoldDB", "MilkSuite_WhatsitDB", "MilkSuite_Log", "MilkSuite_JourneyDB" }
local fresh = (arg[3] or "") == ""
if fresh then
    -- a well-used 1.4.0 install
    local pts, ev, tanks, players, reag = {}, { { T0 - 90000, 1000, 0, "start" } }, {}, {}, {}
    for i = 1, 200 do pts[i] = { 1429, 0.1 + i / 1000, 0.2, i } end
    for i = 2, 120 do ev[i] = { T0 - 90000 + i * 60, 1000 + i, i, "loot" } end
    for i = 1, 30 do tanks["tank" .. i] = true end
    for i = 1, 40 do players["P" .. i .. "-Test Realm"] = { class = "PRIEST", provides = {}, variant = {}, received = {} } end
    for i = 1, 60 do reag[i] = { [1000 + i] = true } end
    MilkSuite_JourneyDB = { points = pts, deaths = { { idx = 5, t = 5, zone = "Duskwood", level = 30, killer = "Stitches", m = 1429, x = 0.2, y = 0.2 } },
                            markers = {}, recording = true }
    MilkSuite_GoldDB = { version = 1, settings = { periodHours = 24 }, chars = { ["Milkman - Test Realm"] =
        { events = ev, segs = {}, notes = { { t = T0 - 3000, text = "farm", g = 1100 } }, name = "Milkman", realm = "Test Realm", money = 1120 } } }
    MilkSuite_ThreatDB = { channel = "PARTY", tanks = tanks }
    MilkSuite_BufferPlayers = players
    MilkSuite_WhatsitDB = { settings = {}, reagents = reag, outputs = {}, known = { ["Milkman-Test Realm"] = { [2996] = true } } }
    MilkSuite_ManagerDB = { duration = 2.5 }
else
    dofile(arg[3])
end
local function snapshot()
    local s = {}
    s.points = #MilkSuite_JourneyDB.points
    local c = MilkSuite_GoldDB.chars["Milkman - Test Realm"]; s.gold = #c.events + #c.notes
    local n = 0 for _ in pairs(MilkSuite_ThreatDB.tanks) do n = n + 1 end; s.tanks = n
    n = 0 for _ in pairs(MilkSuite_BufferPlayers) do n = n + 1 end; s.players = n
    n = 0 for _ in pairs(MilkSuite_WhatsitDB.reagents) do n = n + 1 end; s.reagents = n
    s.duration = MilkSuite_ManagerDB.duration
    s.channel = MilkSuite_ThreatDB.channel
    return s
end
local before = snapshot()
local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN"); RunTimers()
Fire("PLAYER_ENTERING_WORLD", true, false)
Tick(0.6); Tick(60)
Fire("PLAYER_LOGOUT")
local after = snapshot()
out(("%s v%s: points %d->%d gold %d->%d tanks %d->%d players %d->%d reagents %d->%d"):format(
    SPLIT and "split" or "single", Suite.VERSION, before.points, after.points, before.gold, after.gold,
    before.tanks, after.tanks, before.players, after.players, before.reagents, after.reagents))
for _, k in ipairs({ "points", "gold", "tanks", "players", "reagents" }) do
    check(after[k] >= before[k] and before[k] > 0, k .. " kept")
end
check(after.duration == 2.5 and after.channel == "PARTY", "settings kept")
if not fresh then check(not (MilkSuiteDB.guardEvents and #MilkSuiteDB.guardEvents > 0), "no guard events") end
check(#ERRORS == 0, "no harness errors " .. table.concat(ERRORS, " | "))
WriteSavedVariables(arg[4], VARS)
out(fails == 0 and "ALL GOOD" or ("PROBLEMS: " .. fails))
