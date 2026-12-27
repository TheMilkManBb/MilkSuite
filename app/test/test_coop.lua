-- Co-op Murloc Massacre: a host and a friend, each with their own copy of the game, wired together
-- the way the app wires them (text lines both ways), all in one go with no network.
-- lua5.1 app/test/test_coop.lua <repo root>
local root = arg[1] or "."
local fails = 0
local function check(c, w) io.write((c and "ok:   " or "FAIL: ") .. w .. "\n") if not c then fails = fails + 1 end end

-- one app: its own WoW imitation, arcade and game, kept apart from the other's
local function App()
    local env = setmetatable({}, { __index = _G })
    env._G = env
    local function Load(path, ...) local f = assert(loadfile(path)); setfenv(f, env); return f(...) end
    Load(root .. "/app/ui/games/wow.lua")
    local A = {}
    for _, f in ipairs({ "Core", "Snake", "Rocks", "PinballData", "Pinball", "Bricks", "Murloc" }) do
        Load(root .. "/addons/MilkSuite_Arcade/" .. f .. ".lua", "MilkSuite_Arcade", A)
    end
    env.WOW.Resize(1024, 768, 1)
    env.WOW.Event("ADDON_LOADED", "MilkSuite_Arcade")
    return { env = env, A = A, G = A.games.murloc, W = env.WOW, inbox = {} }
