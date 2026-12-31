-- Consumables at the auction house: a tab after the game's own (Browse, Bids, Auctions) with the
-- same list, and a gentle price check: one item at a time, by exact name, only when the game says
-- a search is allowed. It never buys, bids or posts, and never scans the whole auction house.
local _, C = ...
local Suite = MilkSuite
local W = Suite.W

local tab, panel
local queue, pending, sentAt = {}, nil, 0
local STEP, TIMEOUT = 0.3, 6

local function Realm() return (GetRealmName and GetRealmName()) or "?" end
local function Prices()
    if not C.db then C.SetUpDB() end
    local r = Realm()
    C.db.prices[r] = type(C.db.prices[r]) == "table" and C.db.prices[r] or {}
    return C.db.prices[r]
end

-- Lowest buyout per item seen (false: nobody was selling), and how many seconds ago.
-- Its own check first; otherwise Price Check's usual price, when that part is on.
function C.Price(id)
    local rec = Prices()[id]
    if type(rec) ~= "table" then
        local PC = _G.MilkSuite_Prices
        if PC and PC.Usual and PC.db then
            local ok, p, age = pcall(PC.Usual, id)
            if ok and p then return p, age end
        end
        return nil
    end
    return rec[1], math.max(0, time() - (rec[2] or 0))
end

function C.Money(c)
    c = math.floor(c or 0)
    local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return g .. "g " .. s .. "s" end
    if s > 0 then return s .. "s" .. (cp > 0 and (" " .. cp .. "c") or "") end
    return cp .. "c"
end
local function Age(sec)
    if sec < 60 then return "just now" end
    if sec < 3600 then return math.floor(sec / 60) .. " min ago" end
    if sec < 86400 then return math.floor(sec / 3600) .. " h ago" end
    return math.floor(sec / 86400) .. " d ago"
end
function C.PriceText(id)
    local p, age = C.Price(id)
    if p == nil then return "" end
    return (p and C.Money(p) or "none") .. ", " .. Age(age)
end

local function Status(text)
    if panel and panel.status then panel.status:SetText(text or "") end
    if newPanel and newPanel.status then newPanel.status:SetText(text or "") end
end

local function Stop(why)
    queue, pending = {}, nil
    Status(why)
end

