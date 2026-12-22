--[[
    MilkSuite - Core.lua
    One addon that holds Threat Callouts, MilkMans Buffer, MilkMan-ager and
    MilkMan's Journey and MemeBoard as modules, with one settings window (/milk).

    This file: the module registry, the shared debug log, the suite's own
    settings, and copying settings over from the old separate addons.
]]

local ADDON_NAME, Suite = ...
_G.MilkSuite = Suite

Suite.NAME    = ADDON_NAME
Suite.TITLE   = "MilkSuite"
Suite.VERSION = "1.4.0"

Suite.modules = {}   -- [key] = the module's private namespace table
Suite.log     = {}   -- debug log lines, oldest first
Suite.errors  = {}   -- [source] = number of errors caught

-- Order of the module tabs in the window.
Suite.MODULE_ORDER = { "threat", "buffer", "manager", "journey", "meme", "gold", "whatsit" }

local LOG_MAX = 300
local SAVED_MAX = 1500   -- lines kept in MilkSuite_Log (the app collects them on each reload)

local DEFAULTS = {
    minimap       = { angle = 225, hide = false },  -- the MilkSuite minimap button
    moduleButtons = false,  -- also show each module's own minimap button
    openOnLogin   = false,
    scale         = 1,
    lastTab       = "general",
    debug         = false,  -- record debug lines in the log
    debugChat     = false,  -- also print debug lines and errors in chat
    saveLog       = true,   -- keep the log in MilkSuite_Log for the MilkSuite Log app
    imported      = {},     -- [module key] = true once settings were copied from the old addon
}
Suite.DEFAULTS = DEFAULTS

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------
local function CopyDefaults(src, dst)
    if type(dst) ~= "table" then dst = {} end
    for k, v in pairs(src) do
        if type(v) == "table" then
            dst[k] = CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end
Suite.CopyDefaults = CopyDefaults

local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = DeepCopy(x) end
    return t
end
Suite.DeepCopy = DeepCopy

function Suite:Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff40c0ffMilkSuite:|r " .. tostring(msg))
end

-- Returns a module's private namespace table (created the first time).
-- Every file of a module calls this with the same key, so they share it.
function Suite:Module(key, info)
    local ns = self.modules[key]
    if not ns then
        ns = { key = key, Suite = self }
        self.modules[key] = ns
    end
    if info then
        for k, v in pairs(info) do ns[k] = v end
    end
    return ns
end

------------------------------------------------------------------------
-- Debug log (shown on the Debug tab)
--   level "info"  : always recorded
--   level "debug" : only when debug logging is on
--   level "error" : always recorded and counted
------------------------------------------------------------------------
------------------------------------------------------------------------
-- Saved log (MilkSuite_Log in WTF\...\SavedVariables\MilkSuite.lua)
--   WoW writes it to disk on /reload, logout and exit. The MilkSuite Log
--   desktop app reads it each time and keeps everything in one file.
--   Every line has a number that only goes up (n), so the app can tell
--   which lines it already has and notice if some were pushed out.
------------------------------------------------------------------------
local saved            -- MilkSuite_Log once it's loaded
local early = {}       -- lines logged before the saved variables loaded
local session          -- this session's number

