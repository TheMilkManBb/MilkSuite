-- Rock Paper Scissors: you on the left, them on the right. Pick with the three
-- big buttons; when both have picked the fists bob "Rock... Paper...
-- Scissors..." and then show what you each chose.
local _, MT = ...
local K = MT.Kit

local BW = 756
local ART = { r = "rock", p = "paper", s = "scissors" }
local Update

local function ShowHand(tex, pick, mirror)
    tex:SetTexture(K.ART .. ART[pick or "r"])
    if mirror then tex:SetTexCoord(1, 0, 0, 1) else tex:SetTexCoord(0, 1, 0, 1) end
end

-- the "Rock... Paper... Scissors... Shoot!" moment for the round just played
local function Shoot(b, round, me)
    local them = 3 - me
    b.shooting = true
    local words = { "Rock...", "Paper...", "Scissors..." }
    ShowHand(b.left, "r"); ShowHand(b.right, "r", true)
    b.left:SetAlpha(1); b.right:SetAlpha(1)
    b.result:SetText("")
    b.call:SetText(words[1])
    local beat = 0.36
    K.Run(b.left, beat * 3 + 0.05, function(p)
        local tau = p * (beat * 3 + 0.05)
        local k = math.min(3, math.floor(tau / beat) + 1)
        local bob = math.abs(math.sin(math.pi * (tau / beat))) * 26
        b.left:SetPoint("CENTER", b.arena, "CENTER", -150, 10 + bob)
        b.right:SetPoint("CENTER", b.arena, "CENTER", 150, 10 + bob)
        b.call:SetText(words[k])
    end, function()
        b.left:SetPoint("CENTER", b.arena, "CENTER", -150, 10)
        b.right:SetPoint("CENTER", b.arena, "CENTER", 150, 10)
        ShowHand(b.left, round[me]); ShowHand(b.right, round[them], true)
        b.call:SetText("Shoot!")
        local w = round[3]
        if not w then b.result:SetText("A tie: go again"); b.result:SetTextColor(0.9, 0.9, 0.9)
        elseif w == me then b.result:SetText("You win the round!"); b.result:SetTextColor(0.35, 1, 0.35)
        else b.result:SetText(MT.UI.SeatName(MT.table, them) .. " wins the round"); b.result:SetTextColor(1, 0.4, 0.35) end
        if w then (w == me and b.right or b.left):SetAlpha(0.45) end
        -- the hand that won grows a little
        local winner = w and (w == me and b.left or b.right)
        if winner then K.Run(b.result, 0.25, function(q) local z = 128 + 24 * math.sin(math.pi * q); winner:SetSize(z, z) end) end
        b.shooting = false
        if MT.table and MT.table.game == "rps" then Update(b, MT.table) end
    end)
end

