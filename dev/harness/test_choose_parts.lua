-- 2.3.0: parts you didn't install don't show up in the game, except in the
-- "All MilkSuite addons" list.
-- lua5.1 test_choose_parts.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
UnitName = function() return "Milkman" end
-- Whatsit4 and FrameTune weren't ticked in the app; GoldTrail is installed but turned off
NOT_INSTALLED.MilkSuite_Whatsit = true; ADDON_ENABLED.MilkSuite_Whatsit = false
NOT_INSTALLED.MilkSuite_FrameTune = true; ADDON_ENABLED.MilkSuite_FrameTune = false
ADDON_ENABLED.MilkSuite_GoldTrail = false
local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(1.5)
check(#ERRORS == 0, "loads with no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
local inst = table.concat(Suite:InstalledParts(), ",")
check(not inst:find("whatsit") and not inst:find("frametune") and inst:find("gold"), "installed parts: " .. inst)

local function Visible(pattern)
  for _, o in ipairs(ALL_TEXT) do
    if tostring(o._text):find(pattern) and (not o.IsVisible or o:IsVisible()) then return o end
  end
end
Slash("/milk general"); Tick(0.6)
check(not Visible("Whatsit4") and not Visible("FrameTune"), "General doesn't list the parts you don't have")
check(Visible("^|cff888888GoldTrail|r$") ~= nil, "a part that's installed but turned off is still listed, so you can turn it on")
check(not Visible("/whatsit") and not Visible("/ft"), "nor their chat commands")
check(Visible("/gold") ~= nil, "the commands list has the parts you do have")
check(not SlashCmdList.MILKSUITE_OFF_WHATSIT and not SlashCmdList.MILKSUITE_OFF_FRAMETUNE, "no 'turned off' hint commands for missing parts")
check(SlashCmdList.MILKSUITE_OFF_GOLD ~= nil, "but there is one for GoldTrail (turned off)")

Slash("/milk addons"); Tick(0.6)
check(Visible("^All MilkSuite addons$") ~= nil, "the All addons tab opens")
check(Visible("^MilkTable") ~= nil and Visible("Add it with the MilkSuite app") ~= nil, "MilkTable is listed, with how to get it")
local n = 0
for _, key in ipairs(Suite.MODULE_ORDER) do if Visible("^" .. Suite.MODULE_ADDONS[key].title:gsub("%p", "%%%0") .. "$") then n = n + 1 end end
check(n == #Suite.MODULE_ORDER, "it lists every part (" .. n .. ")")
local adds = 0
for _, o in ipairs(ALL_TEXT) do if tostring(o._text):find("Add it with the MilkSuite app") and o:IsVisible() then adds = adds + 1 end end
check(adds == 2, "the two you don't have say 'Add it with the MilkSuite app' (" .. adds .. ")")
check(not Visible("Extras") and not Visible("Arcade"), "the secret isn't on it")

PRINTED = {}
local oldPrint = Suite.Print
Suite.Print = function(_, m) PRINTED[#PRINTED + 1] = m end
Slash("/milk whatsit")
check(PRINTED[1] and PRINTED[1]:find("unknown option"), "/milk whatsit: unknown, since you don't have it")
PRINTED = {}
Slash("/milk help")
local helpTabs = PRINTED[2] or ""
check(not helpTabs:find("whatsit") and helpTabs:find("addons"), "help lists only your tabs: " .. helpTabs)
Suite.Print = oldPrint

-- the app's Parts page reads the same one-liner from each part's .toc
local same = 0
for _, key in ipairs(Suite.MODULE_ORDER) do
  local m = Suite.MODULE_ADDONS[key]
  local f = io.open(arg[1] .. "/" .. m.addon .. "/" .. m.addon .. ".toc")
  local toc = f and f:read("*a") or ""
  if f then f:close() end
  local line = toc:match("## X%-MilkSuite%-About:%s*([^\r\n]-)%s*[\r\n]")
  if line == m.about then same = same + 1 else out("  " .. m.addon .. ": " .. tostring(line) .. " vs " .. m.about) end
end
check(same == #Suite.MODULE_ORDER, "every part's .toc has the same short description as the game (" .. same .. ")")
check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
