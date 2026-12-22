--[[
    MilkMan's Journey - Timeline.lua
    Video-player style controls at the bottom of the world map:
      |<   jump to the beginning
      <<   rewind (press again for faster)
      Play / Pause
      >>   fast forward (press again for faster)
      >|   jump to now
    Plus a scrub bar you can click or drag, with red X's at every death.
]]

local ADDON_NAME = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("journey")
local MMJ = ns.MMJ

local TL = {}
ns.Timeline = TL

local SPEEDS = { 1, 2, 4, 8, 16, 32 }
local FULL_REPLAY_SECONDS = 45   -- a whole journey at 1x takes about this long
local MIN_POINTS_PER_SEC  = 15
local DEATH_TEXTURE = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7"

local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max

TL.progress = 0
TL.playing  = false
TL.dir      = 1
TL.speedIdx = 1

local function NumPoints()
    return MMJ.db and #MMJ.db.points or 0
end

---------------------------------------------------------------------------
-- Playback state
---------------------------------------------------------------------------
function TL:GetProgress()
    return self.progress or 0
end

function TL:Rate()
    local base = max(MIN_POINTS_PER_SEC, NumPoints() / FULL_REPLAY_SECONDS)
    return base * SPEEDS[self.speedIdx] * self.dir
end

function TL:SetProgress(p)
    local n = NumPoints()
    self.progress = min(n, max(0, p or 0))
    self:Refresh()
end

function TL:Play()
    if NumPoints() == 0 then return end
    self.playing = true
    self:UpdateButtons()
end

function TL:Pause()
    self.playing = false
    self:UpdateButtons()
end

function TL:TogglePlay()
    if self.playing then
        self:Pause()
    else
        if self.progress >= NumPoints() then self.progress = 0 end
        self.dir, self.speedIdx = 1, 1
        self:Play()
    end
end

