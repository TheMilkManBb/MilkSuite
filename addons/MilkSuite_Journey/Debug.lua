--[[
    MilkSuite - MilkMan's Journey module - Debug.lua
    /mmj debug : prints what the addon can see (client, position, data, map state)
    /mmj test  : draws test shapes on the open world map, to check drawing works
]]

local ADDON_NAME = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("journey")
local MMJ = ns.MMJ

local function yesno(v) return v and "|cff40ff60yes|r" or "|cffff4040NO|r" end
local function fmt(v)
    if type(v) == "number" then
        if v == math.floor(v) then return string.format("%d", v) end
        return string.format("%.4f", v)
    end
    return tostring(v)
end

function MMJ:DebugReport()
    local P = function(...) self:Print(string.format(...)) end
    local db = self.db
    P("|cffffff00--- debug report ---|r")

    -- Client
    local version, build, _, iface = GetBuildInfo()
    P("Client %s (build %s), interface %s", fmt(version), fmt(build), fmt(iface))
    P("C_Map: %s  CreateLine: %s  UnitPosition: %s",
        yesno(C_Map and C_Map.GetPlayerMapPosition), yesno(UIParent.CreateLine), yesno(UnitPosition))

    -- Position (is recording possible?)
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
    local x, y
    if pos then x, y = pos:GetXY() end
    local info = mapID and C_Map.GetMapInfo(mapID)
    P("Your map: %s (%s)  position: %s, %s", fmt(mapID), info and info.name or "?", fmt(x), fmt(y))
    local wy, wx, _, inst = UnitPosition("player")
    P("World position: %s, %s  instance %s  in instance: %s", fmt(wx), fmt(wy), fmt(inst), tostring(IsInInstance()))

    -- Data
    local pts = db.points
    local last = pts[#pts]
    P("Recording: %s  journey on map: %s  steps: %d  deaths: %d  icons: %d",
        yesno(db.recording), yesno(db.pathMode), #pts, #db.deaths, #db.markers)
    if last then
        P("Last step: map %s at %s, %s, %d seconds ago", fmt(last[1]), fmt(last[2]), fmt(last[3]), time() - (last[4] or 0))
    end
    P("Recorder running: %s  draw mode: %s  on top: %s", yesno(self.ticker), tostring(db.drawMode), tostring(db.onTop))

    -- Map / overlay
    local map = WorldMapFrame
    P("WorldMapFrame: %s  shown: %s  map shown: %s", yesno(map), tostring(map and map:IsShown()),
        fmt(map and map.GetMapID and map:GetMapID()))
    local OV = ns.Overlay
    local canvas = OV and OV.canvas
    if canvas then
        local w, h = canvas:GetSize()
        local sc = OV.container and OV.container.GetCanvasScale and OV.container:GetCanvasScale()
        P("Canvas: %s x %s  scale %s  level %s", fmt(w), fmt(h), fmt(sc), fmt(canvas:GetFrameLevel()))
    else
        P("Canvas: |cffff4040not found|r")
    end
    if map then
        P("Layers: map %s/%s  canvas %s/%s", tostring(map:GetFrameStrata()), fmt(map:GetFrameLevel()),
            canvas and tostring(canvas:GetFrameStrata()) or "?", canvas and fmt(canvas:GetFrameLevel()) or "?")
    end
    if OV and OV.frame then
        P("Scales: UI %s  overlay %s  line width %s canvas units (%s px on screen)",
            fmt(UIParent:GetEffectiveScale()), fmt(OV.frame:GetEffectiveScale()), fmt(OV.thickness),
            fmt(OV.thickness * OV.frame:GetEffectiveScale() / UIParent:GetEffectiveScale()))
        local line = OV.lines[1]
        if line then
            P("First line: shown %s  visible %s", tostring(line:IsShown()), tostring(line:IsVisible()))
        end
    end
    if OV and OV.frame then
        local f = OV.frame
        P("Overlay: shown %s  visible %s  level %s  strata %s  size %s x %s",
            tostring(f:IsShown()), tostring(f:IsVisible()), fmt(f:GetFrameLevel()), tostring(f:GetFrameStrata()),
            fmt(f:GetWidth()), fmt(f:GetHeight()))
        P("Overlay drawing map %s: %d lines built, %d showing, %d/%d steps processed, step size %s",
            fmt(OV.mapID), OV.numSegs, OV.shown, OV.processed, #pts, fmt(OV.step))
        if last and OV.mapID then
            local px, py = OV:Project(last[1], last[2], last[3])
            P("Last step projected onto shown map: %s, %s", fmt(px), fmt(py))
        end
    else
        P("Overlay: |cffff4040not created|r")
    end
    P("Timeline: progress %s of %d, playing %s", fmt(ns.Timeline and ns.Timeline.progress), #pts,
        tostring(ns.Timeline and ns.Timeline.playing))
    if map and map:IsShown() and OV and OV.frame then
        self:ReportCoveringFrames()
    end
    P("|cffffff00--- end of report ---|r")
end

-- Lists big visible frames drawn above our overlay at the centre of the map:
-- those are what would hide the journey line.
local STRATA_RANK = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

function MMJ:ReportCoveringFrames()
    local OV = ns.Overlay
    local box = OV.container or WorldMapFrame
    local bs = box:GetEffectiveScale()
    local cx, cy = box:GetCenter()
    if not cx then return end
    cx, cy = cx * bs, cy * bs
    local minArea = (box:GetWidth() * bs) * (box:GetHeight() * bs) * 0.25
    local myRank = STRATA_RANK[OV.frame:GetFrameStrata()] or 0
    local myLevel = OV.frame:GetFrameLevel()

    local found = {}
    local f = EnumerateFrames()
    while f and #found < 8 do
        pcall(function()
            if f == OV.frame or (f.IsForbidden and f:IsForbidden()) or not f:IsVisible() then return end
            local l, b, w, h = f:GetRect()
            if not l then return end
            local s = f:GetEffectiveScale()
            l, b, w, h = l * s, b * s, w * s, h * s
            if cx < l or cx > l + w or cy < b or cy > b + h or w * h < minArea then return end
            local rank = STRATA_RANK[f:GetFrameStrata()] or 0
            if rank > myRank or (rank == myRank and f:GetFrameLevel() > myLevel) then
                local name = f:GetName() or (f.GetDebugName and f:GetDebugName()) or tostring(f)
                found[#found + 1] = string.format("%s (%s/%d)", name, f:GetFrameStrata(), f:GetFrameLevel())
            end
        end)
        f = EnumerateFrames(f)
    end
    if #found == 0 then
        self:Print("Frames covering the map centre: none found")
    else
        self:Print("|cffff8000Frames drawn above the journey at the map centre:|r")
        for _, line in ipairs(found) do self:Print("  " .. line) end
    end
end

-- Draws three test shapes on the open map for 20 seconds:
--   red line    : a line on a brand-new frame on the map canvas
--   blue line   : a line on the addon's own overlay frame
--   yellow box  : a plain square (no line API) in the middle of the map
function MMJ:RunDrawTest()
    local map = WorldMapFrame
    if not map then self:Print("No WorldMapFrame.") return end
    if not map:IsShown() then
        if ToggleWorldMap then ToggleWorldMap() else ShowUIPanel(map) end
    end
    local OV = ns.Overlay
    local canvas = (map.GetCanvas and map:GetCanvas()) or (map.ScrollContainer and map.ScrollContainer.Child)
    if not canvas then self:Print("No map canvas found.") return end
    local w, h = canvas:GetSize()

    if not self.testFrame then
        local tf = CreateFrame("Frame", nil, canvas)
        tf:SetAllPoints(canvas)
        tf:SetFrameStrata(canvas:GetFrameStrata())
        tf:SetFrameLevel(9100)
        self.testFrame = tf
        tf.box = tf:CreateTexture(nil, "OVERLAY")
        tf.box:SetColorTexture(1, 0.9, 0, 1)
        if tf.CreateLine then
            tf.red = tf:CreateLine(nil, "OVERLAY")
            tf.red:SetColorTexture(1, 0, 0, 1)
        end
    end
    local tf = self.testFrame
    tf:SetFrameStrata(canvas:GetFrameStrata())
    local scale = tf:GetEffectiveScale() / UIParent:GetEffectiveScale()
    tf.box:SetSize(40 / scale, 40 / scale)
    tf.box:ClearAllPoints()
    tf.box:SetPoint("CENTER", tf, "TOPLEFT", w / 2, -h / 2)
    if tf.red then
        tf.red:SetThickness(8 / scale)
        tf.red:SetStartPoint("TOPLEFT", tf, w * 0.1, -h * 0.1)
        tf.red:SetEndPoint("TOPLEFT", tf, w * 0.9, -h * 0.9)
    end
    tf:Show()

    -- Green square: drawn on the map window itself, on the top layer. If you see
    -- this but nothing else, something is covering the map canvas.
    if not self.testGreen then
        local gf = CreateFrame("Frame", nil, map)
        gf:SetFrameStrata("DIALOG")
        gf:SetSize(60, 60)
        gf.tex = gf:CreateTexture(nil, "OVERLAY")
        gf.tex:SetAllPoints()
        gf.tex:SetColorTexture(0.1, 1, 0.2, 1)
        self.testGreen = gf
    end
    self.testGreen:ClearAllPoints()
    self.testGreen:SetPoint("TOPLEFT", map.ScrollContainer or map, "TOPLEFT", 40, -40)
    self.testGreen:Show()

    if OV and OV.frame and OV.frame.CreateLine then
        if not self.testBlue then
            self.testBlue = OV.frame:CreateLine(nil, "OVERLAY")
            self.testBlue:SetColorTexture(0.2, 0.5, 1, 1)
        end
        self.testBlue:SetThickness(8 / scale)
        self.testBlue:SetStartPoint("TOPLEFT", OV.frame, w * 0.9, -h * 0.1)
        self.testBlue:SetEndPoint("TOPLEFT", OV.frame, w * 0.1, -h * 0.9)
        self.testBlue:Show()
    end

    self:Print("Test shapes drawn for 20 seconds. Which do you see on the map?")
    self:Print("  |cffff4040red line|r, |cff3380ffblue line|r, |cffffe600yellow square|r (middle), |cff20ff40green square|r (top-left corner)")
    C_Timer.After(0.5, function() self:SafeCall("debug", self.DebugReport, self) end)
    C_Timer.After(20, function()
        if self.testFrame then self.testFrame:Hide() end
        if self.testGreen then self.testGreen:Hide() end
        if self.testBlue then self.testBlue:Hide() end
    end)
end
