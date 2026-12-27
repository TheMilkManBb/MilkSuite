-- Wild Cards: a felt card table. The others sit round it with their cards
-- face down; the draw pile and the played pile are in the middle; your hand
-- is along the bottom. Played cards slide onto the pile.
local _, MT = ...
local K = MT.Kit

local BW = 756
local CW, CH = 60, 88            -- cards on the table and in your hand
local DRAW_X, PILE_X, MID_Y = 318, 438, 190
local HAND_Y = 438               -- the middle of your hand

-- where the others sit, by how many there are (clockwise from your left)
local SEATS = {
    [1] = { { 378, 34 } },
    [2] = { { 206, 34 }, { 550, 34 } },
    [3] = { { 112, 132 }, { 378, 34 }, { 644, 132 } },
}

local Update

local function Fan(o, count)
    local shown = math.min(count, 12)
    local step = 10
    local x0 = -((shown - 1) * step) / 2
    for i = 1, 12 do
        local c = o.backs[i]
        if i <= shown then
            c:ClearAllPoints()
            c:SetPoint("TOP", o.plate, "BOTTOM", x0 + (i - 1) * step, -4)
            c:Show()
        else c:Hide() end
    end
    o.count:SetText(count == 1 and "1 card!" or (count .. " cards"))
    o.count:SetTextColor(count <= 2 and 1 or 0.85, count <= 2 and 0.4 or 0.85, count <= 2 and 0.3 or 0.85)
end

-- slides a played card from the player who played it onto the pile
local function Fly(b, from, card)
    local f = b.flyer
    K.CardFace(f, card)
    f:Show()
    b.flying = true
    local x0, y0 = from[1], from[2]
    K.Run(f, 0.32, function(p)
        local e = K.EaseOut(p)
        K.At(f, b.frame, K.Lerp(x0, PILE_X, e), K.Lerp(y0, MID_Y, e) - math.sin(math.pi * p) * 20)
    end, function()
        f:Hide()
        b.flying = false
        if MT.table and MT.table.game == "cards" then Update(b, MT.table) end
    end)
end