function TL:Rewind()
    if self.playing and self.dir < 0 then
        self.speedIdx = min(#SPEEDS, self.speedIdx + 1)
    else
        self.dir, self.speedIdx = -1, 2
    end
    if self.progress <= 0 then self.progress = NumPoints() end
    self:Play()
end

function TL:FastForward()
    if self.playing and self.dir > 0 then
        self.speedIdx = min(#SPEEDS, self.speedIdx + 1)
    else
        self.dir, self.speedIdx = 1, 2
    end
    if self.progress >= NumPoints() then self.progress = 0 end
    self:Play()
end

function TL:JumpStart()
    self:Pause()
    self:SetProgress(0)
end

function TL:JumpEnd()
    self:Pause()
    self:SetProgress(NumPoints())
end

function TL:PlayFromStart()
    self.progress = 0
    self.dir, self.speedIdx = 1, 1
    self:Play()
    self:Refresh()
end

function TL:OnDataChanged(kind)
    local n = NumPoints()
    if kind == "reset" then
        self.playing = false
        self.progress = n
    elseif kind == "point" or kind == "death" then
        -- "Live" mode: if we were sitting at the end, keep following new steps.
        if not self.playing and self.progress >= n - 1 then
            self.progress = n
        end
    end
    if self.progress > n then self.progress = n end
    if kind == "death" or kind == "reset" then self.ticksDirty = true end
    if self.frame and self.frame:IsVisible() then
        self:Refresh()
        self:UpdateButtons()
    end
end

---------------------------------------------------------------------------
-- UI helpers
---------------------------------------------------------------------------
local function MakeButton(parent, text, width, onClick, tip)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 20)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    if tip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(tip, 1, 1, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return b
end

local function CursorFraction(bar)
    local x = GetCursorPosition() / bar:GetEffectiveScale()
    local left, width = bar:GetLeft(), bar:GetWidth()
    if not left or not width or width <= 0 then return 0 end
    return min(1, max(0, (x - left) / width))
end

local function FormatPointTime(idx)
    local pts = MMJ.db.points
    local p = pts[idx]
    if not p or not p[4] then return "" end
    local first = pts[1] and pts[1][4] or p[4]
    local day = floor((p[4] - first) / 86400) + 1
    return string.format("Day %d  -  %s", day, date("%a %b %d %Y, %I:%M %p", p[4]))
end

---------------------------------------------------------------------------
-- Build the UI
---------------------------------------------------------------------------
function TL:Init()
    local map = WorldMapFrame
    local container = map.ScrollContainer or map
    self.map = map

    -- Bar along the bottom of the map --------------------------------------
    local f = CreateFrame("Frame", "MilkSuite_JourneyTimeline", map)
    f:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 6, 6)
    f:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -6, 6)
    f:SetHeight(56)
    f:SetFrameLevel(9500) -- above the journey overlay (9000) and the map art
    f:EnableMouse(true)
    self.frame = f

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.72)

    local topLine = f:CreateTexture(nil, "BORDER")
    topLine:SetPoint("TOPLEFT")
    topLine:SetPoint("TOPRIGHT")
    topLine:SetHeight(2)
    topLine:SetColorTexture(0.3, 1, 0.35, 0.8)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -7)
    title:SetText("|cff40ff60MilkMan's Journey|r")

    self.dateText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    self.dateText:SetPoint("TOP", f, "TOP", 0, -7)

    self.countText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.countText:SetPoint("TOPRIGHT", -10, -8)

    -- Transport buttons --------------------------------------------------
    local bStart = MakeButton(f, "|<", 30, function() TL:JumpStart() end, "Jump to the beginning")
    bStart:SetPoint("BOTTOMLEFT", 8, 7)
    local bRew = MakeButton(f, "<<", 34, function() TL:Rewind() end, "Rewind (click again for faster)")
    bRew:SetPoint("LEFT", bStart, "RIGHT", 2, 0)
    local bPlay = MakeButton(f, "Play", 56, function() TL:TogglePlay() end, "Play / Pause")
    bPlay:SetPoint("LEFT", bRew, "RIGHT", 2, 0)
    local bFF = MakeButton(f, ">>", 34, function() TL:FastForward() end, "Fast forward (click again for faster)")
    bFF:SetPoint("LEFT", bPlay, "RIGHT", 2, 0)
    local bEnd = MakeButton(f, ">|", 30, function() TL:JumpEnd() end, "Jump to now")
    bEnd:SetPoint("LEFT", bFF, "RIGHT", 2, 0)
    self.playButton = bPlay

    self.speedText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.speedText:SetPoint("LEFT", bEnd, "RIGHT", 8, 0)
    self.speedText:SetWidth(52)
    self.speedText:SetJustifyH("LEFT")

    -- Scrub bar ----------------------------------------------------------
    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetPoint("LEFT", self.speedText, "RIGHT", 6, 0)
    bar:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    bar:SetHeight(12)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(0.3, 1, 0.35)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:EnableMouse(true)
    self.bar = bar

    local barBG = bar:CreateTexture(nil, "BACKGROUND")
    barBG:SetPoint("TOPLEFT", -1, 1)
    barBG:SetPoint("BOTTOMRIGHT", 1, -1)
    barBG:SetColorTexture(0.12, 0.12, 0.12, 0.95)

    local spark = bar:CreateTexture(nil, "OVERLAY")
    spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:SetSize(20, 32)
    self.spark = spark

    -- Death ticks live on their own frame so they sit above the fill.
    local tickFrame = CreateFrame("Frame", nil, bar)
    tickFrame:SetAllPoints(bar)
    tickFrame:SetFrameLevel(bar:GetFrameLevel() + 2)
    self.tickFrame = tickFrame
    self.ticks = {}

    bar:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        TL.dragging = true
        TL.resumeAfterDrag = TL.playing
        TL.playing = false
        TL:SeekToCursor()
        TL:UpdateButtons()
    end)
    bar:SetScript("OnMouseUp", function()
        if not TL.dragging then return end
        TL.dragging = false
        if TL.resumeAfterDrag and TL.progress < NumPoints() then TL:Play() end
    end)
    bar:SetScript("OnEnter", function() TL.hovering = true end)
    bar:SetScript("OnLeave", function()
        TL.hovering = false
        GameTooltip:Hide()
    end)
    bar:SetScript("OnSizeChanged", function() TL.ticksDirty = true end)

    f:SetScript("OnUpdate", function(_, elapsed) MMJ:SafeCall("timeline", TL.OnUpdate, TL, elapsed) end)
    f:SetScript("OnShow", function()
        TL.ticksDirty = true
        TL:Refresh()
        TL:UpdateButtons()
    end)

    -- Journey on/off button (top right of the map, also bound to X) --------
    local toggle = CreateFrame("Button", "MilkSuite_JourneyToggle", map, "UIPanelButtonTemplate")
    toggle:SetSize(150, 22)
    toggle:SetPoint("TOPRIGHT", container, "TOPRIGHT", -8, -8)
    toggle:SetFrameLevel(f:GetFrameLevel())
    toggle:RegisterForClicks("AnyUp")
    toggle:SetScript("OnClick", function()
        MMJ:SetPathMode(not MMJ.db.pathMode)
    end)
    toggle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText("MilkMan's Journey", 0.3, 1, 0.35)
        GameTooltip:AddLine("Show or hide your journey on the map.", 1, 1, 1)
        if MMJ.db.xKey then GameTooltip:AddLine("Shortcut: press X while the map is open.", 0.8, 0.8, 0.8) end
        GameTooltip:Show()
    end)
    toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.toggle = toggle

    map:HookScript("OnShow", function() TL:OnMapShown() end)
    map:HookScript("OnHide", function() TL:OnMapHidden() end)

    self:UpdateVisibility()
