-- Quest Journal 2.5.5: completed quests on top of the on-screen tracker
-- lua5.1 test_journaltop.lua <AddOns>/MilkSuite_Journal <MilkSuite harness dir>
dofile(arg[2] .. "/mockwow.lua")
dofile(arg[2] .. "/fake_questlog.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
GetNumQuestWatches = function() return #WATCH end
UnitGUID = function() return "Player-1-AAAAAA" end
local NS = {}
for _, f in ipairs({ "Zones.lua", "Journal.lua", "Art.lua", "UI.lua" }) do assert(loadfile(arg[1] .. "/" .. f))("MilkSuite_Journal", NS) end
local J = MilkSuite_Journal
Fire("ADDON_LOADED", "MilkSuite_Journal"); Fire("PLAYER_LOGIN")
local S = J.DB.settings
-- "A Letter" (105) gets something to do, so it isn't ready
for _, e in ipairs(LOG) do if e.id == 105 then e.obj = { { "Letter delivered: 0/1", false } } end end
J.Scan()
-- the tracker shows the newest watch on top
local function Top() return WATCH[#WATCH] end
local function TopDown() local t = {}; for k = #WATCH, 1, -1 do t[#t + 1] = WATCH[k] end return table.concat(t, ",") end
local function Track(id) for i = 1, 20 do local _, _, _, h, _, _, _, qid = GetQuestLogTitle(i); if qid == id then AddQuestWatch(i) end end end

check(S.completedOnTop == false, "off unless you turn it on")
-- sorted by level (the default), 104 "Wolves at the Old Mill" (level 11, complete) is first anyway: use 101/102/105
for _, id in ipairs({ 101, 102, 105 }) do Track(id) end
J.Scan()
S.completedOnTop = true
J.SortTracker(true)
check(TopDown() == "105,101,102", "nothing finished yet: the book's order (by level): " .. TopDown())
-- Raptor Teeth (101) gets finished
LOG[2].complete = true
J.Scan()
check(Top() == 101, "a quest becomes ready to hand in: it moves to the top: " .. TopDown())
check(TopDown() == "101,105,102", "and the rest keep the book's order: " .. TopDown())
-- the same scan again moves nothing
local before = TopDown(); J.Scan()
check(TopDown() == before, "looking at the log again changes nothing")
-- with "sort to match" off, your own order is kept, only finished ones lift
S.sortTracker = false
LOG[2].complete = nil
WATCH = { 102, 105, 101 }     -- on screen top-down: 101, 105, 102
J.Scan()
LOG[3].complete = true        -- The Burning Caravan (102), at the bottom
J.Scan()
check(TopDown() == "102,101,105", "sort-to-match off: the finished quest lifts, the others stay as you had them: " .. TopDown())
-- off: nothing moves
S.completedOnTop = false
WATCH = { 102, 105, 101 }
LOG[4 + 0].complete = true
J.Scan()
check(TopDown() == "101,105,102", "switched off: the tracker is left alone: " .. TopDown())
-- a "Speak with..." quest: nothing to collect or kill, and the game doesn't flag it complete
local talk
for _, q in ipairs(J.quests) do if q.id == 109 then talk = q end end
check(talk and talk.complete, "a quest with nothing to do but talk to someone counts as ready to hand in")
for _, q in ipairs(J.quests) do if q.id == 106 then check(q.complete, "Kolkar Leaders has no objectives here either: ready") end end
for _, q in ipairs(J.quests) do if q.id == 105 then check(not q.complete, "a quest with an objective not done isn't ready") end end
GetQuestLogTitle_old = GetQuestLogTitle
GetQuestLogTitle = function(i) local r = { GetQuestLogTitle_old(i) }; if r[8] == 109 then r[6] = -1 end return unpack(r, 1, 8) end
J.Scan()
for _, q in ipairs(J.quests) do if q.id == 109 then check(not q.complete, "a failed quest is never ready") end end
GetQuestLogTitle = GetQuestLogTitle_old
J.Scan()

-- the tracker button's menu has the switch
J.PlaceTrackerButton()
local btn = MilkSuite_JournalTrackerButton
btn._scripts.OnClick(btn, "LeftButton")
local item
for _, o in ipairs(ALL_TEXT) do if tostring(o._text):find("Completed on top", 1, true) then item = o end end
check(item and item._text:find("[  ]", 1, true), "the book button's menu shows the switch, off: " .. tostring(item and item._text))
local b = MilkSuite_JournalSortMenu and item and item._parent
if b and b._scripts.OnClick then b._scripts.OnClick(b) end
check(S.completedOnTop == true and item._text:find("[x]", 1, true), "clicking it turns it on")
check(#ERRORS == 0, "no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
if fails > 0 then os.exit(1) end
