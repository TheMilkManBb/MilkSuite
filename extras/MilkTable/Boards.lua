-- MilkTable: the four boards. Each has Build(frame) -> board and
-- Update(board, table). Plain shapes and colours, drawn by the game itself.
local _, MT = ...
MT.Boards = {}

local function U() return MT.UI end
local function MyTurn(t, G) return t.status == "playing" and G.Turn(t.state) == MT.MySeat() end
local WHITE = "Interface\\Buttons\\WHITE8X8"

local function Square(parent, size, r, g, b, a)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(size, size)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(r, g, b, a or 1)
    local hl = f:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.12)
    return f
end

-- Tic-tac-toe ------------------------------------------------------------------
MT.Boards.ttt = {
    Build = function(f)
        local b = { squares = {} }
        local SIZE, GAP = 96, 6
        for i = 1, 9 do
            local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
            local q = Square(f, SIZE, 1, 1, 1, 0.07)
            q:SetPoint("TOP", f, "TOP", (col - 1) * (SIZE + GAP), -10 - row * (SIZE + GAP))
            q.mark = q:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
            q.mark:SetPoint("CENTER")
            q:SetScript("OnClick", function() MT.MakeMove(tostring(i)) end)
            b.squares[i] = q
        end
        return b
    end,
    Update = function(b, t)
        local G, s = MT.Games.ttt, t.state
        local line = {}
        if s.result and s.result.line then for _, q in ipairs(s.result.line) do line[q] = true end end
        local mine = MyTurn(t, G)
        for i, q in ipairs(b.squares) do
            local who = s.board[i]
            q.mark:SetText(who == 1 and "X" or who == 2 and "O" or "")
            if who then q.mark:SetTextColor(unpack(U().SEAT_COLOURS[who])) end
            q.bg:SetColorTexture(1, 1, 1, line[i] and 0.25 or 0.07)
            q:SetEnabled(mine and who == nil)
        end
    end,
}

-- Four in a Row ------------------------------------------------------------------
MT.Boards.four = {
    Build = function(f)
        local G = MT.Games.four
        local b = { cols = {}, cells = {} }
        local CELL = 44
        local back = f:CreateTexture(nil, "BACKGROUND")
        back:SetColorTexture(0.12, 0.2, 0.45, 1)
        back:SetSize(G.COLS * CELL + 8, G.ROWS * CELL + 8)
        back:SetPoint("TOP", 0, -6)
        for c = 1, G.COLS do
            b.cells[c] = {}
            local col = CreateFrame("Button", nil, f)
            col:SetSize(CELL, G.ROWS * CELL)
            col:SetPoint("TOPLEFT", back, "TOPLEFT", 4 + (c - 1) * CELL, -4)
            local hl = col:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.1)
            col:SetScript("OnClick", function() MT.MakeMove(tostring(c)) end)
            b.cols[c] = col
            for r = 1, G.ROWS do
                local cell = {}
                cell.hole = col:CreateTexture(nil, "ARTWORK")
                cell.hole:SetSize(CELL - 8, CELL - 8)
                cell.hole:SetPoint("BOTTOM", col, "BOTTOM", 0, (r - 1) * CELL + 4)
                cell.hole:SetColorTexture(0.04, 0.06, 0.12, 1)
                cell.piece = col:CreateTexture(nil, "OVERLAY")
                cell.piece:SetSize(CELL - 12, CELL - 12)
                cell.piece:SetPoint("CENTER", cell.hole, "CENTER")
                cell.piece:SetTexture(WHITE)
                cell.piece:Hide()
                cell.mark = col:CreateTexture(nil, "BORDER")
                cell.mark:SetSize(CELL - 4, CELL - 4)
                cell.mark:SetPoint("CENTER", cell.hole, "CENTER")
                cell.mark:SetColorTexture(1, 1, 1, 0.9)
                cell.mark:Hide()
                b.cells[c][r] = cell
            end
        end
        return b
    end,
    Update = function(b, t)
        local G, s = MT.Games.four, t.state
        local win = {}
        if s.result and s.result.cells then for _, xy in ipairs(s.result.cells) do win[xy[1] .. ":" .. xy[2]] = true end end
        local mine = MyTurn(t, G)
        for c = 1, G.COLS do
            for r = 1, G.ROWS do
                local cell, who = b.cells[c][r], s.board[c][r]
                cell.piece:SetShown(who ~= nil)
                if who then cell.piece:SetVertexColor(unpack(U().SEAT_COLOURS[who])) end
                local last = s.last and s.last[1] == c and s.last[2] == r
                cell.mark:SetShown(win[c .. ":" .. r] or (last and not s.result) or false)
            end
            b.cols[c]:SetEnabled(mine and #s.board[c] < G.ROWS)
        end
    end,
}

