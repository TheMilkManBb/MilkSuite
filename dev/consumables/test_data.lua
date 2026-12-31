-- Consumables: the built-in list made from WoW Forever's own tables (dev/consumables/make_data.py).
-- lua5.1 test_data.lua <MilkSuite_Consumables dir>
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

local C = {}
local chunk = assert(loadfile(arg[1] .. "/Data.lua"))
chunk("MilkSuite_Consumables", C)
local I = C.ITEMS or {}
local n = 0; for _ in pairs(I) do n = n + 1 end
check(n > 500, "hundreds of consumables (" .. n .. ")")
local function fx(id, stat) for _, e in ipairs(I[id] and I[id].fx or {}) do if e[1] == stat then return e[2] end end end
check(I[13452] and I[13452].t == "e" and I[13452].l == 46 and fx(13452, "agi") == 25, "Elixir of the Mongoose: an elixir, level 46, +25 Agility")
check(fx(13452, "crit") ~= nil, "and it gives crit too")
check(I[9187] and fx(9187, "agi") == 25, "Elixir of Greater Agility: +25 Agility")
check(I[21023] and I[21023].t == "d" and fx(21023, "sta") == 25, "Dirge's Kickin' Chimaerok Chops: food, +25 Stamina")
check(I[13810] and fx(13810, "str") == 10, "Blessed Sunfruit: +10 Strength")
check(I[20452] and fx(20452, "str") == false, "Smoked Desert Dumplings: Strength, its amount from the game (WoW Forever scales it)")
check(I[13511] and fx(13511, "mana") == 2000, "Flask of Distilled Wisdom: +2000 mana")
local neg = nil
for id, it in pairs(I) do for _, e in ipairs(it.fx or {}) do if e[2] and e[2] < 0 then neg = id end end end
check(neg == nil, "drawbacks (less of a stat) are not counted as what it gives " .. tostring(neg))
check(I[13452].n == "Elixir of the Mongoose", "names are kept")
local TYPES = { p = 1, e = 1, f = 1, s = 1, d = 1, w = 1, b = 1, o = 1 }
local STATS = { str = 1, agi = 1, sta = 1, int = 1, spi = 1, all = 1, ap = 1, rap = 1, sp = 1, heal = 1, mp5 = 1, hp5 = 1, hp = 1, mana = 1,
    crit = 1, scrit = 1, dmg = 1, armor = 1, res_fire = 1, res_frost = 1, res_nature = 1, res_shadow = 1, res_arcane = 1, res_holy = 1, res_all = 1 }
local badType, badStat = nil, nil
for id, it in pairs(I) do
    if not TYPES[it.t] then badType = id end
    for _, e in ipairs(it.fx or {}) do if not STATS[e[1]] then badStat = id .. ":" .. tostring(e[1]) end end
end
check(badType == nil, "every item has a type " .. tostring(badType))
check(badStat == nil, "every effect is a known stat " .. tostring(badStat))
local kinds = {}
for _, it in pairs(I) do kinds[it.t] = (kinds[it.t] or 0) + 1 end
check((kinds.d or 0) > 50 and (kinds.e or 0) > 20 and (kinds.f or 0) > 0 and (kinds.s or 0) > 10 and (kinds.p or 0) > 20 and (kinds.w or 0) > 10, "food, elixirs, flasks, scrolls, potions and enhancements all there")
check(C.BUILD and C.BUILD:match("^1%.%d+%.%d+%.%d+$"), "says which game build it came from: " .. tostring(C.BUILD))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
