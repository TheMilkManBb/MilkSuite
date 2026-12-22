--[[
    MilkSuite - Threat Callouts module (core)
    Settings page and minimap button: ThreatCallouts_UI.lua
    A tank addon that calls out (yell / say / party / raid / whisper) the specific
    group member who has pulled aggro off you, or who is about to.

    Anti-spam design:
      * Only scans while you are in combat and in a group.
      * Only cares about mobs YOU are tanking (or were tanking a moment ago).
      * "Warning" fires once when a player crosses the warn threshold, and cannot
        fire again for that player on that mob until their threat drops back
        below the reset threshold (hysteresis).
      * Per-player cooldown + global cooldown between any two messages.
      * Other tanks (role / Main Tank assignment / your own list) are ignored.

    Settings: /tc  (opens MilkSuite on this tab)      Help: /tc help
]]

local ADDON_NAME = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("threat", {
    title = "Threat Callouts",
    icon  = "Interface\\Icons\\Ability_Defend",
})

------------------------------------------------------------------------
-- Defaults
------------------------------------------------------------------------
ns.DEFAULTS = {
    enabled          = true,
    channel          = "YELL",  -- YELL, SAY, PARTY, RAID, WHISPER, SELF
    whisperToo       = false,   -- also whisper the offender privately
    showLocal        = true,    -- also flash the alert on your own screen
    announceWarnings = true,    -- "about to pull" alerts
    announcePulls    = true,    -- "pulled aggro" alerts
    warnPct          = 90,      -- % of pull threshold that triggers a warning
    resetPct         = 70,      -- must drop below this to be warned again
    playerCooldown   = 20,      -- seconds before the same player is called out again
    globalCooldown   = 6,       -- seconds between ANY two callouts
    pullGlobalCD     = 2,       -- pulls are more important: shorter global CD
    scanInterval     = 0.5,     -- seconds between threat scans
    ignoreTanks      = true,    -- skip players flagged as tanks
    tanks            = {},      -- manual list of other tanks: [lowercase name] = true
    showMinimap      = true,    -- minimap button
    minimapAngle     = 200,     -- minimap button position (degrees)
}

ns.CHANNELS = { "YELL", "SAY", "PARTY", "RAID", "WHISPER", "SELF" }

-- Message templates. Tokens: %p = player name, %m = mob name, %n = threat %
ns.MSG_WARN = "%p - EASE UP! You're at %n% of my threat on %m!"
ns.MSG_PULL = "%p - YOU PULLED %m! Stop DPS and run to me!"

------------------------------------------------------------------------
-- State
------------------------------------------------------------------------
local db
local frame = CreateFrame("Frame")
local elapsedSince = 0
local inCombat = false

local tankingMobs = {}   -- [mobGUID] = last time (GetTime) the player was tanking it
local warnedState = {}   -- [memberGUID..":"..mobGUID] = true while still above reset threshold
local lastWarn    = {}   -- [memberGUID] = time of last warning
local lastPull    = {}   -- [memberGUID] = time of last pull callout
local lastAnyMsg  = -1e9

local TANK_MEMORY = 3    -- seconds we remember "I was tanking that mob"
local LOG_SIZE    = 5

ns.log = {}              -- recent callouts, newest first, shown in the window

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------
function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffff6600Threat Callouts:|r " .. tostring(msg))
end
local Print = ns.Print

-- Newer clients hide some combat values from addons ("secret values").
-- An addon may not test, compare or do maths on them, or it errors.
-- Safe(v) returns nil for a hidden value so the rest of the code just
-- treats it as "unknown".
local issecret = issecretvalue or function() return false end
local sawSecret = false
local function Safe(v)
    if issecret(v) then sawSecret = true; return nil end
    return v
end
ns.Safe = Safe

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

function ns.FormatMsg(template, playerName, mobName, pct)
    local s = template
    s = s:gsub("%%p", playerName or "?")
    s = s:gsub("%%m", mobName or "the mob")
    s = s:gsub("%%n", pct and tostring(math.floor(pct + 0.5)) or "?")
    return s
