-- Whatsit4: whole recipes from profession windows and recipe items, the
-- Discovered list, and the recipe tooltip when pointing at a row of the panel.
-- lua5.1 test_whatsitrecipes.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
UnitName = function() return "Milkman" end
local TIPCB
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) TIPCB = fn end }
Enum = Enum or {}; Enum.TooltipDataType = { Item = 0 }
SHIFT = true
IsShiftKeyDown = function() return SHIFT end
local NAMES = { [6371] = "Fire Oil", [4402] = "Small Flame Sac", [6049] = "Fire Protection Potion",
  [6662] = "Elixir of Giant Growth", [9990001] = "Test Draught", [9990002] = "Glowcap Dust", [9990003] = "Test Tonic" }
local function link(id) return "|cffffffff|Hitem:" .. id .. "::|h[" .. (NAMES[id] or ("Item" .. id)) .. "]|h|r" end
GetItemInfo = function(x)
  local id = tonumber(x)
  if not id then for k, v in pairs(NAMES) do if v == x then id = k end end end
  if not id then return nil end
  return NAMES[id] or ("Item" .. id), link(id), 1
end
BAGS = { [6371] = 3, [4402] = 0 }
GetItemCount = function(id) return BAGS[id] or 0 end
LINKED = {}
ChatEdit_InsertLink = function(l) LINKED[#LINKED + 1] = l; return true end
-- GameTooltip that records what's added; showing an item runs Whatsit's tooltip hook like the game does
local TT = {}
GameTooltip.SetOwner = function() TT = {} end
GameTooltip.AddLine = function(_, t) TT[#TT + 1] = t end
GameTooltip.AddDoubleLine = function(_, a, b) TT[#TT + 1] = a .. " " .. b end
GameTooltip.SetItemByID = function(self, id) TT[#TT + 1] = "ITEM " .. id; if TIPCB then TIPCB(self, { id = id }) end end
GameTooltip.NumLines = function() return 0 end
local function tipHas(pat) for _, l in ipairs(TT) do if tostring(l):find(pat) then return true end end end

local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.6)
local ns = Suite.modules.whatsit
local db = MilkSuite_WhatsitDB
check(type(db.recipes) == "table" and db.settings.learnItems == true, "new: recipes table and 'learn from recipe items' on")

-- 1. Shift over Fire Oil: the panel lists what uses it
TIPCB({ AddLine = function() end, Show = function() end }, { id = 6371 })
local panel = MilkSuite_WhatsitList
check(panel:IsShown() and panel.title:GetText() == "Fire Oil", "Shift over Fire Oil opens its recipe panel")
local function rowFor(id)
  for _, f in ipairs(AllFrames()) do
    if f._parent == panel and f._scripts.OnEnter and f:IsShown() and f.text and tostring(f.text:GetText()):find(NAMES[id], 1, true) then return f end
  end
end
local row = rowFor(6049)
check(row ~= nil, "Fire Protection Potion is in the list")

-- 2. point at it: the potion's tooltip and its whole recipe, list unchanged
row._scripts.OnEnter(row)
check(tipHas("^ITEM 6049$"), "pointing at the row shows the potion's own tooltip")
check(tipHas("Fire Oil") and tipHas("Small Flame Sac"), "...and its reagents")
check(tipHas("you have 3"), "...with how many you have")
if ns.Community and ns.Community.recipes and ns.Community.recipes[6049] then
  check(not tipHas("Amounts show once"), "shared recipe: amounts come from the shared list")
else
  check(tipHas("Amounts show once"), "built-in recipes say the amounts come from a profession window")
end
check(not tipHas("Used in recipes"), "no 'used in' lines on the recipe tooltip")
check(panel.title:GetText() == "Fire Oil", "the panel still shows Fire Oil's list")
row._scripts.OnClick(row, "LeftButton")
check(#LINKED == 1 and LINKED[1]:find("Fire Protection Potion"), "shift-click links the potion in chat")

-- 3. a profession window (classic API): saves whole recipes with amounts
local RECIPES = {
  { 6049, "Fire Protection Potion", { { 6371, 1 }, { 4402, 1 } } },
  { 9990001, "Test Draught", { { 6371, 2 }, { 9990002, 3 } } },
}
GetTradeSkillLine = function() return "Alchemy", 150, 300 end
GetNumTradeSkills = function() return #RECIPES end
GetTradeSkillInfo = function(i) return RECIPES[i][2], "easy" end
GetTradeSkillItemLink = function(i) return link(RECIPES[i][1]) end
GetTradeSkillNumReagents = function(i) return #RECIPES[i][3] end
GetTradeSkillReagentItemLink = function(i, j) return link(RECIPES[i][3][j][1]) end
GetTradeSkillReagentInfo = function(i, j) local r = RECIPES[i][3][j]; return NAMES[r[1]], "tex", r[2], 0 end
GetTradeSkillNumMade = function() return 1, 1 end
Fire("TRADE_SKILL_SHOW"); RunTimers()
local p = db.recipes[6049]
check(p and p.p == "Alchemy" and p.r[1][2] == 1 and p.src == "window" and not p.d, "Fire Protection Potion saved with amounts, not 'discovered' (built in)")
local d = db.recipes[9990001]
check(d and d.d and d.r[1][1] == 6371 and d.r[1][2] == 2 and d.r[2][2] == 3, "Test Draught saved and marked discovered (2x Fire Oil, 3x Glowcap Dust)")
check(db.reagents[9990002] and db.reagents[9990002][9990001], "its new reagent now lists it too")
row._scripts.OnEnter(row)
check(tipHas("^  |T.-|t 1x Fire Oil") and tipHas("Recipe: Alchemy") and not tipHas("Amounts show once"), "the potion's tooltip now has amounts and the profession")
check(tipHas("You know this recipe"), "...and says you know it")

-- 4. a recipe item's tooltip teaches a recipe
local LINES = { "Recipe: Test Tonic", "Requires Alchemy (175)", "Use: Teaches you how to make a Test Tonic.", " ",
  "Test Tonic", "Requires Level 20", "Requires Fire Oil, Glowcap Dust (2)" }
local RT = { GetName = function() return "RecipeTip" end, NumLines = function() return #LINES end,
  AddLine = function() end, Show = function() end }
for i, l in ipairs(LINES) do _G["RecipeTipTextLeft" .. i] = { GetText = function() return l end } end
SHIFT = false
TIPCB(RT, { id = 777001 })
local t = db.recipes[9990003]
check(t and t.p == "Alchemy" and t.s == 175 and t.src == "item" and t.d, "recipe item: Test Tonic learned (Alchemy 175), marked discovered")
check(t and t.r[1][1] == 6371 and t.r[1][2] == 1 and t.r[2][1] == 9990002 and t.r[2][2] == 2, "...with 1x Fire Oil and 2x Glowcap Dust")
-- an item copy never replaces a profession window's copy
LINES[7] = "Requires Fire Oil (5)"; LINES[1] = "Recipe: Test Draught"
TIPCB(RT, { id = 777002 })
check(db.recipes[9990001].r[1][2] == 2 and #db.recipes[9990001].r == 2, "a recipe item doesn't overwrite what a profession window saved")
-- a reagent Whatsit can't name: nothing saved
LINES[1] = "Recipe: Elixir of Giant Growth"; LINES[7] = "Requires Mystery Moss (2)"
TIPCB(RT, { id = 777003 })
check(db.recipes[6662] == nil, "unknown reagent name: not saved (tries again later)")
db.settings.learnItems = false; LINES[7] = "Requires Fire Oil"
TIPCB(RT, { id = 777004 })
check(db.recipes[6662] == nil, "'learn from recipe items' off: nothing learned")
db.settings.learnItems = true
SHIFT = true

-- 5. Discovered list
Suite:Open("whatsit"); Tick(0.6)
local discBtn; for _, f in ipairs(AllFrames()) do if f._text == "Discovered recipes" then discBtn = f end end
check(discBtn ~= nil, "Whatsit tab has a Discovered recipes button")
discBtn._scripts.OnClick(discBtn)
check(panel.title:GetText() == "Discovered recipes" and #ns.DiscoveredList() == 2, "Discovered list: Test Draught and Test Tonic")
local drow = rowFor(9990001)
check(drow ~= nil, "Test Draught is a row in it")
drow._scripts.OnEnter(drow)
check(tipHas("^  |T.-|t 2x Fire Oil") and tipHas("3x Glowcap Dust"), "pointing at a discovered recipe shows it whole")

-- 5b. names the game hasn't loaded come from Finder's list
MilkSuite_FinderDB.names[8888] = "Mystery Widget"
check(ns.NameToID("Mystery Widget") == 8888 and ns.NameToID("mystery widget") == 8888, "Whatsit4 finds an item by name from Finder's list")
check(ns.NameToID("No Such Thing") == nil, "and nothing for a name nobody knows")

-- 6. saved-data safeguard counts whole recipes
local n = Suite:CountData("MilkSuite_WhatsitDB")
check(n and n >= 3, "the saved-data count includes saved recipes (" .. tostring(n) .. ")")
check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
for k, v in pairs(Suite.errors or {}) do out("  suite error " .. k .. " = " .. v) end
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
