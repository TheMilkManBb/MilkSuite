-- Emote bar: the Edit window. Every emote in the game with a tick box (left),
-- your emotes in order with Up / Down (right), how many a row, bar or wheel.
local _, EM = ...

local ROW_H, TOP, BOTTOM = 18, 64, 96
local win, box, note, perRow, barBtn, wheelBtn, upBtn, downBtn
local left, right = {}, {}
local filter = ""
local leftOffset, rightOffset = 0, 0
local selected
local visible = 10
local widgets = {}

-- Add (at the end) or take off. Taking off tells the core's data guard
-- that the shorter list is on purpose.
function EM.SetChosen(token, on)
    local list = EM.db.chosen
    if on then
        for _, t in ipairs(list) do if t == token then return end end
        list[#list + 1] = token
    else
        if MilkSuite and MilkSuite.AllowShrink then MilkSuite:AllowShrink("MilkSuite_EmotesDB") end
        for i = #list, 1, -1 do if list[i] == token then table.remove(list, i) end end
        if selected == token then selected = nil end
    end
    EM.Refresh()
end

function EM.Move(token, to)
    local list = EM.db.chosen
    local from
    for i, t in ipairs(list) do if t == token then from = i end end
    if not from then return end
    to = math.max(1, math.min(#list, to))
    table.remove(list, from)
    table.insert(list, to, token)
    EM.Refresh()
    EM.RefreshEdit()
end

local function Matches()
    local out, f = {}, filter:lower()
    for _, e in ipairs(EM.All()) do
        if f == "" or e.name:lower():find(f, 1, true) or e.cmd:lower():find(f, 1, true) then out[#out + 1] = e end
    end
    return out
end

local function IsChosen(token)
    for _, t in ipairs(EM.db.chosen) do if t == token then return true end end
    return false
end

local function MakeRow(side, i, x)
    local r = CreateFrame("Button", nil, win)
    r:SetSize(200, ROW_H - 1)
    r:SetPoint("TOPLEFT", x, -TOP - (i - 1) * ROW_H)
    r:EnableMouseWheel(true)
    r.icon, r.letter = EM.MakePicture(r, 16)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetJustifyH("LEFT")
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.12)
    if side == "left" then
        r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
        r.check:SetSize(20, 20)
        r.check:SetPoint("LEFT", 0, 0)
        r.check:SetScript("OnClick", function(self)
            if r.token then EM.SetChosen(r.token, self:GetChecked() and true or false) end
            EM.RefreshEdit()
        end)
        r.icon:SetPoint("LEFT", r.check, "RIGHT", 2, 0)
        r:SetScript("OnClick", function() r.check:SetChecked(not r.check:GetChecked()); r.check:Click() end)
        r:SetScript("OnMouseWheel", function(_, d) leftOffset = leftOffset - d * 3; EM.RefreshEdit() end)
    else
        r.icon:SetPoint("LEFT", 2, 0)
        r.sel = r:CreateTexture(nil, "BACKGROUND")
        r.sel:SetAllPoints()
        r.sel:SetColorTexture(1, 0.82, 0, 0.25)
        r:SetScript("OnClick", function() selected = r.token; EM.RefreshEdit() end)
        r:SetScript("OnMouseWheel", function(_, d) rightOffset = rightOffset - d * 3; EM.RefreshEdit() end)
    end
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.text:SetWidth(150)
    return r
end

local function Build()
    win = CreateFrame("Frame", "MilkSuite_EmoteEdit", UIParent, "BackdropTemplate")
    win:SetSize(480, TOP + 17 * ROW_H + BOTTOM)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if win.SetBackdrop then
        win:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 } })
    end
    tinsert(UISpecialFrames, "MilkSuite_EmoteEdit")
    win:Hide()
    visible = 17
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("Emote bar: choose your emotes")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    box = CreateFrame("EditBox", nil, win, "InputBoxTemplate")
    box:SetSize(190, 20)
    box:SetPoint("TOPLEFT", 22, -36)
    box:SetAutoFocus(false)
    box:SetScript("OnTextChanged", function(self) EM.SetEditFilter(self:GetText() or "") end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    local yours = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    yours:SetPoint("TOPLEFT", 250, -40)
    yours:SetText("Your emotes, in order")

    for i = 1, visible do
        left[i] = MakeRow("left", i, 14)
        right[i] = MakeRow("right", i, 250)
    end

    upBtn = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    upBtn:SetSize(64, 20)
    upBtn:SetText("Up")
    upBtn:SetPoint("BOTTOMLEFT", 250, BOTTOM - 26)
    upBtn:SetScript("OnClick", function()
        if not selected then return end
        for i, t in ipairs(EM.db.chosen) do if t == selected then EM.Move(t, i - 1) return end end
    end)
    downBtn = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    downBtn:SetSize(64, 20)
    downBtn:SetText("Down")
    downBtn:SetPoint("LEFT", upBtn, "RIGHT", 4, 0)
    downBtn:SetScript("OnClick", function()
        if not selected then return end
        for i, t in ipairs(EM.db.chosen) do if t == selected then EM.Move(t, i + 1) return end end
    end)
    local hint = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", downBtn, "RIGHT", 6, 0)
    hint:SetText("Click one, then move it")

    -- bar or wheel, how many a row
    local styleLabel = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    styleLabel:SetPoint("BOTTOMLEFT", 16, 46)
    styleLabel:SetText("Look:")
    barBtn = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    barBtn:SetSize(60, 20)
    barBtn:SetText("Bar")
    barBtn:SetPoint("LEFT", styleLabel, "RIGHT", 6, 0)
    barBtn:SetScript("OnClick", function() EM.db.style = "bar"; EM.Refresh(); EM.RefreshEdit() end)
    wheelBtn = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    wheelBtn:SetSize(60, 20)
    wheelBtn:SetText("Wheel")
    wheelBtn:SetPoint("LEFT", barBtn, "RIGHT", 4, 0)
    wheelBtn:SetScript("OnClick", function() EM.db.style = "wheel"; EM.HideBar(); EM.Refresh(); EM.RefreshEdit() end)

    perRow = CreateFrame("Slider", "MilkSuite_EmotePerRow", win, "OptionsSliderTemplate")
    perRow:SetWidth(150)
    perRow:SetPoint("BOTTOMLEFT", 270, 46)
    perRow:SetMinMaxValues(2, 8)
    perRow:SetValueStep(1)
    if perRow.SetObeyStepOnDrag then perRow:SetObeyStepOnDrag(true) end
    local low, high, text = _G.MilkSuite_EmotePerRowLow, _G.MilkSuite_EmotePerRowHigh, _G.MilkSuite_EmotePerRowText
    if low then low:SetText("2") end
    if high then high:SetText("8") end
    perRow.label = text
    perRow:SetScript("OnValueChanged", function(self, v)
        if self.busy then return end
        EM.db.perRow = math.max(2, math.min(8, math.floor((v or 4) + 0.5)))
        if self.label then self.label:SetText("Emotes a row (bar): " .. EM.db.perRow) end
        EM.Refresh()
    end)

    note = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("BOTTOMLEFT", 16, 18)
    note:SetTextColor(1, 0.6, 0.2)

    widgets = { up = upBtn, down = downBtn, perRow = perRow, bar = barBtn, wheel = wheelBtn, note = note, search = box }
end

function EM.RefreshEdit()
    if not win then return end
    -- left: every emote
    local list = Matches()
    leftOffset = math.max(0, math.min(leftOffset, #list - visible))
    for i, r in ipairs(left) do
        local e = list[leftOffset + i]
        if e then
            r.token = e.token
            EM.ShowPicture(r.icon, r.letter, e.token)
            r.text:SetText(e.name .. "  |cff888888" .. e.cmd .. "|r")
            r.check:SetChecked(IsChosen(e.token))
            r:Show()
        else
            r.token = nil; r:Hide()
        end
    end
    -- right: yours, in order
    local mine = EM.Chosen()
    rightOffset = math.max(0, math.min(rightOffset, #mine - visible))
    for i, r in ipairs(right) do
        local t = mine[rightOffset + i]
        if t then
            r.token = t
            EM.ShowPicture(r.icon, r.letter, t)
            r.text:SetText((rightOffset + i) .. ". " .. EM.Name(t))
            r.sel:SetShown(t == selected)
            r:Show()
        else
            r.token = nil; r:Hide()
        end
    end
    -- the look
    if EM.db.style == "wheel" then wheelBtn:LockHighlight(); barBtn:UnlockHighlight()
    else barBtn:LockHighlight(); wheelBtn:UnlockHighlight() end
    perRow.busy = true
    perRow:SetValue(EM.db.perRow)
    perRow.busy = false
    if perRow.label then perRow.label:SetText("Emotes a row (bar): " .. EM.db.perRow) end
    if EM.db.style == "wheel" and #mine > EM.WHEEL_MAX then
        note:SetText(("The wheel shows only your first %d emotes (you have %d)."):format(EM.WHEEL_MAX, #mine))
    else
        note:SetText("")
    end
end

function EM.SetEditFilter(text)
    filter = text or ""
    leftOffset = 0
    if box and box:GetText() ~= filter then box:SetText(filter) end
    EM.RefreshEdit()
end

function EM.OpenEdit()
    if not EM.db then return end
    if not win then Build() end
    win:Show()
    EM.RefreshEdit()
end

function EM.EditRows() return left end
function EM.EditWidgets() return widgets end
