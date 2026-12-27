-- Tic-tac-toe. Squares 1-9, left to right, top to bottom. A move is "1".."9".
local _, MT = ...

local LINES = { {1,2,3}, {4,5,6}, {7,8,9}, {1,4,7}, {2,5,8}, {3,6,9}, {1,5,9}, {3,5,7} }
local G = { key = "ttt", name = "Tic-tac-toe", minP = 2, maxP = 2,
    about = "Three in a line wins." }

function G.New(seats, seed)
    return { seats = seats, board = {}, turn = 1, moves = 0 }
end

local function Winner(b)
    for _, l in ipairs(LINES) do
        local v = b[l[1]]
        if v and v == b[l[2]] and v == b[l[3]] then return v, l end
    end
end

function G.Result(s)
    if s.result then return s.result end
    local w, line = Winner(s.board)
    if w then s.result = { winners = { w }, line = line }
    elseif s.moves >= 9 then s.result = { winners = {}, draw = true } end
    return s.result
end

function G.Turn(s)
    if G.Result(s) then return nil end
    return s.turn
end

local function Square(act)
    local n = tonumber(act)
    if n and n >= 1 and n <= 9 and n % 1 == 0 then return n end
end

function G.Legal(s, seat, act)
    local n = Square(act)
    return n ~= nil and seat == G.Turn(s) and s.board[n] == nil
end

function G.Apply(s, seat, act)
    s.board[Square(act)] = seat
    s.moves = s.moves + 1
    s.turn = 3 - seat
end

-- Win if possible, else block, else middle, corners, sides.
function G.AI(s, seat)
    local function Completes(who)
        for _, l in ipairs(LINES) do
            local mine, empty = 0, nil
            for _, q in ipairs(l) do
                if s.board[q] == who then mine = mine + 1 elseif s.board[q] == nil then empty = q end
            end
            if mine == 2 and empty then return empty end
        end
    end
    local q = Completes(seat) or Completes(3 - seat)
    if q then return tostring(q) end
    for _, c in ipairs({ 5, 1, 3, 7, 9, 2, 4, 6, 8 }) do
        if s.board[c] == nil then return tostring(c) end
    end
end

MT.AddGame(G)
