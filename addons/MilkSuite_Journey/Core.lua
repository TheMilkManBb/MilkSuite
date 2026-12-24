--[[
    MilkSuite - MilkMan's Journey module - Core.lua
    Records the player's path (and deaths) into SavedVariables.

    Point layout (kept compact so SavedVariables stay small):
        { mapID, x, y, time, flag }
        flag == 1 means "start of a new strand" (login, teleport, hearth,
        loading screen, etc.) so no line is drawn into this point.
]]

local ADDON_NAME = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("journey", {
    title = "MilkMan's Journey",
    icon  = "Interface\\Icons\\INV_Misc_Map_01",
})

local MMJ = CreateFrame("Frame", "MilkSuite_JourneyCore")
ns.MMJ = MMJ

MMJ.TITLE = "MilkMan's Journey"
MMJ.CHAT_PREFIX = "|cff40ff60MilkMan's Journey:|r "

ns.FLAG_BREAK = 1

---------------------------------------------------------------------------
-- Tuning
---------------------------------------------------------------------------
local SAMPLE_INTERVAL = 0.5    -- seconds between position checks
local MIN_MOVE_YARDS  = 5      -- must move this far to record a new point
local TELEPORT_YARDS  = 90     -- a jump bigger than this in one tick = teleport (new strand)
local MIN_MOVE_MAP    = 0.0025 -- fallback (map units) when UnitPosition is unavailable
local TELEPORT_MAP    = 0.12
local KILLER_MEMORY   = 15     -- seconds: who hit you last counts as your killer
local SPELL_MEMORY    = 120    -- seconds: a hearth/teleport cast explains a teleport this long after
local MERGE_DIST      = 0.008  -- same-kind markers closer than this (map units) merge into one
local AREA_RADIUS     = 0.05   -- "area" used for the per-area marker limit (map units)

-- Spells that send you home.
local HEARTH_SPELLS = {
    [8690]  = true, -- Hearthstone
    [556]   = true, -- Astral Recall (shaman)
}
-- Spells that teleport you (or open a portal you then step through).
local PORTAL_SPELLS = {
    [3561] = true, [3562] = true, [3563] = true, [3565] = true, [3566] = true, [3567] = true, -- mage Teleport:
    [10059] = true, [11416] = true, [11417] = true, [11418] = true, [11419] = true, [11420] = true, -- mage Portal:
    [18960] = true, -- Teleport: Moonglade (druid)
}

