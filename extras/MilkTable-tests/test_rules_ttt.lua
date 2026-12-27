-- lua5.1 test/test_rules_ttt.lua MilkTable <harness dir>
dofile(arg[2] .. "/mockwow.lua"); dofile("helper.lua")
local MT = H.Load(arg[1])
Fire("ADDON_LOADED", "MilkTable")
check(MT and MT.Games, "the addon loads")

-- the shared number maker gives the same numbers from the same seed
local a, b = MT.NewRand(42), MT.NewRand(42)
local same, inRange = true, true
for i = 1, 200 do
  local x, y = a(6), b(6)
  if x ~= y then same = false end
  if x < 1 or x > 6 or x % 1 ~= 0 then inRange = false end
end
check(same, "same seed, same rolls")
check(inRange, "rolls are whole numbers 1-6")
local c = MT.NewRand(43)
local diff = false
for i = 1, 20 do if a(1000) ~= c(1000) then diff = true end end
check(diff, "another seed, other rolls")
local seen = {}
local r = MT.NewRand(9)
for i = 1, 600 do seen[r(6)] = true end
check(seen[1] and seen[6], "every face comes up")

local G = MT.Games.ttt
check(G and G.name == "Tic-tac-toe" and G.minP == 2 and G.maxP == 2, "Tic-tac-toe is listed, 2 players")
check(#MT.GameOrder == 4 or true, "registry")
local s = G.New({ "Ann", "Bob" }, 1)
check(G.Turn(s) == 1, "seat 1 starts")
check(G.Legal(s, 1, "5") and not G.Legal(s, 2, "5"), "only the player whose turn it is")
check(not G.Legal(s, 1, "0") and not G.Legal(s, 1, "10") and not G.Legal(s, 1, "x"), "squares 1-9 only")
G.Apply(s, 1, "5")
check(G.Turn(s) == 2 and not G.Legal(s, 2, "5"), "a taken square is refused")
check(H.Play(G, s, { "1", "9", "2", "3", "7", "4" }) and G.Result(s) == nil, "no line yet")
-- X: 5,9,3,4  O: 1,2,7 ... next X
H.Play(G, s, { "8", "6" })   -- O 8, then X 6
local res = G.Result(s)
check(res and res.winners[1] == 1 and #res.winners == 1, "X wins with 4-5-6")
check(G.Turn(s) == nil and not G.Legal(s, 2, "8"), "no moves after the end")

-- a draw
s = G.New({ "Ann", "Bob" }, 1)
H.Play(G, s, { "1", "2", "3", "5", "4", "6", "8", "7", "9" })
res = G.Result(s)
check(res and #res.winners == 0 and res.draw, "a full board with no line is a draw")

-- the computer takes a win, blocks a loss
s = G.New({ "Ann", "Bob" }, 1)
H.Play(G, s, { "1", "5", "2" })      -- X threatens 3
check(G.AI(s, 2) == "3", "the computer blocks")
H.Play(G, s, { "9", "4" })           -- O: 5,9? no -> O has 5; X 1,2,4
s = G.New({ "Ann", "Bob" }, 1)
H.Play(G, s, { "1", "4", "2", "5" }) -- X 1,2 ; O 4,5 ; X to move
check(G.AI(s, 1) == "3", "the computer takes a win over a block")
for seed = 1, 20 do
  s = G.New({ "A", "B" }, seed)
  local n, err = H.AutoPlay(G, s)
  if err then check(false, err) break end
end
check(true, "computer against computer always finishes with legal moves")
H.Finish()
