dofile(arg[2] .. "/mockwow.lua")
local scenario = arg[3] or "legacy"

if scenario == "legacy" then
    for _, n in ipairs({ "ThreatCallouts", "MilkMansBuffer", "MilkMan-ager", "MilkMansJourney", "MemeBoard" }) do LEGACY_LOADED[n] = true end
    ThreatCalloutsDB = { channel = "PARTY", warnPct = 85, tanks = { bob = true }, showOnLogin = true, showMinimap = true }
    MilkMansBufferDB = { channel = "SELF", delay = 12, disabled = { demo = true, thorns = true }, minimap = true }
    MilkMansBufferPlayers = { ["Bob-TestRealm"] = { class = "PRIEST", provides = { fort = true }, variant = {}, received = {} } }
    MilkManagerDB = { duration = 2.5, color = { 0, 1, 0 }, clickable = false }
    MilkMansJourneyDB = { points = { { 1429, 0.1, 0.1, 1, 1 }, { 1429, 0.2, 0.2, 2 } },
        deaths = { { idx = 2, t = 5, zone = "Duskwood", level = 30, killer = "Stitches", m = 1429, x = 0.2, y = 0.2 } },
        markers = {}, recording = true, markerCap = 5, minimap = { angle = 10, hide = false } }
    MemeBoardDB = { version = 2, lib = { sounds = { "test.ogg", "oof.ogg" }, images = { "smiley.tga" } },
        auto = { sounds = {}, images = {} }, hidden = { sounds = {}, images = {} },
        triggers = { { name = "Oof on death", enabled = true, type = "DEATH", param = "", sound = "oof.ogg", channel = "SFX",
                       image = "", size = "128", duration = 3, point = { "CENTER", 0, 120 }, cooldown = 0, chance = 100 },
                     { name = "Bruh", enabled = true, type = "SLASH", param = "bruh", sound = "bruh.ogg", channel = "Master",
                       image = "smiley.tga", size = "64", duration = 2, point = { "CENTER", 10, 20 }, cooldown = 0, chance = 100 } } }
    -- the old addon's Library.lua ran first (MemeBoard loads before MilkSuite)
    MemeBoard_MediaManifest = { sounds = { "bruh.ogg" }, images = {} }
end

local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN")
RunTimers()
Fire("PLAYER_ENTERING_WORLD", true, false)
Tick(0.6); Tick(0.6)

local fails = 0
local function check(cond, what)
    if not cond then fails = fails + 1; print("FAIL: " .. what) else io.write("ok: " .. what .. "\n") end
end
io.write = io.write  -- (print is captured into CHAT by the mock)
local out = function(s) io.stdout:write(s .. "\n") end
check = function(cond, what) if not cond then fails = fails + 1; out("FAIL: " .. what) else out("ok:   " .. what) end end

