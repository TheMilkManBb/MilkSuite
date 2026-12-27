-- Emote bar: the part loads, is registered everywhere, and shows its button.
-- lua5.1 test_emotes_part.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.1)
check(#ERRORS == 0, "loads with no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))

local db = MilkSuite_EmotesDB
check(type(db) == "table", "MilkSuite_EmotesDB exists")
db = db or { chosen = {} }
local want = { "WAVE", "DANCE", "BOW", "LAUGH", "CHEER", "THANK", "SALUTE", "HUG" }
local same = type(db.chosen) == "table" and #db.chosen == #want
for i, t in ipairs(want) do if not db.chosen or db.chosen[i] ~= t then same = false end end
check(same, "starts with the default eight emotes")
check(db.style == "bar" and db.perRow == 4, "bar style, 4 a row")

check(Suite.MODULE_ADDONS.emotes and Suite.MODULE_ADDONS.emotes.addon == "MilkSuite_Emotes", "the core lists the part")
local inOrder = false
for _, k in ipairs(Suite.MODULE_ORDER) do if k == "emotes" then inOrder = true end end
check(inOrder, "Emote bar has a tab")
local declared = false
for _, d in ipairs(Suite.DATA) do if d.var == "MilkSuite_EmotesDB" and d.module == "emotes" then declared = true end end
check(declared, "the core keeps the data safe (Suite.DATA)")
local toc = ReadToc("MilkSuite_Emotes")
check(toc.fields["X-MilkSuite-About"] == Suite.MODULE_ADDONS.emotes.about, "About line matches the core")
check(Suite.MODULE_ADDONS.emotes.about == "A small button with your favourite emotes, as a bar or a wheel.", "About text")
check(not toc.fields.SavedVariables, "the part declares no saved tables itself")
local core = ReadToc("MilkSuite")
check(core.fields.SavedVariables:find("MilkSuite_EmotesDB", 1, true) ~= nil, "core TOC declares MilkSuite_EmotesDB")
check(core.fields["X-MilkSuite-Parts"]:find("MilkSuite_Emotes", 1, true) ~= nil, "core TOC lists the part")

local b = _G.MilkSuite_EmoteButton
check(b and b:IsShown(), "the emote button is on screen")

Slash("/milk emotes")
check(MilkSuiteFrame and MilkSuiteFrame:IsShown() and Suite.db.lastTab == "emotes", "/milk emotes opens the tab")
MilkSuiteFrame:Hide()
Slash("/emotebar")
check(MilkSuiteFrame:IsShown() and Suite.db.lastTab == "emotes", "/emotebar opens it too")
MilkSuiteFrame:Hide()
Slash("/emotes")
check(MilkSuiteFrame:IsShown(), "/emotes opens it")
check(SLASH_MILKSUITE_EMOTES1 ~= "/em" and SLASH_MILKSUITE_EMOTES2 ~= "/em", "leaves the game's own /em alone")

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
