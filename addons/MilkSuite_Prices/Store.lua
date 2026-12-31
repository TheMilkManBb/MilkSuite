-- Price Check: the prices each scan saw, per realm and faction, and the "usual" price from them.
--   MilkSuite_PricesDB.realms["Realm-Faction"] = { items = { [itemID] = "price,count,time,cheapest;..." (newest last, at most 5;
--       price is the going price from the cheaper listings, cheapest the lowest one; older entries have no cheapest),
--       lastScan = time, scans = n }
-- Items are never deleted (the core's safeguard counts them); each keeps its last 5 scans.
local _, P = ...
_G.MilkSuite_Prices = P

P.KEEP = 5                  -- scans kept per item
P.RECENT = 14 * 86400       -- scans this recent make the usual price

function P.SetUpDB()
    local db = type(MilkSuite_PricesDB) == "table" and MilkSuite_PricesDB or {}
    MilkSuite_PricesDB = db
    if type(db.realms) ~= "table" then db.realms = {} end
    if type(db.show) ~= "table" then db.show = {} end
    if db.show.tip == nil then db.show.tip = true end
    if db.show.hint == nil then db.show.hint = true end
    for _, k in ipairs({ "cheapest", "avg", "high", "count" }) do if db.show[k] == nil then db.show[k] = true end end
    db.show.sold = db.show.sold == true
    if db.show.main ~= "cheapest" and db.show.main ~= "average" then db.show.main = nil end   -- nil: the usual price
    if not ({ [3] = true, [5] = true, [10] = true })[db.show.silly] then db.show.silly = nil end   -- nil: 5 times
    P.db = db
    return db
end

function P.Key()
    local realm = GetRealmName and GetRealmName() or ""
    if realm == "" then realm = "this realm" end
    local faction = UnitFactionGroup and UnitFactionGroup("player") or "?"
    return realm .. "-" .. tostring(faction)
end
function P.Realm()
    local db = P.db or P.SetUpDB()
    local k = P.Key()
    local r = db.realms[k]
    if type(r) ~= "table" then r = {}; db.realms[k] = r end
    if type(r.items) ~= "table" then r.items = {} end
    return r
end

local function Entries(s)
    local list = {}
    for entry in tostring(s or ""):gmatch("[^;]+") do
        local n = {}
        for x in entry:gmatch("%d+") do n[#n + 1] = tonumber(x) end
        if #n >= 3 then list[#list + 1] = { p = n[1], q = n[2], t = n[3], lo = n[4] or n[1], hi = n[5], avg = n[6], out = n[7] } end
    end
    return list
end
P.Entries = Entries

-- One finished scan: prices = { [itemID] = { p = going price for one, q = how many listed, lo = cheapest (default p) } }.
function P.Record(prices, at)
    local r = P.Realm()
    at = at or time()
    local n = 0
    for id, e in pairs(prices) do
        id = tonumber(id)
        if id and e and tonumber(e.p) and e.p > 0 then
            local list = Entries(r.items[id])
            local lo = math.floor(tonumber(e.lo) or e.p)
            list[#list + 1] = { p = math.floor(e.p), q = math.floor(tonumber(e.q) or 0), t = at, lo = lo,
                hi = tonumber(e.hi) and math.floor(e.hi), avg = tonumber(e.avg) and math.floor(e.avg), out = tonumber(e.out) }
            while #list > P.KEEP do table.remove(list, 1) end
            local parts = {}
            for i, x in ipairs(list) do
                local t = { x.p, x.q, x.t }
                if x.hi then t[4], t[5], t[6], t[7] = x.lo, x.hi, x.avg or x.p, x.out or 0
                elseif x.lo ~= x.p then t[4] = x.lo end
                parts[i] = table.concat(t, ",")
            end
            r.items[id] = table.concat(parts, ";")
            n = n + 1
        end
    end
    r.lastScan, r.scans, r.lastCount = at, (tonumber(r.scans) or 0) + 1, n
    return n
end

-- The usual price for one: the middle of the scans in the last two weeks (else the latest, with its age).
-- Returns price, age in seconds of the latest scan, how many were listed then, the cheapest then.
function P.Usual(id)
    local r = P.Realm()
    local list = Entries(r.items[tonumber(id) or -1])
    if #list == 0 then return nil end
    local now, last = time(), list[#list]
    local recent = {}
    for _, x in ipairs(list) do if now - x.t <= P.RECENT then recent[#recent + 1] = x.p end end
    local price = last.p
    if #recent > 0 then
        table.sort(recent)
        price = recent[math.floor((#recent + 1) / 2)]
        if #recent % 2 == 0 then price = math.floor((recent[#recent / 2] + recent[#recent / 2 + 1]) / 2) end
    end
    return price, math.max(0, now - last.t), last.q, last.lo
end

-- "listed" if the latest scan saw it, "gone" if a scan saw it before but not the latest, nil if never.
function P.Seen(id)
    local r = P.Realm()
    local list = Entries(r.items[tonumber(id) or -1])
    if #list == 0 then return nil end
    return (r.lastScan and list[#list].t >= r.lastScan) and "listed" or "gone"
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() P.SetUpDB() end)

-- The latest scan's figures for one item: { p, q, t, lo, hi, avg, out } (hi, avg, out from full scans).
function P.Latest(id)
    local list = Entries(P.Realm().items[tonumber(id) or -1])
    return list[#list]
end

-- The price the hint goes by: the usual (default), the cheapest, or the average, as set on the page.
function P.MainPrice(id)
    local usual = P.Usual(id)
    if not usual then return nil end
    local last = P.Latest(id)
    local main = P.db and P.db.show.main
    if main == "cheapest" then return last.lo or usual end
    if main == "average" then return last.avg or usual end
    return usual
end

function P.SillyLimit() return (P.db and P.db.show.silly) or 5 end

-- Sold a day, a rough guess: how many went between scans (fewer up than before), over the time the
-- scans cover. Listings that were cancelled or ran out count too, so it's only a guess. Needs scans
-- at least 2 hours apart.
function P.SoldPerDay(id)
    local list = Entries(P.Realm().items[tonumber(id) or -1])
    if #list < 2 then return nil end
    local span = list[#list].t - list[1].t
    if span < 2 * 3600 then return nil end
    local gone = 0
    for i = 2, #list do
        local d = list[i - 1].q - list[i].q
        if d > 0 then gone = gone + d end
    end
    return math.floor(gone / (span / 86400) + 0.5)
end
