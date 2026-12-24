-- MilkArcade: Rock Rocket (a rock-shooting space game).
-- Fly a little gnomish rocket, shoot the drifting rocks; big rocks break into
-- smaller ones. The edges wrap around. Clear every rock for the next wave.
local _, A = ...
A = A or _G.MilkSuite_Arcade

local F = A.FIELD
local TURN, THRUST, DRAG = 4.2, 230, 0.55       -- rad/s, px/s², speed kept per second
local SHOT_SPEED, SHOT_LIFE, SHOT_GAP, MAX_SHOTS = 360, 0.85, 0.18, 6
local SHIP_R = 9
local ROCK = { [3] = { r = 26, pts = 20, speed = 45 }, [2] = { r = 15, pts = 50, speed = 70 }, [1] = { r = 8, pts = 100, speed = 95 } }
local SHIP_TEX = "Interface\\Minimap\\MinimapArrow"

local G = { id = "rocket", title = "Rock Rocket", icon = "Interface\\Icons\\INV_Gizmo_RocketBoot_01",
    blurb = "Turn, thrust and shoot. Big rocks break into small ones. Edges wrap around.",
    keys = { UP = true, LEFT = true, RIGHT = true, SPACE = true } }
A.Rocket = G

local ship, rocks, shots, bits, score, lives, wave, shotTimer, waveTimer, extraAt

local function Wrap(o)
    o.x, o.y = o.x % F, o.y % F
end

-- the shortest distance on a field whose edges wrap
local function Dist2(a, b)
    local dx, dy = math.abs(a.x - b.x), math.abs(a.y - b.y)
    dx, dy = math.min(dx, F - dx), math.min(dy, F - dy)
    return dx * dx + dy * dy
end

local function NewRock(size, x, y)
    local a = math.random() * 2 * math.pi
    local sp = ROCK[size].speed * (0.6 + math.random() * 0.8)
    return { x = x, y = y, vx = math.sin(a) * sp, vy = math.cos(a) * sp, size = size,
        spin = 0, spinRate = (math.random() - 0.5) * 3, shade = 0.45 + math.random() * 0.25 }
end

