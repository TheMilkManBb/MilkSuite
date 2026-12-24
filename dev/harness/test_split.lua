-- Split layout + data safeguards.
-- lua5.1 test_split.lua <AddOns dir> <harness dir> <scenario>
--   scenarios: all | off | guard | warn | import
dofile(arg[2] .. "/mockwow.lua")
local scenario = arg[3] or "all"
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
local T0 = time()
UnitName = function() return "Milkman" end

local function points(n)
    local t = {}
    for i = 1, n do t[i] = { 1429, 0.1 + i / 1000, 0.2, i } end
    return t
end
local function goldChar(n)
    local ev = { { T0 - 90000, 1000, 0, "start" } }
    for i = 2, n do ev[i] = { T0 - 90000 + i * 60, 1000 + i, i, "loot" } end
    return { events = ev, segs = {}, notes = {}, name = "Milkman", realm = "Test Realm", money = 1000 + n }
end
local function triggers(n)
    local t = {}
    for i = 1, n do
        t[i] = { name = "T" .. i, enabled = true, type = "SLASH", param = "t" .. i, sound = "", channel = "Master",
                 image = "", size = "64", duration = 2, point = { "CENTER", 0, 0 }, cooldown = 0, chance = 100 }
    end
    return t
end

if scenario == "off" then
    ADDON_ENABLED.MilkSuite_GoldTrail = false
    ADDON_ENABLED.MilkSuite_MemeBoard = false
    MilkSuite_GoldDB = { version = 1, settings = {}, chars = { ["Milkman - Test Realm"] = goldChar(30) } }
    MilkSuite_MemeDB = { version = 2, lib = { sounds = {}, images = {} }, auto = { sounds = {}, images = {} },
                         hidden = { sounds = {}, images = {} }, triggers = triggers(25) }
elseif scenario == "guard" then
    MilkSuite_JourneyDB = { points = points(40), deaths = {}, markers = {}, recording = true }
    MilkSuite_MemeDB = { version = 2, lib = { sounds = {}, images = {} }, auto = { sounds = {}, images = {} },
                         hidden = { sounds = {}, images = {} }, triggers = triggers(25) }
    local tanks = {}
    for i = 1, 25 do tanks["tank" .. i] = true end
    MilkSuite_ThreatDB = { tanks = tanks }
    MilkSuite_GoldDB = { version = 1, settings = {}, chars = { ["Milkman - Test Realm"] = goldChar(30) } }
elseif scenario == "warn" then
    MilkSuiteDB = { dataCounts = { MilkSuite_GoldDB = 100, ["MilkSuite_JourneyDB@Milkman-Test Realm"] = 300 } }
    MilkSuite_GoldDB = { version = 1, settings = {}, chars = { ["Milkman - Test Realm"] = goldChar(10) } }
    MilkSuite_JourneyDB = { points = points(290), deaths = {}, markers = {}, recording = true }
elseif scenario == "import" then
    LEGACY_LOADED.GoldTrail = true
    LEGACY_LOADED.MemeBoard = true
    GoldTrailDB = { version = 1, settings = {}, chars = { ["Milkman - Test Realm"] = goldChar(2) } }
    MilkSuite_GoldDB = { version = 1, settings = {}, chars = { ["Milkman - Test Realm"] = goldChar(30) } }
    MemeBoardDB = { version = 2, lib = { sounds = {}, images = {} }, triggers = triggers(1) }
    -- MilkSuite has no MemeBoard data yet: this one is copied
end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN")
RunTimers()
Fire("PLAYER_ENTERING_WORLD", true, false)
Tick(0.6); Tick(0.6)

local function countModules() local n = 0 for _, m in pairs(Suite.modules) do if not m.hidden then n = n + 1 end end return n end
local function popup(key) for _, p in ipairs(POPUPS) do if p.key == key then return p end end end
local function GoldCount() return Suite:CountData("MilkSuite_GoldDB") end

