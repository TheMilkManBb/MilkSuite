--[[
    MilkSuite - Core.lua
    The core of MilkSuite. Each module (Threat Callouts, MilkMans Buffer,
    MilkMan-ager, MilkMan's Journey, MemeBoard, GoldTrail, Whatsit4) is its own
    small addon (MilkSuite_*) that needs this one, so each can be turned on or
    off in the game's AddOn list. They share one settings window (/milk).

    This file: the module registry, the shared debug log, the suite's own
    settings, copying settings over from the old separate addons, and the
    data safeguards (DATA below): this core addon owns every module's saved
    data, so turning a module off, splitting or updating never moves it.
]]

local ADDON_NAME, Suite = ...
_G.MilkSuite = Suite

Suite.NAME    = ADDON_NAME
Suite.TITLE   = "MilkSuite"
Suite.VERSION = "2.5.15"

Suite.modules = {}   -- [key] = the module's private namespace table
Suite.log     = {}   -- debug log lines, oldest first
Suite.errors  = {}   -- [source] = number of errors caught

-- Order of the module tabs in the window.
Suite.MODULE_ORDER = { "threat", "buffer", "manager", "journey", "meme", "gold", "whatsit", "frametune", "bagsort", "journal", "finder", "emotes", "screen", "dock", "consumables", "prices" }

-- Pictures that ship with MilkSuite in Media\MemeBoard\Images: they pop up
-- over a tab when you point at it, and MemeBoard gets them in its library.
Suite.PICTURES_DIR = "Interface\\AddOns\\MilkSuite\\Media\\MemeBoard\\Images\\"
Suite.TAB_PICTURES = { "pop_rockon.tga", "pop_cat.tga", "pop_cheers.tga", "pop_cringe.tga", "pop_shrug.tga", "pop_dance.tga" }

-- The addon (folder) each module lives in, and what to show for it when it's
-- turned off in the AddOn list and so isn't loaded.
Suite.MODULE_ADDONS = {
    threat  = { addon = "MilkSuite_Threat",    title = "Threat Callouts",   icon = "Interface\\Icons\\Ability_Defend", slash = { "/tc", "/threatcallouts" }, about = "Calls out players who pull aggro off you, or are about to." },
    buffer  = { addon = "MilkSuite_Buffer",    title = "MilkMans Buffer",   icon = "Interface\\Icons\\Ability_Warrior_BattleShout", slash = { "/mmb" }, about = "Asks the right player to fix missing buffs and debuffs." },
    manager = { addon = "MilkSuite_Manager",   title = "MilkMan-ager",      icon = "Interface\\Icons\\Ability_Warrior_PunishingBlow", slash = { "/milkman", "/mmgr" }, about = "Clickable cooldown icons, and a marquee when one is ready." },
    journey = { addon = "MilkSuite_Journey",   title = "MilkMan's Journey", icon = "Interface\\Icons\\INV_Misc_Map_01", slash = { "/mmj", "/journey" }, about = "Your path and deaths on the world map, with a replay." },
    meme    = { addon = "MilkSuite_MemeBoard", title = "MemeBoard",         icon = "Interface\\Icons\\INV_Misc_Drum_01", slash = { "/mb", "/memeboard" }, about = "Plays your own sounds and pictures when things happen." },
    gold    = { addon = "MilkSuite_GoldTrail", title = "GoldTrail",         icon = "Interface\\Icons\\INV_Misc_Coin_01", slash = { "/gold", "/goldtrail", "/gtrail" }, about = "Gold history, gold per hour, a graph and notes." },
    whatsit = { addon = "MilkSuite_Whatsit",   title = "Whatsit4",          icon = "Interface\\Icons\\INV_Misc_Note_01", slash = { "/whatsit", "/wsit" }, about = "Hold Shift over a reagent: which recipes use it." },
    frametune = { addon = "MilkSuite_FrameTune", title = "FrameTune",       icon = "Interface\\Icons\\INV_Gizmo_02", slash = { "/ft", "/tune", "/frametune" }, about = "FPS monitor, graphics tips and auto tuning." },
    bagsort = { addon = "MilkSuite_BagSort",   title = "OneBagSort",        icon = "Interface\\Icons\\INV_Misc_Bag_08", slash = { "/obs", "/bagsort" }, about = "Sorts one bag at a time, with a button on each bag." },
    journal = { addon = "MilkSuite_Journal",   title = "Quest Journal",     icon = "Interface\\Icons\\INV_Misc_Book_09", slash = { "/journal", "/qj", "/questjournal" }, about = "A pixel-art quest book: sort quests, see rewards, history." },
    finder  = { addon = "MilkSuite_Finder",    title = "Finder",            icon = "Interface\\Icons\\INV_Misc_Spyglass_03", slash = { "/find", "/finder" }, about = "Search every item in the game, with real tooltips." },
    emotes  = { addon = "MilkSuite_Emotes",    title = "Emote bar",         icon = "Interface\\Icons\\Spell_Holy_Silence", slash = { "/emotes", "/emotebar" }, about = "A small button with your favourite emotes, as a bar or a wheel." },
    dock    = { addon = "MilkSuite_Dock",       title = "Stream Dock",      icon = "Interface\\Icons\\INV_Misc_Gear_01", slash = { "/streamdock" }, about = "Your gold, XP, mail and game keys on a Stream Dock (N4), via the app." },
    prices = { addon = "MilkSuite_Prices", title = "Price Check", icon = "Interface\\Icons\\INV_Misc_Coin_02", slash = { "/prices" }, about = "Scan the auction house once; every tooltip shows the going price and whether to vendor or auction it." },
    consumables = { addon = "MilkSuite_Consumables", title = "Consumables", icon = "Interface\\Icons\\INV_Potion_32", slash = { "/consumables" }, about = "Every food, elixir, flask, potion and scroll, filtered for your class, with auction house prices." },
    screen  = { addon = "MilkSuite_MiniScreen", title = "Mini Screen",      icon = "Interface\\Icons\\INV_Misc_Spyglass_02", slash = { "/miniscreen" }, about = "Shows your bags and gold live on a small second screen, via the app." },
    -- not in MODULE_ORDER on purpose: no tab, no list entry, no command (the Easter egg)
    arcade  = { addon = "MilkSuite_Arcade",    title = "Extras",            icon = "Interface\\Icons\\INV_Drink_Milk_01", hidden = true },
}

local LOG_MAX = 300
local SAVED_MAX = 1500   -- lines kept in MilkSuite_Log (the app collects them on each reload)

local DEFAULTS = {
    minimap       = { angle = 225, hide = false },  -- the MilkSuite minimap button
    moduleButtons = false,  -- also show each module's own minimap button
    openOnLogin   = false,
    tabPictures   = true,   -- a picture pops up over a tab when you point at it
    scale         = 1,
    lastTab       = "general",
    debug         = false,  -- record debug lines in the log
    debugChat     = false,  -- also print debug lines and errors in chat
    saveLog       = true,   -- keep the log in MilkSuite_Log for the MilkSuite Log app
    imported      = {},     -- [module key] = true once settings were copied from the old addon
    dataCounts    = {},     -- records each saved table held at the last logout (see DATA)
    sizes         = {},     -- [window] = scale set with its resize grip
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

-- Gives a part's window a resize grip and puts back the size it had last time.
function Suite:Resizable(frame, key, minS, maxS)
    local sizes = self.db and self.db.sizes
    if not sizes then return end
    if sizes[key] then frame:SetScale(sizes[key]) end
    return self.W.ScaleGrip(frame, function() return sizes[key] or 1 end,
        function(s) sizes[key] = s end, minS, maxS)
end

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
    -- the core (AddOns\MilkSuite\) and every module (AddOns\MilkSuite_GoldTrail\ ...)
    return text:find("AddOns[/\\]MilkSuite[%w_]*[/\\]") or text:find("'MilkSuite[%w_]*'") or text:find('"MilkSuite[%w_]*"')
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
-- Module addons in the game's AddOn list
--   Turning one on or off there (or with the buttons on the General tab)
--   takes effect after a reload. It's done for the character you're playing,
--   the same as the AddOn list's default.
------------------------------------------------------------------------
local function AddOnCall(name, ...)
    local f = (C_AddOns and C_AddOns[name]) or _G[name]
    if not f then return false end
    return pcall(f, ...)
end

-- Will the addon load next time (for this character)? nil if unknown.
local function WillLoad(addon)
    local me = UnitName and UnitName("player")
    local ok, v
    if C_AddOns and C_AddOns.GetAddOnEnableState then
        ok, v = pcall(C_AddOns.GetAddOnEnableState, addon, me)
    end
    if not ok and GetAddOnEnableState then ok, v = pcall(GetAddOnEnableState, me, addon) end
    if not ok then return nil end
    if type(v) == "number" then return v > 0 end
    if type(v) == "boolean" then return v end
    return nil
end

-- { loaded, installed, willLoad } for a module key
function Suite:ModuleAddonState(key)
    local info = self.MODULE_ADDONS[key]
    if not info then return { loaded = self.modules[key] ~= nil, installed = true } end
    local st = { loaded = self.modules[key] ~= nil }
    local ok, name, title, _, _, reason = AddOnCall("GetAddOnInfo", info.addon)
    st.installed = st.loaded or (ok and (title ~= nil or (name ~= nil and reason ~= "MISSING")))
    st.willLoad = WillLoad(info.addon)
    if st.willLoad == nil then st.willLoad = st.loaded end
    return st
end

-- Separate addons that come in MilkSuite's zip. Not parts: no tab, no saved data in MilkSuite.
-- The All addons page lists them so you know they're there.
Suite.EXTRA_ADDONS = {
    { addon = "MilkTable", title = "MilkTable", slash = "MILKTABLE", icon = "Interface\\Icons\\INV_Misc_Dice_02",
      about = "Board, dice and card games with friends or the computer: Four in a Row, Tic-tac-toe, Five Dice, Wild Cards, Rock Paper Scissors. /table" },
}

-- installed: in the AddOns folder; loaded: running now; willLoad: ticked in the AddOns list
function Suite:AddonState(addon)
    local st = {}
    local ok, loaded = AddOnCall("IsAddOnLoaded", addon)
    st.loaded = ok and loaded and true or false
    local ok2, name, title, _, _, reason = AddOnCall("GetAddOnInfo", addon)
    st.installed = st.loaded or (ok2 and (title ~= nil or (name ~= nil and reason ~= "MISSING"))) or false
    st.willLoad = WillLoad(addon)
    return st
end

function Suite:SetModuleAddon(key, on)
    local info = self.MODULE_ADDONS[key]
    if not info then return end
    local me = UnitName and UnitName("player")
    AddOnCall(on and "EnableAddOn" or "DisableAddOn", info.addon, me)
    self:Log("Suite", ("%s %s in the AddOn list (after a reload)"):format(info.title, on and "turned on" or "turned off"))
    if StaticPopup_Show then StaticPopup_Show("MILKSUITE_RELOAD", info.title .. (on and " turns on" or " turns off")) end
    if self.RefreshWindow then self:RefreshWindow() end
end

StaticPopupDialogs["MILKSUITE_RELOAD"] = {
    text = "|cff40c0ffMilkSuite|r: %s after a reload.\n\nReload now?",
    button1 = "Reload now",
    button2 = "Later",
    OnAccept = function() ReloadUI() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- The parts whose folders are in AddOns (loaded or turned off), in tab order.
-- A part that isn't installed is left out everywhere except the
-- "All MilkSuite addons" list: you choose your parts in the MilkSuite app.
function Suite:InstalledParts()
    local list = {}
    for _, key in ipairs(self.MODULE_ORDER) do
        if self.modules[key] or self:ModuleAddonState(key).installed then list[#list + 1] = key end
    end
    return list
end

-- A part the game hasn't found (a folder added while WoW was running: WoW only looks for new
-- addons when it starts, not on a /reload) still answers its commands, saying what to do.
function Suite:AddMissingModuleCommands()
    for _, key in ipairs(self.MODULE_ORDER) do
        local info = self.MODULE_ADDONS[key]
        if info and info.slash and not self.modules[key] and not self:ModuleAddonState(key).installed then
            local id = "MILKSUITE_MISSING_" .. key:upper()
            local taken = false
            for _, cmd in ipairs(info.slash) do
                for k in pairs(SlashCmdList) do
                    for i = 1, 5 do if _G["SLASH_" .. k .. i] == cmd then taken = true end end
                end
            end
            if not taken and not SlashCmdList[id] then
                for i, cmd in ipairs(info.slash) do _G["SLASH_" .. id .. i] = cmd end
                SlashCmdList[id] = function()
                    self:Print(info.title .. " isn't in the game's AddOn list yet. If you just installed it, quit WoW completely and start it again (a /reload doesn't find new addons), then check it's ticked in the AddOn list.")
                end
            end
        end
    end
end

-- A module that's installed but turned off still answers its chat commands with a hint.
function Suite:AddOffModuleCommands()
    for _, key in ipairs(self:InstalledParts()) do
        local info = self.MODULE_ADDONS[key]
        if info and not self.modules[key] and info.slash then
            local id = "MILKSUITE_OFF_" .. key:upper()
            if not SlashCmdList[id] then
                for i, cmd in ipairs(info.slash) do _G["SLASH_" .. id .. i] = cmd end
                SlashCmdList[id] = function()
                    self:Print(info.title .. " is turned off in the AddOn list. Turn it on on the General tab (needs a reload).")
                    if self.Open then self:Open("general") end
                end
            end
        end
    end
end

------------------------------------------------------------------------
-- Saved data and its safeguards
--
-- DATA lists every SavedVariable MilkSuite has ever shipped. Rules (the
-- developer tests check them before every release):
--   * Only MilkSuite.toc (this core addon) declares SavedVariables. Module
--     addons never do: WoW keeps each addon's saved data in its own file, so
--     a module declaring its own would start from an empty file.
--   * Never remove or rename an entry, here or in MilkSuite.toc. Data that is
--     no longer used stays listed (retired = true) so WoW keeps loading it.
--   * A new module adds its tables here and to MilkSuite.toc before it ships.
--     `count` says how many records the player would hate to lose; `paths`
--     are the tables holding them.
--   * Anything that deletes those records on purpose (the player clicked
--     Clear, history older than N days) calls Suite:AllowShrink(var) first.
--
-- What the guard does:
--   * At load it notes each table and how many records it holds. If that is
--     far fewer than at the last logout, it warns (an older file was loaded).
--   * At logout, if records dropped by half or more without AllowShrink, it
--     puts back any table that was swapped out and logs an error that is shown
--     at the next login. (A table emptied in place can't be put back here:
--     the MilkSuite Log app keeps backups of the saved-data files for that.)
--   * Copying from an old addon never replaces records MilkSuite already has.
------------------------------------------------------------------------
local function Keys(t)
    local n = 0
    if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
    return n
end
local function Len(t) return type(t) == "table" and #t or 0 end

Suite.DATA = {
    { var = "MilkSuiteDB",             module = "core",    what = "MilkSuite settings" },
    { var = "MilkSuite_Log",           module = "core",    what = "saved log" },
    { var = "MilkSuite_ThreatDB",      module = "threat",  what = "tank list names",
      count = function(t) return Keys(t.tanks) end, paths = { "tanks" } },
    { var = "MilkSuite_BufferDB",      module = "buffer",  what = "Buffer settings" },
    { var = "MilkSuite_BufferPlayers", module = "buffer",  what = "remembered players",
      count = function(t) return Keys(t) end, paths = {} },
    { var = "MilkSuite_ManagerDB",     module = "manager", what = "MilkMan-ager settings" },
    { var = "MilkSuite_JourneyDB",     module = "journey", what = "journey steps, deaths and icons", perChar = true,
      count = function(t) return Len(t.points) + Len(t.deaths) + Len(t.markers) end,
      paths = { "points", "deaths", "markers" } },
    { var = "MilkSuite_MemeDB",        module = "meme",    what = "MemeBoard triggers",
      count = function(t) return Len(t.triggers) end, paths = { "triggers" } },
    { var = "MilkSuite_GoldDB",        module = "gold",    what = "gold history entries and notes",
      count = function(t)
          local n = 0
          if type(t.chars) == "table" then
              for _, c in pairs(t.chars) do
                  if type(c) == "table" then n = n + Len(c.events) + Len(c.notes) end
              end
          end
          return n
      end, paths = { "chars" } },
    { var = "MilkSuite_FrameTuneDB",   module = "frametune", what = "FrameTune profiles, change history and busy-place logs",
      count = function(t) return Keys(t.profiles) + Len(t.history) + Keys(t.places) end, paths = { "profiles", "history", "places" } },
    { var = "MilkSuite_WhatsitDB",     module = "whatsit", what = "scanned, known and discovered recipes",
      count = function(t)
          local n = Keys(t.reagents) + Keys(t.recipes)
          if type(t.known) == "table" then for _, k in pairs(t.known) do n = n + Keys(k) end end
          return n
      end, paths = { "reagents", "outputs", "known", "recipes" } },
    { var = "MilkSuite_BagSortDB",     module = "bagsort", what = "OneBagSort settings" },
    { var = "MilkSuite_JournalDB",     module = "journal", what = "Quest Journal history",
      count = function(t)
          local n = 0
          if type(t.chars) == "table" then
              for _, c in pairs(t.chars) do if type(c) == "table" then n = n + Len(c.history) end end
          end
          return n
      end, paths = { "chars", "backup", "xp" } },
    { var = "MilkSuite_FinderDB",      module = "finder",  what = "Finder's item names and the items you've seen",
      count = function(t) return Keys(t.names) + Keys(t.seen) end, paths = { "names", "kinds", "seen" } },
    { var = "MilkSuite_EmotesDB",      module = "emotes",  what = "Emote bar's chosen emotes",
      count = function(t) return Len(t.chosen) end, paths = { "chosen" } },
    { var = "MilkSuite_ScreenDB",      module = "screen",  what = "Mini Screen settings" },
    { var = "MilkSuite_DockDB",        module = "dock",    what = "Stream Dock settings and this session" },
    { var = "MilkSuite_ConsumablesDB", module = "consumables", what = "Consumables prices and filters",
      count = function(t) local n = 0; if type(t.prices) == "table" then for _, r in pairs(t.prices) do n = n + Keys(r) end end return n end, paths = { "prices" } },
    { var = "MilkSuite_PricesDB",      module = "prices",  what = "Price Check's auction house prices",
      count = function(t) local n = 0; if type(t.realms) == "table" then for _, r in pairs(t.realms) do if type(r) == "table" then n = n + Keys(r.items) end end end return n end, paths = { "realms" } },
    { var = "MilkSuite_ArcadeDB",      module = "arcade",  what = "Extras high scores",
      count = function(t)
          local n = 0
          if type(t.scores) == "table" then for _, s in pairs(t.scores) do n = n + Len(s) end end
          return n
      end, paths = { "scores" } },
}
Suite.DATA_BY_VAR = {}
for _, d in ipairs(Suite.DATA) do Suite.DATA_BY_VAR[d.var] = d end

local GUARD_MIN  = 20    -- ignore tables with fewer records than this
local GUARD_DROP = 0.5   -- "shrank" = less than half of what it was

function Suite:CountData(var, t)
    local d = self.DATA_BY_VAR[var]
    if not (d and d.count) then return nil end
    t = t == nil and _G[var] or t
    if type(t) ~= "table" then return 0 end
    local ok, n = pcall(d.count, t)
    return ok and n or 0
end

local function CountKey(d)
    if not d.perChar then return d.var end
    local name, realm = UnitName and UnitName("player"), GetRealmName and GetRealmName()
    return d.var .. "@" .. tostring(name) .. "-" .. tostring(realm)
end

local loadState, allowShrink, loadWarnings = {}, {}, {}

-- A module is about to delete records because the player asked (or a
-- "keep N days" setting). The logout guard leaves this table alone.
function Suite:AllowShrink(var) allowShrink[var] = true end

-- Called once, when WoW has just read the saved-data files.
function Suite:SnapshotData()
    local last = self.db.dataCounts
    for _, d in ipairs(self.DATA) do
        if d.count then
            local t = _G[d.var]
            local n = self:CountData(d.var, t)
            if type(t) == "table" then
                local st = { ref = t, count = n, paths = {} }
                for _, p in ipairs(d.paths) do st.paths[p] = t[p] end
                loadState[d.var] = st
            end
            local before = last[CountKey(d)]
            if before and before >= GUARD_MIN and n < before * GUARD_DROP then
                loadWarnings[#loadWarnings + 1] = ("%s: %d at your last logout, %d now"):format(d.what, before, n)
            end
        end
    end
end

-- PLAYER_LOGOUT: last chance before WoW writes the files.
function Suite:GuardData()
    local db = self.db
    for _, d in ipairs(self.DATA) do
        local st = loadState[d.var]
        if d.count and st and not allowShrink[d.var] then
            local now = self:CountData(d.var)
            if st.count >= GUARD_MIN and now < st.count * GUARD_DROP then
                local fixed = false
                local t = _G[d.var]
                if t ~= st.ref and self:CountData(d.var, st.ref) > now then
                    _G[d.var] = st.ref          -- the whole table was replaced or removed
                    fixed = true
                elseif type(t) == "table" then
                    for p, ref in pairs(st.paths) do
                        if type(ref) == "table" and t[p] ~= ref then t[p] = ref; fixed = true end
                    end
                end
                local after = self:CountData(d.var)
                local msg = ("%s dropped from %d to %d during this session without you clearing them"):format(d.what, st.count, now)
                msg = msg .. (fixed and after > now and ("; put back %d of them before saving."):format(after) or
                    "; it could not be undone in game. The MilkSuite Log app has backups (Data backups > Restore).")
                self:Error("Data", msg)
                db.guardEvents = db.guardEvents or {}
                table.insert(db.guardEvents, { t = time(), msg = msg })
            end
        end
    end
    -- what was saved, for the check at the next load
    for _, d in ipairs(self.DATA) do
        if d.count then db.dataCounts[CountKey(d)] = self:CountData(d.var) end
    end
end

-- At login: tell the player about anything the guard found.
function Suite:ReportDataProblems()
    local lines = {}
    for _, w in ipairs(loadWarnings) do lines[#lines + 1] = w end
    if #loadWarnings > 0 then
        self:Error("Data", "less saved data than at the last logout: " .. table.concat(loadWarnings, "; "))
    end
    for _, e in ipairs(self.db.guardEvents or {}) do
        if not e.shown then lines[#lines + 1] = "Last time: " .. e.msg; e.shown = true end
    end
    if #lines == 0 then return end
    for _, l in ipairs(lines) do self:Print("|cffff8040" .. l .. "|r") end
    if #loadWarnings > 0 then
        self:Print("|cffff8040If you didn't put back an older backup yourself, open the MilkSuite Log app > Data backups and restore one before you log out.|r")
    end
    if StaticPopup_Show then
        StaticPopup_Show("MILKSUITE_DATA", table.concat(lines, "\n\n"))
    end
end

StaticPopupDialogs["MILKSUITE_DATA"] = {
    text = "|cff40c0ffMilkSuite|r: some saved data looks smaller than it should be.\n\n%s\n\nIf you didn't clear it or put back an older backup yourself, the MilkSuite Log app can restore a backup (Data backups > Restore). Do that before you log out.",
    button1 = OKAY or "OK",
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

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
    { key = "frametune", addon = "FrameTune",     title = "FrameTune",
      vars = { { "FrameTuneDB", "MilkSuite_FrameTuneDB" } } },
    -- the test builds that came before these joined the suite
    { key = "bagsort", addon = "OneBagSort",      title = "OneBagSort",
      vars = { { "OneBagSortDB", "MilkSuite_BagSortDB" } } },
    { key = "journal", addon = "MilkJournal",     title = "Quest Journal",
      vars = { { "MilkJournalDB", "MilkSuite_JournalDB" } } },
    { key = "arcade",  addon = "MilkArcade",      title = "MilkArcade",
      vars = { { "MilkArcadeDB", "MilkSuite_ArcadeDB" } } },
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
                    local have = self:CountData(pair[2], new)
                    if have and have > 2 then
                        -- MilkSuite already has records here: never replace them
                        self:Log("Import", ("kept MilkSuite's %s (%d); %s's copy was left in its own file"):format(
                            self.DATA_BY_VAR[pair[2]].what, have, L.title), "error")
                    else
                        if type(new) ~= "table" then new = {}; _G[pair[2]] = new end
                        wipe(new)
                        for k, v in pairs(old) do new[k] = DeepCopy(v) end
                        any = true
                    end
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
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("ADDON_ACTION_BLOCKED")
ev:RegisterEvent("ADDON_ACTION_FORBIDDEN")
ev:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        MilkSuiteDB = CopyDefaults(DEFAULTS, MilkSuiteDB)
        Suite.db = MilkSuiteDB
        StartSavedLog()
        InstallErrorHandler()
        Suite:Log("Suite", "v" .. Suite.VERSION .. " loaded")
        -- WoW has just read the saved-data files; module addons load after this
        local ok, err = pcall(Suite.SnapshotData, Suite)
        if not ok then Suite:Error("Data", "snapshot failed: " .. tostring(err)) end
    elseif event == "PLAYER_LOGOUT" then
        local ok, err = pcall(Suite.GuardData, Suite)
        if not ok then Suite:Error("Data", "logout check failed: " .. tostring(err)) end
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- arg1 = first login, arg2 = /reload; both false when changing zones
        local how
        if arg2 then how = true elseif arg1 then how = false end
        pcall(SaveSessionInfo, how)
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if type(arg1) == "string" and arg1:find("^MilkSuite") then
            local who = arg1 == "MilkSuite" and "MilkSuite (core)" or arg1:gsub("^MilkSuite_", "MilkSuite part ")
            local fight = InCombatLockdown and InCombatLockdown() and ", in combat" or ""
            Suite:Error("Blocked", ("%s: the game blocked %s from calling %s%s"):format(event, who, tostring(arg2), fight))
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
    self:SafeCall("Suite", self.AddOffModuleCommands, self)
    self:SafeCall("Suite", self.AddMissingModuleCommands, self)
    if self.InitUI then self:SafeCall("Window", self.InitUI) end

    local msg = ("v%s loaded. Type |cffffff00/milk|r to open the settings."):format(self.VERSION)
    if #imported > 0 then msg = msg .. " Settings copied from: " .. table.concat(imported, ", ") .. "." end
    self:Print(msg)

    self:CheckLegacy(imported)
    self:SafeCall("Data", self.ReportDataProblems, self)
    if self.db.openOnLogin and self.Open then self:Open() end
end