local function NewWave()
    wave = wave + 1
    for _ = 1, math.min(2 + wave, 9) do
        -- never right on top of the ship
        local x, y
        repeat x, y = math.random() * F, math.random() * F
        until Dist2({ x = x, y = y }, ship) > 90 * 90
        rocks[#rocks + 1] = NewRock(3, x, y)
    end
    waveTimer = nil
end

local function ResetShip()
    ship.x, ship.y, ship.vx, ship.vy, ship.a = F / 2, F / 2, 0, 0, 0
    ship.safe = 2.5      -- seconds you can't be hit after (re)spawning
end

function G.Start()
    ship = {}
    ResetShip()
    rocks, shots, bits = {}, {}, {}
    score, lives, wave, shotTimer, extraAt = 0, 3, 0, 0, 5000
    NewWave()
    G.Draw()
end

function G.Stop() end

local function Shoot()
    if shotTimer > 0 or #shots >= MAX_SHOTS then return end
    shotTimer = SHOT_GAP
    local sx, sy = math.sin(ship.a), math.cos(ship.a)
    shots[#shots + 1] = { x = ship.x + sx * SHIP_R, y = ship.y + sy * SHIP_R,
        vx = ship.vx + sx * SHOT_SPEED, vy = ship.vy + sy * SHOT_SPEED, life = SHOT_LIFE }
    A.Sound("shoot")
end

function G.Key(key)
    if key == "SPACE" then Shoot() end
end

local function Burst(x, y, n, r, g, b)
    for _ = 1, n do
        local a, sp = math.random() * 2 * math.pi, 30 + math.random() * 90
        bits[#bits + 1] = { x = x, y = y, vx = math.sin(a) * sp, vy = math.cos(a) * sp, life = 0.6, r = r, g = g, b = b }
    end
end

local function BreakRock(i)
    local rk = table.remove(rocks, i)
    score = score + ROCK[rk.size].pts
    Burst(rk.x, rk.y, 4 + rk.size * 2, 0.7, 0.65, 0.55)
    A.Sound("boom")
    if rk.size > 1 then
        rocks[#rocks + 1] = NewRock(rk.size - 1, rk.x, rk.y)
        rocks[#rocks + 1] = NewRock(rk.size - 1, rk.x, rk.y)
    end
    if score >= extraAt then
        lives = lives + 1
        extraAt = extraAt + 5000
        A.Sound("life")
    end
end

function G.Update(dt)
    -- ship
    if A.Held("LEFT") then ship.a = ship.a - TURN * dt end
    if A.Held("RIGHT") then ship.a = ship.a + TURN * dt end
    ship.thrust = A.Held("UP") and true or false
    if ship.thrust then
        ship.vx = ship.vx + math.sin(ship.a) * THRUST * dt
        ship.vy = ship.vy + math.cos(ship.a) * THRUST * dt
    end
    local keep = DRAG ^ dt
    ship.vx, ship.vy = ship.vx * keep, ship.vy * keep
    ship.x, ship.y = ship.x + ship.vx * dt, ship.y + ship.vy * dt
    Wrap(ship)
    if ship.safe then ship.safe = ship.safe - dt; if ship.safe <= 0 then ship.safe = nil end end
    shotTimer = math.max(0, shotTimer - dt)
    if A.Held("SPACE") then Shoot() end   -- hold to keep firing

    -- shots
    for i = #shots, 1, -1 do
        local s = shots[i]
        s.x, s.y, s.life = s.x + s.vx * dt, s.y + s.vy * dt, s.life - dt
        Wrap(s)
        if s.life <= 0 then table.remove(shots, i) end
    end
    -- rocks, and what hits them
    for i = #rocks, 1, -1 do
        local rk = rocks[i]
        rk.x, rk.y = rk.x + rk.vx * dt, rk.y + rk.vy * dt
        rk.spin = rk.spin + rk.spinRate * dt
        Wrap(rk)
    end
    for i = #rocks, 1, -1 do
        local rk, r = rocks[i], ROCK[rocks[i].size].r
        local hit = false
        for j = #shots, 1, -1 do
            if Dist2(shots[j], rk) <= r * r then table.remove(shots, j); hit = true break end
        end
        if hit then BreakRock(i)
        elseif not ship.safe and Dist2(ship, rk) <= (r + SHIP_R * 0.8) ^ 2 then
            lives = lives - 1
            Burst(ship.x, ship.y, 14, 1, 0.6, 0.2)
            A.Sound("boom")
            if lives <= 0 then
                ship.dead = true
                G.Draw()
                return A.GameOver(score, ("You reached wave %d."):format(wave))
            end
            ResetShip()
            break
        end
    end
    -- bits of debris
    for i = #bits, 1, -1 do
        local b = bits[i]
        b.x, b.y, b.life = b.x + b.vx * dt, b.y + b.vy * dt, b.life - dt
        if b.life <= 0 then table.remove(bits, i) end
    end
    -- next wave after a short breather
    if #rocks == 0 then
        waveTimer = (waveTimer or 1.5) - dt
        if waveTimer <= 0 then NewWave() end
    end
    G.Draw()
end

function G.Draw()
    A.BeginDraw()
    -- a few fixed stars
    for i = 1, 24 do
        local x, y = (i * 97) % F, (i * 61 + i * i * 7) % F
        A.Box(x, y, 1.5, 1.5, 0.6, 0.6, 0.8, 0.6)
    end
    for _, rk in ipairs(rocks) do
        local r = ROCK[rk.size].r
        A.Box(rk.x, rk.y, r * 1.55, r * 1.55, rk.shade, rk.shade * 0.92, rk.shade * 0.8, 1, rk.spin)
        A.Box(rk.x, rk.y, r * 1.2, r * 1.2, rk.shade * 0.8, rk.shade * 0.75, rk.shade * 0.65, 1, rk.spin + 0.6)
    end
    for _, s in ipairs(shots) do A.Box(s.x, s.y, 3, 3, 1, 0.95, 0.4, 1) end
    for _, b in ipairs(bits) do A.Box(b.x, b.y, 2, 2, b.r, b.g, b.b, b.life / 0.6) end
    if not ship.dead and not (ship.safe and math.floor(ship.safe * 8) % 2 == 1) then
        if ship.thrust then
            A.Box(ship.x - math.sin(ship.a) * 11, ship.y - math.cos(ship.a) * 11, 6, 6, 1, 0.5 + math.random() * 0.3, 0.1, 1, ship.a)
        end
        A.Box(ship.x, ship.y, 22, 22, 1, 1, 1, 1, -ship.a, SHIP_TEX)
    end
    A.EndDraw()
    A.SetInfo(("Score %d   Wave %d   Lives %d"):format(score, wave, lives))
end

function G._State() return ship, rocks, shots, score, lives, wave end

A.Register(G)