end

---------------------------------------------------------------------------
-- Map show / hide, X key
---------------------------------------------------------------------------
function TL:ApplyXKey()
    if InCombatLockdown() then
        self.bindingPending = true
        return
    end
    self.bindingPending = false
    ClearOverrideBindings(self.toggle)
    if MMJ.db.xKey and self.map:IsShown() then
        SetOverrideBindingClick(self.toggle, true, "X", "MilkSuite_JourneyToggle")
    end
end

function TL:OnCombatEnded()
    if self.bindingPending then self:ApplyXKey() end
end

function TL:OnMapShown()
    if MMJ.pendingAutoplay then
        MMJ.pendingAutoplay = false
        self:PlayFromStart()
    else
        self.playing = false
        self.progress = NumPoints()
    end
    self:UpdateVisibility()
    self:Refresh()
    self:UpdateButtons()
    self:ApplyXKey()
end

function TL:OnMapHidden()
    self.playing = false
    self.dragging = false
    self:ApplyXKey()
end

function TL:UpdateVisibility()
    if not self.frame then return end
    local on = MMJ.db.pathMode
    self.frame:SetShown(on)
    self.toggle:SetText(on and "|cff40ff60Journey: ON|r" or "|cffaaaaaaJourney: OFF|r")
    if on and self.map:IsShown() then
        self:Refresh()
        self:UpdateButtons()
    end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
function TL:SeekToCursor()
    self.progress = CursorFraction(self.bar) * NumPoints()
    self:Refresh()
end

function TL:RebuildTicks()
    self.ticksDirty = false
    local n = NumPoints()
    local width = self.bar:GetWidth()
    local count = 0
    if n > 0 and width and width > 0 then
        for _, d in ipairs(MMJ.db.deaths) do
            count = count + 1
            local tick = self.ticks[count]
            if not tick then
                tick = self.tickFrame:CreateTexture(nil, "OVERLAY")
                tick:SetTexture(DEATH_TEXTURE)
                tick:SetSize(12, 12)
                self.ticks[count] = tick
            end
            tick:ClearAllPoints()
            tick:SetPoint("CENTER", self.bar, "LEFT", (d.idx / n) * width, 0)
            tick:Show()
        end
    end
    for i = count + 1, #self.ticks do
        self.ticks[i]:Hide()
    end
end

