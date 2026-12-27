-- Finder: the search window. Type a name, point at a result to see its real
-- tooltip, Shift-click to put it in chat. Drag the title to move it, the
-- corner to resize it; A-/A+ change the text size.
local _, FD = ...
local Suite = MilkSuite

local ROW_H, LIST_TOP, LIST_BOTTOM = 18, 88, 52
local SCROLL_STEP = 3

local win, box, status, seenCheck, bar, grip, textPlus, textMinus
local rows, tabs = {}, {}
local results = {}
local offset, visible = 0, 10
local query, tab = "", "all"
local since = 0

local function Commas(n)
    local s = tostring(math.floor(n or 0))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local function Icon(id)
    local f = C_Item and C_Item.GetItemIconByID
    local ok, icon = pcall(f or function() end, id)
    return ok and icon or 134400
end

-- the item's link, or one built from the saved name when the game hasn't
-- loaded the item yet
function FD.LinkFor(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if f then
        local ok, _, link = pcall(f, id)
        if ok and link then return link end
    end
    local name = FD.db and FD.db.names[id] or ("item " .. id)
    return ("|cffffffff|Hitem:%d::::::::::::::|h[%s]|h|r"):format(id, name)
end

local function StatusText()
    local db = FD.db
    if db.settings.onlySeen then
        local n = 0
        for _ in pairs(db.seen) do n = n + 1 end
        return "Items you've seen: " .. Commas(n)
    end
    local p = FD.Progress()
    local pct = FD.ProgressText()
    if p.done then return "All items: " .. Commas(p.have) end
    if p.walking then return "Counting items: " .. pct end
    return (p.rescan and "Checking: " or "Names: ") .. Commas(p.have) .. " of " .. Commas(p.total) .. " (" .. pct .. ")"
end

local function Render()
    if not win then return end
    local total = #results
    local maxOffset = math.max(0, total - visible)
    if offset > maxOffset then offset = maxOffset end
    if offset < 0 then offset = 0 end
    for i, row in ipairs(rows) do
        local id = i <= visible and results[offset + i]
        if id then
            row.itemID = id
            row.icon:SetTexture(Icon(id))
            row.text:SetText(FD.db.names[id] or ("item " .. id))
            row:Show()
        else
            row.itemID = nil
            row:Hide()
        end
    end
    bar.busy = true
    bar:SetMinMaxValues(0, maxOffset)
    bar:SetValue(offset)
    bar.busy = false
    bar:SetShown(maxOffset > 0)
    if query == "" then
        win.hint:SetText("Type part of an item's name.")
    elseif total == 0 then
        win.hint:SetText("Nothing found.")
    else
        win.hint:SetText("")
    end
    status:SetText(StatusText())
    win.count:SetText(total > visible and ("%d-%d of %s"):format(offset + 1, math.min(offset + visible, total), Commas(total)) or "")
end

-- Search again and redraw. keep = stay at the same scroll spot.
function FD.Refresh(keep)
    if not win then return end
    results = FD.Search(query, tab, FD.db.settings.onlySeen)
    if not keep then offset = 0 end
    if seenCheck then seenCheck:SetChecked(FD.db.settings.onlySeen and true or false) end
    for key, b in pairs(tabs) do
        if key == tab then b:LockHighlight() else b:UnlockHighlight() end
    end
    Render()
end

local function Scroll(delta)
    offset = offset - delta * SCROLL_STEP
    Render()
end

local function MakeRow(i)
    local row = CreateFrame("Button", nil, win)
    row:SetHeight(ROW_H - 1)
    row:SetPoint("TOPLEFT", 14, -LIST_TOP - (i - 1) * ROW_H)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, d) Scroll(d) end)
    row:RegisterForClicks("LeftButtonUp")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
    row.text:SetJustifyH("LEFT")
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.12)
    row:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID)
        else GameTooltip:SetHyperlink("item:" .. self.itemID) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self)
        if self.itemID and IsShiftKeyDown() and ChatEdit_InsertLink then
            ChatEdit_InsertLink(FD.LinkFor(self.itemID))
        end
    end)
    rows[i] = row
    return row
end

