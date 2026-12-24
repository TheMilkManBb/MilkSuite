--[[
    MilkMan's Journey - MapOverlay.lua
    Draws the green journey line, the red death X's and the moving
    "traveler" marker on top of the Blizzard world map canvas.

    Points are recorded on whatever zone map you were in. When the world map
    shows a different map (continent, neighbouring zone, Azeroth) each point
    is projected onto it, so the path follows you as you zoom and browse.
]]

local ADDON_NAME = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("journey")
local MMJ = ns.MMJ

local OV = {}
ns.Overlay = OV

---------------------------------------------------------------------------
-- Look & feel
---------------------------------------------------------------------------
local LINE_COLOR   = { 0.30, 1.00, 0.35, 0.95 } -- Hero's Path green
local SHADOW_COLOR = { 0.00, 0.15, 0.00, 0.55 }
local LINE_PIXELS   = 3     -- on-screen thickness of the path
local SHADOW_PIXELS = 6
local HEAD_PIXELS   = 18    -- size of the traveler marker during replay
local DEATH_PIXELS  = 22    -- size of the red X
local BASE_STEP     = 2.5   -- min canvas distance between drawn points
local MAX_SEGMENTS  = 12000 -- simplify harder if a map would need more lines
local EDGE          = 0.02  -- how far past the map edge points may still draw

local MARKER_PIXELS = 20    -- size of hearthstone / portal icons
local MARKER_MIN    = 0.5   -- crowded icons shrink down to this fraction of full size
local CROWD_PIXELS  = 30    -- icons closer than this on screen count as "crowded"

local OLD_COLOR    = { 0.15, 0.55, 1.00, 0.55 } -- gradient style: the oldest steps
local DOT_TEXTURE   = "Interface\\CharacterFrame\\TempPortraitAlphaMask" -- white circle, for dot mode
local MAX_DOTS      = 25000
-- Draw level for the journey. Some clients/map addons put the map art itself at
-- a high level, which hid the path underneath; 9000 keeps us above it
-- (WoW's maximum is 10000; the timeline bar sits at 9500).
local OVERLAY_LEVEL = 9000
local STRATA_ORDER  = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }

local DEATH_TEXTURE = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7" -- the red cross
local MARKER_ICONS = {
    hearth = "Interface\\Icons\\INV_Misc_Rune_01",           -- Hearthstone
    portal = "Interface\\Icons\\Spell_Arcane_PortalStormWind", -- swirling portal
}
-- Portals get a round icon in a coloured ring. The hearthstone is drawn as its
-- real square item icon (no ring), like on your action bar. To use the inn map
-- icon instead, set hearth above to "Interface\\Minimap\\Tracking\\Innkeeper"
-- (only if your client has that file).
local MARKER_RING = {
    portal = { 0.75, 0.40, 1.00 },
}
local HEAD_TEXTURE  = "Interface\\COMMON\\Indicator-Green"

local floor, min, max = math.floor, math.min, math.max

-- The line settings from the Journey tab (thickness, style).
local function LinePixels()
    local w = tonumber(MMJ.db and MMJ.db.lineWidth) or LINE_PIXELS
    return max(1, min(10, w))
end
local function Style()
    local s = MMJ.db and MMJ.db.lineStyle
    if s == "dotted" or s == "gradient" then return s end
    return "solid"
end
-- Colour of the path at step idx: the same green, or blue (old) to green (new).
local function ColorAt(idx)
    if Style() ~= "gradient" then return LINE_COLOR[1], LINE_COLOR[2], LINE_COLOR[3], LINE_COLOR[4] end
    local n = #MMJ.db.points
    local t = (n > 1 and idx) and max(0, min(1, (idx - 1) / (n - 1))) or 1
    local a, b = OLD_COLOR, LINE_COLOR
    return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t
end
OV.ColorAt, OV.LinePixels, OV.Style = ColorAt, LinePixels, Style

