-- Murloc Massacre's weapons: the mage's magic AK, Ice Shield, and the pistol start in Night of the Undead.
-- lua5.1 app/test/test_murloc_weapons.lua <repo root>
local root = arg[1] or "."
local fails = 0
local function check(c, w) io.write((c and "ok:   " or "FAIL: ") .. w .. "\n") if not c then fails = fails + 1 end end
local A = dofile(root .. "/app/test/arcade_env.lua")(root)
local G = A.games.murloc
local function Run(sec) for _ = 1, math.floor(sec * 30) do WOW.Frame(1 / 30) end end
local function Key(k) WOW.Key(true, k); WOW.Key(false, k) end
local function S() return G._State() end
A.Toggle()

-- the mage (class 2): its AK never runs out
A.Play("murloc"); Run(0.2)
G.Pick(2); Run(0.3)
local p = S().p
check(S().class.name == "Mage" and p.gun.mana, "the mage's AK shoots magic")
local mag, ammo = p.mag, p.ammo
WOW.Key(true, "SPACE"); Run(1.5); WOW.Key(false, "SPACE")
check(p.shots > 3, "the mage fires (" .. p.shots .. " shots)")
check(p.mag == mag and p.ammo == ammo, "and no bullets are used")
Key("R"); Run(0.1)
check(not p.reload, "there's nothing to reload")
check(p.gun.dmg < 1 and p.gun.rate > 0.105, "it hits a bit softer and fires a bit slower than before")

-- Ice Shield in place of Blink
local ab = S().class.abilities
check(ab[3] == "iceshield", "the mage's third ability is Ice Shield (" .. tostring(ab[3]) .. ")")
for _, a in ipairs(ab) do check(a ~= "blink", "no Blink any more (" .. a .. ")") end
local hp = p.hp
p.cd[3] = 0
Key("3"); Run(0.1)
check(p.shield >= 50 and p.ice, "Ice Shield soaks 50 damage")
check(p.hp == hp, "using it costs nothing")
-- a murloc right next to you is held in frost when the shield breaks
local mobs = S().mobs
local m = mobs[1]
m.x, m.y, m.dead, m.hp = p.x + 0.8, p.y, nil, 999
G._HitMe(30, true)
check(p.ice and p.shield > 0 and p.hp == hp, "a smaller hit is soaked whole")
check(not p.chill, "no chill while the shield is up")
G._HitMe(40)
check(not p.ice and p.shield == 0, "enough damage breaks it")
check(p.hp < hp and p.hp > hp - 40, "and only what's left over gets through (" .. p.hp .. " of " .. hp .. ")")
check(m.still and m.still > 0, "breaking it holds murlocs close by")

-- Night of the Undead: a pistol to start, the class's weapons to buy
G.Stop(); A.Play("murloc"); Run(0.2)
G._Unlock({})
G.Pick(6)
G.Pick(1)                      -- the warrior: a shotgun and a sword of its own
Run(0.3)
p = S().p
local z = G._Z()
check(z ~= nil, "Night of the Undead starts")
check(p.gun.name == "Pistol" and not p.blade and not p.sword, "everyone starts with just a pistol")
Key("4"); Run(0.1)
check(not p.sword, "nothing to switch to yet")
local function Buy(id)
    for _, s in ipairs(z.shop) do if s.id == id then p.x, p.y = s.x + 0.3, s.y; z.cash = 99999 end end
    Run(0.1); Key("F"); Run(0.1)
end
local spots = {}
for _, s in ipairs(z.shop) do spots[s.id] = true end
check(spots.e and spots.k, "the hall sells your gun and your second weapon")
Buy("e")
check(p.gun.name == "Shotgun", "buying your gun gives the warrior its shotgun (" .. p.gun.name .. ")")
check(p.mag == p.magMax and p.mag == 6, "loaded and ready")
Buy("k")
check(p.blade and p.blade.name == "Sword" and p.sword, "buying the second weapon gives the sword")
Key("4"); Run(0.1)
check(not p.sword and p.gun.name == "Shotgun", "4 switches between them")

-- the mage's second weapon is Frostbolt
G.Stop(); A.Play("murloc"); Run(0.2)
if not S().ui.undead then G.Pick(6) end
G.Pick(2); Run(0.3)
p, z = S().p, G._Z()
check(p.gun.name == "Pistol", "the mage starts with a pistol too")
Buy("k")
check(p.blade and p.blade.name == "Frostbolt", "the mage's second weapon is Frostbolt")
WOW.Key(true, "SPACE"); Run(1); WOW.Key(false, "SPACE")
Buy("e")
check(p.gun.mana and not p.sword, "and its gun is the magic AK")
check(#WOW.errors == 0, "no Lua errors" .. (WOW.errors[1] and (": " .. WOW.errors[1]) or ""))
io.write(fails == 0 and "ALL GOOD\n" or (fails .. " FAILED\n"))
os.exit(fails == 0 and 0 or 1)
