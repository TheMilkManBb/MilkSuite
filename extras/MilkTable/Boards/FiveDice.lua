-- Five Dice: a felt tray with a leather cup. Rolling shakes the cup, tips it,
-- and the dice tumble out across the felt. A big score card on the right.
local _, MT = ...
local K = MT.Kit

local DIE = 54
local TRAY_W, TRAY_H = 340, 250
local CUP_X, CUP_Y = 286, 66          -- the cup's middle, from the tray's top left
local function SlotX(i) return 22 + DIE / 2 + (i - 1) * (DIE + 8) end
local SLOT_Y = 178

local Update

-- the dice that aren't kept fly out of the cup to their places
local function Roll(b, mask)
    local flying = {}
    for i = 1, 5 do if mask:sub(i, i) ~= "1" then flying[#flying + 1] = i end end
    if #flying == 0 then return end
    b.rolling = true
    local shake, pour, fly = 0.32, 0.16, 0.6
    local len = shake + pour + fly + 0.12
    for _, i in ipairs(flying) do b.dice[i]:Hide() end
    local spin = {}
    for _, i in ipairs(flying) do spin[i] = (math.random() - 0.5) * 2 end
    K.Run(b.cup, len, function(p)
        local tau = p * len
        if tau < shake then                                     -- shake
            local wob = math.sin(tau * 70) * 5
            K.At(b.cup, b.tray, CUP_X + wob, CUP_Y + math.abs(wob) * 0.4)
            K.Rotate(b.cup, wob * 0.03)
        elseif tau < shake + pour + fly then                    -- tip it over and pour
            local q = math.min(1, (tau - shake) / pour)
            K.At(b.cup, b.tray, CUP_X - 10 * q, CUP_Y + 8 * q)
            K.Rotate(b.cup, 1.9 * K.EaseOut(q))
            local f = (tau - shake - pour) / fly
            for n, i in ipairs(flying) do
                local d = b.dice[i]
                local delay = (n - 1) * 0.06
                local u = math.max(0, math.min(1, (f * fly - delay) / (fly - 0.24)))
                if u > 0 then
                    d:Show()
                    local e = K.EaseOut(u)
                    local x = K.Lerp(CUP_X - 52, SlotX(i), e)
                    local y = K.Lerp(CUP_Y + 4, SLOT_Y, e) - math.sin(math.pi * u) * 34 * (1 - u)
                    K.At(d, b.tray, x, y)
                    if u < 1 then K.DieFace(d, math.random(6)) end
                    local z = DIE * (0.6 + 0.4 * e)
                    d:SetSize(z, z)
                    K.Rotate(d.body, (1 - e) * 6 * spin[i])
                end
            end
        else                                                    -- stand the cup back up
            local q = (tau - shake - pour - fly) / 0.12
            K.Rotate(b.cup, 1.9 * (1 - q))
            K.At(b.cup, b.tray, CUP_X - 10 * (1 - q), CUP_Y + 8 * (1 - q))
        end
    end, function()
        K.Rotate(b.cup, 0)
        K.At(b.cup, b.tray, CUP_X, CUP_Y)
        for i = 1, 5 do
            local d = b.dice[i]
            d:SetSize(DIE, DIE); K.Rotate(d.body, 0); K.At(d, b.tray, SlotX(i), SLOT_Y); d:Show()
        end
        b.rolling = false
        if MT.table and MT.table.game == "dice" then Update(b, MT.table) end
    end)
end

Update = function(b, t)
    local G, s = MT.Games.dice, t.state
    local me = MT.MySeat()
    local mine = t.status == "playing" and G.Turn(s) == me
    -- a roll just happened: tumble the dice
    local lm = t.lastMove
    if t.seq ~= b.seenSeq then
        local prev = b.seenSeq
        b.seenSeq = t.seq
        if lm and prev and t.seq == prev + 1 and tostring(lm.move):match("^roll") then
            Roll(b, tostring(lm.move):match("^roll (%d+)$") or "00000")
        end
    end
    if s.rolls == 0 or not mine then for i = 1, 5 do b.keep[i] = nil end end
    for i, d in ipairs(b.dice) do
        if not b.rolling then K.DieFace(d, s.rolls > 0 and s.dice[i] or 0) end
        if s.rolls == 0 and not b.rolling then K.DieFace(d, ({ 1, 2, 3, 4, 5 })[i]) ; d.body:SetVertexColor(1, 1, 1, 0.35) else d.body:SetVertexColor(1, 1, 1, 1) end
        for p = 1, 9 do if s.rolls == 0 and not b.rolling then d.pips[p]:SetAlpha(0.25) else d.pips[p]:SetAlpha(1) end end
        local kept = mine and b.keep[i] or (not mine and s.kept and s.kept:sub(i, i) == "1")
        d.kept:SetShown(kept and true or false)
        d.keptText:SetText(kept and "kept" or "")
        d:SetEnabled(mine and s.rolls > 0 and s.rolls < 3 and not b.rolling)
    end
    for r = 1, 3 do
        b.rollDots[r]:SetVertexColor(unpack(r <= s.rolls and { 1, 0.82, 0.2, 1 } or { 0.3, 0.3, 0.3, 1 }))
    end
    local left = 3 - s.rolls
    b.roll:SetText(s.rolls == 0 and "Roll the dice" or ("Roll again (" .. left .. " left)"))
    b.roll:SetEnabled(mine and s.rolls < 3 and not b.rolling)
    if t.status ~= "playing" then b.hint:SetText("")
    elseif mine then
        b.hint:SetText(s.rolls == 0 and "Your turn: roll the dice." or
            (s.rolls < 3 and "Click dice to keep them, roll again, or pick a box on the score card." or "Pick a box on the score card."))
    else b.hint:SetText(MT.UI.SeatName(t, G.Turn(s)) .. " is rolling...") end
    -- the score card
    local n = #t.seats
    local turn = t.status == "playing" and G.Turn(s)
    for seat = 1, 4 do
        local used = seat <= n
        b.heads[seat]:SetText(used and MT.Short(t.seats[seat] == MT.Me() and "You" or t.seats[seat]) or "")
        if used then b.heads[seat]:SetTextColor(unpack(K.SEAT[seat])) end
        b.colGlow[seat]:SetShown(used and turn == seat)
        for _, box in ipairs(G.BOXES) do
            local c = b.boxes[box.key][seat]
            c:SetShown(used)
            if used then
                local v = s.scores[seat][box.key]
                local canScore = mine and seat == me and s.rolls > 0 and v == nil and not b.rolling
                if v ~= nil then
                    c.text:SetText(tostring(v)); c.text:SetTextColor(0.12, 0.08, 0.05)
                elseif canScore then
                    local pts = G.ScoreFor(box.key, s.dice)
                    c.text:SetText(tostring(pts)); c.text:SetTextColor(pts > 0 and 0.1 or 0.55, pts > 0 and 0.45 or 0.5, pts > 0 and 0.15 or 0.45)
                else c.text:SetText("") end
                local justNow = s.lastScore and s.lastScore.seat == seat and s.lastScore.box == box.key
                c.bg:SetColorTexture(1, 0.85, 0.3, justNow and 0.45 or 0)
                c:SetEnabled(canScore and true or false)
            end
        end
        b.bonus[seat]:SetShown(used)
        b.totals[seat]:SetShown(used)
        if used then
            local up = G.Upper(s, seat)
            b.bonus[seat].text:SetText(up >= G.BONUS_AT and ("+" .. G.BONUS) or (up .. "/63"))
            b.totals[seat].text:SetText(tostring(G.Total(s, seat)))
        end
    end
end

MT.Boards.dice = {
    Build = function(f)
        local G = MT.Games.dice
        local b = { dice = {}, keep = {}, boxes = {}, totals = {}, bonus = {}, heads = {}, colGlow = {}, rollDots = {} }
        -- the tray
        local tray = CreateFrame("Frame", nil, f)
        tray:SetSize(TRAY_W, TRAY_H)
        tray:SetPoint("TOPLEFT", 0, -6)
        b.tray = tray
        local felt = K.Tex(tray, "BACKGROUND", "felt"); felt:SetAllPoints()
        b.cup = K.Tex(tray, "OVERLAY", "cup", 92, 92)
        b.cup:SetDrawLayer("OVERLAY", 2)
        K.At(b.cup, tray, CUP_X, CUP_Y)
        for i = 1, 5 do
            local d = K.Die(tray, DIE)
            d:SetFrameLevel(tray:GetFrameLevel() + 2)
            K.At(d, tray, SlotX(i), SLOT_Y)
            d.keptText = d:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            d.keptText:SetPoint("TOP", d, "BOTTOM", 0, -3)
            d:SetScript("OnClick", function()
                b.keep[i] = not b.keep[i] or nil
                Update(b, MT.table)
            end)
            b.dice[i] = d
        end
        b.roll = MT.UI.Btn(f, "Roll the dice", 170, 30, function()
            local mask = {}
            for i = 1, 5 do mask[i] = b.keep[i] and "1" or "0" end
            MT.MakeMove(MT.table.state.rolls == 0 and "roll" or ("roll " .. table.concat(mask)))
        end)
        b.roll:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", 10, -12)
        for r = 1, 3 do
            local dot = K.Tex(f, "ARTWORK", "disc", 14, 14)
            dot:SetPoint("LEFT", b.roll, "RIGHT", 10 + (r - 1) * 18, 0)
            b.rollDots[r] = dot
        end
        local rl = MT.UI.Text(f, "GameFontDisableSmall", "rolls")
        rl:SetPoint("LEFT", b.rollDots[3], "RIGHT", 6, 0)
        b.hint = MT.UI.Text(f, "GameFontHighlight", "", TRAY_W - 10)
        b.hint:SetPoint("TOPLEFT", b.roll, "BOTTOMLEFT", 0, -12)
        -- the score card: paper on the right
        local X0, ROW, LABEL, COLW = TRAY_W + 18, 23, 150, 60
        local card = CreateFrame("Frame", nil, f)
        card:SetPoint("TOPLEFT", X0, -2)
        card:SetSize(LABEL + COLW * 4 + 16, 40 + ROW * 16)
        local edge = K.Colour(card, "BACKGROUND", 0.45, 0.32, 0.18, 1)
        edge:SetAllPoints()
        local paper = K.Colour(card, "BACKGROUND", 0.97, 0.94, 0.84, 1)
        paper:SetPoint("TOPLEFT", 2, -2); paper:SetPoint("BOTTOMRIGHT", -2, 2)
        local band = K.Colour(card, "BORDER", 0.2, 0.13, 0.09, 1)
        band:SetPoint("TOPLEFT", 6, -6); band:SetPoint("TOPRIGHT", -6, -6); band:SetHeight(30)
        local title = MT.UI.Text(card, "GameFontNormalLarge", "Score card")
        title:SetPoint("LEFT", band, "LEFT", 10, 0)
        title:SetTextColor(1, 0.9, 0.7)
        local function RowY(row) return -42 - (row - 1) * ROW end
        for seat = 1, 4 do
            local x = 8 + LABEL + (seat - 1) * COLW
            local glow = K.Colour(card, "BORDER", 1, 0.85, 0.3, 0.22)
            glow:SetPoint("TOPLEFT", x, -36); glow:SetSize(COLW - 2, ROW * 16 + 2)
            b.colGlow[seat] = glow
            local h = MT.UI.Text(card, "GameFontNormal", "", COLW)
            h:SetPoint("LEFT", band, "LEFT", x - 6, 0)
            h:SetJustifyH("CENTER")
            b.heads[seat] = h
        end
        local function Label(text, row, bold)
            local l = MT.UI.Text(card, bold and "GameFontNormal" or "GameFontHighlight", text, LABEL)
            l:SetPoint("TOPLEFT", 14, RowY(row) - 4)
            l:SetTextColor(0.25, 0.15, 0.08)
            if l.SetShadowColor then l:SetShadowColor(0, 0, 0, 0) end
            local line = K.Colour(card, "BORDER", 0.45, 0.3, 0.15, 0.25)
            line:SetPoint("TOPLEFT", 10, RowY(row) - ROW + 1); line:SetSize(LABEL + COLW * 4 - 4, 1)
            return l
        end
        local function Cell(row, seat)
            local c = CreateFrame("Button", nil, card)
            c:SetSize(COLW - 6, ROW - 3)
            c:SetPoint("TOPLEFT", 11 + LABEL + (seat - 1) * COLW, RowY(row) - 1)
            c.bg = c:CreateTexture(nil, "BACKGROUND")
            c.bg:SetAllPoints()
            c.bg:SetColorTexture(1, 1, 1, 0)
            local hl = K.Colour(c, "HIGHLIGHT", 0.2, 0.6, 0.2, 0.25)
            hl:SetAllPoints()
            c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            c.text:SetPoint("CENTER")
            c.text:SetTextColor(0.12, 0.08, 0.05)
            if c.text.SetShadowColor then c.text:SetShadowColor(0, 0, 0, 0) end
            return c
        end
        for row, box in ipairs(G.BOXES) do
            local r = row + (row > 6 and 1 or 0)
            Label(box.name, r)
            b.boxes[box.key] = {}
            for seat = 1, 4 do
                local c = Cell(r, seat)
                c:SetScript("OnClick", function() MT.MakeMove("score " .. box.key) end)
                b.boxes[box.key][seat] = c
            end
        end
        Label("Bonus (63+)", 7, true)
        Label("Total", 15, true)
        for seat = 1, 4 do
            b.bonus[seat] = Cell(7, seat); b.bonus[seat]:EnableMouse(false)
            b.totals[seat] = Cell(15, seat); b.totals[seat]:EnableMouse(false)
            b.totals[seat].text:SetFontObject("GameFontNormalLarge")
            b.totals[seat].text:SetTextColor(0.5, 0.1, 0.05)
        end
        return b
    end,
    Update = function(b, t) Update(b, t) end,
}
