-- Four in a Row. 7 columns, 6 rows; board[col][row], row 1 at the bottom.
-- A move is the column, "1".."7".
local _, MT = ...

local COLS, ROWS = 7, 6
local G = { key = "four", name = "Four in a Row", minP = 2, maxP = 2,
    about = "Drop pieces in turn. Four in a line, any way, wins." }
G.COLS, G.ROWS = COLS, ROWS

function G.New(seats, seed)
    local b = {}
    for c = 1, COLS do b[c] = {} end
    return { seats = seats, board = b, turn = 1, moves = 0 }
end

local DIRS = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } }

-- The four cells of a line through (c, r) for this player, or nil.
local function LineAt(b, c, r)
    local who = b[c][r]
    if not who then return nil end
    for _, d in ipairs(DIRS) do
        local cells = { { c, r } }
        for _, sign in ipairs({ 1, -1 }) do
            local x, y = c + d[1] * sign, r + d[2] * sign
            while x >= 1 and x <= COLS and y >= 1 and y <= ROWS and b[x][y] == who do
                cells[#cells + 1] = { x, y }
                x, y = x + d[1] * sign, y + d[2] * sign
            end
        end
        if #cells >= 4 then return cells end
    end
end

function G.Result(s)
    return s.result
end

function G.Turn(s)
    if s.result then return nil end
    return s.turn
end

local function Col(act)
    local n = tonumber(act)
    if n and n >= 1 and n <= COLS and n % 1 == 0 then return n end
end

function G.Legal(s, seat, act)
    local c = Col(act)
    return c ~= nil and seat == G.Turn(s) and #s.board[c] < ROWS
end

function G.Apply(s, seat, act)
    local c = Col(act)
    local col = s.board[c]
    col[#col + 1] = seat
    s.moves = s.moves + 1
    s.last = { c, #col }
    local cells = LineAt(s.board, c, #col)
    if cells then s.result = { winners = { seat }, cells = cells }
    elseif s.moves >= COLS * ROWS then s.result = { winners = {}, draw = true } end
    s.turn = 3 - seat
end

-- Would dropping here make a line for this player?
local function Wins(b, c, who)
    local col = b[c]
    if #col >= ROWS then return false end
    col[#col + 1] = who
    local won = LineAt(b, c, #col) ~= nil
    col[#col] = nil
    return won
end

-- Every line of four on the board, for judging a position.
local WINDOWS = {}
for c = 1, COLS do
    for r = 1, ROWS do
        for _, d in ipairs(DIRS) do
            local ec, er = c + d[1] * 3, r + d[2] * 3
            if ec >= 1 and ec <= COLS and er >= 1 and er <= ROWS then
                WINDOWS[#WINDOWS + 1] = { { c, r }, { c + d[1], r + d[2] }, { c + d[1] * 2, r + d[2] * 2 }, { ec, er } }
            end
        end
    end
end
local ORDER = { 4, 3, 5, 2, 6, 1, 7 }

-- How good the board looks for "who": lines nearly made, the middle held.
local function Judge(b, who)
    local v = 0
    for r = 1, #b[4] do v = v + (b[4][r] == who and 3 or -3) end
    for _, w in ipairs(WINDOWS) do
        local mine, theirs = 0, 0
        for _, xy in ipairs(w) do
            local p = b[xy[1]][xy[2]]
            if p == who then mine = mine + 1 elseif p then theirs = theirs + 1 end
        end
        if theirs == 0 then v = v + (mine == 3 and 6 or mine == 2 and 2 or 0)
        elseif mine == 0 then v = v - (theirs == 3 and 7 or theirs == 2 and 2 or 0) end
    end
    return v
end

-- Looks "depth" moves ahead (both sides playing their best).
local function Search(b, who, depth, alpha, beta, moves)
    if moves >= COLS * ROWS then return 0 end
    if depth == 0 then return Judge(b, who) end
    local best = -math.huge
    for _, c in ipairs(ORDER) do
        local col = b[c]
        if #col < ROWS then
            col[#col + 1] = who
            local v
            if LineAt(b, c, #col) then v = 10000 + depth
            else v = -Search(b, 3 - who, depth - 1, -beta, -alpha, moves + 1) end
            col[#col] = nil
            if v > best then best = v end
            if v > alpha then alpha = v end
            if alpha >= beta then break end
        end
    end
    return best
end
G.DEPTH = 5   -- 6 takes about 0.15 s a move: a visible hitch

-- Easy: often misses wins and blocks. Normal: wins, else blocks, else avoids
-- giving the other player a win right above, preferring the middle.
-- Hard: looks five moves ahead.
function G.AI(s, seat, level)
    local b, other = s.board, 3 - seat
    if level == "hard" then
        local pick, best = nil, -math.huge
        for _, c in ipairs(ORDER) do
            local col = b[c]
            if #col < ROWS then
                col[#col + 1] = seat
                local v = LineAt(b, c, #col) and 100000 or -Search(b, other, G.DEPTH - 1, -math.huge, math.huge, s.moves + 1)
                col[#col] = nil
                if v > best then pick, best = c, v end
            end
        end
        return pick and tostring(pick)
    end
    if level == "easy" then
        for c = 1, COLS do if Wins(b, c, seat) and math.random(100) <= 70 then return tostring(c) end end
        for c = 1, COLS do if Wins(b, c, other) and math.random(100) <= 40 then return tostring(c) end end
        local open = {}
        for _, c in ipairs(ORDER) do
            if #b[c] < ROWS then open[#open + 1] = c; if c >= 3 and c <= 5 then open[#open + 1] = c end end
        end
        return tostring(open[math.random(#open)])
    end
    for c = 1, COLS do if Wins(b, c, seat) then return tostring(c) end end
    for c = 1, COLS do if Wins(b, c, other) then return tostring(c) end end
    local safe, any = {}, {}
    for _, c in ipairs({ 4, 3, 5, 2, 6, 1, 7 }) do
        if #b[c] < ROWS then
            any[#any + 1] = c
            b[c][#b[c] + 1] = seat
            local givesWin = Wins(b, c, other)
            b[c][#b[c]] = nil
            if not givesWin then safe[#safe + 1] = c end
        end
    end
    local pool = #safe > 0 and safe or any
    -- mostly the most central safe column, sometimes the next one
    local pick = pool[1]
    if #pool > 1 and math.random(3) == 1 then pick = pool[2] end
    return tostring(pick)
end

MT.AddGame(G)
