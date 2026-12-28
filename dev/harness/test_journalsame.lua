-- Quest Journal: characters with the same name each keep their own history (2.5.4)
-- lua5.1 test_journalsame.lua <AddOns>/MilkSuite_Journal <MilkSuite harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
GetNumQuestLogEntries = function() return 0, 0 end
UnitName = function() return "Economy" end
GetRealmName = function() return "Test Realm" end
-- before 2.5.4: one shared book, no character id
MilkSuite_JournalDB = { version = 1, settings = {}, xp = {}, backup = {}, chars = {
  ["Economy-Test Realm"] = { count = 2, history = { { title = "Old One", t = 1 }, { title = "Old Two", t = 2 } } } } }
local guid = "Player-1-AAAAAA"
UnitGUID = function(u) if u == "player" then return guid end end
local NS = {}
for _, f in ipairs({ "Zones.lua", "Journal.lua", "Art.lua", "UI.lua" }) do assert(loadfile(arg[1] .. "/" .. f))("MilkSuite_Journal", NS) end
local J = MilkSuite_Journal
Fire("ADDON_LOADED", "MilkSuite_Journal"); Fire("PLAYER_LOGIN")
local db = MilkSuite_JournalDB
check(J.key == "Economy-Test Realm" and #J.History() == 2, "the first Economy to log in keeps the old book")
check(db.chars["Economy-Test Realm"].guid == "Player-1-AAAAAA", "and it's marked as theirs")
J.Record(nil, 100, 50, "First's Quest")
check(#J.History() == 3, "the first Economy hands one in")

-- another Economy logs in
guid = "Player-1-BBBBBB"; J.LoadDB()
check(J.key ~= "Economy-Test Realm" and #J.History() == 0, "the second Economy starts an empty book (" .. tostring(J.key) .. ")")
J.Record(nil, 200, 60, "Second's Quest")
check(#J.History() == 1 and J.History()[1].title == "Second's Quest", "its hand-ins go in its own book")
Fire("PLAYER_LOGOUT")
check(db.backup[J.key] and #db.backup[J.key] == 1, "its backup is kept under its own name")

guid = "Player-1-AAAAAA"; J.LoadDB()
check(J.key == "Economy-Test Realm" and #J.History() == 3, "the first Economy's book is unchanged")

-- the character id is missing while loading: picked again at login
MilkSuite_JournalDB = { version = 1, settings = {}, xp = {}, backup = {}, chars = {
  ["Economy-Test Realm"] = { guid = "Player-1-AAAAAA", count = 1, history = { { title = "A's", t = 1 } } } } }
guid = nil; J.LoadDB()
guid = "Player-1-CCCCCC"; Fire("PLAYER_LOGIN")
check(J.key ~= "Economy-Test Realm" and #J.History() == 0, "an id that arrives late still gets the right book")
check(#MilkSuite_JournalDB.chars["Economy-Test Realm"].history == 1, "and the other character's book wasn't touched")

check(#ERRORS == 0, "no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