-- Queue the items on screen.
function C.CheckPrices(ids)
    queue = {}
    for _, id in ipairs(ids or {}) do queue[#queue + 1] = id end
    pending = nil
    C.queueSize = #queue
    Status(#queue > 0 and ("Checking prices: 0 of " .. #queue) or "Nothing to check.")
end

local function NewAH() return AuctionHouseFrame and AuctionHouseFrame:IsShown() and C_AuctionHouse ~= nil end
local function Open() return (AuctionFrame and AuctionFrame:IsShown()) or NewAH() end

local ticker = CreateFrame("Frame")
local since = 0
ticker:SetScript("OnUpdate", function(_, dt)
    since = since + (dt or 0)
    if since < STEP then return end
    since = 0
    if #queue == 0 and not pending then return end
    if not Open() then Stop("Price check stopped: the auction house closed."); return end
    if pending then
        if GetTime() - sentAt > TIMEOUT then pending = nil end
        return
    end
    local newer = NewAH()
    if newer then
        local AHAPI = C_AuctionHouse
        if AHAPI.IsThrottledMessageSystemReady and not AHAPI.IsThrottledMessageSystemReady() then return end
        local id = table.remove(queue, 1)
        if not (id and AHAPI.SendSearchQuery and AHAPI.MakeItemKey) then return end
        pending, sentAt = id, GetTime()
        local order = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
        local ok = pcall(AHAPI.SendSearchQuery, AHAPI.MakeItemKey(id), { { sortOrder = order, reverseSort = false } }, false)
        if not ok then pending = nil end
    else
        if not (CanSendAuctionQuery and CanSendAuctionQuery()) then return end
        local id = table.remove(queue, 1)
        local name = C.ITEMS[id] and C.ITEMS[id].n
        if not name or not QueryAuctionItems then return end
        pending, sentAt = id, GetTime()
        local ok = pcall(QueryAuctionItems, name, nil, nil, 0, false, nil, false, true)
        if not ok then pending = nil end
    end
    Status("Checking prices: " .. (C.queueSize - #queue) .. " of " .. C.queueSize)
end)

local function Answer()
    if not pending then return end
    local id = pending
    pending = nil
    local name = C.ITEMS[id].n
    local best
    local n = GetNumAuctionItems and GetNumAuctionItems("list") or 0
    for i = 1, n do
        local r = { GetAuctionItemInfo("list", i) }
        local count, buyout, itemId = tonumber(r[3]) or 1, tonumber(r[10]) or 0, r[17]
        if (itemId == id or (itemId == nil and r[1] == name)) and buyout > 0 then
            local each = buyout / math.max(1, count)
            if not best or each < best then best = each end
        end
    end
    Prices()[id] = { best and math.floor(best + 0.5) or false, time() }
    if #queue == 0 then Status("Prices checked.") end
    C.Refresh()
end

-- The newer auction house's answer: the cheapest for one (commodities), or the cheapest buyout (items).
local function AnswerNew(forID)
    if not pending then return end
    local id = pending
    if forID and tonumber(forID) and tonumber(forID) ~= id then return end
    pending = nil
    local A, best = C_AuctionHouse, nil
    local ok, n = pcall(A.GetNumCommoditySearchResults or function() return 0 end, id)
    for i = 1, (ok and n or 0) do
        local ok2, r = pcall(A.GetCommoditySearchResultInfo, id, i)
        local p = ok2 and type(r) == "table" and tonumber(r.unitPrice)
        if p and p > 0 and (not best or p < best) then best = p end
    end
    if not best and A.MakeItemKey and A.GetNumItemSearchResults then
        local key = A.MakeItemKey(id)
        local ok3, m = pcall(A.GetNumItemSearchResults, key)
        for i = 1, (ok3 and m or 0) do
            local ok4, r = pcall(A.GetItemSearchResultInfo, key, i)
            local p = ok4 and type(r) == "table" and tonumber(r.buyoutAmount)
            if p and p > 0 and (not best or p < best) then best = p end
        end
    end
    Prices()[id] = { best or false, time() }
    if #queue == 0 then Status("Prices checked.") end
    C.Refresh()
end

local function SearchBrowse(id)
    local name = C.ITEMS[id] and C.ITEMS[id].n
    if not name then return end
    if _G.AuctionFrameTab1 then _G.AuctionFrameTab1:Click() end
    if BrowseName then BrowseName:SetText(name) end
    if AuctionFrameBrowse_Search then pcall(AuctionFrameBrowse_Search) end
end

local function ShowOurs(on)
    if not panel then return end
    if on then panel:Show(); panel.list.Refresh() else panel:Hide() end
end

function C.AddTab()
    if tab or not AuctionFrame then return end
    local n = (AuctionFrame.numTabs or 3) + 1
    tab = W.TryCreate("Button", "AuctionFrameTab" .. n, AuctionFrame, "AuctionTabTemplate")
    if tab.SetID then tab:SetID(n) end
    tab:SetText("Consumables")
    local prev = _G["AuctionFrameTab" .. (n - 1)]
    if prev then tab:SetPoint("LEFT", prev, "RIGHT", -15, 0) end
    if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) end
    if PanelTemplates_SetNumTabs then PanelTemplates_SetNumTabs(AuctionFrame, n) end
    if PanelTemplates_EnableTab then pcall(PanelTemplates_EnableTab, AuctionFrame, n) end
    tab:SetScript("OnClick", function(self, ...)
        if AuctionFrameTab_OnClick then pcall(AuctionFrameTab_OnClick, self, ...) end
        if PanelTemplates_SetTab then PanelTemplates_SetTab(AuctionFrame, n) end
        ShowOurs(true)
    end)
    hooksecurefunc("AuctionFrameTab_OnClick", function(self) if self ~= tab then ShowOurs(false) end end)

    panel = CreateFrame("Frame", "MilkSuite_ConsumablesAH", AuctionFrame)
    panel:SetPoint("TOPLEFT", 22, -70)
    panel:SetSize(790, 340)
    panel:Hide()
    panel.list = C.BuildList(panel, 790, 312)
    panel.list:SetPoint("TOPLEFT", 0, 0)
    panel.list.onRowClick = SearchBrowse
    panel.check = W.Button(panel, "Check prices", 120, 22, function()
        local L, ids = panel.list, {}
        for i = 1, #L.rows do ids[#ids + 1] = L.ids[L.offset + i] end
        C.CheckPrices(ids)
    end)
    panel.check:SetPoint("BOTTOMLEFT", 6, 2)
    W.Tooltip(panel.check, "Check prices", "Looks up the items on screen, one at a time, as fast as the game allows. Click a row to search for it on Browse.")
    panel.status = W.Label(panel, "Prices are the lowest buyout for one, remembered with when they were seen.", "GameFontHighlightSmall", 560)
    panel.status:SetPoint("LEFT", panel.check, "RIGHT", 10, 0)
end

-- The newer auction house (Buy, Sell, Auctions, and other addons' tabs after them): a tab of its own.
local newTab, newPanel
local hooked = {}
local function HideNew() if newPanel then newPanel:Hide() end end
local function HookTabs()
    for _, t in ipairs(C.FindTabs(AuctionHouseFrame)) do
        if t ~= newTab and not hooked[t] and t.HookScript then hooked[t] = true; t:HookScript("OnClick", HideNew) end
    end
end
local function ShowNew()
    local AH = AuctionHouseFrame
    for _, mode in pairs(AuctionHouseFrameDisplayMode or {}) do
        for _, k in ipairs(type(mode) == "table" and mode or {}) do
            local f = AH[k]
            if type(f) == "table" and f.Hide then f:Hide() end
        end
    end
    HookTabs()
    if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, AH, newTab.tabIndex) end
    newPanel:Show(); newPanel.list.Refresh()
end
local function SearchBuy(id)
    local name = C.ITEMS[id] and C.ITEMS[id].n
    local AH = AuctionHouseFrame
    if not name or not AH then return end
    if AH.SetDisplayMode and AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy then
        pcall(AH.SetDisplayMode, AH, AuctionHouseFrameDisplayMode.Buy)
    elseif AH.Tabs and AH.Tabs[1] then AH.Tabs[1]:Click() end
    HideNew()
    local bar = AH.SearchBar
    if bar and bar.SearchBox then
        bar.SearchBox:SetText(name)
        if bar.StartSearch then pcall(bar.StartSearch, bar) end
    end
end
-- Every tab along the bottom: the game's (a Tabs list, or BuyTab/SellTab/AuctionsTab) and other addons'
-- (TSM and the like, usually AuctionHouseFrameTab4, 5...).
function C.FindTabs(AH)
    local list, seen = {}, {}
    local function Add(t)
        if type(t) == "table" and t ~= newTab and not seen[t] and not (t.GetParent and t:GetParent() ~= AH) then seen[t] = true; list[#list + 1] = t end
    end
    for _, t in ipairs(type(AH.Tabs) == "table" and AH.Tabs or {}) do Add(t) end
    Add(AH.BuyTab); Add(AH.SellTab); Add(AH.AuctionsTab)
    for i = 1, 20 do Add(_G["AuctionHouseFrameTab" .. i]) end
    -- With real positions, the rightmost one goes last (otherwise the order found stands).
    pcall(function()
        local right = {}
        for _, t in ipairs(list) do right[t] = t.GetRight and t:GetRight() or nil; if not right[t] then error("no place") end end
        table.sort(list, function(x, y) return right[x] < right[y] end)
    end)
    return list
end

-- A tab template this game really has (asking first, since a missing one gives a bare, invisible button).
local TEMPLATES = { "AuctionHouseFrameDisplayModeTabTemplate", "AuctionHouseFrameTabTemplate", "PanelTabButtonTemplate", "CharacterFrameTabButtonTemplate" }
function C.TabTemplate()
    local X = C_XMLUtil
    if not (X and X.GetTemplateInfo) then return nil end
    for _, t in ipairs(TEMPLATES) do
        local ok, info = pcall(X.GetTemplateInfo, t)
        if ok and info then return t end
    end
end

function C.MakeTab(AH, template, like)
    local b
    if template then
        local ok, made = pcall(CreateFrame, "Button", "MilkSuite_ConsumablesAHTab", AH, template)
        if ok then b = made end
    end
    if not b then
        -- A plain tab that still shows: sized like the others, with its word.
        local okB, made = pcall(CreateFrame, "Button", "MilkSuite_ConsumablesAHTab", AH, BackdropTemplateMixin and "BackdropTemplate" or nil)
        b = okB and made or CreateFrame("Button", "MilkSuite_ConsumablesAHTab", AH)
        local w, h = 100, 32
        if like and like.GetHeight then local ok, lh = pcall(like.GetHeight, like); if ok and lh and lh > 10 then h = lh end end
        b:SetSize(w, h)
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
    b:SetText("Consumables")
    if not b.plain and PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, b, 0) end
    if (b:GetWidth() or 0) < 40 then b:SetWidth(100) end
    return b
end

function C.AddNewTab()
    local AH = AuctionHouseFrame
    if newTab or not AH then return end
    local found = C.FindTabs(AH)
    local last = found[#found]
    local template = C.TabTemplate()
    newTab = C.MakeTab(AH, template, last)
    C.diag.template = template
    C.diag.anchor = last and (last.GetName and last:GetName() or last.GetText and last:GetText()) or "the frame's corner"
    if last then newTab:SetPoint("LEFT", last, "RIGHT", template and -15 or 2, 0)
    else newTab:SetPoint("TOPLEFT", AH, "BOTTOMLEFT", 10, 2) end
    newTab:Show()
    AH.Tabs = AH.Tabs or {}
    AH.Tabs[#AH.Tabs + 1] = newTab
    newTab.tabIndex = #AH.Tabs
    if newTab.SetID then newTab:SetID(newTab.tabIndex) end
    if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, AH, #AH.Tabs) end
    newTab:SetScript("OnClick", function() ShowNew() end)
    if AH.SetDisplayMode then hooksecurefunc(AH, "SetDisplayMode", HideNew) end
    if AH.HookScript then AH:HookScript("OnHide", HideNew) end
    HookTabs()

    newPanel = CreateFrame("Frame", "MilkSuite_ConsumablesNewAH", AH)
    local w = math.max(700, ((AH.GetWidth and AH:GetWidth()) or 0) - 24)
    local h = math.max(380, ((AH.GetHeight and AH:GetHeight()) or 0) - 100)
    if w > 900 then w = 900 end
    if h > 520 then h = 520 end
    newPanel:SetPoint("TOPLEFT", 12, -64)
    newPanel:SetSize(w, h)
    newPanel:Hide()
    newPanel.list = C.BuildList(newPanel, w, h - 28)
    newPanel.list:SetPoint("TOPLEFT", 0, 0)
    newPanel.list.onRowClick = SearchBuy
    newPanel.check = W.Button(newPanel, "Check prices", 120, 22, function()
        local L, ids = newPanel.list, {}
        for i = 1, #L.rows do ids[#ids + 1] = L.ids[L.offset + i] end
        C.CheckPrices(ids)
    end)
    newPanel.check:SetPoint("BOTTOMLEFT", 6, 2)
    W.Tooltip(newPanel.check, "Check prices", "Looks up the items on screen, one at a time, as fast as the auction house allows. Click a row to search for it on Buy.")
    newPanel.status = W.Label(newPanel, "Prices are the cheapest for one, remembered with when they were seen.", "GameFontHighlightSmall", w - 150)
    newPanel.status:SetPoint("LEFT", newPanel.check, "RIGHT", 10, 0)
end

-- What happened at the auction house, for /consumables ah (sent when the tab doesn't show).
C.diag = { events = {}, errors = {}, anchor = nil }
local function Note(list, what) if #list < 12 then list[#list + 1] = what end end
function C.AHReport()
    local Suite = MilkSuite
    local L = {}
    local function Add(s) L[#L + 1] = s end
    local AH = AuctionHouseFrame
    Add("Consumables " .. tostring(Suite and Suite.VERSION or "?") .. " at the auction house:")
    Add("AuctionHouseFrame: " .. (AH and "yes" or "no") .. (AH and AH.IsShown and (AH:IsShown() and " (open)" or " (closed)") or "")
        .. ", AuctionFrame: " .. (AuctionFrame and "yes" or "no") .. ", C_AuctionHouse: " .. (C_AuctionHouse and "yes" or "no"))
    Add("Events: " .. (#C.diag.events > 0 and table.concat(C.diag.events, ", ") or "none yet"))
    if newTab then
        local ok, w, h = pcall(function() return newTab:GetWidth(), newTab:GetHeight() end)
        local shown = newTab.IsVisible and newTab:IsVisible()
        local ok2, l, b = pcall(function() return newTab:GetLeft(), newTab:GetBottom() end)
        Add(string.format("Our tab: made, %s, size %s x %s, at %s, %s, next to %s, look %s, level %s",
            shown and "shown" or "NOT shown", ok and tostring(w and math.floor(w)) or "?", ok and tostring(h and math.floor(h)) or "?",
            ok2 and tostring(l and math.floor(l)) or "?", ok2 and tostring(b and math.floor(b)) or "?",
            tostring(C.diag.anchor), tostring(C.diag.template or "plain"), tostring(newTab.GetFrameLevel and newTab:GetFrameLevel() or "?")))
    else
        Add("Our tab: not made")
    end
    if AH then
        local names = {}
        for _, t in ipairs(C.FindTabs(AH)) do
            local ok, r = pcall(function() return t:GetRight() end)
            names[#names + 1] = (t.GetName and t:GetName() or t.GetText and t:GetText() or "?") .. "@" .. tostring(ok and r and math.floor(r) or "?")
        end
        Add("Tabs found: " .. #names .. (#names > 0 and (" (" .. table.concat(names, ", ") .. ")") or ""))
    end
    -- Where frames really are: shown, place, size, see-through, scale, layer.
    local function Describe(f)
        if not f then return "none" end
        local function N(fn, ...) if f[fn] then local ok, v = pcall(f[fn], f, ...); if ok and v ~= nil then return type(v) == "number" and math.floor(v * 100 + 0.5) / 100 or tostring(v) end end return "?" end
        local name = N("GetName")
        local parent = f.GetParent and f:GetParent()
        local pname = parent and parent.GetName and parent:GetName() or (parent and "unnamed" or "none")
        return string.format("%s %s, at %s,%s size %sx%s, alpha %s, scale %s, %s level %s, in %s",
            name, (f.IsVisible and f:IsVisible()) and "visible" or ((f.IsShown and f:IsShown()) and "shown but parent hidden" or "hidden"),
            N("GetLeft"), N("GetBottom"), N("GetWidth"), N("GetHeight"), N("GetEffectiveAlpha"), N("GetEffectiveScale"),
            N("GetFrameStrata"), N("GetFrameLevel"), tostring(pname))
    end
    Add("Window: " .. Describe(AH))
    Add("Scan button: " .. Describe(_G.MilkSuite_PricesScan))
    local focus = GetMouseFoci and (GetMouseFoci() or {})[1] or (GetMouseFocus and GetMouseFocus())
    local chain, f = {}, focus
    while f and #chain < 5 do
        chain[#chain + 1] = (f.GetName and f:GetName()) or "unnamed"
        f = f.GetParent and f:GetParent()
    end
    Add("Under the mouse: " .. (#chain > 0 and table.concat(chain, " < ") or "nothing") .. (focus and (" (" .. Describe(focus) .. ")") or ""))
    local PC = _G.MilkSuite_Prices
    if PC and PC.diagErrors and #PC.diagErrors > 0 then Add("Price Check errors: " .. table.concat(PC.diagErrors, " | ")) end
    Add("Errors: " .. (#C.diag.errors > 0 and table.concat(C.diag.errors, " | ") or "none"))
    for _, line in ipairs(L) do if Suite and Suite.Print then Suite:Print(line) else print(line) end end
    return L
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_ITEM_LIST_UPDATE",
        "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED" }) do pcall(ev.RegisterEvent, ev, e) end   -- a client without one of these refuses it: skip it
local function Setup()
    if AuctionHouseFrame then local ok, err = pcall(C.AddNewTab); if not ok then Note(C.diag.errors, tostring(err)); Suite:Error("Consumables", "auction house tab: " .. tostring(err)) end end
    if AuctionFrame then local ok, err = pcall(C.AddTab); if not ok then Note(C.diag.errors, tostring(err)); Suite:Error("Consumables", "auction house tab: " .. tostring(err)) end end
end
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and type(arg1) == "string" and arg1:find("Auction") then Note(C.diag.events, "ADDON_LOADED " .. arg1)
    elseif event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED" then Note(C.diag.events, event) end
    if event == "ADDON_LOADED" then
        if arg1 == "Blizzard_AuctionUI" or arg1 == "Blizzard_AuctionHouseUI" then Setup() end
    elseif event == "AUCTION_HOUSE_SHOW" then
        Setup()
        HideNew()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if #queue > 0 or pending then Stop("Price check stopped: the auction house closed.") end
    elseif event == "AUCTION_ITEM_LIST_UPDATE" then
        Answer()
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        AnswerNew(arg1)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        AnswerNew(type(arg1) == "table" and arg1.itemID or nil)
    end
end)
