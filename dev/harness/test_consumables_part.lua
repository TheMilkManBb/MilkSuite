-- Consumables: the part in the game. Its saved data kept safe, the filters, Best for me,
-- Usable only and sorting.
-- lua5.1 test_consumables_part.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

CLASS, LEVEL, TREES = "HUNTER", 60, { 31, 20, 0 }
function UnitClass() return CLASS:sub(1, 1) .. CLASS:sub(2):lower(), CLASS end
function UnitLevel() return LEVEL end
function GetNumTalentTabs() return 3 end
function GetTalentTabInfo(i) return "Tree" .. i, 132000 + i, TREES[i], "tree" .. i end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.1)
check(#ERRORS == 0, "loads with no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))

-- A part like every other, its data kept safe.
check(type(MilkSuite_ConsumablesDB) == "table", "MilkSuite_ConsumablesDB exists")
local db = MilkSuite_ConsumablesDB or {}
check(type(db.prices) == "table" and type(db.filter) == "table" and db.filter.usable == true and db.sort == "stat", "starts with no prices, Usable only on, sorted by the stat")
check(Suite.MODULE_ADDONS.consumables and Suite.MODULE_ADDONS.consumables.addon == "MilkSuite_Consumables", "the core lists the part")
local inOrder = false
for _, k in ipairs(Suite.MODULE_ORDER) do if k == "consumables" then inOrder = true end end
check(inOrder, "Consumables has its own tab")
local declared = false
for _, d in ipairs(Suite.DATA) do if d.var == "MilkSuite_ConsumablesDB" and d.module == "consumables" then declared = true end end
check(declared, "the core keeps its data safe (Suite.DATA)")
local toc, core = ReadToc("MilkSuite_Consumables"), ReadToc("MilkSuite")
check(not toc.fields.SavedVariables and toc.fields.Dependencies == "MilkSuite", "the part declares no saved tables and needs only the core")
check(core.fields.SavedVariables:find("MilkSuite_ConsumablesDB", 1, true) and core.fields["X-MilkSuite-Parts"]:find("MilkSuite_Consumables", 1, true), "core TOC declares its table and lists it")
check(toc.fields["X-MilkSuite-About"] == Suite.MODULE_ADDONS.consumables.about, "About line matches the core")
check(toc.fields.Version == core.fields.Version, "same version as the core")
local hist = io.open(arg[2] .. "/../saved-variables-history.txt"):read("*a")
check(hist:find("MilkSuite_ConsumablesDB", 1, true) ~= nil, "saved-variables-history lists it")

local C = _G.MilkSuite_Consumables
check(C and C.ITEMS and C.ITEMS[13452], "the part and its list are there")
if not C then out("1+ FAILED"); os.exit(1) end

-- Filters.
local function f(o) o.stats = o.stats or {}; o.types = o.types or {}; o.level = o.level or 60; o.classFile = o.classFile or "HUNTER"; return o end
check(C.Matches(13452, f { stats = { agi = true } }), "Mongoose shows for Agility")
check(not C.Matches(13452, f { stats = { int = true } }), "and not for Intellect")
check(C.Matches(13452, f { types = { e = true } }) and not C.Matches(13452, f { types = { d = true } }), "it's an elixir, not food")
check(C.Matches(13452, f { text = "mongoose" }) and not C.Matches(13452, f { text = "squid" }), "search by name, any case")
check(C.Matches(13452, f { stats = { agi = true }, types = { e = true }, text = "elixir" }), "all filters together")
check(C.Matches(21023, f { stats = { sta = true }, types = { d = true } }), "Chimaerok Chops: Stamina food")
local allStats
for id, it in pairs(C.ITEMS) do for _, e in ipairs(it.fx or {}) do if e[1] == "all" then allStats = id end end end
check(allStats == nil or C.Matches(allStats, f { stats = { agi = true } }), "an all-stats item shows for Agility too")

-- Usable only: level and class.
check(C.Usable(13452, 60, "HUNTER") and not C.Usable(13452, 40, "HUNTER"), "Mongoose needs level 46")
check(not C.Matches(13452, f { usable = true, level = 40 }) and C.Matches(13452, f { usable = false, level = 40 }), "Usable only hides it at 40; off shows it")
C.ITEMS[999001] = { n = "Rogue Only Thing", t = "o", l = 1, c = 8, fx = { { "agi", 5 } } }
check(C.Usable(999001, 60, "ROGUE") and not C.Usable(999001, 60, "HUNTER"), "class-only items are only usable by that class")

-- Best for me.
local function has(set, ...) for _, s in ipairs({ ... }) do if not set[s] then return false end end return true end
check(has(C.BestStats("HUNTER", { 31, 20, 0 }), "agi", "rap"), "Hunter: Agility, ranged attack power")
check(has(C.BestStats("ROGUE", { 0, 31, 20 }), "agi"), "Rogue: Agility")
check(has(C.BestStats("WARRIOR", { 31, 20, 0 }), "str") , "Warrior: Strength")
check(has(C.BestStats("WARRIOR", { 0, 5, 41 }), "sta", "str"), "Protection warrior: Stamina and Strength")
check(has(C.BestStats("MAGE", { 0, 31, 20 }), "int", "sp"), "Mage: Intellect, spell damage")
local holy, shadow = C.BestStats("PRIEST", { 11, 40, 0 }), C.BestStats("PRIEST", { 11, 0, 40 })
check(has(holy, "heal", "int", "spi") and not holy.sp, "Holy priest: healing, Intellect, Spirit")
check(has(shadow, "sp") and not shadow.heal, "Shadow priest: spell damage")
check(has(C.BestStats("DRUID", { 0, 41, 10 }), "agi", "str", "sta"), "Feral druid: Agility, Strength, Stamina")
check(has(C.BestStats("DRUID", { 41, 0, 10 }), "sp"), "Balance druid: spell damage")
check(has(C.BestStats("DRUID", { 10, 0, 41 }), "heal"), "Restoration druid: healing")
local young = C.BestStats("DRUID", { 0, 0, 0 })
check(has(young, "sp"), "no talent points yet: the class's first tree")
check(next((C.BestStats("NOTACLASS", { 0, 0, 0 }))) ~= nil, "an unknown class still gets something")
check(has(C.MyBest(), "agi", "rap"), "MyBest reads the player's class and talent points")

-- The list and its order.
local list = C.List(f { stats = { agi = true }, types = { e = true }, usable = true }, "stat")
check(#list > 2, "some Agility elixirs (" .. #list .. ")")
local function amt(id) for _, e in ipairs(C.ITEMS[id].fx) do if e[1] == "agi" then return e[2] or 0 end end return 0 end
local sorted = true
for i = 2, #list do if amt(list[i - 1]) < amt(list[i]) then sorted = false end end
check(sorted, "biggest Agility first")
local byName = C.List(f { types = { f = true }, usable = false }, "name")
check(#byName > 1 and C.ITEMS[byName[1]].n <= C.ITEMS[byName[2]].n, "sorted by name")
local byLevel = C.List(f { types = { d = true }, usable = false }, "level")
check(C.ITEMS[byLevel[1]].l >= C.ITEMS[byLevel[#byLevel]].l, "sorted by level, highest first")

-- An item the game hasn't loaded yet still lists, from the built-in name.
GetItemInfo = function() return nil end
check(#C.List(f { text = "mongoose", usable = false }, "name") == 1, "an item the game hasn't loaded still shows")

-- Amounts from the game's own tooltip (WoW Forever changed some foods).
TIPS = {}
local tip = _G.MilkSuite_ConsumablesTip
check(tip ~= nil, "a hidden tooltip for reading items")
if tip then
    local shown = {}
    tip.SetHyperlink = function(self, link) shown = TIPS[tonumber(link:match("item:(%d+)"))] or {} end
    tip.ClearLines = function() shown = {} end
    tip.NumLines = function() return #shown end
    for i = 1, 8 do
        local fs = {}
        fs.GetText = function() return shown[i] end
        _G["MilkSuite_ConsumablesTipTextLeft" .. i] = fs
    end
end
TIPS[13452] = { "Elixir of the Mongoose", "Requires Level 46", "Use: Increases Agility by 25 and chance to get a critical hit by 2% for 1 hour." }
TIPS[20452] = { "Smoked Desert Dumplings", "Use: Restores 2148 health over 30 sec. If you spend at least 10 seconds eating you will become well fed and gain 20 Strength for 15 min." }
check(C.Effect(13452):find("Increases Agility by 25", 1, true), "what it gives comes from the tooltip's Use: line")
check(C.Amount(13452, "agi") == 25, "Mongoose: 25 Agility")
check(C.Amount(20452, "str") == 20, "Dumplings: the game's own 20 Strength, not the built-in placeholder")
check(C.Effect(9187):find("Agility", 1, true) ~= nil, "no tooltip yet: built from the list (" .. tostring(C.Effect(9187)) .. ")")
check(C.Amount(9187, "agi") == 25, "and the list's amount")
TIPS[9187] = { "Elixir of Greater Agility", "Use: Increases Agility by 30 for 1 hour." }
check(C.Amount(9187, "agi") == 30, "once the game has the item, its tooltip wins")
TIPS[13452] = { "Elixir of the Mongoose", "Use: changed" }
check(C.Effect(13452):find("by 25", 1, true), "a read tooltip is remembered (no rereading every row)")
TIPS[999002] = { "Thing", "Use: Increases your ranged attack power by 50 and attack power by 30 for 1 hour." }
C.ITEMS[999002] = { n = "Thing", t = "e", l = 1, fx = { { "rap", 50 }, { "ap", 30 } } }
check(C.Amount(999002, "ap") == 30 and C.Amount(999002, "rap") == 50, "attack power and ranged attack power told apart")
local agiFood = C.List(f { stats = { str = true }, text = "smoked desert", usable = false }, "stat")
check(agiFood[1] == 20452, "a scaled food sorts by its tooltip amount")

-- The window.
C.db.filter.stats, C.db.filter.types, C.db.filter.text, C.db.filter.best, C.db.filter.usable = {}, {}, "", false, true
check(not (_G.MilkSuite_ConsumablesWindow and _G.MilkSuite_ConsumablesWindow:IsShown()), "the window starts closed")
C.Toggle()
local win = _G.MilkSuite_ConsumablesWindow
check(win and win:IsShown(), "/consumables opens it")
local L = win and win.list
check(L and L.rows and #L.rows >= 8, "it has a list of rows")
L.statButtons.agi:Click()
check(C.db.filter.stats.agi == true, "the Agility button picks Agility")
local ok = #L.ids > 0
for _, id in ipairs(L.ids) do if not C.Matches(id, f { stats = { agi = true }, usable = true }) then ok = false end end
check(ok, "only usable Agility items show (" .. #L.ids .. ")")
check(L.rows[1].name:GetText() == C.ITEMS[L.ids[1]].n and L.rows[1]:IsShown(), "row 1 shows the first item's name")
check(L.rows[1].effect:GetText() ~= "", "and what it gives")
L.typeButtons.e:Click()
local allElixirs = true
for _, id in ipairs(L.ids) do if C.ITEMS[id].t ~= "e" then allElixirs = false end end
check(allElixirs and #L.ids > 0, "the Elixir button shows only elixirs")
L.typeButtons.e:Click()
check(not C.db.filter.types.e, "clicking it again turns it off")
local rows = #L.rows
local second = L.ids[4]
L.Scroll(3)
check(#L.rows == rows and L.rows[1].id == second, "scrolling reuses the rows")
L.search:SetText("mongoose"); L.search._scripts.OnTextChanged(L.search, true)
check(#L.ids == 1 and L.ids[1] == 13452 and C.db.filter.text == "mongoose", "the search box finds Mongoose")
L.search:SetText(""); L.search._scripts.OnTextChanged(L.search, true)
L.statButtons.agi:Click()
C.db.filter.best = true; C.Refresh()
local bestOk = #L.ids > 0
for _, id in ipairs(L.ids) do if not C.Matches(id, f { stats = { agi = true, rap = true, crit = true, int = true }, usable = true }) then bestOk = false end end
check(bestOk, "Best for me shows the Hunter's stats")
L.statButtons.str:Click()
check(not C.db.filter.best and C.db.filter.stats.str, "picking a stat by hand turns Best for me off")
L.sortButton:Click()
check(C.db.sort ~= "stat", "the sort button changes the order (" .. C.db.sort .. ")")
for i = 1, 6 do if C.db.sort ~= "stat" then L.sortButton:Click() end end
check(C.db.sort == "stat", "and comes round again")
local unshown = 0
C.db.filter.stats = {}; C.db.filter.text = "mongoose"; C.Refresh()
for i = 2, #L.rows do if L.rows[i]:IsShown() then unshown = unshown + 1 end end
check(unshown == 0, "rows past the end are hidden")
C.db.filter.text = ""
C.Toggle()
check(not win:IsShown(), "and /consumables again closes it")

out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
