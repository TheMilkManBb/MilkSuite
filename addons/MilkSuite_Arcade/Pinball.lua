-- MilkArcade: Horde Pinball.
-- A Horde pinball campaign in pixel art: Arthas in Icecrown, Sylvanas in the
-- Undercity, Ragnaros in the Molten Core. Each table has its own layout,
-- bumpers and traps; score enough and the next boss takes the stage.
-- The art and the table shapes come from PinballData.lua (made by tools/pin_make.py).
local _, A = ...
A = A or _G.MilkSuite_Arcade
local D = A.PinData

local W, H = D.W, D.H
local C = D.common
local BALL_R = 5.5
local GRAVITY = 484
local MAX_SPEED = 1265
local STEPS = 10
local FLIP_LEN, FLIP_THICK = C.flipLen, 5.5
local FLIP_UP, FLIP_DOWN = 20, 12
local REST, LIFT = C.rest, C.lift
local LANE_X, PLUNGE_X, MID = C.laneX, C.plungeX, C.mid
local SAVE_TIME = 4
local LEVEL_AT = { 75000, 200000, 400000 }
local BOSS = { x1 = C.boss[1], y1 = C.boss[2], x2 = C.boss[3], y2 = C.boss[4] }

local G = { id = "pinball", title = "Horde Pinball", icon = "Interface\\Icons\\INV_BannerPVP_01",
    blurb = "Arthas, Sylvanas, Ragnaros. Left/Right: sword flippers. Hold Space to launch.",
    width = W, height = H, keys = { LEFT = true, RIGHT = true, SPACE = true, DOWN = true } }
A.Pinball = G

-- words and colours for each boss's table
local BOARDS = {
    { boss = "Arthas", intro = "ARTHAS AWAITS\nFOR THE HORDE!", fall = "THE LICH KING FALLS!",
      left = "GHOULS SLAIN!", right = "SARONITE SHATTERED!", mover = "Val'kyr struck!", catcher = "Into the Plague Cauldron!",
      spinner = "Frostmourne hungers!", glow = { 0.45, 0.8, 1 }, eye = { 0.5, 0.9, 1 }, eyes = { { -6, 3 }, { 6, 3 } },
      flame = { 1, 0.55, 0.15 }, bump = { 0.5, 0.85, 1 }, catchGlow = { 0.4, 0.9, 0.3 } },
    { boss = "Sylvanas", intro = "LEVEL UP!\nSYLVANAS AWAITS", fall = "THE BANSHEE QUEEN FALLS!",
      left = "BANSHEES BANISHED!", right = "BLIGHT BARRELS BURST!", mover = "Bat rider downed!", catcher = "Into the sewers!",
      glow = { 0.7, 0.4, 1 }, eye = { 1, 0.15, 0.15 }, eyes = { { -5, 2 }, { 5, 2 } },
      flame = { 0.45, 0.95, 0.3 }, bump = { 0.8, 0.5, 1 }, catchGlow = { 0.4, 0.9, 0.3 } },
    { boss = "Ragnaros", intro = "LEVEL UP!\nRAGNAROS AWAITS", fall = "RAGNAROS IS BANISHED!",
      left = "FLAMEWAKERS SLAIN!", right = "RUNES DOUSED!", mover = "Son of Flame struck!", catcher = "Into the lava!",
      spinner = "Sulfuras swings!", geyser = "Lava surge!", glow = { 1, 0.5, 0.1 }, eye = { 1, 0.9, 0.4 }, eyes = { { -6, 4 }, { 6, 4 } },
      flame = { 1, 0.95, 0.8 }, bump = { 1, 0.6, 0.15 }, catchGlow = { 1, 0.5, 0.1 } },
}

------------------------------------------------------------------------
-- Building the tables
------------------------------------------------------------------------
local field, top
local function Snap(v) return math.floor(v + 0.5) end

local function Sprite(parent, atlas, name, layer)
    local s = atlas.sprites[name]
    if not s then return nil end
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(D.path .. atlas.file)
    t:SetTexCoord(s[1] / atlas.w, (s[1] + s[3]) / atlas.w, s[2] / atlas.h, (s[2] + s[4]) / atlas.h)
    t:SetSize(s[3], s[4])
    t._atlas = atlas
    return t
end

-- show another sprite from the same atlas on a texture
local function Frame(t, name, flip)
    local atlas = t._atlas
    local s = atlas.sprites[name]
    local key = name .. (flip and "~" or "")
    if not s or t._frame == key then return end
    t._frame = key
    local l, r = s[1] / atlas.w, (s[1] + s[3]) / atlas.w
    if flip then l, r = r, l end
    t:SetTexCoord(l, r, s[2] / atlas.h, (s[2] + s[4]) / atlas.h)
