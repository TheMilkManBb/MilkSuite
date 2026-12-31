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
        local p, q, t, lo = entry:match("^(%d+),(%d+),(%d+),?(%d*)$")
        if p then list[#list + 1] = { p = tonumber(p), q = tonumber(q), t = tonumber(t), lo = tonumber(lo) or tonumber(p) } end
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
            list[#list + 1] = { p = math.floor(e.p), q = math.floor(tonumber(e.q) or 0), t = at, lo = lo }
            while #list > P.KEEP do table.remove(list, 1) end
            local parts = {}
            for i, x in ipairs(list) do parts[i] = x.p .. "," .. x.q .. "," .. x.t .. (x.lo ~= x.p and ("," .. x.lo) or "") end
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
