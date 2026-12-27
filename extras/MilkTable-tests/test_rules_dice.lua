-- lua5.1 test/test_rules_dice.lua MilkTable <harness dir>
dofile(arg[2] .. "/mockwow.lua"); dofile("helper.lua")
local MT = H.Load(arg[1])
local G = MT.Games.dice
check(G and G.name == "Five Dice" and G.minP == 1 and G.maxP == 4, "Five Dice is listed, 1-4 players")
check(#G.BOXES == 13, "13 boxes")

-- scoring each box
local S = G.ScoreFor
check(S("ones", { 1, 1, 3, 4, 1 }) == 3 and S("sixes", { 6, 6, 2, 3, 6 }) == 18, "number boxes add that number")
check(S("kind3", { 3, 3, 3, 2, 5 }) == 16 and S("kind3", { 3, 3, 2, 2, 5 }) == 0, "three of a kind adds all dice")
check(S("kind4", { 4, 4, 4, 4, 1 }) == 17 and S("kind4", { 4, 4, 4, 1, 1 }) == 0, "four of a kind")
check(S("house", { 2, 2, 5, 5, 5 }) == 25 and S("house", { 2, 2, 2, 2, 5 }) == 0, "full house 25")
check(S("small", { 1, 2, 3, 4, 6 }) == 30 and S("small", { 3, 4, 5, 6, 6 }) == 30 and S("small", { 1, 2, 3, 5, 6 }) == 0, "small straight 30")
check(S("large", { 2, 3, 4, 5, 6 }) == 40 and S("large", { 1, 2, 3, 4, 6 }) == 0, "large straight 40")
check(S("five", { 5, 5, 5, 5, 5 }) == 50 and S("five", { 5, 5, 5, 5, 4 }) == 0, "five of a kind 50")
check(S("chance", { 1, 2, 3, 4, 6 }) == 16, "chance adds all dice")

-- a turn
local s = G.New({ "Ann", "Bob" }, 7)
check(G.Turn(s) == 1 and s.rolls == 0, "seat 1 starts, no rolls yet")
check(not G.Legal(s, 1, "score chance"), "can't score before rolling")
check(G.Legal(s, 1, "roll") and not G.Legal(s, 2, "roll"), "only the player whose turn it is rolls")
G.Apply(s, 1, "roll")
local first = { unpack(s.dice) }
check(s.rolls == 1 and #s.dice == 5, "five dice rolled")
local s2 = G.New({ "Ann", "Bob" }, 7)
G.Apply(s2, 1, "roll")
check(table.concat(s2.dice, ",") == table.concat(first, ","), "the same seed rolls the same dice on every copy")
G.Apply(s, 1, "roll 11000")
check(s.dice[1] == first[1] and s.dice[2] == first[2] and s.rolls == 2, "kept dice stay put")
check(not G.Legal(s, 1, "roll 1100"), "a keep list must cover five dice")
G.Apply(s, 1, "roll 11111")
check(s.rolls == 3 and not G.Legal(s, 1, "roll"), "three rolls a turn")
check(not G.Legal(s, 1, "score nope"), "unknown box refused")
local expect = S("chance", s.dice)
G.Apply(s, 1, "score chance")
check(s.scores[1].chance == expect, "the box gets the dice's points")
check(G.Turn(s) == 2 and s.rolls == 0, "then it's the next player's turn")
G.Apply(s, 2, "roll")
G.Apply(s, 2, "score chance")
G.Apply(s, 1, "roll")
check(not G.Legal(s, 1, "score chance"), "a filled box can't be used again")

-- the bonus
local t = G.New({ "Ann" }, 1)
t.scores[1] = { ones = 3, twos = 6, threes = 9, fours = 12, fives = 15, sixes = 18 }
check(G.Total(t, 1) == 63 + 35, "35 bonus at 63 or more in the top boxes")
t.scores[1].sixes = 12
check(G.Total(t, 1) == 57, "no bonus under 63")

-- whole games, computer players
for seed = 1, 10 do
  s = G.New({ "A", "B", "C" }, seed)
  local n, err = H.AutoPlay(G, s, 2000)
  if err then check(false, err) break end
end
local r = G.Result(s)
check(r and #r.winners >= 1, "a game ends after 13 rounds with a winner")
local filled = 0
for _ in pairs(s.scores[2]) do filled = filled + 1 end
check(filled == 13, "every box filled")
local best = math.max(G.Total(s, 1), G.Total(s, 2), G.Total(s, 3))
check(G.Total(s, r.winners[1]) == best, "the highest total wins")
s = G.New({ "Solo" }, 3)
H.AutoPlay(G, s)
check(G.Result(s) and G.Result(s).winners[1] == 1, "one player can play alone")
H.Finish()
