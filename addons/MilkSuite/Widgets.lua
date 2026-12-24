--[[
    MilkSuite - Widgets.lua
    Small widget helpers shared by the settings pages. Each one falls back
    to plain frames if this client lacks the Blizzard template.

    Widgets that show a setting register a Refresh function on their page;
    Suite:RefreshWindow() calls them for the page that is showing.
]]

local _, Suite = ...
local W = {}
Suite.W = W

W.refreshing = false  -- true while pages are being refreshed (ignore change events)

-- Create a frame from a template, or a plain frame if the template is missing.
function W.TryCreate(frameType, name, parent, template)
    if template then
        local ok, f = pcall(CreateFrame, frameType, name, parent, template)
        if ok and f then return f, true end
    end
    return CreateFrame(frameType, name, parent), false
end

function W.SetColor(tex, r, g, b, a)
    if tex.SetColorTexture then tex:SetColorTexture(r, g, b, a) else tex:SetTexture(r, g, b, a) end
end

function W.Tooltip(f, title, text)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function W.Register(page, fn)
    page.refreshers = page.refreshers or {}
    page.refreshers[#page.refreshers + 1] = fn
end

function W.RefreshPage(page)
    if not page or not page.refreshers then return end
    W.refreshing = true
    for _, fn in ipairs(page.refreshers) do
        local ok, err = pcall(fn)
        if not ok then Suite:Error(page.title or "Window", "refresh: " .. tostring(err)) end
    end
    W.refreshing = false
end

function W.Label(parent, text, font, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetJustifyH("LEFT")
    if width then fs:SetWidth(width) end
    fs:SetText(text or "")
    return fs
end

-- Gold section title with a thin line after it. `width` = total width.
function W.Header(parent, text, x, y, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
    local line = parent:CreateTexture(nil, "ARTWORK")
    W.SetColor(line, 1, 0.82, 0, 0.35)
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 6, 0)
    line:SetWidth(math.max(10, (width or 290) - 8 - fs:GetStringWidth()))
    return fs
end

function W.Button(parent, label, width, height, onClick)
    local b, templated = W.TryCreate("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 100, height or 22)
    if not templated or not b:GetFontString() then
        local bg = b:CreateTexture(nil, "BACKGROUND")
        W.SetColor(bg, 0.2, 0.2, 0.25, 0.9)
        bg:SetAllPoints()
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("CENTER")
        b:SetFontString(fs)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        W.SetColor(hl, 1, 1, 1, 0.15)
        hl:SetAllPoints()
    end
    b:SetText(label)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

-- Checkbox bound to get()/set(v).
function W.Check(page, label, tip, get, set, x, y)
    local cb, templated = W.TryCreate("CheckButton", nil, page, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    if not templated then
        cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
        cb:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
        cb:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
        cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    end
    if x then cb:SetPoint("TOPLEFT", x, y) end
    local fs = cb.text or cb.Text
    if not fs then
        fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("LEFT", cb, "RIGHT", 2, 1)
    end
    fs:SetFontObject("GameFontHighlight")
    fs:SetText(label)
    cb.label = fs
    cb:SetScript("OnClick", function(self)
        local v = self:GetChecked() and true or false
        pcall(PlaySound, v and 856 or 857)
        set(v)
        Suite:RefreshWindow()
    end)
    W.Tooltip(cb, label, tip)
    cb.Refresh = function() cb:SetChecked(get() and true or false) end
    W.Register(page, cb.Refresh)
    return cb
end

-- Slider bound to get()/set(v). fmt is a format string or function(v).
local sliderCount = 0
function W.Slider(page, fmt, tip, minV, maxV, step, width, get, set, x, y)
    sliderCount = sliderCount + 1
    local name = "MilkSuiteSlider" .. sliderCount
    local s, templated = W.TryCreate("Slider", name, page, "OptionsSliderTemplate")
    s:SetWidth(width or 180)
    if not templated then
        s:SetHeight(17)
        s:SetOrientation("HORIZONTAL")
        s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        local bg = s:CreateTexture(nil, "BACKGROUND")
        W.SetColor(bg, 0, 0, 0, 0.6)
        bg:SetPoint("LEFT", 0, 0); bg:SetPoint("RIGHT", 0, 0); bg:SetHeight(8)
        s:EnableMouse(true)
    end
    if x then s:SetPoint("TOPLEFT", x, y) end
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end

    local function Fmt(v)
        if type(fmt) == "function" then return fmt(v) end
        return fmt:format(v)
    end
    local function Round(v)
        v = math.floor(v / step + 0.5) * step
        return tonumber(("%.2f"):format(v))
    end

    local low, high, text = _G[name .. "Low"], _G[name .. "High"], _G[name .. "Text"]
    if not text then
        text = s:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        text:SetPoint("BOTTOM", s, "TOP", 0, 2)
    end
    if not low then
        low = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        low:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 0, -2)
    end
    if not high then
        high = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        high:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", 0, -2)
    end
    low:SetText(minV)
    high:SetText(maxV)

    s:SetScript("OnValueChanged", function(_, v)
        v = Round(v)
        text:SetText(Fmt(v))
        if W.refreshing then return end
        set(v)
        Suite:RefreshWindow()
    end)
    W.Tooltip(s, Fmt(get() or minV), tip)
    s.Refresh = function()
        local v = get() or minV
        s:SetValue(v)
        text:SetText(Fmt(v))
    end
    W.Register(page, s.Refresh)
    return s
end

function W.EditBox(parent, width, height)
    local box, templated = W.TryCreate("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width or 130, height or 20)
    if not templated then
        box:SetFontObject("ChatFontNormal")
        local bg = box:CreateTexture(nil, "BACKGROUND")
        W.SetColor(bg, 0, 0, 0, 0.7)
        bg:SetAllPoints()
        box:SetTextInsets(4, 4, 0, 0)
    end
    box:SetAutoFocus(false)
    -- a box made while its window is showing can grab the keyboard as it
    -- appears (then WASD types into it instead of moving you): let go at once
    box:ClearFocus()
    box:SetScript("OnEscapePressed", box.ClearFocus)
    return box
end

-- Lets go of the keyboard if a text box inside `frame` has it.
function W.ReleaseFocus(frame)
    local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    local o = f
    while o do
        if o == frame then f:ClearFocus(); return true end
        o = o.GetParent and o:GetParent()
    end
end

-- Resize grip in the bottom-right corner. Dragging it scales the whole window
-- (so its layout stays as designed), keeping the top-left corner in place.
-- getScale()/setScale(s) read and save the size; min/max limit it.
function W.ScaleGrip(frame, getScale, setScale, minS, maxS)
    minS, maxS = minS or 0.6, maxS or 1.6
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    W.Tooltip(grip, "Resize", "Drag to make this window bigger or smaller.")
    local function Apply(s)
        s = math.max(minS, math.min(maxS, s))
        local left, top = frame:GetLeft(), frame:GetTop()
        local old = frame:GetEffectiveScale()
        frame:SetScale(s)
        if left and top and old then
            local k = old / frame:GetEffectiveScale()
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * k, top * k)
        end
        setScale(s)
    end
    grip:SetScript("OnMouseDown", function(self)
        local x = GetCursorPosition()
        local w = (frame:GetWidth() or 300) * (frame:GetEffectiveScale() or 1)
        self.start = { x = x, s = getScale() or 1, w = w }
        self:SetScript("OnUpdate", function(g)
            local cx = GetCursorPosition()
            local st = g.start
            Apply(st.s * (st.w + (cx - st.x)) / st.w)
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        if frame.GetPoint and frame:GetPoint() and frame.SaveSpot then frame:SaveSpot() end
    end)
    frame.resizeGrip = grip
    return grip
end

-- A text line that is re-filled by fn() on each refresh.
function W.LiveText(page, font, width, fn)
    local fs = W.Label(page, "", font or "GameFontHighlightSmall", width)
    fs:SetJustifyV("TOP")
    W.Register(page, function() fs:SetText(fn() or "") end)
    return fs
end

-- Round minimap button. opts: name, icon, getAngle(), setAngle(deg),
-- onClick(button), onTooltip(tooltip)
function W.MinimapButton(opts)
    if not Minimap then return end
    local b = CreateFrame("Button", opts.name, Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture(opts.icon)
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 7, -5)
    b.icon = icon

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    local function Place()
        local a = math.rad(opts.getAngle() or 225)
        local r = (Minimap:GetWidth() / 2) + 10
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    b.Place = Place

    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            opts.setAngle(math.deg(math.atan2(cy / scale - my, cx / scale - mx)) % 360)
            Place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function(_, button) opts.onClick(button) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        opts.onTooltip(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    Place()
    return b
end
