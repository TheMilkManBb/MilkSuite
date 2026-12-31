-- Stream Dock: your own key bindings, kept in the saved table when you log out or /reload, so a Game key
-- button on the N4 can fill in a name and an icon when you pick a key that's bound in WoW. The app reads
-- them from the saved file; nothing is sent while you play.
--   MilkSuite_DockDB.binds = { who, at, keys = { ["SHIFT-M"] = { n = name, i = icon name, f = icon file number, s = spell, t = item } } }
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
    if _G[tex] and type(_G[tex]) == "string" and not tex:find("[\\/]") then tex = _G[tex] end
    local n = tex:match("([^\\/]+)$")
    n = n and n:gsub("%.%a+$", ""):lower()
    return n and n:match("^[a-z0-9_]+$") and n or nil
end
-- An icon as the game gives it: a file path (kept as its name, i) or a file number (kept as f, for the app to name).
local function Icon(e, tex)
    if type(tex) == "number" and tex > 0 then e.f = tex
    else e.i = IconName(tex) end
    return e
end
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then local ok, n = pcall(C_Spell.GetSpellName, id); if ok and n then return n end end
    if GetSpellInfo then local ok, n = pcall(GetSpellInfo, id); if ok and type(n) == "string" then return n end end
end
local function ItemName(id)
    if GetItemInfo then local ok, n = pcall(GetItemInfo, id); if ok and type(n) == "string" then return n end end
    if C_Item and C_Item.GetItemNameByID then local ok, n = pcall(C_Item.GetItemNameByID, id); if ok then return n end end
end

-- What's in an action bar slot: { n, i, s, t } or nil.
local function FromSlot(slot)
    if not (slot and GetActionInfo) then return nil end
    local kind, id = GetActionInfo(slot)
    if not kind then return nil end
    local e = Icon({}, GetActionTexture and GetActionTexture(slot))
    if kind == "spell" then e.n, e.s = SpellName(id), id
    elseif kind == "item" then e.n, e.t = ItemName(id), id
    elseif kind == "summonmount" and C_MountJournal and C_MountJournal.GetMountInfoByID then
        local ok, n, spell = pcall(C_MountJournal.GetMountInfoByID, id)
        if ok then e.n, e.s = n, spell end
    elseif kind == "macro" then
        e.n = GetActionText and GetActionText(slot)
        if not e.n and GetMacroInfo then e.n = GetMacroInfo(id) end
    end
    return e.n and e or nil
end
-- The pet bar. Newer clients give name, icon, isToken, ..., spell; older ones name, subtext, icon, isToken.
-- Attack, Follow and the like come as the game's own words ("PET_ACTION_ATTACK"), looked up here.
local function FromPet(i)
    if not GetPetActionInfo then return nil end
    local r = { GetPetActionInfo(i) }
    if not r[1] then return nil end
    local name, tex, token, spell
    if type(r[3]) == "boolean" or r[3] == nil then name, tex, token, spell = r[1], r[2], r[3], r[7]
    else name, tex, token = r[1], r[3], r[4] end
    if token then name = _G[name] or name; if type(tex) == "string" then tex = _G[tex] or tex end end
    local e = Icon({ n = name }, tex)
    if type(spell) == "number" then e.s = spell end
    return e
end
-- The stance / form bar: icon, active, castable, spell.
local function FromStance(i)
    if not GetShapeshiftFormInfo then return nil end
    local tex, _, _, spell = GetShapeshiftFormInfo(i)
    if not tex then return nil end
    local e = Icon({ s = tonumber(spell) }, tex)
    e.n = e.s and SpellName(e.s) or nil
    return e.n and e or nil
end
-- A button that a key clicks: the game's own bars, or a bar addon's (Bartender, ElvUI, Dominos...).
local function FromButton(name)
    local f = _G[name]
    if type(f) ~= "table" then return nil end
    local st, sa = f._state_type, f._state_action          -- LibActionButton (Bartender, ElvUI)
    if st == "spell" and sa then return Icon({ n = SpellName(sa), s = sa }, GetSpellTexture and GetSpellTexture(sa)) end
    if st == "item" and sa then local id = tonumber(tostring(sa):match("%d+")); return { n = ItemName(id), t = id } end
    local slot = (st == "action" and tonumber(sa)) or tonumber(f.action)
        or (f.GetAttribute and tonumber(f:GetAttribute("action")))
    return FromSlot(slot)
end

