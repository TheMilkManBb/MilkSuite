-- Finder: remembers the items you've come across.
-- lua5.1 test_finder_seen.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

local NAMES = { [5] = "Simple Robe", [9] = "Recipe: Fire Oil", [777] = "Shiny Ring", [31] = "Banked Bar" }
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = function(id) id = tonumber(id); if NAMES[id] then return id, "", "", "", 1, 4, 0 end end
C_Item.GetItemInfo = function(id) id = tonumber(id); return NAMES[id] end
C_Item.RequestLoadItemDataByID = function() end
-- bags: 0 holds item 5; bank (-1) holds item 31
local BAGS = { [0] = { 5 }, [-1] = { 31 } }
C_Container = {
  GetContainerNumSlots = function(b) return BAGS[b] and #BAGS[b] or 0 end,
  GetContainerItemID = function(b, s) return BAGS[b] and BAGS[b][s] end,
}
local CBS = {}
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) CBS[#CBS + 1] = fn end }
Enum = Enum or {}; Enum.TooltipDataType = Enum.TooltipDataType or { Item = 0 }

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
local FD = MilkSuite_Finder
local db = MilkSuite_FinderDB
check(FD.Saw ~= nil, "FD.Saw is there")

check(db.seen[5] == true, "an item in your bags at login counts as seen")
BAGS[0][2] = 9; BAGS[0][1] = nil
Fire("BAG_UPDATE_DELAYED")
check(db.seen[9] == true, "a new item in your bags is seen")
BAGS[0] = {}

Fire("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:777::::::::60:::::|h[Shiny Ring]|h|r.")
check(db.seen[777] == true, "an item in a loot message is seen")
check(db.names[777] == "Shiny Ring", "and its name is kept")

db.seen[777] = nil
for _, fn in ipairs(CBS) do fn(GameTooltip, { id = 777 }) end
check(db.seen[777] == true, "pointing at an item counts as seen")

Fire("BANKFRAME_OPENED")
check(db.seen[31] == true, "an item in the bank is seen")

-- a second login keeps them
FD.SetUpDB()
check(MilkSuite_FinderDB.seen[5] and MilkSuite_FinderDB.seen[9] and MilkSuite_FinderDB.seen[777], "a second login keeps them")

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
