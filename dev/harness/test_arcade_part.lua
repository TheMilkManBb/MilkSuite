-- lua5.1 test/test_arcade.lua MilkSuite_Arcade <MilkSuite harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
math.randomseed(7)
UnitName = function() return "Milkman" end
local COMBAT = false
InCombatLockdown = function() return COMBAT end
local KB, PROP = false, nil
local NS = {}
for _, f in ipairs({ "Core.lua", "Snake.lua", "Rocks.lua" }) do
  local chunk = assert(loadfile(arg[1] .. "/" .. f)); local ok, err = pcall(chunk, "MilkSuite_Arcade", NS)
  check(ok, "loads " .. f .. (ok and "" or (": " .. tostring(err))))
end
-- the arcade has no chat command in the suite: open it the way MilkSuite does
local function ARC(msg)
  local A = MilkSuite_Arcade
  if A.games[msg] then
    if not (MilkSuite_ArcadeWindow and MilkSuite_ArcadeWindow:IsShown()) then A.Toggle() end
    A.Play(msg)
  elseif msg ~= "help" then A.Toggle() end
end
Fire("ADDON_LOADED", "MilkSuite_Arcade")
local A = MilkSuite_Arcade
check(#A.order == 2, "two games registered")

ARC("")
local win = MilkSuite_ArcadeWindow
check(win and win:IsShown(), "/arcade opens the arcade window")
-- keyboard spy on the window
win.EnableKeyboard = function(_, v) KB = v end
win.IsKeyboardEnabled = function() return KB end
win.SetPropagateKeyboardInput = function(_, v) PROP = v end
check(A.State() == "menu" and not KB, "starts on the game picker, keyboard untouched")
local w, h = win:GetSize()
check(w < 400 and h < 450, "a small window, not the whole screen (" .. w .. "x" .. h .. ")")

local function Key(k) win._scripts.OnKeyDown(win, k); win._scripts.OnKeyUp(win, k) end
local function Hold(k) win._scripts.OnKeyDown(win, k) end
local function Let(k) win._scripts.OnKeyUp(win, k) end
local function Run(sec) for _ = 1, math.floor(sec / 0.05) do win._scripts.OnUpdate(win, 0.05) end end

-- Murloc Munch
local munch
for _, b in ipairs(win.menu.buttons) do if b.id == "munch" then munch = b end end
munch._scripts.OnClick(munch)
check(A.State() == "play" and KB, "picking Murloc Munch starts it and takes the arrow keys")
local body, dir = A.Munch._State()
check(#body == 3 and dir == "RIGHT", "the murloc line starts 3 long, heading right")
Key("UP"); Run(0.2)
body, dir = A.Munch._State()
check(dir == "UP" and body[1][2] == 11, "arrow up turns it up")
check(PROP == false, "arrow keys don't also move your character")
win._scripts.OnKeyDown(win, "ENTER")
check(PROP == true, "other keys (Enter for chat...) still reach WoW")
Key("DOWN"); Run(0.2)
body, dir = A.Munch._State()
check(dir == "UP", "can't turn straight back into yourself")
-- put a fish right in front and eat it
local b2, d2, food = A.Munch._State()
food[1], food[2] = body[1][1], body[1][2] + 1
Run(0.2)
local nb, _, _, score = A.Munch._State()
check(#nb == 4 and score == 10, "eating a fish: one longer and 10 points")
-- drive into the top wall
Run(6)
check(A.State() == "over", "hitting the edge ends the game")
check(A.Best("munch") == 10 and A.db.scores.munch[1].who == "Milkman-Test Realm", "best score saved with who set it")
check(win.ovSub:GetText():find("New best"), "game over says it's a new best")
Key("SPACE")
check(A.State() == "play", "Space plays again")

-- pause in combat lets go of the keyboard
Fire("PLAYER_REGEN_DISABLED"); COMBAT = true
check(A.State() == "pause" and KB == false, "combat pauses it and releases the keyboard")
local p0 = PROP; PROP = "untouched"
win._scripts.OnKeyDown(win, "1")
check(PROP == "untouched", "in combat it doesn't touch key handling at all")
COMBAT = false; Fire("PLAYER_REGEN_ENABLED")
Key("SPACE")
check(A.State() == "play", "after combat, Space resumes")
Key("ESCAPE")
check(A.State() == "pause", "Esc pauses")
Key("ESCAPE")
check(not win:IsShown(), "Esc again closes the window")
ARC("")
check(win:IsShown() and A.State() == "pause", "opening again keeps your paused game")

-- Rock Rocket
ARC("rocket")
check(A.State() == "play" and A.Rocket._State() ~= nil, "/arcade rocket starts Rock Rocket")
local ship, rocks, shots, sc, lives, wave = A.Rocket._State()
check(#rocks == 3 and lives == 3 and wave == 1, "wave 1: three big rocks, three lives")
Hold("RIGHT"); Run(0.3); Let("RIGHT")
check(ship.a > 1, "right turns the rocket")
Hold("UP"); Run(0.5); Let("UP")
check(math.abs(ship.vx) + math.abs(ship.vy) > 50, "up thrusts it")
-- move all rocks far away, aim a shot at one
for _, r in ipairs(rocks) do r.vx, r.vy = 0, 0; r.x, r.y = 20, 20 end
ship.x, ship.y, ship.vx, ship.vy, ship.a = 160, 160, 0, 0, 0
rocks[1].x, rocks[1].y = 160, 230
Key("SPACE"); Run(0.3)
ship, rocks, shots, sc = A.Rocket._State()
check(sc == 20 and #rocks == 4, "shooting a big rock: 20 points, it breaks in two (" .. sc .. ", " .. #rocks .. ")")
-- wrap around the edge
ship.x, ship.vx = 319, 200; Run(0.05)
check(ship.x < 20, "flying off the right edge comes back on the left")
-- get hit until game over
ship.safe = nil
for n = 1, 3 do
  local _, rk = A.Rocket._State()
  local s = A.Rocket._State()
  s.safe = nil
  rk[1].x, rk[1].y, rk[1].vx, rk[1].vy = s.x, s.y, 0, 0
  Run(0.05)
end
check(A.State() == "over" and win.ovSub:GetText():find("wave"), "three hits and it's game over")

-- clear everything: wave 2
Key("SPACE")
local _, rk2 = A.Rocket._State()
for i = #rk2, 1, -1 do table.remove(rk2, i) end
Run(2)
local _, _, _, _, _, w2 = A.Rocket._State()
check(w2 == 2, "clearing the rocks brings the next wave")

-- the games are a fixed size: no resize grip
check(not win.grip and not win.resizeGrip, "no resize grip on the games")

-- scores screen and menu
win.scores._scripts.OnClick(win.scores)
check(win.ovTitle:GetText() == "High scores" and win.ovSub:GetText():find("Murloc Munch"), "high score list")
win.back._scripts.OnClick(win.back)
check(A.State() == "menu" and not KB, "Menu goes back to the picker and lets go of the keyboard")
ARC("help")
check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
