-- Stream Dock: your own key bindings, kept in the saved table when you log out or /reload, so a Game key
-- button on the N4 can fill in a name and an icon when you pick a key that's bound in WoW. The app reads
-- them from the saved file; nothing is sent while you play.
--   MilkSuite_DockDB.binds = { who, at, keys = { ["SHIFT-M"] = { n = name, i = icon name, s = spell, t = item } } }
local _, D = ...
local Binds = {}
D.Binds = Binds

-- Action bar buttons and the slot each uses when its button frame isn't there to ask.
local BARS = {
    { "^ACTIONBUTTON(%d+)$", "ActionButton", 0 },
    { "^MULTIACTIONBAR1BUTTON(%d+)$", "MultiBarBottomLeftButton", 60 },
    { "^MULTIACTIONBAR2BUTTON(%d+)$", "MultiBarBottomRightButton", 48 },
    { "^MULTIACTIONBAR3BUTTON(%d+)$", "MultiBarRightButton", 24 },
    { "^MULTIACTIONBAR4BUTTON(%d+)$", "MultiBarLeftButton", 36 },
}
-- Game actions with an icon that fits.
local ICON = {
    TOGGLEWORLDMAP = "inv_misc_map_01", OPENALLBAGS = "inv_misc_bag_08", TOGGLEBACKPACK = "inv_misc_bag_08",
    TOGGLESPELLBOOK = "inv_misc_book_09", TOGGLEQUESTLOG = "inv_misc_book_09",
}

local function Slot(cmd)
    for _, b in ipairs(BARS) do
        local n = tonumber(cmd:match(b[1]) or "")
        if n then
            local f = _G[b[2] .. n]
            local s = f and (tonumber(f.action) or (f.GetAttribute and tonumber(f:GetAttribute("action"))))
            return s or (b[3] + n)
        end
    end
end
local function IconName(tex)
    if type(tex) ~= "string" then return nil end
    local n = tex:match("([^\\/]+)$")
    n = n and n:gsub("%.%a+$", ""):lower()
    return n and n:match("^[a-z0-9_]+$") and n or nil
end
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then local ok, n = pcall(C_Spell.GetSpellName, id); if ok and n then return n end end
    if GetSpellInfo then local ok, n = pcall(GetSpellInfo, id); if ok and type(n) == "string" then return n end end
end
local function ItemName(id)
    if GetItemInfo then local ok, n = pcall(GetItemInfo, id); if ok and type(n) == "string" then return n end end
    if C_Item and C_Item.GetItemNameByID then local ok, n = pcall(C_Item.GetItemNameByID, id); if ok then return n end end
end

-- What's on one binding: { n, i, s, t }.
local function What(cmd)
    local e = {}
    local slot = Slot(cmd)
    if slot and GetActionInfo then
        local kind, id = GetActionInfo(slot)
        if kind then
            e.i = IconName(GetActionTexture and GetActionTexture(slot))
            if kind == "spell" then e.n, e.s = SpellName(id), id
            elseif kind == "item" then e.n, e.t = ItemName(id), id
            elseif kind == "summonmount" and C_MountJournal and C_MountJournal.GetMountInfoByID then
                local ok, n, spell = pcall(C_MountJournal.GetMountInfoByID, id)
                if ok then e.n, e.s = n, spell end
            elseif kind == "macro" then
                e.n = GetActionText and GetActionText(slot)
                if not e.n and GetMacroInfo then e.n = GetMacroInfo(id) end
            end
            if e.n then return e end
        end
    end
    e.n = _G["BINDING_NAME_" .. cmd] or (GetBindingName and GetBindingName(cmd)) or nil
    e.i = e.i or ICON[cmd]
    if e.n and e.n ~= cmd then return e end
    if e.i then e.n = nil; return e end
end

function Binds.Snapshot()
    local keys, count = {}, 0
    if not (GetNumBindings and GetBinding) then return nil end
    for i = 1, GetNumBindings() do
        local cmd = GetBinding(i)
        if type(cmd) == "string" and not cmd:find("^HEADER_") then
            local k1, k2
            if GetBindingKey then k1, k2 = GetBindingKey(cmd) end
            if k1 or k2 then
                local ok, e = pcall(What, cmd)
                if ok and e then
                    for _, k in ipairs({ k1, k2 }) do
                        if k and count < 400 then keys[k] = e; count = count + 1 end
                    end
                end
            end
        end
    end
    return { who = (UnitName and UnitName("player") or "?"), at = time(), keys = keys }
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGOUT")
f:SetScript("OnEvent", function()
    if not D.db then return end
    local ok, b = pcall(Binds.Snapshot)
    if ok and b then D.db.binds = b end
end)
