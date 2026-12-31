-- Tabs of MilkSuite's own along the bottom of the newer auction house (Consumables, Price Check...),
-- after the game's Buy, Sell and Auctions and any other addons' tabs. Each opens a panel in the window.
local Suite = MilkSuite
local A = {}
Suite.AHTabs = A
A.ours = {}        -- { tab, panel, onShow }
local ourTab = {}  -- tab -> entry

-- Every tab along the bottom: the game's (a Tabs list, or BuyTab/SellTab/AuctionsTab), ours and other
-- addons' (usually AuctionHouseFrameTab4, 5...). Rightmost last when the game has placed them.
function A.FindTabs(AH, except)
    local list, seen = {}, {}
    local function Add(t)
        if type(t) == "table" and t ~= except and not seen[t] and not (t.GetParent and t:GetParent() ~= AH) then seen[t] = true; list[#list + 1] = t end
    end
    for _, t in ipairs(type(AH.Tabs) == "table" and AH.Tabs or {}) do Add(t) end
    Add(AH.BuyTab); Add(AH.SellTab); Add(AH.AuctionsTab)
    for i = 1, 20 do Add(_G["AuctionHouseFrameTab" .. i]) end
    pcall(function()
        local right = {}
        for _, t in ipairs(list) do right[t] = t.GetRight and t:GetRight() or nil; if not right[t] then error("no place") end end
        table.sort(list, function(x, y) return right[x] < right[y] end)
    end)
    return list
end

-- A tab template this game really has (asking first, since a missing one gives a bare, invisible button).
local TEMPLATES = { "AuctionHouseFrameDisplayModeTabTemplate", "AuctionHouseFrameTabTemplate", "PanelTabButtonTemplate", "CharacterFrameTabButtonTemplate" }
function A.Template()
    local X = C_XMLUtil
    if not (X and X.GetTemplateInfo) then return nil end
    for _, t in ipairs(TEMPLATES) do
        local ok, info = pcall(X.GetTemplateInfo, t)
        if ok and info then return t end
    end
end

function A.Make(AH, name, label, template, like)
    local b
    if template then
        local ok, made = pcall(CreateFrame, "Button", name, AH, template)
        if ok then b = made end
    end
    if not b then
        -- A plain tab that still shows: sized like the others, with its word.
        local okB, made = pcall(CreateFrame, "Button", name, AH, BackdropTemplateMixin and "BackdropTemplate" or nil)
        b = okB and made or CreateFrame("Button", name, AH)
        local h = 32
        if like and like.GetHeight then local ok, lh = pcall(like.GetHeight, like); if ok and lh and lh > 10 then h = lh end end
        b:SetSize(100, h)
        local fs = b:GetFontString() or b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if b.SetFontString then b:SetFontString(fs) end
        if b.SetNormalFontObject then b:SetNormalFontObject("GameFontNormalSmall") end
        if b.SetBackdrop then
            pcall(b.SetBackdrop, b, { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
                insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            pcall(b.SetBackdropColor, b, 0.15, 0.1, 0.05, 0.95)
        end
        b.plain = true
    end
    b:SetText(label)
    if not b.plain and PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, b, 0) end
    if (b:GetWidth() or 0) < 40 then b:SetWidth(100) end
    return b
end

-- The game's page parts, for every page it has (Buy, Sell, Auctions, an item's buy page...).
local function EachPart(fn)
    local AH = AuctionHouseFrame
    for _, mode in pairs(AuctionHouseFrameDisplayMode or {}) do
        for _, k in ipairs(type(mode) == "table" and mode or {}) do
            local f = AH and AH[k]
            if type(f) == "table" and f.Hide then fn(f) end
        end
    end
end

-- Leaving our panel for one of the game's pages. When the game thinks it's already on that page it
-- does nothing, and the parts we hid would stay hidden (a blank page): so put them back ourselves.
function A.HideAll()
    local AH = AuctionHouseFrame
    local wasOurs = false
    for _, e in ipairs(A.ours) do if e.panel and e.panel:IsShown() then wasOurs = true; e.panel:Hide() end end
    if not wasOurs or not AH then return end
    local mode = rawget(AH, "displayMode")
    if type(mode) == "table" then
        for _, k in ipairs(mode) do
            local f = AH[k]
            if type(f) == "table" and f.Show then f:Show() end
        end
    end
end

-- True when the window is open and shows nothing: none of our panels and none of the game's parts.
function A.Blank()
    local AH = AuctionHouseFrame
    if not (AH and AH:IsShown()) then return false end
    for _, e in ipairs(A.ours) do if e.panel and e.panel:IsShown() then return false end end
    local any = false
    EachPart(function(f) if f:IsShown() then any = true end end)
    return not any
end

local hooked = {}
function A.HookTabs()
    local AH = AuctionHouseFrame
    if not AH then return end
    for _, t in ipairs(A.FindTabs(AH)) do
        if not ourTab[t] and not hooked[t] and t.HookScript then hooked[t] = true; t:HookScript("OnClick", A.HideAll) end
    end
end

function A.Show(e)
    local AH = AuctionHouseFrame
    A.last = e
    for _, o in ipairs(A.ours) do if o.panel then o.panel:Hide() end end
    EachPart(function(f) f:Hide() end)
    A.HookTabs()
    if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, AH, e.tab.tabIndex) end
    e.panel:Show()
    if e.onShow then e.onShow(e.panel) end