function TL:Refresh()
    if not self.frame or not MMJ.db then return end
    if self.ticksDirty then self:RebuildTicks() end

    local n = NumPoints()
    local p = self.progress
    local frac = (n > 0) and (p / n) or 0
    self.bar:SetValue(frac)
    self.spark:ClearAllPoints()
    self.spark:SetPoint("CENTER", self.bar, "LEFT", frac * (self.bar:GetWidth() or 0), 0)
    self.spark:SetShown(n > 0 and frac > 0 and frac < 1)

    if n == 0 then
        self.dateText:SetText("Your journey has not begun yet - go take a walk!")
        self.countText:SetText("")
    else
        local idx = max(1, min(n, ceil(p)))
        self.dateText:SetText(FormatPointTime(idx))
        local deathsSoFar = MMJ:CountDeathsUpTo(p)
        self.countText:SetText(string.format("Steps %s / %s    |cffff5050Deaths %d / %d|r",
            MMJ:FormatNumber(floor(p)), MMJ:FormatNumber(n), deathsSoFar, #MMJ.db.deaths))
    end

    if ns.Overlay then ns.Overlay:ApplyProgress(p) end
    self:UpdateSpeedText()
end

function TL:UpdateSpeedText()
    if not self.speedText then return end
    local n = NumPoints()
    if self.playing then
        local s = SPEEDS[self.speedIdx] .. "x"
        self.speedText:SetText(self.dir < 0 and ("|cffffd000<< " .. s .. "|r") or ("|cff40ff60> " .. s .. "|r"))
    elseif n > 0 and self.progress >= n then
        self.speedText:SetText("|cffff5050LIVE|r")
    else
        self.speedText:SetText("|cffaaaaaaPaused|r")
    end
end

function TL:UpdateButtons()
    if not self.playButton then return end
    self.playButton:SetText(self.playing and "Pause" or "Play")
    self:UpdateSpeedText()
end

function TL:OnUpdate(elapsed)
    -- Keep the bar and button on the map's draw layer (see MapOverlay SyncStrata).
    local strata = self.map:GetFrameStrata()
    if strata and (strata ~= self.frame:GetFrameStrata() or self.frame:GetFrameLevel() ~= 9500) then
        self.frame:SetFrameStrata(strata)
        self.toggle:SetFrameStrata(strata)
        self.frame:SetFrameLevel(9500)
        self.toggle:SetFrameLevel(self.frame:GetFrameLevel())
    end
    if self.dragging then
        if not IsMouseButtonDown("LeftButton") then
            self.dragging = false
            if self.resumeAfterDrag and self.progress < NumPoints() then self:Play() end
        else
            self:SeekToCursor()
        end
    end

    if self.playing then
        local n = NumPoints()
        local p = self.progress + self:Rate() * elapsed
        if p >= n then
            p = n
            self.playing = false
            self:UpdateButtons()
        elseif p <= 0 then
            p = 0
            self.playing = false
            self:UpdateButtons()
        end
        self.progress = p
        self:Refresh()
    elseif ns.Overlay and ns.Overlay.head and ns.Overlay.head:IsShown() then
        -- keep the traveler marker pulsing while paused
        ns.Overlay:UpdateHead(self.progress)
    end

    -- Hover tooltip on the scrub bar.
    if self.hovering then
        self.hoverElapsed = (self.hoverElapsed or 0) + elapsed
        if self.hoverElapsed > 0.05 then
            self.hoverElapsed = 0
            local n = NumPoints()
            if n > 0 then
                local frac = CursorFraction(self.bar)
                local idx = max(1, min(n, ceil(frac * n)))
                GameTooltip:SetOwner(self.bar, "ANCHOR_CURSOR")
                GameTooltip:SetText(FormatPointTime(idx), 1, 1, 1)
                local near = (8 / max(1, self.bar:GetWidth())) * n
                for _, d in ipairs(MMJ.db.deaths) do
                    if math.abs(d.idx - frac * n) <= near then
                        GameTooltip:AddLine("Died: " .. (d.zone or "?") ..
                            (d.killer and (" - " .. d.killer) or ""), 1, 0.3, 0.3)
                    end
                end
                GameTooltip:AddLine("Click or drag to jump", 0.3, 1, 0.35)
                GameTooltip:Show()
            end
        end
    end
end