end
local FormatMsg = ns.FormatMsg

function ns.ResetToDefaults()
    local keepMinimap = db.showMinimap
    for k, v in pairs(ns.DEFAULTS) do
        if k ~= "tanks" then
            db[k] = (type(v) == "table") and {} or v
        end
    end
    db.showMinimap = keepMinimap  -- controlled by the General tab
end
ns.ResetSettings = ns.ResetToDefaults

-- MilkSuite hooks ------------------------------------------------------
function ns.IsEnabled() return db and db.enabled end
function ns.SetEnabled(v) if db then db.enabled = v and true or false; if ns.RefreshUI then ns.RefreshUI() end end end
function ns.FillDefaults() CopyDefaults(ns.DEFAULTS, db) end
function ns.AfterImport()
    ns.FillDefaults()
    db.windowPos, db.showOnLogin = nil, nil
    if ns.RefreshUI then ns.RefreshUI() end
end

local function IsOtherTank(unit)
    if not db.ignoreTanks then return false end
    local name = Safe(UnitName(unit))
    if name and db.tanks[name:lower()] then return true end
    if UnitGroupRolesAssigned and Safe(UnitGroupRolesAssigned(unit)) == "TANK" then return true end
    if GetPartyAssignment and Safe(GetPartyAssignment("MAINTANK", unit)) then return true end
    return false
end

-- Calls fn(unit) for every group member except yourself.
local function ForEachGroupMember(fn)
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local u = "raid" .. i
            if Safe(UnitExists(u)) and Safe(UnitIsUnit(u, "player")) == false then fn(u) end
        end
    elseif IsInGroup() then
        for i = 1, GetNumSubgroupMembers() do
            local u = "party" .. i
            if Safe(UnitExists(u)) then fn(u) end
        end
    end
end

local function AddLog(text)
    table.insert(ns.log, 1, { time = date("%H:%M:%S"), text = text })
    while #ns.log > LOG_SIZE do table.remove(ns.log) end
    if ns.OnLogUpdated then ns.OnLogUpdated() end
end

-- Used by the window's status line.
-- threatMode: "full"    = threat % readable (warnings + pull alerts)
--             "limited" = threat hidden, using mob targets (pull alerts only)
--             "hidden"  = nothing readable this fight
--             nil       = no fight scanned yet
ns.threatMode = nil

function ns.GetStatus()
    local now, count = GetTime(), 0
    for _, t in pairs(tankingMobs) do
        if now - t <= TANK_MEMORY then count = count + 1 end
    end
    return inCombat, count, ns.threatMode
end

------------------------------------------------------------------------
-- Sending messages
------------------------------------------------------------------------
local function GroupChannel()
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
    return nil
end

function ns.ShowLocal(msg)
    if db.showLocal and RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
    end
end
local ShowLocal = ns.ShowLocal

local function Send(msg, whisperTarget)
    AddLog(msg)
    local ch = db.channel

    if ch == "SELF" then
        Print(msg)
        ShowLocal(msg)
        return
    end

    -- Blizzard blocks addon SAY/YELL outside instances. Fall back to group chat.
    if (ch == "SAY" or ch == "YELL") and not IsInInstance() then
        ch = GroupChannel()
    elseif ch == "RAID" and not IsInRaid() then
        ch = GroupChannel()
    elseif ch == "PARTY" and not IsInGroup() then
        ch = nil
    end

    -- The game may refuse addon chat in combat; never let that throw errors.
    -- Newer clients moved SendChatMessage into C_ChatInfo.
    local SendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    local function Chat(text, chType, target)
        local ok = pcall(SendChat, text, chType, nil, target)
        if not ok and not ns.chatBlockedWarned then
            ns.chatBlockedWarned = true
            Print("|cffff4040The game blocked an addon chat message. Alerts will still show on your screen.|r")
        end
    end

    if ch == "WHISPER" then
        if whisperTarget then Chat(msg, "WHISPER", whisperTarget) end
    elseif ch then
        Chat(msg, ch)
        if db.whisperToo and whisperTarget then
            Chat(msg, "WHISPER", whisperTarget)
        end
    else
        Print(msg)
    end

    ShowLocal(msg)
