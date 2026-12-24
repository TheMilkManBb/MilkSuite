-- OneBagSort: the sort buttons on the bags, the bag picker on the combined
-- bag, and the /obs window.
local _, OBS = ...
OBS = OBS or _G.MilkSuite_BagSort

local ICON = "Interface\\Icons\\INV_Misc_Bag_08"

------------------------------------------------------------------------
-- A small icon button
------------------------------------------------------------------------
local function IconButton(parent, size, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetAllPoints()
    t:SetTexture(ICON)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.icon = t
    local h = b:CreateTexture(nil, "HIGHLIGHT")
    h:SetAllPoints()
    h:SetColorTexture(1, 1, 1, 0.25)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(type(tip) == "function" and tip(self) or tip, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function CloseOf(frame)
    return frame.CloseButton or (frame.GetName and frame:GetName() and _G[frame:GetName() .. "CloseButton"])
end

-- Bag windows draw their title bar on child frames above the window itself,
-- which hid a button placed on the window. Keep ours above the close button.
local function Raise(frame, b)
    local close = CloseOf(frame)
    local level = frame:GetFrameLevel() or 1
    if close and close.GetFrameLevel then level = math.max(level, close:GetFrameLevel() or level) end
    if b:GetFrameStrata() ~= frame:GetFrameStrata() then b:SetFrameStrata(frame:GetFrameStrata()) end
    b:SetFrameLevel(level + 5)
end

local function PlaceOn(frame, b)
    b:ClearAllPoints()
    local close = CloseOf(frame)
    if close then b:SetPoint("RIGHT", close, "LEFT", -2, 0)
    else b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -26, -6) end
    Raise(frame, b)
end

local function FrameBag(frame)
    if frame.GetBagID then
        local ok, id = pcall(frame.GetBagID, frame)
        if ok and type(id) == "number" then return id end
    end
    return frame.GetID and frame:GetID()
end

------------------------------------------------------------------------
-- Separate bags: one button on each bag window
------------------------------------------------------------------------
local hooked = {}
local function BagLabel(bag) return bag == 0 and "B" or (bag == 5 and "R" or tostring(bag)) end
local function SortsBag(bag) return bag ~= nil and bag >= 0 and bag <= 5 end

-- The button sits just outside the bag window's top-left corner, on UIParent, so
-- nothing in the window's own title bar can cover it. A watcher (below) shows it
-- whenever its window is on screen.
local function HookBagFrame(frame)
    if not frame or hooked[frame] then return end
    hooked[frame] = true
    local b = IconButton(UIParent, 22, function()
        local bag = FrameBag(frame)
        local n, used = OBS.NumSlots(bag), 0
        for s = 1, n do if OBS.SlotInfo(bag, s) then used = used + 1 end end
        return "Sort " .. OBS.BagName(bag) .. " only\n|cffaaaaaa" .. used .. "/" .. n .. " slots used. Other bags aren't touched.|r"
    end, function()
        local bag = FrameBag(frame)
        if OBS.IsSorting(bag) then OBS.Stop() else OBS.Sort(bag) end
    end)
    b:SetFrameStrata("HIGH")
    b:SetPoint("TOPRIGHT", frame, "TOPLEFT", -2, -30)
    b.num = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.num:SetPoint("BOTTOMRIGHT", -1, 1)
    b.busy = b:CreateTexture(nil, "OVERLAY")
    b.busy:SetAllPoints()
    b.busy:SetColorTexture(0.2, 0.8, 1, 0.35)
    b.busy:Hide()
    b:Hide()
    frame.OneBagSortButton = b
end

local function UpdateBagButton(frame)
    local b = frame.OneBagSortButton
    if not b then return end
    local bag = FrameBag(frame)
    local show = OBS.db and OBS.db.buttons and frame:IsVisible() and SortsBag(bag) or false
    if show then
        b.num:SetText(BagLabel(bag))
        b.icon:SetTexture(OBS.BagIcon(bag))
        b.busy:SetShown(OBS.IsSorting(bag))
    end
    if b:IsShown() ~= show then b:SetShown(show) end
end

local watcher = CreateFrame("Frame")
OBS.buttonWatcher = watcher
local since = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since < 0.2 then return end
    since = 0
    for frame in pairs(hooked) do UpdateBagButton(frame) end
end)

