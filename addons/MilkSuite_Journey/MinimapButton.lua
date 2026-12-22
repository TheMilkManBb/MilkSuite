--[[
    MilkMan's Journey - MinimapButton.lua
    Draggable minimap button (no libraries needed).
      Left-click : open the map and replay your journey
      Right-click: pause / resume recording
      Drag       : move the button around the minimap
]]

local ADDON_NAME = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("journey")
local MMJ = ns.MMJ

local MB = {}
ns.Minimap = MB

local ICON = "Interface\\Icons\\INV_Misc_Map_01"

local function UpdatePosition(btn)
    local angle = math.rad(MMJ.db.minimap.angle or 215)
    local radius = (Minimap:GetWidth() / 2) + 10
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function OnDragUpdate(btn)
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    MMJ.db.minimap.angle = math.deg(math.atan2(cy - my, cx - mx)) % 360
    UpdatePosition(btn)
end

function MB:Init()
    if self.button then return end

    local btn = CreateFrame("Button", "MilkSuite_JourneyMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetMovable(true)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    self.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    -- small red dot when recording is paused
    local paused = btn:CreateTexture(nil, "OVERLAY", nil, 1)
    paused:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_7")
    paused:SetSize(12, 12)
    paused:SetPoint("BOTTOMRIGHT", -4, 4)
    self.pausedIcon = paused

    btn:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            MMJ:SetRecording(not MMJ.db.recording)
        else
            MMJ:OpenJourney()
        end
    end)

    btn:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", OnDragUpdate)
        GameTooltip:Hide()
    end)
    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("MilkMan's Journey", 0.3, 1, 0.35)
        local db = MMJ.db
        GameTooltip:AddLine(string.format("%s steps  -  %d deaths", MMJ:FormatNumber(#db.points), #db.deaths), 1, 1, 1)
        if db.recording then
            GameTooltip:AddLine("Recording", 0.3, 1, 0.35)
        else
            GameTooltip:AddLine("Recording paused", 1, 0.3, 0.3)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cffffff00Left-click|r replay your journey", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("|cffffff00Right-click|r pause / resume recording", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("|cffffff00Drag|r move this button", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.button = btn
    UpdatePosition(btn)
    self:Update()
end

function ns.SetMinimapShown(show)
    if MMJ.db then MMJ.db.minimap.hide = not show end
    MB:Update()
end

function MB:Update()
    if not self.button then return end
    self.button:SetShown(not MMJ.db.minimap.hide)
    self.icon:SetDesaturated(not MMJ.db.recording)
    self.pausedIcon:SetShown(not MMJ.db.recording)
end
