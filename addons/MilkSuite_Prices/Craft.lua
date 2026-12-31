-- Price Check: is it worth crafting? In the profession window, the profit next to the crafted item,
-- and the working-out under it: each reagent at its AH price, the total, what the item sells for (the AH
-- cheapest less the 5% cut, or a vendor: two boxes to choose), and the profit or loss.
-- Works with the newer Professions window (C_TradeSkillUI) and the older TradeSkillFrame.
local _, P = ...
local Suite = MilkSuite

function P.CraftSell() return (P.db and type(P.db.craft) == "table" and P.db.craft.sell) or "ah" end
function P.SetCraftSell(mode)
    P.db.craft = type(P.db.craft) == "table" and P.db.craft or {}
    P.db.craft.sell = (mode == "vendor") and "vendor" or nil
end

local function Vendor(id)
    local info = GetItemInfo or (C_Item and C_Item.GetItemInfo)
    return tonumber(info and select(11, info(id))) or 0
end
local function Name(id)
    local info = GetItemInfo or (C_Item and C_Item.GetItemInfo)
    return (info and info(id)) or ("item " .. tostring(id))
end

-- recipe = { out = itemID or nil, qty = how many one craft makes, reagents = { { itemID, count }, ... } }
-- Returns { cost, sale, profit, missing, lines = { text... } }; profit is nil when something has no price.
function P.CraftSums(recipe, mode)
    mode = mode or P.CraftSell()
    local r = { cost = 0, missing = 0, lines = {} }
    for _, g in ipairs(recipe.reagents or {}) do
        local id, n = g[1], g[2] or 1
        local each = P.MainPrice(id)
        if each then
            r.cost = r.cost + each * n
            r.lines[#r.lines + 1] = n .. " " .. Name(id) .. " at " .. P.Money(each) .. " = " .. P.Money(each * n)
        else
            r.missing = r.missing + 1
            r.lines[#r.lines + 1] = n .. " " .. Name(id) .. ": no AH price yet"
        end
    end
    local qty = recipe.qty or 1
    if recipe.out then
        if mode == "vendor" then
            local v = Vendor(recipe.out)
            if v > 0 then r.sale = v * qty end
            r.saleText = r.sale and (P.Money(r.sale) .. " at a vendor") or "can't be sold to a vendor"
        else
            local last = P.Seen(recipe.out) == "listed" and P.Latest(recipe.out)
            if last then
                r.sale = math.floor(last.lo * qty * (1 - P.CUT) + 0.5)
                r.saleText = P.Money(r.sale) .. " (AH cheapest " .. P.Money(last.lo * qty) .. " less the 5% cut)"
            else
                r.saleText = "not on the AH at the last scan"
            end
        end
    end
    if r.sale and r.missing == 0 then r.profit = r.sale - r.cost end
    return r
end

local function ProfitText(r)
    if not r.profit then return "|cff999999Profit: ?|r" end
    if r.profit >= 0 then return "|cff40ff40Profit +" .. P.Money(r.profit) .. "|r" end
    return "|cffff5050Loss -" .. P.Money(-r.profit) .. "|r"
end

local function WorkText(recipe, r)
    local L = { "|cffffd100Reagents|r" }
    for _, l in ipairs(r.lines) do L[#L + 1] = "  " .. l end
    L[#L + 1] = "Reagents: " .. (r.missing > 0 and (P.Money(r.cost) .. " + " .. r.missing .. " unpriced") or P.Money(r.cost))
    L[#L + 1] = "Sells for: " .. (r.saleText or "nothing (it makes no item)")
    L[#L + 1] = ProfitText(r)
    return table.concat(L, "\n")
end

-- One box (working-out + two choices) and one profit line per window kind.
local ui = {}
local function Tick(box, which)
    local b = box[which]
    if b and b.SetChecked then b:SetChecked(P.CraftSell() == which) end
end
local function MakeChoice(box, name, label, mode, x)
    local ok, b = pcall(CreateFrame, "CheckButton", name, box, "UICheckButtonTemplate")
    if not ok or not b then b = CreateFrame("CheckButton", name, box) end
    b:SetSize(22, 22)
    b:SetPoint("BOTTOMLEFT", x, 4)
    local fs = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", b, "RIGHT", 2, 0)
    fs:SetText(label)
    b:SetScript("OnClick", function()
        P.SetCraftSell(mode)
        if P.CraftRefresh then P.CraftRefresh() end
    end)
    box[mode] = b
end

local function Build(kind, parent, nameAt)
    if ui[kind] then return ui[kind] end
    local pre = kind == "new" and "MilkSuite_PricesCraft" or "MilkSuite_PricesCraftOld"
    local box = CreateFrame("Frame", pre, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetSize(340, 130)
    if kind == "new" then box:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 16, 36)
    else box:SetPoint("TOPLEFT", parent, "TOPRIGHT", 2, -60) end
    if box.SetBackdrop then
        pcall(box.SetBackdrop, box, { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        pcall(box.SetBackdropColor, box, 0, 0, 0, 0.75)
    end
    box.text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.text:SetPoint("TOPLEFT", 8, -8)
    box.text:SetWidth(324)
    if box.text.SetJustifyH then box.text:SetJustifyH("LEFT") end
    MakeChoice(box, pre .. "AH", "AH cheapest", "ah", 8)
    MakeChoice(box, pre .. "Vendor", "Vendor price", "vendor", 140)
    box:Hide()
    local profit = parent:CreateFontString(pre .. "Profit", "OVERLAY", "GameFontNormal")
    if nameAt then profit:SetPoint("LEFT", nameAt, "RIGHT", 12, 0) else profit:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -40, -20) end
    _G[pre .. "Profit"] = profit
    profit:Hide()
    ui[kind] = { box = box, profit = profit }
    return ui[kind]
end

local function Show(kind, recipe)
    local u = ui[kind]
    if not u then return end
    if not recipe or not recipe.reagents or #recipe.reagents == 0 then u.box:Hide(); u.profit:Hide(); return end
    local r = P.CraftSums(recipe)
    u.box.text:SetText(WorkText(recipe, r))
    Tick(u.box, "ah"); Tick(u.box, "vendor")
    u.box:Show()
    u.profit:SetText(ProfitText(r))
    u.profit:Show()
end

-- Reading the recipe on screen.
P.craftDiag = { last = "none yet" }
function P.ReadNewRecipe(recipeID)
    local T = C_TradeSkillUI
    if not (recipeID and T and T.GetRecipeSchematic) then return nil end
    local ok, s = pcall(T.GetRecipeSchematic, recipeID, false)
    if not ok or type(s) ~= "table" then return nil end
    local recipe = { out = s.outputItemID, qty = s.quantityMin or 1, reagents = {} }
    for _, slot in ipairs(s.reagentSlotSchematics or {}) do
        local g = slot.reagents and slot.reagents[1]
        -- Optional and finishing reagents don't count, only the ones every craft needs.
        local basic = slot.reagentType == nil or (Enum and Enum.CraftingReagentType and slot.reagentType == Enum.CraftingReagentType.Basic) or slot.reagentType == 1
        if g and g.itemID and basic then recipe.reagents[#recipe.reagents + 1] = { g.itemID, slot.quantityRequired or 1 } end
    end
    return recipe
end
local function IDFrom(link) return link and tonumber(tostring(link):match("item:(%d+)")) end
function P.ReadOldRecipe(i)
    if not (i and GetTradeSkillNumReagents) then return nil end
    local recipe = { out = GetTradeSkillItemLink and IDFrom(GetTradeSkillItemLink(i)), qty = 1, reagents = {} }
    if GetTradeSkillNumMade then recipe.qty = tonumber((GetTradeSkillNumMade(i))) or 1 end
    for j = 1, GetTradeSkillNumReagents(i) or 0 do
        local id = GetTradeSkillReagentItemLink and IDFrom(GetTradeSkillReagentItemLink(i, j))
        local n = GetTradeSkillReagentInfo and select(3, GetTradeSkillReagentInfo(i, j))
        if id then recipe.reagents[#recipe.reagents + 1] = { id, tonumber(n) or 1 } end
    end
    return recipe
end

local current = {}
local function Describe(kind, key, recipe)
    P.craftDiag.last = kind .. " window, " .. tostring(key) .. ": " .. (recipe and (#recipe.reagents .. " reagents, makes " .. tostring(recipe.out)) or "couldn't read it")
end
local function RefreshNew(recipeID)
    current.new = recipeID
    local recipe = P.ReadNewRecipe(recipeID)
    Describe("new", recipeID, recipe)
    Show("new", recipe)
end
local function RefreshOld(i)
    current.old = i
    local recipe = P.ReadOldRecipe(i)
    Describe("old", i, recipe)
    Show("old", recipe)
end
function P.CraftRefresh()
    if current.new then pcall(RefreshNew, current.new) end
    if current.old then pcall(RefreshOld, current.old) end
end

local hooked = {}
function P.CraftSetup()
    local form = ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
    if form and not hooked.new and form.Init then
        hooked.new = true
        Build("new", form, form.OutputText)
        hooksecurefunc(form, "Init", function(_, info) pcall(RefreshNew, info and info.recipeID) end)
    end
    if TradeSkillFrame and not hooked.old and TradeSkillFrame_SetSelection then
        hooked.old = true
        Build("old", TradeSkillFrame, TradeSkillSkillName)
        hooksecurefunc("TradeSkillFrame_SetSelection", function(i) pcall(RefreshOld, i) end)
    end
end

function P.CraftReport()
    local form = ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
    local L = {
        "Price Check " .. tostring(Suite.VERSION) .. " in the profession window:",
        "ProfessionsFrame: " .. (ProfessionsFrame and "yes" or "no") .. ", its recipe form: " .. (form and "yes" or "no") .. (hooked.new and " (watched)" or ""),
        "TradeSkillFrame: " .. (TradeSkillFrame and "yes" or "no") .. (hooked.old and " (watched)" or ""),
        "Recipe reading: " .. ((C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic) and "newer" or "") .. ((GetTradeSkillReagentInfo and " older") or ""),
        "Last recipe: " .. P.craftDiag.last,
    }
    for _, l in ipairs(L) do Suite:Print(l) end
    return L
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 ~= "Blizzard_Professions" and arg1 ~= "Blizzard_TradeSkillUI" then return end
    local ok, err = pcall(P.CraftSetup)
    if not ok then P.diagErrors[#P.diagErrors + 1] = tostring(err) end
    if event == "TRADE_SKILL_LIST_UPDATE" or event == "TRADE_SKILL_SHOW" then
        if TradeSkillFrame and GetTradeSkillSelectionIndex and hooked.old then pcall(RefreshOld, GetTradeSkillSelectionIndex()) end
    end
end)
