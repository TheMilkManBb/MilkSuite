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

-- 5. /table debug shows the log in a box to copy
SlashCmdList = SlashCmdList or {}
ann.env.SlashCmdList.MILKTABLE("debug")
local box = ann.env.MilkTableDebug
check(box and box:IsShown(), "/table debug opens a box with the log")
check(box and box.edit and (box.edit:GetText() or ""):find("MilkTable", 1, true), "holding the log, ready to copy")

H.Finish()
