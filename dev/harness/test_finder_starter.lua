-- Finder: the starter list (Starter.lua) fills an empty list once and never changes your own names.
SKIP_FILES = {}
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
MilkSuite_FinderDB = { names = { [25] = "My own name" }, kinds = { [25] = 2 }, seen = {}, none = {}, fill = { next = 1, done = false } }
local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN")
local db = MilkSuite_FinderDB
local n = 0
for _ in pairs(db.names) do n = n + 1 end
check(n > 20000, "the starter list filled the list (" .. n .. " names)")
check(db.names[25] == "My own name", "a name you already had is kept")
check(db.names[2589] == "Linen Cloth" and db.kinds[2589] == 7, "starter names and kinds are in")
check(db.starter ~= nil, "it remembers the starter list went in")
check(MilkSuite_Finder.STARTER == nil, "the starter text is let go after")
-- a name removed later isn't put back on the next login
db.names[2589] = nil
MilkSuite_Finder.STARTER = "2589\t7\tLinen Cloth\n"
check(MilkSuite_Finder.AddStarter(db) == 0 and db.names[2589] == nil, "the same starter list isn't added twice")
check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
