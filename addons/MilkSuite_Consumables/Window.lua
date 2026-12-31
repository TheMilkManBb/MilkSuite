-- Consumables: the list (stat and type buttons, search, Best for me, Usable only, sort) and its
-- own window. The auction house tab uses the same list (C.BuildList).
local _, C = ...
local Suite = MilkSuite
local W = Suite.W

local ROW_H = 20
C.TYPE_ORDER = { "d", "e", "f", "p", "s", "w", "b", "o" }
C.TYPE_NAMES = { d = "Food & drink", e = "Elixir", f = "Flask", p = "Potion", s = "Scroll", w = "Enhancement", b = "Bandage", o = "Other" }
local TYPE_SHORT = { d = "Food", e = "Elixir", f = "Flask", p = "Potion", s = "Scroll", w = "Enhance", b = "Bandage", o = "Other" }
C.STAT_BUTTONS = { { "str", "Str" }, { "agi", "Agi" }, { "sta", "Sta" }, { "int", "Int" }, { "spi", "Spi" }, { "ap", "AP" },
    { "rap", "Ranged AP" }, { "sp", "Spell dmg" }, { "heal", "Healing" }, { "mp5", "Mana/5" }, { "crit", "Crit" }, { "res", "Resist" } }
local RES = { "res_fire", "res_frost", "res_nature", "res_shadow", "res_arcane", "res_holy", "res_all" }
C.SORT_ORDER = { "stat", "price", "level", "name" }
local SORT_NAMES = { stat = "Sort: stat", price = "Sort: price", level = "Sort: level", name = "Sort: name" }

local lists = {}

-- A button wide enough for its word (measured by the game when it can, else by its letters).
local function FitWidth(b, label)
    local w = #label * 7 + 14
    local fs = b.GetFontString and b:GetFontString()
    local ok, sw = pcall(function() return fs and fs:GetStringWidth() end)
    if ok and type(sw) == "number" and sw + 18 > w then w = sw + 18 end
    b:SetWidth(math.floor(w + 0.5))
    return math.floor(w + 0.5)
end

local function Icon(id)
    local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    local ok, icon = pcall(f or function() end, id)
    return ok and icon or 134400
