-- Emote bar: the wheel. Hold the mouse button down on the small button, move
-- toward an emote and let go to do it; let go in the middle to close. A quick
-- click leaves the wheel open: click toward an emote, or in the middle to close.
local _, EM = ...

EM.WHEEL_MAX = 12     -- slices stay easy to hit
EM.DEAD = 24          -- pixels around the middle that point at nothing
local RADIUS, SLOT = 90, 36
local QUICK = 0.3     -- a press shorter than this is a click

local wheel, catcher, nameText
local slots = {}
local list = {}
local lit, downAt, clickMode

-- Which slice (1 = straight up, then clockwise) the mouse points at, or nil
-- in the middle. dx, dy: from the middle, y going up.
function EM.WheelSliceAt(dx, dy, n)
    if not n or n < 1 then return nil end
    if dx * dx + dy * dy < EM.DEAD * EM.DEAD then return nil end
    local angle = math.atan2(dx, dy)
    if angle < 0 then angle = angle + 2 * math.pi end
    local w = 2 * math.pi / n
    return math.floor((angle + w / 2) / w) % n + 1
end

local function Offset()
    local b = EM.button
    local cx, cy = b:GetCenter()
    local s = b:GetEffectiveScale() or 1
    local x, y = GetCursorPosition()
    return x / s - (cx or 0), y / s - (cy or 0)
end

local function Pointed()
    local dx, dy = Offset()
    return EM.WheelSliceAt(dx, dy, #list)
end

local function Light(i)
    lit = i
    for k, s in ipairs(slots) do
        if s:IsShown() then s.glow:SetShown(k == i) end
    end
    nameText:SetText(i and list[i] and EM.Name(list[i]) or (clickMode and "Click here to close" or "Let go here to close"))
end

local function Build()
    wheel = CreateFrame("Frame", "MilkSuite_EmoteWheel", UIParent)
    wheel:SetSize(2 * (RADIUS + SLOT), 2 * (RADIUS + SLOT))
    wheel:SetFrameStrata("DIALOG")
    wheel:Hide()
    local ring = wheel:CreateTexture(nil, "BACKGROUND")
    ring:SetSize(2 * RADIUS + SLOT + 12, 2 * RADIUS + SLOT + 12)
    ring:SetPoint("CENTER")
    ring:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    ring:SetVertexColor(0, 0, 0, 0.6)
    nameText = wheel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameText:SetPoint("CENTER", 0, -30)
    wheel:SetScript("OnUpdate", function() Light(Pointed()) end)
    -- after a quick click, the next click anywhere decides
    catcher = CreateFrame("Button", "MilkSuite_EmoteWheelCatcher", UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:EnableMouse(true)
    catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    catcher:SetScript("OnClick", function() EM.WheelClick() end)
    catcher:Hide()
    tinsert(UISpecialFrames, "MilkSuite_EmoteWheel")
    wheel:SetScript("OnHide", function() catcher:Hide(); clickMode = false end)
end

local function MakeSlot(i)
    local s = CreateFrame("Frame", nil, wheel)
    s:SetSize(SLOT, SLOT)
    s.icon, s.letter = EM.MakePicture(s, SLOT)
    s.icon:SetAllPoints()
    s.glow = s:CreateTexture(nil, "OVERLAY")
    s.glow:SetPoint("TOPLEFT", -4, 4)
    s.glow:SetPoint("BOTTOMRIGHT", 4, -4)
    s.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    s.glow:SetBlendMode("ADD")
    s.glow:Hide()
    slots[i] = s
    return s
end

function EM.RefreshWheel()
    if not wheel then return end
    list = {}
    for i, t in ipairs(EM.Chosen()) do
        if i > EM.WHEEL_MAX then break end
        list[i] = t
    end
    for _, s in ipairs(slots) do s:Hide() end
    local n = #list
    for i, token in ipairs(list) do
        local s = slots[i] or MakeSlot(i)
        local a = (i - 1) * 2 * math.pi / n
        s:ClearAllPoints()
        s:SetPoint("CENTER", wheel, "CENTER", RADIUS * math.sin(a), RADIUS * math.cos(a))
        EM.ShowPicture(s.icon, s.letter, token)
        s:Show()
    end
end

function EM.WheelCount()
    if not wheel then Build() end
    EM.RefreshWheel()
    return #list
end

function EM.Wheel()
    if not wheel then Build() end
    return wheel
end

function EM.LitSlice() return lit end

local function Open()
    if not wheel then Build() end
    EM.RefreshWheel()
    if #list == 0 then return end
    wheel:ClearAllPoints()
    wheel:SetPoint("CENTER", EM.button, "CENTER")
    clickMode = false
    wheel:Show()
    Light(nil)
end

local function Finish(i)
    local token = i and list[i]
    wheel:Hide()
    if token then EM.Do(token) end
end

function EM.CancelWheel()
    if wheel then wheel:Hide() end
    downAt = nil
end

-- the click that follows a quick click
function EM.WheelClick()
    if not (wheel and wheel:IsShown()) then return end
    Finish(Pointed())
end

function EM.SetUpWheel(button)
    button:SetScript("OnMouseDown", function(self, which)
        if EM.db.style ~= "wheel" or which ~= "LeftButton" or IsShiftKeyDown() then return end
        if wheel and wheel:IsShown() and clickMode then return end
        downAt = GetTime()
        Open()
    end)
    button:SetScript("OnMouseUp", function(self, which)
        if which == "LeftButton" then EM.WheelRelease() end
    end)
end

-- Letting go of a press that opened the wheel. Called on mouse up, and when
-- the game ends the hold-and-move as a drag instead.
function EM.WheelRelease()
        if not downAt then return end
        local held = GetTime() - downAt
        downAt = nil
        if not (wheel and wheel:IsShown()) then return end
        local i = Pointed()
        if not i and held < QUICK then
            clickMode = true
            catcher:Show()
            Light(nil)
            return
        end
        Finish(i)
end