OV.lines, OV.shadows = {}, {}
OV.segIdx, OV.segX, OV.segY = {}, {}, {}
OV.numSegs, OV.shown, OV.processed = 0, 0, 0
OV.deathPins, OV.numDeathPins = {}, 0
OV.markerPins, OV.numMarkerPins = {}, 0
OV.dots, OV.numDots = {}, 0
OV.segDotA, OV.segDotB = {}, {}
OV.rectCache = {}
OV.scale = nil -- set on first OnUpdate
OV.thickness, OV.shadowThickness = LINE_PIXELS, SHADOW_PIXELS

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
function OV:Init()
    local map = WorldMapFrame
    self.map = map
    self.container = map.ScrollContainer
    self.canvas = map.GetCanvas and map:GetCanvas() or (self.container and self.container.Child)
    if not self.canvas then
        MMJ:Print("|cffff4040Unsupported world map - no canvas found.|r")
        return
    end

    local f = CreateFrame("Frame", "MilkSuite_JourneyOverlay", self.canvas)
    f:SetAllPoints(self.canvas)
    f:SetFrameLevel(OVERLAY_LEVEL)
    self.frame = f

    -- Traveler marker + connecting "tail" line for smooth playback.
    local hf = CreateFrame("Frame", nil, f)
    hf:SetAllPoints(f)
    hf:SetFrameLevel(f:GetFrameLevel() + 60)
    self.headFrame = hf

    self.head = hf:CreateTexture(nil, "OVERLAY")
    self.head:SetTexture(HEAD_TEXTURE)
    self.head:Hide()

    self.headGlow = hf:CreateTexture(nil, "ARTWORK")
    self.headGlow:SetTexture(HEAD_TEXTURE)
    self.headGlow:SetBlendMode("ADD")
    self.headGlow:SetAlpha(0.6)
    self.headGlow:Hide()

    self.tailShadow = f:CreateLine(nil, "BORDER")
    self.tailShadow:SetColorTexture(unpack(SHADOW_COLOR))
    self.tailShadow:Hide()
    self.tail = f:CreateLine(nil, "ARTWORK")
    self.tail:SetColorTexture(unpack(LINE_COLOR))
    self.tail:Hide()

    f:SetScript("OnUpdate", function() MMJ:SafeCall("map drawing", OV.OnUpdate, OV) end)
    self:UpdateVisibility()
end

function OV:UpdateVisibility()
    if not self.frame then return end
    self.frame:SetShown(MMJ.db.pathMode)
end

function OV:OnDataChanged(kind)
    if kind == "reset" then
        self.dirty = true
    elseif kind == "death" then
        self.deathsDirty = true
    elseif kind == "marker" then
        self.markersDirty = true
    end
    -- New points are picked up incrementally in ApplyProgress / OnUpdate.
end

---------------------------------------------------------------------------
-- Projection: recorded (mapID, x, y) -> normalized coords on shown map
---------------------------------------------------------------------------
function OV:Project(m, x, y)
    local target = self.mapID
    if not target or not m then return end
    if m == target then return x, y end

    -- 1) Fast path: the recorded map sits inside the shown map (zone -> continent -> world).
    local r = self.rectCache[m]
    if r == nil then
        local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, m, target)
        if ok and minX and maxX and minY and maxY and maxX > minX and maxY > minY then
            r = { minX, maxX, minY, maxY }
        else
            r = false
        end
        self.rectCache[m] = r
    end
    if r then
        return r[1] + x * (r[2] - r[1]), r[3] + y * (r[4] - r[3])
    end

    -- 2) Fallback: go through world coordinates (works for neighbouring zones).
    if C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D then
        local ok, cont, wp = pcall(C_Map.GetWorldPosFromMapPos, m, CreateVector2D(x, y))
        if ok and cont and wp then
            local ok2, _, mp = pcall(C_Map.GetMapPosFromWorldPos, cont, wp, target)
            if ok2 and mp then
                return mp:GetXY()
            end
        end
    end
end

local function InBounds(px, py)
    return px and py and px >= -EDGE and px <= 1 + EDGE and py >= -EDGE and py <= 1 + EDGE
end

---------------------------------------------------------------------------
-- Building line segments
---------------------------------------------------------------------------
function OV:ResetSegments()
    for i = 1, self.numSegs do
        if self.lines[i] then
            self.lines[i]:Hide()
            self.shadows[i]:Hide()
        end
    end
    for i = 1, self.numDots do
        self.dots[i]:Hide()
    end
    self.numDots = 0
    wipe(self.segDotA)
    wipe(self.segDotB)
    self.numSegs, self.shown, self.processed = 0, 0, 0
    self.lastKX, self.lastKY = nil, nil
    self.dotCarry = nil
    self.overflow = false
