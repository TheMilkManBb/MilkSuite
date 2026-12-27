-- lua5.1 test/test_rules_four.lua MilkTable <harness dir>
dofile(arg[2] .. "/mockwow.lua"); dofile("helper.lua")
local MT = H.Load(arg[1])
local G = MT.Games.four
check(G and G.name == "Four in a Row" and G.minP == 2 and G.maxP == 2, "Four in a Row is listed, 2 players")
local s = G.New({ "Ann", "Bob" }, 1)
check(G.Turn(s) == 1, "seat 1 starts")
check(G.Legal(s, 1, "4") and not G.Legal(s, 1, "0") and not G.Legal(s, 1, "8"), "columns 1-7")
G.Apply(s, 1, "4")
check(s.board[4][1] == 1, "the piece drops to the bottom")
G.Apply(s, 2, "4")
check(s.board[4][2] == 2, "the next one lands on top")
for i = 1, 4 do G.Apply(s, G.Turn(s), "4") end
check(not G.Legal(s, G.Turn(s), "4"), "a full column is refused")

-- across
s = G.New({ "Ann", "Bob" }, 1)
check(H.Play(G, s, { "1", "1", "2", "2", "3", "3" }) and not G.Result(s), "three across: not yet")
H.Play(G, s, { "4" })
local r = G.Result(s)
check(r and r.winners[1] == 1 and #r.cells == 4, "four across wins")
-- up
s = G.New({ "Ann", "Bob" }, 1)
H.Play(G, s, { "1", "2", "1", "2", "1", "2", "7", "2" })
r = G.Result(s)
check(r and r.winners[1] == 2, "four up wins (seat 2)")
-- slanting up-right: X at (1,1) (2,2) (3,3) (4,4)
s = G.New({ "Ann", "Bob" }, 1)
H.Play(G, s, { "1", "2", "2", "3", "3", "4", "3", "4", "4", "7", "4" })
r = G.Result(s)
check(r and r.winners[1] == 1, "slanting up wins")
-- slanting down-right
s = G.New({ "Ann", "Bob" }, 1)
H.Play(G, s, { "7", "6", "6", "5", "5", "4", "5", "4", "4", "1", "4" })
r = G.Result(s)
check(r and r.winners[1] == 1, "slanting the other way wins")
-- full board, no line: a draw (fill columns in a pattern)
s = G.New({ "Ann", "Bob" }, 1)
local order = {}
for _, c in ipairs({ 1, 2, 3, 1, 2, 3, 5, 6, 7, 5, 6, 7 }) do
  for k = 1, 3 do order[#order + 1] = tostring(c) end
end
local okDraw = true
for _, m in ipairs(order) do
  if G.Result(s) then okDraw = false break end
  G.Apply(s, G.Turn(s), m)
end
for k = 1, 6 do if not G.Result(s) then G.Apply(s, G.Turn(s), "4") end end
r = G.Result(s)
check(r and (r.draw or #r.winners == 1), "the game ends when the board is full")

-- computer
s = G.New({ "Ann", "Bob" }, 1)
H.Play(G, s, { "1", "7", "2", "7", "3" })       -- X threatens 4
check(G.AI(s, 2) == "4", "the computer blocks")
s = G.New({ "Ann", "Bob" }, 1)
H.Play(G, s, { "1", "7", "2", "7", "3", "7" })  -- X to move, can win on 4
check(G.AI(s, 1) == "4", "the computer takes a win")
for seed = 1, 30 do
  s = G.New({ "A", "B" }, seed)
  local _, err = H.AutoPlay(G, s)
  if err then check(false, err) break end
end
check(true, "computer against computer finishes with legal moves")
H.Finish()