-- What's on one binding, from its action as the game gives it: { n, i, s, t }.
local function What(cmd)
    local rest = cmd:match("^CLICK (.+)$")
    if rest then return FromButton(rest:match("^([^:]+)")) end
    rest = cmd:match("^SPELL (.+)$")
    if rest then
        local e = { n = rest }
        if C_Spell and C_Spell.GetSpellInfo then local ok, i = pcall(C_Spell.GetSpellInfo, rest); if ok and type(i) == "table" then e.s = i.spellID end end
        if not e.s and GetSpellInfo then e.s = select(7, GetSpellInfo(rest)) end
        return Icon(e, GetSpellTexture and GetSpellTexture(e.s or rest))
    end
    rest = cmd:match("^ITEM (.+)$")
    if rest then return { n = rest, t = GetItemInfoInstant and GetItemInfoInstant(rest) or nil } end
    rest = cmd:match("^MACRO (.+)$")
    if rest then local tex; if GetMacroInfo then tex = select(2, GetMacroInfo(rest)) end; return Icon({ n = rest }, tex) end
    local n = tonumber(cmd:match("^BONUSACTIONBUTTON(%d+)$") or "")
    if n then return FromPet(n) end
    n = tonumber(cmd:match("^SHAPESHIFTBUTTON(%d+)$") or "")
    if n then return FromStance(n) end
    local e = FromSlot(Slot(cmd))
    if e then return e end
    e = { n = _G["BINDING_NAME_" .. cmd] or (GetBindingName and GetBindingName(cmd)) or nil, i = ICON[cmd] }
    if e.n == cmd then e.n = nil end
    if e.n or e.i then return e end
end

-- Every key MilkSuite can press, with each mix of Ctrl, Shift and Alt (WoW writes ALT-CTRL-SHIFT- in that order).
local KEYS = {}
do
    local base = {}
    for c in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):gmatch(".") do base[#base + 1] = c end
    for i = 1, 12 do base[#base + 1] = "F" .. i end
    for i = 0, 9 do base[#base + 1] = "NUMPAD" .. i end
    for _, k in ipairs({ "NUMPADPLUS", "NUMPADMINUS", "NUMPADMULTIPLY", "NUMPADDIVIDE", "NUMPADDECIMAL", "`", "-", "=", "[", "]", "\\",
        ";", "'", ",", ".", "/", "SPACE", "TAB", "ENTER", "BACKSPACE", "INSERT", "DELETE", "HOME", "END", "PAGEUP", "PAGEDOWN",
        "UP", "DOWN", "LEFT", "RIGHT" }) do base[#base + 1] = k end
    for _, m in ipairs({ "", "SHIFT-", "CTRL-", "ALT-", "CTRL-SHIFT-", "ALT-SHIFT-", "ALT-CTRL-", "ALT-CTRL-SHIFT-" }) do
        for _, k in ipairs(base) do KEYS[#KEYS + 1] = m .. k end
    end
end

function Binds.Snapshot()
    local keys, count = {}, 0
    local function Put(k, e) if k and e and not keys[k] and count < 400 then keys[k] = e; count = count + 1 end end
    -- Each key, as it works right now (a bar addon's override bindings included).
    if GetBindingAction then
        for _, k in ipairs(KEYS) do
            local ok, act = pcall(GetBindingAction, k, true)
            if ok and type(act) == "string" and act ~= "" and not act:find("^CLICK MilkSuite_") then
                local ok2, e = pcall(What, act)
                if ok2 then Put(k, e) end
            end
        end
    end
    -- And the game's list of bindings, for keys not covered above.
    if GetNumBindings and GetBinding then
        for i = 1, GetNumBindings() do
            local cmd = GetBinding(i)
            if type(cmd) == "string" and not cmd:find("^HEADER_") then
                local k1, k2
                if GetBindingKey then k1, k2 = GetBindingKey(cmd) end
                if (k1 and not keys[k1]) or (k2 and not keys[k2]) then
                    local ok, e = pcall(What, cmd)
                    if ok and e then Put(k1, e); Put(k2, e) end
                end
            end
        end
    end
    return { who = (UnitName and UnitName("player") or "?"), at = time(), n = count, keys = keys }
end

-- Keep the list: at logout, a few seconds after you log in, and when a key binding changes. The game writes
-- it to the saved file at logout or /reload, where the app reads it.
function Binds.Save()
    if not D.db then return nil end
    local ok, b = pcall(Binds.Snapshot)
    if ok and b then D.db.binds = b; return b end
end
local pending = false
local function SaveSoon()
    if pending then return end
    pending = true
    local function go() pending = false; if not (InCombatLockdown and InCombatLockdown()) then Binds.Save() end end
    if C_Timer and C_Timer.After then C_Timer.After(2, go) else go() end
end
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGOUT")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("UPDATE_BINDINGS")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then Binds.Save() else SaveSoon() end
end)

-- /streamdock binds: save them now and say how many.
function Binds.Report()
    local b = Binds.Save()
    local Suite = MilkSuite
    local msg = b and ("Stream Dock: saved " .. (b.n or 0) .. " key bindings. Type /reload so the MilkSuite Log app can read them.")
        or "Stream Dock: couldn't read your key bindings."
    if Suite and Suite.Print then Suite:Print(msg) else print(msg) end
end