end

-- Dot mode: the path is drawn as a trail of small round textures instead of
-- line objects, for clients where line objects do not show up.
function OV:AcquireDot()
    local i = self.numDots + 1
    self.numDots = i
    local d = self.dots[i]
    if not d then
        d = self.frame:CreateTexture(nil, "ARTWORK")
        d:SetTexture(DOT_TEXTURE)
        d:SetVertexColor(LINE_COLOR[1], LINE_COLOR[2], LINE_COLOR[3], LINE_COLOR[4])
        self.dots[i] = d
    end
    return d
end

function OV:ShowSegment(k, on)
    local a = self.segDotA[k]
    if a then
        local dots = self.dots
        for i = a, self.segDotB[k] do
            dots[i]:SetShown(on)
        end
    else
        self.lines[k]:SetShown(on)
        self.shadows[k]:SetShown(on)
    end
end

function OV:AddSegment(x1, y1, x2, y2, idx)
    local k = self.numSegs + 1
    self.numSegs = k
    self.segIdx[k], self.segX[k], self.segY[k] = idx, x2, y2

    if self.dotMode then
        local dx, dy = x2 - x1, y2 - y1
        local len = math.sqrt(dx * dx + dy * dy)
        -- dots go at an even spacing along the whole path, carried over from one
        -- piece to the next (pieces are often shorter than the gap between dots)
        local dotted = Style() == "dotted"
        local spacing = self.thickness * (dotted and 2.6 or 1.1)
        local size = self.thickness * (dotted and 1.6 or 1.7)
        local first = self.numDots + 1
        local r, g, b, a = ColorAt(idx)
        local pos = self.dotCarry and (spacing - self.dotCarry) or 0
        while pos <= len do
            local t = len > 0 and pos / len or 0
            local d = self:AcquireDot()
            d:SetVertexColor(r, g, b, a)
            d:SetSize(size, size)
            d:ClearAllPoints()
            d:SetPoint("CENTER", self.frame, "TOPLEFT", x1 + dx * t, -(y1 + dy * t))
            d:Hide()
            pos = pos + spacing
        end
        self.dotCarry = len - (pos - spacing)
        self.segDotA[k], self.segDotB[k] = first, self.numDots
        return
    end

    local shadow, line = self.shadows[k], self.lines[k]
    if not line then
        shadow = self.frame:CreateLine(nil, "BORDER")
        shadow:SetColorTexture(unpack(SHADOW_COLOR))
        line = self.frame:CreateLine(nil, "ARTWORK")
        line:SetColorTexture(unpack(LINE_COLOR))
        self.shadows[k], self.lines[k] = shadow, line
    end

    shadow:SetThickness(self.shadowThickness)
    shadow:SetStartPoint("TOPLEFT", self.frame, x1, -y1)
    shadow:SetEndPoint("TOPLEFT", self.frame, x2, -y2)
    shadow:Hide()

    line:SetColorTexture(ColorAt(idx))
    line:SetThickness(self.thickness)
    line:SetStartPoint("TOPLEFT", self.frame, x1, -y1)
    line:SetEndPoint("TOPLEFT", self.frame, x2, -y2)
    line:Hide()
end

-- Processes any recorded points we have not turned into segments yet.
function OV:ProcessNew(cap)
    local pts = MMJ.db.points
    local n = #pts
    local w, h = self.w, self.h
    local step2 = self.step * self.step

    for i = self.processed + 1, n do
        local p = pts[i]
        local px, py = self:Project(p[1], p[2], p[3])
        if not InBounds(px, py) then
            self.lastKX = nil -- off this map: break the line
            self.dotCarry = nil
        else
            local cx, cy = px * w, py * h
            if p[5] == ns.FLAG_BREAK or not self.lastKX then
                self.lastKX, self.lastKY = cx, cy
                self.dotCarry = nil
            else
                local dx, dy = cx - self.lastKX, cy - self.lastKY
                if dx * dx + dy * dy >= step2 then
                    if cap and (self.numSegs >= cap or self.numDots >= MAX_DOTS) then
                        self.overflow = true
                        self.processed = i - 1
                        return
                    end
                    self:AddSegment(self.lastKX, self.lastKY, cx, cy, i)
                    self.lastKX, self.lastKY = cx, cy
                end
            end
        end
    end
    self.processed = n
end

