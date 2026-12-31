-- MilkTable: troubleshooting. A log of every message sent and heard (and whether the game took it),
-- errors caught instead of silently stopping the game, and invites that aren't refused just because
-- an old table was left open.
-- lua5.1 test_debug.lua MilkTable <harness dir>
dofile(arg[2] .. "/mockwow.lua"); dofile("helper.lua")
local DIR = arg[1]
local P, NET = {}, {}
local REFUSE = nil   -- function(msg, chan) return a result code to refuse a send

local function Player(name)
  local env = setmetatable({}, { __index = _G })
  env.UnitName = function(u) if u == "player" then return name end end
  env.IsInGroup = function() return false end
  env.IsInRaid = function() return false end
  env.C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function(prefix, msg, chan, target)
      local code = REFUSE and REFUSE(msg, chan, name)
      if code then return code end
      NET[#NET + 1] = { prefix = prefix, msg = msg, chan = chan, target = target, from = name .. "-TestRealm" }
      return 0
    end }
  env.Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, GeneralError = 9 } }
  local MT = H.Load(DIR, env)
  MT.SetUpDB()
  if MT.OnReady then MT.OnReady() end
  local p = { MT = MT, env = env }
  MT.ShowInvite = function(inv) p.invite = inv end
  P[name] = p
  return p
end
local function Deliver()
  while #NET > 0 do
    local m = table.remove(NET, 1)
    local to = P[(m.target or ""):match("^[^-]+")]
    if to then to.MT.Receive(m.prefix, m.msg, m.chan, m.from) end
  end
end
local function Pump(n) for _ = 1, n or 6 do Deliver(); Tick(0.5); Deliver() end end

local ann, bob, cid = Player("Ann"), Player("Bob"), Player("Cid")

-- 1. the log: what went out, what came in
ann.MT.Host("four"); ann.MT.Invite("Bob"); Pump()
local a, b = ann.MT.DebugText(), bob.MT.DebugText()
check(a:find("sent", 1, true) and a:find("INV", 1, true) and a:find("Bob", 1, true), "Ann's log shows the invite going to Bob:\n" .. a)
check(b:find("heard", 1, true) and b:find("INV", 1, true) and b:find("Ann", 1, true), "Bob's log shows it arriving")
check(a:find("Prefix registered: yes", 1, true), "the log says whether the game took MilkTable's message name")
check(a:find("Table: ", 1, true) and a:find("lobby", 1, true) and a:find("Ann", 1, true), "and what the table looks like now")

-- 2. a send the game refuses is said, not lost quietly
REFUSE = function(msg, chan, who) if who == "Ann" and msg:find("^INV") then return 9 end end
ann.MT.lastNotice = nil
ann.MT.Invite("Cid"); Pump()
REFUSE = nil
check(not cid.invite, "(the game refused the invite)")
check(ann.MT.DebugText():find("refused", 1, true) and ann.MT.DebugText():find("GeneralError", 1, true), "the log says the game refused it, and why")
check((ann.MT.lastNotice or ""):find("wouldn't send", 1, true), "and Ann is told: " .. tostring(ann.MT.lastNotice))

-- 3. Bob joined Ann's table then closed the window; Cid's invite still reaches him
bob.MT.AcceptInvite(); Pump()
check(bob.MT.table and bob.MT.table.status == "lobby", "(Bob sits at Ann's table, game not started)")
cid.MT.Host("ttt"); cid.MT.Invite("Bob"); Pump()
check(bob.invite and bob.invite.host:match("^Cid"), "a table that hasn't started doesn't make Bob 'busy': Cid's invite shows")
check(not (cid.MT.lastNotice or ""):find("busy", 1, true), "and Cid isn't told he's busy")

-- 4. a computer that hits an error: caught, logged and said, not a silent freeze
bob.MT.Leave(); Pump()
local G = ann.MT.Games.ttt
local realAI = G.AI
G.AI = function() error("boom in the computer") end
ann.MT.QuickPlay("ttt")
local t = ann.MT.table
if ann.MT.MySeat() == t.state.turn then ann.MT.MakeMove(ann.MT.Games.ttt.Moves and ann.MT.Games.ttt.Moves(t.state)[1] or "5") end
for _ = 1, 6 do Tick(0.5) end
check(ann.MT.DebugText():find("boom in the computer", 1, true), "the error is in the log")
check((ann.MT.lastNotice or ""):find("computer", 1, true), "and Ann is told the computer couldn't move: " .. tostring(ann.MT.lastNotice))
G.AI = realAI
for _ = 1, 12 do Tick(0.5) end
check(t.state.moves >= 2 or t.status == "over", "once fixed, the computer carries on (it isn't stuck for good)")

