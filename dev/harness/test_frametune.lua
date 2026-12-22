-- FrameTune part: import, tab, monitor, auto tuning and restore.
-- lua5.1 test_frametune.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
LEGACY_LOADED.FrameTune = true
FrameTuneDB = { settings = { targetFPS = 75, hud = true, minimap = true, auto = false, pos = { "CENTER", "CENTER", 0, 0 } },
  profiles = { Mine = { saved = 1, values = { renderScale = "0.8" } }, Raid = { saved = 2, values = {} } },
  history = { { t = 1, cvar = "renderScale", from = "1", to = "0.8", why = "you" } } }

local Suite = LoadAddon()
local FT = Suite.modules.frametune
check(FT, "FrameTune part loaded")
-- every setting FrameTune knows exists in this fake client, at its highest
for name, it in pairs(FT.ITEMS) do
    local v = it.max or 1
    CVARS[name] = tostring(v); CVAR_DEFAULTS[name] = tostring(v)
    if it.raid then CVARS[it.raid] = tostring(v) end
end
CVARS.RAIDsettingsEnabled = "0"
CVARS.useMaxFPS = "0"   -- no cap, so the imported target (75) stays
local mine = {}
for k, v in pairs(CVARS) do mine[k] = v end

Fire("PLAYER_LOGIN"); RunTimers()
Fire("PLAYER_ENTERING_WORLD", true, false)
check(MilkSuite_FrameTuneDB.settings.targetFPS == 75, "settings copied from the old addon")
check(MilkSuite_FrameTuneDB.profiles.Mine and #MilkSuite_FrameTuneDB.history >= 1, "profiles and history copied")
check(FT.history == MilkSuite_FrameTuneDB.history, "history points at the imported table")
check(MilkSuite_FrameTuneDB.settings.minimap == false, "its own minimap button hidden (MilkSuite's replaces it)")
check(MilkSuite_FrameTuneHUD and MilkSuite_FrameTuneHUD:IsShown(), "overlay shown")

-- the monitor samples once a second
for _ = 1, 12 do Tick(1 / 30 * 31) end
check(FT.Monitor.last and FT.Monitor.last.world == 60, "monitor samples FPS and latency")
local st = FT.GetStatusLines()
check(st[1]:find("fps") and st[1]:find("Auto"), "status line: " .. st[1])

-- open the tab and visit every sub-tab, clicking everything except the Apply/Load/Default buttons
Slash("/ft")
check(MilkSuiteFrame:IsShown(), "/ft opens the MilkSuite window")
local function InWindow(f) local p = f while p do if p == MilkSuiteFrame then return true end p = p._parent end end
local skip = { Settings = true, ["Reload UI"] = true, Delete = true, Del = true, X = true,
    Start = true, ["Keep these"] = true }   -- Max quality: tested in test_headroom.lua
for _, e in ipairs(MilkSuite_Log.entries) do if e.lv == "error" then out("LOG: " .. e.src .. ": " .. e.msg) end end
for i = 1, 7 do
    FT.UI.SelectTab(i); Tick(0.2)
    local n = 0
    local frames = {}
    for _, f in ipairs(AllFrames()) do frames[#frames + 1] = f end
    for _, f in ipairs(frames) do
        local label = f._text ~= "" and f._text or (f.text and f.text._text) or ""
        if f:IsVisible() and InWindow(f) and f._kind == "Button" and f._scripts.OnClick and label ~= "" and not skip[label]
           and f._parent ~= MilkSuiteFrame and not tostring(label):find("^Turn ") then
            local ok, err = pcall(f.Click, f); if not ok then ERRORS[#ERRORS + 1] = "tab " .. i .. " '" .. tostring(label) .. "': " .. err end
            n = n + 1
            if os.getenv("SHOWCLICKS") then out("   " .. i .. ": " .. tostring(label)) end
            if not MilkSuiteFrame:IsShown() then Suite:Open("frametune"); FT.UI.SelectTab(i) end
        end
    end
    out("sub-tab " .. i .. ": clicked " .. n)
end
-- put the client back to "your" settings for the auto test
for k, v in pairs(mine) do CVARS[k] = v end
wipe(MilkSuite_FrameTuneDB.auto and MilkSuite_FrameTuneDB.auto.stack or {})

-- auto tuning: aim far too high so it lowers things, then turn it off
FT.S().targetFPS = 300
FT.Auto.SetEnabled(true)
for _ = 1, 40 do Tick(1.05) end
local changed = 0
for k, v in pairs(mine) do if CVARS[k] ~= v then changed = changed + 1 end end
check(changed > 0, "auto lowered " .. changed .. " setting(s) when FPS stayed under target")
FT.SetEnabled(false)
local back = true
for k, v in pairs(mine) do if CVARS[k] ~= v then back = false; out("  not back: " .. k .. " " .. CVARS[k] .. " vs " .. v) end end
check(back, "turning the part off puts your own settings back")
check(not MilkSuite_FrameTuneHUD:IsShown(), "overlay hidden while off")
check(FT.Monitor.frame == nil, "monitor stopped while off")
FT.SetEnabled(true)
for _ = 1, 40 do Tick(1.05) end
changed = 0
for k, v in pairs(mine) do if CVARS[k] ~= v then changed = changed + 1 end end
check(changed > 0, "back on: auto works again")
Fire("PLAYER_LOGOUT")
back = true
for k, v in pairs(mine) do if CVARS[k] ~= v then back = false end end
check(back, "logging out puts your own settings back")
check(not (MilkSuiteDB.guardEvents and #MilkSuiteDB.guardEvents > 0), "no saved-data guard events")
-- the profile Delete button counts as clearing on purpose
check(Suite:CountData("MilkSuite_FrameTuneDB") >= 3, "FrameTune data is counted by the guard")

out("Harness errors: " .. #ERRORS)
for _, e in ipairs(ERRORS) do out("  " .. e) end
local errs = {}
for _, e in ipairs(MilkSuite_Log.entries) do if e.lv == "error" and e.src ~= "Import" then errs[#errs + 1] = e.src .. ": " .. e.msg end end
out("Suite errors: " .. table.concat(errs, " | "))
if #ERRORS > 0 or #errs > 0 then fails = fails + 1 end
out(fails == 0 and "ALL GOOD" or ("PROBLEMS: " .. fails))
