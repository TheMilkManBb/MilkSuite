-- Finder: searching the names. Names that start with what you typed come
-- first, then names with a word that starts with it, then names that just
-- contain it; A to Z within each.
local _, FD = ...

FD.TAB_ORDER = { "all", "weapons", "armour", "recipes", "other" }
FD.TAB_TEXT = { all = "All", weapons = "Weapons", armour = "Armour", recipes = "Recipes", other = "Other" }
local TAB_KIND = { weapons = 2, armour = 4, recipes = 9 }

-- lower-case names, kept up to date as names arrive
local ids, lower, have = {}, {}, {}
local stale = true
local built   -- the names table the cache was built from

local function Rebuild()
    wipe(ids); wipe(lower); wipe(have)
    for id, name in pairs(FD.db.names) do
        ids[#ids + 1] = id; lower[id] = name:lower(); have[id] = true
    end
    stale = false
    built = FD.db.names
end

function FD.OnNameAdded(id)
    if stale or built ~= FD.db.names then stale = true; return end
    local name = FD.db.names[id]
    if not name then return end
    if not have[id] then have[id] = true; ids[#ids + 1] = id end
    lower[id] = name:lower()
end

function FD.OnNameRemoved() stale = true end
function FD.NamesChanged() stale = true end

local function InTab(id, tab)
    if tab == nil or tab == "all" then return true end
    local kind = FD.db.kinds[id]
    if tab == "other" then return kind ~= 2 and kind ~= 4 and kind ~= 9 end
    return kind == TAB_KIND[tab]
end

-- 1 = starts with it, 2 = a word starts with it, 3 = contains it, nil = no
local function Rank(name, q)
    local p = name:find(q, 1, true)
    if not p then return nil end
    if p == 1 then return 1 end
    while p do
        if not name:sub(p - 1, p - 1):find("[%w']") then return 2 end
        p = name:find(q, p + 1, true)
    end
    return 3
end

function FD.Search(text, tab, onlySeen)
    local q = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if q == "" or not FD.db then return {} end
    if stale or built ~= FD.db.names then Rebuild() end
    local seen = FD.db.seen
    local found, rank = {}, {}
    for i = 1, #ids do
        local id = ids[i]
        local r = Rank(lower[id], q)
        if r and (not onlySeen or seen[id]) and InTab(id, tab) then
            found[#found + 1] = id; rank[id] = r
        end
    end
    table.sort(found, function(a, b)
        if rank[a] ~= rank[b] then return rank[a] < rank[b] end
        if lower[a] ~= lower[b] then return lower[a] < lower[b] end
        return a < b
    end)
    return found
end
