-- Stream Dock: the part in the game. Its own switch and strip, what the strip carries,
-- the session's per-hour figures, its key bindings (never set in combat) and its place
-- beside the Mini Screen strip.
-- lua5.1 test_dockpart.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local Decode = dofile(arg[2] .. "/strip_decode.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

local function Record(o)
    o.SetColorTexture = function(t, r, g, b) t._rgb = { r, g, b } end
    o.SetSize = function(t, w, h) t._w, t._h = w, h end
    o.SetPoint = function(t, ...) t._pt = { ... } end
    o.ClearAllPoints = function(t) t._pt = nil end
    return o
end
local realCreate = CreateFrame
CreateFrame = function(...)
    local f = Record(realCreate(...))
    local ct = f.CreateTexture
    f.CreateTexture = function(self, ...) return Record(ct(self, ...)) end
    return f
end
function GetPhysicalScreenSize() return 1920, 1080 end

-- The game's state, as the fakes report it.
MONEY = 50000
LEVEL, XP, XPMAX, RESTED = 20, 1000, 4000, 2500
MAIL = false
DURABILITY = { [1] = { 40, 50 }, [5] = { 90, 100 }, [16] = { 10, 80 } }
HEARTH_COUNT, HEARTH_START, HEARTH_DUR = 1, 0, 0
FPS, NET_HOME, NET_WORLD = 59.6, 48, 61
FRIENDS, GUILD = 3, 7
COMBAT = false
BINDS = {}
function GetMoney() return MONEY end
function UnitLevel() return LEVEL end
function UnitXP() return XP end
function UnitXPMax() return XPMAX end
function GetXPExhaustion() return RESTED end
function HasNewMail() return MAIL end
function GetInventoryItemDurability(slot) local d = DURABILITY[slot]; if d then return d[1], d[2] end end
function GetItemCount(id) if id == 6948 then return HEARTH_COUNT end return 0 end
function GetItemCooldown(id) return HEARTH_START, HEARTH_DUR, 1 end
function GetBindLocation() return "Goldshire" end
function GetFramerate() return FPS end
function GetNetStats() return 0, 0, NET_HOME, NET_WORLD end
-- Like the real game: friend and guild counts read 0 until something asks the server for the lists.
ASKED_F, ASKED_G, BN_ON = false, false, 2
C_FriendList = { GetNumOnlineFriends = function() return ASKED_F and FRIENDS or 0 end, ShowFriends = function() ASKED_F = true end }
function BNGetNumFriends() return 6, BN_ON end
function IsInGuild() return GUILD > 0 end
function GetNumGuildMembers() if not ASKED_G then return 0, 0 end return 20, GUILD end
C_GuildInfo = { GuildRoster = function() ASKED_G = true end }
function InCombatLockdown() return COMBAT end
function SetOverrideBinding(owner, prio, key, action) BINDS[key] = action end
function SetOverrideBindingClick(owner, prio, key, button) BINDS[key] = "CLICK " .. button end
function ClearOverrideBindings() BINDS = {} end
C_Container = { GetContainerNumSlots = function(b) return b == 0 and 16 or (b == 1 and 10 or 0) end,
    GetContainerItemInfo = function(b, s) if b == 0 and s <= 4 then return { itemID = 117, stackCount = 1, quality = 1 } end end }
function GetInventoryItemID() return nil end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.1)
check(#ERRORS == 0, "loads with no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))

-- A part like every other, its settings kept safe.
local db = MilkSuite_DockDB or {}
check(type(MilkSuite_DockDB) == "table", "MilkSuite_DockDB exists")
check(db.on == false and db.corner == "TOPLEFT" and db.block == 3, "starts off, top left, 3-pixel dots")
check(Suite.MODULE_ADDONS.dock and Suite.MODULE_ADDONS.dock.addon == "MilkSuite_Dock", "the core lists the part")
local inOrder = false
for _, k in ipairs(Suite.MODULE_ORDER) do if k == "dock" then inOrder = true end end
check(inOrder, "Stream Dock has its own tab")
local declared = false
for _, d in ipairs(Suite.DATA) do if d.var == "MilkSuite_DockDB" and d.module == "dock" then declared = true end end
check(declared, "the core keeps its settings safe (Suite.DATA)")
local toc, core = ReadToc("MilkSuite_Dock"), ReadToc("MilkSuite")
check(not toc.fields.SavedVariables and toc.fields.Dependencies == "MilkSuite", "the part declares no saved tables and needs only the core")
check(core.fields.SavedVariables:find("MilkSuite_DockDB", 1, true) and core.fields["X-MilkSuite-Parts"]:find("MilkSuite_Dock", 1, true), "core TOC declares its table and lists it")
check(toc.fields["X-MilkSuite-About"] == Suite.MODULE_ADDONS.dock.about, "About line matches the core")
local hist = io.open(arg[2] .. "/../saved-variables-history.txt"):read("*a")
check(hist:find("MilkSuite_DockDB", 1, true) ~= nil, "saved-variables-history lists it")

local D = _G.MilkSuite_Dock
local strip = _G.MilkSuite_DockStrip
check(D and strip, "the part and its strip frame exist")
check(not strip:IsShown(), "no strip while it's off")
check(next(BINDS) == nil, "no key bindings while it's off")

-- Turn it on.
Suite.modules.dock.SetEnabled(true)
Tick(0.3)
check(strip:IsShown(), "turning it on shows the strip")
local function Blocks() local t = {}; for i = 1, 192 do local c = D.tex[i]._rgb; t[i] = { math.floor(c[1] * 3 + 0.5), math.floor(c[2] * 3 + 0.5), math.floor(c[3] * 3 + 0.5) } end return t end
local function Six(b) return b[1] * 16 + b[2] * 4 + b[3] end
local b = Blocks()
check(Six(b[1]) == 15 and Six(b[2]) == 48 and Six(b[3]) == 12 and Six(b[4]) == 51, "its own sync colours, not Mini Screen's")

-- What it carries.
local function U(t, i, n) local v = 0; for k = 0, n - 1 do v = v * 256 + t[i + k] end return v end
local function Parse(bytes)
    local r, i = {}, 1
    while i <= #bytes do
        local ty = bytes[i]
        if ty == 1 then r.flags = bytes[i + 1]; i = i + 2
        elseif ty == 2 then r.gold = U(bytes, i + 1, 4); i = i + 5
        elseif ty == 3 then r.free, r.total = U(bytes, i + 1, 2), U(bytes, i + 3, 2); i = i + 5
        elseif ty == 4 then r.level, r.xp, r.max, r.rested = bytes[i + 1], U(bytes, i + 2, 4), U(bytes, i + 6, 4), U(bytes, i + 10, 4); i = i + 14
        elseif ty == 5 then r.secs, r.goldDelta, r.xpGained = U(bytes, i + 1, 3), U(bytes, i + 4, 4) - 2147483648, U(bytes, i + 8, 4); i = i + 12
        elseif ty == 6 then r.hearth = U(bytes, i + 1, 2); i = i + 3
        elseif ty == 7 then r.dur = bytes[i + 1]; i = i + 2
        elseif ty == 8 then r.ms, r.fps = U(bytes, i + 1, 2), bytes[i + 3]; i = i + 4
        elseif ty == 9 then r.friends, r.guild = bytes[i + 1], bytes[i + 2]; i = i + 3
        elseif ty == 10 then local len = bytes[i + 2]; local s = {}; for k = 1, len do s[k] = string.char(bytes[i + 2 + k]) end; r["text" .. bytes[i + 1]] = table.concat(s); i = i + 3 + len
        elseif ty == 11 then r.keys = bytes[i + 1]; i = i + 2
        else r.bad = ty; break end
    end
    return r
end
local function Now() Tick(1.1); local seq, bytes, ok = Decode(Blocks()); return Parse(bytes), ok, seq end
local r, ok, seq0 = Now()
check(ok and not r.bad, "a whole, readable frame")
-- The sample the app's test reads (seq, payload as hex, the 4 rows of block levels).
if arg[3] then
    local f = assert(io.open(arg[3], "w"))
    local _, bytes = Decode(Blocks())
    local hex = {}
    for _, x in ipairs(bytes) do hex[#hex + 1] = string.format("%02x", x) end
    f:write(seq0, "\n", table.concat(hex), "\n")
    local bl = Blocks()
    for row = 0, 3 do
        local line = {}
        for col = 1, 48 do local c = bl[row * 48 + col]; line[#line + 1] = c[1] .. c[2] .. c[3] end
        f:write(table.concat(line, " "), "\n")
    end
    f:close()
end
check(r.gold == 50000, "gold")
check(r.free == 22 and r.total == 26, "free and total bag slots (not what's in them)")
check(r.level == 20 and r.xp == 1000 and r.max == 4000 and r.rested == 2500, "level, XP, XP to level and rested XP")
check(r.flags == 0, "no new mail")
check(r.dur == 12, "lowest durability: 10 of 80 is 12% (rounded down)")
check(r.hearth == 0 and r.text1 == "Goldshire", "hearthstone ready, bound to Goldshire")
check(r.ms == 61 and r.fps == 60, "latency and FPS")
check(r.friends == 3 + 2 and r.guild == 7, "friends (game and Battle.net) and guild online, after asking the server: " .. tostring(r.friends) .. " " .. tostring(r.guild))
check(r.keys == 1, "keys are set up")

-- The counts change as people log on and off: it asks again now and then.
ASKED_F, ASKED_G, FRIENDS, GUILD = false, false, 4, 9
Tick(31); Tick(0.3)
r = Now()
check(r.friends == 4 + 2 and r.guild == 9, "it asks for the lists again every half minute: " .. tostring(r.friends) .. " " .. tostring(r.guild))

MAIL = true; HEARTH_START, HEARTH_DUR = GetTime() - 600, 3600
Fire("UPDATE_PENDING_MAIL")
r = Now()
check(r.flags % 2 == 1, "new mail lights up")
check(r.hearth >= 2995 and r.hearth <= 3000, "hearthstone cooldown left, in seconds: " .. tostring(r.hearth))
HEARTH_COUNT = 0
r = Now()
check(r.hearth == 65535, "no hearthstone in the bags")

-- This session: gold and XP gained, XP counted across a level up.
MONEY = 80000; XP = 3500
Fire("PLAYER_MONEY"); Fire("PLAYER_XP_UPDATE", "player")
r = Now()
check(r.goldDelta == 30000 and r.xpGained == 2500, "gold and XP made this session")
LEVEL, XP, XPMAX = 21, 300, 4500
Fire("PLAYER_LEVEL_UP", 21); Fire("PLAYER_XP_UPDATE", "player")
r = Now()
check(r.xpGained == 2500 + 500 + 300, "a level up doesn't lose the XP: " .. tostring(r.xpGained))
MONEY = 20000; Fire("PLAYER_MONEY")
r = Now()
check(r.goldDelta == -30000, "spending shows as a loss")
check(r.secs >= 4, "session time counts up: " .. tostring(r.secs))

-- Key bindings: spare combinations, the game's own actions, never set in combat.
check(BINDS["CTRL-SHIFT-F1"] == "CLICK MilkSuite_DockHearth", "F1 uses the hearthstone through its own button")
local hb = _G.MilkSuite_DockHearth
check(hb and hb:GetAttribute("type") == "item" and hb:GetAttribute("item") == "item:6948", "that button uses the Hearthstone item")
check(BINDS["CTRL-SHIFT-F2"] == "TOGGLECHARACTER0" and BINDS["CTRL-SHIFT-F3"] == "INTERACTTARGET", "F2 character info, F3 interact")
check(BINDS["CTRL-SHIFT-F4"] == "TOGGLEWORLDMAP" and BINDS["CTRL-SHIFT-F5"] == "OPENALLBAGS" and BINDS["CTRL-SHIFT-F6"] == "SCREENSHOT", "F4 map, F5 bags, F6 screenshot")
-- MilkSuite's own pages: one spare key each (F13-F24, keys no keyboard has, so nothing of yours is in the way).
local PARTS = { "general", "threat", "buffer", "manager", "journey", "meme", "gold", "whatsit", "frametune", "bagsort", "journal", "finder",
    "emotes", "screen", "dock", "milktable" }
local allBound = true
for i, key in ipairs(PARTS) do
    local combo = (i <= 12 and "CTRL-SHIFT-F" .. (12 + i)) or ("SHIFT-F" .. (i))
    if BINDS[combo] ~= "CLICK MilkSuite_DockPart" .. i then allBound = false; print("  missing " .. combo .. " for " .. key) end
end
check(allBound, "each MilkSuite page has its key: Ctrl+Shift+F13-F24, then Shift+F13-F16")
for combo in pairs(BINDS) do if combo:find("ALT") then check(false, "never Alt: " .. combo) end end
local toggled, printed = {}, {}
local realToggle, realState, realPrint = Suite.Toggle, Suite.ModuleAddonState, Suite.Print
Suite.Toggle = function(_, tab) toggled[#toggled + 1] = tab end
Suite.Print = function(_, msg) printed[#printed + 1] = msg end
Suite.ModuleAddonState = function(self, key) if key == "finder" then return { installed = false } end return realState(self, key) end
_G.MilkSuite_DockPart7:Click()
check(toggled[1] == "gold", "the GoldTrail key opens (or closes) GoldTrail's page")
_G.MilkSuite_DockPart1:Click()
check(toggled[2] == "general", "the MilkSuite key opens the main page")
local finderMod = Suite.modules.finder; Suite.modules.finder = nil
_G.MilkSuite_DockPart12:Click()
Suite.modules.finder = finderMod
check(#toggled == 2 and printed[1] and printed[1]:find("Finder") and printed[1]:find("installed"), "a part that isn't installed: says so instead")
local tableMsg
SlashCmdList.MILKTABLE = function(m) tableMsg = m or "" end
_G.MilkSuite_DockPart16:Click()
check(tableMsg == "", "the MilkTable key opens MilkTable")
SlashCmdList.MILKTABLE = nil
_G.MilkSuite_DockPart16:Click()
check(printed[2] and printed[2]:find("MilkTable"), "no MilkTable: says so")
-- A key press reaches a button as a press down (and sometimes a release too): the page opens once, not open-then-shut.
local P = _G.MilkSuite_DockPart7
check(P._clicks and P._clicks.AnyDown, "page buttons answer the key going down (the way WoW sends bound keys now)")
local n0 = #toggled
P:GetScript("OnClick")(P, "LeftButton", true); P:GetScript("OnClick")(P, "LeftButton", false)
check(#toggled == n0 + 1, "a press down then up opens the page once: " .. (#toggled - n0))
Tick(1)
P:GetScript("OnClick")(P, "LeftButton", false)
check(#toggled == n0 + 2, "a release alone (older clients) still opens it")
Suite.Toggle, Suite.ModuleAddonState, Suite.Print = realToggle, realState, realPrint

COMBAT = true
Suite.modules.dock.SetEnabled(false)
check(BINDS["CTRL-SHIFT-F1"] ~= nil, "in combat the bindings wait")
COMBAT = false; Fire("PLAYER_REGEN_ENABLED")
check(next(BINDS) == nil and not strip:IsShown(), "after combat, turning it off clears them and hides the strip")
COMBAT = true
Suite.modules.dock.SetEnabled(true); Tick(0.3)
check(next(BINDS) == nil, "turning it on in combat waits too")
r = Now()
check(r.keys == 0, "and says the keys aren't ready yet")
COMBAT = false; Fire("PLAYER_REGEN_ENABLED")
check(BINDS["CTRL-SHIFT-F2"] == "TOGGLECHARACTER0", "after combat they're set")

-- Place: beside the Mini Screen strip when both use the same corner.
local px = 768 / 1080 / 1
local function Y() return strip._pt and strip._pt[5] or 0 end
check(strip._pt and strip._pt[1] == "TOPLEFT" and math.abs(Y()) < 1e-6, "top left on its own")
MilkSuite_ScreenDB = { on = true, corner = "TOPLEFT", block = 4 }
D.Layout()
check(math.abs(Y() - -(4 * 4 + 3) * px) < 1e-6, "just below a Mini Screen strip in the same corner")
MilkSuite_ScreenDB.corner = "BOTTOMLEFT"; db.corner = "BOTTOMLEFT"; D.Layout()
check(math.abs(Y() - (4 * 4 + 3) * px) < 1e-6, "just above it in a bottom corner")
MilkSuite_ScreenDB.on = false; D.Layout()
check(math.abs(Y()) < 1e-6, "back in the corner when Mini Screen is off")

-- Pacing: quick while things change, once a second when quiet.
local function Seq() return select(1, Decode(Blocks())) end
Tick(1.1); local s0 = Seq(); Tick(0.3); local s1 = Seq()
check(s1 == s0, "quiet: no new frame within a third of a second")
Tick(0.8); check(Seq() ~= s1, "quiet: a new frame every second")
MONEY = 99999; Fire("PLAYER_MONEY"); local s2 = Seq(); Tick(0.3)
check(Seq() ~= s2, "a change shows within a third of a second")

-- Reload: the session carries on.
local saved = MilkSuite_DockDB
check(type(saved.sessions) == "table" and next(saved.sessions) ~= nil, "the session is kept for a /reload")

-- At the top level there's nothing left to go.
function GetMaxPlayerLevel() return 60 end
LEVEL, XP, XPMAX = 60, 0, 494000
Tick(1.1)
r = Now()
check(r.level == 60 and r.max == 0 and r.xp == 0, "at max level: no XP to go")
-- Your own key bindings, kept at logout or /reload, so a Game key button can fill in its name and icon.
local BINDINGS = {
    { "ACTIONBUTTON3", "3" },                 -- a spell on the main bar (the button's own slot: page 2 here)
    { "MULTIACTIONBAR1BUTTON2", "SHIFT-M" },  -- a mount
    { "MULTIACTIONBAR2BUTTON1", "CTRL-E" },   -- an item
    { "MULTIACTIONBAR4BUTTON5", "F", "ALT-F" },-- a macro, on two keys
    { "TOGGLEWORLDMAP", "M" },                -- a game action
    { "JUMP", "SPACE" },                      -- a game action with no icon of ours
    { "MULTIACTIONBAR3BUTTON9" },             -- no key: left out
    { "ACTIONBUTTON4", "4" },                 -- an empty slot: just the action's name
    { "BONUSACTIONBUTTON1", "CTRL-1" },       -- the pet bar: a pet ability
    { "BONUSACTIONBUTTON2", "CTRL-2" },       -- the pet bar: Attack (the game's own word and icon)
    { "SHAPESHIFTBUTTON1", "CTRL-3" },        -- the stance / form bar
}
function GetNumBindings() return #BINDINGS end
function GetBinding(i) local b = BINDINGS[i]; return b[1], "BINDING_HEADER_X", b[2], b[3] end
function GetBindingKey(cmd) for _, b in ipairs(BINDINGS) do if b[1] == cmd then return b[2], b[3] end end end
BINDING_NAME_TOGGLEWORLDMAP, BINDING_NAME_JUMP, BINDING_NAME_ACTIONBUTTON4 = "Toggle World Map", "Jump", "Action Button 4"
ActionButton3 = { action = 15 }
local ACTIONS = { [15] = { "spell", 133 }, [62] = { "summonmount", 7 }, [49] = { "item", 6948 }, [41] = { "macro", 2 } }
function GetActionInfo(slot) local a = ACTIONS[slot]; if a then return a[1], a[2] end end
function GetActionTexture(slot) if slot == 15 then return "Interface\\Icons\\Spell_Fire_FlameBolt" elseif ACTIONS[slot] then return 135000 + slot end end
function GetSpellInfo(id) if id == 133 then return "Fireball" end end
function GetItemInfo(id) if id == 6948 then return "Hearthstone" end end
function GetActionText(slot) if slot == 41 then return "Pull" end end
C_MountJournal = { GetMountInfoByID = function(id) if id == 7 then return "Swift Brown Horse", 458, 132261 end end }
-- Keys bound another way: a bar addon's buttons (by click, often as override bindings), and keys set to a spell,
-- item or macro by name. These never show in the game's list of bindings, so each key is asked about.
local OTHER = { Q = "CLICK BT4Button1:LeftButton", ["SHIFT-G"] = "SPELL Fireball", ["ALT-H"] = "ITEM Hearthstone",
    ["CTRL-Q"] = "MACRO Pull", ["CTRL-SHIFT-F1"] = "CLICK MilkSuite_DockHearth:LeftButton", ["ALT-CTRL-SHIFT-7"] = "CLICK ElvUI_Bar1Button7:LeftButton" }
function GetBindingAction(key, override)
    if OTHER[key] then return override and OTHER[key] or "" end
    for _, b in ipairs(BINDINGS) do if b[2] == key or b[3] == key then return b[1] end end
    return ""
end
BT4Button1 = { _state_type = "action", _state_action = 20 }
ElvUI_Bar1Button7 = { GetAttribute = function(_, a) if a == "action" then return 21 end end }
ACTIONS[20] = { "spell", 20572 }; ACTIONS[21] = { "item", 6948 }
local realTex = GetActionTexture
function GetActionTexture(slot) if slot == 20 then return 135726 end return realTex(slot) end
local realSpell = GetSpellInfo
function GetSpellInfo(id) if id == 20572 then return "Blood Fury" end if id == "Fireball" then return "Fireball", nil, 135812, nil, nil, nil, 133 end return realSpell(id) end
function GetSpellTexture(id) if id == "Fireball" or id == 133 then return 135812 end end
function GetItemInfoInstant(n) if n == "Hearthstone" then return 6948 end end
function GetMacroInfo(n) if n == "Pull" then return "Pull", 134400 end end
-- Newer clients: name, icon, isToken, isActive, autoCastAllowed, autoCastEnabled, spell.
function GetPetActionInfo(i)
    if i == 1 then return "Claw", 132140, false, false, true, true, 16827 end
    if i == 2 then return "PET_ACTION_ATTACK", "PET_ATTACK_TEXTURE", true end
end
PET_ACTION_ATTACK, PET_ATTACK_TEXTURE = "Attack", "Interface\\Icons\\Ability_GhoulFrenzy"
function GetShapeshiftFormInfo(i) if i == 1 then return 132276, true, true, 5487 end end
local realSpell2 = GetSpellInfo
function GetSpellInfo(id) if id == 5487 then return "Bear Form" end if id == 16827 then return "Claw" end return realSpell2(id) end
Fire("PLAYER_LOGOUT")
local B = MilkSuite_DockDB.binds
check(type(B) == "table" and type(B.keys) == "table" and B.who and B.at, "the key bindings are kept at logout")
local k = B and B.keys or {}
check(k["3"] and k["3"].n == "Fireball" and k["3"].i == "spell_fire_flamebolt" and k["3"].s == 133, "a spell: its name, icon and spell, from the button's real slot")
check(k["SHIFT-M"] and k["SHIFT-M"].n == "Swift Brown Horse" and k["SHIFT-M"].s == 458, "a mount: its name and spell")
check(k["CTRL-E"] and k["CTRL-E"].n == "Hearthstone" and k["CTRL-E"].t == 6948, "an item: its name and item")
check(k["F"] and k["F"].n == "Pull" and k["ALT-F"] and k["ALT-F"].n == "Pull", "a macro, on both its keys")
check(k["M"] and k["M"].n == "Toggle World Map" and k["M"].i == "inv_misc_map_01", "a game action: its name and a fitting icon")
check(k["SPACE"] and k["SPACE"].n == "Jump" and k["SPACE"].i == nil, "no icon of ours: just the name")
check(k["4"] and k["4"].n == "Action Button 4", "an empty slot: the action's name")
check(k["Q"] and k["Q"].n == "Blood Fury" and k["Q"].s == 20572, "a bar addon's button (Bartender and the like): what's on it: " .. tostring(k["Q"] and k["Q"].n))
check(k["ALT-CTRL-SHIFT-7"] and k["ALT-CTRL-SHIFT-7"].n == "Hearthstone" and k["ALT-CTRL-SHIFT-7"].t == 6948, "another bar addon's button, by its action")
check(k["SHIFT-G"] and k["SHIFT-G"].n == "Fireball" and k["SHIFT-G"].s == 133, "a key set to a spell by name")
check(k["ALT-H"] and k["ALT-H"].n == "Hearthstone" and k["ALT-H"].t == 6948, "a key set to an item by name")
check(k["CTRL-Q"] and k["CTRL-Q"].n == "Pull", "a key set to a macro by name")
check(k["CTRL-1"] and k["CTRL-1"].n == "Claw" and k["CTRL-1"].f == 132140 and k["CTRL-1"].s == 16827, "a pet ability: its name, icon number and spell")
check(k["CTRL-2"] and k["CTRL-2"].n == "Attack" and k["CTRL-2"].i == "ability_ghoulfrenzy", "the pet's Attack: the game's word and icon")
check(k["CTRL-3"] and k["CTRL-3"].n == "Bear Form" and k["CTRL-3"].f == 132276, "a stance or form")
check(k["F"].f == 135041, "a macro keeps its icon number, for the app to turn into a picture (a /sit macro with a campfire)")
check(k["CTRL-Q"].f == 134400, "a key set to a macro by name: its icon number too")
check(k["CTRL-SHIFT-F1"] == nil, "MilkSuite's own keys are left out")
local n = 0; for _ in pairs(k) do n = n + 1 end
check(n == 16, "only keys that are bound: " .. n)
check(type(MilkSuite_DockDB.binds.n) == "number" and MilkSuite_DockDB.binds.n == 16, "and how many, for the app to show")

-- Saved as you play too (in case anything goes wrong at logout), and on demand.
MilkSuite_DockDB.binds = nil
Fire("UPDATE_BINDINGS"); Tick(3); RunTimers()
check(MilkSuite_DockDB.binds and MilkSuite_DockDB.binds.n == 16, "changing a key binding saves the list again")
MilkSuite_DockDB.binds = nil
CHAT = {}
SlashCmdList.MILKSUITE_DOCK("binds")
check(MilkSuite_DockDB.binds and MilkSuite_DockDB.binds.n == 16, "/streamdock binds saves them now")
check((CHAT[#CHAT] or ""):find("16", 1, true) and (CHAT[#CHAT] or ""):find("/reload", 1, true), "and says how many, and to /reload so the app sees them: " .. tostring(CHAT[#CHAT]))

out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
