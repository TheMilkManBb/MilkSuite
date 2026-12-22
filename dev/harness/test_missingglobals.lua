-- The real client removed many old global functions (GetItemInfo, GetSpellInfo,
-- SendChatMessage...). Some addons put them back, which hides mistakes. This runs
-- MilkSuite with none of them, like a player who has no such addon.
dofile(arg[2] .. "/mockwow.lua")
UnitName = function() return "Milkman" end
SHIFT = true
IsShiftKeyDown = function() return SHIFT end
local TIPCB
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) TIPCB = fn end }
Enum = Enum or {}; Enum.TooltipDataType = { Item = 0 }
C_Item = C_Item or {}
C_Item.GetItemInfo = function(id) return "Item" .. id, "|Hitem:" .. id .. "|h[Item" .. id .. "]|h", 1 end
C_Spell = C_Spell or {}
C_Spell.GetSpellName = function(id) return id == 999001 and "Teleport: Orgrimmar" or "Some Spell" end
local SAID = {}
C_ChatInfo.SendChatMessage = function(...) SAID[#SAID + 1] = { ... } end
local READY = false
C_TradeSkillUI = { GetAllRecipeIDs = function() return { 1 } end, IsTradeSkillReady = function() return READY end,
  GetRecipeInfo = function() return { learned = true, name = "Light Leather" } end,
  GetRecipeSchematic = function() return { outputItemID = 2318, reagentSlotSchematics = { { reagents = { { itemID = 2934 } } } } } end }
for _, n in ipairs({ "GetItemInfo", "GetItemInfoInstant", "GetItemIcon", "GetItemCount", "GetItemQualityColor", "GetSpellInfo",
  "GetSpellTexture", "GetSpellLink", "GetSpellCooldown", "SendChatMessage", "UnitAura", "UnitBuff", "UnitDebuff", "GetContainerItemInfo",
  "GetContainerItemLink", "GetContainerNumSlots", "IsAddOnLoaded", "GetAddOnInfo", "GetNumAddOns", "LoadAddOn", "EnableAddOn", "DisableAddOn",
  "GetNumTradeSkills", "GetTradeSkillInfo", "InterfaceOptions_AddCategory" }) do _G[n] = nil end

local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.6)

local fails = 0
local out = function(s) io.stdout:write(s .. "\n") end
local function check(c, w) if not c then fails = fails + 1 end; out((c and "ok:   " or "FAIL: ") .. w) end
local function try(w, fn, ...)
  local ok, e = pcall(fn, ...)
  if not ok then fails = fails + 1; out("FAIL: " .. w .. ": " .. tostring(e)) end
end

local lines = {}
local tip = { AddLine = function(_, t) lines[#lines + 1] = t end, Show = function() end }
try("Shift over Ruined Leather Scraps", TIPCB, tip, { id = 2934 })
check(table.concat(lines, "\n"):find("Item2318"), "Whatsit4: Ruined Leather Scraps lists Light Leather")
for i = #CHAT, 1, -1 do CHAT[i] = nil end
try("scan", Slash, "/whatsit scan")
check(table.concat(CHAT, "\n"):find("recipe list first"), "Whatsit4: scan with nothing open says to open a recipe list")
READY = true
try("scan", Slash, "/whatsit scan")
check(table.concat(CHAT, "\n"):find("Scanned 1 known"), "Whatsit4: scan with a recipe list open works")

IsInGroup = function() return true end
MilkSuite_ThreatDB.channel = "PARTY"
-- the real sender is a local function: find it through the functions that use it
local Send, seen = nil, {}
local function Find(fn)
  if Send or seen[fn] then return end
  seen[fn] = true
  for i = 1, 60 do
    local n, v = debug.getupvalue(fn, i)
    if not n then break end
    if n == "Send" then Send = v elseif type(v) == "function" then Find(v) end
  end
end
for _, v in pairs(Suite.modules.threat) do if type(v) == "function" then Find(v) end end
for _, fr in ipairs(AllFrames()) do for _, v in pairs(fr._scripts) do if type(v) == "function" then Find(v) end end end
check(Send, "found the sender")
if Send then try("send", Send, "Leeroy pulled!") end
check(#SAID > 0 and SAID[1][2] == "PARTY", "Threat Callouts: sends to party chat (" .. #SAID .. ")")

local J = Suite.modules.journey.MMJ
J.pendingSpell = nil
J.db.points[1] = J.db.points[1] or { 1, 50, 50, 0 }
try("teleport cast", J.UNIT_SPELLCAST_SUCCEEDED, J, "player", "x", 999001)
check(J.pendingSpell and J.pendingSpell.kind == "portal" and J.pendingSpell.name == "Teleport: Orgrimmar", "Journey: knows a teleport by its name")

-- GoldTrail's page needs animations, which this mock lacks (test_gold.lua opens it)
for k in pairs(Suite.modules) do if k ~= "gold" then try("open " .. k, function() Suite:Open(k); Tick(0.6) end) end end
for k, v in pairs(Suite.errors) do out("  " .. k .. " = " .. tostring(v)) end
for _, e in ipairs(ERRORS) do out("  " .. e) end
out(fails == 0 and #ERRORS == 0 and next(Suite.errors) == nil and "ALL GOOD" or ("PROBLEMS: " .. fails))