end

------------------------------------------------------------------------
-- Alert logic
------------------------------------------------------------------------
local function TryAlert(kind, memberUnit, memberGUID, mobName, pct)
    local now = GetTime()
    local name = Safe(UnitName(memberUnit)) or "Someone"
    local whisperName = Safe(GetUnitName(memberUnit, true)) -- includes realm if cross-realm

    if kind == "PULL" then
        if not db.announcePulls then return false end
        if now - (lastPull[memberGUID] or -1e9) < db.playerCooldown then return false end
        if now - lastAnyMsg < db.pullGlobalCD then return false end
        lastPull[memberGUID] = now
        lastWarn[memberGUID] = now  -- no follow-up "warning" right after a pull call
        lastAnyMsg = now
        Send(FormatMsg(ns.MSG_PULL, name, mobName), whisperName)
        return true
    else
        if not db.announceWarnings then return false end
        if now - (lastWarn[memberGUID] or -1e9) < db.playerCooldown then return false end
        if now - lastAnyMsg < db.globalCooldown then return false end
        lastWarn[memberGUID] = now
        lastAnyMsg = now
        Send(FormatMsg(ns.MSG_WARN, name, mobName, pct), whisperName)
        return true
    end
end

------------------------------------------------------------------------
-- Scanning
------------------------------------------------------------------------
local mobList, mobSeen = {}, {}

