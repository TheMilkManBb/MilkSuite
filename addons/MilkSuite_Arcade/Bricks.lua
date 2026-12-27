-- MilkArcade: Loot Breaker (a brick-breaking game).
-- Bounce the ball off your shield and smash every brick. Bricks are coloured
-- by item quality: better loot scores more and takes more hits. Some bricks
-- drop loot; catch it with the shield. Clear the wall to reach the next zone.
local _, A = ...
A = A or _G.MilkSuite_Arcade

local W, H = 320, 380
local COLS, ROWS = 10, 9
local PX, PY = 31, 14            -- brick spacing
local BW, BH = 29, 12            -- brick size
local LEFT, TOP = 5, H - 34      -- the wall's top left corner
local BALL_R = 5
local PAD_Y, PAD_H = 22, 10
local PAD_W, PAD_WIDE = 58, 92
local PAD_SPEED = 330
local SPEED0, SPEED_UP, BRICK_UP, SPEED_MAX = 200, 1.2, 2.2, 400   -- px/s; faster with every shield hit and every brick
local MAX_BALLS, MAX_LIVES = 6, 6
local MEDIA = "Interface\\AddOns\\MilkSuite_Arcade\\Media\\Bricks\\"
local ICON = "Interface\\Icons\\"

local G = { id = "bricks", title = "Loot Breaker", icon = "Interface\\Icons\\INV_Hammer_16",
    blurb = "Smash the wall, catch the loot. Rarer bricks take more hits.",
    width = W, height = H, keys = { LEFT = true, RIGHT = true, SPACE = true } }
A.Bricks = G

-- item quality: colour, hits to break, points
local QUALITY = {
    { r = 0.62, g = 0.62, b = 0.62, hits = 1, pts = 10 },    -- poor
    { r = 1.00, g = 1.00, b = 1.00, hits = 1, pts = 20 },    -- common
    { r = 0.12, g = 0.90, b = 0.10, hits = 1, pts = 30 },    -- uncommon
    { r = 0.00, g = 0.44, b = 0.87, hits = 1, pts = 50 },    -- rare
    { r = 0.64, g = 0.21, b = 0.93, hits = 2, pts = 80 },    -- epic
    { r = 1.00, g = 0.50, b = 0.00, hits = 3, pts = 150 },   -- legendary
}

-- one character per brick: 1-6 = quality, anything else = no brick
local ZONES = {
    { name = "The Barrens", bg = { 0.13, 0.08, 0.03 }, rows = {
        "4444444444", "3333333333", "3333333333", "2222222222", "1111111111" } },
    { name = "Wailing Caverns", bg = { 0.02, 0.09, 0.05 }, rows = {
        "5........5", "45......54", "345....543", "2345..5432", "1234554321", "1123443211" } },
    { name = "Stonetalon", bg = { 0.11, 0.05, 0.03 }, rows = {
        "....66....", "...5445...", "..543345..", ".54322345.", "5432112345", "4321111234" } },
    { name = "Shadowfang", bg = { 0.05, 0.05, 0.10 }, rows = {
        "5.5.55.5.5", "5555555555", "4334444334", "43.4444.34", "4334554334", "222.66.222", "111.66.111" } },
    { name = "Blackrock", bg = { 0.13, 0.03, 0.02 }, rows = {
        "6.6.66.6.6", "5555555555", "5444444445", "5433333345", "5432662345", "5433333345", "5444444445", "5555555555" } },
}

-- loot: icon, how often it turns up, how long it lasts
local LOOT = {
    gold   = { icon = ICON .. "INV_Misc_Coin_01", weight = 34, say = "+250 gold" },
    shield = { icon = ICON .. "INV_Shield_04", weight = 22, secs = 14, say = "Tower shield!" },
    multi  = { icon = ICON .. "Spell_Nature_StarFall", weight = 18, say = "Multi-ball!" },
    frost  = { icon = ICON .. "Spell_Frost_FrostBolt02", weight = 14, secs = 9, say = "Frost slows the ball" },
    fire   = { icon = ICON .. "Spell_Fire_FlameBolt", weight = 8, secs = 6, say = "Fireball!" },
    ankh   = { icon = ICON .. "INV_Jewelry_Talisman_06", weight = 4, say = "Ankh: extra life" },
}
local LOOT_ORDER = { "gold", "shield", "multi", "frost", "fire", "ankh" }
local DROP_CHANCE, DROP_SPEED, DROP_SIZE = 0.16, 85, 18

local board, slots, backdrop      -- the wall's own textures (only redrawn when a brick changes)
local bricks, left                -- [row][col] = { q, hits }, and how many are left
local pad, balls, drops, bits, active
local score, lives, zone, lap, hits, msg, msgLeft, clearing
local streak = 0                  -- bricks hit in a row without losing the ball

