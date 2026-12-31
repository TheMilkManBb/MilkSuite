-- Consumables: what an item gives, in the game's own words. WoW Forever changed some foods, so the
-- tooltip's "Use:" line wins over the built-in list, which only says which stat (and is the fallback).
local _, C = ...

local tip = CreateFrame("GameTooltip", "MilkSuite_ConsumablesTip", nil, "GameTooltipTemplate")
local cache, missed = {}, {}
local RETRY = 30  -- seconds before asking the game again about an item it hadn't loaded

C.STAT_NAMES = {
    str = "Strength", agi = "Agility", sta = "Stamina", int = "Intellect", spi = "Spirit", all = "all stats",
    ap = "attack power", rap = "ranged attack power", sp = "spell damage", heal = "healing", mp5 = "mana every 5 sec",
    hp5 = "health every 5 sec", hp = "maximum health", mana = "maximum mana", crit = "critical strike", scrit = "spell critical strike",
    dmg = "damage", armor = "armor", res_fire = "Fire resistance", res_frost = "Frost resistance", res_nature = "Nature resistance",
    res_shadow = "Shadow resistance", res_arcane = "Arcane resistance", res_holy = "Holy resistance", res_all = "all resistances",
}
local PCT = { crit = true, scrit = true }

-- Words the game uses for each stat, lower case.
local WORDS = {
    str = { "strength" }, agi = { "agility" }, sta = { "stamina" }, int = { "intellect" }, spi = { "spirit" },
    all = { "all stats", "all attributes" }, ap = { "attack power" }, rap = { "ranged attack power" },
    sp = { "spell damage", "damage done by magical spells and effects", "spell power", "damage and healing done by magical spells and effects" },
    heal = { "healing done by spells and effects", "healing", "spell power" }, mp5 = { "mana every 5", "mana per 5" },
    hp5 = { "health every 5", "health per 5" }, hp = { "maximum health", "health" }, mana = { "maximum mana", "mana" },
    crit = { "critical strike", "critical hit" }, scrit = { "spell critical" }, armor = { "armor" },
    res_fire = { "fire resistance" }, res_frost = { "frost resistance" }, res_nature = { "nature resistance" },
    res_shadow = { "shadow resistance" }, res_arcane = { "arcane resistance" }, res_holy = { "holy resistance" },
    res_all = { "all resistances", "resistance to all schools" },
}

local function TipLines(id)
    if not tip.SetHyperlink then return {} end
    if tip.SetOwner then tip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE") end
    if tip.ClearLines then tip:ClearLines() end
    local ok = pcall(tip.SetHyperlink, tip, "item:" .. id)
    local out = {}
    if not ok then return out end
    for i = 1, (tip.NumLines and tip:NumLines() or 0) do
        local fs = _G["MilkSuite_ConsumablesTipTextLeft" .. i]
        local t = fs and fs.GetText and fs:GetText()
        if t then out[#out + 1] = t end
    end
    return out
end

local function FromList(id)
    local it = C.ITEMS[id]
    local bits = {}
    for _, e in ipairs(it and it.fx or {}) do
        local name = C.STAT_NAMES[e[1]] or e[1]
        if e[1] == "sp" and e[3] then name = e[3]:sub(1, 1):upper() .. e[3]:sub(2) .. " spell damage" end
        if e[2] then bits[#bits + 1] = "+" .. e[2] .. (PCT[e[1]] and "% " or " ") .. name
        else bits[#bits + 1] = name end
    end
    return table.concat(bits, ", ")
end

-- The "Use:" line (or a buff line) from the tooltip, remembered once read; else from the list.
function C.Effect(id)
    if cache[id] then return cache[id] end
    if missed[id] and GetTime() - missed[id] < RETRY then return FromList(id) end
    local use
    for _, line in ipairs(TipLines(id)) do
        if line:find("^Use:") or line:find("Well Fed") then use = line; break end
    end
    if use then cache[id] = use; missed[id] = nil; return use end
    missed[id] = GetTime()
    return FromList(id)
end

local function NumberFor(text, word, stat)
    text = text:lower()
    local from = 1
    while true do
        local a, b = text:find(word, from, true)
        if not a then return nil end
        local before = text:sub(1, a - 1)
        local ranged = stat == "ap" and before:find("ranged%s*$")
        if not ranged then
            local n = before:match("(%d+)%%?%s*$") or text:sub(b + 1):match("^%s+by%s+(%d+)")
            if n then return tonumber(n) end
        end
        from = b + 1
    end
end

-- The amount of one stat: the tooltip's number when it has one, else the list's.
function C.Amount(id, stat)
    local text = C.Effect(id)
    for _, w in ipairs(WORDS[stat] or {}) do
        local n = text and NumberFor(text, w, stat)
        if n then return n end
    end
    local it = C.ITEMS[id]
    for _, e in ipairs(it and it.fx or {}) do if e[1] == stat and e[2] then return e[2] end end
    return nil
end

function C.ForgetTips() cache, missed = {}, {} end

-- The game has loaded an item: read it again next time.
local ev = CreateFrame("Frame")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
local soon = false
ev:SetScript("OnEvent", function(_, _, id)
    id = tonumber(id)
    if not (id and missed[id]) then return end
    missed[id] = nil
    -- Redraw the list once for a burst of items arriving together.
    if soon or not C.Refresh then return end
    soon = true
    local function go() soon = false; C.Refresh() end
    if C_Timer and C_Timer.After then C_Timer.After(0.5, go) else go() end
end)

-- Ask the game to load an item it doesn't have yet (for the rows on screen).
function C.LoadItem(id)
    if cache[id] then return end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end
