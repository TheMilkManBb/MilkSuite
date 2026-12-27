-- Emote bar: the game's emote list, the chosen list, doing an emote.
-- lua5.1 test_emotes_list.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

-- the game's emotes (number 3 is missing on this client)
local LIST = { "WAVE:/wave", "DANCE:/dance", nil, "BURP:/burp", "HUG:/hug", "BOW:/bow" }
for i = 1, 6 do
  if LIST[i] then
    local t, c = LIST[i]:match("^(.-):(.*)$")
    _G["EMOTE" .. i .. "_TOKEN"] = t; _G["EMOTE" .. i .. "_CMD1"] = c
  end
end
local DONE = {}
DoEmote = function(t, who) DONE[#DONE + 1] = t end
MilkSuite_EmotesDB = { chosen = { "WAVE", "NOPE", "HUG" }, style = "bar", perRow = 4 }

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
local EM = MilkSuite_EmoteBar
check(EM.All and EM.Do and EM.Picture and EM.Chosen, "the list functions are there")
if not EM.All then out(fails .. " FAILED"); os.exit(1) end

local all = EM.All()
local names = {}
for i, e in ipairs(all) do names[i] = e.name end
check(table.concat(names, ",") == "Bow,Burp,Dance,Hug,Wave", "every emote, A-Z, gap skipped: " .. table.concat(names, ","))
check(all[1].token == "BOW" and all[1].cmd == "/bow", "with its token and command")

EM.Do("WAVE")
check(DONE[1] == "WAVE", "doing an emote asks the game to do it")
EM.Do("NOPE")
check(#DONE == 1, "an emote this game doesn't have does nothing")

local chosen = EM.Chosen()
check(#chosen == 2 and chosen[1] == "WAVE" and chosen[2] == "HUG", "a saved emote this game lacks is left out")
check(MilkSuite_EmotesDB.chosen[2] == "NOPE", "but kept in the saved list")

local file, l, r, t, b, drawn = EM.Picture("WAVE")
check(file and file:find("Emotes", 1, true) and drawn == true and l == 0, "Wave has its own picture")
local f2, _, _, _, _, d2 = EM.Picture("BURP")
check(f2 == file and d2 == false, "Burp uses the speech bubble")
check(EM.Letter("BURP") == "B", "with its first letter")

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