local function AddMob(unit)
    if not Safe(UnitExists(unit)) then return end
    if Safe(UnitIsDeadOrGhost(unit)) then return end
    if Safe(UnitCanAttack("player", unit)) ~= true then return end
    if Safe(UnitPlayerControlled(unit)) then return end       -- ignore enemy players / pets
    if Safe(UnitAffectingCombat(unit)) == false then return end
    -- If the GUID is hidden we can't de-duplicate; key on the unit token instead.
    local key = Safe(UnitGUID(unit)) or ("unit:" .. unit)
    if not mobSeen[key] then
        mobSeen[key] = unit
        mobList[#mobList + 1] = unit
    end
end

local function CollectMobs()
    wipe(mobList)
    wipe(mobSeen)
    AddMob("target")
    AddMob("focus")
    AddMob("mouseover")
    for i = 1, 5 do AddMob("boss" .. i) end
    for i = 1, 40 do AddMob("nameplate" .. i) end
    ForEachGroupMember(function(u) AddMob(u .. "target") end)
end

-- Does this mob have `unit` as its current target? (true / false / nil = hidden)
local function MobTargets(mob, unit)
    if not Safe(UnitExists(mob .. "target")) then return false end
    return Safe(UnitIsUnit(mob .. "target", unit))
end

local pendingPull = {}   -- [memberKey..":"..mobKey] = time a target-based pull was first seen
local PULL_CONFIRM = 1.0 -- target-based pulls must last this long (ignores quick spell targets)
local modeThisFight      -- best data we managed to read this fight

local function NoteMode(mode)
    local rank = { hidden = 1, limited = 2, full = 3 }
    if not modeThisFight or rank[mode] > rank[modeThisFight] then modeThisFight = mode end
end

local function Scan()
    if not db.enabled or not IsInGroup() then return end
    local now = GetTime()

    CollectMobs()

    for _, mob in ipairs(mobList) do
        local mobKey  = Safe(UnitGUID(mob)) or ("unit:" .. mob)
        local mobName = Safe(UnitName(mob)) or "the mob"

        -- Am I tanking it? Threat API first, then "is it targeting me?".
        -- (nil from the threat API normally just means "not on its threat list";
        --  a *hidden* value is different and means we must use the fallback.)
        local rawMine = UnitDetailedThreatSituation("player", mob)
        local threatReadable = not issecret(rawMine)
        local iAmTanking
        if threatReadable then
            iAmTanking = rawMine and true or false
        else
            sawSecret = true
            iAmTanking = MobTargets(mob, "player")
        end

        if iAmTanking == nil then
            NoteMode("hidden")
        else
            NoteMode(threatReadable and "full" or "limited")
            if iAmTanking then tankingMobs[mobKey] = now end
        end

        local recentlyMine = tankingMobs[mobKey] and (now - tankingMobs[mobKey] <= TANK_MEMORY)

        if recentlyMine and iAmTanking ~= nil then
            ForEachGroupMember(function(u)
                if IsOtherTank(u) or Safe(UnitIsDeadOrGhost(u)) then return end
                local memberKey = Safe(UnitGUID(u)) or u
                local key = memberKey .. ":" .. mobKey

                local hasAggro, scaledPct, byTarget
                if threatReadable then
                    local t, _, pct = UnitDetailedThreatSituation(u, mob)
                    if not issecret(t) then
                        if t == nil then return end -- not on this mob's threat list
                        hasAggro, scaledPct = t, Safe(pct)
                    end
                end
                if hasAggro == nil then
                    hasAggro = MobTargets(mob, u)
                    byTarget = true
                end

                if hasAggro and not iAmTanking then
                    -- They took it from me. Target-based guesses must hold for a moment.
                    local confirmed = true
                    if byTarget then
                        pendingPull[key] = pendingPull[key] or now
                        confirmed = (now - pendingPull[key] >= PULL_CONFIRM)
                    end
                    if confirmed and TryAlert("PULL", u, memberKey, mobName) then
                        warnedState[key] = true
                    end
                else
                    pendingPull[key] = nil
                    if iAmTanking and scaledPct then
                        if scaledPct >= db.warnPct then
                            if not warnedState[key] then
                                if TryAlert("WARN", u, memberKey, mobName, scaledPct) then
                                    warnedState[key] = true
                                end
                            end
                        elseif scaledPct < db.resetPct then
                            warnedState[key] = nil
                        end
                    end
                end
            end)
        end
    end

    if modeThisFight then ns.threatMode = modeThisFight end

    -- Forget mobs we haven't tanked in a while.
    for k, t in pairs(tankingMobs) do
        if now - t > 30 then tankingMobs[k] = nil end
    end
end

local function ResetCombatState()
    wipe(tankingMobs)
    wipe(warnedState)
    wipe(pendingPull)
    -- Tell the player once per session if the game is hiding threat data.
    if modeThisFight and modeThisFight ~= "full" and not ns.modeWarned then
        ns.modeWarned = true
        if modeThisFight == "limited" then
            Print("|cffffd100The game hid threat numbers during that fight. \"About to pull\" warnings can't work "
                .. "while they're hidden; pull alerts used the mob's target instead.|r")
        else
            Print("|cffff4040The game hid all threat and target info during that fight, so no alerts were possible.|r")
        end
    end
    modeThisFight = nil
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
frame:SetScript("OnUpdate", function(_, elapsed)
    if not inCombat or not db then return end
    elapsedSince = elapsedSince + elapsed
    if elapsedSince < db.scanInterval then return end
    elapsedSince = 0
    local ok, err = pcall(Scan)
    if not ok then
        Suite:Error("Threat", "scan: " .. tostring(err))
        if not ns.scanErrorShown then
            ns.scanErrorShown = true
            Print("|cffff4040scan error (shown once, details on the MilkSuite Debug tab): " .. tostring(err) .. "|r")
        end
    end
end)

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")

frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        MilkSuite_ThreatDB = MilkSuite_ThreatDB or {}
        CopyDefaults(ns.DEFAULTS, MilkSuite_ThreatDB)
        db = MilkSuite_ThreatDB
        ns.db = db
        inCombat = InCombatLockdown()
        if ns.InitUI then Suite:SafeCall("Threat", ns.InitUI) end
        Suite:Log("Threat", "loaded")
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        elapsedSince = 0
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        ResetCombatState()
    end
end)

