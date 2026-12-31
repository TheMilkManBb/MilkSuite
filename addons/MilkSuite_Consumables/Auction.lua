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
function C.Price(id)
    local rec = Prices()[id]
    if type(rec) ~= "table" then return nil end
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

local function Status(text) if panel and panel.status then panel.status:SetText(text or "") end end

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

local function Open() return AuctionFrame and AuctionFrame:IsShown() end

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
    if not (CanSendAuctionQuery and CanSendAuctionQuery()) then return end
    local id = table.remove(queue, 1)
    local name = C.ITEMS[id] and C.ITEMS[id].n
    if not name or not QueryAuctionItems then return end
    pending, sentAt = id, GetTime()
    local ok = pcall(QueryAuctionItems, name, nil, nil, 0, false, nil, false, true)
    if not ok then pending = nil end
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

-- The newer auction house (no tabs like this): a button that opens the list window instead.
local newButton
local function AddNewButton()
    if newButton or AuctionFrame or not AuctionHouseFrame then return end
    newButton = W.Button(AuctionHouseFrame, "Consumables", 110, 22, function() if C.Toggle then C.Toggle() end end)
    newButton:SetPoint("TOPRIGHT", AuctionHouseFrame, "TOPRIGHT", -30, -2)
    W.Tooltip(newButton, "Consumables", "Opens the Consumables list. Price checks only work on the older auction house.")
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_ITEM_LIST_UPDATE" }) do ev:RegisterEvent(e) end
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == "Blizzard_AuctionUI" or arg1 == "Blizzard_AuctionHouseUI" then C.AddTab(); AddNewButton() end
    elseif event == "AUCTION_HOUSE_SHOW" then
        C.AddTab(); AddNewButton()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if #queue > 0 or pending then Stop("Price check stopped: the auction house closed.") end
    elseif event == "AUCTION_ITEM_LIST_UPDATE" then
        Answer()
    end
end)
