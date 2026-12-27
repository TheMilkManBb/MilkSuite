-- Finder 2.4.2: the game answers RequestLoadItemDataByID with ITEM_DATA_LOAD_RESULT (not
-- GET_ITEM_INFO_RECEIVED); names that arrive without any answer are swept up; items the game
-- says it doesn't have are asked about twice, then left; and the progress line reaches 100%.
-- lua5.1 test_finder_answers.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

local ITEMS = { [1] = 2, [5] = 4, [9] = 9, [12] = 0 }
local NAMES = { [1] = "Worn Shortsword", [5] = "Simple Robe", [9] = "Recipe: Fire Oil" }   -- 12: the server has no such item
local loaded, asked = {}, {}
COMBAT = false
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = function(id) id = tonumber(id); if ITEMS[id] then return id, "", "", "", 134400, ITEMS[id], 0 end end
C_Item.GetItemInfo = function(id) id = tonumber(id); if loaded[id] then return NAMES[id] end end
C_Item.IsItemDataCachedByID = function(id) return loaded[tonumber(id)] and true or false end
C_Item.RequestLoadItemDataByID = function(id) asked[id] = (asked[id] or 0) + 1 end

LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
local FD, db = MilkSuite_Finder, MilkSuite_FinderDB
FD.MAX_ID, FD.MARGIN, FD.STEP = 20, 0, 1000      -- a small game, so the walk ends at once
for _ = 1, 10 do Tick(0.05) end
check(db.fill.done, "walked every item number")
check(asked[1] and asked[5] and asked[9] and asked[12], "asked the server about each item")

-- the server's answers: the new kind of event only
loaded[1] = true; Fire("ITEM_DATA_LOAD_RESULT", 1, true)
check(db.names[1] == "Worn Shortsword", "a name answered with ITEM_DATA_LOAD_RESULT is stored")
loaded[5] = true                                  -- arrives with no event at all
for _ = 1, 40 do Tick(0.05) end
check(db.names[5] == "Simple Robe", "a name that came with no answer is picked up within a couple of seconds")
Fire("ITEM_DATA_LOAD_RESULT", 12, false)
check((db.none[12] or 0) == 1, "\"no such item\" is counted")
for _ = 1, 40 do Tick(0.05) end
Fire("ITEM_DATA_LOAD_RESULT", 12, false)
local before = asked[12]
for _ = 1, 400 do Tick(0.05) end
check(asked[12] == before, "after two \"no such item\" answers it stops asking (" .. before .. " asks)")
-- 9 never answers: asked FD.TRIES times, then counted as quiet
for _ = 1, 1200 do Tick(0.05) end
check(asked[9] == FD.TRIES, "an item that never answers is asked " .. FD.TRIES .. " times (" .. tostring(asked[9]) .. ")")
local pct, line = FD.ProgressText()
check(pct == "66%" and line:find("didn't answer for 1"), "it says one didn't answer: " .. pct .. " " .. line)
loaded[9] = true; Fire("ITEM_DATA_LOAD_RESULT", 9, true)
pct, line = FD.ProgressText()
check(pct == "100%" and line == "Finished: 3 items ready to search", "then: " .. pct .. " " .. line)
check(#ERRORS == 0, "no Lua errors" .. (#ERRORS > 0 and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
