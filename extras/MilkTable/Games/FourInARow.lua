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

-- Win; else block; else avoid giving the other player a win right above;
-- prefer the middle.
function G.AI(s, seat)
    local b, other = s.board, 3 - seat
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
