-- MilkArcade: Murloc Massacre (a silly first person shooter).
-- Pick a class: each has its own gun and three abilities. Clear every murloc from
-- each level, reach the portal in time, choose an upgrade, and beat the frost king
-- at the end. That unlocks a secret mode for good: rounds of undead murlocs.
-- The 3D view is the old trick: one ray per thin strip of screen, and a wall
-- texture stretched to match how far that ray got.
local _, A = ...
A = A or _G.MilkSuite_Arcade

local floor, abs, min, max, sin, cos, sqrt, random, atan = math.floor, math.abs, math.min, math.max, math.sin, math.cos, math.sqrt, math.random, math.atan
local PI, ceil = math.pi, math.ceil
local MEDIA = "Interface\\AddOns\\MilkSuite_Arcade\\Media\\Murloc\\"

local W, VIEW_H, HUD_H = 480, 300, 46
local H = VIEW_H + HUD_H
local COLS, COL_W = 120, 4        -- twice as many, half as wide, on high graphics
local SCALE = 333                -- how wide something 1 cell wide looks from 1 cell away
local WALL = 0.9                 -- wall height, in cells
local HORIZON = HUD_H + VIEW_H / 2

local MOVE, BACK, STRAFE = 2.7, 1.9, 2.3     -- cells per second
local TURN_SLOW, TURN_FAST = 1.1, 3.0        -- turning starts slow, so you can aim
local RADIUS = 0.24
local MAGIC_RATE, MAGIC_DMG = 0.4, 2         -- out of bullets: bare hands and a bit of magic

local G = { id = "murloc", title = "Murloc Massacre", icon = MEDIA .. "icon.tga",
    blurb = "Pick a class and clear out the murlocs.",
    width = W, height = H, board = { "undead", "Night of the Undead" },
    keys = { UP = true, DOWN = true, LEFT = true, RIGHT = true, Q = true, E = true, SPACE = true, R = true, M = true, G = true,
        ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true, ["5"] = true, ["6"] = true, F = true, ["-"] = true, ["="] = true, ["["] = true, ["]"] = true } }
A.Murloc = G

------------------------------------------------------------------------
-- Pictures: where each one sits in the sheets
------------------------------------------------------------------------
local SPRITES, NAGA, WALLS, HEROES, THINGS = MEDIA .. "sprites.tga", MEDIA .. "naga.tga", MEDIA .. "walls.tga", MEDIA .. "heroes.tga", MEDIA .. "things.tga"
local function Cell(col, row) return { SPRITES, col / 8, (col + 1) / 8, row / 4, (row + 1) / 4 } end
local PIC = { ammo = Cell(5, 0), potion = Cell(6, 0), bolt1 = Cell(7, 0), bolt2 = Cell(5, 1), portal1 = Cell(6, 1), portal2 = Cell(7, 1),
    splat = Cell(5, 2), puff = Cell(6, 2), flash = Cell(7, 2), magic = Cell(0, 3) }
for i, name in ipairs({ "pet1", "pet2", "pet3", "trap", "fireball", "lust", "berserk", "knife" }) do PIC[name] = { THINGS, (i - 1) / 8, i / 8, 0, 1 } end
local WALLS3 = MEDIA .. "walls3.tga"
for i, name in ipairs({ "fire1", "fire2", "geyser", "thorn1", "thorn2", "roots", "ice1", "ice2", "icicles", "pool", "warn", "shadow", "spark", "glow", "ember", "crystal",
    "torch", "mushroom", "spire", "bush", "icespire", "bones", "icebones", "chest", "machine", "max", "x2", "ko", "insta", "lock", "vendor" }) do
    i = i - 1
    PIC[name] = { MEDIA .. "bits.tga", i % 8 / 8, (i % 8 + 1) / 8, floor(i / 8) / 4, floor(i / 8) / 4 + 0.25 }
end
function PIC.Beast(row)
    local r = {}
    for i = 1, 5 do local n = row * 5 + i - 1; r[i] = { MEDIA .. "beasts.tga", n % 8 / 8, (n % 8 + 1) / 8, floor(n / 8) / 4, floor(n / 8) / 4 + 0.25 } end
    return r
end
function PIC.Fighter(row)
    local r = {}
    for i = 1, 5 do local n = row * 5 + i - 1; r[i] = { MEDIA .. "beasts2.tga", n % 8 / 8, (n % 8 + 1) / 8, floor(n / 8) / 2, floor(n / 8) / 2 + 0.5 } end
    return r
end
function PIC.Lord()
    local q = {}
    for i = 1, 4 do q[i] = { MEDIA .. "lord.tga", (i - 1) / 4, i / 4, 0, 1 } end
    return { q[1], q[2], q[3], q[2], q[4] }
end
function PIC.Boss(row)
    local q = {}
    for i = 1, 4 do q[i] = { MEDIA .. "bosses.tga", (i - 1) / 4, i / 4, row / 2, row / 2 + 0.5 } end
    return { q[1], q[2], q[3], q[2], q[4] }
end
-- the king has eight poses, and each one has a second picture with only the parts that glow
local KINGPIC, KINGLIT = {}, {}
for i = 0, 7 do
    KINGPIC[i + 1] = { MEDIA .. "king.tga", i % 4 / 4, (i % 4 + 1) / 4, floor(i / 4) / 2, floor(i / 4) / 2 + 0.5 }
    KINGLIT[i + 1] = { MEDIA .. "kingglow.tga", KINGPIC[i + 1][2], KINGPIC[i + 1][3], KINGPIC[i + 1][4], KINGPIC[i + 1][5] }
end
PIC.arrow, PIC.light = Cell(4, 3), Cell(5, 3)
local function Hero(i) return { HEROES, i % 8 / 8, (i % 8 + 1) / 8, floor(i / 8) / 2, floor(i / 8) / 2 + 0.5 } end
local function Row(row) return { Cell(0, row), Cell(1, row), Cell(2, row), Cell(3, row), Cell(4, row) } end
local QUEEN = {}
for i = 1, 4 do QUEEN[i] = { NAGA, (i - 1) / 4, i / 4, 0, 1 } end
QUEEN = { QUEEN[1], QUEEN[2], QUEEN[3], QUEEN[2], QUEEN[4] }   -- same order as the murlocs: step, step, attack, hurt, dead

------------------------------------------------------------------------
-- Who lives here
------------------------------------------------------------------------
local KIND = {
    grunt  = { pics = Row(0), size = 0.62, wide = 0.24, hp = 3, speed = 1.75, dmg = 7, pts = 100 },
    caster = { pics = Row(1), size = 0.64, wide = 0.24, hp = 4, speed = 1.15, dmg = 6, pts = 200, bolt = 9, every = 2.4 },
    brute  = { pics = Row(2), size = 0.84, wide = 0.33, hp = 10, speed = 1.0, dmg = 16, pts = 400 },
    -- the caves
    trogg   = { pics = PIC.Beast(0), size = 0.7, wide = 0.27, hp = 6, speed = 1.7, dmg = 9, pts = 150 },
    emberer = { pics = PIC.Beast(0), size = 0.74, wide = 0.27, hp = 6, speed = 1.2, dmg = 8, pts = 250, bolt = 10, every = 2.2, tint = { 1, 0.72, 0.5 }, shot = "fire", lit = { 1, 0.45, 0.1 } },
    quill   = { pics = PIC.Beast(1), size = 0.74, wide = 0.28, hp = 8, speed = 1.9, dmg = 10, pts = 200 },
    thorner = { pics = PIC.Beast(1), size = 0.74, wide = 0.28, hp = 7, speed = 1.3, dmg = 8, pts = 300, bolt = 11, every = 2.1, tint = { 0.7, 1, 0.6 }, shot = "thorn", lit = { 0.4, 0.9, 0.2 } },
    ghoul   = { pics = PIC.Beast(2), size = 0.7, wide = 0.25, hp = 6, speed = 2.1, dmg = 10, pts = 250 },
    -- the secret mode
    undead  = { pics = PIC.Beast(3), size = 0.64, wide = 0.25, hp = 5, speed = 1.3, dmg = 11, pts = 60 },
    witch   = { pics = PIC.Beast(3), size = 0.7, wide = 0.25, hp = 5, speed = 1.0, dmg = 9, pts = 100, bolt = 10, every = 2.6, tint = { 0.6, 0.85, 1 }, shot = "ice", lit = { 0.2, 0.6, 1 } },
    bones   = { pics = PIC.Fighter(0), size = 0.72, wide = 0.25, hp = 7, speed = 1.8, dmg = 12, pts = 90 },
    crusher = { pics = PIC.Fighter(1), size = 0.98, wide = 0.34, hp = 18, speed = 1.0, dmg = 22, pts = 200 },
    -- bosses. moves: fan of bolts, ring of bolts, things bursting out of the ground under you, a line of them, a charge
    gulp    = { pics = Row(2), size = 1.15, wide = 0.4, hp = 60, speed = 1.3, dmg = 15, pts = 1500, every = 2.6, boss = true, tint = { 1, 0.85, 0.45 }, moves = { "rush" }, name = "Old Gulpjaw", song = 53225, down = "Old Gulpjaw is chowder!" },
    tide    = { pics = Row(1), size = 1.1, wide = 0.38, hp = 80, speed = 0.95, dmg = 12, pts = 2000, bolt = 8, every = 2.0, boss = true, tint = { 0.7, 1, 1 }, moves = { "fan", "burst" }, burst = "icicles", name = "Tidecaller Mrrgl", song = 53226, down = "The tidecaller is out of breath!" },
    queen   = { pics = QUEEN, size = 1.25, wide = 0.42, hp = 165, speed = 0.9, dmg = 15, pts = 5000, bolt = 9, every = 2.0, boss = true, moves = { "fan" }, help = { "grunt", "grunt", "grunt", "caster" }, cry = "Mrglglgl! Help is coming!", name = "The Naga Queen", song = 53227, down = "The Naga Queen is sushi!" },
    cinder  = { pics = PIC.Boss(0), size = 1.35, wide = 0.45, hp = 190, speed = 1.0, dmg = 16, pts = 6000, bolt = 10, every = 1.9, boss = true, moves = { "burst", "fan", "ring" }, shot = "fire", burst = "geyser", help = { "trogg", "trogg", "emberer" }, cry = "Rise, little embers!", name = "Cinderhide", song = 53228, down = "Cinderhide has gone out!", lit = { 1, 0.45, 0.1 } },
    -- no bolts at all: it walks up to you and swings. slam: fire bursts out all round it
    forge   = { pics = PIC.Lord(), size = 1.85, wide = 0.48, hp = 260, speed = 1.45, dmg = 24, pts = 9000, every = 2.6, boss = true, arm = 1.9, moves = { "slam", "rush" }, burst = "geyser", name = "Vulkarr the Forgelord", song = 53228, down = "Vulkarr's fire is out!", lit = { 1, 0.4, 0.08 } },
    gristle = { pics = PIC.Boss(1), size = 1.4, wide = 0.45, hp = 225, speed = 1.2, dmg = 18, pts = 7000, bolt = 11, every = 1.9, boss = true, moves = { "rush", "line", "rush", "fan" }, shot = "thorn", burst = "roots", help = { "quill", "quill", "thorner" }, cry = "Get 'em, boys!", name = "Chief Gristletusk", song = 53229, down = "Chief Gristletusk is bacon!" },
    king    = { pics = KINGPIC, size = 1.95, wide = 0.5, hp = 390, speed = 1.05, dmg = 18, pts = 15000, bolt = 11, every = 1.9, boss = true, king = true, moves = { "line", "fan", "burst", "line", "ring" }, shot = "ice", burst = "icicles", help = { "ghoul", "ghoul", "ghoul", "ghoul" }, cry = "Rise from the ice!", name = "The Frost King", song = 53230, down = "The Frost King has fallen!", lit = { 0.2, 0.65, 1 } },
}

do
    local murloc = { wake = { 555997, 555992, 556006, 555998, 556000 }, hit = { 556003, 556004, 556005 }, hurt = { 555999, 555996, 555994, 556007 }, die = { 555995, 556007 } }
    local quill = { wake = { 558710, 558712 }, hit = { 558709, 558714, 558716, 558717 }, hurt = { 558719, 558718, 558715 }, die = { 558711, 558713 } }
    local all = {
        grunt = murloc, caster = murloc, brute = murloc, gulp = murloc, tide = murloc,
        queen = { wake = { 556122, 556126 }, hit = { 556125, 556129, 556127 }, hurt = { 556128, 556123, 556131 }, die = { 556130 } },
        trogg = { wake = { 553311, 553314 }, hit = { 553319, 553316, 553322 }, hurt = { 553313, 553317, 553321 }, die = { 553318, 553315 } },
        emberer = { wake = { 548071 }, hit = { 548068, 548070, 548074 }, hurt = { 548072, 548075, 548073 }, die = { 548066 } },
        cinder = { wake = { 544940 }, hit = { 544943, 544938, 544942 }, hurt = { 544937, 544946, 544947 }, die = { 544939 } },
        quill = quill, thorner = quill, gristle = quill,
        bones = { wake = { 560647, 560650 }, hit = { 560651, 560650, 560648 }, hurt = { 560653, 560654, 560649 }, die = { 560655, 560652 } },
        crusher = { wake = { 565186 }, hit = { 565178, 565179, 565185, 565176 }, hurt = { 565184 }, die = { 565177 } },
        forge = { wake = { 548071 }, hit = { 558776, 558774, 558786, 558789 }, hurt = { 548072, 548075, 548073 }, die = { 558802 } },
        ghoul = { wake = { 549809, 549803, 549808 }, hit = { 549810, 549801, 549793, 549807, 549794 }, hurt = { 549800, 549804, 549795 }, die = { 549806 } },
        undead = { wake = { 565183, 565186 }, hit = { 565178, 565179, 565185, 565176 }, hurt = { 565182, 565187, 565181, 565180 }, die = { 565177, 565184 } },
        witch = { wake = { 560663, 560661 }, hit = { 560659, 560658, 560662 }, hurt = { 560656, 560657, 560660 }, die = { 560665, 560664 } },
        king = { wake = { 553978 }, hit = { 553974, 553977, 553982 }, hurt = { 553973, 553976, 553981 }, die = { 553972 } },
    }
    for id, v in pairs(all) do KIND[id].voice = v end
    -- elites: bigger, tougher and worth more, each with a way of its own
    for id, e in pairs({
        stone = { from = "undead", name = "Stonehide", hp = 5, size = 1.5, dmg = 1.5, pace = 0.85, tint = { 0.6, 0.75, 1 } },
        swift = { from = "ghoul", name = "Bloodfang", hp = 2.5, size = 1.25, dmg = 1.2, pace = 1.3, tint = { 1, 0.45, 0.4 } },
        gold  = { from = "undead", name = "Goldbelly", hp = 3.5, size = 1.4, dmg = 1.3, pace = 1, tint = { 1, 0.85, 0.25 } },
        hexer = { from = "witch", name = "Grave Hexer", hp = 3, size = 1.3, dmg = 1.2, pace = 1, tint = { 0.8, 0.5, 1 }, every = 1.5 },
    }) do
        local k = {}
        for a, b in pairs(KIND[e.from]) do k[a] = b end
        k.elite, k.name, k.tint, k.pace, k.every = true, e.name, e.tint, e.pace, e.every or k.every
        k.hp, k.dmg, k.size, k.wide = k.hp * e.hp, floor(k.dmg * e.dmg), k.size * e.size, min(0.36, k.wide * e.size)
        k.pts = k.pts * (id == "gold" and 12 or 5)
        KIND[id] = k
    end
end