end

-- Size for a panel inside the window, above the tabs.
function A.PanelSize(AH)
    local w = math.max(700, ((AH.GetWidth and AH:GetWidth()) or 0) - 24)
    local h = math.max(380, ((AH.GetHeight and AH:GetHeight()) or 0) - 100)
    return math.min(w, 900), math.min(h, 520)
end

-- opts = { name = global tab name, label, panelName, build = function(panel, w, h), onShow = function(panel) }
-- Returns the entry { tab, panel, anchor, template } (once per name).
local hookedAH = false
function A.Add(opts)
    local AH = AuctionHouseFrame
    if not AH then return nil end
    for _, e in ipairs(A.ours) do if e.name == opts.name then return e end end
    local found = A.FindTabs(AH)
    local last = found[#found]
    local template = A.Template()
    local tab = A.Make(AH, opts.name, opts.label, template, last)
    local e = { name = opts.name, tab = tab, onShow = opts.onShow, template = template,
        anchor = last and (last.GetName and last:GetName() or last.GetText and last:GetText()) or "the frame's corner" }
    if last then tab:SetPoint("LEFT", last, "RIGHT", template and -15 or 2, 0)
    else tab:SetPoint("TOPLEFT", AH, "BOTTOMLEFT", 10, 2) end
    tab:Show()
    if type(rawget(AH, "Tabs")) ~= "table" then AH.Tabs = {} end
    AH.Tabs[#AH.Tabs + 1] = tab
    tab.tabIndex = #AH.Tabs
    if tab.SetID then tab:SetID(tab.tabIndex) end
    if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, AH, #AH.Tabs) end
    tab:SetScript("OnClick", function() A.Show(e) end)
    ourTab[tab] = e
    A.ours[#A.ours + 1] = e
    if not hookedAH then
        hookedAH = true
        if AH.SetDisplayMode and hooksecurefunc then hooksecurefunc(AH, "SetDisplayMode", A.HideAll) end
        if AH.HookScript then AH:HookScript("OnHide", A.HideAll) end
    end
    A.HookTabs()
    local panel = CreateFrame("Frame", opts.panelName, AH)
    local w, h = A.PanelSize(AH)
    panel:SetPoint("TOPLEFT", 12, -64)
    panel:SetSize(w, h)
    panel:Hide()
    e.panel = panel
    if opts.build then opts.build(panel, w, h) end
    return e
end

-- Go to an item on the Buy page, the way a player would: the Buy tab, then the item itself (or a
-- search for its name). Returns what it did, for /consumables ah. back: called if, a few seconds on,
-- the window is left blank (the item never opened), to go back where the player was.
A.BLANK_WAIT = 3
function A.GoBuy(id, name, back)
    if back and C_Timer and C_Timer.After then
        C_Timer.After(A.BLANK_WAIT, function() if A.Blank() then back() end end)
    end
    local AH = AuctionHouseFrame
    if not AH then return "no auction house" end
    local did = {}
    A.HideAll()
    -- Only what the window really has (its parts and Blizzard's functions are kept on it directly).
    local function Has(t, k) local v = type(t) == "table" and rawget(t, k); return v end
    local buy = Has(AH, "BuyTab") or (type(Has(AH, "Tabs")) == "table" and AH.Tabs[1])
    if type(buy) == "table" and buy.Click then did[#did + 1] = pcall(buy.Click, buy) and "Buy tab" or "Buy tab failed" end
    if AH.SetDisplayMode and AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy then
        pcall(AH.SetDisplayMode, AH, AuctionHouseFrameDisplayMode.Buy)
    end
    local bar = Has(AH, "SearchBar")
    local box = Has(bar, "SearchBox")
    if box and name then
        pcall(box.SetText, box, name)
        did[#did + 1] = "search box"
    end
    local key = id and C_AuctionHouse and C_AuctionHouse.MakeItemKey and C_AuctionHouse.MakeItemKey(id)
    if key and Has(AH, "SelectBrowseResult") then
        local ok, err = pcall(AH.SelectBrowseResult, AH, { itemKey = key })
        did[#did + 1] = ok and "opened the item" or ("open failed: " .. tostring(err))
        if ok then return table.concat(did, ", ") end
    end
    if Has(bar, "StartSearch") then
        local ok, err = pcall(bar.StartSearch, bar)
        did[#did + 1] = ok and "searched" or ("search failed: " .. tostring(err))
    elseif name and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
        local ok = pcall(C_AuctionHouse.SendBrowseQuery, { searchString = name, sorts = {}, filters = {}, itemClassFilters = {} })
        did[#did + 1] = ok and "asked the auction house" or "ask failed"
    end
    return table.concat(did, ", ")
end

-- The fail-safe: while the window is open, a page left blank for a few seconds (the game hung up
-- somewhere) goes back to the MilkSuite tab used last.
A.WATCH_AFTER = 3
local watch = CreateFrame("Frame")
local blankFor, every = 0, 0
watch:SetScript("OnUpdate", function(_, elapsed)
    every = every + (elapsed or 0)
    if every < 0.5 then return end
    local step = every
    every = 0
    if not (A.last and A.Blank()) then blankFor = 0; return end
    blankFor = blankFor + step
    if blankFor >= A.WATCH_AFTER then
        blankFor = 0
        local ok = pcall(A.Show, A.last)
        if ok and A.last.onBlank then pcall(A.last.onBlank) end
    end
end)
