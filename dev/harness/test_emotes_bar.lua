-- Emote bar: the button and the bar.
-- lua5.1 test_emotes_bar.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
dofile(arg[2] .. "/emotes_fake.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
local EM = MilkSuite_EmoteBar
check(EM.ToggleBar and EM.BarCells and EM.Refresh, "the bar's parts are there")
if not EM.BarCells then out(fails .. " FAILED"); os.exit(1) end
local b = MilkSuite_EmoteButton
check(b.icon._tex and b.icon._tex:find("Emotes", 1, true), "the button shows an emote picture")

b:Click()
local bar = MilkSuite_EmoteBarBox
check(bar and bar:IsShown(), "a click opens the bar")
local cells = EM.BarCells()
check(#cells == 8, "8 emotes (" .. #cells .. ")")
check(cells[1].row == 1 and cells[4].row == 1 and cells[5].row == 2 and cells[5].col == 1, "in 2 rows of 4")
check(cells[2].token == "DANCE" and cells[2].label:GetText() == "Dance", "with names")
check(cells[2].icon._tex and cells[2].icon._tex:find("Emotes", 1, true), "and pictures")
check(cells[7].letter:GetText() == "S", "Salute (no picture yet) shows S on the bubble")
cells[2]:Click()
check(EMOTES_DONE[1] == "DANCE", "clicking Dance dances")
check(not bar:IsShown(), "and the bar closes")

-- moving the button doesn't open anything
b._scripts.OnDragStart(b)
b._point = { "TOPLEFT", UIParent, "TOPLEFT", 120, -80 }
b._scripts.OnDragStop(b)
b:Click()   -- some setups send a click as the drag ends
check(not bar:IsShown(), "dragging the button doesn't open the bar")
local pos = MilkSuite_EmotesDB.pos
check(pos and pos[1] == "TOPLEFT" and pos[2] == 120 and pos[3] == -80, "its new spot is saved")
Tick(0.5)
b:Click()
check(bar:IsShown(), "a click after that opens it")

-- per row
MilkSuite_EmotesDB.perRow = 2
EM.Refresh()
cells = EM.BarCells()
check(cells[8].row == 4 and cells[8].col == 2, "2 a row gives 4 rows")

-- the Edit cell
local opened = false
EM.OpenEdit = function() opened = true end
local edit = EM.BarEditCell()
check(edit and edit:IsShown(), "an Edit button on the bar")
edit:Click()
check(opened and not bar:IsShown(), "it opens Edit")

-- the second click closes it
b:Click(); b:Click()
check(not bar:IsShown(), "clicking the button again closes the bar")

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