if scenario == "all" then
    check(SPLIT, "split layout found")
    check(countModules() == #Suite.MODULE_ORDER, "every module addon loaded (" .. countModules() .. ")")
    for _, key in ipairs(Suite.MODULE_ORDER) do
        local st = Suite:ModuleAddonState(key)
        check(st.loaded and st.installed and st.willLoad, key .. ": loaded, installed, stays on")
    end
    Suite:Open("general"); Tick(0.6)
    -- find the AddOn-list button for GoldTrail's row and click it
    local btns = {}
    for _, f in ipairs(AllFrames()) do
        if f._kind == "Button" and f._text == "Turn off (reload)" and f:IsVisible() then btns[#btns + 1] = f end
    end
    check(#btns == #Suite.MODULE_ORDER, "a Turn off (reload) button per module (" .. #btns .. ")")
    POPUPS = {}
    Suite:SetModuleAddon("gold", false)
    check(ADDON_ENABLED.MilkSuite_GoldTrail == false and DISABLED and DISABLED[#DISABLED]:find("MilkSuite_GoldTrail:Milkman"),
        "turning GoldTrail off calls DisableAddOn for this character")
    check(popup("MILKSUITE_RELOAD"), "reload popup offered")
    check(not Suite:ModuleAddonState("gold").willLoad, "state: GoldTrail won't load next time")
    Suite:RefreshWindow(); Tick(0.6)
    check(AnyText("Turns off after a reload"), "row says it turns off after a reload")
    Suite:SetModuleAddon("gold", true)
    check(ADDON_ENABLED.MilkSuite_GoldTrail == true, "and back on with EnableAddOn")
    StaticPopupDialogs.MILKSUITE_RELOAD.OnAccept()
    check(RELOADED, "Reload now reloads")
    -- pointing at a tab pops up one of the pictures; leaving hides it
    Suite:Open("general"); Tick(0.1)
    local nav
    for _, f in ipairs(AllFrames()) do
        if f._kind == "Button" and f._parent == MilkSuiteFrame and f._text == "Debug" then nav = f end
    end
    check(nav, "found a tab button")
    nav._scripts.OnEnter(nav); Tick(0.2)
    local shown
    for _, o in ipairs(AllFrames()) do
        if o._kind == "Frame" and o._parent == MilkSuiteFrame and o:IsShown() and o.tex and tostring(o.tex._tex):find("Images\\pop_") then shown = o end
    end
    check(shown and shown:GetWidth() > 100, "a picture pops up over the tab (" .. tostring(shown and shown.tex._tex) .. ")")
    nav._scripts.OnLeave(nav)
    check(shown and not shown:IsShown(), "and goes away when the mouse leaves")
    MilkSuiteDB.tabPictures = false
    nav._scripts.OnEnter(nav)
    check(shown and not shown:IsShown(), "no picture when turned off on the General tab")
    MilkSuiteDB.tabPictures = true
    -- MemeBoard gets the pictures in its library, once
    local imgs = table.concat(MilkSuite_MemeDB.lib.images, ",")
    check(imgs:find("pop_cat.tga") and imgs:find("pop_dance.tga"), "MemeBoard library has the pictures: " .. imgs)
    for i = #MilkSuite_MemeDB.lib.images, 1, -1 do
        if MilkSuite_MemeDB.lib.images[i] == "pop_cat.tga" then table.remove(MilkSuite_MemeDB.lib.images, i) end
    end
    Suite.modules.meme.AfterImport()
    check(not table.concat(MilkSuite_MemeDB.lib.images, ","):find("pop_cat"), "a picture you removed from the library stays removed")

    -- every module TOC belongs to the MilkSuite group and depends on the core
    for _, folder in ipairs(ListAddonFolders()) do
        local toc = ReadToc(folder)
        if folder ~= "MilkSuite" then
            check(toc.fields.Dependencies == "MilkSuite" and toc.fields.Group == "MilkSuite", folder .. ": Group + Dependencies")
        end
    end

elseif scenario == "off" then
    check(not Suite.modules.gold and not Suite.modules.meme, "GoldTrail and MemeBoard not loaded")
    check(countModules() == #Suite.MODULE_ORDER - 2, "the others loaded")
    check(Suite:ModuleAddonState("gold").installed and not Suite:ModuleAddonState("gold").willLoad, "GoldTrail: installed, off")
    Suite:Open("gold"); Tick(0.6)
    check(MilkSuiteFrame:IsShown(), "window opens on General instead of a missing tab")
    check(AnyText("Off in the AddOn list"), "General tab lists the turned-off modules")
    local n0 = #CHAT
    Slash("/gold")
    local hint = false
    for i = n0 + 1, #CHAT do if CHAT[i]:find("turned off in the AddOn list") then hint = true end end
    check(hint, "/gold explains GoldTrail is off")
    Fire("PLAYER_LOGOUT")
    check(GoldCount() == 30, "GoldTrail's history kept while it's off (" .. tostring(GoldCount()) .. ")")
    check(#MilkSuite_MemeDB.triggers == 25, "MemeBoard triggers kept while it's off")
    Suite:SetModuleAddon("meme", true)
    check(ADDON_ENABLED.MilkSuite_MemeBoard == true, "turn MemeBoard on from the window")

elseif scenario == "guard" then
    -- a bug empties the journey by replacing its points table, and replaces the whole MemeBoard table
    MilkSuite_JourneyDB.points = {}
    MilkSuite_MemeDB = { triggers = {} }
    -- the player clears the tank list on purpose
    Suite:AllowShrink("MilkSuite_ThreatDB")
    wipe(MilkSuite_ThreatDB.tanks)
    -- a bug wipes the gold history in place (can't be undone in game)
    wipe(MilkSuite_GoldDB.chars)
    Fire("PLAYER_LOGOUT")
    check(#MilkSuite_JourneyDB.points >= 40, "journey points put back (" .. #MilkSuite_JourneyDB.points .. ")")
    check(#MilkSuite_MemeDB.triggers == 25, "MemeBoard table put back")
    check(next(MilkSuite_ThreatDB.tanks) == nil, "intentional clear (AllowShrink) left alone")
    local ev = MilkSuiteDB.guardEvents or {}
    check(#ev == 3, "3 guard events logged (" .. #ev .. ")")
    local inPlace
    for _, e in ipairs(ev) do if e.msg:find("gold history") and e.msg:find("could not be undone") then inPlace = true end end
    check(inPlace, "in-place wipe reported with the backup hint")
    check(MilkSuiteDB.dataCounts.MilkSuite_ThreatDB == 0, "counts saved for next load")
    -- next login shows what happened
    POPUPS = {}
    Suite:ReportDataProblems()
    check(popup("MILKSUITE_DATA"), "next login shows the data popup")
    Suite:ReportDataProblems()
    check(#POPUPS == 1, "...only once")

elseif scenario == "warn" then
    local p = popup("MILKSUITE_DATA")
    check(p and p.text:find("gold history") and p.text:find("100 at your last logout, 10 now"), "smaller-than-last-time warning for gold")
    check(p and not p.text:find("journey"), "small drops (300 -> 290) don't warn")

elseif scenario == "import" then
    check(GoldCount() >= 30, "MilkSuite's 30 gold entries not replaced by the old addon's 2 (" .. tostring(GoldCount()) .. ")")
    check(#MilkSuite_MemeDB.triggers == 1, "empty MemeBoard data was copied from the old addon")
    local kept
    for _, e in ipairs(MilkSuite_Log.entries) do if e.msg:find("kept MilkSuite's gold history") then kept = true end end
    check(kept, "the kept copy is logged")
end

out("Suite errors: " .. table.concat((function()
    local t = {}
    for _, e in ipairs(MilkSuite_Log and MilkSuite_Log.entries or {}) do
        if e.lv == "error" and e.src ~= "Data" and e.src ~= "Import" then t[#t + 1] = e.src .. ": " .. e.msg end
    end
    return t
end)(), " | "))
out("Harness errors: " .. #ERRORS)
for _, e in ipairs(ERRORS) do out("  " .. e) end
if #ERRORS > 0 then fails = fails + 1 end
out(fails == 0 and "ALL GOOD" or ("PROBLEMS: " .. fails .. " failed checks"))