------------------------------------------------------------------------
-- The wall
------------------------------------------------------------------------
local function SlotCentre(row, col)
    return LEFT + (col - 1) * PX + PX / 2 - 0.5, TOP - (row - 1) * PY - PY / 2
end

local function PaintBrick(row, col)
    local t, b = slots[row][col], bricks[row][col]
    if not b then t:Hide() return end
    local c = QUALITY[b.q]
    -- a cracked brick gets darker with every hit
    local shade = 0.5 + 0.5 * b.hits / c.hits
    t:SetVertexColor(c.r * shade, c.g * shade, c.b * shade, 1)
    t:Show()
end

local function BuildBoard(field)
    if board then return end
    board = CreateFrame("Frame", nil, field)
    board:SetAllPoints(field)
    board:SetFrameLevel(field:GetFrameLevel() + 3)
    backdrop = board:CreateTexture(nil, "BACKGROUND")
    backdrop:SetAllPoints()
    slots = {}
    for row = 1, ROWS do
        slots[row] = {}
        for col = 1, COLS do
            local t = board:CreateTexture(nil, "ARTWORK")
            t:SetTexture(MEDIA .. "brick.tga")
            t:SetSize(BW, BH)
            local x, y = SlotCentre(row, col)
            t:SetPoint("CENTER", board, "BOTTOMLEFT", x, y)
            t:Hide()
            slots[row][col] = t
        end
    end
end

local function LoadZone()
    local z = ZONES[zone]
    backdrop:SetColorTexture(z.bg[1], z.bg[2], z.bg[3], 1)
    bricks, left = {}, 0
    for row = 1, ROWS do
        bricks[row] = {}
        local line = z.rows[row] or ""
        for col = 1, COLS do
            local q = tonumber(line:sub(col, col))
            if q and QUALITY[q] then
                bricks[row][col] = { q = q, hits = QUALITY[q].hits }
                left = left + 1
            end
            PaintBrick(row, col)
        end
    end
end

------------------------------------------------------------------------
-- Balls and the shield
------------------------------------------------------------------------
local function Say(text, secs) msg, msgLeft = text, secs or 1.6 end

local function Speed()
    local s = math.min(SPEED_MAX, SPEED0 + (lap * 5 + zone - 1) * 14 + hits * SPEED_UP + streak * BRICK_UP)
    if active.frost then s = s * 0.62 end
    return s
end

-- aim: 0 = straight up, negative = left, positive = right
local function Aim(b, angle) b.dx, b.dy = math.sin(angle), math.cos(angle) end

local function ServeBall()
    balls = { { x = pad.x, y = PAD_Y + PAD_H / 2 + BALL_R, dx = 0, dy = 1, stuck = true } }
end

local function Launch()
    for _, b in ipairs(balls) do
        if b.stuck then
            b.stuck = nil
            Aim(b, (math.random() - 0.5) * 0.9)
            A.Sound("shoot")
        end
    end
end

-- never let a ball travel almost flat: it would bounce between the walls for ages
local function Steepen(b)
    if math.abs(b.dy) < 0.28 then
        local up = b.dy >= 0 and 1 or -1
        b.dy = 0.28 * up
        b.dx = (b.dx >= 0 and 1 or -1) * math.sqrt(1 - 0.28 * 0.28)
    end
end

local function PadWidth() return active.shield and PAD_WIDE or PAD_W end

local function MovePad(dt)
    local d = (A.Held("RIGHT") and 1 or 0) - (A.Held("LEFT") and 1 or 0)
    local half = PadWidth() / 2
    pad.x = math.max(half, math.min(W - half, pad.x + d * PAD_SPEED * dt))
end