Update = function(b, t)
    local G, s = MT.Games.cards, t.state
    local me = MT.MySeat() or 1
    local mine = t.status == "playing" and G.Turn(s) == me
    local n = #t.seats
    -- the others, in turn order after you
    local spots = SEATS[n - 1] or SEATS[3]
    local where = { [me] = { BW / 2, HAND_Y } }
    for k = 1, 3 do
        local o = b.others[k]
        local seat = ((me - 1 + k) % n) + 1
        if k <= n - 1 then
            local spot = spots[k]
            K.At(o.plate, b.frame, spot[1], spot[2])
            K.SetPlate(o.plate, t, seat)
            K.PlateTurn(o.plate, t.status == "playing" and G.Turn(s) == seat)
            Fan(o, #s.hands[seat])
            o.text:SetText(MT.UI.SeatName(t, seat) .. ": " .. #s.hands[seat])
            where[seat] = { spot[1], spot[2] + 50 }
        else
            o.plate:Hide(); K.PlateTurn(o.plate, false)
            for i = 1, 12 do o.backs[i]:Hide() end
            o.count:SetText(""); o.text:SetText("")
        end
    end
    K.SetPlate(b.me, t, me)
    K.PlateTurn(b.me, mine)
    -- a card was just played: slide it in
    local lm = t.lastMove
    if t.seq ~= b.seenSeq then
        local prev = b.seenSeq
        b.seenSeq = t.seq
        if lm and prev and t.seq == prev + 1 and tostring(lm.move):match("^play") and s.last then
            Fly(b, where[s.last.seat] or { BW / 2, HAND_Y }, s.last.card)
        end
    end
    -- the piles
    local top = G.Top(s)
    local d = s.discard
    local shownTop = b.flying and d[#d - 1] or top
    K.CardFace(b.top, shownTop or top)
    for i, u in ipairs(b.under) do
        local c = d[#d - i - (b.flying and 1 or 0)]
        if c then K.CardFace(u, c); u:Show() else u:Hide() end
    end
    local col = K.CARD[s.colour] or K.CARD.W
    b.colourGlow:SetVertexColor(col[1], col[2], col[3])
    K.Pulse(b.colourGlow, true, 0.55, 1, 2.5)
    b.colour:SetText(G.COLOUR_NAMES[s.colour])
    b.colour:SetTextColor(col[1] + 0.1, col[2] + 0.1, col[3] + 0.1)
    b.dir:SetShown(n > 2)
    if s.dir == -1 then b.dir:SetTexCoord(1, 0, 0, 1) else b.dir:SetTexCoord(0, 1, 0, 1) end
    b.deckCount:SetText(#s.deck .. " left")
    for i, c in ipairs(b.deck) do c:SetShown(#s.deck >= i) end
    local canDraw = mine and not s.drew
    b.draw:SetEnabled(canDraw)
    b.deckBtn:SetEnabled(canDraw)
    b.deckGlow:SetShown(canDraw and true or false)
    b.pass:SetShown(mine and s.drew == true)
    if t.status ~= "playing" then b.hint:SetText("")
    elseif mine then b.hint:SetText(s.drew and "Play the card you drew, or pass." or "Your turn: play a card that matches the colour or the number, or draw.")
    else b.hint:SetText(MT.UI.SeatName(t, G.Turn(s)) .. " is playing...") end
    -- your hand
    local hand = s.hands[me] or {}
    local count = #hand
    local space = math.min(CW + 6, count > 1 and (BW - 40 - CW) / (count - 1) or CW)
    local x0 = (BW - (space * (count - 1) + CW)) / 2
    for i, card in ipairs(hand) do
        local c = b.hand[i]
        if not c then
            c = K.Card(b.frame, CW, CH)
            c:SetScript("OnClick", function(self)
                if G.IsWild(self.card) then
                    b.wild = self.card
                    b.picker:Show()
                else
                    MT.MakeMove("play " .. self.card)
                end
            end)
            c:SetScript("OnEnter", function(self) self.lift = 14; K.At(self, b.frame, self.x, HAND_Y - self.base - 14) end)
            c:SetScript("OnLeave", function(self) self.lift = 0; K.At(self, b.frame, self.x, HAND_Y - self.base) end)
            b.hand[i] = c
        end
        K.CardFace(c, card)
        local playable = mine and G.Legal(s, me, G.IsWild(card) and ("play " .. card .. " R") or ("play " .. card))
        c.x = x0 + (i - 1) * space + CW / 2
        c.base = playable and 8 or 0
        K.At(c, b.frame, c.x, HAND_Y - c.base - (c.lift or 0))
        c:SetFrameLevel(b.frame:GetFrameLevel() + 4 + i)
        c:SetEnabled(playable and true or false)
        c.dim:SetShown(mine and not playable)
        c.glow:SetShown(playable and true or false)
        c:Show()
    end
    for i = count + 1, #b.hand do b.hand[i]:Hide(); b.hand[i].card = nil end
    if not mine then b.picker:Hide() end
end

MT.Boards.cards = {
    ownPlates = true,
    Build = function(f)
        local b = { hand = {}, others = {}, pickers = {}, under = {}, deck = {}, frame = f }
        -- the table
        local felt = K.Tex(f, "BACKGROUND", "felt")
        felt:SetPoint("TOPLEFT", 8, -2); felt:SetSize(BW - 16, 330)
        for k = 1, 3 do
            local o = { backs = {} }
            o.plate = K.Plate(f, 176)
            o.plate:SetFrameLevel(f:GetFrameLevel() + 3)
            for i = 1, 12 do
                local c = K.Tex(f, "ARTWORK", "cardback", 26, 38)
                c:Hide()
                o.backs[i] = c
            end
            o.count = MT.UI.Text(f, "GameFontHighlightSmall", "")
            o.count:SetPoint("TOP", o.plate, "BOTTOM", 0, -45)
            o.text = MT.UI.Text(f, "GameFontHighlightSmall", "")   -- "Name: 7", read by tests
            o.text:SetAlpha(0)
            o.text:SetPoint("CENTER", o.plate, "CENTER")
            b.others[k] = o
        end
        -- the draw pile
        for i = 3, 1, -1 do
            local c = K.Card(f, CW, CH)
            K.CardBack(c)
            K.At(c, f, DRAW_X - i * 2, MID_Y - i * 2)
            c:SetFrameLevel(f:GetFrameLevel() + 4 - i)
            c:EnableMouse(false)
            b.deck[i] = c
        end
        b.deckGlow = K.Tex(f, "BORDER", "glow", CW + 40, CH + 40)
        K.At(b.deckGlow, f, DRAW_X - 4, MID_Y - 4)
        b.deckGlow:SetVertexColor(1, 0.9, 0.4, 0.8)
        b.deckBtn = CreateFrame("Button", nil, f)
        b.deckBtn:SetSize(CW, CH)
        K.At(b.deckBtn, f, DRAW_X - 4, MID_Y - 4)
        b.deckBtn:SetFrameLevel(f:GetFrameLevel() + 5)
        b.deckBtn:SetScript("OnClick", function() MT.MakeMove("draw") end)
        b.deckCount = MT.UI.Text(f, "GameFontHighlightSmall", "")
        b.deckCount:SetPoint("TOP", b.deck[1], "BOTTOM", 0, -6)
        -- the played pile
        b.colourGlow = K.Tex(f, "BORDER", "glow", CW + 70, CH + 70)
        K.At(b.colourGlow, f, PILE_X, MID_Y)
        for i = 2, 1, -1 do
            local u = K.Card(f, CW, CH)
            K.At(u, f, PILE_X + (i == 1 and -7 or 6), MID_Y + (i == 1 and 4 or -3))
            u:EnableMouse(false)
            u:SetFrameLevel(f:GetFrameLevel() + 3 - i)   -- cards at the same level would show through each other
            u.dim:Show(); u.dim:SetAlpha(0.5)
            b.under[i] = u
        end
        b.top = K.Card(f, CW, CH)
        b.top:SetFrameLevel(f:GetFrameLevel() + 3)
        K.At(b.top, f, PILE_X, MID_Y)
        b.top:EnableMouse(false)
        b.colour = MT.UI.Text(f, "GameFontNormal", "")
        b.colour:SetPoint("TOP", b.top, "BOTTOM", 0, -6)
        b.dir = K.Tex(f, "ARTWORK", "rev", 34, 34)
        K.At(b.dir, f, PILE_X + 72, MID_Y)
        b.dir:SetVertexColor(1, 1, 1, 0.7)
        b.flyer = K.Card(f, CW, CH)
        b.flyer:SetFrameLevel(f:GetFrameLevel() + 30)
        b.flyer:EnableMouse(false)
        b.flyer:Hide()
        -- buttons and you
        b.draw = MT.UI.Btn(f, "Draw a card", 110, 22, function() MT.MakeMove("draw") end)
        b.draw:SetPoint("CENTER", f, "TOPLEFT", DRAW_X - 4, -(MID_Y + 78))
        b.pass = MT.UI.Btn(f, "Pass", 80, 22, function() MT.MakeMove("pass") end)
        b.pass:SetPoint("CENTER", f, "TOPLEFT", PILE_X, -(MID_Y + 78))
        b.me = K.Plate(f, 176)
        b.me:SetPoint("TOPLEFT", 10, -336)
        b.hint = MT.UI.Text(f, "GameFontHighlight", "", 520)
        b.hint:SetPoint("LEFT", b.me, "RIGHT", 14, 0)
        -- choosing a colour for a wild
        b.picker = CreateFrame("Frame", nil, f)
        b.picker:SetSize(250, 78)
        K.At(b.picker, f, BW / 2, MID_Y)
        b.picker:SetFrameLevel(f:GetFrameLevel() + 40)
        local bg = K.Panel(b.picker, 10, 10, 0.08, 0.08, 0.1, 0.95)
        bg:SetAllPoints()
        local ask = MT.UI.Text(b.picker, "GameFontNormal", "Pick a colour")
        ask:SetPoint("TOP", 0, -8)
        for i, c in ipairs(MT.Games.cards.COLOURS) do
            local p = CreateFrame("Button", nil, b.picker)
            p:SetSize(44, 44)
            p:SetPoint("TOPLEFT", 17 + (i - 1) * 56, -26)
            local disc = K.Tex(p, "ARTWORK", "disc"); disc:SetAllPoints()
            disc:SetVertexColor(unpack(K.CARD[c]))
            local hl = K.Tex(p, "HIGHLIGHT", "glow"); hl:SetPoint("TOPLEFT", -8, 8); hl:SetPoint("BOTTOMRIGHT", 8, -8)
            p:SetScript("OnClick", function()
                b.picker:Hide()
                if b.wild then MT.MakeMove("play " .. b.wild .. " " .. c) end
                b.wild = nil
            end)
            b.pickers[c] = p
        end
        b.picker:Hide()
        return b
    end,
    Update = function(b, t) Update(b, t) end,
}