end
local function Name(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, name = pcall(f or function() end, id)
    return (ok and name) or C.ITEMS[id].n
end

local function StatOn(key, stats)
    if key == "res" then return stats.res_fire == true end
    return stats[key] == true
end
local function ToggleStat(key)
    local fl = C.db.filter
    if fl.best then fl.stats = {}; fl.best = false end
    local on = not StatOn(key, fl.stats)
    if key == "res" then for _, r in ipairs(RES) do fl.stats[r] = on or nil end
    else fl.stats[key] = on or nil end
    C.Refresh()
end

function C.BuildList(parent, w, h)
    local L = CreateFrame("Frame", nil, parent)
    L:SetSize(w, h)
    L.offset, L.ids, L.rows = 0, {}, {}

    -- Top line: search, Best for me, Usable only, sort.
    local search = W.EditBox(L, 150, 20)
    search:SetPoint("TOPLEFT", 6, -4)
    search:SetScript("OnTextChanged", function(self, user)
        if not user then return end
        C.db.filter.text = self:GetText() or ""
        L.offset = 0
        C.Refresh()
    end)
    W.Tooltip(search, "Search", "Type part of a name.")
    L.search = search
    L.best = W.Check(L, "Best for me", "The stats for your class and the talent tree with the most points.",
        function() return C.db.filter.best end, function(v) C.db.filter.best = v; C.Refresh() end, 166, -2)
    L.usable = W.Check(L, "Usable only", "Hide what your level or class can't use yet.",
        function() return C.db.filter.usable end, function(v) C.db.filter.usable = v; C.Refresh() end, 276, -2)
    L.sortButton = W.Button(L, SORT_NAMES[C.db.sort] or "Sort", 96, 20, function()
        local i = 1
        for n, k in ipairs(C.SORT_ORDER) do if k == C.db.sort then i = n end end
        C.db.sort = C.SORT_ORDER[i % #C.SORT_ORDER + 1]
        C.Refresh()
    end)
    L.sortButton:SetPoint("TOPRIGHT", -6, -4)

    -- Type buttons, then stat buttons.
    L.typeButtons, L.statButtons = {}, {}
    local x = 6
    for _, t in ipairs(C.TYPE_ORDER) do
        local b = W.Button(L, TYPE_SHORT[t], 40, 18, function()
            C.db.filter.types[t] = (not C.db.filter.types[t]) or nil
            L.offset = 0
            C.Refresh()
        end)
        b:SetPoint("TOPLEFT", x, -28)
        W.Tooltip(b, C.TYPE_NAMES[t], "Click to show only this kind (more than one can be on).")
        L.typeButtons[t] = b
        x = x + FitWidth(b, TYPE_SHORT[t]) + 3
    end
    x = 6
    for _, s in ipairs(C.STAT_BUTTONS) do
        local b = W.Button(L, s[2], 40, 18, function() L.offset = 0; ToggleStat(s[1]) end)
        b:SetPoint("TOPLEFT", x, -50)
        W.Tooltip(b, C.STAT_NAMES[s[1]] or "Resistances", "Click to show what gives this (more than one can be on).")
        L.statButtons[s[1]] = b
        x = x + FitWidth(b, s[2]) + 3
    end

    -- Rows.
    local top = 76
    local count = math.max(8, math.floor((h - top - 6) / ROW_H))
    for i = 1, count do
        local r = CreateFrame("Button", nil, L)
        r:SetSize(w - 12, ROW_H)
        r:SetPoint("TOPLEFT", 6, -top - (i - 1) * ROW_H)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        W.SetColor(hl, 1, 1, 1, 0.08); hl:SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(ROW_H - 2, ROW_H - 2); r.icon:SetPoint("LEFT", 0, 0)
        r.name = W.Label(r, "", "GameFontHighlightSmall", 170); r.name:SetPoint("LEFT", ROW_H + 2, 0)
        r.kind = W.Label(r, "", "GameFontDisableSmall", 60); r.kind:SetPoint("LEFT", ROW_H + 176, 0)
        r.effect = W.Label(r, "", "GameFontHighlightSmall", w - ROW_H - 400); r.effect:SetPoint("LEFT", ROW_H + 238, 0)
        if r.effect.SetWordWrap then r.effect:SetWordWrap(false) end
        r.level = W.Label(r, "", "GameFontDisableSmall", 30); r.level:SetPoint("RIGHT", -112, 0)
        r.price = W.Label(r, "", "GameFontHighlightSmall", 110); r.price:SetPoint("RIGHT", 0, 0)
        if r.price.SetJustifyH then r.price:SetJustifyH("RIGHT") end
        r:SetScript("OnEnter", function(self)
            if not self.id then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:" .. self.id)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            if not self.id then return end
            if IsModifiedClick and IsModifiedClick("CHATLINK") then
                local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                local ok, _, link = pcall(f or function() end, self.id)
                if ok and link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
            elseif L.onRowClick then L.onRowClick(self.id) end
        end)
        L.rows[i] = r
    end
    L.empty = W.Label(L, "Nothing matches. Try fewer buttons, or untick Usable only.", "GameFontDisable", w - 40)
    L.empty:SetPoint("TOPLEFT", 20, -top - 10)

    L:EnableMouseWheel(true)
    L:SetScript("OnMouseWheel", function(_, d) L.Scroll(-d * 3) end)

    function L.Render()
        local maxOff = math.max(0, #L.ids - #L.rows)
        if L.offset > maxOff then L.offset = maxOff end
        if L.offset < 0 then L.offset = 0 end
        for i, r in ipairs(L.rows) do
            local id = L.ids[L.offset + i]
            r.id = id
            if id then
                local it = C.ITEMS[id]
                r.icon:SetTexture(Icon(id))
                r.name:SetText(Name(id))
                r.kind:SetText(TYPE_SHORT[it.t] or "")
                if C.LoadItem then C.LoadItem(id) end
                r.effect:SetText((C.Effect(id) or ""):gsub("^Use: ", ""))
                r.level:SetText((it.l or 0) > 0 and tostring(it.l) or "")
                r.price:SetText(C.PriceText and C.PriceText(id) or "")
                r:Show()
            else
                r:Hide()
            end
        end
        if #L.ids == 0 then L.empty:Show() else L.empty:Hide() end
    end
    function L.Scroll(n) L.offset = L.offset + n; L.Render() end
    function L.Refresh()
        local f = C.CurrentFilter()
        L.ids = C.List(f, C.db.sort)
        L.sortButton:SetText(SORT_NAMES[C.db.sort] or "Sort")
        if not search.HasFocus or not search:HasFocus() then search:SetText(C.db.filter.text or "") end
        local picked = f.stats or {}
        for key, b in pairs(L.statButtons) do
            local fs = b.GetFontString and b:GetFontString()
            if fs and fs.SetTextColor then if StatOn(key, picked) then fs:SetTextColor(0.3, 1, 0.3) else fs:SetTextColor(1, 0.82, 0) end end
        end
        for t, b in pairs(L.typeButtons) do
            local fs = b.GetFontString and b:GetFontString()
            if fs and fs.SetTextColor then if C.db.filter.types[t] then fs:SetTextColor(0.3, 1, 0.3) else fs:SetTextColor(1, 0.82, 0) end end
        end
        W.RefreshPage(L)
        L.Render()
    end
    lists[#lists + 1] = L
    L:SetScript("OnShow", function() L.Refresh() end)
    return L
end

function C.Refresh()
    for _, L in ipairs(lists) do if L:IsShown() then L.Refresh() end end
end

local win
local function MakeWindow()
    win = CreateFrame("Frame", "MilkSuite_ConsumablesWindow", UIParent, "BackdropTemplate")
    win:SetSize(760, 470)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")
    win:SetMovable(true); win:EnableMouse(true); win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if win.SetBackdrop then
        win:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 } })
    end
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -12)
    title:SetText("|cffffffffMilk|r|cff40c0ffSuite|r Consumables")
    local close = W.TryCreate("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() win:Hide() end)
    win:Hide()
    win.list = C.BuildList(win, 740, 430)
    win.list:SetPoint("TOPLEFT", 10, -30)
    if UISpecialFrames then table.insert(UISpecialFrames, "MilkSuite_ConsumablesWindow") end
end

function C.Toggle()
    if not C.db then C.SetUpDB() end
    if not win then MakeWindow() end
    if win:IsShown() then win:Hide() else win:Show(); win.list.Refresh() end
end
