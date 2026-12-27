-- Tic-tac-toe: a wooden board; marks pop in; the winning line glows.
local _, MT = ...
local K = MT.Kit

local SIZE, GAP = 100, 8
MT.Boards.ttt = {
    Build = function(f)
        local b = { squares = {} }
        local side = SIZE * 3 + GAP * 2 + 28
        local board = CreateFrame("Frame", nil, f)
        board:SetSize(side, side)
        board:SetPoint("TOP", 0, -8)
        local wood = K.Panel(board, side, side, 0.55, 0.36, 0.2)
        wood:SetAllPoints()
        local inner = K.Colour(board, "BORDER", 0.3, 0.18, 0.09, 1)
        inner:SetPoint("TOPLEFT", 10, -10); inner:SetPoint("BOTTOMRIGHT", -10, 10)
        for i = 1, 9 do
            local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
            local q = CreateFrame("Button", nil, board)
            q:SetSize(SIZE, SIZE)
            q:SetPoint("TOPLEFT", 14 + col * (SIZE + GAP), -14 - row * (SIZE + GAP))
            q.bg = K.Colour(q, "BACKGROUND", 0.62, 0.43, 0.25, 1)
            q.bg:SetAllPoints()
            q.shine = K.Colour(q, "BORDER", 1, 1, 1, 0.06)
            q.shine:SetPoint("TOPLEFT"); q.shine:SetPoint("TOPRIGHT"); q.shine:SetHeight(SIZE / 2)
            local hl = K.Colour(q, "HIGHLIGHT", 1, 0.9, 0.6, 0.18)
            hl:SetAllPoints()
            q.win = K.Tex(q, "ARTWORK", "glow", SIZE + 10, SIZE + 10)
            q.win:SetPoint("CENTER")
            q.win:SetVertexColor(1, 0.85, 0.3)
            q.win:Hide()
            q.piece = K.Tex(q, "OVERLAY", "x", 74, 74)
            q.piece:SetPoint("CENTER")
            q.piece:Hide()
            q.mark = q:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")   -- "X"/"O", for screen readers and tests
            q.mark:SetPoint("CENTER")
            q.mark:SetAlpha(0)
            q:SetScript("OnClick", function() MT.MakeMove(tostring(i)) end)
            b.squares[i] = q
        end
        return b
    end,
    Update = function(b, t)
        local G, s = MT.Games.ttt, t.state
        local line = {}
        if s.result and s.result.line then for _, q in ipairs(s.result.line) do line[q] = true end end
        local mine = t.status == "playing" and G.Turn(s) == MT.MySeat()
        for i, q in ipairs(b.squares) do
            local who = s.board[i]
            q.mark:SetText(who == 1 and "X" or who == 2 and "O" or "")
            if who then
                local c = K.SEAT[who]
                q.piece:SetTexture(K.ART .. (who == 1 and "x" or "o"))
                q.piece:SetVertexColor(c[1], c[2], c[3])
                if not q.piece:IsShown() then   -- just played: pop in
                    q.piece:Show()
                    K.Run(q, 0.18, function(p) local z = 30 + 44 * K.EaseOut(p); q.piece:SetSize(z, z) end)
                end
            else
                q.piece:Hide()
            end
            if line[i] then K.Pulse(q.win, true, 0.4, 1, 5) else K.Pulse(q.win, false) end
            q:SetEnabled(mine and who == nil)
        end
    end,
}
