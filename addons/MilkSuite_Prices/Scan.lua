-- Price Check: scanning the auction house. The newer auction house can hand over every listing at once
-- (about once every 15 minutes); otherwise the scan pages through the whole browse list. Either way each item
-- ends up with its cheapest price for one and how many were up. Only what the game shows; nothing is sent anywhere.
local _, P = ...
local Suite = MilkSuite

P.REPLICATE_EVERY = 15 * 60
local CHUNK = 300          -- listings read per frame, so the game doesn't freeze
local STALL = 30           -- seconds with no new results: stop and keep what came

P.diagErrors = {}
local scan = nil           -- { mode, acc, i, n, wait, lastNews, count }
local status = "Press Scan at the auction house."
local button, label

local function Say(text)
    status = text
    if label then label:SetText(text) end
    if button then button:SetText(scan and "Stop" or "Scan prices") end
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

-- full: a whole scan (items it didn't see are gone from the AH). A part scan keeps prices but marks nothing gone.
local function Finish(full, why)
    local s = scan
    scan = nil
    if not s then return end
    local n = Count(s.acc)
    if full then
        P.Record(s.acc)
        local extra = ""
        if s.n then
            extra = " from " .. s.n .. " listings"
            if (s.bidOnly or 0) > 0 then extra = extra .. "; " .. s.bidOnly .. " had no buyout (bid only)" end
            if (s.missing or 0) > 0 then extra = extra .. "; " .. s.missing .. " the game never loaded" end
        end
        Say("Scanned: " .. n .. " different items priced" .. extra .. ", " .. date("%H:%M") .. ".")
    else
        if n > 0 then
            local r = P.Realm()
            local last = r.lastScan
            P.Record(s.acc)
            r.lastScan, r.scans = last, (tonumber(r.scans) or 1) - 1   -- a part scan: nothing marked gone
        end
        Say((why or "Scan stopped.") .. " Kept " .. n .. " prices.")
    end
    if P.OnScanned then P.OnScanned(full) end
end

local function StartBrowse()
    scan = { mode = "browse", acc = {}, sent = false, lastNews = GetTime() }
    Say("Scanning: asking for the browse list...")
    if P.TickNow then P.TickNow() end   -- ask straight away when the auction house is ready
end

function P.StartScan()
    if scan then Finish(false, "Scan stopped."); return end
    if not AHOpen() then Say("Open the auction house first, then press Scan prices (top right of its window)."); Suite:Print(status); return end
    local A = C_AuctionHouse
    local r = P.Realm()
    if A.ReplicateItems and time() - (tonumber(r.lastReplicate) or 0) >= P.REPLICATE_EVERY then
        local ok = pcall(A.ReplicateItems)
        if ok then
            r.lastReplicate = time()
            scan = { mode = "replicate", acc = {}, i = 0, n = nil, lastNews = GetTime(), late = {}, bidOnly = 0, missing = 0 }
            local s = scan
            function s.ReadOne(i, last)
                local r = { pcall(A.GetReplicateItemInfo, i) }
                if not r[1] then s.missing = s.missing + 1; return end
                local count, buyout, id, all = tonumber(r[4]), tonumber(r[11]), r[18], r[19]
                if buyout == nil or id == nil then
                    if last or all ~= false then s.missing = s.missing + 1 else s.late[#s.late + 1] = i end
                    return
                end
                if buyout <= 0 then s.bidOnly = s.bidOnly + 1; return end
                if count and count > 0 then Add(s.acc, id, buyout / count, count) end
            end
            Say("Scanning: the auction house is sending every listing...")
            return
        end
    end
    StartBrowse()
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
                s.late, s.waitUntil, s.missing = {}, nil, 0
                for _, i in ipairs(late) do s.ReadOne(i, true) end
                Finish(true)
                return
            end
            local stop = math.min(s.n, s.i + CHUNK)
            for i = s.i, stop - 1 do s.ReadOne(i) end
            s.i = stop
            Say(string.format("Scanning: %d%% of %d listings...", math.floor(s.i * 100 / math.max(1, s.n)), s.n))
            if s.i >= s.n then
                if #s.late > 0 then
                    s.waitUntil = GetTime() + 3
                    Say("Scanning: waiting for " .. #s.late .. " listings the game hadn't loaded...")
                else
                    Finish(true)
                end
            end
        elseif GetTime() - s.lastNews > STALL then
            -- Nothing came: browse instead.
            StartBrowse()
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

-- The Scan button and its line, in the auction house window's top bar (away from the crowded tab row).
function P.AddButton()
    local AH = AuctionHouseFrame
    if not AH then return end
    if button and button.GetNumPoints and (button:GetNumPoints() or 0) > 0 then return end
    local W = Suite.W
    button = button or W.Button(AH, "Scan prices", 90, 18, function() P.StartScan() end)
    button:SetPoint("TOPRIGHT", AH, "TOPRIGHT", -28, -2)
    if button.SetFrameLevel and AH.GetFrameLevel then pcall(button.SetFrameLevel, button, (AH:GetFrameLevel() or 1) + 20) end
    W.Tooltip(button, "Price Check", "Scans the whole auction house (a few seconds, or a few minutes when it has to go page by page). Then every item's tooltip shows what it sells for. Press again to stop.")
    _G.MilkSuite_PricesScan = button
    label = label or W.Label(AH, "", "GameFontHighlightSmall", 200)   -- empty until a scan starts
    label:SetPoint("RIGHT", button, "LEFT", -8, 0)
    if label.SetJustifyH then label:SetJustifyH("RIGHT") end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE",
        "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }) do pcall(ev.RegisterEvent, ev, e) end   -- a client without one of these refuses it: skip it
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == "Blizzard_AuctionHouseUI" and AuctionHouseFrame then
            local ok, err = pcall(P.AddButton)
            if not ok then P.diagErrors[#P.diagErrors + 1] = tostring(err) end
        end
    elseif event == "AUCTION_HOUSE_SHOW" then
        if AuctionHouseFrame then local ok, err = pcall(P.AddButton); if not ok then P.diagErrors[#P.diagErrors + 1] = tostring(err); Suite:Error("Price Check", "scan button: " .. tostring(err)) end end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if scan then Finish(false, "Scan stopped: the auction house closed.") end
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        if scan and scan.mode == "replicate" and not scan.n then
            local ok, n = pcall(C_AuctionHouse.GetNumReplicateItems)
            if ok and tonumber(n) and n > 0 then scan.n, scan.i = n, 0 else StartBrowse() end
        end
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        if scan and scan.mode == "browse" then
            local ok, list = pcall(C_AuctionHouse.GetBrowseResults)
            if ok then scan.got = true; ReadBrowse(list) end
            local n = Count(scan.acc)
            Say("Scanning: " .. n .. " items so far...")
        end
    end
end)