-- maps: # wall, X the other wall, P you, g/c/b murlocs, N the queen, A bullets, H potion, O portal, s where the queen's helpers appear
local LEVELS = {
    { name = "Murky Shallows", hard = 1.25, wall = 1, alt = 2, floor = { 0.17, 0.20, 0.13 }, sky = { 0.10, 0.16, 0.20 }, face = 0, map = {
        "################",
        "#P..#.....#...g#",
        "#...#..g..#....#",
        "#...X.....X.A..#",
        "##.####.###..###",
        "#......g.......#",
        "#.A..##..##..g.#",
        "#....#....#....#",
        "###.##.gH.###.##",
        "#....#....#....#",
        "#.g..XX..XX.g..#",
        "#..............#",
        "##.####..####.##",
        "#A....#..#....O#",
        "#..g..#..#..g..#",
        "################" } },
    { name = "Sunken Docks", hard = 1.4, king = "gulp", wall = 2, alt = 1, floor = { 0.20, 0.15, 0.09 }, sky = { 0.12, 0.12, 0.22 }, face = 0, map = {
        "##################",
        "#P.....#....g....#",
        "#......#.........#",
        "#..XX..#..XXXX...#",
        "#..X......X..H.c.#",
        "#..X..g...X......#",
        "#......####..##.##",
        "####...#A....#...#",
        "#..#...#..g..#.c.#",
        "#g.......#.......#",
        "#....#...#..g..A.#",
        "##.###...#####.###",
        "#......g.....#...#",
        "#.XX..XXXX.......#",
        "#.X....c.X..g....#",
        "#.XA.....X.......#",
        "#....g......H.N.O#",
        "##################" } },
    { name = "The Drowned Temple", hard = 1.5, king = "tide", wall = 3, alt = 1, floor = { 0.09, 0.14, 0.19 }, sky = { 0.05, 0.08, 0.16 }, face = 0, map = {
        "####################",
        "#P..#......#.......#",
        "#...#..c...#..b..A.#",
        "#......##..........#",
        "##.##..##..#####.###",
        "#...X......X...#...#",
        "#.g.X..gg..X.c.#.g.#",
        "#...XXX..XXX.......#",
        "#.A......H.....#...#",
        "###.###..###.#####.#",
        "#.....#..#.........#",
        "#..b..#..#..g..g...#",
        "#.....#..#.........#",
        "###.###..####.XX.XX#",
        "#...........c.X...A#",
        "#..g..XX......X..b.#",
        "#.....XX..g........#",
        "#.A......H....X.N.O#",
        "####################" } },
    { name = "The Naga Queen", hard = 1.05, king = "queen", wall = 4, alt = 3, floor = { 0.17, 0.08, 0.14 }, sky = { 0.10, 0.03, 0.12 }, face = 0, boss = true, map = {
        "##################",
        "#s......N.......s#",
        "#................#",
        "#...XX......XX...#",
        "#...XX......XX...#",
        "#................#",
        "#A......H.......A#",
        "#.....X....X.....#",
        "#................#",
        "#.....X....X.....#",
        "#A..............A#",
        "#................#",
        "#...XX......XX...#",
        "#...XX......XX...#",
        "#................#",
        "#s......P.......s#",
        "##################" } },
    -- the caves are not made of squares: each path is a list of { x, y, how wide } that a smooth tunnel is run through
    { name = "Ragefire Chasm", hard = 1.1, wall = 5, alt = 5, floor = { 0.26, 0.10, 0.06 }, sky = { 0.16, 0.05, 0.04 }, fog = 0.022, foes = "Enemies", king = "cinder", wide = 25,
        flood = { "The lava", "THE LAVA!" }, decor = { "ember", "spire", "ember", "torch", "spire", "bones" }, light = { 1, 0.42, 0.1 }, pools = 9, air = { r = 1, g = 0.5, b = 0.15, up = 0.35, size = 0.05 },
        paths = { { { 3, 3, 1.5 }, { 6, 4, 1.2 }, { 8, 7, 1.4 }, { 6, 10, 1.3 }, { 3, 12.5, 1.6 }, { 4, 17, 1.3 }, { 8, 18, 1.6 }, { 11, 14.5, 1.3 }, { 12.5, 10, 1.7 }, { 15.5, 6.5, 1.3 }, { 20, 5, 1.8 }, { 22, 9.5, 1.3 }, { 19, 13, 1.4 }, { 18.5, 19, 3.6 } },
            { { 8, 7, 1.2 }, { 10, 9.5, 1.0 }, { 12.5, 10, 1.3 } }, { { 8, 18, 1.3 }, { 11, 21.5, 1.2 }, { 15, 21, 1.3 }, { 18.5, 19, 2 } } },
        rocks = { { 12.5, 10.5, 0.42 }, { 20.5, 5.5, 0.42 }, { 16.5, 17.5, 0.42 }, { 20.5, 20.5, 0.42 } },
        mobs = { { "trogg", 8, 7 }, { "trogg", 6, 10 }, { "trogg", 3, 12.5 }, { "emberer", 4, 16.5 }, { "trogg", 7.5, 18 }, { "trogg", 8.5, 17.4 }, { "emberer", 11.5, 14 }, { "trogg", 12.5, 9.2 }, { "trogg", 13.5, 9.6 }, { "emberer", 19.4, 5.4 }, { "trogg", 21.4, 6.5 }, { "trogg", 22, 9.5 }, { "trogg", 11, 21.4 }, { "emberer", 14.6, 21 }, { "cinder", 18.5, 20 } },
        items = { { "ammo", 3, 13.5 }, { "ammo", 12.5, 11.4 }, { "potion", 8.5, 18.4 }, { "ammo", 21, 4.2 }, { "potion", 19, 13 }, { "ammo", 12, 21.5 } }, portal = { 20.8, 18 } },
    { name = "Razorthorn Warren", hard = 1.2, wall = 6, alt = 6, floor = { 0.20, 0.15, 0.08 }, sky = { 0.10, 0.11, 0.07 }, fog = 0.026, foes = "Enemies", king = "gristle", wide = 25,
        flood = { "The brambles", "THE BRAMBLES!" }, decor = { "bush", "torch", "bush", "mushroom", "bones", "mushroom" }, light = { 0.9, 0.55, 0.2 }, air = { r = 0.6, g = 1, b = 0.4, up = 0.05, size = 0.035 },
        paths = { { { 3, 21.5, 1.5 }, { 6.5, 20, 1.2 }, { 4.5, 15.5, 1.6 }, { 8, 12, 1.3 }, { 4.5, 8, 1.6 }, { 4, 3.6, 1.5 }, { 8.5, 3, 1.2 }, { 12.5, 5, 1.8 }, { 13, 9.5, 1.2 }, { 11.5, 13.5, 1.5 }, { 12.5, 18, 1.7 }, { 17, 20.5, 1.3 }, { 21.5, 18.5, 1.6 }, { 21, 13.5, 1.2 }, { 19.5, 7, 3.6 } },
            { { 8, 12, 1.1 }, { 9.8, 13.5, 1.0 }, { 11.5, 13.5, 1.2 } }, { { 12.5, 5, 1.3 }, { 16, 4, 1.0 }, { 19.5, 7, 2 } }, { { 12.5, 18, 1.2 }, { 16.5, 16, 1.0 }, { 21.5, 18.5, 1.2 } } },
        rocks = { { 12.5, 5.5, 0.42 }, { 12.5, 18.5, 0.42 }, { 17.5, 8.5, 0.42 }, { 21.5, 8.5, 0.42 } },
        mobs = { { "quill", 6, 19.6 }, { "quill", 4.5, 15 }, { "thorner", 5, 16.4 }, { "quill", 8, 12 }, { "quill", 4.2, 8 }, { "thorner", 5, 7.4 }, { "quill", 4, 3.6 }, { "quill", 11.6, 4.6 }, { "thorner", 13.6, 5.4 }, { "quill", 13, 9.5 }, { "quill", 11.5, 13 }, { "thorner", 12.4, 17.4 }, { "quill", 13.2, 18.8 }, { "quill", 17, 20.4 }, { "thorner", 21.4, 18.4 }, { "quill", 21, 14 }, { "gristle", 19.5, 6 } },
        items = { { "ammo", 4, 16 }, { "potion", 4.6, 9 }, { "ammo", 12.5, 4.5 }, { "potion", 11.6, 14.4 }, { "ammo", 12.6, 19.4 }, { "potion", 21.8, 19.2 }, { "ammo", 21.4, 13 } }, portal = { 21.4, 6 } },
    { name = "The Frozen Hall", hard = 1.15, wall = 7, alt = 8, floor = { 0.16, 0.24, 0.36 }, sky = { 0.05, 0.10, 0.20 }, fog = 0.004, cool = true, tall = 1.75, boss = true, final = true, foes = "Enemies", king = "king", wide = 24,
        decor = { "crystal", "icespire", "crystal", "icebones", "icespire", "crystal" }, light = { 0.25, 0.7, 1 }, air = { r = 0.85, g = 0.95, b = 1, up = -0.45, size = 0.05, n = 26 },
        paths = { { { 12, 22.2, 1.3 }, { 12, 20, 1.3 }, { 12, 17, 2 } }, { { 12, 10.6, 7.6 }, { 12, 10.8, 7.6 } } },
        rocks = { { 8, 7.6, 0.75 }, { 16, 7.6, 0.75 }, { 7, 12.4, 0.75 }, { 17, 12.4, 0.75 }, { 9.4, 15.6, 0.6 }, { 14.6, 15.6, 0.6 } },
        mobs = { { "king", 12, 5.4 } }, spawns = { { 6, 9.8 }, { 18, 9.8 }, { 9, 4.6 }, { 15, 4.6 } },
        items = { { "ammo", 5.6, 10 }, { "ammo", 18.4, 10 }, { "potion", 12, 16.4 }, { "potion", 12, 11 }, { "ammo", 12, 19.6 } } },
}
-- the bad half of the surprise: every boss at once in the frozen hall, nobody else
local RUSH = {}
for k, v in pairs(LEVELS[#LEVELS]) do RUSH[k] = v end
RUSH.name, RUSH.rush, RUSH.boss, RUSH.final, RUSH.hard, RUSH.portal, RUSH.spawns = "BOSS RUSH!", 0.4, nil, nil, 0.75, { 12, 11 }, nil
RUSH.mobs = { { "king", 12, 4.6 }, { "gulp", 7, 9.8 }, { "tide", 17, 9.8 }, { "queen", 9.4, 5.4 }, { "cinder", 14.6, 5.4 }, { "gristle", 12, 8 }, { "forge", 12, 13 } }
-- the secret mode. 1-3 doors to buy, s where they climb out, and what's for sale: j health, r speed of attack, v running, f a second life,
-- u better weapon, ? the chest, w bullets, e your class's gun, k its second weapon (you start with a pistol)
local UNDEAD = { name = "Night of the Undead", hard = 1, wall = 1, alt = 9, floor = { 0.11, 0.14, 0.11 }, sky = { 0.04, 0.07, 0.07 }, fog = 0.04, undead = true, air = { r = 0.5, g = 1, b = 0.6, up = 0.12, size = 0.04 }, map = {
    "########################",
    "#s.....#......#.......s#",
    "#..XX..#..s...#..XX....#",
    "#..X...2......3...X..?.#",
    "#......#......#........#",
    "#.r....##.XX.##....v...#",
    "#......#......#........#",
    "####.###......###..#####",
    "#......#......#........#",
    "#..X...#..P..k#....X...#",
    "#s.X...1......#....X..s#",
    "#......#.e..m.#........#",
    "#....u.##.w..##.f......#",
    "#..XX..#..XX..#....XX..#",
    "#......#......#........#",
    "#s...j.#s....s#.......s#",
    "########################" },
    doors = { ["1"] = 750, ["2"] = 1000, ["3"] = 1250 },
    shop = { j = { "Ogre Ale", "50 more health", 2500, { 1, 0.35, 0.3 } }, r = { "Swift Cider", "attack 25% faster", 2000, { 0.4, 1, 0.5 } }, v = { "Boar Brew", "run faster", 1500, { 1, 0.75, 0.3 } },
        f = { "Phoenix Fizz", "get back up once", 1500, { 0.45, 0.7, 1 } }, u = { "Better weapon", "30% more damage", 2000, { 0.85, 0.5, 1 } }, ["?"] = { "Mystery chest", "who knows?", 950 }, w = { "Bullets", "fill up your gun", 500 },
        e = { "Your gun", "your class's own gun", 1500, { 1, 0.85, 0.3 } }, k = { "Second weapon", "your class's other weapon", 1250, { 0.6, 0.8, 1 } }, m = { "Mogrin the Outfitter", "gear", 0, { 1, 0.75, 0.35 } } } }

------------------------------------------------------------------------
-- State
------------------------------------------------------------------------
local root, view, things, gunFrame, hud, mini        -- frames
local strips, sky, ground = {}, {}, {}
local slots, slotsUsed = {}, 0                       -- sprite pieces, drawn far to near
local grid, gw, gh = {}, 0, 0                        -- the map, one number per cell, 0 = open
local steps, stepsFor = {}, nil                      -- how many cells from you, for finding a way round corners
local zbuf = {}
local lv, level, p, mobs, items, bolts, puffs, portal, spawns, queen
local score, kills, total, clock, msg, msgLeft, hurt, flash, recoil, bob, won, leaving
local phase, class, shots, pet, cards                -- "class", "play" or "upgrade"; your fireballs; the hunter's boar
local lastClass, ui = 1, {}
local opt = { fov = 80, mouse = 5 }                  -- saved: how wide the view is (degrees) and how quick the mouse is (1-10)

------------------------------------------------------------------------
-- Co-op (the desktop app only): friends in the same dungeon. The host's app runs the whole game;
-- each friend's app moves its own hero, sends what they press, and draws what the host sends back.
-- In WoW, and playing alone, none of this runs: team stays nil.
------------------------------------------------------------------------
local team, cur, me, NET            -- everyone playing; whose turn the game is taking right now; your own place; the app's link
local C = { outbox = {}, byId = {}, from = {} }    -- the rest of co-op's helpers, kept in one table
C.PERSONAL = { coin = true, eat = true, pick = true, lose = true, block = true, hurt = true, heal = true }
-- the game was written for one hero, p: in co-op it takes each hero's turn by swapping them in
local function Be(m)
    if cur == m or not m then return end
    if cur then cur.p, cur.class, cur.shots, cur.pet, cur.hurt, cur.flash, cur.recoil, cur.bob = p, class, shots, pet, hurt, flash, recoil, bob end
    cur = m
    p, class, shots, pet, hurt, flash, recoil, bob = m.p, m.class, m.shots, m.pet, m.hurt or 0, m.flash or 0, m.recoil or 0, m.bob or 0
end
function C.Hosting() return team and NET and NET.host end
local function Remote() return cur and cur.remote end
-- something for one friend to hear or read (or, with no one named, for every friend)
function C.Tell(m, ...)
    if not C.Hosting() then return end
    local e = { ... }
    if m then
        if m.remote and C.outbox[m.id] then local box = C.outbox[m.id]; box[#box + 1] = e end
    else for _, o in ipairs(team) do if o.remote and C.outbox[o.id] then local box = C.outbox[o.id]; box[#box + 1] = e end end end
end
-- a sound: in co-op everyone hears it, except the small ones that are only about you
function C.Out(kind, what)
    if not C.Hosting() then return true end
    if C.PERSONAL[what] and Remote() then C.Tell(cur, kind, what) return false end
    C.Tell(nil, kind, what)
    return true
end
local function Sound(what) if C.Out("s", what) then A.Sound(what) end end
function C.GameSound(id)
    if not A.GameSound then return false end
    C.Tell(nil, "g", id)
    return A.GameSound(id)
end
local function Say(text, secs)
    if C.Hosting() and Remote() then C.Tell(cur, "say", text, secs or 2) return end
    msg, msgLeft = text, secs or 2
end
local function SayAll(text, secs) msg, msgLeft = text, secs or 2; C.Tell(nil, "say", text, secs or 2) end      -- news for the whole team
local function Noise(name) if A.SoundFile and C.Out("n", name) then A.SoundFile(MEDIA .. name .. ".mp3") end end
-- keys: yours, or in co-op the ones the friend whose turn it is has down
local function Held(k) if Remote() then return cur.keys[k] end return A.Held(k) end
-- whoever is standing nearest to something
function C.Nearest(o)
    local best, far
    for _, m in ipairs(team) do
        local q = m.p
        if q and not q.down then
            local d = (q.x - o.x) ^ 2 + (q.y - o.y) ^ 2
            if not far or d < far then best, far = m, d end
        end
    end
    return best, far
end
-- run f for you, or in co-op for each hero still standing (all: the fallen too)
local function Each(f, all)
    if not team then return f(nil, 1) end
    local was = cur
    for i, m in ipairs(team) do if m.p then Be(m); if all or not p.down then f(m, i) end end end
    Be(was)
end
-- who is standing right here (in co-op: the nearest hero still standing), within the square of r2
function C.Touch(x, y, r2)
    if not team then return (x - p.x) ^ 2 + (y - p.y) ^ 2 < r2 and true or nil end
    local m, d = C.Nearest({ x = x, y = y })
    return m and d < r2 and m or nil
end
-- the other heroes standing near you (hurt: only those missing health)
function C.Friends(r, hurtOnly)
    local list = {}
    if not team then return list end
    for _, m in ipairs(team) do
        local q = m.p
        if m ~= cur and q and q.x and not q.down and (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 < r * r and (not hurtOnly or q.hp < q.maxhp) then list[#list + 1] = q end
    end
    return list
end
-- a flat picture stretches at the sides when the view is wide, so the wider it is the more it is bent back
local function SetView()
    -- in the desktop app the view is drawn much bigger, so it gets twice the strips again
    COLS = opt.low and 120 or A.Look and 480 or 240
    COL_W = W / COLS
    for i = 1, #strips do strips[i].y = nil; if i > COLS then strips[i]:Hide() else strips[i]:Show() end end
    local a, k = opt.fov * PI / 360, max(0, min(1, (opt.fov - 70) / 40))
    SCALE = W / 2 * (k + cos(a)) / ((1 + k) * sin(a))
    G.bend, G.off, G.tall = k, G.off or {}, G.tall or {}
    for i = 1, COLS do
        local x = ((i - 0.5) * COL_W - W / 2) / SCALE
        local r = sqrt((1 + k) ^ 2 + x * x)
        local q = x * k / r
        local t = atan(x / (1 + k)) + atan(q / sqrt(1 - q * q))      -- the angle this strip looks along
        G.off[i], G.tall[i] = sin(t) / cos(t), cos(t) * (1 + k) / (k + cos(t)) * SCALE
    end
    -- the same at the edges of the floor's tiles
    G.edge = G.edge or {}
    for j = 0, 8 do
        local c = j * COLS / 8
        local l, r = max(1, min(COLS - 1, c)), max(2, min(COLS, c + 1))
        local by = c == 0 and -0.5 or c == COLS and 1.5 or 0.5
        G.edge[j] = { G.off[l] + (G.off[r] - G.off[l]) * by, G.tall[l] + (G.tall[r] - G.tall[l]) * by }
    end
    if G.shade then
        for i = 1, #G.tiles do if opt.low then G.tiles[i].t:Hide() else G.tiles[i].t:Show() end end
        if opt.low then G.shade:Hide() else G.shade:Show() end
    end
end
SetView()
function G.Setting(what, up)
    if what == "low" then
        opt.low = not opt.low or nil
        SetView()
        if p then G.Draw() end
        return
    end
    if what == "fov" then
        opt.fov = opt.fov + (up and 5 or -5)
        if opt.fov > 110 then opt.fov = 60 elseif opt.fov < 60 then opt.fov = 110 end
        SetView()
    else
        opt.mouse = opt.mouse + (up and 1 or -1)
        if opt.mouse > 10 then opt.mouse = 1 elseif opt.mouse < 1 then opt.mouse = 10 end
    end
    G.viewBtn:SetText("View " .. opt.fov); G.mouseBtn:SetText("Mouse " .. opt.mouse)
end
local field, fieldW, fieldH                          -- the caves: how far each half step is from the nearest wall
local hazards, air, lamps, pools, decor = {}, {}, {}, {}, {}
local z                                              -- the secret mode: round, points and what's switched on

-- how far from the nearest wall a spot in a cave is (below 0: inside it), and which way is out
local function Room(x, y)
    x, y = x * 2, y * 2
    local i, j = floor(x), floor(y)
    if i < 0 or j < 0 or i >= fieldW - 1 or j >= fieldH - 1 then return -1, 0, 0 end
    local u, v, k = x - i, y - j, j * fieldW + i
    local a, b, c, d = field[k], field[k + 1], field[k + fieldW], field[k + fieldW + 1]
    local top, low = a + (b - a) * u, c + (d - c) * u
    return top + (low - top) * v, (b - a) * (1 - v) + (d - c) * v, low - top
end
local function Solid(x, y)
    if field then return Room(x, y) < 0 end
    return (grid[floor(y) * gw + floor(x)] or 1) > 0
end

-- can something of this size stand here?
local function Fits(x, y, r)
    if field then return Room(x, y) >= r end
    return not (Solid(x - r, y - r) or Solid(x + r, y - r) or Solid(x - r, y + r) or Solid(x + r, y + r))
end
-- move, sliding along walls. Returns true if nothing was in the way.
local function Slide(o, dx, dy, r)
    if field then                                    -- curved walls: step, then get pushed back out
        local x, y = o.x + dx, o.y + dy
        local free = true
        for _ = 1, 3 do
            local f, gx, gy = Room(x, y)
            if f >= r then break end
            free = false
            local l = sqrt(gx * gx + gy * gy)
            if l < 0.001 then return false end
            x, y = x + gx / l * (r - f + 0.005), y + gy / l * (r - f + 0.005)
        end
        if Room(x, y) < r * 0.7 then return false end
        -- free only counts as blocked when it hardly got anywhere
        if not free then free = (x - o.x) * dx + (y - o.y) * dy > 0.35 * (dx * dx + dy * dy) end
        o.x, o.y = x, y
        return free
    end
    local free = true
    if Fits(o.x + dx, o.y, r) then o.x = o.x + dx else free = false end
    if Fits(o.x, o.y + dy, r) then o.y = o.y + dy else free = false end
    return free
end

-- in a cave: jump ahead by however much room there is until a wall is right there
local function CastCave(ox, oy, dx, dy)
    local d, f, gx, gy, x, y = 0, 0, 0, 0, ox, oy
    for _ = 1, 64 do
        x, y = ox + dx * d, oy + dy * d
        f, gx, gy = Room(x, y)
        if f < 0.012 then break end
        d = d + max(0.025, f * 0.88)
    end
    local l = sqrt(gx * gx + gy * gy)
    if l < 0.001 then l = 1 end
    gx, gy = gx / l, gy / l
    local u = (gx * gy > 0 and x - y or x + y) * 0.72 + 40
    return max(d, 0.02), floor(u) % 5 == 0 and lv.alt or lv.wall, u - floor(u), 0.78 + 0.22 * (gx * 0.6 - gy * 0.8)
end
-- walk the grid along a ray: distance to the first wall, which wall, where on it, how bright
local function Cast(ox, oy, dx, dy)
    if field then return CastCave(ox, oy, dx, dy) end
    local cx, cy = floor(ox), floor(oy)
    local ddx, ddy = dx ~= 0 and abs(1 / dx) or 1e9, dy ~= 0 and abs(1 / dy) or 1e9
    local sx, sy, tx, ty = 1, 1, 0, 0
    if dx < 0 then sx = -1; tx = (ox - cx) * ddx else tx = (cx + 1 - ox) * ddx end
    if dy < 0 then sy = -1; ty = (oy - cy) * ddy else ty = (cy + 1 - oy) * ddy end
    for _ = 1, 64 do
        local side, d
        if tx < ty then d = tx; tx = tx + ddx; cx = cx + sx; side = 0
        else d = ty; ty = ty + ddy; cy = cy + sy; side = 1 end
        local c = grid[cy * gw + cx] or 1
        if c > 0 then
            local u = side == 0 and oy + d * dy or ox + d * dx
            return max(d, 0.02), c, u - floor(u), side == 0 and 1 or 0.74
        end
    end
    return 64, 1, 0, 0
end

local function Sees(a, b)
    local dx, dy = b.x - a.x, b.y - a.y
    local d = sqrt(dx * dx + dy * dy)
    if d < 0.3 then return true, d end
    return Cast(a.x, a.y, dx / d, dy / d) > d - 0.1, d
end

-- count cells outward from you; murlocs just walk downhill
local queue = {}
local function MapSteps()
    local from = C.from
    local here = floor(p.y) * gw + floor(p.x)
    local key = here
    wipe(from)
    if team then                                     -- in co-op: from every hero still standing
        key = ""
        for _, m in ipairs(team) do
            local q = m.p
            if q and q.x and not q.down then local c = floor(q.y) * gw + floor(q.x); from[#from + 1] = c; key = key .. c .. "," end
        end
    else from[1] = here end
    if key == stepsFor then return end
    stepsFor = key
    wipe(steps)
    local head, tail = 1, 0
    for _, c in ipairs(from) do if not steps[c] then steps[c] = 0; tail = tail + 1; queue[tail] = c end end
    if field then                                    -- in a tight corner of a cave: start from the open squares around it
        for _, c in ipairs(from) do for y = -1, 1 do for x = -1, 1 do
            local k = c + y * gw + x
            if grid[k] == 0 and not steps[k] then steps[k] = 1; tail = tail + 1; queue[tail] = k end
        end end end
    end
    while head <= tail do
        local c = queue[head]; head = head + 1
        local n = steps[c] + 1
        for i = 1, 4 do
            local k = i == 1 and c - 1 or i == 2 and c + 1 or i == 3 and c - gw or c + gw
            if grid[k] == 0 and not steps[k] then steps[k] = n; tail = tail + 1; queue[tail] = k end
        end
    end
end

------------------------------------------------------------------------
-- Building the screen (once)
------------------------------------------------------------------------
local function Layer(up)
    local f = CreateFrame("Frame", nil, root)
    f:SetAllPoints(root)
    f:SetFrameLevel(root:GetFrameLevel() + up)
    return f
end
G.HD = {}
for _, n in ipairs({ "sprites", "beasts", "beasts2", "bits", "bosses", "naga", "walls", "walls3" }) do G.HD[MEDIA .. n .. ".tga"] = MEDIA .. n .. "HD.tga" end
local function Put(t, pic) t:SetTexture(pic[1]); t:SetTexCoord(pic[2], pic[3], pic[4], pic[5]) end

local function BuildScreen(field)
    if root then return end
    root = CreateFrame("Frame", nil, field)
    root:SetAllPoints(field)
    root:SetFrameLevel(field:GetFrameLevel() + 1)
    view, things, gunFrame, hud, mini = Layer(1), Layer(2), Layer(4), Layer(6), Layer(5)
    local things2 = Layer(3)

    -- sky and floor: bands that get darker towards the horizon
    local band = VIEW_H / 2 / 10
    for i = 1, 10 do
        sky[i] = view:CreateTexture(nil, "BACKGROUND"); ground[i] = view:CreateTexture(nil, "BACKGROUND")
        sky[i]:SetSize(W, band + 1); ground[i]:SetSize(W, band + 1)
        sky[i]:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, HORIZON + (i - 0.5) * band)
        ground[i]:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, HORIZON - (i - 0.5) * band)
    end
    -- the floor's stones: rows of tiles, lower rows are nearer. Each corner is given its own spot on the stone
    G.tiles = {}
    local from = 13
    while from < VIEW_H / 2 do
        local to = min(VIEW_H / 2, from * 1.09)
        for j = 0, 7 do
            local t = view:CreateTexture(nil, "BORDER")
            t:SetSize(W / 8 + 0.4, to - from + 0.4)
            t:SetPoint("CENTER", root, "BOTTOMLEFT", (j + 0.5) * W / 8, HORIZON - (from + to) / 2)
            G.tiles[#G.tiles + 1] = { t = t, j = j, far = from, near = to, alpha = min(1, (from - 12) / 16) }
        end
        from = to
    end
    G.shade = gunFrame:CreateTexture(nil, "BACKGROUND", nil, -8)
    G.shade:SetTexture(MEDIA .. "shade.tga"); G.shade:SetSize(W, VIEW_H); G.shade:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, HORIZON)
    for i = 1, A.Look and 480 or 240 do
        local t = view:CreateTexture(nil, "ARTWORK")
        t:SetTexture(WALLS)
        t:SetSize(COL_W + 0.6, 10)      -- a hair wide, so no gaps show between strips
        t:SetPoint("CENTER", root, "BOTTOMLEFT", (i - 0.5) * COL_W, HORIZON)
        strips[i] = t
    end
    SetView()
    -- sprite pieces have a fixed order, so nearer ones always draw on top
    for _, f in ipairs({ things, things2 }) do
        for _, layer in ipairs({ "BACKGROUND", "BORDER", "ARTWORK", "OVERLAY" }) do
            for sub = -8, 7 do
                local t = f:CreateTexture(nil, layer, nil, sub)
                t:Hide()
                slots[#slots + 1] = t
            end
        end
    end

    -- your arms, the muzzle flash behind them, and the crosshair
    G.flash = gunFrame:CreateTexture(nil, "BACKGROUND"); Put(G.flash, PIC.flash); G.flash:SetBlendMode("ADD")
    G.arms = gunFrame:CreateTexture(nil, "ARTWORK"); G.arms:SetSize(320, 320)
    G.cross = {}
    for _, c in ipairs({ { 0, 9, 2, 7 }, { 0, -9, 2, 7 }, { 9, 0, 7, 2 }, { -9, 0, 7, 2 } }) do
        local t = gunFrame:CreateTexture(nil, "BORDER")
        t:SetColorTexture(0.7, 1, 0.7, 0.8); t:SetSize(c[3], c[4])
        t:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2 + c[1], HORIZON + c[2])
        G.cross[#G.cross + 1] = { t = t, x = c[1], y = c[2] }
    end
    root:EnableMouse(true)
    root:SetScript("OnMouseDown", function(_, button) G.Click(button) end)
    root:SetScript("OnMouseUp", function(_, button) if button ~= "RightButton" and p then p.trigger = nil end end)

    -- the bar along the bottom
    local function Tile(x, y, w, h, r, g, b, a, layer)
        local t = hud:CreateTexture(nil, layer or "BACKGROUND")
        t:SetColorTexture(r, g, b, a or 1); t:SetSize(w, h)
        t:SetPoint("CENTER", root, "BOTTOMLEFT", x, y)
        return t
    end
    Tile(W / 2, HUD_H / 2, W, HUD_H, 0.13, 0.10, 0.24)
    Tile(W / 2, HUD_H - 1, W, 2, 0.95, 0.76, 0.24, 1, "BORDER")
    Tile(W / 2, HUD_H / 2 - 1, 50, HUD_H - 2, 0.06, 0.05, 0.12, 1, "BORDER")
    G.face = hud:CreateTexture(nil, "ARTWORK"); G.face:SetSize(42, 42); G.face:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, 22)
    Tile(63, 13, 112, 12, 0.03, 0.03, 0.06, 1, "BORDER")
    G.hpBar = Tile(63, 13, 110, 10, 0.2, 0.9, 0.3, 1, "ARTWORK")
    G.soakBar = Tile(63, 18, 110, 3, 1, 1, 0.7, 1, "OVERLAY")
    local function Label(x, y, font)
        local t = hud:CreateFontString(nil, "OVERLAY", font)
        t:SetPoint("CENTER", root, "BOTTOMLEFT", x, y)
        return t
    end
    G.slots = {}
    G.nums, G.clocks = {}, {}
    for i = 1, 8 do
        G.clocks[i] = hud:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        G.clocks[i]:Hide()
    end
    for i = 1, 24 do
        local t = hud:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
        t:Hide()
        G.nums[i] = { t = t, born = -9 }
    end
    for i = 1, 3 do
        local x = 137 + (i - 1) * 31
        Tile(x, 25, 28, 28, 0, 0, 0, 1, "BORDER")
        local s = { icon = hud:CreateTexture(nil, "ARTWORK"), x = x }
        s.icon:SetSize(26, 26); s.icon:SetPoint("CENTER", root, "BOTTOMLEFT", x, 25); s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        s.dark = Tile(x, 25, 26, 26, 0, 0, 0, 0.72, "OVERLAY")
        s.text = Label(x, 25, "GameFontNormal")
        s.key = Label(x, 6, "GameFontHighlightSmall"); s.key:SetText(i)
        G.slots[i] = s
    end
    G.buffText = Label(W / 2, H - 52, "GameFontNormal")
    G.timeText = Label(W / 2, H - 20, "GameFontNormalHuge")
    G.hpText, G.ammoText, G.leftText = Label(63, 32, "GameFontNormal"), Label(380, 30, "GameFontNormalLarge"), Label(380, 12, "GameFontHighlightSmall")
    G.promptText = Label(W / 2, HUD_H + 40, "GameFontHighlight")
    G.msgText = Label(W / 2, HORIZON + 74, "GameFontNormalHuge")
    -- the queen's health
    G.bossBack = Tile(W / 2, H - 16, 264, 20, 0, 0, 0, 0.8, "BORDER"); G.bossBar = Tile(W / 2, H - 16, 260, 16, 0.85, 0.15, 0.5, 1, "ARTWORK")
    G.bossText = Label(W / 2, H - 34, "GameFontNormal"); G.bossNum = Label(W / 2, H - 16, "GameFontHighlight")
    -- red when you're hit
    G.red = hud:CreateTexture(nil, "BACKGROUND"); G.red:SetColorTexture(0.8, 0, 0, 1)
    G.red:SetSize(W, VIEW_H); G.red:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, HORIZON)

    -- the little map, top right
    mini.walls, mini.dots = {}, {}
end

local function MiniPos(x, y) return W - 8 - (gw - x) * 3.4, H - 8 - y * 3.4 end
local function DrawMini()
    local n, q = 0, field and 2 or 1
    local function Wall(x, y)
        if field then return (field[y * fieldW + x] or -1) < 0 end
        return grid[y * gw + x] > 0
    end
    for y = 0, gh * q - 1 do
        local x = 0
        while x < gw * q do
            if Wall(x, y) then
                local x0 = x
                while x < gw * q and Wall(x, y) do x = x + 1 end
                n = n + 1
                local t = mini.walls[n]
                if not t then t = mini:CreateTexture(nil, "BACKGROUND"); t:SetColorTexture(0.75, 0.8, 1, 0.34); mini.walls[n] = t end
                local a, b = MiniPos((x0 + x) / 2 / q, (y + 0.5) / q)
                t:ClearAllPoints(); t:SetPoint("CENTER", root, "BOTTOMLEFT", a, b); t:SetSize((x - x0) * 3.4 / q, 3.4 / q); t:Show()
            else x = x + 1 end
        end
    end
    for i = n + 1, #mini.walls do mini.walls[i]:Hide() end
end
local dotsUsed = 0
local function MiniDot(x, y, size, r, g, b)
    dotsUsed = dotsUsed + 1
    local t = mini.dots[dotsUsed]
    if not t then t = mini:CreateTexture(nil, "ARTWORK"); mini.dots[dotsUsed] = t end
    local a, c = MiniPos(x, y)
    t:SetColorTexture(r, g, b, 1); t:SetSize(size, size)
    t:ClearAllPoints(); t:SetPoint("CENTER", root, "BOTTOMLEFT", a, c); t:Show()
end

------------------------------------------------------------------------
-- Levels
------------------------------------------------------------------------
local function AddMob(kind, x, y, awake)
    local k = KIND[kind]
    local m = { kind = kind, k = k, x = x, y = y, hp = k.hp, max = k.hp, awake = awake, look = random() * 0.3, cool = 0.8 + random(), step = random() * 6 }
    G.seq = (G.seq or 0) + 1
    m.id = G.seq
    if team then m.hp = floor(m.hp * (1 + 0.6 * (#team - 1))); m.max = m.hp end      -- tougher with more of you
    mobs[#mobs + 1] = m
    total = total + 1
    return m
end

local Dig
do
    -- run a smooth curve through the points of a path
    local function Curve(path, out)
        local n = #path
        for i = 1, n - 1 do
            local a, b, c, d = path[max(1, i - 1)], path[i], path[i + 1], path[min(n, i + 2)]
            for s = 0, 3 do
                local f = s / 4
                local g, h = f * f, f * f * f
                local q = {}
                for k = 1, 3 do q[k] = 0.5 * (2 * b[k] + (c[k] - a[k]) * f + (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * g + (3 * b[k] - a[k] - 3 * c[k] + d[k]) * h) end
                q[3] = max(0.95, q[3])
                out[#out + 1] = q
                if #out > 1 and s + i > 1 then out[#out - 1].to = q end
            end
        end
        out[#out].to = path[n]
    end
    -- a cave: how far is every half step from the rock?
    function Dig()
        gw, gh = lv.wide, lv.wide
        fieldW, fieldH = gw * 2 + 1, gh * 2 + 1
        if not lv.field then
            local line = {}
            for _, path in ipairs(lv.paths) do Curve(path, line) end
            local f = {}
            for j = 0, fieldH - 1 do
                for i = 0, fieldW - 1 do
                    local x, y = i / 2, j / 2
                    local best = -9
                    for k = 1, #line do
                        local a = line[k]
                        local b = a.to
                        if b then
                            local vx, vy, wx, wy = b[1] - a[1], b[2] - a[2], x - a[1], y - a[2]
                            local q = max(0, min(1, (vx * wx + vy * wy) / (vx * vx + vy * vy + 0.0001)))
                            wx, wy = wx - vx * q, wy - vy * q
                            local r = a[3] + (b[3] - a[3]) * q
                            local d = r - sqrt(wx * wx + wy * wy)
                            if d > best then best = d end
                        end
                    end
                    best = best + 0.12 * sin(2.3 * x + 1.1 * y) + 0.09 * sin(1.7 * y - 2.9 * x)      -- nothing down here is quite smooth
                    for _, s in ipairs(lv.rocks or {}) do best = min(best, sqrt((x - s[1]) ^ 2 + (y - s[2]) ^ 2) - s[3]) end
                    f[j * fieldW + i] = min(best, x - 0.3, y - 0.3, gw - 0.3 - x, gh - 0.3 - y)
                end
            end
            lv.field = f
        end
        field = lv.field
        for y = 0, gh - 1 do for x = 0, gw - 1 do grid[y * gw + x] = Room(x + 0.5, y + 0.5) > 0.27 and 0 or lv.wall end end
        p.x, p.y = lv.paths[1][1][1], lv.paths[1][1][2]
        for _, m in ipairs(lv.mobs) do
            local o = AddMob(m[1], m[2], m[3])
            if o.k.boss then queen = o; o.cool = 3; if lv.boss or lv.rush then o.awake = true end
                if lv.rush then o.hp = floor(o.hp * lv.rush); o.max, o.cool = o.hp, 3 + random() * 4 end
            end
        end
        for _, i in ipairs(lv.items) do items[#items + 1] = { pic = PIC[i[1]], kind = i[1], x = i[2], y = i[3], back = lv.boss and 16 } end
        for _, s in ipairs(lv.spawns or {}) do spawns[#spawns + 1] = { x = s[1], y = s[2] } end
        if lv.portal then portal = { x = lv.portal[1], y = lv.portal[2] } end
        -- things growing along the walls, some of them bright, and pools of lava in the open
        for _ = 1, 700 do
            local x, y = random() * gw, random() * gh
            local f = Room(x, y)
            local clear = (x - p.x) ^ 2 + (y - p.y) ^ 2 > 2
            for _, o in ipairs(decor) do if (o.x - x) ^ 2 + (o.y - y) ^ 2 < 2.4 then clear = false break end end
            if clear and f > 0.2 and f < 0.34 and #decor < 22 then
                local name = lv.decor[#decor % #lv.decor + 1]
                local o = { x = x, y = y, pic = PIC[name], size = 0.42 + random() * 0.22 }
                if name == "ember" or name == "crystal" or name == "torch" or name == "mushroom" then
                    o.lit = name == "mushroom" and { 0.3, 0.9, 0.4 } or name == "torch" and { 1, 0.6, 0.2 } or lv.light
                    lamps[#lamps + 1] = o
                end
                if name == "icespire" then o.size = 0.8 + random() * 0.5 end
                decor[#decor + 1] = o
            elseif clear and f > 0.62 and f < 0.95 and lv.pools and #pools < lv.pools then
                local far = true
                for _, o in ipairs(pools) do if (o.x - x) ^ 2 + (o.y - y) ^ 2 < 9 then far = false end end
                if far then pools[#pools + 1] = { x = x, y = y, lit = lv.light }; lamps[#lamps + 1] = pools[#pools] end
            end
        end
        -- face down the tunnel
        local q = lv.paths[1][2]
        local dx, dy = q[1] - p.x, q[2] - p.y
        p.a = atan(dy / (dx == 0 and 0.0001 or dx)) + (dx < 0 and PI or 0)
    end
end

local LETTER = { g = "grunt", c = "caster", b = "brute" }
local function LoadLevel(n)
    if n >= 0 then level = n end
    lv = n < 0 and RUSH or n == 0 and UNDEAD or LEVELS[n]
    wipe(grid)
    field, hazards, air, lamps, pools, decor = nil, {}, {}, {}, {}, {}
    mobs, items, bolts, puffs, spawns, portal, queen, leaving = {}, {}, {}, {}, {}, nil, nil, nil
    shots, pet = {}, nil
    p.charge, p.ring, p.stealth, p.ambush = nil, nil, nil, nil
    kills, total, stepsFor = 0, 0, nil
    if lv.paths then Dig() else gw, gh = #lv.map[1], #lv.map end
    for y = 0, lv.map and gh - 1 or -1 do
        local line = lv.map[y + 1]
        for x = 0, gw - 1 do
            local c, cx, cy = line:sub(x + 1, x + 1), x + 0.5, y + 0.5
            grid[y * gw + x] = c == "#" and lv.wall or c == "X" and lv.alt or 0
            if c == "P" then p.x, p.y = cx, cy
            elseif LETTER[c] then AddMob(LETTER[c], cx, cy)
            elseif c == "N" then queen = AddMob(lv.king, cx, cy, lv.boss); queen.cool = 3
            elseif c == "A" then items[#items + 1] = { pic = PIC.ammo, kind = "ammo", x = cx, y = cy, back = lv.boss and 14 }
            elseif c == "H" then items[#items + 1] = { pic = PIC.potion, kind = "potion", x = cx, y = cy, back = lv.boss and 22 }
            elseif c == "O" then portal = { x = cx, y = cy }
            elseif c == "s" then spawns[#spawns + 1] = { x = cx, y = cy }
            elseif lv.doors and lv.doors[c] then
                grid[y * gw + x] = 10
                z.doors[#z.doors + 1] = { x = cx, y = cy, cost = lv.doors[c], cell = y * gw + x }
            elseif lv.shop and lv.shop[c] then
                local s = lv.shop[c]
                z.shop[#z.shop + 1] = { x = cx, y = cy, id = c, name = s[1], text = s[2], cost = s[3], tint = s[4] or { 1, 1, 1 } }
                if s[4] then lamps[#lamps + 1] = { x = cx, y = cy, lit = s[4] } end
            end
        end
    end
    -- look down the longest way out of where you start
    local best = 0
    for i = 0, field and -1 or 3 do
        local a = i * PI / 2
        local d = Cast(p.x, p.y, cos(a), sin(a))
        if d > best then best, p.a = d, a end
    end
    p.turn = 0
    for i = 1, 10 do
        local f = 0.25 + 0.75 * i / 10
        sky[i]:SetColorTexture(lv.sky[1] * f, lv.sky[2] * f, lv.sky[3] * f, 1)
        ground[i]:SetColorTexture(lv.floor[1] * f * 1.2, lv.floor[2] * f * 1.2, lv.floor[3] * f * 1.2, 1)
    end
    DrawMini()
    SayAll(lv.name, 2.6)
end

------------------------------------------------------------------------
-- Getting hurt, and hurting back
------------------------------------------------------------------------
local function HurtYou(n, chill)
    if won or leaving or p.hp <= 0 then return end
    if chill and not p.ice then p.chill = 1.3 end
    n = n * (z and 1 + 0.06 * (z.round - 1) or lv.hard or 1)
    n = n * p.worn.take
    if p.wall then n = n * 0.25 end
    if p.shield > 0 then
        local soak = min(p.shield, n)
        p.shield, n = p.shield - soak, n - soak
        if p.ice and p.shield <= 0 then G.Shatter() end
        if n <= 0 then Sound("block") return end
    end
    p.hp = max(0, p.hp - n)
    hurt = 0.35
    if z then
        z.rest = 0
        if p.hp <= 0 and p.phoenix then              -- Phoenix Fizz: back on your feet, once
            p.phoenix, p.hp = nil, p.maxhp * 0.6
            p.ring = { 1, 0.7, 0.2, 0.5 }
            Noise("explode"); Say("Phoenix Fizz! Back on your feet!", 2)
            for _, m in ipairs(mobs) do if not m.dead and (m.x - p.x) ^ 2 + (m.y - p.y) ^ 2 < 16 then m.still = 3 end end
        end
    end
    Noise("hurt")
end

local function Puff(pic, x, y, z, size, secs)
    if #puffs < 24 then puffs[#puffs + 1] = { pic = pic, x = x, y = y, z = z, size = size, left = secs, secs = secs } end
end

-- creatures make themselves heard, but never as a crowd: at most three at a time, with a pause between two of the
-- same sort, nobody from far away, and never the same sound twice in a row. A boss is always heard.
local QUIET = { wake = { 0.9, 4 }, hit = { 0.35, 0.8 }, hurt = { 0.25, 0.6 }, die = { 0.1, 0.18 } }     -- seconds after any, and after its own sort
function G.Voice(m, what)
    local boss, voice = m.k.boss, m.k.voice
    local s = ui.spoke
    if not s or s.now > clock then s = { now = 0, ends = {}, any = {}, own = {}, last = {} }; ui.spoke = s end
    s.now = clock
    for i = #s.ends, 1, -1 do if s.ends[i] <= clock then table.remove(s.ends, i) end end
    local own = s.own[voice]
    if not own then own = {}; s.own[voice] = own end
    if boss then
        if what == "hurt" and m.spoke and clock - m.spoke < 1.3 or not G.scene and clock - (own[what] or -99) < 0.3 then return end
    else
        if what ~= "die" and (m.far or 0) > 10 then return end
        if #s.ends >= 3 or clock - (s.any[what] or -99) < QUIET[what][1] or clock - (own[what] or -99) < QUIET[what][2] then return end
        if what == "hurt" and m.spoke and clock - m.spoke < 0.7 then return end
    end
    s.any[what], own[what], s.ends[#s.ends + 1] = clock, clock, clock + 1
    if what ~= "wake" then m.spoke = clock end
    local list = voice[what]
    local i = random(#list)
    if #list > 1 and list[i] == s.last[list] then i = i % #list + 1 end
    s.last[list] = list[i]
    if C.GameSound(list[i]) then return end
    if what == "die" and not boss then Noise("die")
    elseif boss and what ~= "hurt" and what ~= "hit" then Noise(m.k.king and "kingroar" or "boss")
    elseif what == "wake" and clock - (ui.heard or -99) > 12 then ui.heard = clock; Noise("mrgl") end
end
local function Wake(m)
    if m.awake then return end
    m.awake = true
    G.Voice(m, "wake")
end

local function OpenPortal()
    if not portal or portal.open then return end
    portal.open = true
    -- enough time to walk there with a little to spare
    portal.time = 9 + (steps[floor(portal.y) * gw + floor(portal.x)] or 20) * 0.6
    portal.tick = floor(portal.time)
    Sound("quest"); SayAll("All clear! Run for the portal!", 3)
end
local function Earn(n)
    n = n * (z.double and 2 or 1)
    z.cash, score = z.cash + min(n, 750), score + n / (z.double and 2 or 1)
end

-- how much a hit did, floating up from whoever took it: white for weapons, yellow for abilities, green for poison
function G.Pop(m, n, how)
    if C.Hosting() and Remote() then C.Tell(cur, "pop", m.id, n, how) return end
    local list = G.nums
    if not list then return end
    if how ~= "poison" then n = min(n, max(1, m.hp)) end
    local new
    for i = 1, #list do                              -- pellets that land together count as one hit
        local o = list[i]
        if o.m == m and o.how == how and clock - o.born < 0.06 and clock >= o.born then
            o.n = o.n + n
            o.t:SetText(max(1, floor(o.n + 0.5)))
            return
        end
        if not new or o.born < new.born then new = o end
    end
    new.m, new.n, new.how, new.born, new.lv = m, n, how, clock, lv
    new.x, new.big = (random() - 0.5) * 26, how == "crit"
    new.t:SetText(max(1, floor(n + 0.5)))
    if how == "poison" then new.t:SetTextColor(0.4, 1, 0.3) elseif how == "spell" then new.t:SetTextColor(1, 0.9, 0.1) else new.t:SetTextColor(1, 1, 1) end
end
function G.DrawClocks()
    local used = 0
    local c, n = cos(p.a), sin(p.a)
    for i = 1, #items do
        local it = items[i]
        local dx, dy = it.x - p.x, it.y - p.y
        local d = dx * c + dy * n
        if it.left and not it.gone and used < #G.clocks and d > 0.3 and d < 6 then
            local side = (dy * c - dx * n) / d
            local q = 1 / sqrt(1 + side * side)
            local tall = q * (1 + G.bend) / (G.bend + q) * SCALE
            local x = W / 2 + side * tall
            local col = floor(x / COL_W) + 1
            local y = HORIZON + (0.42 - WALL / 2) * tall / d
            if col >= 1 and col <= COLS and zbuf[col] > d - 0.1 and y > HUD_H + 8 then
                used = used + 1
                local t = G.clocks[used]
                t:SetText(ceil(it.left))
                if it.left < 4 then t:SetTextColor(1, 0.3, 0.2) else t:SetTextColor(1, 0.95, 0.6) end
                t:ClearAllPoints(); t:SetPoint("CENTER", root, "BOTTOMLEFT", x, y); t:Show()
            end
        end
    end
    for i = used + 1, #G.clocks do G.clocks[i]:Hide() end
end
function G.DrawNumbers()
    for i = 1, #G.nums do
        local o = G.nums[i]
        local age, shown = clock - o.born, false
        if o.m and o.lv == lv and age >= 0 and age < 0.95 then
            local dx, dy = o.m.x - p.x, o.m.y - p.y
            local c, n = cos(p.a), sin(p.a)
            local d = dx * c + dy * n
            if d > 0.15 then
                local side = (dy * c - dx * n) / d
                local q = 1 / sqrt(1 + side * side)
                local tall = q * (1 + G.bend) / (G.bend + q) * SCALE
                local x = W / 2 + side * tall
                local col = floor(x / COL_W) + 1
                if col >= 1 and col <= COLS and zbuf[col] > d - 0.3 then
                    local pop = o.big and 1.6 or 1
                    if age < 0.12 then pop = pop * (1.7 - 0.7 * age / 0.12) end
                    local y = min(H - 48, HORIZON + (o.m.k.size * 0.95 - WALL / 2) * tall / d)
                    if o.t.SetTextHeight then o.t:SetTextHeight(floor(17 * pop * max(0.75, min(1.15, 2.4 / d)) + 0.5)) end
                    o.t:ClearAllPoints(); o.t:SetPoint("CENTER", root, "BOTTOMLEFT", max(16, min(W - 16, x + o.x)), y + age * 38)
                    o.t:SetAlpha(min(1, (0.95 - age) / 0.35))
                    shown = true
                end
            end
        else o.m = nil end
        if shown then o.t:Show() else o.t:Hide() end
    end
end
local function HurtMob(m, n, how)
    if m.dead then return end
    n = n * p.might
    if p.worn.crit > 0 and how ~= "poison" and random() < p.worn.crit then n, how = n * 2, "crit" end
    if z then
        if z.insta then n = n * (m.k.boss and 3 or 999) end
        if not m.paid or clock - m.paid > 0.08 then m.paid = clock; Earn(10) end
    end
    if p.berserk then n = n * 2 end
    Wake(m)
    G.Pop(m, n, how)
    m.hp = m.hp - n
    m.ouch = 0.12
    Puff(PIC.splat, m.x, m.y, m.k.size * (0.45 + random() * 0.3), 0.26, 0.22)
    if m.hp > 0 then
        G.Voice(m, "hurt")
        -- bosses call for help twice
        local k = m.k
        if k.help and not lv.rush and ((m.hp <= m.max * 0.66 and not m.call1) or (m.hp <= m.max * 0.33 and not m.call2)) then
            if m.call1 then m.call2 = true else m.call1 = true end
            G.Voice(m, "wake"); Say(k.cry, 2)
            m.pose, m.poseFor = 5, 1.4
            for i = 1, #k.help - (m.call2 and 0 or 1) do
                local s = spawns[(i - 1) % max(1, #spawns) + 1] or m
                local x, y = s.x, s.y
                if #spawns == 0 or z then        -- no place of their own: they come out next to the boss
                    local a = i * 2.1
                    x, y = m.x + cos(a) * 1.2, m.y + sin(a) * 1.2
                    if not Fits(x, y, 0.3) then x, y = m.x, m.y end
                end
                AddMob(k.help[i], x, y, true)
                Puff(PIC.glow, x, y, 0.35, 0.9, 0.5)
            end
        elseif k.king and m.hp <= m.max * 0.5 and not m.angry then
            m.angry = true
            m.pose, m.poseFor = 5, 1.6
            p.ring = { 0.5, 0.85, 1, 0.5 }
            G.Voice(m, "wake"); Say("Winter answers me!", 2.4)
        end
        return
    end
    m.dead, m.ouch, m.wind = 0, nil, nil
    m.still, m.fear, m.poison = nil, nil, nil
    kills = kills + 1
    if z then Earn(m.k.pts); z.left = z.left - 1 else score = score + m.k.pts end
    p.hp = min(p.maxhp, p.hp + p.up.leech * 3 + p.worn.heal)
    G.Voice(m, "die")
    if z and how ~= "boom" and random() < p.worn.boom then z.booms = z.booms or {}; z.booms[#z.booms + 1] = { m.x, m.y } end
    if m.k.boss and not z and not lv.boss then       -- one of many in here: say so and carry on
        Say(m.k.down, 3)
        items[#items + 1] = { pic = PIC.potion, kind = "potion", x = m.x, y = m.y }
        if kills >= total then
            if lv.rush then G.Bless(); score = score + 10000 end
            OpenPortal()
        end
        return
    elseif m.k.boss and not z then
        Say(m.k.down, 4)
        for _, o in ipairs(mobs) do if not o.dead then o.dead = 0; kills = kills + 1; score = score + o.k.pts end end
        bolts, hazards = {}, {}
        if lv.final then won = 5.5
        else
            portal = { x = m.x, y = m.y }
            OpenPortal()
        end
        return
    end
    if m.k.elite then                                -- always leaves something behind
        local what = ({ "potion", "potion", "potion", "max", "x2" })[random(5)]
        items[#items + 1] = { pic = PIC[what], kind = what, x = m.x, y = m.y, left = 12 }
        return
    end
    if z and z.drops < 1 and random() < 0.03 then
        local what = ({ "max", "x2", "ko", "insta" })[random(4)]
        z.drops = z.drops + 1
        items[#items + 1] = { pic = PIC[what], kind = what, x = m.x, y = m.y, left = 12 }
        return
    end
    -- a drop now and then, more often when you're short
    local roll, low = random(), not p.gun.mana and p.mag + p.ammo < p.gun.mag * 1.3
    if random() < 0.03 then
        local what = random() < 0.5 and "lust" or "berserk"
        items[#items + 1] = { pic = PIC[what], kind = what, x = m.x, y = m.y, left = 10 }
    elseif roll < (low and 0.3 or 0.07) then items[#items + 1] = { pic = PIC.ammo, kind = "ammo", x = m.x, y = m.y, few = true, left = 12 }
    elseif roll > (p.hp < p.maxhp * 0.4 and 0.85 or 0.965) then items[#items + 1] = { pic = PIC.potion, kind = "potion", x = m.x, y = m.y, left = 12 } end
    if kills >= total then OpenPortal() end
end

-- everything in one line of fire, nearest first, that no wall is hiding.
-- pierce: return a list of all of them instead of just the first
local function Aimed(a, pierce)
    local c, s = cos(a), sin(a)
    local wall = Cast(p.x, p.y, c, s)
    local best, depth
    local all = pierce and {}
    for _, m in ipairs(mobs) do
        if not m.dead then
            local dx, dy = m.x - p.x, m.y - p.y
            local d, side = dx * c + dy * s, abs(dy * c - dx * s)
            -- a little help far away, where a murloc is only a few pixels wide
            if d > 0.1 and d < wall + 0.2 and side < m.k.wide + 0.02 * d then
                if all then all[#all + 1] = m end
                if not depth or d < depth then best, depth = m, d end
            end
        end
    end
    return best, depth, wall, all
end
-- where the crosshair points: straight ahead, or at the mouse
local function AimAngle() return p.a + atan((p.aimX - W / 2) / SCALE) end

local function WakeNear(far)
    MapSteps()
    for _, o in ipairs(mobs) do
        if not o.awake and not o.dead and (steps[floor(o.y) * gw + floor(o.x)] or 99) < far then Wake(o) end
    end
end

-- straight out of the shadows: three times the damage for a moment
local Refit, Buy, Rounds
local function Ambush(dmg)
    if not (p.stealth or p.ambush) then return dmg end
    if p.stealth then p.stealth = nil; p.ambush = 1.2; Say("Ambush!", 1) end
    return dmg * 3
end

local function Shoot()
    local gun = p.gun
    local magic = not gun.mana and p.mag + p.ammo <= 0
    p.cool = magic and MAGIC_RATE or gun.rate / (1 + 0.67 * (1 - 0.7 ^ p.up.rate)) / (p.lust and 1.7 or 1) / p.worn.rate
    if not magic and not gun.mana then p.mag = p.mag - 1 end
    p.shots = p.shots + 1
    flash, recoil = 0.05, min(1.4, recoil + (magic and 0.8 or gun.kick))
    Noise(magic and "zap" or gun.sound)
    local dmg = magic and MAGIC_DMG or gun.dmg * (2 - 0.7 ^ p.up.dmg)
    dmg = Ambush(dmg)
    local aim, hit = AimAngle(), false
    for i = 1, magic and 1 or gun.pellets or 1 do
        local a = aim + (magic and 0 or (random() + random() - 1) * gun.spread)
        local m, _, wall, all = Aimed(a, gun.pierce and not magic)
        if m then
            hit = true
            if all then for _, o in ipairs(all) do HurtMob(o, dmg) end else HurtMob(m, dmg) end
            if gun.mana then Puff(PIC.magic, m.x, m.y, m.k.size * 0.5, 0.22, 0.15) end
        elseif wall < 20 and i < 5 then
            Puff((magic or gun.mana) and PIC.magic or PIC.puff, p.x + cos(a) * (wall - 0.06), p.y + sin(a) * (wall - 0.06), 0.4 + random() * 0.12, 0.16, 0.15)
        end
    end
    if hit then p.hits = p.hits + 1 end
    WakeNear(gun.quiet and 3 or 8)          -- gunfire wakes the neighbours
end

local function Reload()
    if p.sword or p.reload or p.gun.mana or p.mag >= p.magMax or p.ammo <= 0 then return end
    p.reloadFor = p.gun.reload / (1 + 0.35 * p.up.reload)
    p.reload = p.reloadFor
    Noise("reload")
end

------------------------------------------------------------------------
-- Abilities
------------------------------------------------------------------------
local function Boom(x, y, r, dmg, how)
    Puff(PIC.flash, x, y, 0.4, r * 0.9, 0.35)
    Noise("explode")
    for i = 1, #mobs do
        local m = mobs[i]
        local d = sqrt((m.x - x) ^ 2 + (m.y - y) ^ 2)
        if not m.dead and d < r + m.k.wide and Sees({ x = x, y = y }, m) then HurtMob(m, dmg * (1 - 0.5 * min(1, d / r)), how) end
    end
end
-- run f on every living murloc within r of you
local function Near(r, f)
    for i = 1, #mobs do
        local m = mobs[i]
        if not m.dead then
            local d = sqrt((m.x - p.x) ^ 2 + (m.y - p.y) ^ 2)
            if d < r then f(m, d) end
        end
    end
end
-- the ones in front of you that you can see, nearest first
local function InFront(r)
    local list, c, s = {}, cos(p.a), sin(p.a)
    Near(r, function(m, d)
        local ahead, side = (m.x - p.x) * c + (m.y - p.y) * s, abs((m.y - p.y) * c - (m.x - p.x) * s)
        if ahead > 0 and side < ahead * 0.85 + 0.3 and Sees(p, m) then
            local i = #list + 1
            while i > 1 and list[i - 1].d > d do i = i - 1 end
            table.insert(list, i, { m = m, d = d })
        end
    end)
    return list
end
local function Hold(m, secs) m.still = m.k.boss and secs * 0.4 or secs; m.wind, m.casting = nil, nil end

-- your own weapon needs no bullets. Sword and dagger hit everyone in front of you that they
-- can reach; the bow and the holy book send something flying
local function Swing()
    local s = p.blade
    local sneak = p.stealth
    p.cool = s.rate / (1 + 0.1 * p.up.swift) / (p.lust and 1.7 or 1) / p.worn.rate
    p.swing, p.swingFor = p.cool * 0.8, p.cool * 0.8
    p.shots = p.shots + 1
    recoil = 0.3
    Noise(s.sound or "slash")
    local a, dmg, hit = AimAngle(), Ambush(s.dmg * (2 - 0.7 ^ p.up.dmg)), false
    local c, n = cos(a), sin(a)
    if not s.reach then
        shots[#shots + 1] = { x = p.x + c * 0.25, y = p.y + n * 0.25, dx = c, dy = n, v = s.v, dmg = dmg, pierce = s.pierce, pic = PIC[s.pic], size = s.size, z = 0.44, hit = {} }
        WakeNear(s.wake)
        return
    end
    p.stabs = (p.stabs or 0) + 1
    local twice = s.poison and p.stabs % 4 == 0         -- every fourth stab goes in twice
    Near(s.reach + 0.6, function(m, d)
        local ahead, side = (m.x - p.x) * c + (m.y - p.y) * n, abs((m.y - p.y) * c - (m.x - p.x) * n)
        if d - m.k.wide < s.reach - 0.25 and ahead > 0 and side < ahead * (s.arc or 1) + (s.arc and m.k.wide * 0.7 or 0.25) and Sees(p, m) then
            hit = true
            HurtMob(m, twice and dmg * 2 or dmg, (twice or sneak) and "crit" or nil)
            if s.poison and not m.dead then m.poison = s.poison end
        end
    end)
    if hit and twice then Say("Double stab!", 0.6) end
    if hit then p.hits = p.hits + 1; WakeNear(3) end
end
-- change between the sword and the gun
local function Swap()
    if not p.blade or p.charge or won or leaving then return end
    p.sword, p.reload, p.swing = not p.sword, nil, nil
    p.cool = max(p.cool, 0.25)
    Say(p.sword and p.blade.name or p.gun.name, 1)
    Sound("pick")
end

-- the Ice Shield breaks: a burst of frost holds whoever is close
function G.Shatter()
    p.ice = nil
    Near(2.6, function(m) Hold(m, 1.5); m.ice = true; HurtMob(m, 4, "spell") end)
    p.ring = { 0.6, 0.9, 1, 0.45 }; Noise("ice")
end

local ICON = "Interface\\Icons\\"
-- use returns false when there was nothing to use it on: then it stays ready
local ABILITY = {
    nova = { name = "Frost Nova", icon = ICON .. "Spell_Frost_FrostNova", cd = 13, use = function()
        Near(3.6, function(m) Hold(m, 4); m.ice = true; HurtMob(m, 1, "spell") end)
        p.ring = { 0.4, 0.7, 1, 0.35 }; Noise("cast") end },
    fireball = { name = "Fireball", icon = ICON .. "Spell_Fire_FlameBolt", cd = 6, use = function()
        local a = AimAngle()
        shots[#shots + 1] = { x = p.x + cos(a) * 0.3, y = p.y + sin(a) * 0.3, dx = cos(a), dy = sin(a) }
        Noise("bolt") end },
    iceshield = { name = "Ice Shield", icon = ICON .. "Spell_Ice_Lament", cd = 16, use = function()      -- soaks 50 damage, no chill; bursts when it breaks
        p.shield, p.ice = max(p.shield, 50), true
        p.ring = { 0.5, 0.85, 1, 0.35 }; Noise("ice") end },
    charge = { name = "Charge", icon = ICON .. "Ability_Warrior_Charge", cd = 9, use = function()
        local m, d = Aimed(AimAngle())
        if not m or d > 10 then Say("Aim at someone to charge", 1) return false end
        p.charge, p.chargeFor = m, 1.2; Noise("slash") end },
    whirl = { name = "Whirlwind", icon = ICON .. "Ability_Whirlwind", cd = 7, use = function()
        Near(2.1, function(m) HurtMob(m, 7, "spell") end)
        p.ring = { 1, 0.8, 0.6, 0.25 }; p.spin = 0.35; Noise("slash") end },
    wall = { name = "Shield Wall", icon = ICON .. "Ability_Warrior_ShieldWall", cd = 20, use = function() p.wall = 7; Noise("cast") end },
    heal = { name = "Flash Heal", icon = ICON .. "Spell_Holy_FlashHeal", cd = 10, use = function()
        local mates = C.Friends(5, true)                  -- in co-op it heals friends close by too
        if p.hp >= p.maxhp and #mates == 0 then Say(team and "Everyone's at full health" or "You're at full health", 1) return false end
        p.hp = min(p.maxhp, p.hp + 30); p.ring = { 1, 0.95, 0.5, 0.3 }; Noise("heal")
        for _, q in ipairs(mates) do q.hp = min(q.maxhp, q.hp + 30) end end },
    shield = { name = "Power Word: Shield", icon = ICON .. "Spell_Holy_PowerWordShield", cd = 15, use = function()
        p.shield = 40; p.ring = { 1, 0.95, 0.6, 0.25 }; Noise("cast")
        for _, q in ipairs(C.Friends(5)) do q.shield = max(q.shield or 0, 40) end end },
    scream = { name = "Psychic Scream", icon = ICON .. "Spell_Shadow_PsychicScream", cd = 16, use = function()
        Near(4.5, function(m) if m.k.boss then Hold(m, 3) else m.fear = 4; m.wind, m.casting = nil, nil end; Wake(m) end)
        p.ring = { 0.6, 0.2, 0.8, 0.35 }; Noise("boss") end },
    multi = { name = "Multi-Shot", icon = ICON .. "Ability_UpgradeMoonGlaive", cd = 7, use = function()
        local list = InFront(12)
        if #list == 0 then Say("Nothing in sight", 1) return false end
        for i = 1, min(4, #list) do HurtMob(list[i].m, 6, "spell") end
        flash, recoil = 0.08, 1; Noise("rifle") end },
    trap = { name = "Explosive Trap", icon = ICON .. "Spell_Fire_SelfDestruct", cd = 11, use = function()
        items[#items + 1] = { pic = PIC.trap, kind = "trap", x = p.x, y = p.y }; Sound("pick") end },
    pet = { name = "Call Boar", icon = ICON .. "Ability_Hunter_BeastCall", cd = 28, use = function()
        pet = { x = p.x, y = p.y, left = 16, cool = 0, step = 0 }; Say("Good boar!", 1.5); Sound("murloc") end },
    stealth = { name = "Stealth", icon = ICON .. "Ability_Stealth", cd = 15, use = function() p.stealth = 6; Noise("cast") end },
    knives = { name = "Fan of Knives", icon = ICON .. "INV_ThrowingKnife_02", cd = 7, use = function()
        local list = InFront(6)
        if #list == 0 then Say("Nothing in range", 1) return false end
        for i = 1, #list do local m = list[i].m; Puff(PIC.knife, m.x, m.y, m.k.size * 0.6, 0.4, 0.3); HurtMob(m, 5, "spell") end
        Noise("slash") end },
    sprint = { name = "Sprint", icon = ICON .. "Ability_Rogue_Sprint", cd = 14, use = function() p.sprint = 5; Noise("slash") end },
}

local CLASSES = {
    { name = "Warrior", color = { 0.78, 0.61, 0.43 }, hp = 120, speed = 1.04, arms = 2, sword = { name = "Sword", arms = 6, rate = 0.62, dmg = 4.4, reach = 1.1, arc = 0.36, x = 330, slide = 60 }, abilities = { "charge", "whirl", "wall" },
        gun = { name = "Shotgun", mag = 6, ammo = 18, rate = 0.72, dmg = 1.15, pellets = 8, spread = 0.085, reload = 1.2, sound = "shotgun", kick = 1.2 } },
    { name = "Mage", color = { 0.41, 0.80, 0.94 }, hp = 100, speed = 1, arms = 1, abilities = { "nova", "fireball", "iceshield" },
        gun = { name = "Arcane AK", mag = 30, ammo = 60, rate = 0.13, dmg = 0.8, spread = 0.016, reload = 1.0, sound = "zap", kick = 0.35, mana = true },   -- magic bullets: no ammo, a bit weaker
        extra = { name = "Frostbolt", arms = 15, rate = 0.55, dmg = 3.4, pic = "ice1", v = 4.2, size = 0.3, sound = "ice", wake = 4, x = 240 } },          -- its second weapon, in Night of the Undead
    { name = "Priest", color = { 1, 1, 1 }, hp = 90, speed = 1, arms = 3, sword = { name = "Holy Book", arms = 8, rate = 0.3, dmg = 1.85, pic = "light", v = 3.4, size = 0.32, sound = "zap", wake = 6, x = 262 }, abilities = { "heal", "shield", "scream" },
        gun = { name = "Holy Tommy", mag = 50, ammo = 100, rate = 0.08, dmg = 0.75, spread = 0.035, reload = 1.4, sound = "smg", kick = 0.3 } },
    { name = "Hunter", color = { 0.67, 0.83, 0.45 }, hp = 100, speed = 1, arms = 4, sword = { name = "Bow", arms = 7, rate = 0.62, dmg = 5, pic = "arrow", v = 5.5, size = 0.2, sound = "bow", wake = 4, pierce = true, x = 322 }, abilities = { "multi", "trap", "pet" },
        gun = { name = "Long Rifle", mag = 8, ammo = 24, rate = 0.55, dmg = 5.5, spread = 0, reload = 1.2, sound = "rifle", kick = 1, pierce = true } },
    { name = "Rogue", color = { 1, 0.96, 0.41 }, hp = 125, speed = 1.18, arms = 5, sword = { name = "Dragon Dagger", arms = 9, rate = 0.27, dmg = 3.2, reach = 1.8, poison = 4, x = 326, slide = 50 }, abilities = { "stealth", "knives", "sprint" },
        gun = { name = "Silenced SMG", mag = 25, ammo = 75, rate = 0.075, dmg = 0.95, spread = 0.02, reload = 0.75, sound = "smg", kick = 0.3, quiet = true } },
}
G._Classes = CLASSES
for _, c in ipairs(CLASSES) do
    local i = (c.arms - 1) * 3
    c.faces = { Hero(i), Hero(i + 1), Hero(i + 2) }
end

local function UseAbility(i)
    local a = ABILITY[class.abilities[i]]
    if not a or p.cd[i] > 0 or p.charge or won or leaving then return end
    if a.use() == false then return end
    p.cd[i] = a.cd * 0.82 ^ p.up.cd * p.worn.cd
    p.cdMax[i] = p.cd[i]
    if p.stealth and a ~= ABILITY.stealth and a ~= ABILITY.sprint then p.stealth = nil end
    p.casting = 0.28
end

-- one of these after every level
-- the good half of the surprise
function G.Bless()
    p.bless = p.bless + 1
    Refit()
    p.hp = p.maxhp
    p.ring = { 1, 0.85, 0.3, 0.5 }
    Sound("quest"); Say("Blessing of Kings! +100 health, double damage", 4)
end
local UPGRADES = {
    { id = "dmg", name = "Bigger Bullets", text = "30% more damage,\nless each time", icon = ICON .. "INV_Misc_Ammo_Bullet_02" },
    { id = "rate", name = "Rapid Fire", text = "Your gun fires\n20% faster", icon = ICON .. "Ability_Hunter_RunningShot" },
    { id = "mag", name = "Extended Mag", text = "40% more bullets\nin your gun", icon = ICON .. "INV_Misc_Bag_10" },
    { id = "reload", name = "Fast Hands", text = "Reload your gun\n35% faster", icon = ICON .. "INV_Misc_Gear_01" },
    { id = "cd", name = "Quick Thinking", text = "Abilities come\nback 18% sooner", icon = ICON .. "INV_Misc_PocketWatch_01" },
    { id = "leech", name = "Murloc Sushi", text = "Heal 3 for\nevery kill", icon = ICON .. "INV_Misc_Fish_02" },
    { id = "swift", name = "Swift Strikes", text = "Your class weapon\nattacks 10% faster", icon = ICON .. "Ability_Warrior_InnerRage" },
    { id = "hp2", name = "Stamina", text = "50 more\nmaximum health", icon = ICON .. "INV_Misc_Food_14" },
    { id = "hp", name = "Fortitude", text = "25 more\nmaximum health", icon = ICON .. "Spell_Holy_WordFortitude" },
}

------------------------------------------------------------------------
-- Murloc brains
------------------------------------------------------------------------
local function Fire(m, spread)
    local a = math.atan2 and math.atan2(p.y - m.y, p.x - m.x) or math.atan(p.y - m.y, p.x - m.x)
    a = a + (spread or 0)
    bolts[#bolts + 1] = { x = m.x + cos(a) * 0.35, y = m.y + sin(a) * 0.35, dx = cos(a), dy = sin(a), dmg = m.k.bolt, left = 6, shot = m.k.shot, lit = m.k.lit }
end

-- something bursts out of the ground after a moment's warning
local function Burst(m, x, y, delay)
    if not Solid(x, y) then hazards[#hazards + 1] = { x = x, y = y, wait = delay, full = delay, left = 0.45, dmg = m.k.dmg * 0.9, pic = PIC[m.k.burst], chill = m.k.king, lit = m.k.lit, r = 0.62 } end
end
local MOVES = {
    fan = function(m)
        local n = m.hp < m.max * 0.5 and 2 or 1
        for i = -n, n do Fire(m, i * 0.24) end
        Noise("bolt") end,
    ring = function(m) for i = 0, 13 do Fire(m, i * PI / 7 + 0.1) end; Noise("bolt") end,
    burst = function(m)
        for i = 0, m.angry and 6 or 3 do
            local a, r = random() * 2 * PI, i == 0 and 0 or 0.7 + random() * 1.5
            Burst(m, p.x + cos(a) * r, p.y + sin(a) * r, 0.85 + i * 0.09)
        end
        Noise(m.k.king and "ice" or "explode") end,
    line = function(m)
        local dx, dy = p.x - m.x, p.y - m.y
        local d = max(0.1, sqrt(dx * dx + dy * dy))
        dx, dy = dx / d, dy / d
        for s = m.angry and -1 or 0, m.angry and 1 or 0 do
            local c, n = cos(s * 0.45), sin(s * 0.45)
            for i = 1, 11 do Burst(m, m.x + (dx * c - dy * n) * i * 0.85, m.y + (dy * c + dx * n) * i * 0.85, 0.3 + i * 0.1) end
        end
        Noise(m.k.king and "ice" or "explode") end,
    rush = function(m)
        local dx, dy = p.x - m.x, p.y - m.y
        local d = max(0.1, sqrt(dx * dx + dy * dy))
        m.rush, m.rx, m.ry, m.gored = 0.95, dx / d, dy / d, nil
        Noise("boss") end,
}

function MOVES.slam(m)
    if (m.far or 9) > 3.4 then MOVES.rush(m) return end       -- too far off to hit you: run at you instead
    for i = 1, 7 do Burst(m, m.x + cos(i * 0.898) * 1.15, m.y + sin(i * 0.898) * 1.15, 0.55) end
    for i = 1, 11 do Burst(m, m.x + cos(i * 0.571) * 2.2, m.y + sin(i * 0.571) * 2.2, 0.95) end
    Noise("explode")
end

local function Think(m, dt)
    if team then local t = C.Nearest(m); if not t then return end; Be(t) end     -- in co-op: after whoever is closest
    local k = m.k
    if m.ouch then m.ouch = m.ouch - dt; if m.ouch <= 0 then m.ouch = nil end end
    if m.poison then
        m.poison = m.poison - dt
        m.tick = (m.tick or 0.5) - dt
        if m.tick <= 0 then
            m.tick = 0.5
            HurtMob(m, 1, "poison")
            if m.dead then return end
        end
        if m.poison <= 0 then m.poison = nil end
    end
    if m.still then
        m.still = m.still - dt
        if m.still > 0 then return end
        m.still, m.ice = nil, nil
    end
    if m.fear then m.fear = m.fear - dt; if m.fear <= 0 then m.fear = nil end end
    if p.stealth and not m.fear then m.wind, m.casting, m.cool = nil, nil, max(m.cool, 0.4) return end      -- where did you go?
    m.look = m.look - dt
    if m.look <= 0 then
        m.look = 0.15 + random() * 0.1
        m.sees, m.far = Sees(m, p)
        if m.sees and m.far < 13 and not m.awake then Wake(m) end
    end
    if not m.awake then return end
    if m.poseFor then m.poseFor = m.poseFor - dt; if m.poseFor <= 0 then m.pose, m.poseFor = nil, nil end end
    local dx, dy = p.x - m.x, p.y - m.y
    local d = max(0.001, sqrt(dx * dx + dy * dy))
    m.far = d
    m.cool = m.cool - dt
    if m.rush then                                   -- charging: straight ahead until it hits something
        m.rush = m.rush - dt
        m.step = m.step + dt * 16
        if d < 0.95 and not m.gored then m.gored = true; HurtYou(k.dmg); p.shove = { m.rx * 5, m.ry * 5, 0.22 } end
        if m.rush <= 0 or not Slide(m, m.rx * 6 * dt, m.ry * 6 * dt, min(k.wide, 0.3)) then m.rush = nil; m.cool = max(m.cool, 0.9) end
        return
    end

    -- winding up a hit or a bolt: it stands still, so you can see it coming
    if m.wind then
        m.wind = m.wind - dt
        if m.wind > 0 then return end
        m.wind = nil
        if m.casting then
            m.casting = nil
            if k.boss then MOVES[m.move or "fan"](m) else Fire(m); Noise("bolt") end
        elseif d < (k.arm and k.arm + 0.3 or k.boss and 1.7 or 1.15) then HurtYou(k.dmg) end
        return
    end
    if k.arm and m.cool <= 0 and d < k.arm then m.combo = (m.combo or 0) + 1 end
    if d < (k.arm or k.boss and 1.45 or 0.85) and not m.fear and (m.combo or 0) % 4 ~= 3 then
        if m.cool <= 0 then m.wind = k.boss and 0.5 or 0.32; m.cool = 1.0; m.pose, m.poseFor = 4, 0.8; G.Voice(m, "hit") end
        return
    end
    if (k.bolt or k.moves) and m.sees and d < (k.boss and 13 or 10) and m.cool <= 0 and not m.fear then
        m.wind, m.casting = k.boss and 0.6 or 0.45, true
        G.Voice(m, "hit")
        if k.moves then
            m.turn = (m.turn or random(#k.moves)) % #k.moves + 1
            m.move = k.moves[m.turn]
            m.pose, m.poseFor = (m.move == "line" or m.move == "fan") and 3 or 5, 1.1
        end
        m.cool = k.every * (0.8 + random() * 0.5) * (k.boss and m.hp < m.max * 0.5 and 0.7 or 1)
        return
    end
    -- casters like some room
    if k.bolt and m.sees and not m.fear and d < (k.boss and 2.6 or 3.5) and not (k.boss and m.hp < m.max * 0.5) then return end

    m.step = m.step + dt * k.speed * 4
    local speed = k.speed * (lv.hard or 1) * (m.pace or 1) * dt
    local tx, ty = dx / d, dy / d
    if not m.sees or m.stuck or m.fear then
        -- round the corner: head for the open neighbour that is closest to you (or furthest, if scared)
        local cx, cy = floor(m.x), floor(m.y)
        local here = cy * gw + cx
        local best, bx, by = steps[here] or 999, cx, cy
        for i = 1, 4 do
            local nx, ny = i == 1 and cx - 1 or i == 2 and cx + 1 or cx, i == 3 and cy - 1 or i == 4 and cy + 1 or cy
            local s = steps[ny * gw + nx]
            if s and (m.fear and s > best or not m.fear and s < best) then best, bx, by = s, nx, ny end
        end
        tx, ty = bx + 0.5 - m.x, by + 0.5 - m.y
        local l = sqrt(tx * tx + ty * ty)
        if l > 0.01 then tx, ty = tx / l, ty / l end
        if m.stuck then m.stuck = m.stuck - dt; if m.stuck <= 0 then m.stuck = nil end end
    end
    -- don't stand inside each other
    for _, o in ipairs(mobs) do
        if o ~= m and not o.dead then
            local ox, oy = m.x - o.x, m.y - o.y
            local q = ox * ox + oy * oy
            if q < 0.3 and q > 0.0001 then q = sqrt(q); tx, ty = tx + ox / q * 0.6, ty + oy / q * 0.6 end
        end
    end
    if not Slide(m, tx * speed, ty * speed, min(k.wide, 0.3)) and not m.stuck then m.stuck = 0.6 end
end

-- The mouse: you turn exactly as far as it moves, with no dead spot and nothing smoothed, and near the
-- left and right edges you keep turning. The crosshair stays in the middle.
-- (An addon can't lock the pointer, so it counts in the view and a little way past its edges.)
local function ReadMouse()
    if Remote() then p.aimX, p.aimY, p.inside = W / 2, HORIZON, true; if cur.a then p.a = cur.a end return 0 end
    p.aimX, p.aimY, p.inside = W / 2, HORIZON, false
    if A.Look then
        -- the desktop app can lock the pointer: every sideways move turns you exactly that far,
        -- up and down do nothing, and there are no edges to run into
        if not ui.mouse then return 0 end
        p.inside, p.mx = true, nil
        local dx = A.Look()
        if dx then p.a = p.a + dx * 0.0055 * opt.mouse / 5 end
        return 0
    end
    local s, left, bottom = root:GetEffectiveScale(), root:GetLeft(), root:GetBottom()
    if not ui.mouse or not GetCursorPosition or not (s and left and bottom) then p.mx = nil return 0 end
    local x, y = GetCursorPosition()
    x, y = x / s - left, y / s - bottom
    if x < -90 or x > W + 90 or y < -60 or y > H + 60 then p.mx = nil return 0 end
    p.inside = true
    if y < HUD_H or y > H then p.mx = nil return 0 end          -- on the buttons: the view holds still
    local quick = opt.mouse / 5
    local moved = p.mx and max(-150, min(150, x - p.mx)) or 0
    p.mx = x
    p.a = p.a + moved * 0.0055 * quick
    local off = (x - W / 2) / (W / 2)
    local edge = min(1, max(0, abs(off) - 0.6) / 0.4)
    return (off < 0 and -1 or 1) * edge * 3.2 * quick
end

local function MoveYou(dt)
    local spin = ReadMouse()
    if p.charge then                                   -- flying at someone
        local m = p.charge
        local dx, dy = m.x - p.x, m.y - p.y
        local d = sqrt(dx * dx + dy * dy)
        p.chargeFor = p.chargeFor - dt
        if d < 0.95 or m.dead or p.chargeFor <= 0 or not Slide(p, dx / d * 11 * dt, dy / d * 11 * dt, RADIUS) then
            p.charge = nil
            if d < 1.6 and not m.dead then Hold(m, 2.2); HurtMob(m, 5, "spell"); Noise("slash"); recoil = 1.2 end
        end
        bob = bob + dt * 16
        return
    end
    local turn = (Held("RIGHT") and 1 or 0) - (Held("LEFT") and 1 or 0)
    local side = (Held("E") and 1 or 0) - (Held("Q") and 1 or 0)
    if ui.mouse and p.inside then side, turn = max(-1, min(1, side + turn)), 0 end     -- with the mouse, A and D sidestep
    if turn == 0 then p.turn = 0
    else
        if turn ~= p.turning then p.turn = 0 end    -- changing direction starts slow again
        p.turn = min(1, p.turn + dt * 3)
        p.a = p.a + turn * (TURN_SLOW + (TURN_FAST - TURN_SLOW) * p.turn) * dt
    end
    p.turning = turn
    p.a = p.a + spin * dt
    if p.spin then p.spin = p.spin - dt; if p.spin <= 0 then p.spin = nil end end
    if p.shove then
        p.shove[3] = p.shove[3] - dt
        Slide(p, p.shove[1] * dt, p.shove[2] * dt, RADIUS)
        if p.shove[3] <= 0 then p.shove = nil end
    end
    local fast = class.speed * (p.sprint and 1.7 or 1) * (p.chill and 0.6 or 1) * (p.brew or 1) * p.worn.run * (p.bless > 0 and 1.1 or 1)
    local go = (Held("UP") and MOVE or Held("DOWN") and -BACK or 0) * fast
    side = side * STRAFE * fast
    if go ~= 0 or side ~= 0 then
        local c, s = cos(p.a), sin(p.a)
        Slide(p, (c * go - s * side) * dt, (s * go + c * side) * dt, RADIUS)
        bob = bob + dt * 9
    end
end

local TIMED = { "lust", "berserk", "wall", "stealth", "ambush", "sprint", "casting", "chill" }
local function UseGun(dt)
    p.cool = max(0, p.cool - dt)
    for i = 1, 3 do p.cd[i] = max(0, p.cd[i] - dt) end
    for _, k in ipairs(TIMED) do
        if p[k] then p[k] = p[k] - dt; if p[k] <= 0 then p[k] = nil end end
    end
    if p.ring then p.ring[4] = p.ring[4] - dt; if p.ring[4] <= 0 then p.ring = nil end end
    if p.reload then
        p.reload = p.reload - dt
        if p.reload <= 0 then
            p.reload = nil
            local n = min(p.magMax - p.mag, p.ammo)
            p.mag, p.ammo = p.mag + n, p.ammo - n
        end
        return
    end
    if p.swing then p.swing = p.swing - dt; if p.swing <= 0 then p.swing = nil end end
    if p.mag <= 0 and p.ammo > 0 and not p.sword then Reload() return end
    if (Held("SPACE") or p.trigger) and p.cool <= 0 and not won and not p.charge then if p.sword then Swing() else Shoot() end end
end

-- the hunter's boar: bites whoever it can see, otherwise comes back to you
local function MovePet(dt)
    if not pet then return end
    pet.left, pet.cool = pet.left - dt, pet.cool - dt
    if pet.left <= 0 then Puff(PIC.puff, pet.x, pet.y, 0.3, 0.6, 0.3); pet = nil return end
    local prey, far
    for _, m in ipairs(mobs) do
        if not m.dead then
            local d = sqrt((m.x - pet.x) ^ 2 + (m.y - pet.y) ^ 2)
            if d < 7 and (not far or d < far) and Sees(pet, m) then prey, far = m, d end
        end
    end
    local tx, ty
    if prey then
        if far < 0.8 then
            if pet.cool <= 0 then pet.cool = 0.7; pet.bite = 0.25; HurtMob(prey, 2.5) end
        else tx, ty = (prey.x - pet.x) / far, (prey.y - pet.y) / far end
    else
        local cx, cy = floor(pet.x), floor(pet.y)
        local best, bx, by = steps[cy * gw + cx] or 999, nil, nil
        if best > 1 then
            for i = 1, 4 do
                local nx, ny = i == 1 and cx - 1 or i == 2 and cx + 1 or cx, i == 3 and cy - 1 or i == 4 and cy + 1 or cy
                local s = steps[ny * gw + nx]
                if s and s < best then best, bx, by = s, nx, ny end
            end
        end
        if bx then
            tx, ty = bx + 0.5 - pet.x, by + 0.5 - pet.y
            local l = sqrt(tx * tx + ty * ty)
            if l > 0.01 then tx, ty = tx / l, ty / l end
        end
    end
    if pet.bite then pet.bite = pet.bite - dt; if pet.bite <= 0 then pet.bite = nil end end
    if tx then Slide(pet, tx * 3.4 * dt, ty * 3.4 * dt, 0.22); pet.step = pet.step + dt * 10 end
end

local function PickUp(dt)
    for i = #items, 1, -1 do
        local it = items[i]
        if it.left then it.left = it.left - dt end
        if it.left and it.left <= 0 then
            Puff(PIC.puff, it.x, it.y, 0.2, 0.3, 0.3)
            table.remove(items, i)
        elseif it.gone then
            it.gone = it.gone - dt
            if it.gone <= 0 then it.gone = nil end
        elseif it.kind == "trap" then
            for _, m in ipairs(mobs) do
                if not m.dead and abs(m.x - it.x) < 0.75 and abs(m.y - it.y) < 0.75 then
                    table.remove(items, i)
                    Boom(it.x, it.y, 2.2, 14)
                    break
                end
            end
        elseif not p.down and abs(it.x - p.x) < 0.5 and abs(it.y - p.y) < 0.5 then
            local took
            local most = p.gun.mag * 4
            if it.kind == "ammo" and p.ammo < most then
                local n = floor(p.gun.mag * (it.few and 0.5 or 1))
                p.ammo = min(most, p.ammo + n); took = "+" .. n .. " bullets"
                Sound("coin")
            elseif it.kind == "potion" and p.hp < p.maxhp then
                p.hp = min(p.maxhp, p.hp + 30); took = "+30 health"
                Sound("eat")
            elseif it.kind == "max" then p.mag, p.ammo, p.hp = p.magMax, most, p.maxhp; took = "Max everything!"; Noise("heal")
            elseif it.kind == "x2" then z.double = 25; took = "Double gold!"; Noise("cast")
            elseif it.kind == "insta" then z.insta = 20; took = "One hit kills!"; Noise("cast")
            elseif it.kind == "ko" then
                took = "Knockout!"; Noise("explode"); p.ring = { 1, 0.9, 0.7, 0.5 }
                for q = 1, #mobs do local m = mobs[q]; if not m.dead then HurtMob(m, m.k.boss and 40 or 9999) end end
            elseif it.kind == "lust" then p.lust = 9; took = "Bloodlust! Shoot faster"; Noise("cast")
            elseif it.kind == "berserk" then p.berserk = 9; took = "Berserking! Double damage"; Noise("cast") end
            if took then
                Say(took, 1)
                if it.back then it.gone = it.back else table.remove(items, i) end
            end
        end
    end
end

------------------------------------------------------------------------
-- The game
------------------------------------------------------------------------
function Refit()                                  -- what your upgrades add up to
    p.magMax = floor(p.gun.mag * (1 + 0.4 * p.up.mag) + 0.5)
    p.maxhp = floor((class.hp + 25 * p.up.hp + 50 * p.up.hp2 + 100 * p.bless) * (p.bless > 0 and 1.1 or 1) + 0.5)
    G.Wear()
    p.maxhp = p.maxhp + p.worn.hp
    p.might = (1 + p.bless) * (p.bless > 0 and 1.1 or 1) * p.worn.dmg
end

-- gear, only in the secret mode. One piece for each place; two and four of a set do something extra
G.PLACES = { { id = "head", name = "Helm", text = "8% more\ndamage" }, { id = "chest", name = "Armor", text = "40 more\nhealth" },
    { id = "hands", name = "Gloves", text = "attack 6%\nfaster" }, { id = "feet", name = "Boots", text = "run 6%\nfaster" } }
G.SETS = {
    { name = "Stonewall", color = { 0.62, 0.74, 0.95 }, icons = { "INV_Helmet_03", "INV_Chest_Plate04", "INV_Gauntlets_04", "INV_Boots_Plate_01" }, two = "take 12% less damage", four = "take 30% less" },
    { name = "Emberforged", color = { 1, 0.55, 0.2 }, icons = { "INV_Helmet_08", "INV_Chest_Plate06", "INV_Gauntlets_10", "INV_Boots_Plate_03" }, two = "10% more damage", four = "kills can explode" },
    { name = "Nightstalker", color = { 0.75, 0.5, 1 }, icons = { "INV_Helmet_04", "INV_Chest_Leather_08", "INV_Gauntlets_05", "INV_Boots_05" }, two = "abilities ready 15% sooner", four = "15% chance to hit twice as hard" },
    { name = "Bloodmoon", color = { 1, 0.3, 0.35 }, icons = { "INV_Helmet_06", "INV_Chest_Chain", "INV_Gauntlets_06", "INV_Boots_07" }, two = "heal 2 for each kill", four = "heal 5, attack 10% faster" },
}
function G.Count(set)
    local n = 0
    for _, v in pairs(p.gear or {}) do if v == set then n = n + 1 end end
    return n
end
function G.Wear()                                 -- what everything you wear adds up to
    local g = p.gear or {}
    local o = { hp = g.chest and 40 or 0, dmg = g.head and 1.08 or 1, rate = g.hands and 1.06 or 1, run = g.feet and 1.06 or 1, take = 1, cd = 1, heal = 0, crit = 0, boom = 0 }
    local a, b, c, d = G.Count(1), G.Count(2), G.Count(3), G.Count(4)
    if a >= 4 then o.take = 0.7 elseif a >= 2 then o.take = 0.88 end
    if b >= 2 then o.dmg = o.dmg * 1.1 end
    if b >= 4 then o.boom = 0.25 end
    if c >= 2 then o.cd = 0.85 end
    if c >= 4 then o.crit = 0.15 end
    if d >= 4 then o.heal, o.rate = 5, o.rate * 1.1 elseif d >= 2 then o.heal = 2 end
    p.worn = o
end

local function BuildCards()
    if ui.cards then return end
    ui.cards = {}
    local f = Layer(8)
    ui.screen = f
    f:EnableMouse(true)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.06, 0.05, 0.12, 1)
    ui.head = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); ui.head:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, H - 20)
    ui.foot = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); ui.foot:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, 15); ui.foot:SetWidth(W - 20)
    for i = 1, 5 do
        local c = CreateFrame("Button", nil, f)
        c.edge = c:CreateTexture(nil, "BACKGROUND"); c.edge:SetAllPoints()
        c.back = c:CreateTexture(nil, "BORDER"); c.back:SetPoint("CENTER", c, "CENTER", 0, 0); c.back:SetColorTexture(0.12, 0.10, 0.2, 1)
        local hl = c:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.16)
        c.pic = c:CreateTexture(nil, "ARTWORK"); c.pic:SetPoint("TOP", c, "TOP", 0, -8)
        c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.text:SetPoint("TOP", c.name, "BOTTOM", 0, -4)
        c.icons, c.lines = {}, {}
        for k = 1, 3 do
            c.icons[k] = c:CreateTexture(nil, "ARTWORK"); c.icons[k]:SetSize(22, 22); c.icons[k]:SetPoint("TOPLEFT", c, "TOPLEFT", 6, -132 - (k - 1) * 37)
            c.icons[k]:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            c.lines[k] = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.lines[k]:SetPoint("LEFT", c.icons[k], "RIGHT", 4, 0)
            c.lines[k]:SetWidth(56); c.lines[k]:SetJustifyH("LEFT")
        end
        c:SetScript("OnClick", function() G.Pick(i) end)
        ui.cards[i] = c
    end
    -- the secret mode: a locked bar until every level has been beaten
    local s = CreateFrame("Button", nil, f)
    s:SetSize(467, 30); s:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, 42)
    s.edge = s:CreateTexture(nil, "BACKGROUND"); s.edge:SetAllPoints()
    s.back = s:CreateTexture(nil, "BORDER"); s.back:SetSize(463, 26); s.back:SetPoint("CENTER", s, "CENTER", 0, 0)
    local hl = s:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.12)
    s.pic = s:CreateTexture(nil, "ARTWORK"); s.pic:SetSize(24, 24); s.pic:SetPoint("LEFT", s, "LEFT", 6, 0)
    s.text = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); s.text:SetPoint("CENTER", s, "CENTER", 12, 0)
    s:SetScript("OnClick", function() G.Pick(6) end)
    ui.secret = s
end

local function Card(i, x, w, h, color, pic, size, name, text)
    local c = ui.cards[i]
    c:SetSize(w, h); c:ClearAllPoints(); c:SetPoint("CENTER", root, "BOTTOMLEFT", x, H / 2 + 9)
    c.back:SetSize(w - 4, h - 4); c.edge:SetColorTexture(color[1], color[2], color[3], 0.9)
    c.pic:SetSize(size, size); c.pic:SetTexture(pic[1]); c.pic:SetTexCoord(pic[2], pic[3], pic[4], pic[5])
    c.name:ClearAllPoints(); c.name:SetPoint("TOP", c, "TOP", 0, -14 - size)
    c.name:SetText(i .. ". " .. name); c.name:SetTextColor(color[1], color[2], color[3])
    c.text:SetText(text)
    for k = 1, 3 do c.icons[k]:Hide(); c.lines[k]:SetText("") end
    c:Show()
    return c
end

local function Unlocked() return A.db and A.db.undead end
local function ShowSecret()
    local s, u = ui.secret, Unlocked()
    if u then
        local on = ui.undead
        s.edge:SetColorTexture(0.4, 1, 0.45, on and 1 or 0.6); s.back:SetColorTexture(on and 0.10 or 0.07, on and 0.30 or 0.13, on and 0.13 or 0.10, 1)
        Put(s.pic, KIND.undead.pics[3])
        s.text:SetText(on and "|cff80ff90Night of the Undead is ON.|r Now pick your class. (6 turns it off)"
            or ("|cff80ff906. Night of the Undead|r  -  how long can you last?  Best: %s"):format((u.best or 0) > 0 and ("round %d, %d points"):format(u.best, u.score or 0) or "none yet"))
    else
        s.edge:SetColorTexture(0.45, 0.45, 0.5, 0.8); s.back:SetColorTexture(0.07, 0.07, 0.09, 1)
        Put(s.pic, PIC.lock)
        s.text:SetText("|cffaaaaaaSECRET MODE - LOCKED.|r  Beat every level with any class to unlock it")
    end
    s:Show()
end

function G.Foot()
    ui.foot:SetText("Press 1 to 5 or click.  In the game: 1, 2, 3 abilities, 4 swaps to your gun, M mouse.  |cffffd100G: graphics " .. (opt.low and "low" or "high") .. "|r")
end
local function PickClass()
    phase = "class"
    ui.head:SetText("Pick your class")
    G.Foot()
    for i, cl in ipairs(CLASSES) do
        local c = Card(i, W / 2 + (i - 3) * 94, 91, 238, cl.color, cl.faces[1], 72, cl.name, (cl.sword and cl.sword.name or cl.gun.name) .. "\n" .. cl.hp .. " health")
        for k = 1, 3 do
            local a = ABILITY[cl.abilities[k]]
            c.icons[k]:SetTexture(a.icon); c.icons[k]:Show(); c.lines[k]:SetText(a.name)
        end
    end
    ShowSecret()
    if team then ui.secret:Hide(); ui.head:SetText(("Pick your class  -  co-op, %d players"):format(#team)) end
    ui.screen:Show()
end

function G.Upgrade()
    phase = "upgrade"
    ui.secret:Hide()
    ui.head:SetText("Pick an upgrade")
    ui.foot:SetText(z and ("Next: round %d.  Your score so far: %d"):format(z.round + 1, score) or ("Next: %s"):format(LEVELS[level + 1].name))
    local pool = {}
    for _, u in ipairs(UPGRADES) do if (u.id ~= "swift" or p.blade) and (u.id ~= "mag" and u.id ~= "reload" or not p.gun.mana) then pool[#pool + 1] = u end end
    local odd = not team and not lv.rush and random() < (G.odds or 0.08) and random(3)          -- once in a while: a surprise
    ui.offer = {}
    for i = 1, 3 do
        local u = table.remove(pool, random(#pool))
        if i == odd then u = { id = "surprise", name = "Surprise!", text = "Great blessing\nor great trouble?", icon = ICON .. "INV_Misc_Gift_01" } end
        ui.offer[i] = u
        Card(i, W / 2 + (i - 2) * 150, 140, 170, { 0.95, 0.76, 0.24 }, { u.icon, 0.08, 0.92, 0.08, 0.92 }, 56, u.name, u.text)
    end
    ui.cards[4]:Hide(); ui.cards[5]:Hide()
    ui.screen:Show()
end

function G.Vendor()
    phase = "vendor"
    p.trigger = nil
    ui.secret:Hide()
    z.set = z.set or random(#G.SETS)
    local set, wait = G.SETS[z.set], (z.gearAt or 0) - z.round
    z.price = floor((1200 + 200 * max(1, z.round)) / 50) * 50
    ui.head:SetText(wait > 0 and ("Mogrin: come back in round %d"):format(z.gearAt) or ("Mogrin the Outfitter   |cffffffffYou have %d gold|r"):format(floor(z.cash / 10)))
    ui.foot:ClearAllPoints(); ui.foot:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, 44)
    ui.foot:SetText(("|cffffd100%s set: you wear %d of 4.|r  2 pieces: %s.  4 pieces: %s.\nOne piece every 3 rounds. He has another set each round."):format(set.name, G.Count(z.set), set.two, set.four))
    for i, o in ipairs(G.PLACES) do
        local on = p.gear and p.gear[o.id]
        local state = on == z.set and "|cff80ff80you wear it|r" or wait > 0 and "|cff999999sold out|r" or ("|cff%s%d gold|r"):format(z.cash >= z.price and "ffd100" or "ff6060", z.price / 10)
        Card(i, W / 2 + (i - 3) * 94, 91, 190, set.color, { ICON .. set.icons[i], 0.08, 0.92, 0.08, 0.92 }, 48, o.name, o.text .. "\n\n" .. state .. (on and on ~= z.set and "\n\n|cff999999now: " .. G.SETS[on].name .. "|r" or ""))
    end
    Card(5, W / 2 + 188, 91, 190, { 0.7, 0.7, 0.75 }, { ICON .. "Ability_Rogue_Sprint", 0.08, 0.92, 0.08, 0.92 }, 48, "Leave", "back to\nthe fight")
    ui.screen:Show()
end
local function Deal(i)
    local o = G.PLACES[i]
    if o then
        if (z.gearAt or 0) > z.round or p.gear and p.gear[o.id] == z.set then Sound("lose") return end
        if z.cash < z.price then Sound("lose"); ui.head:SetText(("You need %d more gold"):format(ceil((z.price - z.cash) / 10))) return end
        z.cash = z.cash - z.price
        p.gear = p.gear or {}
        p.gear[o.id] = z.set
        z.gearAt = z.round + 3
        local was = p.maxhp
        Refit()
        p.hp = min(p.maxhp, p.hp + max(0, p.maxhp - was))
        Sound("coin")
        local n = G.Count(z.set)
        Say(("%s %s!%s"):format(G.SETS[z.set].name, o.name, (n == 2 or n == 4) and ("  %d pieces: %s"):format(n, n == 2 and G.SETS[z.set].two or G.SETS[z.set].four) or ""), 3)
    elseif i ~= 5 then return end
    ui.foot:ClearAllPoints(); ui.foot:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, 15)
    phase, p.trigger, p.mx = "play", nil, nil
    ui.screen:Hide()
    G.Draw()
end

function C.NewHero(i)                         -- a fresh hero of this class, as p
    class = CLASSES[i]
    p = { x = 0, y = 0, a = 0, turn = 0, hp = class.hp, maxhp = class.hp, mag = class.gun.mag, ammo = class.gun.ammo, cool = 0, shots = 0, hits = 0, gun = class.gun, blade = class.sword,
        cd = { 0, 0, 0 }, cdMax = { 1, 1, 1 }, shield = 0, aimX = W / 2, aimY = HORIZON,
        up = { dmg = 0, rate = 0, mag = 0, reload = 0, cd = 0, leech = 0, hp = 0, hp2 = 0, swift = 0 }, might = 1, bless = 0 }
    Refit()
    p.sword = class.sword and true
end
-- Night of the Undead: everyone starts with a pistol; the class's own weapons are bought in the hall
G.PISTOL = { name = "Pistol", mag = 12, ammo = 60, rate = 0.3, dmg = 1.7, spread = 0.008, reload = 0.9, sound = "shot", kick = 0.55, center = true }
function G.Pistol()
    p.gun, p.blade, p.sword = G.PISTOL, nil, nil
    p.mag, p.ammo = G.PISTOL.mag, G.PISTOL.ammo
    Refit()
end
function C.ShowHero()                         -- your arms and ability buttons
    G.armIs = nil
    for k = 1, 3 do G.slots[k].icon:SetTexture(ABILITY[class.abilities[k]].icon) end
end

function G.Pick(i)
    if phase == "vendor" and A.State() == "play" then Deal(i) return end
    if A.State() ~= "play" then return end
    if phase == "class" and i == 6 then
        if team then return end
        if Unlocked() then ui.undead = not ui.undead; Sound("pick"); ShowSecret()
        else Sound("lose"); ui.head:SetText("Locked! Beat every level first") end
        return
    end
    if phase == "class" then
        if not CLASSES[i] then return end
        lastClass = i
        if team then                                 -- co-op: the level starts when everyone has picked
            if NET.host then C.CoopPick(me, i)
            elseif not me.picked then
                C.NewHero(i); C.ShowHero()
                me.picked, me.classN = true, i
                NET.send("h", "class|" .. i)
                Sound("pick"); ui.head:SetText("Waiting for the others to pick...")
            end
            return
        end
        C.NewHero(i)
        C.ShowHero()
        if ui.undead and Unlocked() then
            z = { round = 0, left = 0, wait = 0, gap = 0, drops = 0, cash = 500, rest = 0, pause = 4, doors = {}, shop = {} }
            G.Pistol()
            LoadLevel(0)
        else LoadLevel(1) end
    elseif phase == "upgrade" then
        local u = ui.offer[i]
        if not u then return end
        if team then
            if NET.host then C.CoopUp(me, u.id)
            elseif not me.picked then me.picked = true; NET.send("h", "up|" .. u.id); Sound("pick"); ui.head:SetText("Waiting for the others to pick...") end
            return
        end
        C.ApplyUp(u.id)
        if z then                                    -- same place, next round
            z.pause, p.mx = 2, nil
            if u.id == "surprise" then if random() < 0.5 then G.Bless() else z.doom = true; Noise("kingroar"); Say("Uh oh...", 2) end end
        elseif u.id ~= "surprise" then LoadLevel(level + 1)
        elseif random() < 0.5 then LoadLevel(level + 1); G.Bless()
        else p.hp = p.maxhp; LoadLevel(-1); Noise("kingroar") end
    else return end
    Sound("pick")
    phase, p.trigger = "play", nil
    ui.screen:Hide()
    G.Draw()
end

function G.Start(field)
    G.fresh = nil
    if A.db then A.db.murloc = A.db.murloc or opt; opt = A.db.murloc; SetView() end
    BuildScreen(field)
    BuildCards()
    if not G.viewBtn then                            -- in the window's bottom bar: click for more, right click for less
        for i, name in ipairs({ "mouseBtn", "viewBtn" }) do
            local b = CreateFrame("Button", nil, field:GetParent(), "UIPanelButtonTemplate")
            b:SetSize(74, 22); b:SetPoint("BOTTOMRIGHT", -28 - (i - 1) * 77, 14)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", function(_, button) G.Setting(i == 1 and "mouse" or "fov", button ~= "RightButton") end)
            G[name] = b
        end
    end
    G.viewBtn:SetText("View " .. opt.fov); G.mouseBtn:SetText("Mouse " .. opt.mouse)
    G.viewBtn:Show(); G.mouseBtn:Show()
    root:Show()
    A.BeginDraw(); A.EndDraw()
    p, level, z = nil, 0, nil
    if team then for _, m in ipairs(team) do m.p, m.class, m.picked, m.shots, m.pet = nil, nil, nil, {}, nil end; cur = nil end
    queen, G.met, G.metAll, G.scene = nil, nil, nil, nil
    if G.stage then G.stage:Hide() end
    score, clock, hurt, flash, recoil, bob, won, leaving = 0, 0, 0, 0, 0, 0, nil, nil
    PickClass()
    A.SetInfo("")
end

function G.Stop()
    if team and not G.fresh then                                     -- leaving a co-op game: tell the others
        if NET.host then NET.send("*", "over|" .. G._Pack({ score, "The host left the game.", "Game ended" }))
        else NET.send("h", "bye") end
        G.EndCoop()
    end
    A.Music(nil)
    if root then root:Hide(); G.viewBtn:Hide(); G.mouseBtn:Hide() end
end

function G.Key(key)
    if key == "-" or key == "=" then G.Setting("fov", key == "=") return end
    if key == "[" or key == "]" then G.Setting("mouse", key == "]") return end
    if key == "G" then
        G.Setting("low"); Say(opt.low and "Graphics: low (faster)" or "Graphics: high", 2)
        if phase == "class" then G.Foot() end
        return
    end
    local n = tonumber(key)
    if phase == "scene" then if key == "SPACE" or key == "F" or n then G.SkipScene() end return end
    if phase ~= "play" then
        if n then G.Pick(n) elseif key == "F" and phase == "vendor" then G.Pick(5) elseif key == "SPACE" and phase == "class" then G.Pick(lastClass) end
        return
    end
    if key == "R" then C.Act("r")
    elseif key == "M" then ui.mouse = not ui.mouse; Say(ui.mouse and "Mouse on: move to turn, click to shoot" or "Mouse off", 2)
    elseif n and n <= 3 then C.Act("a" .. n)
    elseif n == 4 then C.Act("s")
    elseif key == "F" then C.Act("f") end
end

-- a click in the view turns the mouse on; after that it shoots. Right click is ability 1.
function G.Click(button)
    if A.State() ~= "play" or phase ~= "play" then return end
    if A.LockMouse and not A.MouseLocked() then          -- the desktop app: the first click takes the pointer
        A.LockMouse()
        if not ui.mouse then ui.mouse = true; Say("Mouse on. Esc lets go", 2.5) end
        return
    end
    if not ui.mouse then ui.mouse = true; Say("Mouse on: move to turn, M turns it off", 2.5) return end
    if button == "RightButton" then C.Act("a1") else p.trigger = true end
end

local function Finish()
    if team then Be(me) end
    local acc = p.shots > 0 and floor(p.hits / p.shots * 100 + 0.5) or 0
    if z then
        local u, r = Unlocked() or {}, z.round
        local new = r > (u.best or 0)
        if new then u.best = r end
        u.score = max(u.score or 0, score)
        C.Over(score, ("%s made it to round %d%s. Accuracy %d%%"):format(class.name, r, new and ", your best yet" or "", acc), "Overrun!", "undead")
    elseif won then
        score = score + floor(p.hp) * 20 + max(0, 12000 - floor(clock) * 10)
        local first = A.db and not A.db.undead
        if first then A.db.undead = { best = 0, by = class.name, on = date and date("%Y-%m-%d") or "" } end       -- saved for good
        C.Over(score, ("%s beat the Frost King! Time %d:%02d, accuracy %d%%%s"):format(class.name, floor(clock / 60), floor(clock % 60), acc,
            first and "\n|cff80ff90Achievement: Dungeon Cleared!\nNight of the Undead is unlocked for good|r" or ""), "You win!")
    else
        C.Over(score, (p.drowned and (lv.flood and lv.flood[1] or "The tide") .. " got you in %s. Accuracy %d%%" or "You fell in %s. Accuracy %d%%"):format(lv.name, acc), "Mrglglgl!")
    end
end

-- bright specks drifting about you: sparks, spores, snow
local function Drift(dt)
    local a = lv.air
    if not a then return end
    local n = a.n or 16
    for i = 1, n do
        local s = air[i]
        if not s or s.z < -0.05 or s.z > (lv.tall or WALL) or abs(s.x - p.x) > 4 or abs(s.y - p.y) > 4 then
            s = s or {}
            s.x, s.y = p.x + random() * 7 - 3.5, p.y + random() * 7 - 3.5
            s.z = air[i] and (a.up > 0 and 0 or (lv.tall or WALL)) or random() * (lv.tall or WALL)
            s.w = random() * 6
            air[i] = s
        end
        s.z = s.z + a.up * dt * (0.7 + s.w * 0.1)
        s.x, s.y = s.x + sin(clock * 0.8 + s.w) * 0.3 * dt, s.y + cos(clock * 0.7 + s.w * 2) * 0.3 * dt
    end
end
local function Hazards(dt)
    for i = #hazards, 1, -1 do
        local h = hazards[i]
        if h.wait > 0 then
            h.wait = h.wait - dt
            if h.wait <= 0 then Each(function() if (h.x - p.x) ^ 2 + (h.y - p.y) ^ 2 < h.r * h.r then HurtYou(h.dmg, h.chill) end end) end
        else
            h.left = h.left - dt
            if h.left <= 0 then table.remove(hazards, i) end
        end
    end
    Each(function()
        for _, o in ipairs(pools) do
            if (o.x - p.x) ^ 2 + (o.y - p.y) ^ 2 < 0.14 and not leaving and not won then
                p.hp = p.hp - 6 * dt; hurt = max(hurt, 0.12)
            end
        end
    end)
end

G.TALK = {
    gulp    = { cut = 0.46, a = 0.15, b = 0.85, m = 0.2, n = 0.8, x = 0, y = 0, size = 1, "Well hey there, buddy! Nice pond, eh?", "Real sorry aboot your face, guy!" },
    tide    = { cut = 0.46, a = 0.15, b = 0.79, m = 0.2, n = 0.79, x = 0, y = 0, size = 1, "Tide's comin' in, guy!", "And I forgot my floaties, eh? Now I'm cranky!" },
    queen   = { cut = 0.335, a = 0.21, b = 0.73, m = 0.38, n = 0.6, x = 0.12, y = 0, size = 0.76, "Who tracked mud all over my throne room, eh?!", "That's it, pal! No pancakes for you!" },
    cinder  = { cut = 0.52, a = 0.31, b = 0.69, m = 0.34, n = 0.66, x = 0.08, y = 0.14, size = 0.84, "Is it hot in here, or is it just me, guy?", "Oh, it's me. I'm on fire. Sorry aboot that!" },
    gristle = { cut = 0.575, a = 0.25, b = 0.75, m = 0.27, n = 0.73, x = 0.08, y = 0.16, size = 0.84, "Nobody calls me bacon, buddy!", "I'm CANADIAN bacon, eh? Way fancier!" },
    forge   = { cut = 0.475, a = 0.28, b = 0.665, m = 0.35, n = 0.61, x = 0.12, y = 0.14, size = 0.76, "I brought a hammer, eh? And you look like a nail!", "Sorry in advance there, friend!" },
    king    = { cut = 0.5, a = 0.385, b = 0.615, m = 0.43, n = 0.57, x = 0.24, y = 0.2, size = 0.56, "Cold enough for ya, guy?", "I've been standin' here since hockey season!" },
    rush    = { "Surprise, buddy! We carpooled!", "And nobody paid for gas, eh? So we're all mad!" },
}
function G.SkipScene() if G.scene and G.scene.t > 0.5 then G.EndScene() end end
function G.EndScene()
    G.scene = nil
    G.stage:Hide()
    phase, p.trigger, p.mx = "play", nil, nil
end
function G.StartScene(m, all)
    local s = G.TALK[m.kind]
    if not s or G.plain then return end
    if not G.stage then
        local f = Layer(7)
        G.stage = f
        f:EnableMouse(true)
        f:SetScript("OnMouseDown", function() G.SkipScene() end)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.02, 0.02, 0.04, 1)
        f.back = f:CreateTexture(nil, "BORDER"); f.back:SetSize(W, H - 96); f.back:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, H / 2 + 14)
        f.glow = f:CreateTexture(nil, "BORDER", nil, 2); Put(f.glow, PIC.glow); f.glow:SetBlendMode("ADD"); f.glow:SetSize(430, 430); f.glow:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, H / 2 + 10)
        f.mouth = f:CreateTexture(nil, "ARTWORK", nil, 0); f.mouth:SetColorTexture(0.22, 0.03, 0.06, 1)
        f.bits = {}
        for i = 1, 4 do f.bits[i] = f:CreateTexture(nil, "ARTWORK", nil, i == 4 and 3 or 1) end
        for i = 1, 2 do
            local bar = f:CreateTexture(nil, "OVERLAY"); bar:SetColorTexture(0, 0, 0, 1); bar:SetSize(W, i == 1 and 34 or 62); bar:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, i == 1 and H - 17 or 31)
        end
        f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); f.name:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, H - 17)
        f.says = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge"); f.says:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, 38); f.says:SetWidth(W - 24)
        f.skip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.skip:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2, 9); f.skip:SetText("Space or click to skip")
    end
    local c = m.k.lit or m.k.tint or lv.light or { 0.5, 0.6, 1 }
    G.stage.back:SetColorTexture(c[1] * 0.14 + 0.03, c[2] * 0.14 + 0.03, c[3] * 0.14 + 0.05, 1)
    G.stage.glow:SetVertexColor(c[1], c[2], c[3], 0.45)
    G.stage.name:SetText(all and "ALL of the bosses" or m.k.name)
    G.scene = { m = m, s = s, lines = all and G.TALK.rush or s, line = 1, t = 0, said = 0, word = -1, lift = 0, x = 0 }
    phase, p.trigger = "scene", nil
    G.stage:Show()
    G.PlayScene(0)
end
function G.PlayScene(dt)
    local o, f = G.scene, G.stage
    o.t, o.said = o.t + dt, o.said + dt
    local text = o.lines[o.line]
    local shown = min(#text, floor(o.said * 21))
    local talking = shown < #text
    f.says:SetText(text:sub(1, shown))
    if o.said > #text / 21 + 1.2 then
        o.line, o.said, o.word = o.line + 1, 0, -1
        if not o.lines[o.line] then return G.EndScene() end
    end
    -- the top of the head flaps with every bit of a word
    local beat = floor(o.said * 9)
    if beat ~= o.word then
        o.word = beat
        o.lift = talking and beat % 2 == 0 and 14 + random() * 16 or 0
        o.x = o.lift > 0 and random() * 8 - 4 or 0
        if talking and beat % 7 == 0 then G.Voice(o.m, beat == 0 and "wake" or "hit") end
    end
    local s = o.s
    local pic = (o.m.k.king and KINGPIC or o.m.k.pics)[1]
    local tex = G.HD[pic[1]] or pic[1]
    local uw, vh, big = pic[3] - pic[2], pic[5] - pic[4], 236 / s.size
    local left, top = W / 2 - 118, 62 + 236                 -- the picture's corner on the screen, standing on the lower bar
    local function Bit(i, u0, u1, v0, v1, dx, dy)
        local t = f.bits[i]
        if u1 - u0 < 0.002 then t:Hide() return end
        t:SetTexture(tex); t:SetTexCoord(pic[2] + u0 * uw, pic[2] + u1 * uw, pic[4] + v0 * vh, pic[4] + v1 * vh)
        t:SetSize((u1 - u0) * big, (v1 - v0) * big); t:ClearAllPoints()
        t:SetPoint("CENTER", root, "BOTTOMLEFT", left + ((u0 + u1) / 2 - s.x) * big + dx, top - ((v0 + v1) / 2 - s.y) * big + dy)
        t:Show()
    end
    local b = s.y + s.size
    Bit(1, 0, 1, s.cut, b, 0, 0)
    Bit(2, 0, s.a, s.y, s.cut, 0, 0)
    Bit(3, s.b, 1, s.y, s.cut, 0, 0)
    Bit(4, s.a, s.b, s.y, s.cut, o.x, o.lift)
    if o.lift > 0 then
        f.mouth:SetSize((s.n - s.m) * big, o.lift + 3); f.mouth:ClearAllPoints()
        f.mouth:SetPoint("CENTER", root, "BOTTOMLEFT", left + ((s.m + s.n) / 2 - s.x) * big, top - (s.cut - s.y) * big + o.lift / 2)
        f.mouth:Show()
    else f.mouth:Hide() end
end

-- lines for the pause menu: a name, what it is now, and what the buttons do
local function Shown() if p and phase == "play" then G.Draw() end end
G.settings = {
    { "Mouse speed", function() return opt.mouse .. " of 10" end, function(up) if up and opt.mouse < 10 or not up and opt.mouse > 1 then G.Setting("mouse", up) end end },
    { "View", function() return opt.fov .. " degrees" end, function(up) if up and opt.fov < 110 or not up and opt.fov > 60 then G.Setting("fov", up); Shown() end end },
    { "Graphics", function() return opt.low and "Low (faster)" or "High" end, function(up) if up == (opt.low and true or false) then G.Setting("low") end end },
}
------------------------------------------------------------------------
-- Co-op: picking, levels, and what goes back and forth between the apps
------------------------------------------------------------------------
do
-- a small text form of a table (numbers, strings, true, lists and tables of them) and back
local Pack, Unpack
do
    local fmt, concat, tostr = string.format, table.concat, tostring
    local function Num(v)
        if v == floor(v) and abs(v) < 1e9 then return tostr(v) end
        local t = fmt("%.3f", v):gsub("0+$", "")
        return t
    end
    function Pack(v)
        local k = type(v)
        if k == "number" then return Num(v)
        elseif k == "string" then return '"' .. v:gsub('[\\"]', "\\%0"):gsub("\n", "\\n") .. '"'
        elseif k == "boolean" then return v and "T" or "F"
        elseif k == "table" then
            local out, n = {}, #v
            for i = 1, n do out[i] = Pack(v[i]) end
            for key, val in pairs(v) do
                if type(key) == "string" and type(val) ~= "function" then out[#out + 1] = key .. "=" .. Pack(val) end
            end
            return "{" .. concat(out, ",") .. "}"
        end
        return "F"
    end
    local s, i
    local function Value()
        local c = s:sub(i, i)
        if c == "{" then
            i = i + 1
            local t, n = {}, 0
            while s:sub(i, i) ~= "}" do
                local key = s:match("^([%a_][%w_]*)=", i)
                if key then i = i + #key + 1; t[key] = Value() else n = n + 1; t[n] = Value() end
                if s:sub(i, i) == "," then i = i + 1 elseif s:sub(i, i) ~= "}" then error("bad list") end
            end
            i = i + 1
            return t
        elseif c == '"' then
            local out, j = {}, i + 1
            while true do
                local q = s:find('[\\"]', j)
                if not q then error("bad text") end
                out[#out + 1] = s:sub(j, q - 1)
                if s:sub(q, q) == '"' then i = q + 1 break end
                local e = s:sub(q + 1, q + 1)
                out[#out + 1] = e == "n" and "\n" or e
                j = q + 2
            end
            return concat(out)
        elseif c == "T" then i = i + 1 return true
        elseif c == "F" then i = i + 1 return false end
        local num = s:match("^%-?[%d%.]+[eE]?[%-+]?%d*", i)
        if not num or num == "" then error("bad value") end
        i = i + #num
        return tonumber(num) or 0
    end
    function Unpack(text)
        s, i = text, 1
        local ok, v = pcall(Value)
        return ok and v or nil
    end
end
G._Pack, G._Unpack = Pack, Unpack

local PICNAME
function C.PicName(pic)
    if not pic then return nil end
    if not PICNAME then
        PICNAME = {}
        for name, v in pairs(PIC) do if type(v) == "table" and type(v[1]) == "string" then PICNAME[v] = name end end
    end
    return PICNAME[pic]
end
function C.Send(to, text) if NET and NET.send then NET.send(to, text) end end
function C.Names(list) local t = {} for _, m in ipairs(list) do t[#t + 1] = m.name end return table.concat(t, ", ") end
function C.AllPicked() for _, m in ipairs(team) do if not m.picked then return false end end return true end
function C.Waiting()
    local slow = {}
    for _, m in ipairs(team) do if not m.picked then slow[#slow + 1] = m end end
    if #slow > 0 then ui.head:SetText("Waiting for " .. C.Names(slow) .. "...") end
end

-- everyone else starts next to the host, back on their feet
local SPOTS = { { 0.7, 0 }, { 0, 0.7 }, { -0.7, 0 }, { 0, -0.7 }, { 0.6, 0.6 }, { -0.6, -0.6 }, { 0.6, -0.6 }, { -0.6, 0.6 }, { 0, 0 } }
function C.Gather()
    local h, used = me.p, 0
    for _, m in ipairs(team) do
        if m.p then
            Be(m)
            if p.down or p.hp <= 0 then p.down, p.revive, p.hp = nil, nil, max(1, floor(p.maxhp * 0.35)) end
            if m ~= me then
                shots, pet = {}, nil
                p.charge, p.ring, p.stealth, p.ambush, p.shove, p.trigger = nil, nil, nil, nil, nil, nil
                for k = used + 1, #SPOTS do
                    local o = SPOTS[k]
                    used = k
                    if k == #SPOTS or Fits(h.x + o[1], h.y + o[2], RADIUS) then p.x, p.y = h.x + o[1], h.y + o[2] break end
                end
                p.a, p.turn = h.a, 0
                m.force, m.nx = (m.force or 0) + 1, nil
            end
        end
    end
    Be(me)
end
function C.CoopLevel(n)
    Be(me)
    LoadLevel(n)
    C.Gather()
    for _, m in ipairs(team) do m.picked = nil end
    phase = "play"
    ui.screen:Hide()
    C.Send("*", "level|" .. n)
    C.HostSend(0, true)
end
-- the host: someone picked their class
function C.CoopPick(m, i)
    if not CLASSES[i] or phase ~= "class" or m.picked then return end
    Be(m); C.NewHero(i); m.picked, m.classN = true, i; Be(me)
    if m == me then C.ShowHero(); Sound("pick") end
    if C.AllPicked() then C.CoopLevel(1) else C.Waiting() end
end
function C.ApplyUp(id)
    if p.up[id] then p.up[id] = p.up[id] + 1 end
    local was = p.maxhp
    Refit()
    p.hp = min(p.maxhp, p.hp + p.maxhp * 0.4 + p.maxhp - was)
    p.mag, p.reload = p.magMax, nil
    p.ammo = max(p.ammo, p.gun.mag * 2)
end
-- the host: someone picked their upgrade
function C.CoopUp(m, id)
    if phase ~= "upgrade" or m.picked or not m.p then return end
    Be(m); C.ApplyUp(id); m.picked = true; Be(me)
    if m == me then Sound("pick") end
    if C.AllPicked() then C.CoopLevel(level + 1) else C.Waiting() end
end
-- abilities and the like: done here, or in a friend's app sent to the host
function C.Act(what)
    if team and not NET.host then
        if p and not p.down then C.Send("h", "act|" .. what) end
        return
    end
    if p and p.down then return end
    if what == "r" then Reload() elseif what == "s" then Swap() elseif what == "f" then Buy()
    else local n = tonumber(what:sub(2)); if n then UseAbility(n) end end
end

-- the host: what everyone needs to draw the dungeon, about 20 times a second
local sendIn = 0
function C.Flag(v) return v and 1 or nil end
function C.HostSend(dt, now)
    if not C.Hosting() then return end
    sendIn = sendIn - dt
    if sendIn > 0 and not now then return end
    sendIn = 0.05
    Be(me)
    local w = { t = clock, sc = score, k = kills, n = total, lv = level, won = C.Flag(won), go = C.Flag(leaving), q = queen and queen.id }
    if portal then w.po = { x = portal.x, y = portal.y, o = C.Flag(portal.open), tm = portal.time } end
    local list = {}
    for i, m in ipairs(mobs) do
        list[i] = { i = m.id, k = m.kind, x = m.x, y = m.y, h = m.hp, M = m.max, d = m.dead, o = C.Flag(m.ouch), s = C.Flag(m.still), f = C.Flag(m.fear), w = C.Flag(m.wind),
            st = m.step, ic = C.Flag(m.ice), pz = m.pose, an = C.Flag(m.angry), fl = C.Flag(m.fell), aw = C.Flag(m.awake), po = C.Flag(m.poison) }
    end
    w.m = list
    list = {}
    for i, it in ipairs(items) do list[i] = { k = it.kind, x = it.x, y = it.y, p = C.PicName(it.pic), l = it.left, g = it.gone } end
    w.it = list
    list = {}
    for i, b in ipairs(bolts) do list[i] = { x = b.x, y = b.y, s = b.shot, li = b.lit } end
    w.b = list
    list = {}
    for i, f in ipairs(puffs) do list[i] = { p = C.PicName(f.pic), x = f.x, y = f.y, z = f.z, sz = f.size, l = f.left, s = f.secs } end
    w.pf = list
    list = {}
    for i, h in ipairs(hazards) do list[i] = { x = h.x, y = h.y, r = h.r, w = h.wait, fu = h.full, li = h.lit, p = C.PicName(h.pic), l = h.left } end
    w.hz = list
    list = {}
    for i, m in ipairs(team) do
        local q = m.p
        local r = { id = m.id }
        if q then
            if m.remote and m.atX and (q.x - m.atX) ^ 2 + (q.y - m.atY) ^ 2 > 0.003 then m.force = (m.force or 0) + 1 end   -- the game moved them (a charge, a blink)
            r.c = m.classN; r.x, r.y, r.a = q.x, q.y, q.a
            r.hp, r.mh, r.mg, r.am, r.mm, r.cool = q.hp, q.maxhp, q.mag, q.ammo, q.magMax, q.cool
            r.cd, r.cx, r.sh = q.cd, q.cdMax, q.shield
            r.sw, r.rl, r.rf, r.sg, r.sf, r.ca = C.Flag(q.sword), q.reload, q.reloadFor, q.swing, q.swingFor, q.casting
            r.st, r.lu, r.be, r.wa, r.sp, r.ch, r.ri = q.stealth, q.lust, q.berserk, q.wall, q.sprint, q.chill, q.ring
            r.dn, r.rv, r.fc = C.Flag(q.down), q.revive, m.force
            r.hu, r.fx, r.rc = m.hurt, m.flash, m.recoil
            local sh = {}
            for k, b in ipairs(m.shots or {}) do sh[k] = { x = b.x, y = b.y, p = C.PicName(b.pic), z = b.z, s = b.size, d = C.Flag(b.dmg) } end
            r.so = sh
            local pt = m.pet
            if pt then r.pt = { x = pt.x, y = pt.y, st = pt.step, b = C.Flag(pt.bite), l = pt.left } end
        end
        list[i] = r
    end
    w.tm = list
    local world = Pack(w)
    for _, m in ipairs(team) do
        if m.remote then
            local box = C.outbox[m.id] or {}
            C.Send(m.id, "snap|" .. world .. (#box > 0 and ("|" .. Pack(box)) or ""))
            C.outbox[m.id] = {}
        end
    end
end

-- a friend's app: the host says what's where
local seen = {}
function C.Fill(t, list, make)
    for i = 1, #list do t[i] = make(list[i], t[i]) end
    for i = #list + 1, #t do t[i] = nil end
end
function C.GuestSnap(world, events)
    local w = world and Unpack(world)
    if w and phase == "play" then
        if abs(clock - (w.t or clock)) > 0.4 then clock = w.t end
        score, kills, total, level = w.sc or score, w.k or kills, w.n or total, w.lv or level
        won, leaving = w.won and 3 or nil, w.go and 1 or nil
        portal = w.po and { x = w.po.x, y = w.po.y, open = w.po.o == 1, time = w.po.tm or 0 } or nil
        local keep = {}
        for i, r in ipairs(w.m or {}) do
            local m = seen[r.i]
            if not m or m.kind ~= r.k then m = { id = r.i, kind = r.k, k = KIND[r.k] or KIND.grunt, x = r.x, y = r.y }; seen[r.i] = m end
            m.fx, m.fy, m.tx, m.ty, m.lt = m.x, m.y, r.x, r.y, 0
            m.hp, m.max, m.dead, m.step, m.pose = r.h, r.M, r.d, r.st or 0, r.pz
            m.ouch, m.still, m.fear, m.wind, m.ice = r.o and 0.1, r.s and 1, r.f and 1, r.w and 1, r.ic
            m.angry, m.fell, m.awake, m.poison = r.an, r.fl, r.aw, r.po and 1
            keep[r.i] = m
            mobs[i] = m
        end
        for i = #(w.m or {}) + 1, #mobs do mobs[i] = nil end
        seen = keep
        queen = w.q and seen[w.q] or nil
        C.Fill(items, w.it or {}, function(r) return { kind = r.k, x = r.x, y = r.y, pic = PIC[r.p or ""] or PIC.ammo, left = r.l, gone = r.g } end)
        C.Fill(bolts, w.b or {}, function(r) return { x = r.x, y = r.y, shot = r.s, lit = r.li } end)
        C.Fill(puffs, w.pf or {}, function(r) return { pic = PIC[r.p or ""] or PIC.puff, x = r.x, y = r.y, z = r.z, size = r.sz, left = r.l, secs = r.s } end)
        C.Fill(hazards, w.hz or {}, function(r) return { x = r.x, y = r.y, r = r.r, wait = r.w, full = r.fu, lit = r.li, pic = PIC[r.p or ""] or PIC.fire1, left = r.l } end)
        for _, r in ipairs(w.tm or {}) do
            local m = C.byId[r.id]
            if m and r.c then
                m.classN, m.class = r.c, CLASSES[r.c]
                local q
                if m == me then q = p else m.p = m.p or {}; q = m.p end
                if q then
                    if m ~= me then
                        q.fx, q.fy, q.tx, q.ty, q.lt = q.x or r.x, q.y or r.y, r.x, r.y, 0
                        q.x, q.y = q.x or r.x, q.y or r.y
                        q.a = r.a
                    elseif (r.fc or 0) ~= (NET.fseq or 0) then
                        q.x, q.y, q.a, NET.fseq = r.x, r.y, r.a, r.fc        -- the game moved you
                    end
                    q.hp, q.maxhp, q.mag, q.ammo, q.magMax, q.cool = r.hp, r.mh, r.mg, r.am, r.mm, r.cool
                    q.cd, q.cdMax, q.shield = r.cd or { 0, 0, 0 }, r.cx or { 1, 1, 1 }, r.sh or 0
                    q.sword, q.reload, q.reloadFor, q.swing, q.swingFor, q.casting = r.sw == 1, r.rl, r.rf, r.sg, r.sf, r.ca
                    q.stealth, q.lust, q.berserk, q.wall, q.sprint, q.chill, q.ring = r.st, r.lu, r.be, r.wa, r.sp, r.ch, r.ri
                    q.down, q.revive = r.dn == 1, r.rv
                    if m == me then
                        if (r.hu or 0) > hurt then hurt = r.hu end
                        if (r.fx or 0) > flash then flash = r.fx end
                        if (r.rc or 0) > recoil then recoil = r.rc end
                    end
                end
                local sh = {}
                for k, b in ipairs(r.so or {}) do sh[k] = { x = b.x, y = b.y, pic = PIC[b.p or ""], z = b.z, size = b.s, dmg = b.d == 1 } end
                local pt = r.pt and { x = r.pt.x, y = r.pt.y, step = r.pt.st or 0, bite = r.pt.b == 1, left = r.pt.l or 0 } or nil
                if m == me then shots, pet = sh, pt else m.shots, m.pet = sh, pt end
            end
        end
    end
    local box = events and Unpack(events)
    for _, e in ipairs(box or {}) do
        local kind = e[1]
        if kind == "say" then msg, msgLeft = e[2], e[3] or 2
        elseif kind == "s" then A.Sound(e[2])
        elseif kind == "n" then if A.SoundFile then A.SoundFile(MEDIA .. e[2] .. ".mp3") end
        elseif kind == "g" then if A.GameSound then A.GameSound(e[2]) end
        elseif kind == "pop" then local m = seen[e[2]]; if m then G.Pop(m, e[3], e[4]) end end
    end
end

-- a friend's app: the host started a level
function C.GuestLevel(n)
    if not p then return end
    LoadLevel(n)
    mobs, items, bolts, puffs, hazards, seen = {}, {}, {}, {}, {}, {}
    portal, queen = nil, nil
    phase = "play"
    ui.screen:Hide()
    NET.fseq = -1          -- take the host's word for where you start
end

-- a friend's app, every frame: move yourself at once, tell the host, draw what it said
local inputIn = 0
function C.Guest(dt)
    A.Music(queen and queen.awake and not queen.dead and phase == "play" and queen.k.song or nil)
    if phase ~= "play" or not p then return end
    clock = clock + dt
    if msgLeft then msgLeft = msgLeft - dt; if msgLeft <= 0 then msg, msgLeft = nil, nil end end
    hurt, flash, recoil = max(0, hurt - dt), max(0, flash - dt), max(0, recoil - dt * 6)
    if not p.down and not won and not leaving then MoveYou(dt) end
    inputIn = inputIn - dt
    if inputIn <= 0 then
        inputIn = 1 / 30
        C.Send("h", ("in|%.3f|%.3f|%.3f|%s|%d"):format(p.a, p.x, p.y, (A.Held("SPACE") or p.trigger) and "S" or "", NET.fseq or 0))
    end
    for _, m in ipairs(mobs) do
        if m.tx then m.lt = m.lt + dt; local f = min(1, m.lt / 0.06); m.x, m.y = m.fx + (m.tx - m.fx) * f, m.fy + (m.ty - m.fy) * f end
    end
    for _, m in ipairs(team) do
        local q = m.p
        if m ~= me and q and q.tx then q.lt = q.lt + dt; local f = min(1, q.lt / 0.06); q.x, q.y = q.fx + (q.tx - q.fx) * f, q.fy + (q.ty - q.fy) * f end
    end
    Drift(dt)
    G.Draw()
end

-- the host: a fallen hero gets back up when a friend stands next to them; returns true when nobody is left standing
function C.Fallen(dt)
    local up = 0
    for _, m in ipairs(team) do
        local q = m.p
        if q and q.hp <= 0 and not q.down then
            q.hp, q.down, q.revive = 0, true, 0
            q.charge, q.trigger, q.stealth = nil, nil, nil
            SayAll(m.name .. " is down! Stand next to them to help them up", 3)
        end
        if q and not q.down then up = up + 1 end
    end
    if up == 0 then return true end
    for _, m in ipairs(team) do
        local q = m.p
        if q and q.down then
            local helped
            for _, o in ipairs(team) do local h = o.p; if h and not h.down and (h.x - q.x) ^ 2 + (h.y - q.y) ^ 2 < 1.4 then helped = true end end
            q.revive = helped and (q.revive or 0) + dt or max(0, (q.revive or 0) - dt)
            if q.revive >= 3 then
                q.down, q.revive, q.hp = nil, nil, max(1, floor(q.maxhp * 0.35))
                SayAll(m.name .. " is back on their feet!", 2)
                C.Tell(nil, "s", "quest")
                if m == me then A.Sound("quest") end
            end
        end
    end
end

-- the app starts co-op: host true or false, your id, everyone as "id=name" lines (the host first), and how to send
function G.Coop(host, myId, roster, send)
    team, C.outbox, C.byId, cur, me = {}, {}, {}, nil, nil
    NET = { host = host, me = myId, send = send }
    for line in tostring(roster):gmatch("[^\n]+") do
        local id, name = line:match("^([^=]+)=(.*)$")
        if id then
            local m = { id = id, name = name ~= "" and name or "Friend", remote = host and id ~= myId, keys = {}, acts = {}, shots = {} }
            team[#team + 1] = m
            C.byId[id] = m
            if id == myId then me = m end
            if m.remote then C.outbox[id] = {} end
        end
    end
    if not me then team, NET = nil, nil return false end
    G.coop, G.plain, G.fresh = true, true, true          -- fresh: until the game starts, stopping the last one keeps co-op
    return true
end
function C.EndCoop()
    if not team then return end
    Be(me)
    team, NET, me, cur, C.outbox, C.byId = nil, nil, nil, nil, {}, {}
    G.coop, G.plain = nil, nil
end
G.EndCoop = C.EndCoop
-- the game ended at the host: everyone sees the same ending
function C.Over(sc, line, title, board)
    if team and NET.host then C.Send("*", "over|" .. Pack({ sc, line or "", title or "" })) end
    A.GameOver(sc, line, title, board)
    C.EndCoop()
end
-- a message from another app
function G.NetIn(from, text)
    if not team then return end
    local kind, rest = tostring(text):match("^(%a+)|?(.*)$")
    if not kind then return end
    if NET.host then
        local m = C.byId[from]
        if not m or not m.remote then return end
        if kind == "in" then
            local a, x, y, keys, fs = rest:match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)")
            a, x, y = tonumber(a), tonumber(x), tonumber(y)
            if a and x and y and a == a and x == x and y == y then m.a, m.nx, m.ny = a, x, y end
            m.keys.SPACE = keys == "S"
            m.seen = tonumber(fs) or 0
        elseif kind == "act" then if #m.acts < 8 then m.acts[#m.acts + 1] = rest end
        elseif kind == "class" then C.CoopPick(m, tonumber(rest))
        elseif kind == "up" then C.CoopUp(m, rest)
        elseif kind == "bye" then G.NetGone(from) end
    elseif from == "h" then
        if kind == "snap" then
            local world, events = rest:match("^(%b{})|?(.*)$")
            C.GuestSnap(world, events ~= "" and events or nil)
        elseif kind == "level" then C.GuestLevel(tonumber(rest) or 1)
        elseif kind == "upgrade" then if p then G.Upgrade() end
        elseif kind == "over" then
            local o = Unpack(rest) or {}
            A.GameOver(o[1] or score, o[2], o[3])
            C.EndCoop()
        end
    end
end
-- someone left. Returns false when the game can't go on.
function G.NetGone(id)
    if not team then return true end
    if not NET.host then
        if id == "h" then
            if A.State() == "play" then A.GameOver(score, "The host left, so the game ended.", "Game ended") end
            C.EndCoop()
            return false
        end
        return true
    end
    local m = C.byId[id]
    if not m then return true end
    for i, o in ipairs(team) do if o == m then table.remove(team, i) break end end
    C.byId[id], C.outbox[id] = nil, nil
    if cur == m then cur = nil; Be(me) end
    SayAll(m.name .. " left the game", 3)
    if (phase == "class" or phase == "upgrade") and C.AllPicked() then
        if phase == "class" then C.CoopLevel(1) else C.CoopLevel(level + 1) end
    end
    return true
end
function G.InCoop() return team and true or false end

end

function C.Struck(who, dmg, chill)            -- HurtYou for whoever was hit
    if who == true then return HurtYou(dmg, chill) end
    local was = cur
    Be(who); HurtYou(dmg, chill); Be(was)
end
function C.AtPortal()
    if not team then return abs(portal.x - p.x) < 0.55 and abs(portal.y - p.y) < 0.55 end
    for _, m in ipairs(team) do local q = m.p; if q and not q.down and abs(portal.x - q.x) < 0.55 and abs(portal.y - q.y) < 0.55 then return true end end
end

function G.Update(dt)
    if team and not NET.host then return C.Guest(dt) end
    if team then Be(me) end
    if phase == "play" and lv and queen and queen.awake and not queen.dead and G.met ~= queen then   -- a boss just turned up
        G.met = queen
        local all = lv.rush or z and z.rush
        if not all or G.metAll ~= (z and z.round or lv) then G.metAll = all and (z and z.round or lv) or nil; G.StartScene(queen, all) end
    end
    if lv and lv.rush then                           -- the bar shows whichever boss is closest
        for _, m in ipairs(mobs) do if not m.dead and (queen.dead or (m.far or 99) < (queen.far or 99) - 0.5) then queen = m end end
    end
    A.Music(queen and queen.awake and not queen.dead and (phase == "play" or phase == "scene") and queen.k.song or nil)
    if phase == "scene" then G.PlayScene(dt) return end
    if phase ~= "play" then return end
    clock = clock + dt
    if msgLeft then msgLeft = msgLeft - dt; if msgLeft <= 0 then msg, msgLeft = nil, nil end end
    Each(function() hurt, flash, recoil = max(0, hurt - dt), max(0, flash - dt), max(0, recoil - dt * 6) end, true)

    if leaving then
        leaving = leaving - dt
        if leaving <= 0 then
            leaving = nil
            G.Upgrade()
            if team then for _, m in ipairs(team) do m.picked = nil end; NET.send("*", "upgrade"); C.HostSend(0, true) end
            return
        end
        G.Draw()
        if team then C.HostSend(dt) end
        return
    end

    if team then
        Each(function(m)
            if m.remote then                             -- a friend's app says where they are
                if m.a then p.a = m.a end
                if m.nx and (m.seen or 0) >= (m.force or 0) and not (p.charge or p.shove) then
                    if (m.nx - p.x) ^ 2 + (m.ny - p.y) ^ 2 < 4 and Fits(m.nx, m.ny, RADIUS * 0.7) then p.x, p.y = m.nx, m.ny
                    else m.force = (m.force or 0) + 1 end
                end
                m.atX, m.atY = p.x, p.y
            end
            MoveYou(dt)
            UseGun(dt)
            local acts = m.acts
            m.acts = {}
            for _, a in ipairs(acts) do C.Act(a) end
        end)
        Each(function(_, i) PickUp(i == 1 and dt or 0) end, true)
    else
        MoveYou(dt)
        UseGun(dt)
        PickUp(dt)
    end
    MapSteps()
    Drift(dt); Hazards(dt)
    if z then Rounds(dt) end
    for i = 1, #mobs do
        local m = mobs[i]
        if m.dead then m.dead = m.dead + dt else Think(m, dt) end
    end
    if team then Be(me) end
    Each(function() MovePet(dt) end, true)
    Each(function()
    for i = #shots, 1, -1 do                             -- your fireballs
        local b = shots[i]
        local gone
        for _ = 1, 4 do
            b.x, b.y = b.x + b.dx * (b.v or 1.9) * dt, b.y + b.dy * (b.v or 1.9) * dt
            if Solid(b.x, b.y) then b.x, b.y = b.x - b.dx * 0.2, b.y - b.dy * 0.2; gone = true
            else for _, m in ipairs(mobs) do if not m.dead and (m.x - b.x) ^ 2 + (m.y - b.y) ^ 2 < (m.k.wide + (b.dmg and 0.06 or 0.15)) ^ 2 and not (b.hit and b.hit[m]) then
                if b.dmg then
                    if not b.landed then b.landed = true; p.hits = p.hits + 1 end
                    b.hit[m] = true
                    HurtMob(m, b.dmg)
                end
                gone = not b.pierce
                if gone then break end
            end end end
            if gone then break end
        end
        if gone then
            table.remove(shots, i)
            if b.dmg then Puff(b.pic == PIC.light and PIC.light or PIC.puff, b.x, b.y, 0.44, 0.26, 0.15) else Boom(b.x, b.y, 1.9, 12); WakeNear(8) end
        end
    end
    end, true)
    for i = #bolts, 1, -1 do
        local b = bolts[i]
        b.x, b.y, b.left = b.x + b.dx * 3.4 * dt, b.y + b.dy * 3.4 * dt, b.left - dt
        local who = C.Touch(b.x, b.y, 0.09)
        if who then C.Struck(who, b.dmg, b.shot == "ice"); table.remove(bolts, i)
        elseif b.left <= 0 or Solid(b.x, b.y) then
            Puff(PIC.bolt2, b.x - b.dx * 0.1, b.y - b.dy * 0.1, 0.42, 0.4, 0.15)
            table.remove(bolts, i)
        end
    end
    for i = #puffs, 1, -1 do
        puffs[i].left = puffs[i].left - dt
        if puffs[i].left <= 0 then table.remove(puffs, i) end
    end

    if portal and portal.open and not won and C.AtPortal() then
        leaving = 1.2
        local bonus = 1000 + max(0, floor(portal.time)) * 50
        score = score + bonus
        Sound("life"); SayAll(("Level clear! +%d"):format(bonus), 1.2)
    elseif portal and portal.open and not won then       -- get out before the tide comes in
        portal.time = portal.time - dt
        if portal.time < portal.tick and portal.tick >= 0 then
            if portal.tick <= 5 then Noise("tick") end
            if portal.tick == 0 then SayAll((lv.flood and lv.flood[1] or "The tide") .. " is coming! Get out!", 3); Noise("boss") end
            portal.tick = portal.tick - 1
        end
        if portal.time <= 0 then
            Each(function()
                p.hp = p.hp - 7 * dt
                hurt = max(hurt, 0.15)
                if p.hp <= 0 then p.hp, p.drowned = 0, true end
            end)
        end
    end
    if won then
        won = won - dt
        if queen and not queen.fell and won < 3.4 then   -- he kneels for a moment, then comes apart
            queen.fell = true
            Noise("ice"); Noise("explode")
            p.ring = { 0.7, 0.95, 1, 0.5 }
            for i = 1, 12 do local a = i * 0.52; Puff(PIC.ice1, queen.x + cos(a) * 0.4, queen.y + sin(a) * 0.4, 0.3 + (i % 4) * 0.3, 0.5, 1.2) end
        end
        if won <= 0 then G.Draw() return Finish() end
    elseif team then
        if C.Fallen(dt) then G.Draw() return Finish() end
    elseif p.hp <= 0 then G.Draw() return Finish() end
    G.Draw()
    if team then C.HostSend(dt) end
end

------------------------------------------------------------------------
-- Night of the Undead: rounds, points, doors and the shop
------------------------------------------------------------------------
do
    local BIG = { "gulp", "tide", "forge", "queen", "cinder", "gristle", "king" }
    local ELITE = { "stone", "swift", "gold", "hexer" }
    local function NextRound()
        z.round = z.round + 1
        local was = z.set                            -- the outfitter unpacks another set every round
        repeat z.set = random(#G.SETS) until z.set ~= was
        z.left = min(40, 5 + z.round * 3)
        z.wait, z.gap, z.drops = z.left, 1, 0
        z.big = z.round % 3 == 0
        if z.big then z.left = z.left + 1 end
        z.rush = nil
        if z.doom then                               -- the bad surprise: this round is all bosses and nobody else
            z.doom, z.big, z.rush = nil, nil, { "gulp", "tide", "forge", "queen", "cinder", "gristle", "king" }
            z.left, z.wait = 7, 7
            Say("BOSS RUSH!", 3)
        end
        Noise("round"); Say(z.big and ("Round %d. Something big is coming"):format(z.round) or ("Round %d"):format(z.round), 3)
    end
    local places = {}
    local function Rise(kind)
        wipe(places)
        for _, s in ipairs(spawns) do                    -- only where there's a way to you, and not on top of you
            local far = steps[floor(s.y) * gw + floor(s.x)]
            if far and far > 3 then places[#places + 1] = s end
        end
        local s = places[random(max(1, #places))]
        if not s then return false end
        local m = AddMob(kind, s.x + random() * 0.4 - 0.2, s.y + random() * 0.4 - 0.2, true)
        local tough = (1 + 0.16 * (z.round - 1)) * 1.05 ^ max(0, z.round - 8)
        m.hp = m.k.boss and (min(30, 3 * z.round) + 60 * tough) * (z.rush and 0.6 or 1) or m.hp * (1 + 0.25 * (z.round - 1)) * 1.05 ^ max(0, z.round - 8)
        m.max = m.hp
        m.pace = m.k.boss and 1 or min(1.35, 0.62 + 0.07 * z.round) * (m.k.pace or 1)
        if m.k.elite then Say("Elite: " .. m.k.name .. "!", 1.6) end
        if m.k.boss then queen = m; m.cool = 2; G.Voice(m, "wake"); Say(m.k.name .. "!", 2) end
        Puff(PIC.glow, s.x, s.y, 0.3, 0.8, 0.4)
        return true
    end
    function Rounds(dt)
        local b = z.booms
        z.booms = nil
        if b then for i = 1, min(4, #b) do Boom(b[i][1], b[i][2], 1.7, 6 + z.round, "boom") end end       -- these do not set off more
        for _, k in ipairs({ "double", "insta" }) do if z[k] then z[k] = z[k] - dt; if z[k] <= 0 then z[k] = nil end end end
        z.rest = z.rest + dt
        if z.rest > 4.5 and p.hp < p.maxhp then p.hp = min(p.maxhp, p.hp + 14 * dt) end       -- catch your breath and you heal
        if z.pause then
            z.pause = z.pause - dt
            if z.pause <= 0 then z.pause = nil; if z.pick then z.pick = nil; G.Upgrade() else NextRound() end end
        else
            local alive = 0
            local best = 0
            for _, m in ipairs(mobs) do if not m.dead then alive = alive + 1; if m.k.elite then best = best + 1 end end end
            z.gap = z.gap - dt
            if z.gap <= 0 and z.wait > 0 and alive < min(14, 5 + z.round) then
                local roll, kind = random(), "undead"
                if z.round >= 3 and roll < 0.12 + 0.02 * z.round then kind = "ghoul" elseif z.round >= 6 and roll > 0.88 then kind = "witch" end
                if kind == "undead" then             -- more that come at you with something in their hands
                    local other = random()
                    if z.round >= 2 and other < 0.35 then kind = "bones" elseif z.round >= 4 and other > 0.87 then kind = "crusher" end
                end
                if z.round >= 2 and best < 3 and random() < min(0.2, 0.06 + 0.01 * z.round) then kind = ELITE[random(z.round < 5 and 3 or 4)] end
                if z.rush then kind = z.rush[8 - z.wait] end
            if Rise(kind) then z.wait = z.wait - 1 end
                z.gap = max(0.45, 2.1 - 0.13 * z.round) * (0.7 + random() * 0.6)
            end
            if z.big and z.wait < z.left * 0.6 and Rise(BIG[(z.round / 3 - 1) % #BIG + 1]) then z.big = nil end
            if alive == 0 and z.wait <= 0 and not z.big then
                z.pause, z.pick, bolts, hazards = 3, true, {}, {}
                Sound("life"); Say(("Round %d survived!"):format(z.round), 3)
            end
        end
        for i = #mobs, 1, -1 do if mobs[i].dead and mobs[i].dead > 7 then table.remove(mobs, i) end end
        -- what can you buy from here?
        z.near = nil
        for _, d in ipairs(z.doors) do if (d.x - p.x) ^ 2 + (d.y - p.y) ^ 2 < 1.7 then z.near = d; z.offer = "Open the door" end end
        for _, s in ipairs(z.shop) do
            if not s.sold and (s.x - p.x) ^ 2 + (s.y - p.y) ^ 2 < 0.9 then z.near = s; z.offer = s.name .. ": " .. s.text end
        end
    end
    -- the mystery chest turns up somewhere else after each go: against a wall, in a part you have opened
    function G.MoveChest(s)
        MapSteps()
        wipe(places)
        for y = 1, gh - 2 do
            for x = 1, gw - 2 do
                local c = y * gw + x
                local fx, fy = x + 0.5, y + 0.5
                if grid[c] == 0 and steps[c] and (fx - s.x) ^ 2 + (fy - s.y) ^ 2 > 20 and (grid[c - 1] ~= 0 or grid[c + 1] ~= 0 or grid[c - gw] ~= 0 or grid[c + gw] ~= 0) then
                    local free = true
                    for _, o in ipairs(z.shop) do if o ~= s and (o.x - fx) ^ 2 + (o.y - fy) ^ 2 < 5 then free = false end end
                    for _, o in ipairs(z.doors) do if (o.x - fx) ^ 2 + (o.y - fy) ^ 2 < 3 then free = false end end
                    for _, o in ipairs(spawns) do if (o.x - fx) ^ 2 + (o.y - fy) ^ 2 < 2 then free = false end end
                    if free then places[#places + 1] = { x = fx, y = fy } end
                end
            end
        end
        local o = places[random(max(1, #places))]
        if o then
            Puff(PIC.puff, s.x, s.y, 0.35, 0.8, 0.5)
            s.x, s.y, z.near = o.x, o.y, nil
            Puff(PIC.glow, s.x, s.y, 0.35, 0.9, 0.6)
        end
    end
    function Buy()
        local s = z and z.near
        if not s then return end
        if s.id == "m" then G.Vendor() return end
        if z.cash < s.cost then Sound("lose"); Say(("You need %d more gold"):format(ceil((s.cost - z.cash) / 10)), 1.5) return end
        local said
        if s.cell then
            for i, d in ipairs(z.doors) do if d == s then table.remove(z.doors, i) break end end
            grid[s.cell], stepsFor = 0, nil
            DrawMini(); Noise("explode"); said = "The way is open"
            Puff(PIC.puff, s.x, s.y, 0.45, 1, 0.5)
        elseif s.id == "j" then p.up.hp = p.up.hp + 2; Refit(); p.hp = p.maxhp; s.sold = true
        elseif s.id == "r" then p.up.rate, p.up.swift = p.up.rate + 1.25, p.up.swift + 2.5; s.sold = true
        elseif s.id == "v" then p.brew = 1.22; s.sold = true
        elseif s.id == "f" then
            if p.phoenix then Say("You already have one", 1.5) return end
            p.phoenix = true
        elseif s.id == "e" then
            if p.gun == class.gun then Say("You have it already", 1.5) return end
            p.gun, p.sword, p.reload = class.gun, nil, nil
            Refit(); p.mag, p.ammo = p.magMax, class.gun.ammo
            said = class.gun.name .. "!"
        elseif s.id == "k" then
            local b = class.sword or class.extra
            if p.blade then Say("You have it already", 1.5) return end
            p.blade, p.sword, p.reload = b, true, nil
            said = b.name .. "!  Press 4 to switch weapons"
        elseif s.id == "u" then p.up.dmg = p.up.dmg + 1; said = ("Weapon level %d"):format(p.up.dmg + 1)
        elseif s.id == "w" then
            local most = p.gun.mag * 4
            if p.gun.mana then Say("Your gun never runs out", 1.5) return end
            if p.ammo >= most then Say("You're full", 1.5) return end
            p.mag, p.ammo = p.magMax, most
        else                                             -- the chest
            local pick = random(7)
            if pick == 1 then p.up.mag = p.up.mag + 1; Refit(); said = "Extended Mag!"
            elseif pick == 2 then p.up.cd = p.up.cd + 1; said = "Quick Thinking!"
            elseif pick == 3 then p.up.leech = p.up.leech + 1; said = "Murloc Sushi!"
            elseif pick == 4 then p.up.dmg = p.up.dmg + 1; said = "Bigger Bullets!"
            elseif pick == 5 then p.lust, p.berserk = 15, 15; said = "Bloodlust and Berserking!"
            elseif pick == 6 then z.insta = 20; said = "One hit kills!"
            else said = "An old boot. Sorry." end
        end
        local paid = floor(z.cash / 10)
        z.cash = z.cash - s.cost
        paid = paid - floor(z.cash / 10)
        if s.id == "u" then s.cost = floor(s.cost * 1.6 / 50) * 50 end
        if s.id == "e" or s.id == "k" then s.sold = true end
        if s.id == "f" then s.cost = s.cost + 1000 end
        if s.id == "?" then G.MoveChest(s); said = said .. "  The chest moved!" end
        Sound("coin"); Say(("%s  |cffff6060-%d gold|r"):format(said or s.name .. "!", paid), 2.2)
    end
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------
local show, showN = {}, 0        -- what to draw this frame, reused so nothing is thrown away
local cosA, sinA
local function See(pic, x, y, z, size, alpha, r, g, b)
    local dx, dy = x - p.x, y - p.y
    local d = dx * cosA + dy * sinA
    if d < 0.18 then return end
    showN = showN + 1
    local s = show[showN]
    if not s then s = {}; show[showN] = s end
    local side = (dy * cosA - dx * sinA) / d
    local c = 1 / sqrt(1 + side * side)
    s.tall = c * (1 + G.bend) / (G.bend + c) * SCALE
    s.pic, s.d, s.sx, s.z, s.size, s.alpha, s.r, s.g, s.b = pic, d, W / 2 + side * s.tall, z, size, alpha or 1, r or 1, g or 1, b or 1
    s.add, s.flat = nil, nil
    -- keep the list sorted, far to near
    local i = showN
    while i > 1 and show[i - 1].d < s.d do show[i] = show[i - 1]; i = i - 1 end
    show[i] = s
    return s
end
-- a light: drawn on top of what's there, so it brightens it
local function Shine(pic, x, y, z, size, alpha, r, g, b)
    local s = See(pic, x, y, z, size, alpha, r, g, b)
    if s then s.add = true end
end
-- something lying on the floor
local function Lie(pic, x, y, size, alpha, r, g, b, add)
    local s = See(pic, x, y, 0, size, alpha, r, g, b)
    if s then s.flat, s.add = true, add end
end

-- draw one sprite, leaving out the strips where a wall is nearer
local function DrawSprite(s)
    local size = s.size * s.tall / s.d
    local x0 = s.sx - size / 2
    local first, last = max(1, floor(x0 / COL_W) + 1), min(COLS, floor((x0 + size) / COL_W) + 1)
    if first > COLS or last < 1 then return end
    local y, high = HORIZON + (s.z - WALL / 2) * s.tall / s.d, size
    if s.flat then                                   -- seen at a slant: from its far edge to its near edge
        local a, b = max(0.3, s.d - s.size / 2), s.d + s.size / 2
        local y1, y2 = max(HUD_H, HORIZON - WALL / 2 * s.tall / a), HORIZON - WALL / 2 * s.tall / b
        y, high = (y1 + y2) / 2, y2 - y1
        if high < 1 then return end
    end
    local light = s.add and 1 or 1 / (1 + s.d * s.d * (lv.fog or 0.03))
    local mode = s.add and "ADD" or "BLEND"
    local c = first
    while c <= last do
        if zbuf[c] > s.d then
            local c0 = c
            while c <= last and zbuf[c] > s.d do c = c + 1 end
            local a, b = max(x0, (c0 - 1) * COL_W), min(x0 + size, (c - 1) * COL_W)
            if b - a > 0.5 and slotsUsed < #slots then
                slotsUsed = slotsUsed + 1
                local t, q = slots[slotsUsed], s.pic
                local uw = (q[3] - q[2]) / size
                local pic = not opt.low and size > 100 and G.HD[q[1]] or q[1]
                if t.tex ~= pic then t.tex = pic; t:SetTexture(pic) end
                if t.mode ~= mode then t.mode = mode; t:SetBlendMode(mode) end
                t:SetTexCoord(q[2] + (a - x0) * uw, q[2] + (b - x0) * uw, q[4], q[5])
                t:SetVertexColor(s.r * light, s.g * light, s.b * light, s.alpha)
                t:ClearAllPoints()
                t:SetPoint("CENTER", root, "BOTTOMLEFT", (a + b) / 2, y)
                t:SetSize(b - a, high)
                t:Show()
            end
        else c = c + 1 end
    end
end

function G.DrawFloor(n, near)
    local file, fog = MEDIA .. (field and "floor2.tga" or "floor1.tga"), lv.fog or 0.03
    local bx, by = floor(p.x / 2) * 2, floor(p.y / 2) * 2
    local c = lv.floor
    local function Spot(e, y)                      -- where on the floor this point of the screen is
        local d = WALL / 2 * e[2] / y
        return (p.x - bx + (cosA - sinA * e[1]) * d) / 2, (p.y - by + (sinA + cosA * e[1]) * d) / 2, d
    end
    for i = 1, #G.tiles do
        local o = G.tiles[i]
        local a, b = G.edge[o.j], G.edge[o.j + 1]
        local u1, v1, d1 = Spot(a, o.far)
        local u2, v2, d2 = Spot(a, o.near)
        local u3, v3 = Spot(b, o.far)
        local u4, v4 = Spot(b, o.near)
        if o.file ~= file then o.file = file; o.t:SetTexture(file, "REPEAT", "REPEAT") end
        o.t:SetTexCoord(u1, v1, u2, v2, u3, v3, u4, v4)
        local d = (d1 + d2) / 2
        local f = 2.7 / (1 + d * d * fog) + (flash > 0 and 0.6 / (1 + d) or 0)
        local r, g, l = c[1] * f, c[2] * f, c[3] * f
        local x, y = bx + (u1 + u4), by + (v1 + v4)
        for k = 1, n do
            local q = near[k]
            local s = 1 - ((q.x - x) ^ 2 + (q.y - y) ^ 2) / 6
            if s > 0 then s = s * 0.5; r, g, l = r + q.lit[1] * s, g + q.lit[2] * s, l + q.lit[3] * s end
        end
        o.t:SetVertexColor(min(1, r), min(1, g), min(1, l), o.alpha)
    end
end

local near = {}
local function DrawWalls()
    local lit = flash > 0 and 0.25 or 0
    local fog, tall = lv.fog or 0.03, lv.tall or WALL
    -- the lamps close enough to colour the walls
    local n = 0
    for i = 1, #lamps do
        local o = lamps[i]
        if n < 7 and (o.x - p.x) ^ 2 + (o.y - p.y) ^ 2 < 50 then n = n + 1; near[n] = o end
    end
    if not opt.low then G.DrawFloor(n, near) end
    for i = 1, COLS do
        local off, tallness = G.off[i], G.tall[i]
        local rx, ry = cosA - sinA * off, sinA + cosA * off
        local d, tex, u, shade = Cast(p.x, p.y, rx, ry)
        zbuf[i] = d
        local top, low = HORIZON + (tall - WALL / 2) * tallness / d, HORIZON - WALL / 2 * tallness / d
        local h = top - low
        local y1, y2 = min(H, top), max(HUD_H, low)          -- too close to fit: show the part that does
        local v0, v1 = 0.004 + 0.992 * (top - y1) / h, 0.996 - 0.992 * (y2 - low) / h
        local t = strips[i]
        local file = tex > 4 and WALLS3 or WALLS
        if h > 150 and not opt.low then file = G.HD[file] end
        if t.tex ~= file then t.tex = file; t:SetTexture(file) end
        t:SetSize(COL_W + 0.6, y1 - y2)
        if t.y ~= y1 + y2 then t.y = y1 + y2; t:ClearAllPoints(); t:SetPoint("CENTER", root, "BOTTOMLEFT", (i - 0.5) * COL_W, (y1 + y2) / 2) end
        local many = tex > 4 and 8 or 4
        local u0 = ((tex > 4 and tex - 5 or tex - 1) + 0.01 + u * 0.96) / many
        t:SetTexCoord(u0, u0 + 0.02 / many, v0, v1)
        local b = shade / (1 + d * d * fog) + lit / (1 + d)
        local cr, cg, cb = b, b, b
        if lv.cool then cr, cg, cb = b * 0.8, b * 1.05, b * 1.25 end
        if n > 0 then
            local x, y = p.x + rx * d, p.y + ry * d
            for k = 1, n do
                local o = near[k]
                local f = 1 - ((o.x - x) ^ 2 + (o.y - y) ^ 2) / 7
                if f > 0 then
                    f = f * (0.62 + 0.13 * sin(clock * 5 + o.x * 9))
                    cr, cg, cb = cr + o.lit[1] * f, cg + o.lit[2] * f, cb + o.lit[3] * f
                end
            end
        end
        t:SetVertexColor(min(1, cr), min(1, cg), min(1, cb), 1)
    end
end

-- the frost king: one pose melts into the next, and everything that glows is drawn again as light
local function DrawKing(m)
    local k = m.k
    if m.dead and not m.fell and won then
        See(KINGPIC[7], m.x, m.y, k.size / 2, k.size)
        Shine(KINGLIT[7], m.x, m.y, k.size / 2, k.size, 0.35 + 0.35 * sin(clock * 17))
        return
    elseif m.dead then
        See(KINGPIC[8], m.x, m.y, k.size / 2, k.size, min(1, max(0, 14 - m.dead)))
        Shine(KINGLIT[8], m.x, m.y, k.size / 2, k.size, 0.4 + 0.2 * sin(clock * 3))
        return
    end
    local breath = 0.5 + 0.5 * sin(clock * 2.4)
    local size = k.size * (1 + 0.012 * breath)
    local lift = size / 2 + (m.pose and 0 or abs(sin(m.step * 0.8)) * 0.03)
    local cold = m.ouch and 0.6 or 1
    local pulse = (m.angry and 0.9 or 0.62) + 0.3 * sin(clock * (m.angry and 7 or 3.2))
    if m.pose or m.ouch and m.still then
        local f = m.pose or 6
        See(KINGPIC[f], m.x, m.y, lift, size, 1, 1, cold, cold)
        Shine(KINGLIT[f], m.x, m.y, lift, size, 1)
    else
        See(KINGPIC[1], m.x, m.y, lift, size, 1, 1, cold, cold)
        See(KINGPIC[2], m.x, m.y, lift, size, breath, 1, cold, cold)
        Shine(KINGLIT[1], m.x, m.y, lift, size, pulse * (1 - breath * 0.5))
        Shine(KINGLIT[2], m.x, m.y, lift, size, pulse * breath * 0.6)
    end
    Shine(PIC.glow, m.x, m.y, 0.9, 2.6, 0.16 + 0.08 * breath, 0.2, 0.6, 1)
    Lie(PIC.glow, m.x, m.y, 2.6, 0.5 + 0.2 * breath, 0.2, 0.7, 1, true)
    if m.angry then for i = 1, 5 do local a = clock * 1.7 + i * 1.257; See(i % 2 == 0 and PIC.ice1 or PIC.ice2, m.x + cos(a) * 0.95, m.y + sin(a) * 0.95, 0.75 + 0.25 * sin(clock * 2 + i), 0.24) end end
end

-- floors, lights, warnings, and in the secret mode what's for sale
local function DrawScene()
    for i = 1, #pools do
        local o = pools[i]
        local f = 0.8 + 0.2 * sin(clock * 2 + i)
        Lie(PIC.pool, o.x, o.y, 1.05, 1); Lie(PIC.glow, o.x, o.y, 1.7, 0.55 * f, 1, 0.45, 0.1, true)
    end
    for i = 1, #decor do
        local o = decor[i]
        See(o.pic, o.x, o.y, o.size / 2, o.size)
        if o.lit then Shine(PIC.glow, o.x, o.y, o.size * 0.6, o.size * 2.2, 0.34 + 0.1 * sin(clock * 5 + o.x * 9), o.lit[1], o.lit[2], o.lit[3]) end
    end
    for i = 1, #hazards do
        local h = hazards[i]
        if h.wait > 0 then
            local f = 1 - h.wait / h.full
            local c = h.lit
            Lie(PIC.warn, h.x, h.y, h.r * 2, 0.35 + 0.6 * f, c and c[1] or 0.6, c and c[2] or 0.9, c and c[3] or 0.3)
            Lie(PIC.glow, h.x, h.y, h.r * 2 * f, 0.8, c and c[1] or 0.6, c and c[2] or 0.9, c and c[3] or 0.3, true)
        else See(h.pic, h.x, h.y, 0.42 * min(1, h.left * 8), 0.95 * min(1, 0.3 + (0.45 - h.left) * 8), min(1, h.left * 5)) end
    end
    for i = 1, #mobs do local m = mobs[i]; local c = m.k.elite and not m.dead and m.k.tint; if c then Lie(PIC.glow, m.x, m.y, 1.5, 0.75 + 0.2 * sin(clock * 5 + i), c[1], c[2], c[3], true) end end
    local a = lv.air
    if a then for i = 1, #air do Shine(PIC.spark, air[i].x, air[i].y, air[i].z, a.size, 0.85, a.r, a.g, a.b) end end
    if z then
        for _, s in ipairs(z.shop) do
            local c = s.tint
            if s.id == "?" then See(PIC.chest, s.x, s.y, 0.26, 0.55); Shine(PIC.glow, s.x, s.y, 0.45, 1.2, 0.4 + 0.2 * sin(clock * 3), 0.3, 0.7, 1)
            elseif s.id == "m" then See(PIC.vendor, s.x, s.y, 0.42, 0.84); Shine(PIC.glow, s.x, s.y, 0.45, 1.3, (z.gearAt or 0) > z.round and 0.1 or 0.35, 1, 0.75, 0.3)
            elseif s.id == "w" then See(PIC.ammo, s.x, s.y, 0.2, 0.42)
            else See(PIC.machine, s.x, s.y, 0.4, 0.8, 1, c[1], c[2], c[3]); if not s.sold then Shine(PIC.glow, s.x, s.y, 0.6, 1.2, 0.3 + 0.12 * sin(clock * 4 + s.x), c[1], c[2], c[3]) end end
        end
    end
end

PIC.white = { 1, 1, 1 }
function C.DrawMates()                               -- your friends, their boars and what they fire
    for _, m in ipairs(team) do
        local q = m.p
        if m ~= cur and q and q.x and m.class then
            local down = q.down
            Lie(PIC.shadow, q.x, q.y, 0.42, 0.6)
            See(m.class.faces[down and 2 or 1], q.x, q.y, down and 0.14 or 0.36, down and 0.3 or 0.46, q.stealth and 0.4 or 1, 1, down and 0.5 or 1, down and 0.5 or 1)
            local pt = m.pet
            if pt then See(pt.bite and PIC.pet3 or floor(pt.step or 0) % 2 == 0 and PIC.pet1 or PIC.pet2, pt.x, pt.y, 0.24, 0.5) end
            for _, b in ipairs(m.shots or {}) do See(b.pic or PIC.fireball, b.x, b.y, b.z or 0.42, b.size or 0.45) end
        end
    end
end
function C.MiniMates()
    for _, m in ipairs(team) do local q = m.p; if m ~= cur and q and q.x and m.class then local c = m.class.color; MiniDot(q.x, q.y, 4, c[1], c[2], c[3]) end end
end
function C.Arms()                                    -- the right arms in front of you (a friend's swap comes from the host)
    local arm = p.sword and p.blade and p.blade.arms or p.gun.center and 9 + class.arms or class.arms
    if G.armIs ~= arm then G.armIs = arm; G.arms:SetTexture(MEDIA .. "arms" .. arm .. ".tga") end
end
function C.DownText()
    G.msgText:SetText(("|cffff6060You're down!|r A friend can stand next to you to help you up%s"):format((p.revive or 0) > 0 and ("  " .. floor(p.revive / 3 * 100) .. "%") or ""))
end

function G.Draw()
    if G.blind then return end             -- for tests
    cosA, sinA = cos(p.a), sin(p.a)
    DrawWalls()

    showN = 0
    DrawScene()
    for i = 1, #mobs do
        local m = mobs[i]
        local k = m.k
        local c = k.tint or PIC.white
        if not m.dead then Lie(PIC.shadow, m.x, m.y, k.size * 0.8, 0.6) end
        if k.lit and not m.dead then Shine(PIC.glow, m.x, m.y, k.size * 0.6, k.size * 1.3, m.wind and 0.5 or 0.2, k.lit[1], k.lit[2], k.lit[3]) end
        if k.king then DrawKing(m)
        elseif not m.dead then
            local f = (m.ouch and not k.boss) and 4 or (m.still or m.fear) and (k.boss and 1 or 4) or m.wind and 3 or (floor(m.step) % 2 + 1)
            local red = m.ouch and 0.55 or 1
            if m.ice then See(k.pics[f], m.x, m.y, k.size / 2, k.size, 1, 0.35, 0.7, 1)
            elseif m.poison and not m.ouch then See(k.pics[f], m.x, m.y, k.size / 2, k.size, 1, 0.6, 1, 0.45)
            elseif m.fear then See(k.pics[f], m.x, m.y, k.size / 2, k.size, 1, 0.8, 0.5, 1)
            else See(k.pics[f], m.x, m.y, k.size / 2, k.size, 1, c[1], c[2] * red, c[3] * red) end
        elseif m.dead < 12 then See(k.pics[5], m.x, m.y, k.size / 2, k.size, min(1, 12 - m.dead), c[1], c[2], c[3]) end
    end
    for i = 1, #items do
        local it = items[i]
        if it.kind == "trap" then See(it.pic, it.x, it.y, 0.2, 0.42)
        elseif not it.gone and not (it.left and it.left < 4 and floor(it.left * 6) % 2 == 0) then See(it.pic, it.x, it.y, 0.17 + sin(clock * 3 + i) * 0.02, 0.32) end
    end
    if pet then See(pet.bite and PIC.pet3 or floor(pet.step) % 2 == 0 and PIC.pet1 or PIC.pet2, pet.x, pet.y, 0.24, 0.5) end
    if team then C.DrawMates() end
    for i = 1, #shots do local b = shots[i]; if not b.dmg or (b.x - p.x) ^ 2 + (b.y - p.y) ^ 2 > 0.8 then See(b.pic or PIC.fireball, b.x, b.y, b.z or 0.42, b.size or 0.45) end end
    if portal and portal.open then See(floor(clock * 6) % 2 == 0 and PIC.portal1 or PIC.portal2, portal.x, portal.y, 0.42, 0.85) end
    if portal and portal.open then Shine(PIC.glow, portal.x, portal.y, 0.45, 1.6, 0.35 + 0.12 * sin(clock * 5), 0.7, 0.3, 1) end
    for i = 1, #bolts do
        local b, one = bolts[i], floor(clock * 10) % 2 == 0
        local s = b.shot
        See(s == "fire" and (one and PIC.fire1 or PIC.fire2) or s == "thorn" and (one and PIC.thorn1 or PIC.thorn2) or s == "ice" and (one and PIC.ice1 or PIC.ice2) or one and PIC.bolt1 or PIC.bolt2, b.x, b.y, 0.42, 0.34)
        if b.lit then Lie(PIC.glow, b.x, b.y, 0.9, 0.5, b.lit[1], b.lit[2], b.lit[3], true) end
    end
    for i = 1, #puffs do local f = puffs[i]; See(f.pic, f.x, f.y, f.z, f.size * (1.5 - 0.5 * f.left / f.secs), f.left / f.secs) end
    slotsUsed = 0
    for i = 1, showN do DrawSprite(show[i]) end
    G.DrawNumbers()
    G.DrawClocks()
    for i = slotsUsed + 1, #slots do slots[i]:Hide() end

    -- arms: they sway as you walk, kick when you fire, dip while you reload and follow your aim
    C.Arms()
    local magic = p.casting or not p.sword and not p.gun.mana and p.mag + p.ammo <= 0
    local mid = magic or not p.sword and p.gun.center       -- a pistol is held in the middle
    local dip = p.reload and sin(min(1, (p.reloadFor - p.reload) / p.reloadFor) * PI) * 10 or 0
    local ax = 322 + cos(bob / 2) * 6 + recoil * 5 - (mid and 82 or 0) + (p.aimX - W / 2) * 0.12
    local ay = HUD_H + 104 - abs(sin(bob / 2)) * 6 - recoil * 7 - dip - (mid and 4 or 0) + min(0, p.aimY - HORIZON) * 0.1
    if p.sword then
        ax = p.blade.x + cos(bob / 2) * 6 + (p.aimX - W / 2) * 0.12 - (magic and p.blade.reach and 60 or 0)
        if p.swing then ax = ax - (p.blade.slide or 0) * (1 - p.swing / p.swingFor); ay = ay + 6 end
    end
    local cell = magic and 3 or p.sword and (not p.swing and 0 or p.swing > p.swingFor * 0.5 and 1 or 2) or p.reload and 2 or flash > 0 and 1 or 0
    local cx, cy = cell % 2 / 2, floor(cell / 2) / 2
    G.arms:SetTexCoord(cx + 0.002, cx + 0.498, cy + 0.002, cy + 0.498)
    G.arms:SetVertexColor(1, 1, 1, p.stealth and 0.35 or 1)
    G.arms:ClearAllPoints(); G.arms:SetPoint("CENTER", root, "BOTTOMLEFT", ax, ay)
    if flash > 0 and not p.reload and not p.sword then
        local s = 54 + random() * 22 + (p.gun.kick > 0.9 and 22 or 0)
        Put(G.flash, (magic or p.gun.mana) and PIC.magic or PIC.flash)
        G.flash:SetSize(s, s); G.flash:ClearAllPoints()
        G.flash:SetPoint("CENTER", root, "BOTTOMLEFT", ax + (magic and 10 or p.gun.center and 0 or -43), ay + (magic and -36 or p.gun.center and 34 or 17))
        G.flash:Show()
    else G.flash:Hide() end
    for i = 1, 4 do
        local c = G.cross[i]
        c.t:ClearAllPoints(); c.t:SetPoint("CENTER", root, "BOTTOMLEFT", p.aimX + c.x, p.aimY + c.y)
    end

    -- the bar
    Put(G.face, class.faces[hurt > 0 and 2 or (flash > 0 or p.cool > 0) and 3 or 1])
    local f = p.hp / p.maxhp
    if f > 0 then
        G.hpBar:SetSize(110 * f, 10); G.hpBar:ClearAllPoints(); G.hpBar:SetPoint("CENTER", root, "BOTTOMLEFT", 8 + 55 * f, 13)
        G.hpBar:SetColorTexture(min(1, 2 - 2 * f), min(0.9, 2 * f), 0.2, 1); G.hpBar:Show()
    else G.hpBar:Hide() end
    if p.shield > 0 then
        local q = min(1, p.shield / 40)
        G.soakBar:SetSize(110 * q, 3); G.soakBar:ClearAllPoints(); G.soakBar:SetPoint("CENTER", root, "BOTTOMLEFT", 8 + 55 * q, 18); G.soakBar:Show()
    else G.soakBar:Hide() end
    for i = 1, 3 do
        local s, left = G.slots[i], p.cd[i]
        if left > 0 then
            local h = max(1, 26 * min(1, left / p.cdMax[i]))
            s.dark:SetSize(26, h); s.dark:ClearAllPoints(); s.dark:SetPoint("CENTER", root, "BOTTOMLEFT", s.x, 12 + h / 2); s.dark:Show()
            s.text:SetText(floor(left) + 1)
        else s.dark:Hide(); s.text:SetText("") end
    end
    G.hpText:SetText(("Health %d"):format(max(0, floor(p.hp + 0.5))))
    G.ammoText:SetText(p.sword and p.blade.name or p.gun.mana and (p.gun.name .. "  |cff9fd8ffno ammo needed|r") or p.mag + p.ammo <= 0 and "Magic only!" or p.reload and "Reloading..." or ("%d / %d"):format(p.mag, p.ammo))
    G.leftText:SetText(z and ("|cffffd100Gold: %d|r"):format(floor(z.cash / 10)) or portal and portal.open and "The portal is open!" or lv.rush and ("Bosses left: %d"):format(total - kills) or lv.boss and "Defeat " .. queen.k.name or ("%s left: %d"):format(lv.foes or "Murlocs", total - kills))
    G.msgText:SetText(msg or "")
    if p.down then C.DownText() end
    local buffs = ""
    if p.lust then buffs = buffs .. ("|cffff5040Bloodlust %d|r  "):format(p.lust + 1) end
    if p.berserk then buffs = buffs .. ("|cffc060ffBerserking %d|r  "):format(p.berserk + 1) end
    if p.wall then buffs = buffs .. ("|cffd0b080Shield Wall %d|r  "):format(p.wall + 1) end
    if p.stealth then buffs = buffs .. ("|cffa0a0ffStealth %d|r  "):format(p.stealth + 1) end
    if p.sprint then buffs = buffs .. ("|cffffff80Sprint %d|r  "):format(p.sprint + 1) end
    if z and z.double then buffs = buffs .. ("|cffffe060Double gold %d|r  "):format(z.double + 1) end
    if z and z.insta then buffs = buffs .. ("|cff70c0ffOne hit kills %d|r  "):format(z.insta + 1) end
    if p.phoenix then buffs = buffs .. "|cffffa040Phoenix|r  " end
    if z and p.gear then
        for i, o in ipairs(G.SETS) do local n = G.Count(i); if n >= 2 then buffs = buffs .. ("|cffd0b070%s %d/4|r  "):format(o.name, n) end end
    end
    if pet then buffs = buffs .. ("|cffa0e060Boar %d|r"):format(pet.left + 1) end
    G.buffText:SetText(buffs)
    G.promptText:SetText(z and z.near and z.near.id == "m" and "F  -  Mogrin the Outfitter: gear" or z and z.near and ("F  -  %s (%d gold)"):format(z.offer, z.near.cost / 10) or "")
    if portal and portal.open and not leaving then
        G.timeText:SetText(portal.time > 0 and ("%d"):format(portal.time + 1) or lv.flood and lv.flood[2] or "THE TIDE!")
        if portal.time < 6 then G.timeText:SetTextColor(1, 0.25, 0.2) else G.timeText:SetTextColor(1, 0.82, 0) end
    else G.timeText:SetText("") end
    if hurt > 0 or p.down then G.red:SetColorTexture(0.8, 0, 0, 1); G.red:SetAlpha(p.down and 0.3 or hurt); G.red:Show()
    elseif p.ring then G.red:SetColorTexture(p.ring[1], p.ring[2], p.ring[3], 1); G.red:SetAlpha(min(0.5, p.ring[4] * 1.4)); G.red:Show()
    else G.red:Hide() end
    if queen and queen.awake and not queen.dead then
        local q = queen.hp / queen.max
        G.bossBar:SetSize(max(1, 260 * q), 16); G.bossBar:ClearAllPoints(); G.bossBar:SetPoint("CENTER", root, "BOTTOMLEFT", W / 2 - 130 + 130 * q, H - 16)
        G.bossBar:Show(); G.bossBack:Show(); G.bossText:SetText(queen.k.name); G.bossNum:SetText(("%d / %d"):format(ceil(queen.hp), ceil(queen.max)))
    else G.bossBar:Hide(); G.bossBack:Hide(); G.bossText:SetText(""); G.bossNum:SetText("") end

    -- the little map
    dotsUsed = 0
    for i = 1, #mobs do local m = mobs[i]; if not m.dead then MiniDot(m.x, m.y, m.k.boss and 6 or 3, 1, 0.3, 0.25) end end
    if z then for i = 1, #z.shop do local s = z.shop[i]; if not s.sold then MiniDot(s.x, s.y, 3, 1, 0.85, 0.3) end end end
    if portal and portal.open then MiniDot(portal.x, portal.y, 5, 0.8, 0.4, 1) end
    if team then C.MiniMates() end
    MiniDot(p.x, p.y, 4, 0.3, 1, 0.4)
    MiniDot(p.x + cosA * 1.2, p.y + sinA * 1.2, 2, 0.8, 1, 0.8)
    for i = dotsUsed + 1, #mini.dots do mini.dots[i]:Hide() end

    A.SetInfo(z and ("Score %d   Round %d   Best %d"):format(score, z.round, max(score, A.Best("undead"))) or ("Score %d   Level %d of %d"):format(score, level, #LEVELS))
end

-- for tests
function G._Z() return z end
function G._HitMe(n, chill) HurtYou(n, chill) end
-- co-op test hooks: a hero by id, hurting a hero, and putting one next to another
function G._Mate(id) local m = team and C.byId[id]; if not m then return nil end; if m == cur then return p end; return m.p end
function G._HurtHero(id, n) local q = G._Mate(id); if q then q.hp = q.hp - n end end
function G._Beside(a, b) local qa, qb = G._Mate(a), G._Mate(b); if qa and qb then qa.x, qa.y = qb.x + 0.3, qb.y end end
function G._Hurt(m, n) HurtMob(m, n) end
function G._Unlock(v) A.db.undead = v end
function G._State() return { hazards = hazards, room = field and Room, spawns = spawns, phase = phase, class = class, pet = pet, shots = shots, offer = ui.offer, ui = ui, p = p, mobs = mobs, items = items, bolts = bolts, portal = portal, queen = queen, level = level, score = score,
    kills = kills, total = total, won = won, leaving = leaving, steps = steps, grid = grid, gw = gw, gh = gh, slotsUsed = slotsUsed, clock = clock } end
function G._Level(n) LoadLevel(n) end
function G._Aimed() return Aimed(AimAngle()) end
function G._Give(kind) items[#items + 1] = { pic = PIC[kind], kind = kind, x = p.x, y = p.y } end
function G._Kills(n) kills = n end
G._Levels = LEVELS

A.Register(G)