------------------------------------------------------------------------
-- Combined bag: one button that opens a list of bags
------------------------------------------------------------------------
local picker
local function Picker()
    if picker then return picker end
    picker = CreateFrame("Frame", "MilkSuite_BagSortPicker", UIParent, "BackdropTemplate")
    picker:SetFrameStrata("DIALOG")
    picker:SetSize(170, 20)
    if picker.SetBackdrop then
        picker:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        picker:SetBackdropColor(0, 0, 0, 0.9)
    end
    picker:EnableMouse(true)
    picker:Hide()
    picker.rows = {}
    local title = picker:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", 8, -7)
    title:SetText("Sort which bag?")
    return picker
end

function OBS.ShowPicker(anchor)
    local p = Picker()
    if p:IsShown() then p:Hide() return end
    for _, r in ipairs(p.rows) do r:Hide() end
    local y, i = -22, 0
    for _, bag in ipairs(OBS.Bags()) do
        if OBS.NumSlots(bag) > 0 then
            i = i + 1
            local r = p.rows[i]
            if not r then
                r = CreateFrame("Button", nil, p)
                r:SetSize(154, 18)
                local h = r:CreateTexture(nil, "HIGHLIGHT")
                h:SetAllPoints()
                h:SetColorTexture(1, 1, 1, 0.15)
                r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                r.text:SetPoint("LEFT", 4, 0)
                r:SetScript("OnClick", function(self) p:Hide(); OBS.Sort(self.bag) end)
                p.rows[i] = r
            end
            r.bag = bag
            r.text:SetText(OBS.BagName(bag))
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 8, y)
            r:Show()
            y = y - 18
        end
    end
    p:SetHeight(-y + 8)
    p:ClearAllPoints()
    p:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
    p:Show()
end

-- The icon of the bag in a bag slot (the backpack has its own).
function OBS.BagIcon(bag)
    if bag == 0 then return "Interface\\Buttons\\Button-Backpack-Up" end
    local inv
    if C_Container and C_Container.ContainerIDToInventoryID then
        local ok, v = pcall(C_Container.ContainerIDToInventoryID, bag); if ok then inv = v end
    elseif ContainerIDToInventoryID then
        local ok, v = pcall(ContainerIDToInventoryID, bag); if ok then inv = v end
    end
    local tex = inv and GetInventoryItemTexture and GetInventoryItemTexture("player", inv)
    return tex or ICON
end

local combinedButton, column
local function BuildColumn(frame)
    column = CreateFrame("Frame", nil, frame)
    column:SetSize(26, 10)
    column:SetPoint("TOPRIGHT", frame, "TOPLEFT", -2, -30)
    column.buttons = {}
    for i, bag in ipairs(OBS.Bags()) do
        local b = IconButton(column, 22, function()
            local n, used = OBS.NumSlots(bag), 0
            for s = 1, n do if OBS.SlotInfo(bag, s) then used = used + 1 end end
            return "Sort " .. OBS.BagName(bag) .. " only\n|cffaaaaaa" .. used .. "/" .. n .. " slots used. Other bags aren't touched.|r"
        end, function()
            if OBS.IsSorting(bag) then OBS.Stop() else OBS.Sort(bag) end
        end)
        b.bag = bag
        b.num = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.num:SetPoint("BOTTOMRIGHT", -1, 1)
        b.num:SetText(bag == 0 and "B" or (bag == 5 and "R" or tostring(bag)))
        b.busy = b:CreateTexture(nil, "OVERLAY")
        b.busy:SetAllPoints()
        b.busy:SetColorTexture(0.2, 0.8, 1, 0.35)
        b.busy:Hide()
        column.buttons[i] = b
    end
end