-- Five Dice ------------------------------------------------------------------------
local PIPS = { [1] = { 5 }, [2] = { 1, 9 }, [3] = { 1, 5, 9 }, [4] = { 1, 3, 7, 9 }, [5] = { 1, 3, 5, 7, 9 }, [6] = { 1, 3, 4, 6, 7, 9 } }

MT.Boards.dice = {
    Build = function(f)
        local G = MT.Games.dice
        local b = { dice = {}, keep = {}, boxes = {}, totals = {}, bonus = {}, heads = {} }
        local DIE = 50
        for i = 1, 5 do
            local d = Square(f, DIE, 0.92, 0.92, 0.88, 1)
            d:SetPoint("TOPLEFT", 8 + (i - 1) * (DIE + 8), -14)
            d.pips = {}
            for p = 1, 9 do
                local x, y = (p - 1) % 3, math.floor((p - 1) / 3)
                local pip = d:CreateTexture(nil, "ARTWORK")
                pip:SetSize(8, 8)
                pip:SetPoint("TOPLEFT", 7 + x * 14, -7 - y * 14)
                pip:SetColorTexture(0.1, 0.1, 0.12, 1)
                d.pips[p] = pip
            end
            d.kept = d:CreateTexture(nil, "BORDER")
            d.kept:SetPoint("TOPLEFT", -3, 3)
            d.kept:SetPoint("BOTTOMRIGHT", 3, -3)
            d.kept:SetColorTexture(1, 0.82, 0, 1)
            d.kept:Hide()
            d.keptText = d:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            d.keptText:SetPoint("TOP", d, "BOTTOM", 0, -4)
            d:SetScript("OnClick", function()
                b.keep[i] = not b.keep[i] or nil
                MT.Boards.dice.Update(b, MT.table)
            end)
            b.dice[i] = d
        end
        b.hint = MT.UI.Text(f, "GameFontHighlightSmall", "", 290)
        b.hint:SetPoint("TOPLEFT", 8, -92)
        b.roll = MT.UI.Btn(f, "Roll", 140, 26, function()
            local mask = {}
            for i = 1, 5 do mask[i] = b.keep[i] and "1" or "0" end
            MT.MakeMove(MT.table.state.rolls == 0 and "roll" or ("roll " .. table.concat(mask)))
        end)
        b.roll:SetPoint("TOPLEFT", 8, -116)
        -- score card
        local X0, ROW, COLW = 300, 17, 54
        for seat = 1, 4 do
            local h = MT.UI.Text(f, "GameFontNormalSmall", "", COLW)
            h:SetPoint("TOPLEFT", X0 + 112 + (seat - 1) * COLW, -2)
            h:SetJustifyH("CENTER")
            b.heads[seat] = h
        end
        local function Label(text, row)
            local l = MT.UI.Text(f, "GameFontHighlightSmall", text, 110)
            l:SetPoint("TOPLEFT", X0, -20 - (row - 1) * ROW)
            return l
        end
        local function Cell(row, seat)
            local c = CreateFrame("Button", nil, f)
            c:SetSize(COLW - 4, ROW - 1)
            c:SetPoint("TOPLEFT", X0 + 114 + (seat - 1) * COLW, -19 - (row - 1) * ROW)
            c.bg = c:CreateTexture(nil, "BACKGROUND")
            c.bg:SetAllPoints()
            c.bg:SetColorTexture(1, 1, 1, 0.05)
            local hl = c:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 0.82, 0, 0.25)
            c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            c.text:SetPoint("CENTER")
            return c
        end
        for row, box in ipairs(G.BOXES) do
            Label(box.name, row + (row > 6 and 1 or 0))
            b.boxes[box.key] = {}
            for seat = 1, 4 do
                local c = Cell(row + (row > 6 and 1 or 0), seat)
                c:SetScript("OnClick", function() MT.MakeMove("score " .. box.key) end)
                b.boxes[box.key][seat] = c
            end
        end
        Label("Bonus (63+)", 7)
        Label("Total", 15)
        for seat = 1, 4 do
            b.bonus[seat] = Cell(7, seat); b.bonus[seat]:EnableMouse(false)
            b.totals[seat] = Cell(15, seat); b.totals[seat]:EnableMouse(false)
        end
        return b
    end,
    Update = function(b, t)
        local G, s = MT.Games.dice, t.state
        local me = MT.MySeat()
        local mine = MyTurn(t, G)
        if s.rolls == 0 or not mine then for i = 1, 5 do b.keep[i] = nil end end
        for i, d in ipairs(b.dice) do
            local face = s.dice[i]
            local on = {}
            for _, p in ipairs(PIPS[face] or {}) do on[p] = true end
            for p = 1, 9 do d.pips[p]:SetShown(s.rolls > 0 and on[p] or false) end
            local kept = mine and b.keep[i] or (not mine and s.kept and s.kept:sub(i, i) == "1")
            d.kept:SetShown(kept and true or false)
            d.keptText:SetText(kept and "kept" or "")
            d:SetEnabled(mine and s.rolls > 0 and s.rolls < 3)
        end
        local left = 3 - s.rolls
        b.roll:SetText(s.rolls == 0 and "Roll" or ("Roll again (" .. left .. " left)"))
        b.roll:SetEnabled(mine and s.rolls < 3)
        if t.status ~= "playing" then b.hint:SetText("")
        elseif mine then
            b.hint:SetText(s.rolls == 0 and "Roll the dice." or
                (s.rolls < 3 and "Click dice to keep them, roll again, or pick a box on the right." or "Pick a box on the right."))
        else b.hint:SetText(U().SeatName(t, G.Turn(s)) .. " is rolling.") end
        local n = #t.seats
        for seat = 1, 4 do
            local used = seat <= n
            b.heads[seat]:SetText(used and U().SeatName(t, seat) or "")
            if used then b.heads[seat]:SetTextColor(unpack(U().SEAT_COLOURS[seat])) end
            for _, box in ipairs(G.BOXES) do
                local c = b.boxes[box.key][seat]
                c:SetShown(used)
                if used then
                    local v = s.scores[seat][box.key]
                    local canScore = mine and seat == me and s.rolls > 0 and v == nil
                    if v ~= nil then
                        c.text:SetText(tostring(v)); c.text:SetTextColor(1, 1, 1)
                    elseif canScore then
                        c.text:SetText(tostring(G.ScoreFor(box.key, s.dice))); c.text:SetTextColor(0.6, 0.6, 0.6)
                    else c.text:SetText("") end
                    local justNow = s.lastScore and s.lastScore.seat == seat and s.lastScore.box == box.key
                    c.bg:SetColorTexture(1, 1, 1, justNow and 0.2 or 0.05)
                    c:SetEnabled(canScore)
                end
            end
            b.bonus[seat]:SetShown(used)
            b.totals[seat]:SetShown(used)
            if used then
                b.bonus[seat].text:SetText(G.Upper(s, seat) >= G.BONUS_AT and tostring(G.BONUS) or (G.Upper(s, seat) .. "/63"))
                b.totals[seat].text:SetText(tostring(G.Total(s, seat)))
            end
        end
    end,
}