end
local host, guest = App(), App()
local sent = { h = 0, g = 0 }
local biggest = 0
-- what each app sends lands in the other's inbox; it's read on the next frame, as over a real link
local function SendFrom(from, to)
    return function(who, text)
        sent[from] = sent[from] + 1
        if #text > biggest then biggest = #text end
        local box = to.inbox
        box[#box + 1] = { from == "h" and "h" or "1", text }
    end
end
local ROSTER = "h=Host\n1=Friend"
check(host.G.Coop(true, "h", ROSTER, SendFrom("h", guest)), "the host starts co-op")
check(guest.G.Coop(false, "1", ROSTER, SendFrom("g", host)), "the friend joins co-op")
host.A.Toggle(); guest.A.Toggle()
host.A.Play("murloc"); guest.A.Play("murloc")
check(host.A.State() == "play" and guest.A.State() == "play", "both apps start Murloc Massacre")

local function Deliver(app)
    local box = app.inbox
    app.inbox = {}
    for _, m in ipairs(box) do app.G.NetIn(m[1], m[2]) end
end
local function Frame(dt)
    Deliver(host); Deliver(guest)
    host.W.Frame(dt); guest.W.Frame(dt)
end
local function Run(sec) for _ = 1, math.floor(sec * 30) do Frame(1 / 30) end end
local function Errors(app) return app.W.errors[1] and (": " .. app.W.errors[1]) or "" end

Run(0.3)
-- both pick: the host a warrior-ish class 1, the friend class 3
host.W.Key(true, "1"); host.W.Key(false, "1")
Run(0.3)
check(host.G._State().phase == "class", "the host waits for the friend to pick (" .. tostring(host.G._State().phase) .. ")")
guest.W.Key(true, "3"); guest.W.Key(false, "3")
Run(0.5)
local hs, gs = host.G._State(), guest.G._State()
check(hs.phase == "play", "the level starts once both have picked (" .. tostring(hs.phase) .. ")")
check(gs.phase == "play", "the friend's app starts the level too (" .. tostring(gs.phase) .. ")")
check(#host.W.errors == 0 and #guest.W.errors == 0, "no Lua errors so far" .. Errors(host) .. Errors(guest))

-- the friend's app shows the same murlocs the host has
Run(1)
hs, gs = host.G._State(), guest.G._State()
check(#hs.mobs > 0 and #hs.mobs == #gs.mobs, ("both see the same number of murlocs (%d and %d)"):format(#hs.mobs, #gs.mobs))
check(sent.h > 10 and sent.g > 10, ("both apps keep talking (%d and %d lines)"):format(sent.h, sent.g))

-- the friend walks: the host sees them move
local q0 = host.G._Mate("1"); local before = { x = q0.x, y = q0.y }
guest.W.Key(true, "UP"); Run(1); guest.W.Key(false, "UP")
Run(0.3)
local after = host.G._Mate("1")
check(before and after and ((after.x - before.x) ^ 2 + (after.y - before.y) ^ 2) > 0.05, "the friend walks, and the host sees it")
-- the friend shoots: their ammo goes down at the host
local mag = host.G._Mate("1").mag
guest.W.Key(true, "SPACE"); Run(0.6); guest.W.Key(false, "SPACE")
Run(0.3)
local now = host.G._Mate("1")
check(now.mag < mag or now.ammo == nil or now.sword, "the friend shoots, and the host sees it")
check(#host.W.errors == 0 and #guest.W.errors == 0, "no Lua errors while playing" .. Errors(host) .. Errors(guest))

-- a downed friend is helped back up by standing next to them
host.G._HurtHero("1", 9999)
Run(0.2)
check(host.G._Mate("1").down, "the friend goes down instead of the game ending")
check(host.A.State() == "play", "the game goes on while someone is still standing")
host.G._Beside("h", "1")
Run(3.5)
check(not host.G._Mate("1").down, "standing next to them for a few seconds helps them up")

-- everyone keeps playing for a while: walking, turning and shooting, with no errors
for i = 1, 6 do
    host.W.Key(true, i % 2 == 0 and "LEFT" or "UP"); guest.W.Key(true, i % 2 == 0 and "RIGHT" or "UP")
    host.W.Key(true, "SPACE"); guest.W.Key(true, "SPACE")
    Run(1)
    host.W.Key(false, "LEFT"); host.W.Key(false, "UP"); guest.W.Key(false, "RIGHT"); guest.W.Key(false, "UP")
    host.W.Key(false, "SPACE"); guest.W.Key(false, "SPACE")
end
check(#host.W.errors == 0 and #guest.W.errors == 0, "no Lua errors after a long play" .. Errors(host) .. Errors(guest))
check(biggest < 60000, "each message stays small enough to send (" .. biggest .. " letters at most)")

-- when everyone is down, it's game over for both
host.G._HurtHero("h", 9999); host.G._HurtHero("1", 9999)
Run(1)
check(host.A.State() == "over", "everyone down ends the game at the host (" .. tostring(host.A.State()) .. ")")
check(guest.A.State() == "over", "and at the friend's app (" .. tostring(guest.A.State()) .. ")")
check(not host.G.InCoop() and not guest.G.InCoop(), "co-op is over in both apps afterwards")
check(#host.W.errors == 0 and #guest.W.errors == 0, "no Lua errors at the end" .. Errors(host) .. Errors(guest))

-- a second game straight after: starting again keeps co-op on (the last game's stop doesn't end it)
host.G.Coop(true, "h", ROSTER, SendFrom("h", guest)); guest.G.Coop(false, "1", ROSTER, SendFrom("g", host))
host.A.Play("murloc"); guest.A.Play("murloc")
check(host.G.InCoop() and guest.G.InCoop(), "a second co-op game starts")
Run(0.2)
host.W.Key(true, "2"); host.W.Key(false, "2"); guest.W.Key(true, "5"); guest.W.Key(false, "5")
Run(0.5)
check(host.G._State().phase == "play" and guest.G._State().phase == "play", "and both play it")
-- the friend goes back to the menu: the host carries on alone
guest.G.Stop()
Run(0.3)
check(host.G._Mate("1") == nil and host.A.State() == "play", "a friend who leaves is taken out, and the host plays on")
check(not guest.G.InCoop(), "the friend's app is out of co-op")
host.G.Stop()
check(not host.G.InCoop(), "the host stopping ends co-op")

-- the host leaving ends the friend's game
local h2, g2 = App(), App()
h2.G.Coop(true, "h", ROSTER, function() end); g2.G.Coop(false, "1", ROSTER, function() end)
g2.A.Toggle(); g2.A.Play("murloc")
g2.G.NetGone("h")
check(not g2.G.InCoop(), "the friend's game stops when the host leaves")

-- a broken or hostile message is ignored, not a crash
host.G.Coop(true, "h", ROSTER, function() end)
host.A.Play("murloc")
for _, bad in ipairs({ "in|x|y|z", "act|", "class|99", "up|nope", "snap|{{{", "zzz", "", "in|1e999|nan|0||0" }) do host.G.NetIn("1", bad) end
guest.G.Coop(false, "1", ROSTER, function() end)
guest.A.Play("murloc")
for _, bad in ipairs({ 'snap|{m={{i="x"}}}', "snap|{", "level|abc", "over|{", "say|" }) do guest.G.NetIn("h", bad) end
Run(0.3)
check(#host.W.errors == 0 and #guest.W.errors == 0, "bad messages are ignored" .. Errors(host) .. Errors(guest))

io.write(fails == 0 and "ALL GOOD\n" or (fails .. " FAILED\n"))
os.exit(fails == 0 and 0 or 1)