function OBS.RefreshColumn()
    if not column then return end
    local y = 0
    for _, b in ipairs(column.buttons) do
        local has = OBS.NumSlots(b.bag) > 0
        b:SetShown(has)
        if has then
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", column, "TOPRIGHT", 0, y)
            y = y - 24
            b.icon:SetTexture(OBS.BagIcon(b.bag))
            b.busy:SetShown(OBS.IsSorting(b.bag))
        end
    end
    column:SetHeight(math.max(10, -y))
end

local function HookCombined()
    local frame = _G.ContainerFrameCombinedBags
    if not frame or combinedButton then return end
    combinedButton = IconButton(frame, 18, "Sort one bag\n|cffaaaaaaPick which bag. Other bags aren't touched.|r",
        function(self) OBS.ShowPicker(self) end)
    PlaceOn(frame, combinedButton)
    BuildColumn(frame)
    frame:HookScript("OnHide", function() if picker then picker:Hide() end end)
    frame:HookScript("OnShow", function() Raise(frame, combinedButton); OBS.RefreshButtons() end)
    OBS.RefreshButtons()
end

local function HookAll()
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do HookBagFrame(_G["ContainerFrame" .. i]) end
    HookCombined()
end

function OBS.RefreshButtons()
    for frame in pairs(hooked) do UpdateBagButton(frame) end
    if combinedButton then combinedButton:SetShown(OBS.db.buttons and not OBS.db.eachBag) end
    if column then
        column:SetShown(OBS.db.buttons and OBS.db.eachBag)
        OBS.RefreshColumn()
    end
end

------------------------------------------------------------------------
-- The /obs window
------------------------------------------------------------------------
local win
local function Check(parent, label, key, y)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetPoint("TOPLEFT", 14, y)
    c:SetSize(24, 24)
    local t = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("LEFT", c, "RIGHT", 2, 0)
    t:SetText(label)
    c:SetChecked(OBS.db[key])
    c:SetScript("OnClick", function(self)
        OBS.db[key] = self:GetChecked() and true or false
        if key == "buttons" or key == "eachBag" then OBS.RefreshButtons() end
    end)
    c.key = key
    return c
end