local DEFAULTS = {
    version   = 1,
    points    = {},
    deaths    = {},
    recording = true,   -- record your steps
    pathMode  = true,   -- show the journey on the world map
    autoplay  = true,   -- minimap button replays the journey from the start
    xKey      = true,   -- press X while the map is open to toggle the journey
    maxPoints = 60000,  -- oldest 10% are trimmed when exceeded
    markers   = {},     -- hearthstone / portal markers
    showMarkers = true, -- draw hearth & portal icons on the map
    markerCap = 3,      -- max icons of one kind in one area; the oldest is replaced after that
    drawMode  = "lines", -- "lines" or "dots" (/mmj dots, for clients where lines don't show)
    onTop     = false,  -- draw one layer above the map (/mmj ontop, if something covers the map)
    lineWidth = 3,      -- path thickness on screen, in pixels (1-10)
    lineStyle = "solid", -- "solid", "dotted" or "gradient" (oldest steps faded blue, newest bright green)
    minimap   = { angle = 215, hide = false },
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local floor, sqrt = math.floor, math.sqrt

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

local function Round(v)
    return floor(v * 10000 + 0.5) / 10000
end
ns.Round = Round

function MMJ:Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(self.CHAT_PREFIX .. tostring(msg))
end

function MMJ:FormatNumber(n)
    if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
    return tostring(n)
end

-- Walks up the map tree from mapID until it finds the continent map.
function MMJ:GetContinentMapID(mapID)
    if not mapID or not C_Map or not C_Map.GetMapInfo then return mapID end
    local continentType = (Enum and Enum.UIMapType and Enum.UIMapType.Continent) or 2
    local info = C_Map.GetMapInfo(mapID)
    local guard = 0
    while info and info.mapType and info.mapType > continentType and info.parentMapID and info.parentMapID ~= 0 and guard < 10 do
        info = C_Map.GetMapInfo(info.parentMapID)
        guard = guard + 1
    end
    if info and info.mapType == continentType then
        return info.mapID
    end
    return mapID
end

function MMJ:CountDeathsUpTo(progress)
    local c = 0
    for _, d in ipairs(self.db.deaths) do
        if d.idx <= progress then c = c + 1 end
    end
    return c
end

-- Tell the UI pieces something changed. kind = "point" | "death" | "reset"
-- Runs fn safely. WoW hides Lua errors by default, so the first time each error
-- happens it is printed to chat instead of silently breaking the addon.
local reported = {}
function MMJ:SafeCall(where, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        Suite:Error("Journey", "error in " .. where .. ": " .. tostring(err))
        local key = where .. tostring(err)
        if not reported[key] then
            reported[key] = true
            self:Print("|cffff4040error in " .. where .. ":|r " .. tostring(err))
            self:Print("It's saved in the MilkSuite log too (Debug tab, or the MilkSuite Log app).")
        end
    end
    return ok
end

function MMJ:Notify(kind)
    if ns.Overlay and ns.Overlay.OnDataChanged then ns.Overlay:OnDataChanged(kind) end
    if ns.Timeline and ns.Timeline.OnDataChanged then ns.Timeline:OnDataChanged(kind) end
    if ns.Minimap and ns.Minimap.Update then ns.Minimap:Update() end
    if kind ~= "point" then Suite:RefreshWindow("journey") end
end

---------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------
local lastWX, lastWY, lastInst
local needBreak = true

local function GetPlayerMapXY()
    if not C_Map or not C_Map.GetBestMapForUnit then return end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    if not x or not y or (x == 0 and y == 0) then return end
    return mapID, x, y
end

function MMJ:TrimIfNeeded()
    local pts = self.db.points
    local maxPoints = self.db.maxPoints or DEFAULTS.maxPoints
    if #pts <= maxPoints then return false end

    local cut = floor(maxPoints * 0.1)
    local newPts = {}
    for i = cut + 1, #pts do
        newPts[#newPts + 1] = pts[i]
    end
    if newPts[1] then newPts[1][5] = ns.FLAG_BREAK end
    self.db.points = newPts

    local newDeaths = {}
    for _, d in ipairs(self.db.deaths) do
        d.idx = d.idx - cut
        if d.idx >= 1 then newDeaths[#newDeaths + 1] = d end
    end
    self.db.deaths = newDeaths

    for _, mk in ipairs(self.db.markers) do
        mk.idx = math.max(1, mk.idx - cut)
    end
    return true
end

-- force = record even if we haven't moved / recording is paused (used on death)
function MMJ:Sample(force)
    if not self.db then return end
    if not self.db.recording and not force then return end

    local mapID, x, y = GetPlayerMapXY()
    if not mapID then
        -- Inside an instance or somewhere without a map: next point starts a new strand.
        needBreak = true
        return
    end

    local pts = self.db.points
    local last = pts[#pts]
    local wy, wx, _, inst = UnitPosition("player")

    if wx and wy then
        if lastWX and lastInst == inst then
            local dx, dy = wx - lastWX, wy - lastWY
            local d = sqrt(dx * dx + dy * dy)
            if d < MIN_MOVE_YARDS and not force then return end
            if d > TELEPORT_YARDS then
                needBreak = true
                self:OnTeleport(#pts, false)
            end
        elseif lastInst and lastInst ~= inst then
            needBreak = true
        end
        lastWX, lastWY, lastInst = wx, wy, inst
    elseif last and last[1] == mapID then
        local dx, dy = x - last[2], y - last[3]
        local d = sqrt(dx * dx + dy * dy)
        if d < MIN_MOVE_MAP and not force then return end
        if d > TELEPORT_MAP then
            needBreak = true
            self:OnTeleport(#pts, false)
        end
    end

    local flag
    if needBreak or not last then flag = ns.FLAG_BREAK end
    needBreak = false

    pts[#pts + 1] = { mapID, Round(x), Round(y), time(), flag }
    if not UnitIsDeadOrGhost("player") then self.deadSincePoint = false end

    if self:TrimIfNeeded() then
        self:Notify("reset")
    else
        self:Notify("point")
    end
end

---------------------------------------------------------------------------
-- Hearthstone / portal markers
---------------------------------------------------------------------------
local function MapDist(a, m, x, y)
    if a.m ~= m then return math.huge end
    local dx, dy = a.x - x, a.y - y
    return sqrt(dx * dx + dy * dy)
end

-- Adds a marker, merging it into a nearby one of the same kind, and keeping
-- at most db.markerCap markers of a kind per area (the oldest gets replaced).
function MMJ:AddMarker(kind, m, x, y, idx, spell)
    local markers = self.db.markers
    local now = time()

    for _, mk in ipairs(markers) do
        if mk.kind == kind and MapDist(mk, m, x, y) <= MERGE_DIST then
            mk.count = (mk.count or 1) + 1
            mk.last = now
            if spell then mk.spell = spell end
            self:Notify("marker")
            return mk
        end
    end

    local cap = self.db.markerCap or 3
    local oldestIndex, oldestTime, inArea = nil, math.huge, 0
    for i, mk in ipairs(markers) do
        if mk.kind == kind and MapDist(mk, m, x, y) <= AREA_RADIUS then
            inArea = inArea + 1
            local t = mk.last or mk.t or 0
            if t < oldestTime then oldestIndex, oldestTime = i, t end
        end
    end
    if cap > 0 and inArea >= cap and oldestIndex then
        table.remove(markers, oldestIndex)
    end

    local mk = { kind = kind, m = m, x = x, y = y, idx = idx, t = now, last = now, count = 1, spell = spell }
    markers[#markers + 1] = mk
    self:Notify("marker")
    return mk
end

-- The spell's name, or nil if it's unknown or hidden by the game.
-- Newer clients moved GetSpellInfo into C_Spell.
local function SpellName(spellID)
    local get = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
    if not get then return nil end
    local ok, name = pcall(get, spellID)
    if not ok or (issecretvalue and issecretvalue(name)) or type(name) ~= "string" then return nil end
    return name
end

-- A hearth/teleport spell finished casting: remember where we were.
function MMJ:UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
    if unit ~= "player" or not spellID or not self.db then return end
    local kind
    if HEARTH_SPELLS[spellID] then
        kind = "hearth"
    elseif PORTAL_SPELLS[spellID] then
        kind = "portal"
    else
        local name = SpellName(spellID)
        if name and (name == "Hearthstone" or name:find("Recall")) then
            kind = "hearth"
        elseif name and (name:find("^Teleport") or name:find("^Portal") or name:find("Transporter")) then
            kind = "portal"
        end
    end
    if not kind then return end

    self:Sample(true)
    local mapID, x, y = GetPlayerMapXY()
    local pts = self.db.points
    if not mapID then
        local p = pts[#pts]
        if not p then return end
        mapID, x, y = p[1], p[2], p[3]
    end
    self.pendingSpell = {
        kind = kind, m = mapID, x = Round(x), y = Round(y), idx = math.max(1, #pts),
        name = SpellName(spellID), time = GetTime(),
    }
end

-- Called when we notice we were moved somewhere else (loading screen or a big jump).
-- fromIdx is the last point recorded before the teleport (where we left from).
function MMJ:OnTeleport(fromIdx, viaLoading, enteredInstance)
    local ps = self.pendingSpell
    self.pendingSpell = nil
    if not self.db.recording then return end

    -- Releasing your spirit to a graveyard is not a portal.
    if self.deadSincePoint or UnitIsDeadOrGhost("player") then return end

    local mk
    if ps and (GetTime() - ps.time) <= SPELL_MEMORY then
        mk = self:AddMarker(ps.kind, ps.m, ps.x, ps.y, ps.idx, ps.name)
    else
        local p = self.db.points[fromIdx]
        if not p then return end
        mk = self:AddMarker("portal", p[1], p[2], p[3], fromIdx, nil)
    end
    if not mk then return end

    -- Note where it took us once the new zone is known.
    local function setDest()
        local zone = GetRealZoneText()
        if zone and zone ~= "" then
            mk.dest = zone
            mk.dungeon = enteredInstance or nil
        end
    end
    if viaLoading then C_Timer.After(2, setDest) else setDest() end
end

function MMJ:StartRecorder()
    if self.ticker then return end
    self.ticker = C_Timer.NewTicker(SAMPLE_INTERVAL, function() MMJ:SafeCall("recording", MMJ.Sample, MMJ, false) end)
end

function MMJ:SetRecording(on)
    self.db.recording = on and true or false
    needBreak = true
    self:Print(self.db.recording and "Recording |cff40ff60resumed|r." or "Recording |cffff4040paused|r.")
    self:Notify("settings")
    Suite:RefreshWindow()
end

---------------------------------------------------------------------------
-- Public actions
---------------------------------------------------------------------------
function MMJ:SetPathMode(on)
    self.db.pathMode = on and true or false
    if ns.Overlay then ns.Overlay:UpdateVisibility() end
    if ns.Timeline then ns.Timeline:UpdateVisibility() end
end

-- Opens the world map on your current continent and plays your journey.
function MMJ:OpenJourney()
    if not WorldMapFrame then return end
    if WorldMapFrame:IsShown() then
        if ToggleWorldMap then ToggleWorldMap() else HideUIPanel(WorldMapFrame) end
        return
    end

    self:SetPathMode(true)
    self.pendingAutoplay = self.db.autoplay

    if ToggleWorldMap then ToggleWorldMap() else ShowUIPanel(WorldMapFrame) end

    local mapID = C_Map.GetBestMapForUnit("player")
    local continent = self:GetContinentMapID(mapID)
    if continent and WorldMapFrame.SetMapID then
        WorldMapFrame:SetMapID(continent)
    end
end

function MMJ:ClearJourney()
    Suite:AllowShrink("MilkSuite_JourneyDB")   -- the player asked for this
    wipe(self.db.points)
    wipe(self.db.deaths)
    wipe(self.db.markers)
    needBreak = true
    self:Notify("reset")
    self:Print("Journey cleared. A new adventure begins!")
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
MMJ:SetScript("OnEvent", function(self, event, ...)
    if self[event] then self[event](self, ...) end
end)
MMJ:RegisterEvent("ADDON_LOADED")
MMJ:RegisterEvent("PLAYER_LOGIN")
MMJ:RegisterEvent("PLAYER_ENTERING_WORLD")
MMJ:RegisterEvent("PLAYER_DEAD")
MMJ:RegisterEvent("PLAYER_REGEN_ENABLED")
MMJ:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
if CombatLogGetCurrentEventInfo then
    MMJ:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
end

function MMJ:ADDON_LOADED(name)
    if name ~= ADDON_NAME then return end
    MilkSuite_JourneyDB = CopyDefaults(DEFAULTS, MilkSuite_JourneyDB)
    self.db = MilkSuite_JourneyDB
    self:UnregisterEvent("ADDON_LOADED")
    ns.DEFAULTS = DEFAULTS
    ns.CopyDefaults = CopyDefaults
end

function MMJ:PLAYER_LOGIN()
    self.playerGUID = UnitGUID("player")

    if not C_Map or not C_Map.GetBestMapForUnit then
        self:Print("|cffff4040This client has no C_Map API - MilkMan's Journey cannot run here.|r")
        return
    end

    -- Make sure the world map exists before we attach to it.
    if not WorldMapFrame then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if UIParentLoadAddOn then
            UIParentLoadAddOn("Blizzard_WorldMap")
        elseif load then
            load("Blizzard_WorldMap")
        end
    end

    if WorldMapFrame then
        Suite:SafeCall("Journey", ns.Overlay.Init, ns.Overlay)
        Suite:SafeCall("Journey", ns.Timeline.Init, ns.Timeline)
    else
        self:Print("|cffff4040Could not find the world map frame.|r")
        Suite:Error("Journey", "could not find the world map frame")
    end
    Suite:SafeCall("Journey", ns.Minimap.Init, ns.Minimap)

    self:StartRecorder()
    Suite:Log("Journey", string.format("loaded. %s steps, %d deaths recorded.",
        self:FormatNumber(#self.db.points), #self.db.deaths))
end

function MMJ:PLAYER_ENTERING_WORLD(isLogin, isReload)
    -- Loading screens (login, portals, instances) always start a new strand.
    needBreak = true
    lastWX, lastWY, lastInst = nil, nil, nil

    local inInstance = IsInInstance() and true or false
    local wasInInstance = self.lastInInstance
    self.lastInInstance = inInstance

    if isLogin or isReload or wasInInstance == nil or not self.db then
        self.pendingSpell = nil
        return
    end
    -- Leaving a dungeon puts you back at its entrance: no new marker for that.
    if wasInInstance then return end
    local n = #self.db.points
    if n > 0 then
        self:OnTeleport(n, true, inInstance)
    end
end

function MMJ:COMBAT_LOG_EVENT_UNFILTERED()
    local _, sub, _, _, srcName, _, _, destGUID, _, _, _, envType = CombatLogGetCurrentEventInfo()
    if destGUID ~= self.playerGUID then return end
    if sub == "ENVIRONMENTAL_DAMAGE" then
        self.lastAttacker = envType and (envType:sub(1, 1):upper() .. envType:sub(2):lower()) or "The environment"
        self.lastAttackTime = GetTime()
    elseif srcName and (sub == "SWING_DAMAGE" or sub == "RANGE_DAMAGE" or sub == "SPELL_DAMAGE"
        or sub == "SPELL_PERIODIC_DAMAGE" or sub == "DAMAGE_SHIELD") then
        self.lastAttacker = srcName
        self.lastAttackTime = GetTime()
    end
end

function MMJ:PLAYER_DEAD()
    if not self.db then return end
    self:Sample(true)

    local pts = self.db.points
    local n = #pts
    if n == 0 then return end

    local d = {
        idx   = n,
        t     = time(),
        zone  = GetRealZoneText() or "",
        sub   = GetSubZoneText() or "",
        level = UnitLevel("player"),
    }

    local mapID, x, y = GetPlayerMapXY()
    if mapID then
        d.m, d.x, d.y = mapID, Round(x), Round(y)
    else
        -- Died in a dungeon: mark the X at the last place we were on the map (the entrance).
        local p = pts[n]
        d.m, d.x, d.y = p[1], p[2], p[3]
        d.instance = true
    end

    if self.lastAttacker and self.lastAttackTime and (GetTime() - self.lastAttackTime) <= KILLER_MEMORY then
        d.killer = self.lastAttacker
    end

    table.insert(self.db.deaths, d)
    self.deadSincePoint = true
    self:Notify("death")
end

function MMJ:PLAYER_REGEN_ENABLED()
    if ns.Timeline and ns.Timeline.OnCombatEnded then ns.Timeline:OnCombatEnded() end
end

---------------------------------------------------------------------------
-- Clear confirmation
---------------------------------------------------------------------------
StaticPopupDialogs["MILKSUITE_JOURNEY_CLEAR"] = {
    text = "MilkMan's Journey:\nErase your ENTIRE journey and all deaths for this character?",
    button1 = YES,
    button2 = NO,
    OnAccept = function() MMJ:ClearJourney() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
-- (/milkman belongs to MilkMan-ager in MilkSuite, so it was dropped here.)
SLASH_MILKSUITE_MMJ1 = "/mmj"
SLASH_MILKSUITE_MMJ2 = "/journey"

SlashCmdList["MILKSUITE_MMJ"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    local db = MMJ.db
    if not db then return end

    if msg == "" or msg == "show" or msg == "open" then
        MMJ:OpenJourney()
    elseif msg == "config" or msg == "options" or msg == "settings" then
        Suite:Toggle("journey")
    elseif msg == "toggle" then
        MMJ:SetPathMode(not db.pathMode)
        MMJ:Print("Journey on map: " .. (db.pathMode and "ON" or "OFF"))
    elseif msg == "pause" or msg == "stop" then
        MMJ:SetRecording(false)
    elseif msg == "resume" or msg == "start" or msg == "record" then
        MMJ:SetRecording(true)
    elseif msg == "clear" or msg == "reset" then
        StaticPopup_Show("MILKSUITE_JOURNEY_CLEAR")
    elseif msg == "autoplay" then
        db.autoplay = not db.autoplay
        MMJ:Print("Autoplay from minimap button: " .. (db.autoplay and "ON" or "OFF"))
    elseif msg == "xkey" then
        db.xKey = not db.xKey
        MMJ:Print("X key toggles journey while map is open: " .. (db.xKey and "ON" or "OFF"))
    elseif msg == "markers" or msg == "icons" then
        db.showMarkers = not db.showMarkers
        MMJ:Notify("marker")
        MMJ:Print("Hearthstone & portal icons: " .. (db.showMarkers and "ON" or "OFF"))
    elseif msg:match("^cap%s+%d+$") then
        db.markerCap = tonumber(msg:match("%d+"))
        MMJ:Print("Max icons of one kind per area: " .. (db.markerCap == 0 and "unlimited" or db.markerCap))
    elseif msg == "dots" or msg == "lines" then
        db.drawMode = (db.drawMode == "dots") and "lines" or "dots"
        MMJ:Print("Path is now drawn as " .. (db.drawMode == "dots" and "|cff40ff60dots|r" or "|cff40ff60lines|r") ..
            ". Type /mmj dots again to switch back.")
    elseif msg == "ontop" then
        db.onTop = not db.onTop
        MMJ:Print("Draw the journey above the map: " .. (db.onTop and "ON" or "OFF") .. ". Type /mmj ontop again to switch back.")
    elseif msg == "debug" then
        MMJ:SafeCall("debug", MMJ.DebugReport, MMJ)
    elseif msg == "test" then
        MMJ:SafeCall("test", MMJ.RunDrawTest, MMJ)
    elseif msg == "minimap" then
        db.minimap.hide = not db.minimap.hide
        ns.Minimap:Update()
        MMJ:Print("Minimap button " .. (db.minimap.hide and "hidden" or "shown") .. ".")
    elseif msg == "stats" then
        local pts = db.points
        local first, last = pts[1], pts[#pts]
        local hearths, portals = 0, 0
        for _, mk in ipairs(db.markers) do
            if mk.kind == "hearth" then hearths = hearths + (mk.count or 1) else portals = portals + (mk.count or 1) end
        end
        MMJ:Print(string.format("%s steps recorded, %d deaths, %d hearths, %d portals/teleports. Recording: %s.",
            MMJ:FormatNumber(#pts), #db.deaths, hearths, portals, db.recording and "ON" or "PAUSED"))
        if first and last then
            MMJ:Print("Journey began " .. date("%b %d %Y, %I:%M %p", first[4]) ..
                " - last step " .. date("%b %d %Y, %I:%M %p", last[4]))
        end
    else
        MMJ:Print("Commands:")
        MMJ:Print("  /mmj - open the map and replay your journey")
        MMJ:Print("  /mmj toggle - show/hide the journey on the map")
        MMJ:Print("  /mmj pause | resume - pause or resume recording")
        MMJ:Print("  /mmj stats - journey statistics")
        MMJ:Print("  /mmj autoplay - toggle auto replay when opened")
        MMJ:Print("  /mmj xkey - toggle the X key on the map")
        MMJ:Print("  /mmj markers - show/hide hearthstone & portal icons")
        MMJ:Print("  /mmj cap <n> - max icons of one kind per area (0 = unlimited)")
        MMJ:Print("  /mmj minimap - show/hide the minimap button")
        MMJ:Print("  /mmj clear - erase this character's journey")
        MMJ:Print("  /mmj dots - draw the path as dots (if the line doesn't show up)")
        MMJ:Print("  /mmj ontop - draw the journey above the map (if something covers it)")
        MMJ:Print("  /mmj debug - print diagnostic info (for troubleshooting)")
        MMJ:Print("  /mmj test - draw a test line on the open map")
        MMJ:Print("  /mmj settings - open the MilkSuite settings on this tab")
    end
    Suite:RefreshWindow()
end
