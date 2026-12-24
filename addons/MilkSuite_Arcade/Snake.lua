-- MilkArcade: Murloc Munch (a snake-style game).
-- Steer a hungry murloc around the pond; every fish makes the line of murlocs
-- behind it longer and the game a little faster. Don't bite your own tail.
local _, A = ...
A = A or _G.MilkSuite_Arcade

local CELLS = 20
local SIZE = A.FIELD / CELLS          -- 16 px
local START_STEP, MIN_STEP = 0.15, 0.06

local G = { id = "munch", title = "Murloc Munch", icon = "Interface\\Icons\\INV_Misc_Fish_02",
    blurb = "Eat fish, grow a longer line of murlocs, don't bite your own tail.",
    keys = { UP = true, DOWN = true, LEFT = true, RIGHT = true } }
A.Munch = G

local body, dir, queue, food, bonus, step, timer, score, eaten
local DIRS = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
local OPP = { UP = "DOWN", DOWN = "UP", LEFT = "RIGHT", RIGHT = "LEFT" }

local function Taken(x, y)
    for _, c in ipairs(body) do if c[1] == x and c[2] == y then return true end end
    return false
end

local function FreeCell()
    for _ = 1, 400 do
        local x, y = math.random(0, CELLS - 1), math.random(0, CELLS - 1)
        if not Taken(x, y) and not (food and food[1] == x and food[2] == y) then return { x, y } end
    end
end

function G.Start()
    body = { { 10, 10 }, { 9, 10 }, { 8, 10 } }
    dir, queue = "RIGHT", {}
    food, bonus = nil, nil
    food = FreeCell()
    step, timer, score, eaten = START_STEP, 0, 0, 0
    G.Draw()
end

function G.Stop() end

-- turns are queued so two quick presses between steps both count
function G.Key(key)
    if not DIRS[key] then return end
    local last = queue[#queue] or dir
    if key == last or key == OPP[last] or #queue >= 2 then return end
    queue[#queue + 1] = key
end

local function Step()
    if #queue > 0 then dir = table.remove(queue, 1) end
    local d = DIRS[dir]
    local hx, hy = body[1][1] + d[1], body[1][2] + d[2]
    if A.db.settings.wrap then
        hx, hy = hx % CELLS, hy % CELLS
    elseif hx < 0 or hy < 0 or hx >= CELLS or hy >= CELLS then
        return A.GameOver(score, ("You bonked the pond's edge after %d fish."):format(eaten))
    end
    -- the tail moves away this step, so running into the very end of it is fine
    local grows = food and food[1] == hx and food[2] == hy
    local bonusHit = bonus and bonus[1] == hx and bonus[2] == hy
    for i = 1, #body - ((grows or bonusHit) and 0 or 1) do
        if body[i][1] == hx and body[i][2] == hy then
            return A.GameOver(score, ("You bit your own tail after %d fish."):format(eaten))
        end
    end
    table.insert(body, 1, { hx, hy })
    if grows then
        eaten = eaten + 1
        score = score + 10
        step = math.max(MIN_STEP, step * 0.96)
        food = FreeCell()
        A.Sound("eat")
        -- now and then a golden fish shows up for a few seconds
        if not bonus and eaten % 5 == 0 then
            bonus = FreeCell()
            if bonus then bonus.left = 6 end
        end
        if not food then return A.GameOver(score + 500, "You filled the whole pond!") end
    elseif bonusHit then
        score = score + 50
        bonus = nil
        A.Sound("life")
    else
        table.remove(body)
    end
end

function G.Update(dt)
    timer = timer + dt
    if bonus then
        bonus.left = bonus.left - dt
        if bonus.left <= 0 then bonus = nil end
    end
    while timer >= step do
        timer = timer - step
        Step()
        if not body or A.State() ~= "play" then return end
    end
    G.Draw()
end

local function Center(c) return c[1] * SIZE + SIZE / 2, c[2] * SIZE + SIZE / 2 end

function G.Draw()
    A.BeginDraw()
    -- pond edge
    if not A.db.settings.wrap then
        local F = A.FIELD
        A.Box(F / 2, 1, F, 2, 0.2, 0.5, 0.8, 0.8)
        A.Box(F / 2, F - 1, F, 2, 0.2, 0.5, 0.8, 0.8)
        A.Box(1, F / 2, 2, F, 0.2, 0.5, 0.8, 0.8)
        A.Box(F - 1, F / 2, 2, F, 0.2, 0.5, 0.8, 0.8)
    end
    if food then
        local x, y = Center(food)
        A.Box(x, y, SIZE - 1, SIZE - 1, 1, 1, 1, 1, 0, "Interface\\Icons\\INV_Misc_Fish_02")
    end
    if bonus then
        local x, y = Center(bonus)
        local blink = bonus.left > 2 or math.floor(bonus.left * 6) % 2 == 0
        if blink then A.Box(x, y, SIZE + 2, SIZE + 2, 1, 0.85, 0.2, 1, 0, "Interface\\Icons\\INV_Misc_Fish_31") end
    end
    for i = #body, 2, -1 do
        local x, y = Center(body[i])
        local shade = 0.55 + 0.35 * ((i % 2 == 0) and 1 or 0)
        A.Box(x, y, SIZE - 2, SIZE - 2, 0.15 * shade, 0.75 * shade, 0.35 * shade, 1)
    end
    local hx, hy = Center(body[1])
    A.Box(hx, hy, SIZE + 2, SIZE + 2, 1, 1, 1, 1, 0, "Interface\\Icons\\INV_Misc_Head_Murloc_01")
    A.EndDraw()
    A.SetInfo(("Score %d   Best %d"):format(score, A.Best(G.id)))
end

-- for tests
function G._State() return body, dir, food, score, step end

A.Register(G)