local function Clean(v)
    v = tostring(v)
    return (v:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function NewSavedLog(seq)
    local id = ("%d-%d-%04d"):format(time(), math.floor((GetTime() or 0) * 1000) % 1000000, math.random(0, 9999))
    return { id = id, seq = seq or 0, nextSession = 1, entries = {}, sessions = {} }
end

local function SaveLine(level, source, msg, stack)
    if not saved then
        early[#early + 1] = { level, source, msg, stack, time() }
        return
    end
    if Suite.db and Suite.db.saveLog == false then return end
    saved.seq = saved.seq + 1
    local e = { n = saved.seq, s = session, t = time(), lv = level, src = Clean(source), msg = Clean(msg) }
    if stack and stack ~= "" then e.st = Clean(stack) end
    local list = saved.entries
    list[#list + 1] = e
    while #list > SAVED_MAX do table.remove(list, 1) end
end

-- The same error again: count it on its saved line instead of adding one.
local function BumpSaved(source, msg)
    if not saved then return end
    source, msg = Clean(source), Clean(msg)
    local list = saved.entries
    for i = #list, math.max(1, #list - 50), -1 do
        local e = list[i]
        if e.s == session and e.src == source and e.msg == msg then
            e.c = (e.c or 1) + 1
            e.t2 = time()
            return
        end
    end
    SaveLine("error", source, msg)
end

local function StartSavedLog()
    if type(MilkSuite_Log) ~= "table" or type(MilkSuite_Log.entries) ~= "table" or not MilkSuite_Log.id then
        MilkSuite_Log = NewSavedLog()
    end
    saved = MilkSuite_Log
    saved.sessions = saved.sessions or {}
    saved.seq = saved.seq or 0
    session = saved.nextSession or 1
    saved.nextSession = session + 1
    local version, build, _, toc = GetBuildInfo()
    saved.sessions[session] = { start = time(), ver = Suite.VERSION, game = tostring(version),
                                build = tostring(build), toc = tonumber(toc) }
    -- forget headers of sessions that have no lines left
    local keep = {}
    for _, e in ipairs(saved.entries) do if e.s then keep[e.s] = true end end
    keep[session] = true
    for sid in pairs(saved.sessions) do if not keep[sid] then saved.sessions[sid] = nil end end
    for _, l in ipairs(early) do
        SaveLine(l[1], l[2], l[3], l[4])
        saved.entries[#saved.entries].t = l[5]
    end
    wipe(early)
end

-- Fill in who and where once the character is in the world.
local function SaveSessionInfo(isReload)
    local h = saved and saved.sessions[session]
    if not h then return end
    h.char = UnitName("player")
    h.realm = GetRealmName and GetRealmName() or nil
    h.class = select(2, UnitClass("player"))
    h.level = UnitLevel("player")
    h.zone = GetRealZoneText and GetRealZoneText() or nil
    if isReload ~= nil then h.how = isReload and "reload" or "login" end
end

-- Clear log button: start a new saved log (the app keeps what it already has).
function Suite:ClearSavedLog()
    local old = saved
    MilkSuite_Log = NewSavedLog(old and old.seq)   -- numbers keep going up
    saved = MilkSuite_Log
    saved.nextSession = old and old.nextSession or 1
    saved.sessions[session] = old and old.sessions[session] or nil
end

function Suite:SavedLogInfo()
    if not saved then return 0, 0 end
    return #saved.entries, saved.seq
end

function Suite:Log(source, msg, level, stack)
    level = level or "info"
    if level == "debug" and self.db and not self.db.debug then return end
    SaveLine(level, source, msg, stack)
    local color = (level == "error" and "|cffff5050") or (level == "debug" and "|cffaaaaaa") or "|cffffffff"
    local line = ("|cff888888%s|r |cffffd100[%s]|r %s%s|r"):format(
        date("%H:%M:%S"), tostring(source or "?"), color, tostring(msg))
    local log = self.log
    log[#log + 1] = line
    while #log > LOG_MAX do table.remove(log, 1) end
    if self.db and self.db.debugChat and level ~= "info" then
        DEFAULT_CHAT_FRAME:AddMessage("|cff40c0ffMilkSuite|r " .. line)
    end
    if self.OnLogChanged then pcall(self.OnLogChanged) end
end

function Suite:Debug(source, msg) self:Log(source, msg, "debug") end

-- The same error repeating (e.g. every scan) is counted but logged once.
local lastErr = {}
function Suite:Error(source, err, stack)
    self.errors[source] = (self.errors[source] or 0) + 1
    err = tostring(err)
    if lastErr[source] == err then BumpSaved(source, err); return end
    lastErr[source] = err
    self:Log(source, err, "error", stack)
end

------------------------------------------------------------------------
-- Lua errors that nothing caught (they also still show in the game's own
-- error popup, or BugSack). Only ours are logged.
------------------------------------------------------------------------
local function IsOurs(text)
    text = tostring(text)
    return text:find("AddOns[/\\]MilkSuite[/\\]") or text:find("'MilkSuite'") or text:find('"MilkSuite"')
end

local inHandler = false
local function InstallErrorHandler()
    if not geterrorhandler or not seterrorhandler then return end
    local old = geterrorhandler()
    seterrorhandler(function(msg, ...)
        if not inHandler then
            inHandler = true
            pcall(function()
                -- match on the message only: the stack always includes this handler
                if IsOurs(msg) then
                    local stack = debugstack and debugstack(3, 12, 0) or nil
                    Suite:Error("Lua error", msg, stack)
                end
            end)
            inHandler = false
        end
        if old then return old(msg, ...) end
    end)
end

-- pcall that records any error in the log under `source`.
function Suite:SafeCall(source, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then self:Error(source, tostring(err)) end
    return ok, err
end

-- Calls fn for every module, in tab order.
function Suite:EachModule(fn)
    for _, key in ipairs(self.MODULE_ORDER) do
        local ns = self.modules[key]
        if ns then fn(ns, key) end
    end
end

-- Shows or hides every module's own minimap button (General tab setting).
function Suite:ApplyModuleButtons()
    local show = self.db and self.db.moduleButtons
    self:EachModule(function(ns)
        if ns.SetMinimapShown then self:SafeCall(ns.title or ns.key, ns.SetMinimapShown, show) end
    end)
end

------------------------------------------------------------------------
-- The old separate addons
--   If one is still turned on, its saved settings are loaded too. The
--   first time that happens they're copied into MilkSuite, then the
--   player is offered to turn the old addons off and reload.
------------------------------------------------------------------------
Suite.LEGACY = {
    { key = "threat",  addon = "ThreatCallouts",  title = "Threat Callouts",
      vars = { { "ThreatCalloutsDB", "MilkSuite_ThreatDB" } } },
    { key = "buffer",  addon = "MilkMansBuffer",  title = "MilkMans Buffer",
      vars = { { "MilkMansBufferDB", "MilkSuite_BufferDB" }, { "MilkMansBufferPlayers", "MilkSuite_BufferPlayers" } } },
    { key = "manager", addon = "MilkMan-ager",    title = "MilkMan-ager",
      vars = { { "MilkManagerDB", "MilkSuite_ManagerDB" } } },
    { key = "journey", addon = "MilkMansJourney", title = "MilkMan's Journey", perChar = true,
      vars = { { "MilkMansJourneyDB", "MilkSuite_JourneyDB" } } },
    { key = "meme",    addon = "MemeBoard",       title = "MemeBoard",
      vars = { { "MemeBoardDB", "MilkSuite_MemeDB" } } },
    { key = "gold",    addon = "GoldTrail",       title = "GoldTrail",
      vars = { { "GoldTrailDB", "MilkSuite_GoldDB" } } },
    { key = "whatsit", addon = "Whatsit4",        title = "Whatsit4",
      vars = { { "WhatsitDB", "MilkSuite_WhatsitDB" } } },
}

local function IsAddOnLoadedSafe(name)
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not f then return false end
    local ok, loaded = pcall(f, name)
    return ok and loaded and true or false
end

function Suite:LoadedLegacy()
    local list = {}
    for _, L in ipairs(self.LEGACY) do
        if IsAddOnLoadedSafe(L.addon) then list[#list + 1] = L end
    end
    return list
end

local function AlreadyImported(L)
    if L.perChar then
        local t = _G[L.vars[1][2]]
        return type(t) == "table" and t.suiteImported
    end
    return Suite.db.imported[L.key]
end

local function MarkImported(L)
    if L.perChar then
        local t = _G[L.vars[1][2]]
        if type(t) == "table" then t.suiteImported = true end
    else
        Suite.db.imported[L.key] = true
    end
end

-- Copies settings from old addons that are loaded right now. The module
-- tables are filled in place, so the modules keep working with them.
-- Returns the titles of the modules that were imported.
function Suite:ImportLegacy()
    local done = {}
    for _, L in ipairs(self:LoadedLegacy()) do
        if not AlreadyImported(L) then
            local any = false
            for _, pair in ipairs(L.vars) do
                local old = _G[pair[1]]
                if type(old) == "table" then
                    local new = _G[pair[2]]
                    if type(new) ~= "table" then new = {}; _G[pair[2]] = new end
                    wipe(new)
                    for k, v in pairs(old) do new[k] = DeepCopy(v) end
                    any = true
                end
            end
            if any then
                local ns = self.modules[L.key]
                if ns and ns.AfterImport then self:SafeCall(L.title, ns.AfterImport) end
                done[#done + 1] = L.title
                self:Log("Import", "copied settings from " .. L.title .. " (" .. L.addon .. ")")
            end
            MarkImported(L)
        end
    end
    return done
end

function Suite:DisableLegacy()
    local disable = (C_AddOns and C_AddOns.DisableAddOn) or DisableAddOn
    local me = UnitName("player")
    for _, L in ipairs(self:LoadedLegacy()) do
        if disable then pcall(disable, L.addon, me) end
    end
    ReloadUI()
end

StaticPopupDialogs["MILKSUITE_LEGACY"] = {
    text = "%s",
    button1 = "Turn off & reload",
    button2 = "Not now",
    OnAccept = function() Suite:DisableLegacy() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function Suite:CheckLegacy(imported)
    local legacy = self:LoadedLegacy()
    if #legacy == 0 then return end
    local names = {}
    for _, L in ipairs(legacy) do names[#names + 1] = L.title end
    local list = table.concat(names, ", ")

    local text = "|cff40c0ffMilkSuite|r\n\nThese old addons are still turned on:\n|cffffd100" .. list .. "|r\n\n"
    if #imported > 0 then
        text = text .. "Their settings have been copied into MilkSuite.\n\n"
    end
    text = text .. "Turn them off for this character and reload? Otherwise both copies run and you get every callout twice."
    StaticPopup_Show("MILKSUITE_LEGACY", text)

    self:Print("|cffff8040the old addons are still on (" .. list .. "). Turn them off so they don't run twice.|r")
    self:Log("Import", "old addons still loaded: " .. list, "error")
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("ADDON_ACTION_BLOCKED")
ev:RegisterEvent("ADDON_ACTION_FORBIDDEN")
ev:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        MilkSuiteDB = CopyDefaults(DEFAULTS, MilkSuiteDB)
        Suite.db = MilkSuiteDB
        StartSavedLog()
        InstallErrorHandler()
        Suite:Log("Suite", "v" .. Suite.VERSION .. " loaded")
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- arg1 = first login, arg2 = /reload; both false when changing zones
        local how
        if arg2 then how = true elseif arg1 then how = false end
        pcall(SaveSessionInfo, how)
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if arg1 == ADDON_NAME then
            Suite:Error("Blocked", ("%s: the game blocked MilkSuite from calling %s"):format(event, tostring(arg2)))
        end
    elseif event == "PLAYER_LOGIN" then
        -- Wait one frame so every module has handled PLAYER_LOGIN first.
        C_Timer.After(0, function() Suite:OnLogin() end)
    end
end)

function Suite:OnLogin()
    local ok, imported = self:SafeCall("Import", self.ImportLegacy, self)
    if not ok then imported = {} end
    self:ApplyModuleButtons()
    if self.InitUI then self:SafeCall("Window", self.InitUI) end

    local msg = ("v%s loaded. Type |cffffff00/milk|r to open the settings."):format(self.VERSION)
    if #imported > 0 then msg = msg .. " Settings copied from: " .. table.concat(imported, ", ") .. "." end
    self:Print(msg)

    self:CheckLegacy(imported)
    if self.db.openOnLogin and self.Open then self:Open() end
end