-- Wild Cards ------------------------------------------------------------------------
local CARD_COLOURS = { R = { 0.85, 0.2, 0.2 }, G = { 0.2, 0.65, 0.3 }, B = { 0.2, 0.45, 0.9 }, Y = { 0.95, 0.8, 0.15 }, W = { 0.12, 0.12, 0.14 } }
local LABEL = { S = "Skip", V = "Rev", D = "+2" }

local function CardFace(f, card)
    local col = card:sub(1, 1)
    f.bg:SetColorTexture(unpack(CARD_COLOURS[col] or CARD_COLOURS.W))
    local k = card:sub(2)
    local text = card == "WW" and "Wild" or card == "W4" and "+4" or LABEL[k] or k
    f.label:SetText(text)
    f.label:SetTextColor(col == "Y" and 0.1 or 1, col == "Y" and 0.1 or 1, col == "Y" and 0.1 or 1)
    for i, c in ipairs({ "R", "G", "B", "Y" }) do f.stripes[i]:SetShown(col == "W") end
end

local function MakeCard(parent, w, h, font)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(w, h)
    f.edge = f:CreateTexture(nil, "BACKGROUND")
    f.edge:SetAllPoints()
    f.edge:SetColorTexture(0.95, 0.95, 0.95, 1)
    f.bg = f:CreateTexture(nil, "BORDER")
    f.bg:SetPoint("TOPLEFT", 2, -2)
    f.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    f.stripes = {}
    for i, c in ipairs({ "R", "G", "B", "Y" }) do
        local s = f:CreateTexture(nil, "ARTWORK")
        s:SetSize((w - 8) / 4, 5)
        s:SetPoint("BOTTOMLEFT", 4 + (i - 1) * (w - 8) / 4, 5)
        s:SetColorTexture(unpack(CARD_COLOURS[c]))
        f.stripes[i] = s
    end
    f.label = f:CreateFontString(nil, "OVERLAY", font or "GameFontNormalLarge")
    f.label:SetPoint("CENTER", 0, 2)
    f.dim = f:CreateTexture(nil, "OVERLAY")
    f.dim:SetAllPoints()
    f.dim:SetColorTexture(0, 0, 0, 0.45)
    f.dim:Hide()
    return f