local function Layout()
    if not win then return end
    local w, h = win:GetWidth() or 420, win:GetHeight() or 360
    visible = math.max(3, math.floor((h - LIST_TOP - LIST_BOTTOM) / ROW_H))
    for i = 1, visible do if not rows[i] then MakeRow(i) end end
    for _, row in ipairs(rows) do
        row:SetWidth(w - 28 - 18)
        row.text:SetWidth(w - 28 - 18 - 22)
    end
    box:SetWidth(w - 36)
    local tw = math.floor((w - 28) / #FD.TAB_ORDER)
    for i, key in ipairs(FD.TAB_ORDER) do
        tabs[key]:SetWidth(tw - 2)
        tabs[key]:ClearAllPoints()
        tabs[key]:SetPoint("TOPLEFT", 14 + (i - 1) * tw, -62)
    end
    bar:SetHeight(math.max(20, visible * ROW_H))
    Render()
end

local function SavePlace()
    local x, y = win:GetCenter()
    if x and y then FD.db.settings.x, FD.db.settings.y = math.floor(x + 0.5), math.floor(y + 0.5) end
end

local function BuildWindow()
    local s = FD.db.settings
    win = CreateFrame("Frame", "MilkSuite_FinderWindow", UIParent, "BackdropTemplate")
    win:SetSize(s.w, s.h)
    if s.x and s.y then win:SetPoint("CENTER", UIParent, "BOTTOMLEFT", s.x, s.y) else win:SetPoint("CENTER") end
    win:SetFrameStrata("DIALOG")
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, d) Scroll(d) end)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePlace() end)
    if win.SetBackdrop then
        win:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 } })
    end
    tinsert(UISpecialFrames, "MilkSuite_FinderWindow")
    win:Hide()

    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("Finder")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    -- the search box
    box = CreateFrame("EditBox", "MilkSuite_FinderSearchBox", win, "InputBoxTemplate")
    box:SetHeight(20)
    box:SetPoint("TOPLEFT", 20, -36)
    box:SetAutoFocus(false)
    box:SetScript("OnTextChanged", function(self)
        query = self:GetText() or ""
        FD.Refresh()
    end)
    box:SetScript("OnEscapePressed", function() win:Hide() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    -- the type tabs
    for _, key in ipairs(FD.TAB_ORDER) do
        local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
        b:SetHeight(20)
        b:SetText(FD.TAB_TEXT[key])
        b:SetScript("OnClick", function() FD.SetTab(key) end)
        tabs[key] = b
    end

    -- the scroll bar
    bar = CreateFrame("Slider", nil, win)
    bar:SetWidth(12)
    bar:SetPoint("TOPRIGHT", -14, -LIST_TOP)
    bar:SetOrientation("VERTICAL")
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    bar:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0, 0, 0, 0.35)
    bar:SetScript("OnValueChanged", function(self, v)
        if self.busy then return end
        offset = math.floor((v or 0) + 0.5)
        Render()
    end)

    win.hint = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.hint:SetPoint("TOPLEFT", 16, -LIST_TOP - 4)

    -- bottom: only-seen switch, then the status line and the count
    seenCheck = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
    seenCheck:SetSize(22, 22)
    seenCheck:SetPoint("BOTTOMLEFT", 12, 28)
    local seenLabel = seenCheck:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    seenLabel:SetPoint("LEFT", seenCheck, "RIGHT", 2, 0)
    seenLabel:SetText("Only items I've seen")
    seenCheck:SetScript("OnClick", function(self)
        FD.db.settings.onlySeen = self:GetChecked() and true or false
        FD.Refresh()
    end)
    status = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", 16, 14)
    win.status = status
    win.count = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.count:SetPoint("BOTTOMRIGHT", -26, 14)

    -- drag the corner to resize
    win:SetResizable(true)
    if win.SetResizeBounds then pcall(win.SetResizeBounds, win, 300, 220, 900, 900)
    else
        if win.SetMinResize then pcall(win.SetMinResize, win, 300, 220) end
        if win.SetMaxResize then pcall(win.SetMaxResize, win, 900, 900) end
    end
    win:SetScript("OnSizeChanged", function() Layout() end)
    grip = CreateFrame("Button", nil, win)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel((win:GetFrameLevel() or 1) + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        win:StopMovingOrSizing()
        FD.db.settings.w = math.floor(win:GetWidth() + 0.5)
        FD.db.settings.h = math.floor(win:GetHeight() + 0.5)
        SavePlace()
        Layout()
    end)
    grip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Resize")
        GameTooltip:AddLine("Drag to make the window bigger or smaller.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- A- / A+: text size
    local sizes = Suite.db and Suite.db.sizes
    local function TextScale() return (sizes and sizes.finder) or 1 end
    local function SetTextScale(v)
        v = math.max(0.7, math.min(1.5, math.floor(v * 10 + 0.5) / 10))
        if sizes then sizes.finder = v end
        win:SetScale(v)
    end
    if sizes and sizes.finder then win:SetScale(sizes.finder) end
    local function TextButton(label, step, tip)
        local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
        b:SetSize(28, 18)
        b:SetText(label)
        b:SetScript("OnClick", function() SetTextScale(TextScale() + step) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(tip); GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    textPlus = TextButton("A+", 0.1, "Bigger text")
    textMinus = TextButton("A-", -0.1, "Smaller text")
    textPlus:SetPoint("TOPRIGHT", -32, -9)
    textMinus:SetPoint("RIGHT", textPlus, "LEFT", -2, 0)

    -- while the list is still filling, new names join the results
    win:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 1 then return end
        since = 0
        local _, done, rescanning = FD.FillState()
        if not done or rescanning then FD.Refresh(true) end
    end)
    win:SetScript("OnShow", function()
        box:SetFocus()
        FD.Refresh(true)
    end)
    win:SetScript("OnHide", function() box:ClearFocus(); GameTooltip:Hide() end)
    Layout()
end

function FD.ToggleWindow(text)
    if not FD.db then return end
    if not win then BuildWindow() end
    if text then
        win:Show()
        FD.SetQuery(text)
    elseif win:IsShown() then
        win:Hide()
    else
        win:Show()
    end
end

function FD.SetQuery(text)
    if not win then BuildWindow() end
    query = text or ""
    if box:GetText() ~= query then box:SetText(query) end
    FD.Refresh()
end

function FD.SetTab(key)
    tab = FD.TAB_TEXT[key] and key or "all"
    FD.Refresh()
end

function FD.Rows() return rows end
function FD.SizeGrip() return grip end
function FD.TextButtons() return textPlus, textMinus end
function FD.ApplySize()
    if not win then return end
    win:SetSize(FD.db.settings.w, FD.db.settings.h)
    Layout()
end