------------------------------------------------------------------------
-- Slash commands (the window covers everything; these are shortcuts)
------------------------------------------------------------------------
local VALID_CHANNELS = {}
for _, c in ipairs(ns.CHANNELS) do VALID_CHANNELS[c] = true end

local function Changed()
    if ns.RefreshUI then ns.RefreshUI() end
end

function ns.ToggleTank(name)
    if not name or name == "" then return end
    name = name:lower()
    if db.tanks[name] then
        Suite:AllowShrink("MilkSuite_ThreatDB")
        db.tanks[name] = nil; Print(name .. " removed from tank list.")
    else
        db.tanks[name] = true; Print(name .. " added to tank list.")
    end
    Changed()
end

function ns.RunTest()
    local mob = UnitName("target") or "Onyxia"
    local w = FormatMsg(ns.MSG_WARN, "Leeroy", mob, 94)
    local p = FormatMsg(ns.MSG_PULL, "Leeroy", mob)
    Print("Preview: " .. w)
    Print("Preview: " .. p)
    ShowLocal(p)
end

local function ShowHelp()
    Print("Commands:")
    Print("/tc  (or /tc open)  - open / close the settings (MilkSuite window)")
    Print("/tc on | off  - enable / disable")
    Print("/tc channel yell|say|party|raid|whisper|self")
    Print("/tc warn <50-99>  /tc reset <0-95>  /tc cd <sec>  /tc gcd <sec>")
    Print("/tc tank <name>  - add/remove an extra tank (never called out)")
    Print("/tc test  - preview the messages (only on your screen)")
end

SLASH_MILKSUITE_TC1 = "/tc"
SLASH_MILKSUITE_TC2 = "/threatcallouts"
SlashCmdList["MILKSUITE_TC"] = function(input)
    if not db then return end
    local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()

    if cmd == "" or cmd == "open" or cmd == "show" or cmd == "ui" or cmd == "window"
        or cmd == "config" or cmd == "options" then
        Suite:Toggle("threat")
    elseif cmd == "help" then
        ShowHelp()
    elseif cmd == "on" then
        db.enabled = true;  Print("enabled."); Changed()
    elseif cmd == "off" then
        db.enabled = false; Print("disabled."); Changed()
    elseif cmd == "channel" then
        local ch = rest:upper()
        if VALID_CHANNELS[ch] then
            db.channel = ch; Print("channel set to " .. ch .. "."); Changed()
        else
            Print("valid channels: yell, say, party, raid, whisper, self")
        end
    elseif cmd == "warn" then
        local n = tonumber(rest)
        if n and n >= 50 and n <= 99 then
            db.warnPct = n
            if db.resetPct >= n then db.resetPct = n - 10 end
            Print(("warn threshold %d%% (reset %d%%)."):format(db.warnPct, db.resetPct)); Changed()
        else Print("usage: /tc warn 50-99") end
    elseif cmd == "reset" then
        local n = tonumber(rest)
        if n and n >= 0 and n < db.warnPct then
            db.resetPct = n; Print(("reset threshold %d%%."):format(n)); Changed()
        else Print("usage: /tc reset <number below warn threshold>") end
    elseif cmd == "cd" then
        local n = tonumber(rest)
        if n and n >= 5 then db.playerCooldown = n; Print(("per-player cooldown %ds."):format(n)); Changed()
        else Print("usage: /tc cd <seconds, 5 or more>") end
    elseif cmd == "gcd" then
        local n = tonumber(rest)
        if n and n >= 1 then db.globalCooldown = n; Print(("global cooldown %ds."):format(n)); Changed()
        else Print("usage: /tc gcd <seconds, 1 or more>") end
    elseif cmd == "tank" then
        local name = rest ~= "" and rest or UnitName("target")
        if not name then Print("usage: /tc tank <name> (or target the player)"); return end
        ns.ToggleTank(name)
    elseif cmd == "test" then
        ns.RunTest()
    else
        ShowHelp()
    end
end

-- Settings page and minimap button: ThreatCallouts_UI.lua
