-- Wild Cards: match the top card by colour or by number/sign. First to
-- empty their hand wins. Cards are two letters: colour R G B Y, then 0-9,
-- S (skip), V (reverse), D (draw two). Wilds: WW (wild), W4 (wild draw four).
-- Moves: "play R5", "play WW G" (a wild names its colour), "draw", "pass".
local _, MT = ...

local G = { key = "cards", name = "Wild Cards", minP = 2, maxP = 4,
    about = "Match the colour or the number. Skips, reverses, draw twos and wilds. First to empty their hand wins." }
G.COLOURS = { "R", "G", "B", "Y" }
G.COLOUR_NAMES = { R = "Red", G = "Green", B = "Blue", Y = "Yellow" }
local IS_COLOUR = { R = true, G = true, B = true, Y = true }
G.HAND = 7

function G.FullDeck()
    local d = {}
    for _, c in ipairs(G.COLOURS) do
        d[#d + 1] = c .. "0"
        for _, k in ipairs({ "1", "2", "3", "4", "5", "6", "7", "8", "9", "S", "V", "D" }) do
            d[#d + 1] = c .. k; d[#d + 1] = c .. k
        end
    end
    for i = 1, 4 do d[#d + 1] = "WW"; d[#d + 1] = "W4" end
    return d
end

function G.IsWild(card) return card:sub(1, 1) == "W" end

function G.Name(card)
    if card == "WW" then return "Wild" elseif card == "W4" then return "Wild draw four" end
    local k = card:sub(2)
    local kind = k == "S" and "Skip" or k == "V" and "Reverse" or k == "D" and "Draw two" or k
    return G.COLOUR_NAMES[card:sub(1, 1)] .. " " .. kind
end

local function Draw(s, seat, n)
    for _ = 1, n do
        if #s.deck == 0 and #s.discard > 1 then   -- reuse the played pile, keep the top card
            local top = table.remove(s.discard)
            s.deck, s.discard = s.discard, { top }
            MT.Shuffle(s.deck, s.rand)
        end
        local c = table.remove(s.deck)
        if not c then return end
        local h = s.hands[seat]
        h[#h + 1] = c
    end
end

function G.New(seats, seed)
    local s = { seats = seats, hands = {}, discard = {}, turn = 1, dir = 1, rand = MT.NewRand(seed) }
    s.deck = MT.Shuffle(G.FullDeck(), s.rand)
    for i = 1, #seats do s.hands[i] = {} end
    for _ = 1, G.HAND do for i = 1, #seats do Draw(s, i, 1) end end
    -- turn up a number card to start (others go to the bottom of the deck)
    while true do
        local c = table.remove(s.deck)
        if c:sub(2):match("^%d$") then s.discard[1] = c; s.colour = c:sub(1, 1) break end
        table.insert(s.deck, 1, c)
    end
    return s
end

function G.Result(s) return s.result end
function G.Turn(s)
    if s.result then return nil end
    return s.turn
end
function G.Top(s) return s.discard[#s.discard] end

local function Next(s, steps)
    local n = #s.seats
    return ((s.turn - 1 + s.dir * steps) % n) + 1
end

function G.Matches(s, card)
    if G.IsWild(card) then return true end
    local top = G.Top(s)
    return card:sub(1, 1) == s.colour or card:sub(2) == top:sub(2)
end

local function Parse(act)
    act = tostring(act or "")
    if act == "draw" or act == "pass" then return act end
    local card, colour = act:match("^play (%w%w) ?(%a?)$")
    if card then return "play", card, colour ~= "" and colour or nil end
end

local function Holds(h, card)
    for i, c in ipairs(h) do if c == card then return i end end
end

function G.Legal(s, seat, act)
    if seat == nil or seat ~= G.Turn(s) then return false end
    local kind, card, colour = Parse(act)
    if kind == "draw" then return not s.drew end
    if kind == "pass" then return s.drew == true end
    if kind ~= "play" then return false end
    if not Holds(s.hands[seat], card) then return false end
    if s.drew and card ~= s.drawnCard then return false end
    if G.IsWild(card) then
        if not (colour and IS_COLOUR[colour]) then return false end
    elseif colour then return false end
    return G.Matches(s, card)
end

function G.Apply(s, seat, act)
    local kind, card, colour = Parse(act)
    if kind == "draw" then
        local before = #s.hands[seat]
        Draw(s, seat, 1)
        s.drew = true
        s.drawnCard = #s.hands[seat] > before and s.hands[seat][#s.hands[seat]] or nil
        return
    end
    s.drew, s.drawnCard = false, nil
    if kind == "pass" then s.turn = Next(s, 1) return end
    local h = s.hands[seat]
    table.remove(h, Holds(h, card))
    s.discard[#s.discard + 1] = card
    s.colour = G.IsWild(card) and colour or card:sub(1, 1)
    s.last = { seat = seat, card = card }
    if #h == 0 then s.result = { winners = { seat } } return end
    local k = card:sub(2)
    if k == "S" then s.turn = Next(s, 2)
    elseif k == "V" then
        if #s.seats == 2 then s.turn = Next(s, 2) else s.dir = -s.dir; s.turn = Next(s, 1) end
    elseif k == "D" or card == "W4" then
        local victim = Next(s, 1)
        Draw(s, victim, k == "D" and 2 or 4)
        s.turn = Next(s, 2)
    else
        s.turn = Next(s, 1)
    end
end

local function BestColour(h)
    local n, best, pick = {}, -1, "R"
    for _, c in ipairs(h) do
        local col = c:sub(1, 1)
        if IS_COLOUR[col] then n[col] = (n[col] or 0) + 1 end
    end
    for _, col in ipairs(G.COLOURS) do
        if (n[col] or 0) > best then best, pick = n[col] or 0, col end
    end
    return pick
end

-- Computer: play a matching coloured card (action cards first), keep wilds
-- for last, else draw; play the drawn card if it fits, else pass.
function G.AI(s, seat)
    local h = s.hands[seat]
    local function PlayAct(card)
        return "play " .. card .. (G.IsWild(card) and (" " .. BestColour(h)) or "")
    end
    if s.drew then
        if s.drawnCard and G.Matches(s, s.drawnCard) then return PlayAct(s.drawnCard) end
        return "pass"
    end
    local best, bestRank
    for _, c in ipairs(h) do
        if G.Matches(s, c) then
            local rank = G.IsWild(c) and 1 or (c:sub(2):match("%d") and 2 or 3)
            if not best or rank > bestRank then best, bestRank = c, rank end
        end
    end
    if best then return PlayAct(best) end
    return "draw"
end

MT.AddGame(G)
