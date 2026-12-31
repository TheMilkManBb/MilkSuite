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
-- The game may not have loaded an item's name yet; it sends GET_ITEM_INFO_RECEIVED when it has.
P.craftWaiting = false
local function Name(id)
    local info = GetItemInfo or (C_Item and C_Item.GetItemInfo)
    local n = (info and info(id)) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
    if n then return n end
    P.craftWaiting = true
    return "(loading name)"
end

-- recipe = { out = itemID or nil, qty = how many one craft makes, reagents = { { itemID, count }, ... } }
-- Returns { cost, sale, profit, missing, lines = { text... } }; profit is nil when something has no price.
function P.CraftSums(recipe, mode)
    mode = mode or P.CraftSell()
    local r = { cost = 0, missing = 0, lines = {}, rows = {} }
    for _, g in ipairs(recipe.reagents or {}) do
        local id, n = g[1], g[2] or 1
        local each = P.MainPrice(id)
        if each then
            r.cost = r.cost + each * n
            local nm = Name(id)
            r.lines[#r.lines + 1] = n .. " " .. nm .. " at " .. P.Money(each) .. " = " .. P.Money(each * n)
            r.rows[#r.rows + 1] = { n .. " x " .. nm, P.Money(each * n), sub = n > 1 and (P.Money(each) .. " each") or nil }
        else
            r.missing = r.missing + 1
            local nm = Name(id)
            r.lines[#r.lines + 1] = n .. " " .. nm .. ": no AH price yet"
            r.rows[#r.rows + 1] = { n .. " x " .. nm, "|cff999999no AH price yet|r" }
        end
    end
    local qty = recipe.qty or 1
    if recipe.out then
        if mode == "vendor" then
            local v = Vendor(recipe.out)
            if v > 0 then r.sale = v * qty end
            r.saleText = r.sale and (P.Money(r.sale) .. " at a vendor") or "can't be sold to a vendor"
            r.saleLabel, r.saleValue = "Sells to a vendor for", r.sale and P.Money(r.sale) or "|cff999999can't be sold|r"
        else
            local last = P.Seen(recipe.out) == "listed" and P.Latest(recipe.out)
            if last then
                r.sale = math.floor(last.lo * qty * (1 - P.CUT) + 0.5)
                r.saleText = P.Money(r.sale) .. " (AH cheapest " .. P.Money(last.lo * qty) .. " less the 5% cut)"
                r.saleLabel, r.saleValue = "Sells on the AH for (after 5% cut)", P.Money(r.sale)
            else
                r.saleText = "not on the AH at the last scan"
                r.saleLabel, r.saleValue = "Sells on the AH for", "|cff999999not seen at last scan|r"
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

local function ProfitValue(r)
    if not r.profit then return "|cff999999?|r" end
    if r.profit >= 0 then return "|cff40ff40+" .. P.Money(r.profit) .. "|r" end
    return "|cffff5050-" .. P.Money(-r.profit) .. "|r"
end

-- The rows the box shows: { left words, right money, kind }.
local function Rows(r)
    local out = { { "|cffffd100Reagents|r", "", "head" } }
    for _, row in ipairs(r.rows) do out[#out + 1] = { "   " .. row[1], (row.sub and ("|cff999999" .. row.sub .. "|r    ") or "") .. row[2] } end
    out[#out + 1] = { "Reagents cost", r.missing > 0 and (P.Money(r.cost) .. " |cff999999+ " .. r.missing .. " unpriced|r") or P.Money(r.cost), "line" }
    out[#out + 1] = { r.saleLabel or "Sells for", r.saleValue or "|cff999999makes no item|r" }
    local word = not r.profit and "Profit" or (r.profit >= 0 and "|cff40ff40Profit|r" or "|cffff5050Loss|r")
    out[#out + 1] = { word, ProfitValue(r), "big" }
    return out
end

local ROW_H, PAD = 17, 10
local function SetRows(box, list)
    box.rows = box.rows or {}
    local y = -PAD
    for i, row in ipairs(list) do
        local r = box.rows[i]
        if not r then
            r = { left = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), right = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight") }
            if r.left.SetJustifyH then r.left:SetJustifyH("LEFT"); r.right:SetJustifyH("RIGHT") end
            r.rule = box:CreateTexture(nil, "ARTWORK")
            if r.rule.SetColorTexture then r.rule:SetColorTexture(1, 0.82, 0, 0.35) end
            r.rule:SetHeight(1)
            box.rows[i] = r
        end
        local big = row[3] == "big"
        if row[3] == "line" then   -- a thin line above the totals
            r.rule:ClearAllPoints()
            r.rule:SetPoint("TOPLEFT", box, "TOPLEFT", PAD, y + 2)
            r.rule:SetPoint("TOPRIGHT", box, "TOPRIGHT", -PAD, y + 2)
            r.rule:Show()
            y = y - 4
        else r.rule:Hide() end
        local font = big and "GameFontNormal" or (row[3] == "head" and "GameFontNormalSmall" or "GameFontHighlightSmall")
        if r.left.SetFontObject and _G[font] then r.left:SetFontObject(_G[font]); r.right:SetFontObject(_G[font]) end
        r.left:ClearAllPoints(); r.right:ClearAllPoints()
        r.left:SetPoint("TOPLEFT", box, "TOPLEFT", PAD, y)
        r.right:SetPoint("TOPRIGHT", box, "TOPRIGHT", -PAD, y)
        r.left:SetText(row[1]); r.right:SetText(row[2])
        r.left:Show(); r.right:Show()
        y = y - (big and ROW_H + 3 or ROW_H)
    end
    for i = #list + 1, #box.rows do box.rows[i].left:Hide(); box.rows[i].right:Hide(); box.rows[i].rule:Hide() end
    box.shown = #list
    box:SetHeight(-y + PAD + 30)   -- room for the two boxes at the bottom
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
    b:SetSize(20, 20)
    b:SetPoint("BOTTOMLEFT", x, 6)
    local fs = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", b, "RIGHT", 4, 0)
    fs:SetText(label)
    b:SetScript("OnClick", function()
        P.SetCraftSell(mode)
        if P.CraftRefresh then P.CraftRefresh() end
    end)
    box[mode] = b
end

local function AllText(box)
    local L = {}
    for i = 1, box.shown or 0 do
        local r = box.rows[i]
        L[#L + 1] = (r.left:GetText() or "") .. "  " .. (r.right:GetText() or "")
    end
    return table.concat(L, "\n")
end

local function Build(kind, parent, nameAt)
    if ui[kind] then return ui[kind] end
    local pre = kind == "new" and "MilkSuite_PricesCraft" or "MilkSuite_PricesCraftOld"
    local box = CreateFrame("Frame", pre, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    -- as wide as the panel it sits in (less a margin), so the money on the right is never cut off
    box:SetHeight(200)
    if kind == "new" then
        box:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 12, 36)
        box:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 36)
    else box:SetWidth(320); box:SetPoint("TOPLEFT", parent, "TOPRIGHT", 2, -60) end
    if box.SetBackdrop then
        pcall(box.SetBackdrop, box, { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        pcall(box.SetBackdropColor, box, 0.03, 0.03, 0.05, 0.88)
        pcall(box.SetBackdropBorderColor, box, 0.6, 0.5, 0.25, 1)
    end
    box.AllText = AllText
    MakeChoice(box, pre .. "AH", "AH cheapest", "ah", 10)
    MakeChoice(box, pre .. "Vendor", "Vendor price", "vendor", 170)
    box:Hide()
    -- the profit, under the crafted item's name
    local profit = parent:CreateFontString(pre .. "Profit", "OVERLAY", "GameFontNormal")
    if nameAt then profit:SetPoint("TOPLEFT", nameAt, "BOTTOMLEFT", 0, -6)
    else profit:SetPoint("TOPLEFT", parent, "TOPLEFT", 90, -50) end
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
    SetRows(u.box, Rows(r))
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
local hooked = {}
-- A Blizzard frame's child, only if it really is one (a table).
local function Kid(t, k) local v = type(t) == "table" and t[k] or nil; return type(v) == "table" and v or nil end
local function RecipeScroll() return Kid(Kid(Kid(ProfessionsFrame, "CraftingPage"), "RecipeList"), "ScrollBox") end
function P.CraftRefreshList()
    local sb = hooked.newList and RecipeScroll()
    if sb and sb.ForEachFrame then sb:ForEachFrame(function(f, data) pcall(NewListRow, nil, f, data) end) end
    if hooked.oldList then pcall(OldList) end
end
function P.CraftRefresh()
    P.CraftRefreshList()
    if current.new then pcall(RefreshNew, current.new) end
    if current.old then pcall(RefreshOld, current.old) end
end

-- For the recipe list: a coin, then the amount in that coin, green for a profit, red with a minus for a loss.
local COIN = "|TInterface\\MoneyFrame\\UI-%sIcon:0:0:2:0|t"
function P.ListProfit(c)
    local a = math.abs(c)
    local coin, n
    if a >= 10000 then coin, n = "Gold", math.floor(a / 10000)
    elseif a >= 100 then coin, n = "Silver", math.floor(a / 100)
    else coin, n = "Copper", a end
    return (c < 0 and "|cffff5050-" or "|cff40ff40") .. COIN:format(coin) .. n .. "|r"
end
local function ListLabel(row, recipe)
    local r = recipe and #recipe.reagents > 0 and P.CraftSums(recipe)
    if not (r and r.profit) then if row.msProfit then row.msProfit:Hide() end return end
    if not row.msProfit then
        row.msProfit = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.msProfit:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    end
    row.msProfit:SetText(P.ListProfit(r.profit))
    row.msProfit:Show()
end
local function NewListRow(_, frame, elementData)
    local d = elementData and elementData.GetData and elementData:GetData()
    local id = d and d.recipeInfo and d.recipeInfo.recipeID
    ListLabel(frame, id and P.ReadNewRecipe(id))
end
local function OldList()
    if not (GetTradeSkillInfo and TradeSkillFrame) then return end
    local offset = FauxScrollFrame_GetOffset and TradeSkillListScrollFrame and FauxScrollFrame_GetOffset(TradeSkillListScrollFrame) or 0
    for i = 1, TRADE_SKILLS_DISPLAYED or 8 do
        local b = _G["TradeSkillSkill" .. i]
        if b then
            local idx = (b.GetID and b:GetID() ~= 0 and b:GetID()) or (i + offset)
            local _, kind = GetTradeSkillInfo(idx)
            ListLabel(b, kind and kind ~= "header" and P.ReadOldRecipe(idx) or nil)
        end
    end
end

function P.CraftSetup()
    local form = ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
    if form and not hooked.new and form.Init then
        hooked.new = true
        Build("new", form, form.OutputText)
        hooksecurefunc(form, "Init", function(_, info) pcall(RefreshNew, info and info.recipeID) end)
    end
    local sb = RecipeScroll()
    if sb and not hooked.newList and ScrollUtil and ScrollUtil.AddAcquiredFrameCallback then
        hooked.newList = true
        ScrollUtil.AddAcquiredFrameCallback(sb, function(...) pcall(NewListRow, ...) end, P, true)
    end
    if TradeSkillFrame and not hooked.oldList and TradeSkillFrame_Update then
        hooked.oldList = true
        hooksecurefunc("TradeSkillFrame_Update", function() pcall(OldList) end)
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
for _, e in ipairs({ "ADDON_LOADED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "GET_ITEM_INFO_RECEIVED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "GET_ITEM_INFO_RECEIVED" then
        if P.craftWaiting then P.craftWaiting = false; pcall(P.CraftRefresh) end
        return
    end
    if event == "ADDON_LOADED" and arg1 ~= "Blizzard_Professions" and arg1 ~= "Blizzard_TradeSkillUI" then return end
    local ok, err = pcall(P.CraftSetup)
    if not ok then P.diagErrors[#P.diagErrors + 1] = tostring(err) end
    if event == "TRADE_SKILL_LIST_UPDATE" or event == "TRADE_SKILL_SHOW" then
        if TradeSkillFrame and GetTradeSkillSelectionIndex and hooked.old then pcall(RefreshOld, GetTradeSkillSelectionIndex()) end
    end
end)