end

local function Put(t, x, y)
    t:ClearAllPoints()
    t:SetPoint("CENTER", field, "BOTTOMLEFT", Snap(x), Snap(y))
end

local function Glow(parent, size, c, a)
    local t = Sprite(parent, D.shared, "glow", "OVERLAY")
    t:SetBlendMode("ADD")
    t:SetVertexColor(c[1], c[2], c[3], a or 0.5)
    t:SetSize(size, size)
    return t
end

local boards, S = {}, {}

local function Seg(list, x1, y1, x2, y2) list[#list + 1] = { x1, y1, x2, y2 } end

local function BuildBoard(n)
    local B, T = D.boards[n], BOARDS[n]
    local root = CreateFrame("Frame", nil, field)
    root:SetAllPoints(field)
    local base = (field.GetFrameLevel and field:GetFrameLevel()) or 1
    local function Layer(lv) local f = CreateFrame("Frame", nil, root); f:SetAllPoints(field); f:SetFrameLevel(base + lv); return f end
    local floor, mid, hi = Layer(1), Layer(2), Layer(3)
    local L, at = {}, B.atlas

    local bg = floor:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(D.path .. B.bg)
    bg:SetTexCoord(0, W / D.bgW, 0, H / D.bgH)
    bg:SetAllPoints(field)

    -- everything the ball can hit on this board
    local walls = {}
    for _, w in ipairs(C.walls) do walls[#walls + 1] = w end
    for _, w in ipairs(B.walls) do walls[#walls + 1] = w end
    for _, b in ipairs(B.boxes) do
        local x1, y1, x2, y2 = b[1] - b[3] / 2, b[2] - b[4] / 2, b[1] + b[3] / 2, b[2] + b[4] / 2
        Seg(walls, x1, y1, x2, y1); Seg(walls, x2, y1, x2, y2); Seg(walls, x2, y2, x1, y2); Seg(walls, x1, y2, x1, y1)
    end
    for _, poly in ipairs(B.rocks) do
        local n2 = #poly / 2
        for i = 1, n2 do
            local j = i % n2 + 1
            Seg(walls, poly[i * 2 - 1], poly[i * 2], poly[j * 2 - 1], poly[j * 2])
        end
    end
    L.walls = walls

    -- bumpers: a lit picture (and for moving ones the bumper itself) plus a glow
    L.bumps = {}
    for i, bm in ipairs(B.bumpers) do
        local b = { x = bm.x, y = bm.y }
        b.halo = Glow(mid, bm.r * 3.2, T.bump, 0.18); Put(b.halo, bm.x, bm.y)
        if bm.sway then b.body = Sprite(mid, at, "bump" .. i); Put(b.body, bm.x, bm.y) end
        b.lit = Sprite(mid, at, "bump" .. i .. "_lit", "OVERLAY"); Put(b.lit, bm.x, bm.y); b.lit:Hide()
        b.flash = Glow(hi, bm.r * 4, { 1, 0.95, 0.7 }, 0.45); Put(b.flash, bm.x, bm.y); b.flash:Hide()
        L.bumps[i] = b
    end
    -- drop targets
    for _, side in ipairs({ "left", "right" }) do
        L[side] = {}
        for i, y in ipairs(B[side].ys) do
            local t = Sprite(mid, at, side); Put(t, B[side].x, y)
            L[side][i] = t
        end
    end
    -- lamps
    L.laneLamps, L.multLamps = {}, {}
    for i, x in ipairs(C.lanes) do
        local f = CreateFrame("Frame", nil, hi); f:SetAllPoints(field)
        local g = Glow(f, 34, { 1, 0.75, 0.2 }, 0.45); Put(g, x, C.laneY - 4)
        local t = Sprite(f, at, "lamp"); Put(t, x, C.laneY - 4)
        f:Hide(); L.laneLamps[i] = f
    end
    for i, m in ipairs(C.mult) do
        local f = CreateFrame("Frame", nil, hi); f:SetAllPoints(field)
        local g = Glow(f, 30, { 1, 0.75, 0.2 }, 0.4); Put(g, m[1], m[2])
        local t = Sprite(f, at, "lamp"); Put(t, m[1], m[2])
        f:Hide(); L.multLamps[i] = f
    end
    -- the boss: eyes that glow, a white flash when hit, an aura
    L.aura = Glow(mid, 120, T.glow, 0.22); Put(L.aura, C.bossHead[1], C.bossHead[2])
    L.eyes = {}
    for i, e in ipairs(T.eyes) do
        L.eyes[i] = Glow(hi, 16, T.eye, 0.8); Put(L.eyes[i], C.bossHead[1] + e[1], C.bossHead[2] + e[2])
    end
    L.hit = Sprite(hi, at, "head_hit", "OVERLAY"); Put(L.hit, C.bossHead[1], C.bossHead[2]); L.hit:Hide()
    L.hitGlow = Glow(hi, 90, { 1, 1, 1 }, 0.5); Put(L.hitGlow, MID, (BOSS.y1 + BOSS.y2) / 2); L.hitGlow:Hide()
    -- braziers
    L.fires = {}
    for i, b in ipairs(B.braziers) do
        local f1 = Sprite(mid, at, "flame1"); Put(f1, b[1], b[2] + 14)
        local f2 = Sprite(mid, at, "flame2"); Put(f2, b[1], b[2] + 14); f2:Hide()
        local g = Glow(hi, 90, T.flame, 0.3); Put(g, b[1], b[2] + 14)
        L.fires[i] = { f1 = f1, f2 = f2, glow = g }
    end
    -- the catcher
    L.catchGlow = Glow(mid, 56, T.catchGlow, 0.35); Put(L.catchGlow, B.catcher.x, B.catcher.y)
    L.catchFlash = Glow(hi, 80, T.catchGlow, 0.6); Put(L.catchFlash, B.catcher.x, B.catcher.y); L.catchFlash:Hide()
    if B.catcher.exit then
        L.exitFlash = Glow(hi, 60, T.catchGlow, 0.6); Put(L.exitFlash, B.catcher.exit[1], B.catcher.exit[2]); L.exitFlash:Hide()
    end
    -- the flying enemy
    L.moverGlow = Glow(mid, 54, T.glow, 0.25)
    L.mover = Sprite(hi, at, "mover1")
    -- the spinning weapon
    if B.spinner then
        L.spinGlow = Glow(mid, B.spinner.len * 1.6, T.glow, 0.15); Put(L.spinGlow, B.spinner.x, B.spinner.y)
        L.spin = Sprite(hi, B.spin, "spin1")
        Put(L.spin, B.spinner.x, B.spinner.y)
    end
    -- lava geysers
    L.geysers = {}
    for i, g in ipairs(B.geysers) do
        local s1 = Sprite(hi, at, "geyser1"); s1:SetPoint("BOTTOM", field, "BOTTOMLEFT", g.x, g.y - 4)
        local s2 = Sprite(hi, at, "geyser2"); s2:SetPoint("BOTTOM", field, "BOTTOMLEFT", g.x, g.y - 4)
        local gl = Glow(hi, 70, { 1, 0.5, 0.1 }, 0.5); Put(gl, g.x, g.y + 30)
        s1:Hide(); s2:Hide(); gl:Hide()
        L.geysers[i] = { s1 = s1, s2 = s2, glow = gl }
    end
    -- slingshot flashes
    L.sling = {}
    for i, k in ipairs(C.kickers) do
        L.sling[i] = Glow(hi, 60, { 1, 0.5, 0.4 }, 0.5); Put(L.sling[i], (k[1] + k[3]) / 2, (k[2] + k[4]) / 2); L.sling[i]:Hide()
    end
    root:Hide()
    boards[n] = { root = root, L = L }
end

local function BuildTop()
    top = CreateFrame("Frame", nil, field)
    top:SetAllPoints(field)
    top:SetFrameLevel(((field.GetFrameLevel and field:GetFrameLevel()) or 1) + 6)
    local sh = D.shared
    S.plunger = Sprite(top, sh, "plunger")
    S.swords, S.swordFlash = {}, {}
    for i, f in ipairs(C.flippers) do
        S.swords[i] = Sprite(top, sh, "sword1"); Put(S.swords[i], f[1], f[2])
        S.swordFlash[i] = Glow(top, 70, { 1, 0.95, 0.75 }, 0.3); S.swordFlash[i]:Hide()
    end
    S.trail = {}
    for k = 1, 5 do S.trail[k] = Glow(top, 22 - k * 2.5, { 0.6, 0.85, 1 }, 0.35 - k * 0.05) end
    S.ballGlow = Glow(top, 34, { 0.7, 0.9, 1 }, 0.35)
    S.ball = Sprite(top, sh, "ball", "OVERLAY")
    S.name = A.layer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    S.name:SetPoint("CENTER", field, "BOTTOMLEFT", MID, BOSS.y1 - 11)
    if S.name.GetFont then
        local font = S.name:GetFont()
        if font then pcall(S.name.SetFont, S.name, font, 9, "OUTLINE") end
    end
    G.msgText = A.layer:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    G.msgText:SetPoint("CENTER", field, "BOTTOMLEFT", MID, 250)
    G.msgText:SetWidth(330)
    G.msgText:SetTextColor(1, 0.82, 0.1)
    if G.msgText.GetFont then
        local font = G.msgText:GetFont()
        if font then pcall(G.msgText.SetFont, G.msgText, font, 18, "OUTLINE") end
    end
end

------------------------------------------------------------------------
-- Game state
------------------------------------------------------------------------
local ball, score, mult, balls, hp, hpMax, hpShown, downs, lanes, lefts, rights, charge, saveLeft, saveReady
local msg, msgLeft, flashes, stuck, launchHeld, mover, caught, catchCool, trail, clock, level, board, nextAt, spinA
local FL = {}
for i, f in ipairs(C.flippers) do FL[i] = { px = f[1], py = f[2], side = (i == 1) and 1 or -1, key = (i == 1) and "LEFT" or "RIGHT" } end

local function FlipAngle(f, lifted)
    local a = lifted and LIFT or REST
    if f.side == 1 then return a end
    return math.pi - a
end
local function Say(text, secs) msg, msgLeft = text, secs or 2 end
local function Add(points) score = score + points * mult end
local function Flash(key, secs) flashes[key] = secs or 0.15 end

local function NewBall(fromSave)
    ball = { x = PLUNGE_X, y = 20 + BALL_R + 1, vx = 0, vy = 0, launched = false, fromSave = fromSave, out = false }
    charge, stuck, caught, trail, saveLeft = 0, 0, nil, {}, 0
end

local function SetBoard(n)
    if not boards[n] then BuildBoard(n) end
    for i, b in pairs(boards) do if i == n then b.root:Show() else b.root:Hide() end end
    board = n
    local B = D.boards[n]
    mover = { x = B.mover.x1 and (B.mover.x1 + B.mover.x2) / 2 or B.mover.cx, dir = 1, a = 0 }
    lanes, lefts, rights = { false, false, false }, { true, true, true }, { true, true, true }
    for i, bm in ipairs(boards[n].L.bumps) do bm.x, bm.y = B.bumpers[i].x, B.bumpers[i].y end
    hpMax = 8 + (level - 1) * 3
    hp, hpShown, spinA = hpMax, hpMax, 0
    if S.name then S.name:SetText(BOARDS[n].boss) end
end

function G.Start(f)
    field = f
    if not top then BuildTop() end
    top:Show()
    score, mult, balls, downs, level, nextAt = 0, 1, 3, 0, 1, LEVEL_AT[1]
    flashes = {}
    for _, fl in ipairs(FL) do fl.a = FlipAngle(fl, false); fl.w = 0 end
    msg, msgLeft, saveReady, launchHeld, catchCool, clock = nil, 0, false, false, 0, 0
    SetBoard(1)
    NewBall()
    Say(BOARDS[1].intro .. "\nHold Space to launch", 3)
    G.Draw(0)
end

function G.Stop()
    for _, b in pairs(boards) do b.root:Hide() end
    if top then top:Hide() end
    if G.msgText then G.msgText:SetText("") end
    if S.name then S.name:SetText("") end
end

function G.Key(key)
    if key == "LEFT" then lanes = { lanes[2], lanes[3], lanes[1] }
    elseif key == "RIGHT" then lanes = { lanes[3], lanes[1], lanes[2] } end
end

------------------------------------------------------------------------
-- Physics
------------------------------------------------------------------------
local function HitSegment(x1, y1, x2, y2, thick, e, kick, sx, sy)
    local dx, dy = x2 - x1, y2 - y1
    local len2 = dx * dx + dy * dy
    local t = ((ball.x - x1) * dx + (ball.y - y1) * dy) / len2
    t = math.max(0, math.min(1, t))
    local cx, cy = x1 + t * dx, y1 + t * dy
    local nx, ny = ball.x - cx, ball.y - cy
    local R = BALL_R + thick
    local d2 = nx * nx + ny * ny
    if d2 >= R * R or d2 < 1e-6 then return false end
    local d = math.sqrt(d2)
    nx, ny = nx / d, ny / d
    ball.x, ball.y = cx + nx * R, cy + ny * R
    local svx, svy = sx and sx(cx, cy) or 0, sy and sy(cx, cy) or 0
    local rvx, rvy = ball.vx - svx, ball.vy - svy
    local vn = rvx * nx + rvy * ny
    if vn < 0 then
        rvx, rvy = rvx - (1 + e) * vn * nx, rvy - (1 + e) * vn * ny
        ball.vx, ball.vy = rvx + svx, rvy + svy
        if kick then ball.vx, ball.vy = ball.vx + nx * kick, ball.vy + ny * kick end
    end
    return true, -vn
end

local function HitCircle(x, y, r)
    local dx, dy = ball.x - x, ball.y - y
    local R = r + BALL_R
    local d2 = dx * dx + dy * dy
    if d2 >= R * R or d2 < 1e-6 then return false end
    local d = math.sqrt(d2)
    local nx, ny = dx / d, dy / d
    ball.x, ball.y = x + nx * R, y + ny * R
    return true, nx, ny, ball.vx * nx + ball.vy * ny
end

local function HitBox(x1, y1, x2, y2, e, kick)
    local hit, f = false, 0
    for _, s in ipairs({ { x1, y1, x2, y1 }, { x2, y1, x2, y2 }, { x2, y2, x1, y2 }, { x1, y2, x1, y1 } }) do
        local h, force = HitSegment(s[1], s[2], s[3], s[4], 0, e, kick)
        if h then hit = true; f = math.max(f, force or 0) end
    end
    return hit, f
end

local function MoverPos()
    local mv = D.boards[board].mover
    if mv.kind == "orbit" then return mv.cx + math.cos(mover.a) * mv.r, mv.cy + math.sin(mover.a) * mv.r end
    return mover.x, mv.y
end

local function Step(dt)
    local B, T, Lb = D.boards[board], BOARDS[board], boards[board].L
    for _, f in ipairs(FL) do
        local want = FlipAngle(f, A.Held(f.key))
        local old = f.a
        local speed = (want == FlipAngle(f, true)) and FLIP_UP or FLIP_DOWN
        if f.a < want then f.a = math.min(want, f.a + speed * dt) elseif f.a > want then f.a = math.max(want, f.a - speed * dt) end
        f.w = (f.a - old) / dt
    end
    -- things that move by themselves
    local mv = B.mover
    if mv.kind == "orbit" then
        mover.a = mover.a + mv.speed * dt
    else
        mover.x = mover.x + mover.dir * mv.speed * dt
        if mover.x > mv.x2 then mover.x, mover.dir = mv.x2, -1 elseif mover.x < mv.x1 then mover.x, mover.dir = mv.x1, 1 end
    end
    for i, bm in ipairs(B.bumpers) do
        if bm.sway then Lb.bumps[i].x = bm.x + bm.sway * math.sin(clock * 2 * math.pi / bm.period + i) end
    end
    if B.spinner then spinA = (spinA + B.spinner.speed * dt) % (2 * math.pi) end

    if caught then return end
    ball.vy = ball.vy - GRAVITY * dt
    ball.x, ball.y = ball.x + ball.vx * dt, ball.y + ball.vy * dt

    for _, w in ipairs(Lb.walls) do HitSegment(w[1], w[2], w[3], w[4], 1, 0.45) end
    -- the one-way gate: once the ball is out of the launch lane it cannot roll back in
    if not ball.out and ball.x < LANE_X - 8 then ball.out = true end
    if ball.out then local g = C.gate; HitSegment(g[1], g[2], g[3], g[4], 1, 0.4) end

    for i, kk in ipairs(C.kickers) do
        local hit, force = HitSegment(kk[1], kk[2], kk[3], kk[4], 1, 0.4)
        if hit and force and force > 40 and not flashes["sl" .. i] then
            local dx, dy = kk[3] - kk[1], kk[4] - kk[2]
            local len = math.sqrt(dx * dx + dy * dy)
            local nx, ny = -dy / len, dx / len
            if (ball.x - kk[1]) * nx + (ball.y - kk[2]) * ny < 0 then nx, ny = -nx, -ny end
            ball.vx, ball.vy = ball.vx + nx * 286, ball.vy + ny * 286
            Flash("sl" .. i, 0.12); Add(50); A.Sound("pick")
        end
    end
    for _, f in ipairs(FL) do
        local tx, ty = f.px + math.cos(f.a) * FLIP_LEN, f.py + math.sin(f.a) * FLIP_LEN
        HitSegment(f.px, f.py, tx, ty, FLIP_THICK, 0.25, nil,
            function(_, cy) return -f.w * (cy - f.py) end,
            function(cx) return f.w * (cx - f.px) end)
    end
    for i, bm in ipairs(B.bumpers) do
        local b = Lb.bumps[i]
        local hit, nx, ny, vn = HitCircle(b.x, b.y, bm.r)
        if hit then
            local out = math.max(board == 3 and 470 or 430, -vn * 0.6)
            ball.vx, ball.vy = ball.vx - vn * nx + nx * out, ball.vy - vn * ny + ny * out
            Add(100); Flash("bump" .. i, 0.18); A.Sound("pick")
        end
    end
    for _, p in ipairs(B.pegs) do
        local hit, nx, ny, vn = HitCircle(p[1], p[2], p[3])
        if hit and vn < 0 then ball.vx, ball.vy = ball.vx - 1.6 * vn * nx, ball.vy - 1.6 * vn * ny end
    end
    -- the spinning weapon
    if B.spinner then
        local sp = B.spinner
        local ca, sa = math.cos(spinA), math.sin(spinA)
        local hl = sp.len / 2
        local w = sp.speed
        local hit, force = HitSegment(sp.x - ca * hl, sp.y - sa * hl, sp.x + ca * hl, sp.y + sa * hl, sp.thick, 0.5, nil,
            function(_, cy) return -w * (cy - sp.y) end,
            function(cx) return w * (cx - sp.x) end)
        if hit and force and force > 40 and not flashes.spin then
            Flash("spin", 0.25); Add(250); A.Sound("pick")
            if T.spinner then Say(T.spinner, 0.8) end
        end
    end
    -- the boss
    local hit, force = HitBox(BOSS.x1, BOSS.y1, BOSS.x2, BOSS.y2, 0.7, 132)
    if hit and force > 60 and not flashes.boss then
        hp = hp - 1
        Flash("boss", 0.35); A.Sound("boom"); Add(1000)
        if hp <= 0 then
            downs = downs + 1
            Add(25000)
            Say(T.fall .. "\n+" .. 25000 * mult, 3)
            A.Sound("life")
            hpMax = hpMax + 2
            hp, hpShown = hpMax, hpMax
        end
    end
    -- the flying enemy
    local mx, my = MoverPos()
    local mh, mf = HitBox(mx - mv.w / 2, my - mv.h / 2, mx + mv.w / 2, my + mv.h / 2, 0.6, 66)
    if mh and mf > 50 and not flashes.mover then
        Flash("mover", 0.4); Add(1500); A.Sound("boom")
        Say(T.mover .. " +" .. 1500 * mult, 1.2)
    end
    -- the catcher
    local c = B.catcher
    if catchCool <= 0 then
        local dx, dy = ball.x - c.x, ball.y - c.y
        if dx * dx + dy * dy < c.r * c.r then
            caught = 1.2
            ball.x, ball.y, ball.vx, ball.vy = c.x, c.y, 0, 0
            Flash("catch", 1.4); Add(3000); A.Sound("eat")
            Say(T.catcher .. "\n+" .. 3000 * mult, 1.5)
            return
        end
    end
    -- lava geysers push the ball up while they erupt
    for i, g in ipairs(B.geysers) do
        if ((clock + g.phase) % g.period) < g.on and math.abs(ball.x - g.x) < 13 and ball.y > g.y - 6 and ball.y < g.y + g.h then
            ball.vy = ball.vy + 2600 * dt
            ball.vx = ball.vx * (1 - 2 * dt)
            if not flashes["gy" .. i] then Flash("gy" .. i, 0.7); Add(200); if T.geyser then Say(T.geyser, 0.8) end end
        end
    end
    -- drop targets
    for _, side in ipairs({ "left", "right" }) do
        local tg, up = B[side], (side == "left") and lefts or rights
        for i, ty in ipairs(tg.ys) do
            if up[i] and HitSegment(tg.x, ty - 8, tg.x, ty + 8, 3, 0.5) then
                up[i] = false
                Add(500); A.Sound("eat")
                if not (up[1] or up[2] or up[3]) then
                    if side == "left" then
                        Add(5000)
                        mult = math.min(6, mult + 1)
                        Say(("%s\nMultiplier x%d"):format(T.left, mult), 2.5)
                        lefts = { true, true, true }
                    else
                        Add(10000)
                        if not saveReady then saveReady = true; Say(T.right .. "\nSpirit Healer ready", 2.5)
                        else Say(T.right .. "\n+" .. 10000 * mult, 2) end
                        rights = { true, true, true }
                    end
                    A.Sound("life")
                end
            end
        end
    end
    -- L-O-K lanes
    if ball.y > C.laneY - 9 and ball.y < C.laneY + 9 then
        for i, x in ipairs(C.lanes) do
            if math.abs(ball.x - x) < 13 and not lanes[i] then
                lanes[i] = true
                Add(250); A.Sound("eat")
                if lanes[1] and lanes[2] and lanes[3] then
                    mult = math.min(6, mult + 1)
                    Add(2000)
                    Say(("LOK'TAR OGAR!\nMultiplier x%d"):format(mult), 2.5)
                    A.Sound("life")
                    lanes = { false, false, false }
                end
            end
        end
    end
    local sp = math.sqrt(ball.vx ^ 2 + ball.vy ^ 2)
    if sp > MAX_SPEED then ball.vx, ball.vy = ball.vx * MAX_SPEED / sp, ball.vy * MAX_SPEED / sp end
end

local function InLane() return ball.x > LANE_X and ball.y < 66 end

local function LevelUp()
    level = level + 1
    nextAt = LEVEL_AT[level] or (nextAt + 300000)
    local n = ((level - 1) % #BOARDS) + 1
    SetBoard(n)
    balls = math.min(5, balls + 1)
    saveReady = false
    NewBall()
    local intro = BOARDS[n].intro
    if level > #BOARDS and n == 1 then intro = "HEROIC!\nARTHAS RETURNS" end
    Say(intro .. "\n+1 ball", 3.5)
    A.Sound("life")
end

function G.Update(dt)
    clock = clock + dt
    local pulling = A.Held("SPACE") or A.Held("DOWN")
    if InLane() then
        if pulling then charge = math.min(1, charge + dt * 1.2) end
        if launchHeld and not pulling and charge > 0 then
            ball.vy = 715 + 572 * charge
            charge = 0
            if not ball.launched and not ball.fromSave then saveLeft = SAVE_TIME end
            ball.launched = true
            A.Sound("shoot")
        end
    else
        charge = 0
    end
    launchHeld = pulling

    local h = dt / STEPS
    for _ = 1, STEPS do Step(h) end

    if caught then
        caught = caught - dt
        if caught <= 0 then
            caught = nil
            catchCool = 1
            local c = D.boards[board].catcher
            if c.exit then ball.x, ball.y = c.exit[1], c.exit[2]; Flash("exit", 0.5) end
            ball.vx, ball.vy = c.out[1], c.out[2]
            A.Sound("shoot")
        end
    end
    if catchCool > 0 then catchCool = catchCool - dt end

    if not caught and not InLane() and math.abs(ball.vx) + math.abs(ball.vy) < 8 then
        stuck = stuck + dt
        if stuck > 2.5 then ball.vx, ball.vy, stuck = (math.random() - 0.5) * 220, 275, 0 end
    else
        stuck = 0
    end

    for key, t in pairs(flashes) do flashes[key] = t - dt; if flashes[key] <= 0 then flashes[key] = nil end end
    if msgLeft > 0 then msgLeft = msgLeft - dt end
    if saveLeft > 0 and not InLane() then saveLeft = saveLeft - dt end
    if hpShown > hp then hpShown = math.max(hp, hpShown - dt * 4) end

    if score >= nextAt then LevelUp() end

    if ball.y < -12 then
        if saveLeft > 0 then
            Say("The Spirit Healer\nsends you back!", 2); A.Sound("life"); NewBall(true)
        elseif saveReady then
            saveReady = false
            Say("The Spirit Healer\nsends you back!", 2); A.Sound("life"); NewBall(true)
        else
            balls = balls - 1
            if balls <= 0 then
                G.Draw(dt)
                return A.GameOver(score, ("Reached %s (level %d). Bosses felled: %d. Lok'tar!"):format(BOARDS[board].boss, level, downs))
            end
            Say(("Ball lost. %d left"):format(balls), 2)
            NewBall()
            mult = 1
        end
    end
    G.Draw(dt)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------
local function Show(f, on) if on then f:Show() else f:Hide() end end

function G.Draw(dt)
    local B, T, Lb = D.boards[board], BOARDS[board], boards[board].L
    for i = 1, 3 do
        Show(Lb.laneLamps[i], lanes[i])
        Show(Lb.left[i], lefts[i])
        Show(Lb.right[i], rights[i])
    end
    for i = 1, 5 do Show(Lb.multLamps[i], mult >= i + 1) end
    for i, b in ipairs(Lb.bumps) do
        local on = flashes["bump" .. i] ~= nil
        if b.body then Put(b.body, b.x, b.y); Put(b.lit, b.x, b.y); Put(b.halo, b.x, b.y); Put(b.flash, b.x, b.y) end
        Show(b.lit, on); Show(b.flash, on)
    end
    for i = 1, 2 do Show(Lb.sling[i], flashes["sl" .. i] ~= nil) end
    Show(Lb.hit, flashes.boss ~= nil); Show(Lb.hitGlow, flashes.boss ~= nil)
    Show(Lb.catchFlash, flashes.catch ~= nil)
    if Lb.exitFlash then Show(Lb.exitFlash, flashes.exit ~= nil) end
    local pulse = 0.65 + 0.35 * math.sin(clock * 3)
    for _, e in ipairs(Lb.eyes) do e:SetAlpha(pulse) end
    Lb.aura:SetAlpha(0.6 + 0.4 * math.sin(clock * 1.3))
    Lb.catchGlow:SetAlpha(0.5 + 0.5 * math.sin(clock * 2.2))
    for _, fire in ipairs(Lb.fires) do
        if math.random() < 0.15 then local a = math.random() < 0.5; Show(fire.f1, a); Show(fire.f2, not a) end
        fire.glow:SetAlpha(0.7 + math.random() * 0.3)
    end
    -- the flying enemy, flapping
    local mx, my = MoverPos()
    Frame(Lb.mover, (math.floor(clock * 6) % 2 == 0) and "mover1" or "mover2")
    Put(Lb.mover, mx, my); Put(Lb.moverGlow, mx, my)
    Lb.mover:SetAlpha(flashes.mover and (math.floor(clock * 20) % 2 == 0 and 0.3 or 1) or 1)
    -- the spinner
    if Lb.spin then
        local n = B.spin.frames
        Frame(Lb.spin, "spin" .. (math.floor(spinA / (2 * math.pi) * n + 0.5) % n + 1))
        Lb.spinGlow:SetAlpha(flashes.spin and 1 or 0.5)
    end
    for i, g in ipairs(B.geysers) do
        local on = ((clock + g.phase) % g.period) < g.on
        local gy = Lb.geysers[i]
        local f = math.floor(clock * 10) % 2 == 0
        Show(gy.s1, on and f); Show(gy.s2, on and not f); Show(gy.glow, on)
    end
    -- sword flippers: pick the pre-drawn frame nearest the flipper's angle
    local nf = D.shared.swordFrames
    for i, f in ipairs(FL) do
        local a = (f.side == 1) and f.a or (math.pi - f.a)
        local k = math.floor((a - REST) / (LIFT - REST) * (nf - 1) + 0.5) + 1
        k = math.max(1, math.min(nf, k))
        Frame(S.swords[i], "sword" .. k, f.side == -1)
        local swinging = f.w * f.side > 1
        Show(S.swordFlash[i], swinging)
        if swinging then Put(S.swordFlash[i], f.px + math.cos(f.a) * 32, f.py + math.sin(f.a) * 32) end
    end
    S.plunger:ClearAllPoints()
    S.plunger:SetPoint("TOP", field, "BOTTOMLEFT", PLUNGE_X, 18 - charge * 12)
    table.insert(trail, 1, { ball.x, ball.y })
    while #trail > 6 do table.remove(trail) end
    for k, t in ipairs(S.trail) do
        local p = trail[k + 1]
        if p then Put(t, p[1], p[2]); t:Show() else t:Hide() end
    end
    Put(S.ballGlow, ball.x, ball.y)
    Put(S.ball, ball.x, ball.y)
    if saveLeft > 0 or saveReady then S.ballGlow:SetVertexColor(0.5, 1, 0.6, 0.3 + 0.3 * pulse) else S.ballGlow:SetVertexColor(0.7, 0.9, 1, 0.35) end

    -- the health bar: green drains away to red, like a unit frame
    A.BeginDraw()
    local BW, BH, by = 100, 10, BOSS.y1 - 11
    A.Box(MID, by, BW + 6, BH + 6, 0.62, 0.42, 0.10, 1)
    A.Box(MID, by, BW + 2, BH + 2, 0.05, 0.04, 0.04, 1)
    A.Box(MID, by, BW, BH, 0.55, 0.05, 0.04, 1)
    A.Box(MID, by + 3, BW, 2, 0.80, 0.20, 0.15, 1)
    local gw = math.max(0, math.floor(BW * hpShown / hpMax + 0.5))
    if gw > 0 then
        local gx = MID - BW / 2 + gw / 2
        A.Box(gx, by, gw, BH, 0.10, 0.75, 0.10, 1)
        A.Box(gx, by + 3, gw, 2, 0.45, 1.00, 0.40, 1)
        A.Box(gx, by - 4, gw, 2, 0.05, 0.45, 0.05, 1)
    end
    A.EndDraw()
    A.SetInfo(("Lv %d %s  Score %d  x%d  Balls %d"):format(level, T.boss, score, mult, balls))
    if G.msgText then G.msgText:SetText((msgLeft > 0 and msg) or "") end
end

-- for the tests
function G._State() return ball, score, mult, balls, hp, lanes, lefts, FL, rights, mover end
function G._Caught() return caught end
function G._Level() return level, board, nextAt, hpMax end
function G._AddScore(n) score = score + n end
function G._Spin() return spinA end
function G.Layout()
    local B = D.boards[board or 1]
    local bumps = {}
    for i, bm in ipairs(B.bumpers) do
        local live = boards[board or 1] and boards[board or 1].L.bumps[i]
        bumps[i] = { x = live and live.x or bm.x, y = bm.y, r = bm.r }
    end
    return { BUMPERS = bumps, LANES = C.lanes, LANE_Y = C.laneY, BOSS = BOSS, MOVER = B.mover, CATCH = B.catcher,
        LEFT = B.left, RIGHT = B.right, FLIPPERS = FL, KICKERS = C.kickers, LANE_X = LANE_X, W = W, H = H, MID = MID,
        SPINNER = B.spinner, GEYSERS = B.geysers, GATE = C.gate, MoverPos = MoverPos }
end

A.Register(G)
