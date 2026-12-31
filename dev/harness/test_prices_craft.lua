-- Price Check: stack value on tooltips, and crafting profit in the profession window (the newer
-- Professions window and the older TradeSkillFrame).
-- lua5.1 test_prices_craft.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

NOW = 1767200000
time = function() return NOW end
function GetRealmName() return "Forever" end
function UnitFactionGroup() return "Horde", "Horde" end
-- hooksecurefunc that really hooks, on tables (frames' methods) and on globals.
hooksecurefunc = function(a, b, c)
    if type(a) == "table" then
        local orig = a[b]
        a[b] = function(...) local r = orig and orig(...); c(...); return r end
    else
        local orig = _G[a]
        _G[a] = function(...) local r = orig and orig(...); b(...); return r end
    end
end
NAMES = { [2318] = "Light Leather", [2319] = "Medium Leather", [4289] = "Salt", [2934] = "Ruined Leather Scraps" }
VENDOR = { [2318] = 15, [2319] = 25, [4289] = 12, [2934] = 1 }
function GetItemInfo(id)
    id = tonumber(tostring(id):match("%d+"))
    if NAMES[id] then return NAMES[id], "|Hitem:" .. id .. "|h[" .. NAMES[id] .. "]|h", 1, 1, 1, "Trade Goods", "Leather", 20, "", 1, VENDOR[id] end
end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.1)
check(#ERRORS == 0, "loads with no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
local P = _G.MilkSuite_Prices
P.Record({ [2318] = { p = 1000, lo = 900, q = 50 }, [2319] = { p = 5000, lo = 4500, q = 10 } }, NOW)

-- The sums: reagents at their AH price, the product at the AH cheapest (less the 5% cut) or a vendor.
local recipe = { out = 2319, qty = 1, reagents = { { 2318, 4 } } }
local ah = P.CraftSums(recipe, "ah")
check(ah.cost == 4000 and ah.sale == 4275 and ah.profit == 275, "AH: 4 Light Leather 40s, sells 45s less 5% = 42s 75c, profit 2s 75c: "
    .. tostring(ah.cost) .. " " .. tostring(ah.sale) .. " " .. tostring(ah.profit))
local v = P.CraftSums(recipe, "vendor")
check(v.sale == 25 and v.profit == 25 - 4000, "vendor: sells for 25c, a loss")
local part = P.CraftSums({ out = 2319, qty = 1, reagents = { { 2318, 4 }, { 2934, 1 } } }, "ah")
check(part.missing == 1 and part.profit == nil, "a reagent with no AH price: no profit claimed, says one is missing")
P.db.craft = nil
check(P.CraftSell() == "ah", "sells at the AH cheapest unless chosen otherwise")

-- The newer Professions window.
ProfessionsFrame = CreateFrame("Frame", "ProfessionsFrame", UIParent)
ProfessionsFrame.CraftingPage = CreateFrame("Frame", nil, ProfessionsFrame)
local form = CreateFrame("Frame", nil, ProfessionsFrame.CraftingPage)
ProfessionsFrame.CraftingPage.SchematicForm = form
form.OutputText = form:CreateFontString(nil, "OVERLAY", "GameFontNormal")
function form:Init(recipeInfo) self.recipeInfo = recipeInfo end
function form:GetRecipeInfo() return self.recipeInfo end
C_TradeSkillUI = { GetRecipeSchematic = function(id)
    if id == 7 then return { outputItemID = 2319, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = { { reagents = { { itemID = 2318 } }, quantityRequired = 4 } } } end
end }
Fire("ADDON_LOADED", "Blizzard_Professions"); Fire("TRADE_SKILL_SHOW")
form:Init({ recipeID = 7, name = "Medium Leather" })
local box, profit = _G.MilkSuite_PricesCraft, _G.MilkSuite_PricesCraftProfit
check(box and box:IsShown() and profit and profit:IsShown(), "the working-out box and the profit next to the item show")
local work = box.text:GetText() or ""
check(work:find("4 Light Leather", 1, true) and work:find("Reagents", 1, true) and work:find("Sells for", 1, true) and work:find("Profit +", 1, true) and not work:find("Profit: Profit", 1, true),
    "the working-out: each reagent, the total, what it sells for, the profit: " .. work)
check(profit:GetText():find("+", 1, true) and profit:GetText():find("Profit", 1, true), "a profit, next to the item: " .. profit:GetText())
check(_G.MilkSuite_PricesCraftVendor and _G.MilkSuite_PricesCraftAH and _G.MilkSuite_PricesCraftAH:GetChecked() and not _G.MilkSuite_PricesCraftVendor:GetChecked(),
    "two boxes: AH cheapest ticked, Vendor price not")
_G.MilkSuite_PricesCraftVendor:Click()
check(P.CraftSell() == "vendor" and not _G.MilkSuite_PricesCraftAH:GetChecked() and _G.MilkSuite_PricesCraftVendor:GetChecked(), "ticking Vendor price unticks AH cheapest")
check(profit:GetText():find("Loss", 1, true), "and at the vendor price it's a loss: " .. profit:GetText())
_G.MilkSuite_PricesCraftAH:Click()
form:Init({ recipeID = 99 })   -- a recipe the game can't describe: nothing claimed
check(not profit:IsShown() and not box:IsShown(), "a recipe it can't read: shows nothing")

-- The older trade skill window.
ProfessionsFrame = nil
TradeSkillFrame = CreateFrame("Frame", "TradeSkillFrame", UIParent)
TradeSkillSkillName = TradeSkillFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
SELECTED = 3
function GetTradeSkillSelectionIndex() return SELECTED end
function GetTradeSkillItemLink(i) if i == 3 then return "|Hitem:2319|h[Medium Leather]|h" end end
function GetTradeSkillNumReagents(i) return i == 3 and 1 or 0 end
function GetTradeSkillReagentItemLink(i, j) return "|Hitem:2318|h[Light Leather]|h" end
function GetTradeSkillReagentInfo(i, j) return "Light Leather", 1, 4, 2 end
function GetTradeSkillNumMade(i) return 1, 1 end
function TradeSkillFrame_SetSelection(i) SELECTED = i end
Fire("ADDON_LOADED", "Blizzard_TradeSkillUI"); Fire("TRADE_SKILL_SHOW")
TradeSkillFrame_SetSelection(3)
local box2 = _G.MilkSuite_PricesCraftOld
check(box2 and box2:IsShown() and (box2.text:GetText() or ""):find("4 Light Leather", 1, true), "the older window gets the working-out too")
check(_G.MilkSuite_PricesCraftOldProfit and _G.MilkSuite_PricesCraftOldProfit:GetText():find("Profit", 1, true), "and the profit next to the item")

-- /prices craft: what it found, to send when nothing shows.
CHAT = {}
SlashCmdList.MILKSUITE_PRICES("craft")
local said = table.concat(CHAT, "\n")
check(said:find("ProfessionsFrame", 1, true) and said:find("TradeSkillFrame", 1, true) and said:find("Last recipe", 1, true), "/prices craft reports what it found: " .. said)

-- Stacks on tooltips: one, then the stack.
local function Tip(id, count)
    local tip = { added = {} }
    function tip:AddDoubleLine(l, r) self.added[#self.added + 1] = l .. " | " .. r end
    function tip:GetName() return nil end
    function tip:GetOwner() return { count = count } end
    function tip:Show() end
    P.AddToTooltip(tip, id)
    return table.concat(tip.added, "\n")
end
local one = Tip(2318, 1)
check(not one:find("Stack", 1, true), "a single item: no stack line")
local stack = Tip(2318, 20)
check(stack:find("Stack of 20 | 2|TInterface\\MoneyFrame\\UI-GoldIcon", 1, true), "a stack of 20: its AH value under the price for one: " .. stack)
check(stack:find("Vendor | 15|T", 1, true) and stack:find("each, 3|T", 1, true), "and the vendor price each and for the stack: " .. stack)

check(#ERRORS == 0, "no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
