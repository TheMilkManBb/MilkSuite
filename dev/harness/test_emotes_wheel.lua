-- Emote bar: the wheel.
-- lua5.1 test_emotes_wheel.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
dofile(arg[2] .. "/emotes_fake.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
local CX, CY = 0, 0
GetCursorPosition = function() return CX, CY end
SHIFT = false
IsShiftKeyDown = function() return SHIFT end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
local EM = MilkSuite_EmoteBar
check(EM.WheelSliceAt and EM.Wheel, "the wheel's parts are there")
if not EM.WheelSliceAt then out(fails .. " FAILED"); os.exit(1) end
check(EM.WHEEL_MAX == 12 and EM.DEAD == 24, "12 at most, a 24-pixel middle")

-- which slice the mouse points at
check(EM.WheelSliceAt(0, 10, 8) == nil, "the middle points at nothing")
check(EM.WheelSliceAt(0, 80, 8) == 1, "straight up is the first")
check(EM.WheelSliceAt(80, 0, 8) == 3, "right is the third (clockwise)")
check(EM.WheelSliceAt(0, -80, 8) == 5, "down is the fifth")
check(EM.WheelSliceAt(-80, 0, 8) == 7, "left is the seventh")
check(EM.WheelSliceAt(400, 0, 8) == 3, "far away still counts")
check(EM.WheelSliceAt(-20, 80, 8) == 1 and EM.WheelSliceAt(-50, 80, 8) == 8, "the edges between slices")

MilkSuite_EmotesDB.style = "wheel"
EM.Refresh()
local b = MilkSuite_EmoteButton
local function Down() b._scripts.OnMouseDown(b, "LeftButton") end
local function Up() b._scripts.OnMouseUp(b, "LeftButton") end
local wheel = EM.Wheel()

-- press, hold, move right, let go
Down()
check(wheel:IsShown(), "pressing the button opens the wheel")
b:Click()
check(not (MilkSuite_EmoteBarBox and MilkSuite_EmoteBarBox:IsShown()), "the bar stays shut in wheel style")
CX, CY = 80, 0
Tick(0.3)
check(EM.LitSlice() == 3, "moving right lights the third")
Up()
check(EMOTES_DONE[1] == "BOW", "letting go does it (Bow)")
check(not wheel:IsShown(), "and the wheel closes")

-- press, hold in the middle, let go: nothing
CX, CY = 0, 0
Down(); Tick(0.5); Up()
check(#EMOTES_DONE == 1, "letting go in the middle does nothing")
check(not wheel:IsShown(), "and closes the wheel")

-- moved out then back to the middle: still nothing
Down(); CX, CY = 80, 0; Tick(0.2); CX, CY = 3, 4; Tick(0.2); Up()
check(#EMOTES_DONE == 1, "back to the middle before letting go: nothing")

-- a quick click leaves it open; the next click picks
CX, CY = 0, 0
Down(); Up()
check(wheel:IsShown(), "a quick click leaves the wheel open")
CX, CY = 0, 80
Tick(0.1)
check(EM.LitSlice() == 1, "pointing up lights the first")
EM.WheelClick()
check(EMOTES_DONE[2] == "WAVE" and not wheel:IsShown(), "clicking does it and closes")
CX, CY = 0, 0
Down(); Up()
EM.WheelClick()
check(#EMOTES_DONE == 2 and not wheel:IsShown(), "a click in the middle just closes")

-- the game may end a hold-and-move as a drag, with no "mouse up": that still counts
CX, CY = 0, 0
Down(); CX, CY = -80, 0; Tick(0.3)
b._scripts.OnDragStart(b, "LeftButton")
b._scripts.OnDragStop(b)
check(EMOTES_DONE[3] == "SALUTE" and not wheel:IsShown(), "letting go after the game calls it a drag still does it")
Up()
check(#EMOTES_DONE == 3, "and only once")

-- dragging in wheel style: a plain hold-and-move is the wheel, not a move
local moved = false
b.StartMoving = function() moved = true end
b._scripts.OnDragStart(b, "LeftButton")
check(not moved, "a plain drag doesn't move the button in wheel style")
SHIFT = true
b._scripts.OnDragStart(b, "LeftButton")
check(moved and not wheel:IsShown(), "Shift-drag moves it, and no wheel")
b._scripts.OnDragStop(b); SHIFT = false
moved = false
b._scripts.OnDragStart(b, "RightButton")
check(moved, "right-drag moves it too")
b._scripts.OnDragStop(b)

-- 14 chosen: 12 slices
for _, t in ipairs({ "APPLAUD", "BURP", "CRY", "FLEX", "KISS", "ROAR" }) do table.insert(MilkSuite_EmotesDB.chosen, t) end
EM.Refresh()
check(EM.WheelCount() == 12, "14 chosen: the wheel shows 12 (" .. EM.WheelCount() .. ")")

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
