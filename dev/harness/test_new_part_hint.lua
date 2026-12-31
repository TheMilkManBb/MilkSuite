-- A part the game hasn't found yet (a new folder added while WoW was running: a /reload doesn't
-- find new addons) still answers its command, saying to restart the game.
-- lua5.1 test_new_part_hint.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
NOT_INSTALLED["MilkSuite_Prices"] = true
ADDON_ENABLED["MilkSuite_Prices"] = false
local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.1)
check(#ERRORS == 0, "loads with no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
check(Suite.modules.prices == nil, "Price Check isn't loaded")
local cmd
for k, v in pairs(SlashCmdList) do
    for i = 1, 3 do if _G["SLASH_" .. k .. i] == "/prices" then cmd = v end end
end
check(cmd ~= nil, "/prices still answers")
CHAT = {}
if cmd then cmd("") end
local said = table.concat(CHAT, "\n")
check(said:find("Price Check", 1, true) and said:find("quit", 1, true) and said:find("/reload", 1, true), "and says to quit WoW and start it again: " .. said)
-- A part that is found but turned off keeps its own hint.
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
