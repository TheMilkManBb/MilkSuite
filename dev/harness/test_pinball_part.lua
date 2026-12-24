-- lua5.1 test/test_pinball.lua MilkSuite_Arcade <MilkSuite harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
math.randomseed(11)
UnitName = function() return "Milkman" end
InCombatLockdown = function() return false end
local NS = {}
for _, f in ipairs({ "Core.lua", "Snake.lua", "Rocks.lua", "PinballData.lua", "Pinball.lua" }) do
  local chunk = assert(loadfile(arg[1] .. "/" .. f)); local ok, err = pcall(chunk, "MilkSuite_Arcade", NS)
  check(ok, "loads " .. f .. (ok and "" or (": " .. tostring(err))))
end
-- every picture the game asks for exists
local D = MilkSuite_Arcade.PinData
local missing = {}
local function Has(file) local fh = io.open(arg[1] .. "/Media/Pinball/" .. file .. ".tga", "rb"); if fh then fh:close() else missing[#missing + 1] = file end end
Has(D.shared.file)
for _, b in ipairs(D.boards) do Has(b.bg); Has(b.atlas.file); if b.spin then Has(b.spin.file) end end
check(#missing == 0, "all the pinball pictures are in the addon" .. (missing[1] and (": missing " .. table.concat(missing, ", ")) or ""))

-- the arcade has no chat command in the suite: open it the way MilkSuite does
local function ARC(msg)
  local A = MilkSuite_Arcade
  if A.games[msg] then
    if not (MilkSuite_ArcadeWindow and MilkSuite_ArcadeWindow:IsShown()) then A.Toggle() end
    A.Play(msg)
  elseif msg ~= "help" then A.Toggle() end
end
Fire("ADDON_LOADED", "MilkSuite_Arcade")
local A, P = MilkSuite_Arcade, MilkSuite_Arcade.Pinball
ARC("pinball")
local win = MilkSuite_ArcadeWindow
check(A.State() == "play" and A.FIELD_H == 550 and A.FIELD_W == 396, "/arcade pinball starts it on the big table")
local function Down(k) win._scripts.OnKeyDown(win, k) end
local function Up(k) win._scripts.OnKeyUp(win, k) end
local function Run(sec, each) for _ = 1, math.floor(sec / (1 / 60) + 0.5) do win._scripts.OnUpdate(win, 1 / 60); if each then each() end; if A.State() ~= "play" then return end end end
local function St() return P._State() end
local LY = P.Layout()
local LX = LY.LANE_X

local ball, score, mult, balls, hp, lanes, lefts, FL = St()
local level, board = P._Level()
check(level == 1 and board == 1 and ball.x > LX and balls == 3, "level 1 (Arthas), ball in the launch lane, 3 balls")
Run(1)
check(St().x > LX and St().y < 50, "it sits still in the lane until you launch")
Down("SPACE"); Run(0.9); Up("SPACE")
local left = false
Run(3, function() local b = St(); if b.x < LX - 10 and b.y > 240 then left = true end end)
check(left, "a full launch sends the ball up the lane and out onto the table")

-- the one-way gate: a ball rolling back toward the lane is turned away
local b = St(); b.x, b.y, b.vx, b.vy = 372, 500, 40, -200; b.out = true
local back = false
Run(1.5, function() local q = St(); if q.x > LX + 2 and q.y < 440 then back = true end end)
check(not back, "once out, the ball can't roll back into the launch lane")
for _ = 1, 200 do if not P._Caught() then break end; Run(0.05) end
local b2 = St(); b2.x, b2.y, b2.vx, b2.vy, b2.out = 375, 30, 0, 0, false
Down("SPACE"); Run(0.9); Up("SPACE")
left = false
Run(3, function() local q = St(); if q.x < LX - 10 and q.y > 240 then left = true end end)
check(left, "...but a new launch still gets out past the gate")

-- sword flipper
local f = FL[1]
ball = St()
ball.x, ball.y, ball.vx, ball.vy = f.px + math.cos(f.a) * 33, f.py + math.sin(f.a) * 33 + 11, 0, 0
Run(0.05)
Down("LEFT"); Run(0.08); Up("LEFT")
check(St().vy > 300, "the left sword flipper launches the ball up (" .. math.floor(St().vy) .. ")")

-- ice crystal bumper
local _, s0 = St()
ball = St(); ball.x, ball.y, ball.vx, ball.vy = LY.BUMPERS[1].x - 24, LY.BUMPERS[1].y, 300, 0
local kicked = false
Run(0.2, function() if St().vx < -100 then kicked = true end end)
local q, s1 = St()
check(s1 - s0 >= 100 and kicked, "an ice crystal bumper scores and kicks the ball away (" .. (s1 - s0) .. ")")

-- Frostmourne spinner
local sp = LY.SPINNER
local _, ss0 = St()
local hitSpin = false
for _ = 1, 6 do
  q = St(); q.x, q.y, q.vx, q.vy = sp.x + 3, sp.y + 50, 0, -250
  local _, sa = St(); Run(0.4)
  local _, sb = St(); if sb - sa >= 250 then hitSpin = true; break end
end
check(hitSpin, "the spinning Frostmourne knocks the ball and scores")

-- L-O-K lanes
local _, _, m0 = St()
for _, x in ipairs(LY.LANES) do q = St(); q.x, q.y, q.vx, q.vy = x, LY.LANE_Y + 2, 0, -60; Run(0.12) end
local _, _, m1 = St()
check(m1 == m0 + 1, "rolling over L, O and K raises the multiplier (x" .. m1 .. ")")

-- ghouls on the left orbit wall
for _, ty in ipairs(LY.LEFT.ys) do q = St(); q.x, q.y, q.vx, q.vy = LY.LEFT.x + 30, ty, -330, 0; Run(0.12) end
local _, _, m2, _, _, _, lf = St()
check(m2 == m1 + 1, "knocking down all 3 ghouls raises it again (x" .. m2 .. ")")

-- the left orbit: a ball sent up it comes out at the top
q = St(); q.x, q.y, q.vx, q.vy = 25, 270, 0, 650
local top = false
Run(1.5, function() local z = St(); if z.y > 480 and z.x > 60 then top = true end end)
check(top, "the left orbit lane carries the ball round to the top")

-- the boss and the health bar
local _, _, _, _, h0 = St()
q = St(); q.x, q.y, q.vx, q.vy = LY.MID, LY.BOSS.y1 - 12, 0, 440
Run(0.15)
local _, _, _, _, h1 = St()
check(h1 == h0 - 1, "hitting the boss takes health off (" .. h0 .. " -> " .. h1 .. ")")

-- the Val'kyr and the cauldron
local mx, my = LY.MoverPos()
local _, v0 = St()
q = St(); q.x, q.y, q.vx, q.vy = mx, my - 16, 0, 330
Run(0.1)
local _, v1 = St()
check(v1 - v0 >= 1500, "hitting the Val'kyr scores (" .. (v1 - v0) .. ")")
local _, c0 = St()
q = St(); q.x, q.y, q.vx, q.vy = LY.CATCH.x, LY.CATCH.y + 4, 0, -50
Run(0.1)
local caught = P._Caught() ~= nil
Run(1.5)
local _, c1 = St()
check(caught and c1 > c0 and not P._Caught(), "the Plague Cauldron catches the ball, scores, and spits it out")

-- Spirit Healer: saves a drain right after a ball's first launch, but only once
local function Drain() local z = St(); z.x, z.y, z.vx, z.vy = LY.MID, 20, 0, -330; Run(0.5) end
local function Launch() Down("SPACE"); Run(0.5); Up("SPACE"); Run(0.6) end
local _, _, _, bA = St()
Drain()
local _, _, _, bB = St()
check(bB == bA - 1, "a drain long after launch loses the ball")
Launch(); Drain()
local _, _, _, bC = St()
check(bC == bB, "right after a launch the Spirit Healer saves the ball")
Launch(); Drain()
local _, _, _, bD = St()
check(bD == bC - 1 or A.State() == "over", "...but a saved ball is not saved a second time")

-- without flipping, the game ends in reasonable time
ARC("pinball")
local t = 0
for _ = 1, 400 do
  if A.State() ~= "play" then break end
  local z = St()
  if z.x > LX and z.y < 60 then Down("SPACE"); Run(math.random() * 0.8 + 0.2); Up("SPACE") end
  Run(1); t = t + 1
end
check(A.State() == "over" and t < 300, "without flipping, the game ends in " .. t .. "s (not endless)")

-- level 2: Sylvanas's Undercity
ARC("pinball")
P._AddScore(75000); Run(0.1)
local lv, bd = P._Level()
local _, _, _, bl = St()
check(lv == 2 and bd == 2 and bl == 4, "75000 points: level 2, Sylvanas's board, +1 ball")
check(win.info._text:find("Sylvanas"), "the info line names the boss (" .. tostring(win.info._text) .. ")")
LY = P.Layout()
local x0 = LY.BUMPERS[1].x; Run(0.7); local x1 = P.Layout().BUMPERS[1].x
check(math.abs(x1 - x0) > 1, "the banshee orbs drift side to side")
q = St(); q.x, q.y, q.vx, q.vy = LY.CATCH.x, LY.CATCH.y + 4, 0, -50
Run(0.1)
local inPipe = P._Caught() ~= nil
local cameOut = false
Run(1.6, function() local z = St(); if not P._Caught() and math.abs(z.x - LY.CATCH.exit[1]) < 40 and z.y > 420 then cameOut = true end end)
check(inPipe and cameOut, "the sewer grate swallows the ball and the pipe at the top spits it out")
local _, g0 = St()
q = St(); q.x, q.y, q.vx, q.vy = 100, 290, 0, -200
Run(0.2)
q = St()
check(q.vy > 0 or q.x ~= 100, "the gravestones are solid")

-- level 3: Ragnaros's Molten Core
P._AddScore(200000); Run(0.1)
lv, bd = P._Level()
LY = P.Layout()
check(lv == 3 and bd == 3 and #LY.BUMPERS == 4, "200000: level 3, Ragnaros's board with 4 boulders")
local gy = LY.GEYSERS[1]
local lifted = false
for _ = 1, 8 do
  q = St(); q.x, q.y, q.vx, q.vy = gy.x, gy.y + 10, 0, 0
  Run(0.1)
  if St().vy > 80 then lifted = true; break end
  Run(0.3)
end
check(lifted, "a lava geyser blasts the ball upward when it erupts")
q = St(); q.x, q.y, q.vx, q.vy = 70, 450, 30, -200
Run(0.3)
q = St()
check(not (q.x > 50 and q.x < 95 and q.y > 365 and q.y < 425), "the rock islands are solid")
P._AddScore(400000); Run(0.1)
local lv4, bd4, _, hm4 = P._Level()
check(lv4 == 4 and bd4 == 1 and hm4 > 8, "then back to Arthas, tougher (" .. hm4 .. " health)")

-- long random play on every board: the ball must never leave the table
local escaped, worst = false, nil
for g = 1, 9 do
  ARC("pinball")
  for _ = 1, (g - 1) % 3 do P._AddScore(P._Level() == 1 and 75000 or 200000); Run(0.05) end
  for _ = 1, 30 do
    if A.State() ~= "play" then break end
    local z = St()
    if z.x > LX and z.y < 60 then Down("SPACE"); Run(math.random() * 0.9 + 0.2); Up("SPACE") end
    Run(3, function()
      local w = St()
      local guideY = 187 - (w.x - 9) * 103 / 108
      if not escaped and (w.x < 3 or w.x > 393 or w.y > 548 or (w.x < 112 and w.y > 0 and w.y < guideY - 9)) then
        escaped = true; worst = ("%.0f,%.0f on board %d"):format(w.x, w.y, select(2, P._Level()))
      end
      if math.random() < 0.08 then Down("LEFT") elseif math.random() < 0.1 then Up("LEFT") end
      if math.random() < 0.08 then Down("RIGHT") elseif math.random() < 0.1 then Up("RIGHT") end
    end)
  end
end
check(not escaped, "in long random games on all 3 boards the ball never goes through a wall" .. (worst and (" (at " .. worst .. ")") or ""))
check(A.Best("pinball") > 0, "pinball scores are saved: best " .. A.Best("pinball"))
win.back._scripts.OnClick(win.back)
local w2, h2 = win:GetSize()
check(h2 == 404 and w2 == 344 and A.FIELD_H == 320, "back at the menu the window is its normal size")
ARC("munch")
check(A.State() == "play" and A.FIELD_H == 320, "other games still use the square board")
check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