local function BuildWindow()
    win = CreateFrame("Frame", "MilkSuite_BagSortWindow", UIParent, "BasicFrameTemplateWithInset")
    win:SetSize(300, 360)
    win:SetPoint("CENTER")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "MilkSuite_BagSortWindow")
    if MilkSuite and MilkSuite.Resizable then MilkSuite:Resizable(win, "bagSort") end
    local title = win.TitleText or win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if not win.TitleText then title:SetPoint("TOP", 0, -6) end
    title:SetText("OneBagSort")

    local y = -34
    local head = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head:SetPoint("TOPLEFT", 16, y)
    head:SetText("Sort one bag")
    y = y - 20
    win.rows = {}
    for _, bag in ipairs(OBS.Bags()) do
        local r = CreateFrame("Frame", nil, win)
        r:SetSize(270, 22)
        r:SetPoint("TOPLEFT", 14, y)
        r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.label:SetPoint("LEFT", 2, 0)
        r.label:SetWidth(170)
        r.label:SetJustifyH("LEFT")
        r.button = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        r.button:SetSize(80, 20)
        r.button:SetPoint("RIGHT")
        r.button:SetText("Sort")
        r.button:SetScript("OnClick", function()
            if OBS.IsSorting(bag) then OBS.Stop() else OBS.Sort(bag) end
        end)
        r.bag = bag
        win.rows[#win.rows + 1] = r
        y = y - 24
    end

    y = y - 8
    local opt = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    opt:SetPoint("TOPLEFT", 16, y)
    opt:SetText("Options")
    y = y - 20
    local orderBtn = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    orderBtn:SetSize(200, 20)
    orderBtn:SetPoint("TOPLEFT", 16, y)
    local function orderText() orderBtn:SetText("Order: " .. OBS.ORDER_TEXT[OBS.db.order]) end
    orderBtn:SetScript("OnClick", function()
        local idx = 1
        for i, o in ipairs(OBS.ORDERS) do if o == OBS.db.order then idx = i end end
        OBS.db.order = OBS.ORDERS[idx % #OBS.ORDERS + 1]
        orderText()
    end)
    orderText()
    win.orderBtn = orderBtn
    y = y - 26
    win.checks = {
        Check(win, "Combine part stacks first", "stack", y),
        Check(win, "Free slots at the end", "emptyAtEnd", y - 24),
        Check(win, "Grey (junk) items last", "junkLast", y - 48),
        Check(win, "Sort buttons on the bags", "buttons", y - 72),
        Check(win, "Merged bag: a button for each bag", "eachBag", y - 96),
    }
    win:SetHeight(-(y - 96) + 34)
    win:Hide()
    win:SetScript("OnShow", OBS.RefreshWindow)
end

function OBS.RefreshWindow()
    if not (win and win:IsShown()) then return end
    for _, r in ipairs(win.rows) do
        local n = OBS.NumSlots(r.bag)
        local used = 0
        for i = 1, n do if OBS.SlotInfo(r.bag, i) then used = used + 1 end end
        r:SetShown(n > 0)
        r.label:SetText(OBS.BagName(r.bag) .. "  |cffaaaaaa" .. used .. "/" .. n .. "|r")
        r.button:SetText(OBS.IsSorting(r.bag) and "Stop" or "Sort")
        r.button:SetEnabled(not OBS.IsSorting() or OBS.IsSorting(r.bag))
    end
    for _, c in ipairs(win.checks) do c:SetChecked(OBS.db[c.key]) end
end

function OBS.ToggleWindow()
    if not win then BuildWindow() end
    if win:IsShown() then win:Hide() else win:Show(); OBS.RefreshWindow() end
end

OBS.OnSortChanged = function() OBS.RefreshWindow(); OBS.RefreshColumn() end

------------------------------------------------------------------------
-- /obs debug: what OneBagSort sees on each bag window, to find why a button doesn't show
function OBS.Debug()
    local function lv(f) return f and f.GetFrameLevel and f:GetFrameLevel() or "?" end
    local n = 0
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local f = _G["ContainerFrame" .. i]
        if f and f:IsShown() then
            n = n + 1
            local b = f.OneBagSortButton
            OBS.Print(("ContainerFrame%d: bag %s, hooked %s, button %s, level %s (window %s, X %s), strata %s/%s"):format(
                i, tostring(FrameBag(f)), tostring(hooked[f] or false),
                b and (b:IsVisible() and "visible" or (b:IsShown() and "shown but hidden" or "hidden")) or "none",
                tostring(lv(b)), tostring(lv(f)), tostring(lv(CloseOf(f))),
                b and b:GetFrameStrata() or "-", f:GetFrameStrata() or "-"))
        end
    end
    local c = _G.ContainerFrameCombinedBags
    OBS.Print(("Merged bag: %s, column %s, setting 'buttons' %s, 'each bag' %s"):format(
        c and (c:IsShown() and "open" or "closed") or "none", column and (column:IsVisible() and "visible" or "hidden") or "none",
        tostring(OBS.db.buttons), tostring(OBS.db.eachBag)))
    if n == 0 and not (c and c:IsShown()) then OBS.Print("No bag windows are open. Open your bags and type /obs debug again.") end
end

function OBS.SetUpUI()
    HookAll()
    -- bag windows can be made later (and the combined bag on first open)
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:RegisterEvent("BAG_UPDATE_DELAYED")
    f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    f:RegisterEvent("BAG_CONTAINER_UPDATE")
    f:SetScript("OnEvent", function() HookAll(); OBS.RefreshWindow(); OBS.RefreshColumn() end)
    if hooksecurefunc then
        if _G.ToggleAllBags then hooksecurefunc("ToggleAllBags", HookAll) end
        if _G.OpenAllBags then hooksecurefunc("OpenAllBags", HookAll) end
        if _G.ToggleBag then hooksecurefunc("ToggleBag", HookAll) end
    end
end