end

MT.Boards.cards = {
    Build = function(f)
        local b = { hand = {}, others = {}, pickers = {} }
        for i = 1, 3 do
            local o = MT.UI.Text(f, "GameFontHighlight", "", 170)
            o:SetPoint("TOPLEFT", 8 + (i - 1) * 176, -6)
            b.others[i] = o
        end
        b.top = MakeCard(f, 64, 92, "GameFontNormalHuge")
        b.top:SetPoint("TOP", -40, -40)
        b.top:EnableMouse(false)
        b.colour = MT.UI.Text(f, "GameFontNormal", "", 160)
        b.colour:SetPoint("LEFT", b.top, "RIGHT", 16, 18)
        b.deckCount = MT.UI.Text(f, "GameFontDisableSmall", "", 160)
        b.deckCount:SetPoint("LEFT", b.top, "RIGHT", 16, -4)
        b.draw = MT.UI.Btn(f, "Draw a card", 110, 22, function() MT.MakeMove("draw") end)
        b.draw:SetPoint("LEFT", b.top, "RIGHT", 16, -30)
        b.pass = MT.UI.Btn(f, "Pass", 70, 22, function() MT.MakeMove("pass") end)
        b.pass:SetPoint("LEFT", b.draw, "RIGHT", 6, 0)
        b.hint = MT.UI.Text(f, "GameFontHighlightSmall", "", 500)
        b.hint:SetPoint("TOPLEFT", 8, -146)
        -- colour picker for wilds
        b.picker = CreateFrame("Frame", nil, f)
        b.picker:SetSize(260, 40)
        b.picker:SetPoint("TOP", 0, -160)
        b.picker:SetFrameLevel(f:GetFrameLevel() + 10)
        local bg = b.picker:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.9)
        for i, c in ipairs({ "R", "G", "B", "Y" }) do
            local p = Square(b.picker, 52, unpack(CARD_COLOURS[c]))
            p:SetSize(56, 30)
            p:SetPoint("LEFT", 8 + (i - 1) * 62, 0)
            p:SetScript("OnClick", function()
                b.picker:Hide()
                if b.wild then MT.MakeMove("play " .. b.wild .. " " .. c) end
                b.wild = nil
            end)
            b.pickers[c] = p
        end
        b.picker:Hide()
        b.handArea = f
        return b
    end,
    Update = function(b, t)
        local G, s = MT.Games.cards, t.state
        local me = MT.MySeat()
        local mine = MyTurn(t, G)
        -- the others, in turn order after you
        local n, k = #t.seats, 0
        for step = 1, n - 1 do
            local seat = ((me or 1) - 1 + step) % n + 1
            k = k + 1
            local o = b.others[k]
            local arrow = (t.status == "playing" and G.Turn(s) == seat) and "> " or ""
            o:SetText(arrow .. U().SeatName(t, seat) .. ": " .. #s.hands[seat])
            o:SetTextColor(unpack(U().SEAT_COLOURS[seat]))
            o:Show()
        end
        for i = k + 1, 3 do b.others[i]:Hide() end
        CardFace(b.top, G.Top(s))
        b.colour:SetText("Colour: " .. G.COLOUR_NAMES[s.colour] .. ((s.dir == -1 and n > 2) and "   (going backwards)" or ""))
        b.colour:SetTextColor(unpack(CARD_COLOURS[s.colour]))
        b.deckCount:SetText(#s.deck .. " cards left to draw")
        b.draw:SetEnabled(mine and not s.drew)
        b.pass:SetShown(mine and s.drew == true)
        if t.status ~= "playing" then b.hint:SetText("")
        elseif mine then b.hint:SetText(s.drew and "Play the card you drew, or pass." or "Play a card that matches the colour or the number, or draw.")
        else b.hint:SetText(U().SeatName(t, G.Turn(s)) .. " is playing.") end
        -- your hand
        local hand = me and s.hands[me] or {}
        local count = #hand
        local CW, CH = 44, 64
        local space = math.min(CW + 4, count > 1 and (520 - CW) / (count - 1) or CW)
        local perRow = count
        for i, card in ipairs(hand) do
            local c = b.hand[i]
            if not c then
                c = MakeCard(b.handArea, CW, CH)
                c:SetScript("OnClick", function(self)
                    if G.IsWild(self.card) then
                        b.wild = self.card
                        b.picker:Show()
                    else
                        MT.MakeMove("play " .. self.card)
                    end
                end)
                b.hand[i] = c
            end
            c.card = card
            CardFace(c, card)
            c:ClearAllPoints()
            c:SetPoint("BOTTOMLEFT", b.handArea, "BOTTOMLEFT", 8 + (i - 1) * space, 6)
            c:SetFrameLevel(b.handArea:GetFrameLevel() + i)
            local playable = mine and G.Legal(s, me, G.IsWild(card) and ("play " .. card .. " R") or ("play " .. card))
            c:SetEnabled(playable and true or false)
            c.dim:SetShown(mine and not playable)
            c:Show()
        end
        for i = count + 1, #b.hand do b.hand[i]:Hide(); b.hand[i].card = nil end
        if not mine then b.picker:Hide() end
    end,
}