function OV:Rebuild(mapID, w, h)
    self.mapID, self.w, self.h = mapID, w, h
    self.dirty = false
    self.builtScale = self.scale
    wipe(self.rectCache)

    local step = BASE_STEP
    for _ = 1, 8 do
        self:ResetSegments()
        self.step = step
        self:ProcessNew(MAX_SEGMENTS)
        if not self.overflow then break end
        step = step * 2
    end
    self.overflow = false

    self:BuildDeaths()
    self:BuildMarkers()
    self:ApplyProgress(ns.Timeline:GetProgress())
end

---------------------------------------------------------------------------
-- Death markers
---------------------------------------------------------------------------
local function DeathPin_OnEnter(pin)
    local d = pin.death
    if not d then return end
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    GameTooltip:AddLine("You died here", 1, 0.25, 0.25)
    local where = d.zone or ""
    if d.sub and d.sub ~= "" and d.sub ~= d.zone then where = d.sub .. ", " .. where end
    if where ~= "" then GameTooltip:AddLine(where, 1, 1, 1) end
    if d.instance then GameTooltip:AddLine("(inside an instance)", 0.7, 0.7, 0.7) end
    if d.killer then GameTooltip:AddLine("Slain by: " .. d.killer, 1, 0.82, 0) end
    if d.level then GameTooltip:AddLine("Level " .. d.level, 0.8, 0.8, 0.8) end
    if d.t then GameTooltip:AddLine(date("%a %b %d %Y, %I:%M %p", d.t), 0.6, 0.6, 0.6) end
    GameTooltip:AddLine("Click to jump the timeline here", 0.3, 1, 0.35)
    GameTooltip:Show()
end

local function DeathPin_OnLeave()
    GameTooltip:Hide()
end

local function DeathPin_OnClick(pin)
    if pin.death then
        ns.Timeline:Pause()
        ns.Timeline:SetProgress(pin.death.idx)
    end
end

function OV:AcquireDeathPin(i)
    local pin = self.deathPins[i]
    if pin then return pin end
    pin = CreateFrame("Button", nil, self.frame)
    pin:SetFrameStrata(self.frame:GetFrameStrata())
    pin:SetFrameLevel(self.frame:GetFrameLevel() + 20)
    local shadow = pin:CreateTexture(nil, "BACKGROUND")
    shadow:SetTexture(DEATH_TEXTURE)
    shadow:SetVertexColor(0, 0, 0, 0.7)
    shadow:SetPoint("TOPLEFT", -1, 1)
    shadow:SetPoint("BOTTOMRIGHT", 1, -1)
    local tex = pin:CreateTexture(nil, "ARTWORK")
    tex:SetTexture(DEATH_TEXTURE)
    tex:SetAllPoints()
    pin:SetHighlightTexture(DEATH_TEXTURE, "ADD")
    pin:SetScript("OnEnter", DeathPin_OnEnter)
    pin:SetScript("OnLeave", DeathPin_OnLeave)
    pin:SetScript("OnClick", DeathPin_OnClick)
    self.deathPins[i] = pin
    return pin
end

function OV:BuildDeaths()
    self.deathsDirty = false
    local count = 0
    local size = DEATH_PIXELS / (self.scale or 1)
    local pts = MMJ.db.points
    for _, d in ipairs(MMJ.db.deaths) do
        local m, x, y = d.m, d.x, d.y
        if not m and pts[d.idx] then
            local p = pts[d.idx]
            m, x, y = p[1], p[2], p[3]
        end
        local px, py = self:Project(m, x, y)
        if InBounds(px, py) then
            count = count + 1
            local pin = self:AcquireDeathPin(count)
            pin.death = d
            pin:SetSize(size, size)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", self.frame, "TOPLEFT", px * self.w, -py * self.h)
        end
    end
    for i = count + 1, #self.deathPins do
        self.deathPins[i]:Hide()
        self.deathPins[i].death = nil
    end
    self.numDeathPins = count
end