if scenario == "legacy" then
    check(MilkSuite_ThreatDB.channel == "PARTY" and MilkSuite_ThreatDB.warnPct == 85, "threat settings imported")
    check(MilkSuite_ThreatDB.tanks.bob, "threat tank list imported")
    check(MilkSuite_ThreatDB.playerCooldown == 20, "threat defaults filled after import")
    check(MilkSuite_ThreatDB.showMinimap == false, "threat own minimap button hidden by suite")
    check(MilkSuite_BufferDB.delay == 12 and MilkSuite_BufferDB.disabled.thorns, "buffer settings imported")
    check(MilkSuite_BufferPlayers["Bob-TestRealm"] and MilkSuite_BufferPlayers["Bob-TestRealm"].provides.fort, "buffer players imported")
    check(MilkSuite_BufferDB.minimap == false, "buffer own minimap hidden")
    check(MilkSuite_BufferDB.channel == nil and MilkSuite_BufferDB.showOnScreen == true and MilkSuite_BufferDB.whisper == false and MilkSuite_BufferDB.partyChat == false, "buffer 1.1 channel SELF -> outputs")
    check(MilkSuite_BufferDB.nearOnly == true and MilkSuite_BufferDB.sayChat == false, "buffer new defaults")
    check(MilkSuite_ManagerDB.duration == 2.5 and MilkSuite_ManagerDB.color[2] == 1 and MilkSuite_ManagerDB.enabled == true, "manager imported + enabled default")
    check(#MilkSuite_JourneyDB.points >= 2 and MilkSuite_JourneyDB.markerCap == 5, "journey imported")
    check(MilkSuite_JourneyDB.suiteImported, "journey marked imported")
    check(MilkSuite_JourneyDB.minimap.hide == true, "journey own minimap hidden")
    check(MilkSuite_JourneyDB.points ~= MilkMansJourneyDB.points, "journey deep-copied (not shared)")
    check(MilkSuiteDB.imported.threat and MilkSuiteDB.imported.buffer and MilkSuiteDB.imported.manager, "suite import flags")
    check(#MilkSuite_MemeDB.triggers == 2 and MilkSuite_MemeDB.triggers[1].sound == "oof.ogg", "memeboard triggers imported")
    check(MilkSuite_MemeDB.enabled == true, "memeboard enabled default after import")
    check(MilkSuite_MemeDB.auto.sounds["bruh.ogg"], "memeboard picked up the converter list on import")
    check(MilkSuiteDB.imported.meme, "memeboard import flag")
    check(POPUPS[1] and POPUPS[1].key == "MILKSUITE_LEGACY", "legacy popup shown")
    out("popup text: " .. (POPUPS[1] and POPUPS[1].text or "none"))
else
    check(#POPUPS == 0, "no legacy popup without old addons")
    check(MilkSuite_ThreatDB.channel == "YELL", "threat defaults")
    check(#MilkSuite_MemeDB.triggers == 2 and MilkSuite_MemeDB.lib.sounds[1] == "test.ogg", "memeboard defaults")
    check(MemeBoard_MediaManifest.starter, "starter Library.lua loaded")
end

-- Open the window and visit every tab, clicking everything on each.
Slash("/milk")
check(MilkSuiteFrame and MilkSuiteFrame:IsShown(), "window opens with /milk")

local function InWindow(f)
    local p = f
    while p do if p == MilkSuiteFrame then return true end p = p._parent end
end
local skip = { ["Reload UI"] = true, ["Turn off old addons & reload"] = true, ["Settings"] = true, ["Clear log"] = true, ["Open map & replay"] = true, Triggers = true, ["Sound & image library"] = true, Delete = true, General = true, Checks = true, Players = true }
local function ClickAll(tab)
    local frames = {}
    for _, f in ipairs(AllFrames()) do frames[#frames + 1] = f end
    local n = 0
    for _, f in ipairs(frames) do
        if f:IsVisible() and InWindow(f) and f._parent ~= MilkSuiteFrame and not skip[f._text] then
            if f._kind == "CheckButton" then
                for _ = 1, 2 do
                    f:SetChecked(not f:GetChecked())
                    local ok, err = pcall(f.Click, f); if not ok then ERRORS[#ERRORS + 1] = tab .. " check: " .. err end
                    n = n + 1
                end
            elseif f._kind == "Slider" then
                local ok, err = pcall(f.SetValue, f, 3); if not ok then ERRORS[#ERRORS + 1] = tab .. " slider: " .. err end
                n = n + 1
            elseif f._kind == "Button" and f._scripts.OnClick and f._text ~= "" then
                local ok, err = pcall(f.Click, f); if not ok then ERRORS[#ERRORS + 1] = tab .. " button '" .. tostring(f._text) .. "': " .. err end
                n = n + 1
                if not MilkSuiteFrame:IsShown() then Suite:Open(tab) end
            end
        end
    end
    return n
end

for _, tab in ipairs({ "general", "threat", "buffer", "manager", "journey", "meme", "debug" }) do
    Suite:Open(tab)
    Tick(0.6)
    local n = ClickAll(tab)
    Tick(0.6)
    out(("tab %-8s widgets clicked: %d"):format(tab, n))
end

-- Buffer sub-tabs (each one clicked separately)
for _, sub in ipairs({ "Checks", "Players", "General" }) do
    Suite:Open("buffer")
    for _, f in ipairs(AllFrames()) do
        if f._kind == "Button" and f._text == sub and f:IsVisible() and InWindow(f) and f._parent ~= MilkSuiteFrame then f:Click() end
    end
    Tick(0.6)
    out(("buffer/%-8s widgets clicked: %d"):format(sub, ClickAll("buffer/" .. sub)))
    Tick(2.5)
end

-- MemeBoard sub-tabs
for _, sub in ipairs({ "Sound & image library", "Triggers" }) do
    Suite:Open("meme")
    for _, f in ipairs(AllFrames()) do
        if f._kind == "Button" and f._text == sub and f:IsVisible() and InWindow(f) then f:Click() end
    end
    Tick(0.6)
    out(("meme/%-22s widgets clicked: %d"):format(sub, ClickAll("meme/" .. sub)))
end

-- MemeBoard firing
SOUNDS_PLAYED = {}
Slash("/mb play test"); Slash("/mb play bruh"); Slash("/mb play nothing")
Fire("PLAYER_DEAD")
out("sounds played: " .. table.concat(SOUNDS_PLAYED, " ; "))
check(#SOUNDS_PLAYED >= 1 and SOUNDS_PLAYED[1]:find("^Interface\\AddOns\\MilkSuite\\Media\\MemeBoard\\Sounds\\"), "memeboard plays from the MilkSuite media folder")
local before = #SOUNDS_PLAYED
Suite.modules.meme.SetEnabled(false)
Slash("/mb play test"); Fire("PLAYER_DEAD")
check(#SOUNDS_PLAYED == before, "memeboard off = silent")
Suite.modules.meme.SetEnabled(true)

-- Slash commands
for _, c in ipairs({ "/tc", "/tc help", "/tc test", "/tc channel say", "/tc warn 80", "/tc tank Alice",
    "/mmb", "/mmb status", "/mmb list", "/mmb debug", "/mmb who bob", "/mmb toggle fort",
    "/milkman", "/milkman help", "/milkman test", "/milkman click off", "/milkman off", "/milkman on", "/mmgr duration 2",
    "/mmj", "/mmj stats", "/mmj settings", "/mmj markers", "/mmj cap 4", "/journey toggle",
    "/mb", "/mb list", "/mb help", "/mb sound test", "/memeboard", "/milk meme", "/milk mb", "/milk debug", "/milk help", "/milk minimap", "/milk minimap", "/milk zzz", "/milk journey", "/milk" }) do
    Slash(c)
    Tick(0.6)
end
check(MilkSuite_ThreatDB.channel == "SAY" and MilkSuite_ThreatDB.tanks.alice, "threat slash commands work")
check(MilkSuite_JourneyDB.markerCap == 4, "journey slash cap works")
do
    local B = MilkSuite_BufferDB
    local w, p, sy, sc, n = B.whisper, B.partyChat, B.sayChat, B.showOnScreen, B.nearOnly
    for _, c in ipairs({ "/mmb whisper", "/mmb party", "/mmb say", "/mmb screen", "/mmb near", "/mmb status", "/mmj dots", "/mmj ontop", "/mmj debug", "/mmj test" }) do Slash(c); Tick(0.6) end
    check(B.whisper ~= w and B.partyChat ~= p and B.sayChat ~= sy and B.showOnScreen ~= sc and B.nearOnly ~= n, "buffer output toggles")
    check(MilkSuite_JourneyDB.drawMode == "dots" and MilkSuite_JourneyDB.onTop == true, "journey dots/ontop")
    Slash("/mmj dots"); Slash("/mmj ontop")
    check(MilkSuite_JourneyDB.drawMode == "lines" and MilkSuite_JourneyDB.onTop == false, "journey dots/ontop back")
    local lines = Suite.modules.buffer.GetStatusLines()
    check(lines[1]:find("Send by:"), "buffer status line: " .. lines[1])
end

-- Reset all
for _, p in ipairs(POPUPS) do end
StaticPopupDialogs["MILKSUITE_RESET_ALL"].OnAccept()
check(MilkSuite_ThreatDB.channel == "YELL" and MilkSuite_ThreatDB.tanks.alice, "reset all: threat defaults, tanks kept")
check(MilkSuite_BufferDB.delay == 8, "reset all: buffer defaults")
check(MilkSuite_ManagerDB.duration == 1, "reset all: manager defaults")
check(#MilkSuite_JourneyDB.points >= 2, "reset all: journey kept")
if scenario == "legacy" then
    check(next(MilkSuite_BufferPlayers) ~= nil, "reset all: players kept")
    DISABLED = nil
    StaticPopupDialogs["MILKSUITE_LEGACY"].OnAccept()
    check(DISABLED and #DISABLED == 5 and RELOADED, "legacy disable + reload: " .. table.concat(DISABLED or {}, ","))
end

-- second login: no re-import
out("")
out("Suite errors: ")
for k, v in pairs(Suite.errors) do out("  " .. k .. " = " .. v) end
out("Log:")
for _, l in ipairs(Suite.log) do out("  " .. l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
out("Harness errors: " .. #ERRORS)
for _, e in ipairs(ERRORS) do out("  " .. e) end
out("Chat (last 25):")
for i = math.max(1, #CHAT - 25), #CHAT do out("  " .. CHAT[i]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
out(fails == 0 and #ERRORS == 0 and next(Suite.errors) == nil and "ALL GOOD" or ("PROBLEMS: " .. fails .. " failed checks"))
