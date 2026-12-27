-- GoldTrail: two of your characters with the same name and realm keep separate histories (2.5.1),
-- the "All characters" view adds everyone up, and the character list sorts different ways.
dofile(arg[2] .. "/mockwow.lua")
local T0 = time()
MilkSuiteDB = MilkSuiteDB or {}
-- an old record (before 2.5.1: no character id) that two "Economy" characters on one realm shared
MilkSuite_GoldDB = { version = 1, settings = {}, chars = {
  ["Economy - Test Realm"] = { events = { { T0 - 7200, 1000000, 0, "start" } }, segs = { { T0 - 7200, T0 - 3600 } }, notes = {},
    name = "Economy", realm = "Test Realm", class = "HUNTER", money = 1000000, lastSeen = T0 - 3600 },
  ["Banker - Test Realm"] = { events = { { T0 - 5000, 300000, 0, "start" }, { T0 - 4000, 500000, 200000, "auction" } },
    segs = { { T0 - 5000, T0 - 3000 } }, notes = { { t = T0 - 4500, text = "bank note", g = 300000 } },
    name = "Banker", realm = "Test Realm", class = "MAGE", level = 20, money = 500000, lastSeen = T0 - 3000, guid = "Player-1-BANK" } } }
UnitName = function() return "Economy" end
UnitGUID = function(u) if u == "player" then return "Player-1-AAAAAA" end end
MONEY = 1000000
local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN"); Fire("PLAYER_ENTERING_WORLD", true, false); RunTimers(); Tick(0.6)

local fails = 0
local out = function(s) io.stdout:write(s .. "\n") end
local function check(c, w) if not c then fails = fails + 1; out("FAIL: " .. w) else out("ok:   " .. w) end end
local GT = Suite.modules.gold
local db = MilkSuite_GoldDB
check(GT.charKey == "Economy - Test Realm", "the first Economy to log in keeps the old record")
check(db.chars["Economy - Test Realm"].guid == "Player-1-AAAAAA", "and it's marked as theirs")
-- a second Economy on the same realm, another character
UnitGUID = function(u) if u == "player" then return "Player-1-BBBBBB" end end
local k2 = GT.PickKey(db.chars)
check(k2 ~= "Economy - Test Realm" and k2:find("^Economy %- Test Realm #"), "the other Economy gets a record of its own (" .. k2 .. ")")
db.chars[k2] = { events = { { T0 - 100, 2000000, 0, "start" } }, segs = {}, notes = {}, name = "Economy", realm = "Test Realm", class = "WARRIOR", level = 30, money = 2000000, guid = "Player-1-BBBBBB", lastSeen = T0 }
check(GT.PickKey(db.chars) == k2, "and finds it again next time")
UnitGUID = function(u) if u == "player" then return "Player-1-AAAAAA" end end
check(GT.PickKey(db.chars) == "Economy - Test Realm", "the first one still finds theirs")

-- all characters, added up
GT.ForgetAll()
local all = GT.AllChars()
check(all.all and all.money == 1000000 + 500000 + 2000000, "All characters adds up everyone's gold (" .. tostring(all.money) .. ")")
check(all.events[#all.events][2] == 3500000, "the balance over time is everyone's together (" .. tostring(all.events[#all.events][2]) .. ")")
local st = GT.Stats(all, T0 - 86400, T0)
check(st.gains >= 200000, "gains from every character count")
check(GT.ActiveBetween(all, T0 - 86400, T0 - 2500) == 7200 - 3000, "played time joins overlapping stretches (" .. GT.ActiveBetween(all, T0 - 86400, T0 - 2500) .. ")")
GT.viewKey = GT.ALL
check(GT.ViewChar().all, "the window can show All characters")
local n = #GT.char.notes
GT.AddNote(T0, "while viewing all")
check(#GT.char.notes == n + 1, "a note made while viewing all goes on the character you're playing")
local bank = db.chars["Banker - Test Realm"]
GT.ForgetAll()
local bn
for _, x in ipairs(GT.AllChars().notes) do if x.text == "bank note" then bn = x end end
GT.DeleteNote(bn)
check(#bank.notes == 0, "deleting a note in the All view deletes it from its own character")

-- sorting the list
local UI = GT.UI
local function order(how)
  local items = {}
  for k, c in pairs(db.chars) do items[#items + 1] = { key = k, ch = c } end
  UI.SortChars(items, how)
  local t = {}
  for _, it in ipairs(items) do t[#t + 1] = (it.ch.name or "?") .. (it.ch.level or "") end
  return table.concat(t, ",")
end
check(order("gold"):find("^Economy30,Economy"), "sorted by gold: " .. order("gold"))
check(order("name"):find("^Banker"), "by name: " .. order("name"))
do
  local items = {}
  for k, c in pairs(db.chars) do items[#items + 1] = { key = k, ch = c } end
  UI.SortChars(items, "class")
  local okc = true
  for i = 2, #items do if (items[i - 1].ch.class or "~") > (items[i].ch.class or "~") then okc = false end end
  check(okc, "by class: " .. order("class"))
end
check(order("level"):find("^Economy60"), "by level: " .. order("level"))
check(order("recent"):find("^Economy"), "by last played: " .. order("recent"))
check(UI.CharLabel(db.chars[k2], k2):find("30 Warrior Test Realm"), "two Economys are told apart by level and class: " .. UI.CharLabel(db.chars[k2], k2))

-- open the window on every page, with All characters showing, and click everything
Slash("/gold"); Tick(0.6)
for _, f in ipairs(AllFrames()) do
  local fn = f._scripts and f._scripts.OnClick
  if fn and f:IsVisible() and not (f.GetText and tostring(f:GetText() or ""):find("Reset")) then pcall(fn, f, "LeftButton") end
end
Tick(0.6)
check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