---------------------------------------------------------------------------
-- Hearthstone / portal markers
---------------------------------------------------------------------------
local function MarkerPin_OnEnter(pin)
    local mk = pin.marker
    if not mk then return end
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    if mk.kind == "hearth" then
        GameTooltip:AddLine(mk.spell or "Hearthstone", 0.35, 0.75, 1)
    elseif mk.dungeon then
        GameTooltip:AddLine("Dungeon entrance", 0.75, 0.4, 1)
    else
        GameTooltip:AddLine(mk.spell or "Portal / teleport", 0.75, 0.4, 1)
    end
    if mk.dest then
        GameTooltip:AddLine((mk.dungeon and "Entered: " or "To: ") .. mk.dest, 1, 1, 1)
    end
    if (mk.count or 1) > 1 then
        GameTooltip:AddLine("Used here " .. mk.count .. " times", 0.8, 0.8, 0.8)
    end
    if mk.t then GameTooltip:AddLine("First: " .. date("%a %b %d %Y, %I:%M %p", mk.t), 0.6, 0.6, 0.6) end
    if mk.last and mk.last ~= mk.t then GameTooltip:AddLine("Last: " .. date("%a %b %d %Y, %I:%M %p", mk.last), 0.6, 0.6, 0.6) end
    GameTooltip:AddLine("Click to jump the timeline here", 0.3, 1, 0.35)
    GameTooltip:Show()
end

local function MarkerPin_OnClick(pin)
    if pin.marker then
        ns.Timeline:Pause()
        ns.Timeline:SetProgress(pin.marker.idx)
    end
end

function OV:AcquireMarkerPin(i)
    local pin = self.markerPins[i]
    if pin then return pin end
    pin = CreateFrame("Button", nil, self.frame)
    pin:SetFrameStrata(self.frame:GetFrameStrata())
    pin:SetFrameLevel(self.frame:GetFrameLevel() + 10) -- below the death X's

    pin.ring = pin:CreateTexture(nil, "BACKGROUND")
    pin.ring:SetPoint("TOPLEFT", -2, 2)
    pin.ring:SetPoint("BOTTOMRIGHT", 2, -2)
    pin.ring:SetColorTexture(1, 1, 1, 1)

    pin.icon = pin:CreateTexture(nil, "ARTWORK")
    pin.icon:SetAllPoints()
    pin.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- Square, unmasked version used for the hearthstone, with a thin dark edge.
    pin.edge = pin:CreateTexture(nil, "BACKGROUND")
    pin.edge:SetPoint("TOPLEFT", -1, 1)
    pin.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    pin.edge:SetColorTexture(0, 0, 0, 0.9)
    pin.square = pin:CreateTexture(nil, "ARTWORK")
    pin.square:SetAllPoints()
    pin.square:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    -- Round icons where the client supports masks; square icons otherwise.
    if pin.CreateMaskTexture then
        local ringMask = pin:CreateMaskTexture()
        ringMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        ringMask:SetAllPoints(pin.ring)
        pin.ring:AddMaskTexture(ringMask)
        local iconMask = pin:CreateMaskTexture()
        iconMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        iconMask:SetAllPoints(pin.icon)
        pin.icon:AddMaskTexture(iconMask)
    end

    pin:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    pin:SetScript("OnEnter", MarkerPin_OnEnter)
    pin:SetScript("OnLeave", DeathPin_OnLeave)
    pin:SetScript("OnClick", MarkerPin_OnClick)
    self.markerPins[i] = pin
    return pin
end

function OV:BuildMarkers()
    self.markersDirty = false
    local count = 0
    if MMJ.db.showMarkers then
        for _, mk in ipairs(MMJ.db.markers) do
            local px, py = self:Project(mk.m, mk.x, mk.y)
            if InBounds(px, py) then
                count = count + 1
                local pin = self:AcquireMarkerPin(count)
                pin.marker = mk
                pin.cx, pin.cy = px * self.w, py * self.h
                local tex = MARKER_ICONS[mk.kind] or MARKER_ICONS.portal
                local ring = MARKER_RING[mk.kind]
                if ring then
                    pin.icon:SetTexture(tex)
                    pin.ring:SetVertexColor(ring[1], ring[2], ring[3], 0.95)
                    pin.icon:Show(); pin.ring:Show()
                    pin.square:Hide(); pin.edge:Hide()
                else
                    pin.square:SetTexture(tex)
                    pin.square:Show(); pin.edge:Show()
                    pin.icon:Hide(); pin.ring:Hide()
                end
                pin:ClearAllPoints()
                pin:SetPoint("CENTER", self.frame, "TOPLEFT", pin.cx, -pin.cy)
            end
        end
    end
    for i = count + 1, #self.markerPins do
        self.markerPins[i]:Hide()
        self.markerPins[i].marker = nil
    end
    self.numMarkerPins = count
    self:SizeMarkers()
