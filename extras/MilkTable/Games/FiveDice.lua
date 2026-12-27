-- Five Dice. Up to three rolls a turn, keep the dice you like, then fill one
-- box. 13 rounds. Moves: "roll" or "roll 11000" (1 = keep that die),
-- "score <box>".
local _, MT = ...

local G = { key = "dice", name = "Five Dice", minP = 1, maxP = 4, PAUSE = 1.4,
    about = "Roll up to three times, keep what you like, fill a box. Highest total wins." }

G.BOXES = {
    { key = "ones", name = "Ones" }, { key = "twos", name = "Twos" }, { key = "threes", name = "Threes" },
    { key = "fours", name = "Fours" }, { key = "fives", name = "Fives" }, { key = "sixes", name = "Sixes" },
    { key = "kind3", name = "Three of a kind" }, { key = "kind4", name = "Four of a kind" },
    { key = "house", name = "Full house" }, { key = "small", name = "Small straight" },
    { key = "large", name = "Large straight" }, { key = "five", name = "Five of a kind" },
    { key = "chance", name = "Chance" },
}
local UPPER = { ones = 1, twos = 2, threes = 3, fours = 4, fives = 5, sixes = 6 }
local IS_BOX = {}
for _, b in ipairs(G.BOXES) do IS_BOX[b.key] = true end
G.BONUS_AT, G.BONUS = 63, 35

local function Counts(d)
    local c, sum = { 0, 0, 0, 0, 0, 0 }, 0
    for _, v in ipairs(d) do c[v] = c[v] + 1; sum = sum + v end
    return c, sum
end

local function Run(c)   -- longest run of faces in a row
    local best, cur = 0, 0
    for f = 1, 6 do
        if c[f] > 0 then cur = cur + 1; if cur > best then best = cur end else cur = 0 end
    end
    return best
end

function G.ScoreFor(box, d)
    local c, sum = Counts(d)
    if UPPER[box] then return c[UPPER[box]] * UPPER[box] end
    local most, two = 0, false
    for f = 1, 6 do
        if c[f] > most then most = c[f] end
        if c[f] == 2 then two = true end
    end
    if box == "kind3" then return most >= 3 and sum or 0 end
    if box == "kind4" then return most >= 4 and sum or 0 end
    if box == "house" then return (most == 3 and two) and 25 or 0 end
    if box == "small" then return Run(c) >= 4 and 30 or 0 end
    if box == "large" then return Run(c) >= 5 and 40 or 0 end
    if box == "five" then return most == 5 and 50 or 0 end
    if box == "chance" then return sum end
    return 0
end

function G.Upper(s, seat)
    local t = 0
    for k in pairs(UPPER) do t = t + (s.scores[seat][k] or 0) end
    return t
end

function G.Total(s, seat)
    local t = 0
    for _, v in pairs(s.scores[seat]) do t = t + v end
    if G.Upper(s, seat) >= G.BONUS_AT then t = t + G.BONUS end
    return t
end

function G.New(seats, seed)
    local s = { seats = seats, scores = {}, dice = { 1, 2, 3, 4, 5 }, rolls = 0, turn = 1, filled = 0,
        rand = MT.NewRand(seed) }
    for i = 1, #seats do s.scores[i] = {} end
    return s
end

function G.Result(s) return s.result end
function G.Turn(s)
    if s.result then return nil end
    return s.turn
end

local function Parse(act)
    act = tostring(act or "")
    if act == "roll" then return "roll", "00000" end
    local mask = act:match("^roll ([01][01][01][01][01])$")
    if mask then return "roll", mask end
    local box = act:match("^score (%w+)$")
    if box then return "score", box end
end

function G.Legal(s, seat, act)
    if seat == nil or seat ~= G.Turn(s) then return false end
    local kind, arg = Parse(act)
    if kind == "roll" then return s.rolls < 3 end
    if kind == "score" then return s.rolls > 0 and IS_BOX[arg] and s.scores[seat][arg] == nil end
    return false
end

