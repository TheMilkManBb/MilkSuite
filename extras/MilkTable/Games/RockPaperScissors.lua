-- Rock Paper Scissors. Both players pick at the same time; the picks show when
-- both are in. First to win three rounds wins (a tie round doesn't count).
-- A move is "pick <seat> <r|p|s>": it names the seat because either player
-- can move first.
local _, MT = ...

local G = { key = "rps", name = "Rock Paper Scissors", minP = 2, maxP = 2,
    about = "Pick at the same time: rock beats scissors, scissors beat paper, paper beats rock. First to three wins." }
G.TO_WIN = 3
G.NAMES = { r = "Rock", p = "Paper", s = "Scissors" }
G.BEATS = { r = "s", s = "p", p = "r" }       -- what each one beats
local LOSES_TO = { s = "r", p = "s", r = "p" } -- what beats each one
G.PICKS = { "r", "p", "s" }

function G.New(seats, seed)
    return { seats = seats, picks = {}, wins = { 0, 0 }, round = 1, history = {} }
end

function G.Result(s) return s.result end

-- Seats still to pick this round.
function G.Waiting(s)
    if s.result then return {} end
    local w = {}
    for i = 1, 2 do if not s.picks[i] then w[#w + 1] = i end end
    return w
end

function G.Turn(s) return G.Waiting(s)[1] end

local function Parse(act)
    local seat, pick = tostring(act or ""):match("^pick ([12]) ([rps])$")
    return tonumber(seat), pick
end

-- Who a move belongs to (the table asks, as either player can move first).
function G.Mover(s, act) return (Parse(act)) end

function G.Legal(s, seat, act)
    local who, pick = Parse(act)
    return who ~= nil and who == seat and not s.result and s.picks[seat] == nil and pick ~= nil
end

function G.Winner(a, b)
    if a == b then return nil end
    return G.BEATS[a] == b and 1 or 2
end

function G.Apply(s, seat, act)
    local _, pick = Parse(act)
    s.picks[seat] = pick
    if s.picks[1] and s.picks[2] then
        local w = G.Winner(s.picks[1], s.picks[2])
        s.history[#s.history + 1] = { s.picks[1], s.picks[2], w }
        if w then s.wins[w] = s.wins[w] + 1 end
        s.picks = {}
        s.round = s.round + 1
        if w and s.wins[w] >= G.TO_WIN then s.result = { winners = { w } } end
    end
end

-- Computer. It only ever looks at past rounds, never at a pick already made
-- this round. Easy: any of the three. Normal: plays against what you pick most,
-- half the time. Hard: learns what you tend to pick after each result (win,
-- lose or tie, and what you just picked) and plays against that.
function G.AI(s, seat, level)
    if s.picks[seat] or s.result then return nil end
    local function As(p) return "pick " .. seat .. " " .. p end
    local them = 3 - seat
    local h = s.history
    if level == "easy" or #h == 0 then return As(G.PICKS[math.random(3)]) end
    if level ~= "hard" then
        if math.random(2) == 1 then return As(G.PICKS[math.random(3)]) end
        local n = { r = 0, p = 0, s = 0 }
        for _, r in ipairs(h) do n[r[them]] = n[r[them]] + 1 end
        local most = "r"
        for _, p in ipairs(G.PICKS) do if n[p] > n[most] then most = p end end
        return As(LOSES_TO[most])
    end
    -- hard: score each guess of their next pick from what they did in the same spot before
    local function Spot(i)   -- what happened in round i, from their side
        local r = h[i]
        local res = r[3] == nil and "t" or (r[3] == them and "w" or "l")
        return r[them] .. res
    end
    local score = { r = 0.1, p = 0.1, s = 0.1 }
    local last = Spot(#h)
    for i = 1, #h - 1 do
        local weight = 0.6 + i / #h        -- later rounds count more
        if Spot(i) == last then score[h[i + 1][them]] = score[h[i + 1][them]] + 2 * weight end
        score[h[i + 1][them]] = score[h[i + 1][them]] + 0.3 * weight
    end
    -- most people stick with a winner and move on from a loser
    local lastPick, lastRes = last:sub(1, 1), last:sub(2, 2)
    if lastRes == "w" then score[lastPick] = score[lastPick] + 0.8
    elseif lastRes == "l" then score[LOSES_TO[lastPick]] = score[LOSES_TO[lastPick]] + 0.8 end
    local guess, best = "r", -1
    for _, p in ipairs(G.PICKS) do if score[p] > best then guess, best = p, score[p] end end
    if math.random(100) <= 12 then return As(G.PICKS[math.random(3)]) end   -- so it can't be read back
    return As(LOSES_TO[guess])
end

MT.AddGame(G)