------------------------------------------------------------------------
-- Breaking bricks and loot
------------------------------------------------------------------------
local function Burst(x, y, n, c)
    for _ = 1, n do
        if #bits >= 60 then return end
        local a, sp = math.random() * 2 * math.pi, 25 + math.random() * 80
        bits[#bits + 1] = { x = x, y = y, vx = math.sin(a) * sp, vy = math.cos(a) * sp, life = 0.5, r = c.r, g = c.g, b = c.b }
    end
end

local function RollLoot()
    local total = 0
    for _, k in ipairs(LOOT_ORDER) do total = total + LOOT[k].weight end
    local roll = math.random() * total
    for _, k in ipairs(LOOT_ORDER) do
        roll = roll - LOOT[k].weight
        if roll < 0 then return k end
    end
    return "gold"
end

local function HitBrick(row, col)
    local b = bricks[row][col]
    local c = QUALITY[b.q]
    local x, y = SlotCentre(row, col)
    b.hits = active.fire and 0 or b.hits - 1
    streak = streak + 1
    if b.hits > 0 then
        PaintBrick(row, col)
        Burst(x, y, 3, c)
        A.Sound("crack")
        return
    end
    bricks[row][col] = nil
    left = left - 1
    PaintBrick(row, col)
    score = score + c.pts
    Burst(x, y, 6, c)
    A.Sound(b.q >= 5 and "boom" or "pick")
    -- legendary bricks always drop something
    if left > 0 and (b.q == 6 or math.random() < DROP_CHANCE) then
        drops[#drops + 1] = { x = x, y = y, kind = RollLoot() }
    end
end

local function Collect(kind)
    local l = LOOT[kind]
    Say(l.say)
    if l.secs then active[kind] = l.secs end
    if kind == "gold" then
        score = score + 250
        A.Sound("coin")
    elseif kind == "ankh" then
        lives = math.min(MAX_LIVES, lives + 1)
        A.Sound("life")
    elseif kind == "multi" then
        local new = {}
        for _, b in ipairs(balls) do
            if not b.stuck then
                for _, turn in ipairs({ -0.45, 0.45 }) do
                    if #balls + #new < MAX_BALLS then
                        local n = { x = b.x, y = b.y }
                        n.dx = b.dx * math.cos(turn) - b.dy * math.sin(turn)
                        n.dy = b.dx * math.sin(turn) + b.dy * math.cos(turn)
                        Steepen(n)
                        new[#new + 1] = n
                    end
                end
            end
        end
        for _, n in ipairs(new) do balls[#balls + 1] = n end
        A.Sound("murloc")
    else
        A.Sound("eat")
    end
end

------------------------------------------------------------------------
-- One small step of one ball. Returns false when it falls past the shield.
------------------------------------------------------------------------
local function StepBall(b, dist)
    b.x, b.y = b.x + b.dx * dist, b.y + b.dy * dist
    if b.x < BALL_R then b.x = BALL_R; b.dx = math.abs(b.dx)
    elseif b.x > W - BALL_R then b.x = W - BALL_R; b.dx = -math.abs(b.dx) end
    if b.y > H - BALL_R then b.y = H - BALL_R; b.dy = -math.abs(b.dy) end
    if b.y < -BALL_R then return false end

    -- the shield: where the ball lands decides the angle it leaves at
    local half = PadWidth() / 2
    if b.dy < 0 and b.y - BALL_R <= PAD_Y + PAD_H / 2 and b.y >= PAD_Y - PAD_H / 2
        and math.abs(b.x - pad.x) <= half + BALL_R then
        b.y = PAD_Y + PAD_H / 2 + BALL_R
        Aim(b, math.max(-1, math.min(1, (b.x - pad.x) / half)) * 1.05)
        hits = hits + 1
        A.Sound("block")
        return true
    end

    -- bricks: only the few slots around the ball
    local c0 = math.floor((b.x - BALL_R - LEFT) / PX) + 1
    local c1 = math.floor((b.x + BALL_R - LEFT) / PX) + 1
    local r0 = math.floor((TOP - b.y - BALL_R) / PY) + 1
    local r1 = math.floor((TOP - b.y + BALL_R) / PY) + 1
    for row = math.max(1, r0), math.min(ROWS, r1) do
        for col = math.max(1, c0), math.min(COLS, c1) do
            if bricks[row][col] then
                local x, y = SlotCentre(row, col)
                local ox, oy = b.x - x, b.y - y
                local nx = math.max(-BW / 2, math.min(BW / 2, ox))
                local ny = math.max(-BH / 2, math.min(BH / 2, oy))
                if (ox - nx) ^ 2 + (oy - ny) ^ 2 <= BALL_R * BALL_R then
                    local fire = active.fire
                    HitBrick(row, col)
                    if not fire then
                        -- bounce off the side it went into least, and only if it's moving into it
                        local inX = BW / 2 + BALL_R - math.abs(ox)
                        local inY = BH / 2 + BALL_R - math.abs(oy)
                        if inX < inY then b.dx = math.abs(b.dx) * (ox >= 0 and 1 or -1)
                        else b.dy = math.abs(b.dy) * (oy >= 0 and 1 or -1) end
                        Steepen(b)
                        return true
                    end
                end
            end
        end
    end
    return true
end

------------------------------------------------------------------------
-- The game
------------------------------------------------------------------------
local function StartZone()
    active, drops, hits, clearing = {}, {}, 0, nil
    streak = 0
    LoadZone()
    ServeBall()
    Say(ZONES[zone].name .. (lap > 0 and (" +" .. lap) or ""), 2.5)
end

function G.Start(field)
    BuildBoard(field)
    board:Show()
    if not G.text then
        G.text = A.layer:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        G.text:SetPoint("CENTER", field, "BOTTOMLEFT", W / 2, 130)
    end
    pad, bits = { x = W / 2 }, {}
    score, lives, zone, lap = 0, 3, 1, 0
    StartZone()
    G.Draw()
end

function G.Stop()
    if board then board:Hide() end
    if G.text then G.text:SetText("") end
end

function G.Key(key)
    if key == "SPACE" then Launch() end
end

function G.Update(dt)
    MovePad(dt)
    for k, t in pairs(active) do
        t = t - dt
        active[k] = t > 0 and t or nil
    end
    if msgLeft then msgLeft = msgLeft - dt; if msgLeft <= 0 then msg, msgLeft = nil, nil end end

    -- balls, in small steps so a fast one can't skip through a brick
    if not clearing then
        local dist = Speed() * dt
        local steps = math.max(1, math.ceil(dist / 3))
        for i = #balls, 1, -1 do
            local b = balls[i]
            if b.stuck then b.x, b.y = pad.x, PAD_Y + PAD_H / 2 + BALL_R
            else
                for _ = 1, steps do
                    if not StepBall(b, dist / steps) then table.remove(balls, i) break end
                    if left <= 0 then break end
                end
            end
        end
    end

    -- falling loot
    for i = #drops, 1, -1 do
        local d = drops[i]
        d.y = d.y - DROP_SPEED * dt
        if math.abs(d.y - PAD_Y) <= (PAD_H + DROP_SIZE) / 2 and math.abs(d.x - pad.x) <= (PadWidth() + DROP_SIZE) / 2 then
            table.remove(drops, i)
            Collect(d.kind)
        elseif d.y < -DROP_SIZE then table.remove(drops, i) end
    end
    for i = #bits, 1, -1 do
        local b = bits[i]
        b.x, b.y, b.life = b.x + b.vx * dt, b.y + b.vy * dt, b.life - dt
        if b.life <= 0 then table.remove(bits, i) end
    end

    if clearing then
        clearing = clearing - dt
        if clearing <= 0 then
            zone = zone + 1
            if zone > #ZONES then zone, lap = 1, lap + 1 end
            StartZone()
        end
    elseif left <= 0 then
        score = score + 500
        clearing, drops = 1.6, {}
        Say("Zone cleared! +500", 1.6)
        A.Sound("quest")
    elseif #balls == 0 then
        lives = lives - 1
        if lives <= 0 then
            G.Draw()
            return A.GameOver(score, ("You reached %s%s."):format(ZONES[zone].name, lap > 0 and (" +" .. lap) or ""))
        end
        active, drops = {}, {}
        hits, streak = 0, 0          -- back to the starting speed
        A.Sound("boom")
        ServeBall()
        Say("Ball lost! Space to launch", 2)
    end
    G.Draw()
end

function G.Draw()
    A.BeginDraw()
    for _, d in ipairs(drops) do A.Box(d.x, d.y, DROP_SIZE, DROP_SIZE, 1, 1, 1, 1, 0, LOOT[d.kind].icon) end
    for _, b in ipairs(bits) do A.Box(b.x, b.y, 3, 3, b.r, b.g, b.b, b.life / 0.5) end
    A.Box(pad.x, PAD_Y, PadWidth(), PAD_H + 2, 1, 1, 1, 1, 0, MEDIA .. "shield.tga")
    local r, g, b = 1, 1, 1
    if active.fire then r, g, b = 1, 0.45, 0.1 elseif active.frost then r, g, b = 0.5, 0.8, 1 end
    for _, ball in ipairs(balls) do A.Box(ball.x, ball.y, BALL_R * 2, BALL_R * 2, r, g, b, 1, 0, MEDIA .. "ball.tga") end
    -- what's active, bottom left, with a bar that runs down
    local n = 0
    for _, k in ipairs(LOOT_ORDER) do
        if active[k] then
            A.Box(9 + n * 34, 7, 11, 11, 1, 1, 1, 0.9, 0, LOOT[k].icon)
            local w = 16 * active[k] / LOOT[k].secs
            A.Box(17 + n * 34 + w / 2, 7, w, 3, 1, 0.82, 0, 0.9)
            n = n + 1
        end
    end
    A.EndDraw()
    local text = msg
    if not text and balls[1] and balls[1].stuck then text = "Space to launch" end
    G.text:SetText(text or "")
    A.SetInfo(("Score %d   Zone %d   Lives %d"):format(score, lap * #ZONES + zone, lives))
end

-- for tests
function G._State() return { balls = balls, pad = pad, drops = drops, active = active, bricks = bricks, left = left,
    score = score, lives = lives, zone = zone, lap = lap, clearing = clearing, streak = streak, speed = Speed() } end
function G._Collect(kind) Collect(kind) end
function G._Skip()
    for row = 1, ROWS do for col = 1, COLS do bricks[row][col] = nil; PaintBrick(row, col) end end
    left = 0
end

A.Register(G)
