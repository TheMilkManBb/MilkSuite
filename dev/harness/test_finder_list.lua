-- Finder: the item list fills itself, gently, and keeps its place.
-- lua5.1 test_finder_list.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

-- the game's items: id -> class id; names come from the server
local ITEMS = { [1] = 2, [5] = 4, [9] = 9, [250010] = 0 }
local NAMES = { [1] = "Worn Shortsword", [5] = "Simple Robe", [9] = "Recipe: Fire Oil", [250010] = "Starry Gem" }
local loaded, asks, askedIds = {}, 0, {}
COMBAT = false
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = function(id)
  id = tonumber(id); if not ITEMS[id] then return nil end
  return id, "Thing", "Thing", "", 134400, ITEMS[id], 0
end
C_Item.GetItemInfo = function(id)
  id = tonumber(id); if not (ITEMS[id] and loaded[id]) then return nil end
  return NAMES[id], "|cffffffff|Hitem:" .. id .. "::|h[" .. NAMES[id] .. "]|h|r", 1
end
C_Item.RequestLoadItemDataByID = function(id) asks = asks + 1; askedIds[id] = true end
-- the server answers everything asked so far
local function Answer()
  for id in pairs(askedIds) do
    if not loaded[id] then loaded[id] = true; Fire("GET_ITEM_INFO_RECEIVED", id, true) end
  end
end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
local FD = MilkSuite_Finder
check(FD and FD.Tick and FD.FillState, "the filler is there")
if not (FD and FD.Tick) then out(fails .. " FAILED"); os.exit(1) end
check(FD.RATE == 20 and FD.MAX_ID == 300000 and FD.MARGIN == 20000, "the pace and range")

-- a reply for something never asked is stored without error
loaded[5] = true
Fire("GET_ITEM_INFO_RECEIVED", 5, true)
check(MilkSuite_FinderDB.names[5] == "Simple Robe", "a stray answer is stored")
loaded[5] = nil; MilkSuite_FinderDB.names[5] = nil

-- one second of play
for _ = 1, 20 do Tick(0.05) end
check(asks <= 20, "at most 20 server asks in one second (" .. asks .. ")")
check(asks >= 1, "it does ask")
for id in pairs(askedIds) do check(ITEMS[id] ~= nil, "only real items are asked about (" .. id .. ")") end
Answer()
check(MilkSuite_FinderDB.names[1] == "Worn Shortsword", "names are stored")
check(MilkSuite_FinderDB.kinds[1] == 2 and MilkSuite_FinderDB.kinds[9] == 9, "kinds are stored")
local known, done = FD.FillState()
check(known >= 1 and not done, "the state counts what it knows and isn't done (" .. known .. ")")
local reached = MilkSuite_FinderDB.fill.next
check(reached > 1, "its place moves on (" .. reached .. ")")

-- a reload keeps its place: the saved table is all it has
local saved = MilkSuite_FinderDB
for _ = 1, 3 do Tick(0.05) end
local before = saved.fill.next
FD.SetUpDB()
check(MilkSuite_FinderDB == saved and saved.fill.next == before, "after a reload it carries on from " .. before)

-- combat: no asks
COMBAT = true
local a0 = asks
for _ = 1, 40 do Tick(0.05) end
check(asks == a0, "no asks in combat")
COMBAT = false

-- a loading screen: no asks
Fire("PLAYER_LEAVING_WORLD")
for _ = 1, 40 do Tick(0.05) end
check(asks == a0, "no asks on a loading screen")
Fire("PLAYER_ENTERING_WORLD", false, false)

-- run until done
for _ = 1, 4000 do Tick(0.05); Answer(); if select(2, FD.FillState()) then break end end
known, done = FD.FillState()
check(done, "it finishes")
check(MilkSuite_FinderDB.names[250010] == "Starry Gem", "it found the far item")
check(known == 4, "it knows all four (" .. known .. ")")
check(MilkSuite_FinderDB.fill.next > 250010 + FD.MARGIN, "it looked past the last item by the margin")
local a1 = asks
for _ = 1, 40 do Tick(0.05) end
check(asks == a1, "once done it stops asking")

-- Rescan: the game changed. 777 is gone, 1 was renamed, 12 is new.
local db = MilkSuite_FinderDB
db.names[777] = "Old Thing"; db.kinds[777] = 15; db.seen[777] = true
db.names[1] = "Old Name"
ITEMS[777] = nil; ITEMS[12] = 7
NAMES[1] = "New Name"; NAMES[12] = "Fresh Herb"
loaded = {}
local shrinkOk = nil
local realShrink = Suite.AllowShrink
Suite.AllowShrink = function(self, var)
  if var == "MilkSuite_FinderDB" and shrinkOk == nil then shrinkOk = db.names[777] ~= nil end
  return realShrink(self, var)
end
check(FD.StartRescan ~= nil, "Rescan is there")
FD.StartRescan()
local _, d0, r0 = FD.FillState()
check(r0 == true and d0 == false, "it says it's rescanning")
for _ = 1, 600 do Tick(0.05) end
check(db.names[1] == "Old Name" or db.names[1] == "New Name", "search keeps a name for item 1 meanwhile")
for _ = 1, 4000 do Tick(0.05); Answer(); local _, dn, rs = FD.FillState(); if dn and not rs then break end end
local _, dn, rs = FD.FillState()
check(dn and not rs, "the rescan finishes")
check(db.names[777] == nil and db.kinds[777] == nil and db.seen[777] == nil, "a removed item is gone")
check(shrinkOk == true, "the data guard was told before anything was removed")
check(db.names[1] == "New Name", "a renamed item gets its new name")
check(db.names[12] == "Fresh Herb" and db.kinds[12] == 7, "a new item is added")
check(db.names[250010] == "Starry Gem", "the rest stay")
Suite.AllowShrink = realShrink

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