Update = function(b, t)
    local G, s = MT.Games.rps, t.state
    local me = MT.MySeat() or 1
    local them = 3 - me
    K.SetPlate(b.plates[1], t, me)
    K.SetPlate(b.plates[2], t, them)
    -- a round just finished: play it out
    local done = #s.history
    if done ~= b.seen then
        local prev = b.seen
        b.seen = done
        if prev and done == prev + 1 then Shoot(b, s.history[done], me) end
    end
    local myPick = s.picks[me]
    local theyPicked = s.picks[them] ~= nil
    local playing = t.status == "playing"
    local canPick = playing and not myPick and not s.result and not b.shooting
    for _, p in ipairs(G.PICKS) do
        local btn = b.buttons[p]
        btn:SetEnabled(canPick and true or false)
        btn.chosen:SetShown(myPick == p)
        btn.icon:SetAlpha((canPick or myPick == p) and 1 or 0.35)
    end
    b.score:SetText(("%d  -  %d"):format(s.wins[me], s.wins[them]))
    -- round results so far: a dot for each, from your side
    for i = 1, 9 do
        local dot = b.dots[i]
        local r = s.history[#s.history - 9 + i]
        if r then
            dot:Show()
            if r[3] == nil then dot:SetVertexColor(0.6, 0.6, 0.6) elseif r[3] == me then dot:SetVertexColor(0.3, 0.9, 0.3) else dot:SetVertexColor(0.95, 0.3, 0.25) end
        else dot:Hide() end
    end
    b.ready:SetShown(theyPicked and playing and not b.shooting)
    if b.shooting then b.status:SetText("") return end
    if not playing then
        b.status:SetText("")
    elseif myPick then
        b.status:SetText(theyPicked and "" or ("You picked " .. G.NAMES[myPick]:lower() .. ". Waiting for " .. MT.UI.SeatName(t, them) .. "..."))
    else
        b.status:SetText(theyPicked and (MT.UI.SeatName(t, them) .. " has picked. Your turn!") or "Pick rock, paper or scissors.")
    end
    if done == 0 and not myPick then
        b.call:SetText("First to " .. G.TO_WIN .. " wins")
        ShowHand(b.left, "r"); ShowHand(b.right, "r", true)
        b.left:SetAlpha(0.5); b.right:SetAlpha(0.5)
    end
end

MT.Boards.rps = {
    ownPlates = true,
    Build = function(f)
        local b = { plates = {}, buttons = {}, dots = {} }
        b.plates[1] = K.Plate(f, 200); b.plates[1]:SetPoint("TOPLEFT", 40, -6)
        b.plates[2] = K.Plate(f, 200); b.plates[2]:SetPoint("TOPRIGHT", -40, -6)
        b.score = MT.UI.Text(f, "GameFontNormalHuge", "0  -  0")
        b.score:SetPoint("TOP", 0, -10)
        b.score:SetJustifyH("CENTER")
        for i = 1, 9 do
            local d = K.Tex(f, "ARTWORK", "disc", 10, 10)
            d:SetPoint("TOP", f, "TOP", (i - 5) * 13, -44)
            d:Hide()
            b.dots[i] = d
        end
        -- the arena where the hands meet
        b.arena = CreateFrame("Frame", nil, f)
        b.arena:SetSize(BW - 40, 220)
        b.arena:SetPoint("TOP", 0, -64)
        local floor = K.Panel(b.arena, 10, 10, 0.16, 0.13, 0.2, 0.9)
        floor:SetAllPoints()
        local glow = K.Tex(b.arena, "BORDER", "glow", 360, 220)
        glow:SetPoint("CENTER"); glow:SetVertexColor(0.5, 0.4, 0.9, 0.35)
        b.left = K.Tex(b.arena, "ARTWORK", "rock", 128, 128)
        b.left:SetPoint("CENTER", b.arena, "CENTER", -150, 10)
        b.right = K.Tex(b.arena, "ARTWORK", "rock", 128, 128)
        b.right:SetPoint("CENTER", b.arena, "CENTER", 150, 10)
        b.right:SetTexCoord(1, 0, 0, 1)
        b.call = MT.UI.Text(b.arena, "GameFontNormalHuge", "")
        b.call:SetPoint("CENTER", 0, 24)
        b.call:SetJustifyH("CENTER")
        b.result = MT.UI.Text(b.arena, "GameFontNormalLarge", "")
        b.result:SetPoint("BOTTOM", 0, 16)
        b.result:SetJustifyH("CENTER")
        b.ready = MT.UI.Text(b.arena, "GameFontNormal", "Ready!")
        b.ready:SetPoint("BOTTOM", b.right, "TOP", 0, 4)
        b.ready:SetTextColor(0.4, 1, 0.4)
        -- your three buttons
        for i, p in ipairs(MT.Games.rps.PICKS) do
            local btn = CreateFrame("Button", nil, f)
            btn:SetSize(120, 128)
            btn:SetPoint("TOP", f, "TOP", (i - 2) * 150, -300)
            local bg = K.Panel(btn, 10, 10, 0.2, 0.2, 0.26, 1)
            bg:SetAllPoints()
            btn.chosen = K.Tex(btn, "BORDER", "glow")
            btn.chosen:SetPoint("TOPLEFT", -16, 16); btn.chosen:SetPoint("BOTTOMRIGHT", 16, -16)
            btn.chosen:SetVertexColor(1, 0.85, 0.3); btn.chosen:Hide()
            btn.icon = K.Tex(btn, "ARTWORK", ART[p], 96, 96)
            btn.icon:SetPoint("TOP", 0, -4)
            local label = MT.UI.Text(btn, "GameFontNormal", MT.Games.rps.NAMES[p])
            label:SetPoint("BOTTOM", 0, 8)
            label:SetJustifyH("CENTER")
            local hl = K.Colour(btn, "HIGHLIGHT", 1, 1, 1, 0.1)
            hl:SetAllPoints()
            btn:SetScript("OnClick", function()
                local seat = MT.MySeat()
                if seat then MT.MakeMove("pick " .. seat .. " " .. p) end
            end)
            b.buttons[p] = btn
        end
        b.status = MT.UI.Text(f, "GameFontHighlight", "", 600)
        b.status:SetPoint("TOP", 0, -440)
        b.status:SetJustifyH("CENTER")
        return b
    end,
    Update = function(b, t) Update(b, t) end,
}
