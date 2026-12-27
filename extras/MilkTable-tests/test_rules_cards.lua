-- lua5.1 test/test_rules_cards.lua MilkTable <harness dir>
dofile(arg[2] .. "/mockwow.lua"); dofile("helper.lua")
local MT = H.Load(arg[1])
local G = MT.Games.cards
check(G and G.name == "Wild Cards" and G.minP == 2 and G.maxP == 4, "Wild Cards is listed, 2-4 players")
local deck = G.FullDeck()
check(#deck == 108, "108 cards (" .. #deck .. ")")
local n = {}
for _, c in ipairs(deck) do n[c] = (n[c] or 0) + 1 end
check(n.R0 == 1 and n.R7 == 2 and n.GS == 2 and n.BV == 2 and n.YD == 2 and n.WW == 4 and n.W4 == 4, "the right mix")

local s = G.New({ "Ann", "Bob", "Cat" }, 5)
check(#s.hands[1] == 7 and #s.hands[2] == 7 and #s.hands[3] == 7, "seven cards each")
check(#s.deck + #s.discard + 21 == 108, "no card lost")
local top = s.discard[#s.discard]
check(top:sub(2):match("^%d$") and s.colour == top:sub(1, 1), "starts on a number card")
local s2 = G.New({ "Ann", "Bob", "Cat" }, 5)
check(table.concat(s2.hands[2], ",") == table.concat(s.hands[2], ","), "same seed, same deal on every copy")

-- set up exact hands for rule checks
local function Setup(hands, topCard, colour)
  local t = G.New({ "A", "B", "C", "D" }, 1)
  for i = 1, 4 do t.hands[i] = hands[i] or { "R1" } end
  t.discard = { topCard }
  t.colour = colour or topCard:sub(1, 1)
  t.turn, t.dir = 1, 1
  return t
end
local t = Setup({ { "R5", "G7", "B5", "WW" } }, "R3")
check(G.Legal(t, 1, "play R5") and G.Legal(t, 1, "play WW G"), "same colour or a wild")
check(not G.Legal(t, 1, "play G7"), "other colour, other number: refused")
check(not G.Legal(t, 1, "play WW") and not G.Legal(t, 1, "play WW X"), "a wild needs a colour")
check(not G.Legal(t, 1, "play Y9"), "a card you don't hold: refused")
check(not G.Legal(t, 2, "play R1"), "not your turn")
t = Setup({ { "B3", "G7" } }, "R3")
check(G.Legal(t, 1, "play B3"), "same number, other colour")
G.Apply(t, 1, "play B3")
check(t.colour == "B" and G.Turn(t) == 2 and #t.hands[1] == 1, "played: colour changes, next player")

-- skip, reverse, draw two, wild draw four
t = Setup({ { "RS", "R1" } }, "R3")
G.Apply(t, 1, "play RS")
check(G.Turn(t) == 3, "skip jumps the next player")
t = Setup({ { "RV", "R1" } }, "R3")
G.Apply(t, 1, "play RV")
check(G.Turn(t) == 4 and t.dir == -1, "reverse turns it round")
t = Setup({ { "RD", "R1" }, { "B1" } }, "R3")
local deckBefore = #t.deck
G.Apply(t, 1, "play RD")
check(#t.hands[2] == 3 and G.Turn(t) == 3 and #t.deck == deckBefore - 2, "draw two: next player takes 2 and is skipped")
t = Setup({ { "W4", "R1" }, { "B1" } }, "R3")
G.Apply(t, 1, "play W4 Y")
check(#t.hands[2] == 5 and G.Turn(t) == 3 and t.colour == "Y", "wild draw four: 4 cards, skipped, colour chosen")
local two = G.New({ "A", "B" }, 1)
two.hands[1] = { "RV", "R1" }; two.discard = { "R3" }; two.colour = "R"; two.turn = 1
G.Apply(two, 1, "play RV")
check(G.Turn(two) == 1, "with two players reverse acts as skip")

-- drawing
t = Setup({ { "G7", "G8" } }, "R3")
check(not G.Legal(t, 1, "pass"), "can't pass before drawing")
local topDeck = t.deck[#t.deck]
G.Apply(t, 1, "draw")
check(#t.hands[1] == 3 and t.hands[1][3] == topDeck and G.Turn(t) == 1, "draw one, still your turn")
check(not G.Legal(t, 1, "draw"), "only one draw")
check(not G.Legal(t, 1, "play G7"), "after drawing only the drawn card can be played")
check(G.Legal(t, 1, "pass"), "or pass")
G.Apply(t, 1, "pass")
check(G.Turn(t) == 2 and not t.drew, "pass: next player")
-- empty deck reshuffles the played pile (but keeps the top card)
t = Setup({ { "G7" } }, "R3")
t.deck = {}
t.discard = { "B1", "B2", "Y4", "R3" }
G.Apply(t, 1, "draw")
check(#t.hands[1] == 2 and #t.discard == 1 and t.discard[1] == "R3" and #t.deck == 2, "an empty deck reuses the played pile")

-- winning
t = Setup({ { "R5" } }, "R3")
G.Apply(t, 1, "play R5")
local r = G.Result(t)
check(r and r.winners[1] == 1 and G.Turn(t) == nil, "empty hand wins")

-- computer players, 2 to 4 seats
for p = 2, 4 do
  for seed = 1, 15 do
    local seats = {}
    for i = 1, p do seats[i] = "P" .. i end
    local g = G.New(seats, seed * 31 + p)
    local _, err = H.AutoPlay(G, g, 3000)
    if err then check(false, err) break end
    if not G.Result(g) then check(false, p .. " players seed " .. seed .. " never ended") break end
    local total = #g.deck + #g.discard
    for i = 1, p do total = total + #g.hands[i] end
    if total ~= 108 then check(false, "cards lost: " .. total) break end
  end
end
check(true, "computer games with 2-4 players finish and keep all 108 cards")
H.Finish()
