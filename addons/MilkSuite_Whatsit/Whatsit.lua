-- MilkSuite - Whatsit4 module
-- Hold Shift while hovering an item to see which recipes use it as a reagent.
-- Recipe data ships with the addon (Whatsit4_Data.lua, build 1.60.1.71542).
-- Opening profession windows and running /whatsit scan adds anything new and
-- marks which recipes your character knows.

local ADDON_NAME = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("whatsit", {
    title = "Whatsit4",
    icon  = "Interface\\Icons\\INV_Misc_Note_01",
})
local W = Suite.W
local WhatsitData = ns.Data   -- Whatsit_Data.lua loads first

-- Recipes players shared through GitHub (Whatsit_Community.lua) count as built in.
if WhatsitData and ns.Community and ns.Community.recipes then
    for outID, rec in pairs(ns.Community.recipes) do
        if rec.n and not WhatsitData.outputs[outID] then WhatsitData.outputs[outID] = rec.n end
        for _, rr in ipairs(rec.r or {}) do
            local list = WhatsitData.reagents[rr[1]]
            if not list then list = {}; WhatsitData.reagents[rr[1]] = list end
            local have = false
            for _, o in ipairs(list) do if o == outID then have = true break end end
            if not have then list[#list + 1] = outID end
        end
    end
end

-- This client only has C_Item.GetItemInfo. The old global is missing unless
-- some other addon puts it back, so never rely on it.
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo or function() end

-- Finder's list of item names (filled in game, and from its starter list): a name for items
-- the game hasn't loaded yet, instead of "item 12345". Empty when Finder isn't used.
local function FinderName(id)
    local f = MilkSuite_FinderDB
    return type(f) == "table" and type(f.names) == "table" and f.names[id] or nil
end
local finderIndex   -- lower-case name -> item id, made the first time it's needed
local function FinderID(name)
    local f = MilkSuite_FinderDB
    if type(f) ~= "table" or type(f.names) ~= "table" then return nil end
    if not finderIndex then
        finderIndex = {}
        for id, n in pairs(f.names) do
            local k = type(n) == "string" and n:lower()
            if k and (not finderIndex[k] or id < finderIndex[k]) then finderIndex[k] = id end
        end
    end
    return finderIndex[name:lower()]
end

-- WoW's fonts have no heart character (it shows as a pink box), so the
-- hearts are a small picture shipped in MilkSuite\Media.
local HEART = "|TInterface\\AddOns\\MilkSuite\\Media\\heart:14:14:0:0|t"

local DEFAULTS = {
    enabled       = true,   -- MilkSuite: the module's on/off switch
    requireShift  = true,   -- only show the info while Shift is held
    showNone      = false,  -- when Shift is held and nothing matches, say so
    scanOnOpen    = true,   -- scan automatically when a profession window opens
    showMinimap   = false,  -- own minimap button (MilkSuite has one; General tab turns module buttons on)
    maxRecipes    = 8,      -- how many recipe lines to list in the tooltip
    minimapAngle  = 220,    -- position of the minimap button (degrees)
    knownFirst    = true,   -- list recipes your character knows first
    showListPanel = true,   -- scrollable panel with the full recipe list
    learnItems    = true,   -- learn recipes from recipe items you point at (Recipe:, Pattern: ...)
    listW         = 300,    -- recipe panel size (drag its corner)
    listH         = 300,
}

-- Saved data (MilkSuite_WhatsitDB, was WhatsitDB):
--   settings                 -> options above
--   reagents[reagentItemID]  -> { [outputItemID] = true, ... }   (scanned)
--   outputs[outputItemID]    -> display name                     (scanned)
--   known["Name-Realm"]      -> { [outputItemID] = true, ... }   (per character)
--   recipes[outputItemID]    -> { n = name, p = profession, s = skill needed, m = how many it makes,
--                                 r = { { reagentID, count }, ... }, t = first seen, d = true if the
--                                 built-in list doesn't have it (discovered), src = "window" or "item" }

local db                       -- points at WhatsitDB once it has loaded
local mmButton, listFrame
local listRows = {}
local LIST_ROWS = 12            -- rows that fit right now (changes as the panel is resized)
local ROW_H, LIST_TOP, LIST_BOTTOM = 17, 58, 30
local sizeGrip, textPlus, textMinus
local listData = {}
local listOffset = 0
local LayoutList      -- below
local listItemID = nil

local BACKDROP = BackdropTemplateMixin and "BackdropTemplate" or nil

-- ---------------------------------------------------------------- helpers

local function Later(seconds, fn)
    if C_Timer and C_Timer.After then
        C_Timer.After(seconds, fn)
    else
        fn()
    end
end

local function Say(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100Whatsit4:|r " .. msg)
    Suite:Debug("Whatsit", msg)
end

local function ItemIDFromLink(link)
    if type(link) ~= "string" then return nil end
    local id = link:match("item:(%d+)")
    return id and tonumber(id) or nil
end

local function CountKeys(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

local function ApplyBackdrop(f)
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 32,
            insets = { left = 11, right = 12, top = 12, bottom = 11 },
        })
    end
end

-- ---------------------------------------------------------------- data

-- Recipes this character knows, stored per character.
local function KnownSet()
    if not db or not UnitName then return {} end
    local name = UnitName("player")
    if not name then return {} end
    local key = name .. "-" .. (GetRealmName() or "")
    db.known[key] = db.known[key] or {}
    return db.known[key]
end

local function MarkKnown(outputID)
    if outputID then KnownSet()[outputID] = true end
end

-- Is this recipe (and each of its reagents) in the built-in list?
local function InBuiltIn(outID, reagents)
    if not (WhatsitData and WhatsitData.outputs[outID]) then return false end
    for _, rr in ipairs(reagents or {}) do
        local found = false
        for _, o in ipairs(WhatsitData.reagents[rr[1]] or {}) do if o == outID then found = true break end end
        if not found then return false end
    end
    return true
end
ns.InBuiltIn = InBuiltIn

local AddEntry
-- Saves a whole recipe. A profession window's copy is trusted over a recipe item's.
-- Returns true if it's a recipe Whatsit didn't have saved before.
local function SaveRecipe(outID, name, prof, skill, made, reagents, src)
    if not db or not outID or not reagents or #reagents == 0 then return false end
    local old = db.recipes[outID]
    if old and old.src == "window" and src ~= "window" then return false end
    local rec = old or { t = time and time() or 0 }
    rec.n = name or rec.n
    rec.p = prof or rec.p
    rec.s = skill or rec.s
    rec.m = made or rec.m
    rec.r = reagents
    rec.src = src
    rec.d = (not InBuiltIn(outID, reagents)) or nil
    db.recipes[outID] = rec
    for _, rr in ipairs(reagents) do AddEntry(rr[1], outID, name) end
    if not old and rec.d then
        Suite:Log("Whatsit", ("discovered a recipe: %s (%s)"):format(tostring(name or outID), tostring(prof or "?")))
    end
    return not old
end
ns.SaveRecipe = SaveRecipe

function AddEntry(reagentID, outputID, outputName)
    if not reagentID or not outputID or not db then return end
    local set = db.reagents[reagentID]
    if not set then
        set = {}
        db.reagents[reagentID] = set
    end
    set[outputID] = true
    if outputName and outputName ~= "" then
        db.outputs[outputID] = outputName
    end
end

-- Retail-style profession API (C_TradeSkillUI). Returns recipes, reagents
-- or nil if the window is not ready / the API does not exist here.
local function ScanRetail()
    if not (C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs) then return nil end
    if C_TradeSkillUI.IsTradeSkillReady and not C_TradeSkillUI.IsTradeSkillReady() then
        return nil
    end

    local prof
    if C_TradeSkillUI.GetBaseProfessionInfo then
        local ok, pi = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        prof = ok and pi and pi.professionName or nil
    end
    local recipes, reagentsSeen, learnedNew = 0, {}, 0
    for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
        local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
        if info then
            local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
            local outID = schematic and schematic.outputItemID
            if outID then
                if info.learned then
                    recipes = recipes + 1
                    MarkKnown(outID)
                end
                local outName = GetItemInfo(outID) or info.name or FinderName(outID)
                local list = {}
                for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
                    local reagent = slot.reagents and slot.reagents[1]
                    if reagent and reagent.itemID then
                        list[#list + 1] = { reagent.itemID, slot.quantityRequired or 1 }
                        reagentsSeen[reagent.itemID] = true
                    end
                end
                if SaveRecipe(outID, outName, prof, nil, schematic.quantityMin, list, "window") then learnedNew = learnedNew + 1 end
            end
        end
    end
    return recipes, CountKeys(reagentsSeen), learnedNew
end

-- Classic-style profession API (GetTradeSkillInfo etc.). Every listed recipe is known.
local function ScanClassic()
    if not GetNumTradeSkills then return nil end

    local prof = GetTradeSkillLine and GetTradeSkillLine() or nil
    if prof == "UNKNOWN" then prof = nil end
    local recipes, reagentsSeen, learnedNew = 0, {}, 0
    for i = 1, GetNumTradeSkills() do
        local name, skillType = GetTradeSkillInfo(i)
        if name and skillType ~= "header" and GetTradeSkillItemLink then
            local outID = ItemIDFromLink(GetTradeSkillItemLink(i))
            if outID then
                recipes = recipes + 1
                MarkKnown(outID)
                local list = {}
                for j = 1, GetTradeSkillNumReagents(i) or 0 do
                    local rid = GetTradeSkillReagentItemLink and ItemIDFromLink(GetTradeSkillReagentItemLink(i, j))
                    if rid then
                        local count = GetTradeSkillReagentInfo and select(3, GetTradeSkillReagentInfo(i, j))
                        list[#list + 1] = { rid, tonumber(count) or 1 }
                        reagentsSeen[rid] = true
                    end
                end
                local made = GetTradeSkillNumMade and GetTradeSkillNumMade(i)
                if SaveRecipe(outID, name, prof, nil, made, list, "window") then learnedNew = learnedNew + 1 end
            end
        end
    end
    return recipes, CountKeys(reagentsSeen), learnedNew
end

local function ScanNow(manual)
    if not db or not db.settings.enabled then return end
    local recipes, reagents, learnedNew = ScanRetail()
    if recipes == nil then
        recipes, reagents, learnedNew = ScanClassic()
    end
    if learnedNew and learnedNew > 0 and not manual then
        Suite:Log("Whatsit", ("learned %d recipe(s) from the profession window"):format(learnedNew))
    end

    if recipes == nil then
        if manual then
            if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then
                Say("Open a profession's recipe list first (for example Leatherworking), then scan again.")
            else
                Say("This client's profession API was not found.")
            end
        end
        return
    end

    if manual then
        if recipes == 0 then
            Say("Open a profession window first, then scan again.")
        else
            Say(("Scanned %d known recipes, %d reagents%s."):format(recipes, reagents,
                (learnedNew and learnedNew > 0) and (", " .. learnedNew .. " new") or ""))
        end
    end
    Suite:RefreshWindow("whatsit")
end

-- ---------------------------------------------------------------- recipe lists

-- Rarity of an output item (0 = poor ... 5 = legendary). Nil while the client
-- is still loading the item; those sort to the end.
local function Rarity(outID)
    local _, _, quality = GetItemInfo(outID)
    if not quality and C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(outID)
    end
    return quality
end

-- Every recipe that uses this reagent, sorted: known first (if enabled),
-- then rarity lowest to highest, then name.
local function BuildRecipeList(itemID)
    local set = {}
    local bundled = WhatsitData and WhatsitData.reagents[itemID]
    if bundled then
        for _, outID in ipairs(bundled) do set[outID] = true end
    end
    if db then
        for outID in pairs(db.reagents[itemID] or {}) do set[outID] = true end
    end

    local known = KnownSet()
    local list = {}
    for outID in pairs(set) do
        local name, link = GetItemInfo(outID)
        local fallback = (db and db.outputs[outID])
            or (WhatsitData and WhatsitData.outputs[outID])
            or FinderName(outID)
            or ("item " .. outID)
        list[#list + 1] = {
            id = outID,
            name = name or fallback,
            text = link or name or fallback,
            rarity = Rarity(outID),
            known = known[outID] and true or false,
        }
    end

    local knownFirst = db and db.settings.knownFirst
    table.sort(list, function(a, b)
        if knownFirst and a.known ~= b.known then return a.known end
        local ra, rb = a.rarity or 99, b.rarity or 99
        if ra ~= rb then return ra < rb end
        return a.name < b.name
    end)
    return list
end

-- ---------------------------------------------------------------- whole recipes

-- Reagents of a recipe from the built-in list (no amounts there): built once.
local builtInByOutput
local function BuiltInReagents(outID)
    if not builtInByOutput then
        builtInByOutput = {}
        for rid, outs in pairs(WhatsitData and WhatsitData.reagents or {}) do
            for _, o in ipairs(outs) do
                local t = builtInByOutput[o]
                if not t then t = {}; builtInByOutput[o] = t end
                t[#t + 1] = rid
            end
        end
    end
    return builtInByOutput[outID]
end

-- The best copy of a recipe: { n, p, s, m, r = { {id, count or nil}, ... }, counts = bool }
function ns.GetRecipe(outID)
    local rec = db and db.recipes[outID]
    if not rec and ns.Community and ns.Community.recipes then rec = ns.Community.recipes[outID] end
    if rec then
        return { n = rec.n, p = rec.p, s = rec.s, m = rec.m, r = rec.r, counts = true, d = rec.d }
    end
    local list = {}
    local seen = {}
    for _, rid in ipairs(BuiltInReagents(outID) or {}) do list[#list + 1] = { rid }; seen[rid] = true end
    if db then
        for rid, outs in pairs(db.reagents) do
            if outs[outID] and not seen[rid] then list[#list + 1] = { rid } end
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a[1] < b[1] end)
    return { n = (db and db.outputs[outID]) or (WhatsitData and WhatsitData.outputs[outID]), r = list, counts = false }
end

-- The item's picture (C_Item first: this client may not have the old global).
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local function ItemIcon(id)
    local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    if not icon and GetItemIcon then icon = GetItemIcon(id) end
    return icon or QUESTION
end

local function ItemName(id)
    local name = GetItemInfo(id)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return name or (db and db.outputs[id]) or (WhatsitData and WhatsitData.outputs[id]) or FinderName(id) or ("item " .. id)
end

local function Have(id)
    if not GetItemCount then return nil end
    local ok, n = pcall(GetItemCount, id, true)
    return ok and n or nil
end

-- Lines for a whole recipe, added under an item's tooltip.
-- highlight: the reagent you were looking at (shown in yellow).
function ns.AddRecipeLines(tooltip, outID, highlight)
    local rec = ns.GetRecipe(outID)
    tooltip:AddLine(" ")
    if not rec then
        tooltip:AddLine("Whatsit: no recipe saved for this item.", 0.6, 0.6, 0.6)
        return
    end
    local head = "Recipe" .. (rec.p and (": " .. rec.p) or "") .. (rec.s and (" (" .. rec.s .. ")") or "")
    if rec.m and rec.m > 1 then head = head .. ("   makes %d"):format(rec.m) end
    tooltip:AddLine(head, 1, 0.82, 0)
    for _, rr in ipairs(rec.r) do
        local id, need = rr[1], rr[2]
        local have = Have(id)
        local text = ("|T%s:0|t "):format(ItemIcon(id)) .. (need and (need .. "x ") or "") .. ItemName(id)
        if have then text = text .. ("   |cffaaaaaa(you have %d)|r"):format(have) end
        local r, g, b = 1, 1, 1
        if id == highlight then r, g, b = 1, 0.9, 0.3
        elseif have and need and have >= need then r, g, b = 0.4, 1, 0.4 end
        tooltip:AddLine("  " .. text, r, g, b)
    end
    if KnownSet()[outID] then
        tooltip:AddLine("You know this recipe.", 0.4, 1, 0.4)
    else
        tooltip:AddLine("You don't know this recipe.", 0.6, 0.6, 0.6)
    end
    if not rec.counts then
        tooltip:AddLine("Amounts show once a profession window with this recipe has been opened.", 0.5, 0.5, 0.5, true)
    end
end

-- Learning from recipe items (Recipe:, Pattern:, Plans:, Schematic:, Formula:, Manual:)
local RECIPE_PREFIXES = { "Recipe", "Pattern", "Plans", "Schematic", "Formula", "Manual" }
local PROFESSIONS = { Alchemy = true, Blacksmithing = true, Cooking = true, Engineering = true, ["First Aid"] = true,
    Leatherworking = true, Mining = true, Tailoring = true, Enchanting = true, Fishing = true, Jewelcrafting = true,
    Inscription = true, Herbalism = true, Skinning = true }

local nameIndex, nameIndexMisses
-- Item names -> IDs, for everything Whatsit knows about. Rebuilt when some names were still loading.
local function NameToID(name)
    if not nameIndex or (nameIndexMisses or 0) > 0 then
        nameIndex, nameIndexMisses = {}, 0
        local function add(id, n) if n then nameIndex[n:lower()] = id end end
        for id, n in pairs(WhatsitData and WhatsitData.outputs or {}) do add(id, n) end
        for id, n in pairs(db and db.outputs or {}) do add(id, n) end
        for rid in pairs(WhatsitData and WhatsitData.reagents or {}) do
            local n = GetItemInfo(rid) or FinderName(rid)
            if n then add(rid, n) else nameIndexMisses = nameIndexMisses + 1 end
        end
        for rid in pairs(db and db.reagents or {}) do
            local n = GetItemInfo(rid) or FinderName(rid)
            if n then add(rid, n) end
        end
    end
    if not name then return nil end
    local id = nameIndex[name:lower()]
    if id then return id end
    -- the game knows items it has shown recently by name (a recipe item's tooltip shows what it makes)
    local _, link = GetItemInfo(name)
    id = ItemIDFromLink(link) or FinderID(name)
    if id then nameIndex[name:lower()] = id end
    return id
end
ns.NameToID = NameToID

local function TooltipLines(tooltip)
    local out = {}
    local name = tooltip.GetName and tooltip:GetName()
    local n = tooltip.NumLines and tooltip:NumLines() or 0
    for i = 1, n do
        local fs = name and _G[name .. "TextLeft" .. i]
        local t = fs and fs.GetText and fs:GetText()
        if t then out[#out + 1] = t end
    end
    return out
end

-- Reads a recipe item's tooltip: what it makes, the profession and skill, and the
-- "Requires A, B (2)" reagent line. Saves it if every reagent name is known.
function ns.LearnFromRecipeItem(tooltip, itemID)
    if not db or not db.settings.learnItems then return end
    local lines = TooltipLines(tooltip)
    local title = lines[1]
    if not title then return end
    local made
    for _, pre in ipairs(RECIPE_PREFIXES) do
        made = title:match("^" .. pre .. ": (.+)$")
        if made then break end
    end
    if not made then return end
    local outID = NameToID(made)
    if not outID then return end
    local prof, skill, reagentLine
    for i = 2, #lines do
        local l = lines[i]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local p, sk = l:match("^Requires (.-) %((%d+)%)$")
        if p and PROFESSIONS[p] then
            prof, skill = p, tonumber(sk)
        elseif l:match("^Requires ") and not l:match("^Requires Level") and not (p and PROFESSIONS[p]) then
            reagentLine = l:match("^Requires (.+)$")   -- the last such line is the reagents
        end
    end
    if not reagentLine then return end
    local list = {}
    for part in (reagentLine .. ","):gmatch("%s*(.-)%s*,") do
        local nm, c = part:match("^(.-) %((%d+)%)$")
        nm = nm or part
        local rid = NameToID(nm)
        if not rid then return end   -- a name Whatsit can't place yet: try again on a later hover
        list[#list + 1] = { rid, tonumber(c) or 1 }
    end
    if #list == 0 then return end
    if SaveRecipe(outID, made, prof, skill, nil, list, "item") then
        Suite:RefreshWindow("whatsit")
    end
end

-- ---------------------------------------------------------------- scrollable panel

local function RenderList()
    if not listFrame then return end
    local total = #listData
    local maxOffset = math.max(0, total - LIST_ROWS)
    if listOffset > maxOffset then listOffset = maxOffset end
    if listOffset < 0 then listOffset = 0 end

    for i, row in ipairs(listRows) do
        local entry = i <= LIST_ROWS and listData[listOffset + i]
        if entry then
            row.entryID = entry.id
            row.icon:SetTexture(ItemIcon(entry.id))
            row.icon:Show()
            row.text:SetText(entry.text)
            row.tag:SetText(entry.known and "|cff40ff40known|r" or "")
            row:Show()
        else
            row.entryID = nil
            row:Hide()
        end
    end

    if total > LIST_ROWS then
        listFrame.footer:SetText(("%d-%d of %d  (scroll with mouse wheel)"):format(
            listOffset + 1, math.min(listOffset + LIST_ROWS, total), total))
    else
        listFrame.footer:SetText("")
    end
end

local function ScrollList(delta)
    listOffset = listOffset - delta
    RenderList()
end

-- The panel with every recipe Whatsit discovered (not in the built-in list).
function ns.DiscoveredList()
    local list = {}
    local known = KnownSet()
    for outID, rec in pairs(db and db.recipes or {}) do
        if rec.d then
            list[#list + 1] = { id = outID, name = rec.n or ItemName(outID), known = known[outID] and true or false,
                prof = rec.p }
        end
    end
    table.sort(list, function(a, b)
        if (a.prof or "") ~= (b.prof or "") then return (a.prof or "") < (b.prof or "") end
        return a.name < b.name
    end)
    for _, e in ipairs(list) do
        local _, link = GetItemInfo(e.id)
        e.text = (link or e.name) .. (e.prof and ("  |cff888888" .. e.prof .. "|r") or "")
    end
    return list
end

function ns.ShowDiscovered()
    if not listFrame then return end
    listItemID = nil
    listData = ns.DiscoveredList()
    listOffset = 0
    listFrame.title:SetText("Discovered recipes")
    listFrame.sub:SetText(#listData == 0 and "None yet: open profession windows and look at recipe items."
        or ("%d recipe(s) not in the built-in list. Point at one to see it."):format(#listData))
    RenderList()
    listFrame:Show()
end

local function ShowListFor(itemID, list)
    if not listFrame or not db or not db.settings.showListPanel then return end
    listItemID = itemID
    listData = list or BuildRecipeList(itemID)
    listOffset = 0
    listFrame.title:SetText(GetItemInfo(itemID) or FinderName(itemID) or ("item " .. itemID))
    if #listData == 0 then
        listFrame.sub:SetText("No recipes use this item.")
    else
        listFrame.sub:SetText(("Used in %d recipes"):format(#listData))
    end
    RenderList()
    listFrame:Show()
end

-- One row of the recipe panel: the made item's picture, its name, "known".
local function MakeRow(i)
        local row = CreateFrame("Button", nil, listFrame)
        row:SetHeight(16)
        row:SetPoint("TOPLEFT", 14, -LIST_TOP - (i - 1) * ROW_H)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) ScrollList(delta) end)

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(15, 15)
        row.icon:SetPoint("LEFT", 0, 0)
        row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.text:SetJustifyH("LEFT")

        row.tag = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.tag:SetPoint("RIGHT", 0, 0)

        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.12)
        -- hover: the made item's tooltip and the whole recipe
        row:SetScript("OnEnter", function(self)
            local entry = listData[listOffset + i]
            if entry then ns.ShowRecipeTooltip(self, entry.id) end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- shift-click: put the item's link in chat
        row:SetScript("OnClick", function()
            local entry = listData[listOffset + i]
            if entry and IsShiftKeyDown() and ChatEdit_InsertLink then
                local _, link = GetItemInfo(entry.id)
                ChatEdit_InsertLink(link or ("item:" .. entry.id))
            end
        end)

        listRows[i] = row
        return row
end

-- Fit the rows to the panel's size: taller shows more recipes, wider gives names room.
LayoutList = function()
    if not listFrame then return end
    local w, h = listFrame:GetWidth() or 300, listFrame:GetHeight() or 300
    LIST_ROWS = math.max(3, math.floor((h - LIST_TOP - LIST_BOTTOM) / ROW_H))
    for i = 1, LIST_ROWS do
        if not listRows[i] then MakeRow(i) end
    end
    for _, row in ipairs(listRows) do
        row:SetWidth(w - 28)
        row.text:SetWidth(w - 28 - 19 - 46)
    end
    listFrame.title:SetWidth(w - 90)
    RenderList()
end

local function BuildListPanel()
    listFrame = CreateFrame("Frame", "MilkSuite_WhatsitList", UIParent, BACKDROP)
    listFrame:SetSize(db.settings.listW or 300, db.settings.listH or 300)
    listFrame:SetPoint("RIGHT", UIParent, "RIGHT", -40, 0)
    listFrame:SetMovable(true)
    listFrame:SetClampedToScreen(true)
    listFrame:EnableMouse(true)
    listFrame:EnableMouseWheel(true)
    listFrame:RegisterForDrag("LeftButton")
    listFrame:SetScript("OnDragStart", listFrame.StartMoving)
    listFrame:SetScript("OnDragStop", listFrame.StopMovingOrSizing)
    listFrame:SetScript("OnMouseWheel", function(_, delta) ScrollList(delta) end)
    ApplyBackdrop(listFrame)
    listFrame:SetFrameStrata("DIALOG")
    listFrame:Hide()
    table.insert(UISpecialFrames, "MilkSuite_WhatsitList")

    -- drag the corner to resize (more rows, wider names); A-/A+ change the text size
    listFrame:SetResizable(true)
    if listFrame.SetResizeBounds then pcall(listFrame.SetResizeBounds, listFrame, 240, 180, 700, 800)
    else
        if listFrame.SetMinResize then pcall(listFrame.SetMinResize, listFrame, 240, 180) end
        if listFrame.SetMaxResize then pcall(listFrame.SetMaxResize, listFrame, 700, 800) end
    end
    listFrame:SetScript("OnSizeChanged", function() LayoutList() end)
    sizeGrip = CreateFrame("Button", nil, listFrame)
    sizeGrip:SetSize(16, 16)
    sizeGrip:SetPoint("BOTTOMRIGHT", -3, 3)
    sizeGrip:SetFrameLevel((listFrame:GetFrameLevel() or 1) + 20)
    sizeGrip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    sizeGrip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    sizeGrip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    sizeGrip:SetScript("OnMouseDown", function() listFrame:StartSizing("BOTTOMRIGHT") end)
    sizeGrip:SetScript("OnMouseUp", function()
        listFrame:StopMovingOrSizing()
        db.settings.listW = math.floor(listFrame:GetWidth() + 0.5)
        db.settings.listH = math.floor(listFrame:GetHeight() + 0.5)
        LayoutList()
    end)
    sizeGrip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Resize")
        GameTooltip:AddLine("Drag to make the panel bigger or smaller.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    sizeGrip:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local sizes = Suite.db and Suite.db.sizes
    local function TextScale() return (sizes and sizes.whatsitList) or 1 end
    local function SetTextScale(v)
        v = math.max(0.7, math.min(1.5, math.floor(v * 10 + 0.5) / 10))
        if sizes then sizes.whatsitList = v end
        listFrame:SetScale(v)
    end
    if sizes and sizes.whatsitList then listFrame:SetScale(sizes.whatsitList) end
    local function TextButton(label, step, tip)
        local b = CreateFrame("Button", nil, listFrame, "UIPanelButtonTemplate")
        b:SetSize(28, 18)
        b:SetText(label)
        b:SetScript("OnClick", function() SetTextScale(TextScale() + step) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(tip); GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    textPlus = TextButton("A+", 0.1, "Bigger text")
    textMinus = TextButton("A-", -0.1, "Smaller text")
    textPlus:SetPoint("TOPRIGHT", -32, -9)
    textMinus:SetPoint("RIGHT", textPlus, "LEFT", -2, 0)

    listFrame.title = listFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    listFrame.title:SetPoint("TOPLEFT", 14, -14)
    listFrame.title:SetJustifyH("LEFT")

    listFrame.sub = listFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    listFrame.sub:SetPoint("TOPLEFT", 14, -38)

    listFrame.footer = listFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    listFrame.footer:SetPoint("BOTTOMLEFT", 14, 12)

    local close = CreateFrame("Button", nil, listFrame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    LayoutList()
end

function ns.ListRows() return listRows end
function ns.ListSizeGrip() return sizeGrip end
function ns.ListTextButtons() return textPlus, textMinus end

-- ---------------------------------------------------------------- tooltip

local inListHover = false
local linesOn = false   -- our lines are already on the tooltip that's showing
-- The tooltip for a row of the recipe panel. The "used in" lines and the panel
-- itself are left alone while it shows (it would replace the list otherwise).
function ns.ShowRecipeTooltip(owner, outID)
    inListHover = true
    local ok, err = pcall(function()
        GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(outID)
        else GameTooltip:SetHyperlink("item:" .. outID) end
        ns.AddRecipeLines(GameTooltip, outID, listItemID)
        GameTooltip:AddLine("Shift-click to link it in chat.", 0.5, 0.5, 0.5)
        GameTooltip:Show()
    end)
    inListHover = false
    if not ok then Suite:Error("Whatsit", "recipe tooltip: " .. tostring(err)) end
end

local function AddTooltipLines(tooltip, link)
    if not db or not db.settings.enabled then return end
    local itemID = ItemIDFromLink(link)
    if not itemID then return end
    pcall(ns.LearnFromRecipeItem, tooltip, itemID)
    if inListHover then return end

    local shift = IsShiftKeyDown()
    if db.settings.requireShift and not shift then return end

    local list = BuildRecipeList(itemID)
    ShowListFor(itemID, list)

    if #list == 0 then
        if shift and db.settings.showNone then
            tooltip:AddLine(" ")
            tooltip:AddLine("Whatsit: not used in any known recipe.", 0.6, 0.6, 0.6)
            tooltip:Show()
            if tooltip == GameTooltip then linesOn = true end
        end
        return
    end

    tooltip:AddLine(" ")
    tooltip:AddLine("Used in recipes:  (green = known)", 1, 0.82, 0)
    local max = db.settings.maxRecipes or 8
    for i, entry in ipairs(list) do
        if i > max then break end
        if entry.known then
            tooltip:AddLine("  " .. entry.text, 0.4, 1, 0.4)
        else
            tooltip:AddLine("  " .. entry.text, 0.6, 0.6, 0.6)
        end
    end
    if #list > max then
        tooltip:AddLine(("  ...and %d more (see the recipe panel)"):format(#list - max), 0.6, 0.6, 0.6)
    end
    tooltip:Show()
    if tooltip == GameTooltip then linesOn = true end
end

-- Newer clients removed the OnTooltipSetItem script, so use the tooltip data
-- processor when it exists. The old hook stays as a fallback, wrapped in pcall
-- so a missing hook can never stop the rest of the addon from loading.
if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
        if tt == GameTooltip then linesOn = inListHover end   -- a freshly built tooltip
        if data and data.id then
            AddTooltipLines(tt, "item:" .. data.id)
        end
    end)
else
    pcall(function()
        GameTooltip:HookScript("OnTooltipSetItem", function(tt)
            linesOn = inListHover
            local _, link = tt:GetItem()
            AddTooltipLines(tt, link)
        end)
    end)
end

-- When Shift is pressed while the mouse is already over an item, add our lines to
-- the tooltip that's showing. Never run the hovered button's own OnEnter from here:
-- on an action bar button that made Blizzard's bar code run as this addon, and WoW
-- then blocked the bars in combat (they vanished). The lines go away with the tooltip.
local function RefreshHoveredTooltip()
    if InCombatLockdown and InCombatLockdown() then return end
    if linesOn or not IsShiftKeyDown() or not GameTooltip:IsShown() then return end
    local _, link = GameTooltip:GetItem()
    if link then AddTooltipLines(GameTooltip, link) end
end

-- ---------------------------------------------------------------- settings window

local ApplyMinimapVisibility   -- defined below, used by the tab above it

local function PlaceMinimapButton()
    if not mmButton then return end
    local angle = math.rad(db.settings.minimapAngle or 220)
    local radius = (Minimap:GetWidth() / 2) + 5
    mmButton:ClearAllPoints()
    mmButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

function ApplyMinimapVisibility()
    if not mmButton or not db then return end
    if db.settings.showMinimap and db.settings.enabled then mmButton:Show() else mmButton:Hide() end
end

local function ToggleSettings() Suite:Toggle("whatsit") end

-- Scanned recipes and what each character knows: ask before throwing them away.
StaticPopupDialogs["MILKSUITE_WHATSIT_CLEAR"] = {
    text = "Whatsit4: clear the scanned and discovered recipes and every character's known recipes?\n\nThe built-in recipe list stays. Open each profession window again to re-learn what you know.",
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function()
        if not db then return end
        Suite:AllowShrink("MilkSuite_WhatsitDB")   -- the player said yes
        db.reagents, db.outputs, db.known, db.recipes = {}, {}, {}, {}
        Say("Scanned data cleared. Built-in data is still active.")
        Suite:Log("Whatsit", "scanned data cleared")
        Suite:RefreshWindow("whatsit")
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- ---------------------------------------------------------------- MilkSuite tab

function ns.BuildPage(page)
    local header = W.Label(page, HEART .. " |cffff9ccfFor my lovely wife, Nebula|r " .. HEART, "GameFontNormalLarge")
    header:SetPoint("TOP", page, "TOP", 0, -2)

    local L, R = 0, 330
    W.Header(page, "Tooltip", L, -34, 300)
    local function Bool(key, after)
        return function() return db and db.settings[key] end,
               function(v) db.settings[key] = v and true or false; if after then after(v) end end
    end
    local get, set = Bool("requireShift")
    W.Check(page, "Only show while holding Shift", "Recipes are listed on an item's tooltip only while you hold Shift.", get, set, L, -52)
    get, set = Bool("showNone")
    W.Check(page, "Say 'not used' when Shift is held", "With Shift held, items that no recipe uses say so.", get, set, L, -76)
    get, set = Bool("knownFirst", function() if listItemID then ShowListFor(listItemID) end end)
    W.Check(page, "Show known recipes first", "Recipes your character knows go to the top of the list.", get, set, L, -100)
    get, set = Bool("showListPanel", function(v) if not v and listFrame then listFrame:Hide() end end)
    W.Check(page, "Show scrollable recipe panel", "A panel with the full list for the item you're holding Shift over.", get, set, L, -124)
    W.Slider(page, function(v) return ("Recipes in the tooltip: %d"):format(v) end,
        "How many recipe lines the tooltip lists before \"...and N more\".", 3, 30, 1, 250,
        function() return db and db.settings.maxRecipes or 8 end,
        function(v) db.settings.maxRecipes = v end, L + 10, -172)

    W.Header(page, "Scanning", R, -34, 300)
    get, set = Bool("scanOnOpen")
    W.Check(page, "Scan when a profession opens", "Learns your known recipes (and new ones) when a profession window opens.", get, set, R, -52)
    get, set = Bool("showMinimap", function() ApplyMinimapVisibility() end)
    W.Check(page, "Own minimap button", "Left-click: this tab. Right-click: scan the open profession.", get, set, R, -76)
    get, set = Bool("learnItems")
    W.Check(page, "Learn from recipe items", "Pointing at a Recipe, Pattern, Plans or Schematic item saves the recipe it teaches.", get, set, R, -100)
    local scan = W.Button(page, "Scan now", 110, 22, function() ScanNow(true) end)
    scan:SetPoint("TOPLEFT", R, -132)
    W.Tooltip(scan, "Scan now", "Open a profession window first, then click this (or /whatsit scan).")
    local clear = W.Button(page, "Clear scanned data...", 150, 22, function() StaticPopup_Show("MILKSUITE_WHATSIT_CLEAR") end)
    clear:SetPoint("LEFT", scan, "RIGHT", 6, 0)
    W.Tooltip(clear, "Clear scanned data", "Forget scanned recipes and every character's known recipes. Asks first.")

    W.Header(page, "Data", L, -224, 660)
    local disc = W.Button(page, "Discovered recipes", 150, 22, function() ns.ShowDiscovered() end)
    disc:SetPoint("TOPLEFT", R, -166)
    W.Tooltip(disc, "Discovered recipes", "Recipes Whatsit learned that aren't in its built-in list. The MilkSuite Log app can share them on GitHub so they're added for everyone.")
    local status = W.LiveText(page, "GameFontHighlight", 640, function()
        if not db then return "" end
        local bundled = WhatsitData and CountKeys(WhatsitData.reagents) or 0
        local chars = CountKeys(db.known)
        local saved, discovered = 0, 0
        for _, rec in pairs(db.recipes) do saved = saved + 1; if rec.d then discovered = discovered + 1 end end
        return ("Built-in data: |cffffffff%d|r reagents (game build %s).\n" ..
                "Scanned: |cffffffff%d|r reagents, |cffffffff%d|r recipes this character knows, %d character(s) scanned.\n" ..
                ("Whole recipes saved: |cffffffff%d|r, of which |cff40ff40%d|r discovered (not in the built-in list).\n\n"):format(saved, discovered) ..
                "|cffaaaaaaHold Shift over a reagent (in your bags, the bank, a vendor or a link) to see which recipes use it. " ..
                "Green ones are recipes you know. Point at one in the recipe panel to see the whole recipe.|r"):format(
            bundled, WhatsitData and WhatsitData.build or "?", CountKeys(db.reagents), CountKeys(KnownSet()), chars)
    end)
    status:SetPoint("TOPLEFT", L + 4, -244)
    status:SetSpacing(4)
end

-- ---------------------------------------------------------------- MilkSuite hooks

function ns.IsEnabled() return db and db.settings.enabled end
function ns.SetEnabled(v)
    if not db then return end
    db.settings.enabled = v and true or false
    if not v and listFrame then listFrame:Hide() end
    ApplyMinimapVisibility()
    Suite:Log("Whatsit", v and "turned on" or "turned off")
end
function ns.SetMinimapShown(show)
    if not db then return end
    db.settings.showMinimap = show and true or false
    ApplyMinimapVisibility()
end
function ns.GetStatusLines()
    if not db then return { "" } end
    return {
        ("Known recipes: %d   Scanned reagents: %d"):format(CountKeys(KnownSet()), CountKeys(db.reagents)),
        ("Shift needed: %s   Recipe panel: %s"):format(db.settings.requireShift and "yes" or "no",
            db.settings.showListPanel and "on" or "off"),
    }
end

local function BuildMinimapButton()
    mmButton = CreateFrame("Button", "MilkSuite_WhatsitMinimapButton", Minimap)
    mmButton:SetSize(31, 31)
    mmButton:SetFrameStrata("MEDIUM")
    mmButton:SetFrameLevel(8)
    mmButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    mmButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mmButton:RegisterForDrag("LeftButton")

    local bg = mmButton:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(25, 25)
    bg:SetPoint("CENTER")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = mmButton:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local border = mmButton:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    mmButton:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            ScanNow(true)
        else
            ToggleSettings()
        end
    end)

    mmButton:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            cx, cy = cx / scale, cy / scale
            local mx, my = Minimap:GetCenter()
            if not mx then return end
            db.settings.minimapAngle = math.deg(math.atan2(cy - my, cx - mx))
            PlaceMinimapButton()
        end)
    end)
    mmButton:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    mmButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Whatsit4", 1, 0.82, 0)
        GameTooltip:AddLine("Left-click: settings", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Right-click: scan open profession", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Drag: move button", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)
    mmButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    PlaceMinimapButton()
    ApplyMinimapVisibility()
end

-- ---------------------------------------------------------------- startup

local function InitDB()
    MilkSuite_WhatsitDB = MilkSuite_WhatsitDB or {}
    local t = MilkSuite_WhatsitDB
    t.settings = t.settings or {}
    for k, v in pairs(DEFAULTS) do
        if t.settings[k] == nil then t.settings[k] = v end
    end
    t.reagents = t.reagents or {}
    t.outputs = t.outputs or {}
    t.known = t.known or {}
    t.recipes = t.recipes or {}
    db = t
end

-- Settings and scans copied from the old Whatsit4 addon (same table, refilled)
function ns.AfterImport()
    InitDB()
    db.settings.showMinimap = false   -- the MilkSuite button replaces it
    ApplyMinimapVisibility()
end

-- "Reset all settings": options only. Scanned and known recipes are kept.
function ns.ResetSettings()
    if not db then return end
    local keepOn, keepAngle = db.settings.enabled, db.settings.minimapAngle
    db.settings = {}
    for k, v in pairs(DEFAULTS) do db.settings[k] = v end
    db.settings.enabled, db.settings.minimapAngle = keepOn, keepAngle
    ApplyMinimapVisibility()
    if listFrame then listFrame:SetSize(db.settings.listW, db.settings.listH); LayoutList() end
end

local events = CreateFrame("Frame")
local function TryRegister(ev)
    pcall(events.RegisterEvent, events, ev) -- ignore events this client lacks
end
TryRegister("ADDON_LOADED")
TryRegister("PLAYER_LOGIN")
TryRegister("TRADE_SKILL_SHOW")
TryRegister("TRADE_SKILL_LIST_UPDATE")
TryRegister("MODIFIER_STATE_CHANGED")

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        InitDB()
    elseif event == "PLAYER_LOGIN" then
        if db then
            Suite:SafeCall("Whatsit", BuildListPanel)
            Suite:SafeCall("Whatsit", BuildMinimapButton)
            ScanNow(false)
            Suite:Log("Whatsit", ("loaded. %d known recipes."):format(CountKeys(KnownSet())))
        end
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
        if db and db.settings.scanOnOpen then
            Later(0.5, function() ScanNow(false) end)
        end
    elseif event == "MODIFIER_STATE_CHANGED" then
        RefreshHoveredTooltip()
    end
end)

SLASH_MILKSUITE_WHATSIT1 = "/whatsit"
SLASH_MILKSUITE_WHATSIT2 = "/wsit"
SlashCmdList["MILKSUITE_WHATSIT"] = function(msg)
    local cmd = (msg or ""):match("^%s*(.-)%s*$"):lower()
    if cmd == "scan" then
        ScanNow(true)
    elseif cmd == "clear" then
        StaticPopup_Show("MILKSUITE_WHATSIT_CLEAR")
    elseif cmd == "on" or cmd == "off" then
        ns.SetEnabled(cmd == "on"); Say(cmd == "on" and "on." or "off.")
    elseif cmd == "help" then
        Say("/whatsit - open the Whatsit4 tab.  /whatsit scan - scan the open profession.  /whatsit clear - forget scanned data.  /whatsit on | off")
    else
        ToggleSettings()
    end
end
