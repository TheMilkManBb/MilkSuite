-- Price Check: scanning the auction house, from its own tab along the bottom of the window.
--   Full scan: the game hands over every listing at once (it allows that about every 15 minutes). Every
--     price counts: the going price is the average of the cheaper listings (the cheapest 30% of what's up),
--     so one low listing doesn't set it; the cheapest is kept too.
--   Cheapest prices: page by page through the browse list (any time, a few minutes): the cheapest price
--     and how many are up, per item.
-- Only what the game shows; nothing is sent anywhere.
local _, P = ...
local Suite = MilkSuite

P.REPLICATE_EVERY = 15 * 60
P.MARKET_SHARE = 0.3       -- the going price: average of the cheapest 30% of the units up
local CHUNK = 300          -- listings read per frame, so the game doesn't freeze
local STALL = 30           -- seconds with no new results: stop and keep what came

P.diagErrors = {}
local scan = nil
local status = ""
local pane                 -- the Price Check panel in the auction house window

local function Comma(n)
    local s = tostring(math.floor(n or 0))
    while true do local k; s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2"); if k == 0 then return s end end
end
P.Comma = Comma

local function Bar(text, value, max)
    if not pane then return end
    local bar = pane.bar
    if text then
        bar:Show()
        if bar.SetMinMaxValues then bar:SetMinMaxValues(0, math.max(1, max or 1)) end
        if bar.SetValue then bar:SetValue(value or 0) end
        bar.text:SetText(text)
    else
        bar:Hide()
    end
end

local function UpdatePane()
    if not pane then return end
    local r = P.Realm()
    local t = r.totals
    pane.total:SetText(t and string.format("On the auction house at the last full scan (%s): %s listings, %s different items.",
        P.Age(time() - (t.at or time())), Comma(t.listings), Comma(t.items)) or "No full scan yet: Full scan counts everything on the auction house.")
    local wait = P.REPLICATE_EVERY - (time() - (tonumber(r.lastReplicate) or 0))
    pane.full:SetText(scan and scan.mode == "replicate" and "Stop" or (wait > 0 and ("Full scan (" .. math.ceil(wait / 60) .. " min)") or "Full scan"))
    pane.cheap:SetText(scan and scan.mode == "browse" and "Stop" or "Cheapest prices")
end

local function Say(text)
    status = text
    if pane then pane.status:SetText(text) end
    UpdatePane()
    if P.OnStatus then P.OnStatus(text) end
end
function P.StatusText() return status end
function P.Scanning() return scan ~= nil end

local function AHOpen() return AuctionHouseFrame and AuctionHouseFrame:IsShown() and C_AuctionHouse ~= nil end

local function Add(acc, id, unit, q)
    id, unit, q = tonumber(id), tonumber(unit), tonumber(q) or 0
    if not id or id <= 0 or not unit or unit <= 0 then return end
    local e = acc[id]
    if not e then acc[id] = { p = unit, q = q } else
        if unit < e.p then e.p = unit end
        e.q = e.q + q
    end
end
local function Count(acc) local n = 0; for _ in pairs(acc) do n = n + 1 end return n end

-- The going price from every listing of one item: { unit1, count1, unit2, count2, ... }.
-- Returns going price, cheapest, units up, silly listings left out, highest and average (without them).
function P.Market(pairs_)
    local list, units = {}, 0
    for i = 1, #pairs_, 2 do list[#list + 1] = { pairs_[i], pairs_[i + 1] }; units = units + pairs_[i + 1] end
    table.sort(list, function(a, b) return a[1] < b[1] end)
    local want = math.max(units * P.MARKET_SHARE, list[1][2])
    local sum, n = 0, 0
    for _, l in ipairs(list) do
        local take = math.min(l[2], want - n)
        sum, n = sum + l[1] * take, n + take
        if n >= want then break end
    end
    local p = math.floor(sum / n + 0.5)
    -- Silly listings (far above the going price) don't count for the average or the highest.
    local limit = p * P.SillyLimit()
    local out, hi, aSum, aN = 0, 0, 0, 0
    for _, l in ipairs(list) do
        if l[1] > limit then out = out + 1
        else
            if l[1] > hi then hi = l[1] end
            aSum, aN = aSum + l[1] * l[2], aN + l[2]
        end
    end
    return p, list[1][1], units, out, hi, aN > 0 and math.floor(aSum / aN + 0.5) or p
end

-- full: a whole scan (items it didn't see are gone from the AH). A part scan keeps prices but marks nothing gone.
local function Finish(full, why)
    local s = scan
    scan = nil
    Bar(nil)
    if not s then return end
    local prices = s.acc
    if s.mode == "replicate" then
        prices = {}
        for id, l in pairs(s.listings) do
            local p, lo, units, out, hi, avg = P.Market(l)
            prices[id] = { p = p, lo = lo, q = units, out = out, hi = hi, avg = avg }
        end
    end
    local n = Count(prices)
    local r = P.Realm()
    if full then
        P.Record(prices)
        local extra = ""
        if s.n then
            extra = " from " .. Comma(s.n) .. " listings"
            if (s.bidOnly or 0) > 0 then extra = extra .. "; " .. Comma(s.bidOnly) .. " had no buyout (bid only)" end
            if (s.missing or 0) > 0 then extra = extra .. "; " .. Comma(s.missing) .. " the game never loaded" end
            r.totals = { listings = s.n, items = n, at = time() }
        end
        Say("Scanned: " .. Comma(n) .. " different items priced" .. extra .. ", " .. date("%H:%M") .. ".")
    else
        if n > 0 then
            local last = r.lastScan
            P.Record(prices)
            r.lastScan, r.scans = last, (tonumber(r.scans) or 1) - 1   -- a part scan: nothing marked gone
        end
        Say((why or "Scan stopped.") .. " Kept " .. Comma(n) .. " prices.")
    end
    if P.OnScanned then P.OnScanned(full) end
end

local function StartBrowse()
    scan = { mode = "browse", acc = {}, sent = false, lastNews = GetTime() }
    Bar("Asking for the list...", 0, 1)
    Say("Cheapest prices: going through the auction house page by page...")
    if P.TickNow then P.TickNow() end   -- ask straight away when the auction house is ready
end

local function StartFull()
    local A, r = C_AuctionHouse, P.Realm()
    local wait = P.REPLICATE_EVERY - (time() - (tonumber(r.lastReplicate) or 0))
    if wait > 0 then
        Say("The game allows a full scan about every 15 minutes: next one in " .. math.ceil(wait / 60) .. " min. Cheapest prices works any time.")
        return false
    end
    if not A.ReplicateItems or not pcall(A.ReplicateItems) then
        Say("This auction house doesn't hand over every listing at once: use Cheapest prices.")
        return false
    end
    r.lastReplicate = time()
    scan = { mode = "replicate", listings = {}, i = 0, n = nil, lastNews = GetTime(), late = {}, bidOnly = 0, missing = 0 }
    local s = scan
    function s.ReadOne(i, last)
        local res = { pcall(A.GetReplicateItemInfo, i) }
        if not res[1] then s.missing = s.missing + 1; return end
        local count, buyout, id, all = tonumber(res[4]), tonumber(res[11]), tonumber(res[18]), res[19]
        if buyout == nil or id == nil then
            if last or all ~= false then s.missing = s.missing + 1 else s.late[#s.late + 1] = i end
            return
        end
        if buyout <= 0 then s.bidOnly = s.bidOnly + 1; return end
        if id > 0 and count and count > 0 then
            local l = s.listings[id]
            if not l then l = {}; s.listings[id] = l end
            l[#l + 1] = buyout / count; l[#l + 1] = count
        end
    end
    Bar("Waiting for the auction house to send every listing...", 0, 1)
    Say("Full scan: the auction house is sending every listing...")
    return true
end

-- kind: "full", "cheapest", or nil (full when the game allows it, else cheapest). Pressing again stops.
function P.StartScan(kind)
    if scan then Finish(false, "Scan stopped."); return end
    if not AHOpen() then Say("Open the auction house first, then use its Price Check tab at the bottom."); Suite:Print(status); return end
    if kind == "cheapest" then StartBrowse(); return end
    if StartFull() then return end
    if kind == nil then StartBrowse() end
end

local function ReadBrowse(list)
    local s = scan
    for _, r in ipairs(list or {}) do
        local key = type(r) == "table" and r.itemKey
        if key then Add(s.acc, key.itemID, r.minPrice, r.totalQuantity) end
    end
    s.lastNews = GetTime()
end

local function Tick()
    local s = scan
    if not s then return end
    if not AHOpen() then Finish(false, "Scan stopped: the auction house closed."); return end
    local A = C_AuctionHouse
    if s.mode == "replicate" then
        if s.n then
            -- Listings the game hadn't loaded yet get one more read, a few seconds after the rest.
            if s.waitUntil then
                if GetTime() < s.waitUntil then return end
                local late = s.late
                s.late, s.waitUntil = {}, nil
                for _, i in ipairs(late) do s.ReadOne(i, true) end
                Finish(true)
                return
            end
            local stop = math.min(s.n, s.i + CHUNK)
            for i = s.i, stop - 1 do s.ReadOne(i) end
            s.i = stop
            -- By listings, so an item with thousands up makes a big jump.
            Bar(string.format("%d%%  -  %s of %s listings", math.floor(s.i * 100 / math.max(1, s.n)), Comma(s.i), Comma(s.n)), s.i, s.n)
            if s.i >= s.n then
                if #s.late > 0 then
                    s.waitUntil = GetTime() + 3
                    Bar("Waiting for " .. Comma(#s.late) .. " listings the game hadn't loaded...", s.n, s.n)
                else
                    Finish(true)
                end
            end
        elseif GetTime() - s.lastNews > STALL then
            Finish(false, "The auction house didn't send its listings.")
        end
        return
    end
    -- Browsing, page by page, only when the auction house is ready for another question.
    if A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then return end
    if not s.sent then
        local order = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Name or 1
        local ok = pcall(A.SendBrowseQuery, { searchString = "", sorts = { { sortOrder = order, reverseSort = false } }, filters = {}, itemClassFilters = {} })
        if not ok then Finish(false, "The auction house wouldn't list everything."); return end
        s.sent, s.lastNews = true, GetTime()
        return
    end
    if s.got and A.HasFullBrowseResults and A.HasFullBrowseResults() then Finish(true); return end
    if s.got and A.RequestMoreBrowseResults and GetTime() - (s.askedAt or 0) > 0.25 then
        s.askedAt = GetTime()
        pcall(A.RequestMoreBrowseResults)
    end
    if GetTime() - s.lastNews > STALL then Finish(false, "Scan stopped: the auction house stopped answering.") end
end

P.TickNow = Tick
local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function(_, e)
    if not scan then return end
    acc = acc + (e or 0)
    if scan.mode == "replicate" and scan.n then Tick(); return end   -- a chunk every frame
    if acc < 0.1 then return end
    acc = 0
    Tick()
end)

-- The Price Check tab and its panel.
function P.AddTab()
    if pane or not (Suite.AHTabs and AuctionHouseFrame) then return end
    local W = Suite.W
    local e = Suite.AHTabs.Add({ name = "MilkSuite_PricesAHTab", label = "Price Check", panelName = "MilkSuite_PricesAHPanel",
        onShow = function() UpdatePane() end,
        build = function(panel, w, h)
            local title = W.Label(panel, "Price Check", "GameFontNormalLarge", 300)
            title:SetPoint("TOPLEFT", 10, -6)
            local about = W.Label(panel, "Scan once, and every item's tooltip shows what it usually sells for here, how many are up, its vendor price and whether to vendor or auction it. Scan again to bring the prices up to date.", "GameFontHighlightSmall", w - 40)
            about:SetPoint("TOPLEFT", 10, -30)
            panel.full = W.Button(panel, "Full scan", 170, 26, function() P.StartScan("full") end)
            panel.full:SetPoint("TOPLEFT", 10, -76)
            local fullNote = W.Label(panel, "Every listing at every price: the usual price comes from the cheaper listings, not just the cheapest one. Takes seconds; the game allows it about every 15 minutes.", "GameFontHighlightSmall", w - 220)
            fullNote:SetPoint("LEFT", panel.full, "RIGHT", 12, 0)
            panel.cheap = W.Button(panel, "Cheapest prices", 170, 26, function() P.StartScan("cheapest") end)
            panel.cheap:SetPoint("TOPLEFT", 10, -112)
            local cheapNote = W.Label(panel, "The cheapest price and how many are up for each item, page by page. Takes a few minutes; works any time.", "GameFontHighlightSmall", w - 220)
            cheapNote:SetPoint("LEFT", panel.cheap, "RIGHT", 12, 0)
            local bar = CreateFrame("StatusBar", "MilkSuite_PricesBar", panel)
            bar:SetSize(w - 40, 22)
            bar:SetPoint("TOPLEFT", 10, -160)
            if bar.SetStatusBarTexture then bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar") end
            if bar.SetStatusBarColor then bar:SetStatusBarColor(0.95, 0.75, 0.15) end
            local bg = bar:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            W.SetColor(bg, 0, 0, 0, 0.6)
            bar.text = W.Label(bar, "", "GameFontHighlight", w - 50)
            bar.text:SetPoint("CENTER", 0, 0)
            if bar.text.SetJustifyH then bar.text:SetJustifyH("CENTER") end
            bar:Hide()
            panel.bar = bar
            panel.total = W.Label(panel, "", "GameFontNormal", w - 40)
            panel.total:SetPoint("TOPLEFT", 10, -192)
            panel.status = W.Label(panel, status, "GameFontHighlightSmall", w - 40)
            panel.status:SetPoint("TOPLEFT", 10, -214)
            _G.MilkSuite_PricesFull, _G.MilkSuite_PricesCheapest = panel.full, panel.cheap
            pane = panel
        end })
    if e then pane = e.panel; UpdatePane() end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE",
        "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }) do pcall(ev.RegisterEvent, ev, e) end   -- a client without one of these refuses it: skip it
local function Setup()
    local ok, err = pcall(P.AddTab)
    if not ok then P.diagErrors[#P.diagErrors + 1] = tostring(err); Suite:Error("Price Check", "auction house tab: " .. tostring(err)) end
end
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == "Blizzard_AuctionHouseUI" and AuctionHouseFrame then Setup() end
    elseif event == "AUCTION_HOUSE_SHOW" then
        if AuctionHouseFrame then Setup() end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if scan then Finish(false, "Scan stopped: the auction house closed.") end
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        if scan and scan.mode == "replicate" and not scan.n then
            local ok, n = pcall(C_AuctionHouse.GetNumReplicateItems)
            if ok and tonumber(n) and n > 0 then scan.n, scan.i = n, 0
            else Finish(false, "The auction house sent no listings.") end
        end
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        if scan and scan.mode == "browse" then
            local ok, list = pcall(C_AuctionHouse.GetBrowseResults)
            if ok then scan.got = true; ReadBrowse(list) end
            local n = Count(scan.acc)
            local t = P.Realm().totals
            Bar(Comma(n) .. " items so far" .. (t and t.items and (" of about " .. Comma(t.items)) or ""), n, t and t.items or n * 2)
            Say("Cheapest prices: " .. Comma(n) .. " items so far...")
        end
    end
end)