end

-- Icons that sit close together on screen get smaller, so clusters stay readable.
function OV:SizeMarkers()
    local scale = self.scale or 1
    local crowd = CROWD_PIXELS / scale
    local crowd2 = crowd * crowd
    local pins = self.markerPins
    for i = 1, self.numMarkerPins do
        local a = pins[i]
        local neighbours = 0
        for j = 1, self.numMarkerPins do
            if j ~= i then
                local b = pins[j]
                local dx, dy = a.cx - b.cx, a.cy - b.cy
                if dx * dx + dy * dy < crowd2 then neighbours = neighbours + 1 end
            end
        end
        local f = math.max(MARKER_MIN, 1 - 0.18 * neighbours)
        local size = MARKER_PIXELS * f / scale
        a:SetSize(size, size)
    end
end

---------------------------------------------------------------------------
-- Scaling (keep line / icon size constant while zooming)
---------------------------------------------------------------------------
function OV:SetCanvasScale(scale)
    if not scale or scale <= 0 then scale = 1 end
    self.scale = scale
    local lp = LinePixels()
    self.thickness = lp / scale
    self.shadowThickness = (lp * SHADOW_PIXELS / LINE_PIXELS) / scale
    if not self.dotMode then
        for i = 1, self.numSegs do
            self.lines[i]:SetThickness(self.thickness)
            self.shadows[i]:SetThickness(self.shadowThickness)
        end
    elseif self.builtScale and (scale / self.builtScale > 1.3 or self.builtScale / scale > 1.3) then
        self.dirty = true -- dots are spaced for one zoom level: rebuild after zooming a lot
    end
    self.tail:SetThickness(self.thickness)
    self.tailShadow:SetThickness(self.shadowThickness)
    self.head:SetSize(HEAD_PIXELS / scale, HEAD_PIXELS / scale)
    self.headGlow:SetSize(HEAD_PIXELS * 1.8 / scale, HEAD_PIXELS * 1.8 / scale)
    local size = DEATH_PIXELS / scale
    for i = 1, self.numDeathPins do
        self.deathPins[i]:SetSize(size, size)
    end
    self:SizeMarkers()
end

function OV:SyncStrata(strata)
    local base = OVERLAY_LEVEL
    self.frame:SetFrameStrata(strata)
    self.frame:SetFrameLevel(base)
    self.headFrame:SetFrameStrata(strata)
    self.headFrame:SetFrameLevel(base + 60)
    for _, pin in ipairs(self.deathPins) do
        pin:SetFrameStrata(strata)
        pin:SetFrameLevel(base + 20)
    end
    for _, pin in ipairs(self.markerPins) do
        pin:SetFrameStrata(strata)
        pin:SetFrameLevel(base + 10)
    end
end

---------------------------------------------------------------------------
-- Per-frame update
---------------------------------------------------------------------------
function OV:OnUpdate()
    local mapID = self.map:GetMapID()
    if not mapID then return end
    local w, h = self.canvas:GetSize()
    if not w or w <= 0 or not h or h <= 0 then return end

    -- Stay on the same draw layer as the map: some clients raise the map's
    -- strata when it opens, which would leave our lines hidden underneath it.
    -- /mmj ontop lifts us one layer above the map, past anything covering it.
    local strata = self.canvas:GetFrameStrata()
    if strata and MMJ.db.onTop then
        for i, name in ipairs(STRATA_ORDER) do
            if name == strata and STRATA_ORDER[i + 1] then
                strata = STRATA_ORDER[i + 1]
                break
            end
        end
    end
    if strata and (strata ~= self.frame:GetFrameStrata() or self.frame:GetFrameLevel() ~= OVERLAY_LEVEL) then
        self:SyncStrata(strata)
    end

    local wantDots = MMJ.db.drawMode == "dots" or Style() == "dotted"
    local look = Style() .. ":" .. LinePixels()
    if wantDots ~= (self.dotMode or false) or look ~= self.look then
        self.dotMode = wantDots
        self.look = look
        self.tail:Hide()
        self.tailShadow:Hide()
        self.dirty = true
        if self.scale then self:SetCanvasScale(self.scale) end
    end

    -- Line widths and icon sizes are set in canvas units. Work out how big one
    -- screen unit is from the real on-screen scales, so lines stay 3 px wide
    -- however the client zooms the map.
    local fs, us = self.frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local scale = (fs and us and fs > 0 and us > 0) and (fs / us) or 1
    if scale ~= self.scale then
        self:SetCanvasScale(scale)
    end

    if self.dirty or mapID ~= self.mapID or w ~= self.w or h ~= self.h then
        self:Rebuild(mapID, w, h)
    elseif self.deathsDirty or self.markersDirty then
        if self.deathsDirty then self:BuildDeaths() end
        if self.markersDirty then self:BuildMarkers() end
        self:ApplyProgress(ns.Timeline:GetProgress())
    elseif self.processed < #MMJ.db.points then
        self:ApplyProgress(ns.Timeline:GetProgress())
    end
