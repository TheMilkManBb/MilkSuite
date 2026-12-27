-- 2.2.0: OneBagSort and Quest Journal as parts, the hidden arcade, the keyboard
-- fixes and the resize grips.
-- lua5.1 test_newparts.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
dofile(arg[2] .. "/fake_questlog.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
UnitName = function() return "Milkman" end
UnitLevel = function() return 15 end
-- keyboard focus, so we can see a text box let go
FOCUS = nil
GetCurrentKeyBoardFocus = function() return FOCUS end
local function FocusOn(box) FOCUS = box; box.ClearFocus = function() if FOCUS == box then FOCUS = nil end end end

-- the old test builds are installed and still on, with data
LEGACY_LOADED.MilkJournal = true
MilkJournalDB = { version = 1, settings = { showLoot = true }, xp = {}, backup = {},
  chars = { ["Milkman-Test Realm"] = { count = 3, history = {
    { title = "Lazy Peons", zone = "Durotar", level = 2, xp = 110, money = 45, t = 1766000000 },
    { title = "Sarkoth", zone = "Durotar", level = 3, xp = 160, money = 0, t = 1766000100 },
    { title = "Vile Familiars", zone = "Durotar", level = 4, xp = 210, money = 70, t = 1766000200 } } } } }
LEGACY_LOADED.MilkArcade = true
MilkArcadeDB = { settings = { scale = 1.3, sound = true }, scores = { snake = { { s = 120, who = "Milkman" } } } }

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(1.5)
check(#ERRORS == 0, "loads with no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
check(Suite.modules.bagsort and Suite.modules.journal and Suite.modules.arcade, "OneBagSort, Quest Journal and the arcade load as parts")

-- the journal's history came over from the old addon
local J = MilkSuite_Journal
check(#J.History() == 3 and J.History()[2].title == "Sarkoth", "Quest Journal history copied from the old addon (" .. #J.History() .. ")")
check(Suite:CountData("MilkSuite_JournalDB", MilkSuite_JournalDB) == 3, "the safeguard counts the journal history")
check(MilkSuite_ArcadeDB.scores.snake and MilkSuite_ArcadeDB.scores.snake[1].s == 120, "arcade high scores copied over")
check(MilkSuite_ArcadeDB.settings.sound == true and MilkSuite_ArcadeDB.settings.scale ~= nil, "arcade settings copied")
check(POPUPS[1] and POPUPS[1].key == "MILKSUITE_LEGACY", "and it offers to turn the old copies off")

-- quests
check(#J.quests == 9, "the journal reads the quest log (" .. #J.quests .. ")")
Slash("/journal")
local book = MilkSuite_JournalFrame
check(book and book:IsShown(), "/journal opens the book")
check(book.resizeGrip ~= nil, "the book has a resize grip")
Slash("/journal")

-- the settings window
Slash("/milk")
local win = MilkSuiteFrame
check(win and win:IsShown(), "/milk opens")
check(AnyText("^OneBagSort$") and AnyText("^Quest Journal$"), "General lists OneBagSort and Quest Journal")
local leak = false
for _, o in ipairs(AllFrames()) do
  local fs = o.GetFontString and o:GetFontString()
  if fs and fs._text and (fs._text:find("Arcade") or fs._text:find("Extras")) and o:IsVisible() then leak = true end
end
local mention = false
for _, o in ipairs(ALL_TEXT) do
  local t = tostring(o._text)
  -- the only exception: the warning that the old standalone test copy is still on
  if (t:find("Arcade") or t:find("Pinball")) and not t:find("old separate addons") then mention = true end
end
check(not leak and not mention, "the arcade has no tab and isn't mentioned")
check(not SlashCmdList.MILKARCADE and not SLASH_MILKARCADE1, "no /arcade command")
check(win.resizeGrip ~= nil, "the settings window has a resize grip")

-- resizing: drag the grip to the right
local x = 500
GetCursorPosition = function() return x, 300 end
win.GetWidth = function() return 900 end
win.GetEffectiveScale = function() return Suite.db.scale or 1 end
win.resizeGrip._scripts.OnMouseDown(win.resizeGrip)
x = 680; win.resizeGrip._scripts.OnUpdate(win.resizeGrip, 0.1)
win.resizeGrip._scripts.OnMouseUp(win.resizeGrip)
check(math.abs((Suite.db.scale or 1) - 1.2) < 0.01, "dragging the grip 180px makes it 20% bigger (" .. tostring(Suite.db.scale) .. ")")
x = 2000; win.resizeGrip._scripts.OnMouseDown(win.resizeGrip); x = 5000; win.resizeGrip._scripts.OnUpdate(win.resizeGrip, 0.1)
check(Suite.db.scale <= 1.5, "but not past its biggest size")
Suite.db.scale = 1

-- keyboard: a text box that grabbed the keyboard lets go
Slash("/milk meme"); Tick(0.6)
local box
for _, o in ipairs(AllFrames()) do if o._kind == "EditBox" and o:IsVisible() and o.SetAutoFocus then box = o; break end end
if not box then for _, o in ipairs(AllFrames()) do if o._kind == "EditBox" then box = o; break end end end
check(box ~= nil, "found a MemeBoard text box")
if box then
  box:SetParent(box._parent)  -- no-op in the mock; parent chain is _parent
  box.GetParent = function(self) return self._parent end
  for _, o in ipairs(AllFrames()) do o.GetParent = function(self) return self._parent end end
  FocusOn(box)
  Slash("/milk general")
  check(FOCUS == nil, "switching tabs lets go of the keyboard (WASD moves you again)")
  FocusOn(box)
  win:Hide()
  check(FOCUS == nil, "closing the window lets go of the keyboard too")
end

-- the Easter egg
Slash("/milk")
local egg
for _, o in ipairs(AllFrames()) do if o._parent == win and o._scripts.OnClick and o._w == 160 then egg = o end end
check(egg ~= nil, "there's a hidden button over the title")
for _ = 1, 4 do egg:Click() end
check(not (MilkSuite_ArcadeWindow and MilkSuite_ArcadeWindow:IsShown()), "4 clicks: nothing")
egg:Click()
local arc = MilkSuite_ArcadeWindow
check(arc and arc:IsShown(), "5 clicks on the title open the arcade")
arc:Hide()
Slash("/milk moo")
check(arc:IsShown(), "/milk moo opens it too")
check(arc.grip ~= nil, "the arcade has a resize grip (2.4.1)")
check(math.abs(MilkSuite_ArcadeDB.settings.scale - 1.35) < 0.01 and MilkSuite_ArcadeDB.settings.music ~= nil, "it opens a bit bigger once, with every setting filled in")

-- movement keys never reach the character during a game
local A = MilkSuite_Arcade
local prop = {}
arc.SetPropagateKeyboardInput = function(_, v) prop.last = v end
A.Play("pinball")
for _, k in ipairs({ "W", "S", "A", "D", "Q", "E", "UP", "DOWN" }) do
  prop.last = nil
  arc._scripts.OnKeyDown(arc, k)
  check(prop.last == false, "pinball: " .. k .. " is kept from moving you")
  arc._scripts.OnKeyUp(arc, k)
end
prop.last = nil
arc._scripts.OnKeyDown(arc, "M")
check(prop.last == true, "other keys (M for the map) still reach the game")
arc._scripts.OnKeyDown(arc, "ESCAPE")
check(A.State() == "pause", "Esc pauses the game")
prop.last = nil
arc._scripts.OnKeyDown(arc, "W")
check(prop.last == true, "paused: W walks again")
arc:Hide()

-- OneBagSort
Slash("/obs")
check(MilkSuite_BagSortWindow and MilkSuite_BagSortWindow:IsShown(), "/obs opens OneBagSort")
check(MilkSuite_BagSortWindow.resizeGrip ~= nil, "with a resize grip")
local ns = Suite.modules.bagsort
ns.SetEnabled(false)
check(MilkSuite_BagSortDB.buttons == false, "General's switch turns the bag buttons off")
ns.SetEnabled(true)

-- the logout guard knows the new tables
Fire("PLAYER_LOGOUT")
check(Suite.db.dataCounts.MilkSuite_JournalDB == 3, "logout records the journal count (" .. tostring(Suite.db.dataCounts.MilkSuite_JournalDB) .. ")")

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
