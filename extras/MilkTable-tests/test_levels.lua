-- MilkTable: the computer's three levels, and Rock Paper Scissors.
-- lua5.1 test_levels.lua MilkTable <harness dir>
dofile(arg[2] .. "/mockwow.lua"); dofile("helper.lua")
local MT = H.Load(arg[1])
math.randomseed(7)

-- plays one game, each seat at its own level; returns the result and whether every move was allowed
local function Game(key, levels, seed)
  local G = MT.Games[key]
  local seats = {}
  for i = 1, #levels do seats[i] = "P" .. i end
  local s = G.New(seats, seed)
  for _ = 1, 3000 do
    if G.Result(s) then break end
    local seat = G.Turn(s)
    local m = G.AI(s, seat, levels[seat])
    if not G.Legal(s, seat, m) then return nil, false, m end
    G.Apply(s, seat, m)
  end
  return G.Result(s), true, s
end

-- how often seat 1's level beats seat 2's, swapping who goes first
local function Rate(key, a, b, games)
  local won, ok = 0, true
  for i = 1, games do
    local first = i % 2 == 1
    local r, fine = Game(key, first and { a, b } or { b, a }, i)
    ok = ok and fine
    local me = first and 1 or 2
    if r and #r.winners == 1 and r.winners[1] == me then won = won + 1 end
  end
  return won / games, ok
end

for _, key in ipairs({ "ttt", "four", "dice", "cards", "rps" }) do
  local ok = true
  for _, lv in ipairs({ "easy", "normal", "hard" }) do
    for g = 1, 4 do
      local levels = key == "dice" and { lv } or { lv, lv }
      local r, fine, bad = Game(key, levels, g)
      if not (fine and r) then ok = false; io.stdout:write("  " .. key .. " " .. lv .. ": " .. tostring(bad) .. "\n") end
    end
  end
  check(ok, MT.Games[key].name .. ": every level plays only allowed moves, to the end")
end

-- tic-tac-toe: hard never loses
local lost = 0
for i = 1, 60 do
  local r = Game("ttt", i % 2 == 1 and { "hard", "easy" } or { "easy", "hard" }, i)
  local hard = i % 2 == 1 and 1 or 2
  if r.winners[1] and r.winners[1] ~= hard then lost = lost + 1 end
end
check(lost == 0, "Tic-tac-toe: hard never loses to easy")
local r = Game("ttt", { "hard", "hard" }, 1)
check(r.draw, "Tic-tac-toe: hard against hard is a draw")
check(Rate("ttt", "normal", "easy", 60) > 0.4, "Tic-tac-toe: normal beats easy often")

-- four in a row
local hv = Rate("four", "hard", "normal", 12)
check(hv >= 0.7, ("Four in a Row: hard beats normal most games (%d%%)"):format(hv * 100))
local ne = Rate("four", "normal", "easy", 20)
check(ne >= 0.7, ("Four in a Row: normal beats easy most games (%d%%)"):format(ne * 100))

-- five dice: average total alone
local function Avg(lv, games)
  local G, total = MT.Games.dice, 0
  for i = 1, games do
    local _, _, s = Game("dice", { lv }, i * 31)
    total = total + G.Total(s, 1)
  end
  return total / games
end
local e, n, h = Avg("easy", 30), Avg("normal", 30), Avg("hard", 30)
io.stdout:write(("  Five Dice averages: easy %d, normal %d, hard %d\n"):format(e, n, h))
check(e < n and n < h, "Five Dice: each level scores more than the one below")

-- wild cards
local ce = Rate("cards", "hard", "easy", 80)
check(ce > 0.55, ("Wild Cards: hard beats easy more often than not (%d%%)"):format(ce * 100))

-- rock paper scissors: the rules
local G = MT.Games.rps
local s = G.New({ "A", "B" }, 1)
check(#G.Waiting(s) == 2, "both pick at once")
check(G.Legal(s, 2, "pick 2 r") and not G.Legal(s, 1, "pick 2 r"), "you can only pick for your own seat")
G.Apply(s, 2, "pick 2 r")
check(G.Mover(s, "pick 1 p") == 1 and not G.Legal(s, 2, "pick 2 s"), "one pick a round")
check(#G.Waiting(s) == 1 and G.Turn(s) == 1, "then waiting for the other")
G.Apply(s, 1, "pick 1 p")
check(s.wins[1] == 1 and s.history[1][3] == 1 and next(s.picks) == nil, "paper beats rock; the next round starts")
G.Apply(s, 1, "pick 1 s"); G.Apply(s, 2, "pick 2 s")
check(s.wins[1] == 1 and s.wins[2] == 0 and s.round == 3, "a tie round doesn't count")
G.Apply(s, 1, "pick 1 r"); G.Apply(s, 2, "pick 2 s")
G.Apply(s, 2, "pick 2 p"); G.Apply(s, 1, "pick 1 s")
check(G.Result(s) and G.Result(s).winners[1] == 1, "three wins takes it")
check(#G.Waiting(s) == 0 and not G.Legal(s, 2, "pick 2 r"), "nothing to pick once it's over")

-- the computer never peeks at a pick already made this round
local peek = true
for i = 1, 50 do
  local t = G.New({ "A", "B" }, i)
  for _, p in ipairs({ "r", "p", "s", "r", "r" }) do
    G.Apply(t, 1, "pick 1 " .. p); G.Apply(t, 2, "pick 2 " .. G.PICKS[math.random(3)])
  end
  G.Apply(t, 1, "pick 1 r")
  local a = math.random(1000)
  math.randomseed(i); local withPick = G.AI(t, 2, "hard")
  t.picks[1] = "s"
  math.randomseed(i); local other = G.AI(t, 2, "hard")
  if withPick ~= other then peek = false end
end
check(peek, "the computer's pick doesn't depend on the other player's hidden pick")

-- against someone with a habit
local function VsHabit(lv, habit, games)
  local won = 0
  for i = 1, games do
    local t = G.New({ "A", "B" }, i)
    local k = 0
    while not G.Result(t) do
      k = k + 1
      G.Apply(t, 1, "pick 1 " .. habit(t, k))
      G.Apply(t, 2, G.AI(t, 2, lv))
    end
    if G.Result(t).winners[1] == 2 then won = won + 1 end
  end
  return won / games
end
local cycle = function(_, k) return ({ "r", "p", "s" })[(k - 1) % 3 + 1] end
local stay = function(t) local h = t.history[#t.history]; if h and h[3] == 1 then return h[1] end return G.PICKS[math.random(3)] end
local hc, hs = VsHabit("hard", cycle, 60), VsHabit("hard", stay, 60)
local ec = VsHabit("easy", cycle, 60)
io.stdout:write(("  RPS hard vs a cycle %d%%, vs stick-with-a-winner %d%%, easy vs a cycle %d%%\n"):format(hc * 100, hs * 100, ec * 100))
check(hc >= 0.8, "Rock Paper Scissors: hard reads a player who goes round in order")
check(hs >= 0.55, "Rock Paper Scissors: hard does better than chance against a player who sticks with a winner")
check(ec < 0.8, "Rock Paper Scissors: easy doesn't")
H.Finish()