-- 4b. an error while drawing the board goes in the log too, and the log says if the animation timer runs
ann.MT.UI.Safely("game", function() error("board broke") end)
check(ann.MT.DebugText():find("drawing the game", 1, true) and ann.MT.DebugText():find("board broke", 1, true), "a drawing error is in the log")
check(ann.MT.DebugText():find("Last drawing: the game", 1, true) and ann.MT.DebugText():find("FAILED", 1, true), "and the last drawing says it failed")
Tick(0.1)
check(ann.MT.DebugText():find("Animation timer: %d+ ticks"), "the log says whether the animation timer is ticking")

-- 5. /table debug shows the log in a box to copy
SlashCmdList = SlashCmdList or {}
ann.env.SlashCmdList.MILKTABLE("debug")
local box = ann.env.MilkTableDebug
check(box and box:IsShown(), "/table debug opens a box with the log")
check(box and box.edit and (box.edit:GetText() or ""):find("MilkTable", 1, true), "holding the log, ready to copy")

-- 6. A game like the user's: no realm name from the game ("Economy-"), and messages signed
-- "Name Something" with a space. Your own party message must be known as yours, and names
-- must never get a dangling "-".
NET = {}
local P2 = {}
local function Player2(name, group)
  local env = setmetatable({}, { __index = _G })
  env.UnitName = function(u)
    if u == "player" then return name end
    local i = tonumber(tostring(u):match("^party(%d+)$"))
    local others = {}
    for _, g in ipairs(group) do if g ~= name then others[#others + 1] = g end end
    if i and others[i] then return others[i] .. " Overdraft" end
  end
  env.GetNormalizedRealmName = function() return nil end
  env.GetRealmName = function() return "" end
  env.IsInGroup = function() return true end
  env.IsInRaid = function() return false end
  env.GetNumGroupMembers = function() return #group end
  env.UnitIsUnit = function(a, b) return a == b end
  env.UnitInParty = function(n) n = tostring(n):match("^[^%- ]+"); for _, g in ipairs(group) do if g == n then return true end end end
  env.C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function(prefix, msg, chan, target)
      NET[#NET + 1] = { prefix = prefix, msg = msg, chan = chan, target = target, from = name .. " Overdraft" }
      return 0
    end }
  local MT = H.Load(DIR, env)
  MT.SetUpDB(); if MT.OnReady then MT.OnReady() end
  local p = { MT = MT, env = env }
  MT.ShowInvite = function(inv) p.invite = inv end
  P2[name] = p
  return p
end
local function Deliver2()
  while #NET > 0 do
    local m = table.remove(NET, 1)
    if m.chan == "WHISPER" then
      local to = P2[(m.target or ""):match("^[^%- ]+")]
      if to then to.MT.Receive(m.prefix, m.msg, m.chan, m.from) end
    else
      for _, p in pairs(P2) do p.MT.Receive(m.prefix, m.msg, m.chan, m.from) end   -- you hear your own party message too
    end
  end
end
local function Pump2(n) for _ = 1, n or 6 do Deliver2(); Tick(0.5); Deliver2() end end
local eco = Player2("Economy", { "Economy", "Bot" })
local bot = Player2("Bot", { "Economy", "Bot" })
check(not eco.MT.Me():find("-$"), "no dangling '-' on my own name: " .. eco.MT.Me())
check(eco.MT.IsMe("Economy Overdraft") and not eco.MT.IsMe("Bot Overdraft") and not eco.MT.IsMe("Economyx"), "'Economy Overdraft' is me; 'Bot Overdraft' isn't")
eco.MT.Host("rps"); eco.MT.InviteParty(); Pump2()
check(not eco.invite, "my own party invite doesn't pop up an invite to myself")
check(bot.invite, "Bot is invited")
for _, l in ipairs(eco.MT.log) do check(not l:find("WHISPER [^:]*%-:"), "no whisper to a name ending in '-': " .. l) end
bot.MT.AcceptInvite(); Pump2()
check(#eco.MT.table.seats == 2, "Bot sits down at Economy's table")
eco.MT.Start(); Pump2()
check(bot.MT.table and bot.MT.table.status == "playing" and bot.MT.MySeat() == 2, "the game starts for Bot, in seat 2")

H.Finish()
