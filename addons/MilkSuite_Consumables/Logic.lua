-- Consumables: filters, "Best for me", "Usable only" and the order of the list.
local ADDON_NAME, C = ...
_G.MilkSuite_Consumables = C

C.DEFAULTS = { prices = {}, filter = { stats = {}, types = {}, text = "", best = false, usable = true }, sort = "stat" }
C.SORTS = { stat = true, price = true, level = true, name = true }

function C.SetUpDB()
    local db = type(MilkSuite_ConsumablesDB) == "table" and MilkSuite_ConsumablesDB or {}
    MilkSuite_ConsumablesDB = db
    if type(db.prices) ~= "table" then db.prices = {} end
    if type(db.filter) ~= "table" then db.filter = {} end
    local fl = db.filter
    if type(fl.stats) ~= "table" then fl.stats = {} end
    if type(fl.types) ~= "table" then fl.types = {} end
    if type(fl.text) ~= "string" then fl.text = "" end
    if fl.usable == nil then fl.usable = true end
    fl.best = fl.best == true
    if not C.SORTS[db.sort] then db.sort = "stat" end
    C.db = db
    return db
end

-- Class bit in the game's "classes allowed" mask.
local CLASS_ID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, DEATHKNIGHT = 6, SHAMAN = 7, MAGE = 8, WARLOCK = 9, MONK = 10, DRUID = 11 }

function C.Usable(id, level, classFile)
    local it = C.ITEMS[id]
    if not it then return false end
    if (it.l or 0) > (level or 0) then return false end
    if it.c and it.c > 0 then
        local cid = CLASS_ID[classFile or ""]
        if not cid then return false end
        local bit = 2 ^ (cid - 1)
        if math.floor(it.c / bit) % 2 ~= 1 then return false end
    end
    return true
end

local PRIMARY = { str = true, agi = true, sta = true, int = true, spi = true }
-- Does one effect count for a picked stat? All-stats counts for each main stat, all resistances for each one.
local function counts(stat, picked)
    if picked[stat] then return true end
    if stat == "all" then for s in pairs(PRIMARY) do if picked[s] then return true end end end
    if stat == "res_all" then for s in pairs(picked) do if s:sub(1, 4) == "res_" then return true end end end
    return false
end

function C.Matches(id, f)
    local it = C.ITEMS[id]
    if not it then return false end
    if f.types and next(f.types) and not f.types[it.t] then return false end
    if f.stats and next(f.stats) then
        local any = false
        for _, e in ipairs(it.fx or {}) do if counts(e[1], f.stats) then any = true; break end end
        if not any then return false end
    end
    if f.text and f.text ~= "" and not it.n:lower():find(f.text:lower(), 1, true) then return false end
    if f.usable and not C.Usable(id, f.level, f.classFile) then return false end
    return true
end

-- Stats per class and talent tree (the game's tree order).
local BEST = {
    WARRIOR = { { "str", "crit", "ap", "sta" }, { "str", "crit", "ap", "sta" }, { "sta", "str", "armor", "agi" } },
    ROGUE = { { "agi", "ap", "crit", "str" }, { "agi", "ap", "crit", "str" }, { "agi", "ap", "crit", "str" } },
    HUNTER = { { "agi", "rap", "crit", "int" }, { "agi", "rap", "crit", "int" }, { "agi", "rap", "crit", "int" } },
    MAGE = { { "int", "sp", "scrit", "mp5" }, { "int", "sp", "scrit", "mp5" }, { "int", "sp", "scrit", "mp5" } },
    WARLOCK = { { "sp", "int", "sta", "scrit" }, { "sp", "int", "sta", "scrit" }, { "sp", "int", "sta", "scrit" } },
    PRIEST = { { "heal", "int", "spi", "mp5", "mana" }, { "heal", "int", "spi", "mp5", "mana" }, { "sp", "int", "sta", "scrit" } },
    DRUID = { { "sp", "int", "scrit", "mp5" }, { "agi", "str", "sta", "ap", "crit" }, { "heal", "int", "spi", "mp5", "mana" } },
    PALADIN = { { "heal", "int", "mp5", "scrit", "mana" }, { "sta", "str", "sp", "armor" }, { "str", "crit", "ap", "agi" } },
    SHAMAN = { { "sp", "int", "scrit", "mp5" }, { "agi", "str", "ap", "crit" }, { "heal", "int", "mp5", "mana" } },
}
local FALLBACK = { "sta" }

function C.BestStats(classFile, points)
    local trees = BEST[classFile or ""]
    local list = FALLBACK
    if trees then
        local best, most = 1, 0
        for i = 1, #trees do
            local p = points and tonumber(points[i]) or 0
            if p > most then best, most = i, p end
        end
        list = trees[best]
    end
    local set = {}
    for _, s in ipairs(list) do set[s] = true end
    return set, list
end

-- Points per tree. Older clients give (name, icon, points, ...), newer ones (id, name, text, icon, points, ...).
function C.TreePoints()
    local pts = {}
    local n = GetNumTalentTabs and GetNumTalentTabs() or 0
    for i = 1, n do
        local r = { pcall(GetTalentTabInfo, i) }
        local p = 0
        if r[1] then
            if type(r[2]) == "string" then p = tonumber(r[4]) or 0 else p = tonumber(r[6]) or 0 end
        end
        pts[i] = p
    end
    return pts
end

function C.MyBest()
    local _, classFile = UnitClass("player")
    return C.BestStats(classFile, C.TreePoints())
end

-- The amount of a picked stat on an item (C.Amount from the tooltip when it's there).
local function amountFor(id, stats)
    local best = -1
    for _, e in ipairs(C.ITEMS[id].fx or {}) do
        if counts(e[1], stats) then
            local a = C.Amount and C.Amount(id, e[1]) or e[2]
            a = tonumber(a) or 0
            if a > best then best = a end
        end
    end
    return best
end

function C.List(f, sortKey)
    local ids = {}
    for id in pairs(C.ITEMS) do if C.Matches(id, f) then ids[#ids + 1] = id end end
    local I = C.ITEMS
    local function byName(a, b) if I[a].n ~= I[b].n then return I[a].n < I[b].n end return a < b end
    local key = {}
    if sortKey == "stat" and f.stats and next(f.stats) then
        for _, id in ipairs(ids) do key[id] = amountFor(id, f.stats) end
    elseif sortKey == "price" and C.Price then
        for _, id in ipairs(ids) do local p = C.Price(id); key[id] = p and -p or -math.huge end
    elseif sortKey == "level" or sortKey == "stat" then
        for _, id in ipairs(ids) do key[id] = I[id].l or 0 end
    end
    if next(key) then
        table.sort(ids, function(a, b) if key[a] ~= key[b] then return key[a] > key[b] end return byName(a, b) end)
    else
        table.sort(ids, byName)
    end
    return ids
end

-- The player's own filter values (level and class), added to the saved choices.
function C.CurrentFilter()
    local fl = C.db and C.db.filter or C.DEFAULTS.filter
    local _, classFile = UnitClass("player")
    local stats = fl.stats
    if fl.best then stats = C.MyBest() end
    return { stats = stats, types = fl.types, text = fl.text, usable = fl.usable, level = UnitLevel("player"), classFile = classFile }
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(_, _, name) if name == ADDON_NAME then C.SetUpDB() end end)