function G.Apply(s, seat, act)
    local kind, arg = Parse(act)
    if kind == "roll" then
        for i = 1, 5 do
            if s.rolls == 0 or arg:sub(i, i) ~= "1" then s.dice[i] = s.rand(6) end
        end
        s.rolls = s.rolls + 1
        s.kept = s.rolls < 3 and arg or nil
    else
        s.scores[seat][arg] = G.ScoreFor(arg, s.dice)
        s.filled = s.filled + 1
        s.rolls, s.kept = 0, nil
        s.lastScore = { seat = seat, box = arg, points = s.scores[seat][arg] }
        if s.filled >= 13 * #s.seats then
            local best, winners = -1, {}
            for i = 1, #s.seats do
                local t = G.Total(s, i)
                if t > best then best, winners = t, { i } elseif t == best then winners[#winners + 1] = i end
            end
            s.result = { winners = winners }
        else
            s.turn = s.turn % #s.seats + 1
        end
    end
end

-- What a box is usually worth in a good game: scoring above it is a gain,
-- below it a loss (the hard computer weighs boxes this way).
local PAR = { ones = 2.5, twos = 5.5, threes = 8.5, fours = 11.5, fives = 14.5, sixes = 17.5,
    kind3 = 20, kind4 = 12, house = 18, small = 22, large = 17, five = 12, chance = 22 }

local function Worth(box, dice, mine)
    local p = G.ScoreFor(box, dice)
    local v = p - PAR[box]
    if UPPER[box] and p >= 3 * UPPER[box] then v = v + 4 end   -- on course for the 35 bonus
    if box == "five" and p > 0 then v = v + 30 end
    return v
end

local function BestBox(dice, mine)
    local best, bestV
    for _, b in ipairs(G.BOXES) do
        if not mine[b.key] then
            local v = Worth(b.key, dice, mine)
            if not best or v > bestV then best, bestV = b.key, v end
        end
    end
    return best, bestV
end

-- Hard: tries every set of dice to keep, rerolls the rest in its head a few
-- dozen times, and keeps the set that does best on average.
local function HardAI(s, seat)
    local mine = s.scores[seat]
    if s.rolls == 0 then return "roll" end
    if s.rolls < 3 then
        local bestMask, bestV = nil, -math.huge
        local tries = 30
        local trial = {}
        for m = 0, 31 do
            local keep, total = {}, 0
            for i = 1, 5 do keep[i] = math.floor(m / 2 ^ (i - 1)) % 2 == 1 end
            local n = m == 31 and 1 or tries
            for _ = 1, n do
                for i = 1, 5 do trial[i] = keep[i] and s.dice[i] or math.random(6) end
                local _, v = BestBox(trial, mine)
                total = total + v
            end
            local avg = total / n
            if avg > bestV then bestMask, bestV = keep, avg end
        end
        local all = true
        for i = 1, 5 do if not bestMask[i] then all = false end end
        if not all then
            local mask = {}
            for i = 1, 5 do mask[i] = bestMask[i] and "1" or "0" end
            return "roll " .. table.concat(mask)
        end
    end
    return "score " .. BestBox(s.dice, mine)
end

-- Computer. Easy: keeps what it has most of, sometimes stops early, takes the
-- box worth the most. Normal: keeps the face it has most of (or a straight
-- start), takes a big box when it shows, else the box worth the most, saving
-- Chance. Hard: works out what to keep (see HardAI).
local GIVE_UP = { "ones", "five", "twos", "large", "kind4", "threes", "small", "house", "fours", "kind3", "fives", "sixes", "chance" }
function G.AI(s, seat, level)
    if level == "hard" then return HardAI(s, seat) end
    local mine = s.scores[seat]
    if s.rolls == 0 then return "roll" end
    if level == "easy" then
        if s.rolls < 3 and math.random(100) > 30 then
            local c = Counts(s.dice)
            local face, most = 6, 0
            for f = 6, 1, -1 do if c[f] > most then face, most = f, c[f] end end
            local mask = {}
            for i, v in ipairs(s.dice) do mask[i] = v == face and "1" or "0" end
            return "roll " .. table.concat(mask)
        end
        local bestBox, bestPts = nil, -1
        for _, b in ipairs(G.BOXES) do
            if not mine[b.key] then
                local p = G.ScoreFor(b.key, s.dice)
                if p > bestPts then bestBox, bestPts = b.key, p end
            end
        end
        return "score " .. bestBox
    end
    for _, big in ipairs({ "five", "large", "house" }) do
        if not mine[big] and G.ScoreFor(big, s.dice) > 0 then return "score " .. big end
    end
    if s.rolls < 3 then
        local c = Counts(s.dice)
        local face, most = 6, 0
        for f = 6, 1, -1 do if c[f] > most then face, most = f, c[f] end end
        local mask = {}
        if most <= 1 and (not mine.small or not mine.large) then
            local used = {}   -- keep one of each face 2-5 (straight start)
            for i, v in ipairs(s.dice) do
                local keep = v >= 2 and v <= 5 and not used[v]
                if keep then used[v] = true end
                mask[i] = keep and "1" or "0"
            end
        else
            for i, v in ipairs(s.dice) do mask[i] = v == face and "1" or "0" end
        end
        return "roll " .. table.concat(mask)
    end
    local bestBox, bestPts = nil, 0
    for _, b in ipairs(G.BOXES) do
        if not mine[b.key] then
            local p = G.ScoreFor(b.key, s.dice)
            if b.key == "chance" then p = p - 10 end   -- save Chance for a bad turn
            if p > bestPts then bestBox, bestPts = b.key, p end
        end
    end
    if bestBox then return "score " .. bestBox end
    for _, k in ipairs(GIVE_UP) do if not mine[k] then return "score " .. k end end
end

MT.AddGame(G)
