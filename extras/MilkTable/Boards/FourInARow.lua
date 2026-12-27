-- Four in a Row: a blue board with round holes. Point at a column and your
-- piece waits above it, with a glow where it will land; pieces drop in behind
-- the board's front and bounce.
local _, MT = ...
local K = MT.Kit

local CELL, LANE, PAD = 54, 62, 10
local G
local function XY(c, r) return PAD + (c - 1) * CELL + CELL / 2, LANE + PAD + (G.ROWS - r) * CELL + CELL / 2 end

local function Piece(parent, size, layer)
    local p = K.Tex(parent, layer or "ARTWORK", "disc", size, size)
    p:Hide()
    return p
end

local Update
local function Ghost(b, t)
    local s, seat = t.state, MT.MySeat()
    local c = b.hover
    local mine = t.status == "playing" and seat and G.Turn(s) == seat
    if not (c and mine and #s.board[c] < G.ROWS) then b.ghost:Hide(); b.landing:Hide() return end
    local col = K.SEAT[seat]
    local x = XY(c, 1)
    K.At(b.ghost, b.wrap, x, LANE / 2)
    b.ghost:SetVertexColor(col[1], col[2], col[3], 0.9)
    b.ghost:Show()
    local lx, ly = XY(c, #s.board[c] + 1)
    K.At(b.landing, b.wrap, lx, ly)
    b.landing:SetVertexColor(col[1], col[2], col[3], 0.35)
    b.landing:Show()
end

local function Drop(b, c, r, who)
    local x, y1 = XY(c, r)
    local y0 = LANE / 2
    local g = 3200
    local fall = math.sqrt(2 * (y1 - y0) / g)
    local col = K.SEAT[who]
    b.faller:SetVertexColor(col[1], col[2], col[3])
    b.faller:Show()
    b.falling = { c, r }
    local len = fall + 0.14
    K.Run(b.faller, len, function(p)
        local tau = p * len
        local y
        if tau < fall then y = y0 + 0.5 * g * tau * tau
        else y = y1 - 7 * math.sin(math.pi * (tau - fall) / 0.14) end
        K.At(b.faller, b.wrap, x, math.min(y, y1))
    end, function()
        b.faller:Hide()
        b.falling = nil
        if MT.table and MT.table.game == "four" then Update(b, MT.table) end
    end)
end

Update = function(b, t)
    local s = t.state
    -- a new piece: drop it in (only one move on from what's shown, else just show the board)
    if s.moves == (b.seen or 0) + 1 and s.last then
        b.seen = s.moves
        Drop(b, s.last[1], s.last[2], s.board[s.last[1]][s.last[2]])
    elseif s.moves ~= b.seen then
        b.seen = s.moves
        K.Finish(b.faller)
    end
    local win = {}
    if s.result and s.result.cells then for _, xy in ipairs(s.result.cells) do win[xy[1] .. ":" .. xy[2]] = true end end
    local mine = t.status == "playing" and G.Turn(s) == MT.MySeat()
    local falling = b.falling
    local wi = 0
    for c = 1, G.COLS do
        for r = 1, G.ROWS do
            local cell, who = b.cells[c][r], s.board[c][r]
            local hidden = falling and falling[1] == c and falling[2] == r
            cell.piece:SetShown(who ~= nil and not hidden)
            if who then cell.piece:SetVertexColor(unpack(K.SEAT[who])) end
            if win[c .. ":" .. r] and not falling then
                wi = wi + 1
                local g = b.wins[wi]
                K.At(g, b.wrap, XY(c, r))
                K.Pulse(g, true, 0.35, 1, 5)
            end
        end
        b.cols[c]:SetEnabled(mine and #s.board[c] < G.ROWS)
    end
    for i = wi + 1, 4 do K.Pulse(b.wins[i], false) end
    if s.last and not falling and not s.result then
        K.At(b.lastRing, b.wrap, XY(s.last[1], s.last[2]))
        b.lastRing:Show()
    else
        b.lastRing:Hide()
    end
    Ghost(b, t)
end

MT.Boards.four = {
    Build = function(f)
        G = MT.Games.four
        local b = { cols = {}, cells = {}, wins = {} }
        local W, H = G.COLS * CELL + PAD * 2, LANE + G.ROWS * CELL + PAD * 2
        local wrap = CreateFrame("Frame", nil, f)
        wrap:SetSize(W, H + 26)
        wrap:SetPoint("TOP", 0, -4)
        b.wrap = wrap
        local base = wrap:GetFrameLevel()
        -- behind: the dark inside of the board, and the pieces
        local back = CreateFrame("Frame", nil, wrap)
        back:SetAllPoints(); back:SetFrameLevel(base + 1)
        local inside = K.Colour(back, "BACKGROUND", 0.03, 0.05, 0.12, 1)
        inside:SetPoint("TOPLEFT", PAD, -(LANE + PAD)); inside:SetSize(G.COLS * CELL, G.ROWS * CELL)
        b.ghost = Piece(back, CELL - 8, "OVERLAY")
        b.faller = Piece(back, CELL - 8, "OVERLAY")
        -- in front: the board with its holes
        local front = CreateFrame("Frame", nil, wrap)
        front:SetAllPoints(); front:SetFrameLevel(base + 2)
        local blue = { 0.13, 0.3, 0.78 }
        local function Bar(x, y, w, h, dark)
            local t = K.Colour(front, "BACKGROUND", blue[1] * (dark or 1), blue[2] * (dark or 1), blue[3] * (dark or 1), 1)
            t:SetPoint("TOPLEFT", x, -y); t:SetSize(w, h)
        end
        Bar(0, LANE, W, PAD); Bar(0, H - PAD, W, PAD, 0.8)
        Bar(0, LANE, PAD, H - LANE); Bar(W - PAD, LANE, PAD, H - LANE, 0.85)
        Bar(6, H, 26, 22, 0.6); Bar(W - 32, H, 26, 22, 0.6)                 -- feet
        for c = 1, G.COLS do
            b.cells[c] = {}
            for r = 1, G.ROWS do
                local x, y = XY(c, r)
                local cell = {}
                cell.piece = Piece(back, CELL - 8)
                K.At(cell.piece, wrap, x, y)
                cell.hole = K.Tex(front, "ARTWORK", "hole", CELL, CELL)
                K.At(cell.hole, wrap, x, y)
                cell.mark = cell.hole   -- (older tests looked for a marker on each cell)
                b.cells[c][r] = cell
            end
        end
        b.landing = Piece(back, CELL - 8, "OVERLAY")   -- a faint piece where yours would land
        b.lastRing = K.Tex(front, "OVERLAY", "ring", CELL - 2, CELL - 2)
        b.lastRing:SetVertexColor(1, 1, 1, 0.85); b.lastRing:Hide()
        for i = 1, 4 do
            local g = K.Tex(front, "OVERLAY", "glow", CELL + 14, CELL + 14)
            g:SetVertexColor(1, 0.95, 0.5); g:Hide()
            b.wins[i] = g
        end
        -- the columns you click (the lane above and the column itself)
        for c = 1, G.COLS do
            local col = CreateFrame("Button", nil, wrap)
            col:SetFrameLevel(base + 3)
            col:SetSize(CELL, LANE + G.ROWS * CELL + PAD)
            col:SetPoint("TOPLEFT", PAD + (c - 1) * CELL, 0)
            col:SetScript("OnEnter", function() b.hover = c; if MT.table then Ghost(b, MT.table) end end)
            col:SetScript("OnLeave", function() if b.hover == c then b.hover = nil end; b.ghost:Hide(); b.landing:Hide() end)
            col:SetScript("OnClick", function()
                if MT.MakeMove(tostring(c)) then b.ghost:Hide(); b.landing:Hide() end
            end)
            b.cols[c] = col
        end
        return b
    end,
    Update = function(b, t) Update(b, t) end,
}
