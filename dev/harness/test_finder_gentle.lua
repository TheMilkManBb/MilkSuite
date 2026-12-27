-- Finder: never floods the server. In the real game, asking for the name of an
-- item the game hasn't loaded yet sends a server request by itself, so those
-- count as asks too.
-- lua5.1 test_finder_gentle.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

local loaded, asks = {}, 0
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = function(id)
  id = tonumber(id); if id and id >= 1 and id <= 300 then return id, "", "", "", 1, 7, 0 end
end
C_Item.GetItemInfo = function(id)
  id = tonumber(id)
  if not (id and id >= 1 and id <= 300) then return nil end
  if loaded[id] then return "Thing " .. id end
  asks = asks + 1      -- the game asks the server
  return nil
end
C_Item.RequestLoadItemDataByID = function() asks = asks + 1 end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
local FD = MilkSuite_Finder
asks = 0
for _ = 1, 20 do Tick(0.05) end
check(asks <= 20, "first fill: at most 20 server asks in a second (" .. asks .. ")")

-- a full list, then Rescan with nothing loaded: still gentle
for id = 1, 300 do MilkSuite_FinderDB.names[id] = "Old " .. id; MilkSuite_FinderDB.kinds[id] = 7 end
MilkSuite_FinderDB.fill.done = true
FD.OnReady()
for _ = 1, 5 do Tick(0.05) end
asks = 0
FD.StartRescan()
for _ = 1, 20 do Tick(0.05) end
check(asks <= 20, "Rescan: at most 20 server asks in a second (" .. asks .. ")")

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
