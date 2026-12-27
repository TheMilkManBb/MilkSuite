-- Finder: search order and tabs.
-- lua5.1 test_finder_search.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = function() return nil end   -- keep the filler quiet

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
local FD = MilkSuite_Finder
check(FD.Search ~= nil, "FD.Search is there")
if not FD.Search then out(fails .. " FAILED"); os.exit(1) end
local db = MilkSuite_FinderDB
local function Add(id, name, kind) FD.Store(id, name); db.kinds[id] = kind end
Add(1, "Copper Bar", 7); Add(2, "Bar of Gold", 7); Add(3, "Crossbar Rod", 2)
Add(4, "Copper Shortsword", 2); Add(5, "Bar Stool", 15); Add(6, "Apple Bar", 0)

local function Same(a, b)
  if #a ~= #b then return false end
  for i = 1, #a do if a[i] ~= b[i] then return false end end
  return true
end
local function Show(t) return "{" .. table.concat(t, ",") .. "}" end

local r = FD.Search("bar", "all")
check(Same(r, { 2, 5, 6, 1, 3 }), "starts-with, then word-start, then contains; ties A-Z " .. Show(r))
r = FD.Search("BAR", "all")
check(Same(r, { 2, 5, 6, 1, 3 }), "case is ignored " .. Show(r))
check(Same(FD.Search("bar", "weapons"), { 3 }), "Weapons keeps weapons only")
check(Same(FD.Search("copper", "other"), { 1 }), "Other keeps what isn't a weapon, armour or recipe")
db.seen[1] = true
check(Same(FD.Search("bar", "all", true), { 1 }), "only items you've seen")
check(#FD.Search("", "all") == 0, "an empty box finds nothing")
check(#FD.Search("   ", "all") == 0, "spaces find nothing")
check(#FD.Search("bar%", "all") == 0 and #FD.Search("[", "all") == 0, "odd characters don't break it")
check(FD.TAB_ORDER and FD.TAB_ORDER[1] == "all" and #FD.TAB_ORDER == 5, "five tabs, All first")

-- a new name shows up in the next search
Add(7, "Barrel", 15)
r = FD.Search("barr", "all")
check(Same(r, { 7 }), "new names are searched " .. Show(r))

-- a restored backup swaps the whole names table: the search notices
db.names = { [1] = "Copper Bar", [8] = "Bar None" }
r = FD.Search("bar", "all")
check(Same(r, { 8, 1 }), "a swapped names table is noticed " .. Show(r))

-- speed: 25,000 names
for i = 1000, 26000 do Add(i, "Item Number " .. i .. (i % 7 == 0 and " Bar" or ""), i % 10) end
FD.Search("x", "all")   -- first search builds the cache
local t0 = os.clock()
r = FD.Search("bar", "all")
local ms = (os.clock() - t0) * 1000
check(ms < 50, string.format("25,000 names searched in %.1f ms", ms))
check(#r > 3000, "and found them all (" .. #r .. ")")

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
