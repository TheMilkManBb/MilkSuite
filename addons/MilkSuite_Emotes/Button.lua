-- Emote bar: the small button you drag anywhere, and the bar it opens.
local _, EM = ...

local CELL_W, CELL_H, PIC = 62, 54, 32
local button, bar, editCell
local cells = {}

local function SavePlace()
    local point, _, _, x, y = button:GetPoint()
    EM.db.pos = { point or "CENTER", math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }
end

-- A picture with the emote's first letter over it (shown on the bubble).
function EM.MakePicture(parent, size)
    local tex = parent:CreateTexture(nil, "ARTWORK")
    tex:SetSize(size, size)
    local letter = parent:CreateFontString(nil, "OVERLAY", size >= 32 and "GameFontHighlightLarge" or "GameFontHighlight")
    letter:SetPoint("CENTER", tex, "CENTER", 0, size * 0.06)
    return tex, letter
end

local function MakeCell(i)
    local c = CreateFrame("Button", nil, bar)
    c:SetSize(CELL_W, CELL_H)
    c.icon, c.letter = EM.MakePicture(c, PIC)
    c.icon:SetPoint("TOP", 0, -3)
    c.label = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.label:SetPoint("BOTTOM", 0, 3)
    c.label:SetWidth(CELL_W - 2)
    local hl = c:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    c:SetScript("OnClick", function(self)
        if self.token then EM.Do(self.token) end
        bar:Hide()
    end)
    c:SetScript("OnEnter", function(self)
        if not self.token then return end
        local e = EM.Info(self.token)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(EM.Name(self.token))
        if e then GameTooltip:AddLine(e.cmd, 0.7, 0.7, 0.7) end
        GameTooltip:AddLine("Aims at your target, if you have one.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cells[i] = c
    return c
end

local function BuildBar()
    bar = CreateFrame("Frame", "MilkSuite_EmoteBarBox", UIParent, "BackdropTemplate")
    bar:SetFrameStrata("DIALOG")
    bar:SetClampedToScreen(true)
    bar:EnableMouse(true)
    if bar.SetBackdrop then
        bar:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        bar:SetBackdropColor(0, 0, 0, 0.85)
    end
    tinsert(UISpecialFrames, "MilkSuite_EmoteBarBox")
    bar:Hide()
    editCell = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    editCell:SetSize(60, 20)
    editCell:SetText("Edit")
    editCell:SetScript("OnClick", function()
        bar:Hide()
        if EM.OpenEdit then EM.OpenEdit() end
    end)
end

local function LayoutBar()
    local list = EM.Chosen()
    local per = EM.db.perRow or 4
    for _, c in ipairs(cells) do c:Hide(); c.token = nil end
    for i, token in ipairs(list) do
        local c = cells[i] or MakeCell(i)
        c.token = token
        c.row, c.col = math.floor((i - 1) / per) + 1, (i - 1) % per + 1
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", bar, "TOPLEFT", 6 + (c.col - 1) * CELL_W, -6 - (c.row - 1) * CELL_H)
        EM.ShowPicture(c.icon, c.letter, token)
        c.label:SetText(EM.Name(token))
        c:Show()
    end
    local rowsN = math.max(1, math.ceil(#list / per))
    local cols = math.max(1, math.min(per, #list))
    bar:SetSize(12 + math.max(cols * CELL_W, 64), 12 + rowsN * CELL_H + 24)
    editCell:ClearAllPoints()
    editCell:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -6, 6)
    editCell:Show()
end

-- Opens next to the button: above it when the button is low on the screen,
-- below it when it's high.
local function PlaceBar()
    bar:ClearAllPoints()
    local top = button.GetTop and button:GetTop()
    local h = UIParent.GetHeight and UIParent:GetHeight()
    if top and h and top > h * 0.5 then
        bar:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
    else
        bar:SetPoint("BOTTOMLEFT", button, "TOPLEFT", 0, 4)
    end
end

function EM.ToggleBar()
    if not bar then BuildBar() end
    if bar:IsShown() then bar:Hide() return end
    LayoutBar()
    PlaceBar()
    bar:Show()
end

function EM.HideBar() if bar then bar:Hide() end end
function EM.BarCells()
    local list = {}
    for _, c in ipairs(cells) do if c.token and c:IsShown() then list[#list + 1] = c end end
    return list
end
function EM.BarEditCell() return editCell end

function EM.Refresh()
    if button then
        local first = EM.Chosen()[1] or "WAVE"
        EM.ShowPicture(button.icon, button.letter, first)
    end
    if bar and bar:IsShown() then LayoutBar() end
    if EM.RefreshWheel then EM.RefreshWheel() end
end

function EM.BuildButton()
    if button then return button end
    button = CreateFrame("Button", "MilkSuite_EmoteButton", UIParent)
    button:SetSize(36, 36)
    local pos = EM.db.pos
    if type(pos) == "table" and pos[1] then button:SetPoint(pos[1], UIParent, pos[1], pos[2] or 0, pos[3] or 0)
    else button:SetPoint("CENTER", UIParent, "CENTER", 0, -200) end
    button:SetFrameStrata("MEDIUM")
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton", "RightButton")
    button:SetScript("OnDragStart", function(self, which)
        -- in wheel style a plain hold-and-move is the wheel: move with Shift or the right button
        if EM.db.style == "wheel" and which ~= "RightButton" and not IsShiftKeyDown() then return end
        self.dragging = true
        EM.HideBar()
        if EM.CancelWheel then EM.CancelWheel() end
        self:StartMoving()
    end)
    button:SetScript("OnDragStop", function(self)
        if not self.dragging then
            if EM.WheelRelease then EM.WheelRelease() end
            return
        end
        self:StopMovingOrSizing()
        self.dragging = false
        self.draggedAt = GetTime()
        SavePlace()
    end)
    button:SetScript("OnClick", function(self)
        if self.draggedAt and GetTime() - self.draggedAt < 0.3 then return end
        if EM.db.style == "bar" then EM.ToggleBar() end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Emote bar")
        if EM.db.style == "wheel" then
            GameTooltip:AddLine("Hold the mouse button down, move toward an emote and let go. Let go in the middle to close.", 1, 1, 1, true)
        else
            GameTooltip:AddLine("Click for your emotes.", 1, 1, 1, true)
        end
        if EM.db.style == "wheel" then
            GameTooltip:AddLine("Shift-drag or right-drag to move it. /emotes edit to choose emotes.", 0.7, 0.7, 0.7, true)
        else
            GameTooltip:AddLine("Drag to move it. /emotes edit to choose emotes.", 0.7, 0.7, 0.7, true)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button.icon, button.letter = EM.MakePicture(button, 36)
    button.icon:SetAllPoints()
    local hl = button:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.2)
    EM.button = button
    EM.Refresh()
    button:SetShown(EM.db.shown ~= false)
    if EM.SetUpWheel then EM.SetUpWheel(button) end
    return button
end