end

-- Shows everything recorded up to "progress" (a point index, may be fractional).
function OV:ApplyProgress(progress)
    if not self.frame or not self.mapID then return end
    if self.processed < #MMJ.db.points then
        self:ProcessNew()
    end

    local segIdx = self.segIdx
    local shown = self.shown
    while shown < self.numSegs and segIdx[shown + 1] <= progress do
        shown = shown + 1
        self:ShowSegment(shown, true)
    end
    while shown > 0 and segIdx[shown] > progress do
        self:ShowSegment(shown, false)
        shown = shown - 1
    end
    self.shown = shown

    for i = 1, self.numDeathPins do
        local pin = self.deathPins[i]
        pin:SetShown(pin.death and pin.death.idx <= progress)
    end
    for i = 1, self.numMarkerPins do
        local pin = self.markerPins[i]
        pin:SetShown(pin.marker and pin.marker.idx <= progress)
    end

    self:UpdateHead(progress)
end

function OV:HideHead()
    self.head:Hide()
    self.headGlow:Hide()
    self.tail:Hide()
    self.tailShadow:Hide()
end

function OV:UpdateHead(progress)
    local pts = MMJ.db.points
    local n = #pts
    -- At the very end the Blizzard player arrow already marks where you are.
    if n == 0 or progress >= n then
        self:HideHead()
        return
    end

    local i = max(1, floor(progress))
    local frac = progress - i
    local a, b = pts[i], pts[i + 1]
    local ax, ay = self:Project(a[1], a[2], a[3])
    if not InBounds(ax, ay) then
        self:HideHead()
        return
    end

    local hx, hy = ax, ay
    if b and frac > 0 and b[5] ~= ns.FLAG_BREAK then
        local bx, by = self:Project(b[1], b[2], b[3])
        if InBounds(bx, by) then
            hx, hy = ax + (bx - ax) * frac, ay + (by - ay) * frac
        end
    end
    hx, hy = hx * self.w, hy * self.h

    self.head:ClearAllPoints()
    self.head:SetPoint("CENTER", self.frame, "TOPLEFT", hx, -hy)
    self.headGlow:ClearAllPoints()
    self.headGlow:SetPoint("CENTER", self.head, "CENTER")
    local pulse = 0.35 + 0.35 * math.abs(math.sin(GetTime() * 4))
    self.headGlow:SetAlpha(pulse)
    self.head:Show()
    self.headGlow:Show()

    -- Connect the last drawn segment to the marker, unless a strand break lies between.
    local shown = self.shown
    local connect = false
    if shown > 0 then
        local lastIdx = self.segIdx[shown]
        if i - lastIdx <= 300 then
            connect = true
            for j = lastIdx + 1, i do
                if pts[j][5] == ns.FLAG_BREAK then
                    connect = false
                    break
                end
            end
        end
    end

    if connect and not self.dotMode then
        local sx, sy = self.segX[shown], self.segY[shown]
        self.tailShadow:SetStartPoint("TOPLEFT", self.frame, sx, -sy)
        self.tailShadow:SetEndPoint("TOPLEFT", self.frame, hx, -hy)
        self.tail:SetStartPoint("TOPLEFT", self.frame, sx, -sy)
        self.tail:SetEndPoint("TOPLEFT", self.frame, hx, -hy)
        self.tailShadow:Show()
        self.tail:Show()
    else
        self.tail:Hide()
        self.tailShadow:Hide()
    end
end
