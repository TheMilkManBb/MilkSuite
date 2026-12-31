-- MilkTable: several players' copies playing together over addon messages.
-- lua5.1 test/test_table.lua MilkTable <harness dir>
dofile(arg[2] .. "/mockwow.lua"); dofile("helper.lua")
local DIR = arg[1]
local P = {}          -- name -> { MT, env, group, muted }
local NET = {}
local SENT_MAX = 0
local DROP = nil      -- function(m) return true to lose a message

local function Full(n) return n:find("-", 1, true) and n or (n .. "-TestRealm") end
local function Player(name, group)
  local env = setmetatable({}, { __index = _G })
  -- the others in the group, as party1..partyN (you aren't one of them)
  local others = {}
  for _, g in ipairs(group or {}) do if g ~= name then others[#others + 1] = g end end
  env.UnitName = function(u)
    if u == "player" then return name end
    local i = tonumber(tostring(u):match("^party(%d+)$"))
    if i and others[i] then return others[i], REALM_OF and REALM_OF(others[i]) or nil end
    return nil
  end
  env.GetNumGroupMembers = function() return group and #group or 0 end
  env.UnitIsUnit = function(a, b) return a == b end
  env.IsInGroup = function() return group ~= nil end
  env.IsInRaid = function() return false end
  local function inGroup(n)
    if not group then return false end
    n = Full(n)
    for _, g in ipairs(group) do if Full(g) == n then return true end end
    return false
  end
  env.UnitInParty = inGroup
  env.UnitInRaid = function() return nil end
  env.C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function(prefix, msg, chan, target)
      if #msg > SENT_MAX then SENT_MAX = #msg end
      NET[#NET + 1] = { prefix = prefix, msg = msg, chan = chan, target = target, from = FROM_FMT and FROM_FMT(name) or (name .. "-TestRealm"), group = group }
    end }
  local MT = H.Load(DIR, env)
  MT.SetUpDB()
  if MT.OnReady then MT.OnReady() end
  local p = { MT = MT, env = env, group = group }
  MT.ShowInvite = function(inv) p.invite = inv end
  P[name] = p
  return p
end

local function Deliver()
  local guard = 0
  while #NET > 0 and guard < 5000 do
    guard = guard + 1
    local m = table.remove(NET, 1)
    local sender = P[m.from:match("^[^-]+")]
    if not (sender and sender.muted) and not (DROP and DROP(m)) then
      if m.chan == "WHISPER" then
        local to = P[(m.target or ""):match("^[^-]+")]
        if to then to.MT.Receive(m.prefix, m.msg, m.chan, m.from) end
      else
        for _, g in ipairs(m.group or {}) do
          local to = P[g]
          if to then to.MT.Receive(m.prefix, m.msg, m.chan, m.from) end
        end
      end
    end
  end
end
local function Pump(rounds)
  for _ = 1, rounds or 6 do Deliver(); Tick(0.5); Deliver() end
end

-- 1. two friends by name -----------------------------------------------------
local ann, bob = Player("Ann"), Player("Bob")
ann.MT.Host("four")
check(ann.MT.table and ann.MT.table.status == "lobby" and #ann.MT.table.seats == 1, "Ann opens a Four in a Row table")
ann.MT.Invite("Bob")
Pump()
check(bob.invite and bob.invite.game == "four" and bob.invite.host:match("^Ann"), "Bob is invited")
bob.MT.AcceptInvite()
Pump()
check(#ann.MT.table.seats == 2, "Bob takes a seat")
check(bob.MT.table and bob.MT.table.status == "lobby" and #bob.MT.table.seats == 2, "Bob sees the seats")
ann.MT.Start()
Pump()
local A, B = ann.MT.table, bob.MT.table
check(A.status == "playing" and B.status == "playing", "the game starts for both")
check(A.seed == B.seed and ann.MT.MySeat() == 1 and bob.MT.MySeat() == 2, "same game, Ann seat 1, Bob seat 2")
check(ann.MT.MakeMove("4"), "Ann drops in column 4")
Pump()
check(B.state.board[4][1] == 1, "Bob sees it")
check(not bob.MT.MakeMove("x") and not ann.MT.MakeMove("4"), "bad moves and moves out of turn are refused")
check(bob.MT.MakeMove("3"), "Bob drops in column 3")
Pump()
check(A.state.board[3][1] == 2, "Ann sees Bob's move (it went through Ann as host)")
for _, pair in ipairs({ { "4", "3" }, { "4", "3" } }) do
  ann.MT.MakeMove(pair[1]); Pump(); bob.MT.MakeMove(pair[2]); Pump()
end
ann.MT.MakeMove("4"); Pump()
check(A.status == "over" and B.status == "over", "four up: the game is over for both")
check(A.state.result.winners[1] == 1 and B.state.result.winners[1] == 1, "both agree Ann won")
check(ann.MT.db.stats.four.w == 1 and bob.MT.db.stats.four.l == 1, "a win for Ann, a loss for Bob, saved")
ann.MT.Rematch()
Pump()
check(A.status == "playing" and B.status == "playing" and A.state.moves == 0 and B.seed == A.seed, "Rematch starts a fresh game for both")

-- 2. a lost message is caught up ----------------------------------------------
local dropped = false
DROP = function(m)
  if not dropped and m.msg:match("^ACT") and (m.target or ""):match("^Bob") then dropped = true return true end
end
local turn = A.state.turn
local mover = turn == 1 and ann or bob
mover.MT.MakeMove("1"); Pump()
DROP = nil
for _ = 1, 12 do Tick(1); Deliver() end   -- the host's heartbeat lets Bob notice
local other = turn == 1 and bob or ann
other.MT.MakeMove("2"); Pump()
local mover2 = A.state.turn == 1 and ann or bob
mover2.MT.MakeMove("1"); Pump()
check(dropped, "(a move to Bob was lost)")
local same = true
for c = 1, 7 do for r = 1, 6 do if A.state.board[c][r] ~= B.state.board[c][r] then same = false end end end
check(same and A.seq == B.seq, "Bob catches up and both boards match")

-- the very last move lost: the host's heartbeat still brings it
ann.MT.Leave(); bob.MT.Leave(); Pump()
ann.MT.Host("ttt"); ann.MT.Invite("Bob"); Pump(); bob.MT.AcceptInvite(); Pump(); ann.MT.Start(); Pump()
for _, m in ipairs({ "1", "4", "2", "5" }) do
  local who = ann.MT.table.state.turn == 1 and ann or bob
  who.MT.MakeMove(m); Pump()
end
DROP = function(m) return m.msg:match("^ACT") ~= nil end
ann.MT.MakeMove("3"); Pump(1)
DROP = nil
check(ann.MT.table.status == "over" and bob.MT.table.status == "playing", "(the winning move to Bob was lost)")
for _ = 1, 12 do Tick(1); Deliver() end
check(bob.MT.table.status == "over" and bob.MT.db.stats.ttt.l == 1, "Bob still sees the end and his loss")

-- 3. leaving ---------------------------------------------------------------------
bob.MT.Leave()
Pump()
check((ann.MT.lastNotice or ""):find("Bob", 1, true), "Bob leaves a finished game: Ann is told")
check(not ann.MT.CanRematch(), "and there's no rematch without him")
ann.MT.Host("four"); ann.MT.Invite("Bob"); Pump(); bob.MT.AcceptInvite(); Pump(); ann.MT.Start(); Pump()
bob.MT.Leave(); Pump()
check(ann.MT.table.status == "over" and ann.MT.lastNotice:find("Bob left", 1, true), "Bob leaves mid-game: Ann is told, the game ends")
check(bob.MT.table == nil, "Bob's table is closed")

-- 4. someone goes quiet ------------------------------------------------------------
ann.MT.Host("ttt"); ann.MT.Invite("Bob"); Pump(); bob.MT.AcceptInvite(); Pump(); ann.MT.Start(); Pump()
bob.muted = true
for _ = 1, 25 do Tick(1); Deliver() end
check(ann.MT.table.status == "playing", "not given up after 25 s")
for _ = 1, 45 do Tick(1); Deliver() end
check(ann.MT.table.status == "over" and (ann.MT.lastNotice or ""):find("Bob", 1, true), "after a minute quiet, the game ends")
bob.muted = false
Pump()
bob.MT.Leave(); ann.MT.Leave(); Pump()

-- with the testing option, a computer takes the seat instead
ann.MT.db.aiTesting = true
ann.MT.Host("ttt"); ann.MT.Invite("Bob"); Pump(); bob.MT.AcceptInvite(); Pump(); ann.MT.Start(); Pump()
bob.muted = true
for _ = 1, 70 do Tick(1); Deliver() end
check(ann.MT.table.status == "playing" and ann.MT.table.ai[2], "testing option on: a computer takes Bob's seat")
ann.MT.MakeMove(ann.MT.table.state.turn == 1 and "5" or "1")
for _ = 1, 30 do Tick(1); Deliver() if ann.MT.table.state.turn == 1 and not ann.MT.table.state.result then ann.MT.MakeMove(ann.MT.Games.ttt.AI(ann.MT.table.state, 1)) end end
check(ann.MT.table.status == "over", "and the game plays to the end")
bob.muted = false
ann.MT.Leave(); bob.MT.Leave(); Pump()

-- 5. computer players ---------------------------------------------------------------
ann.MT.db.aiTesting = false
ann.MT.Host("dice")
check(ann.MT.AddComputer() and #ann.MT.table.seats == 2, "a computer can always take a seat")
ann.MT.Start()
local G = ann.MT.Games.dice
for _ = 1, 400 do
  local t = ann.MT.table
  if t.status ~= "playing" then break end
  if G.Turn(t.state) == 1 then ann.MT.MakeMove(G.AI(t.state, 1)) end
  Tick(1); Deliver()
end
check(ann.MT.table.status == "over", "a whole game of Five Dice against the computer")
check(ann.MT.db.stats.dice and ((ann.MT.db.stats.dice.w or 0) + (ann.MT.db.stats.dice.l or 0) + (ann.MT.db.stats.dice.d or 0)) == 1, "the result is saved")
ann.MT.Leave()

-- 5a. removing a seat keeps the computer marks on the right seats; a full table says so
ann.MT.Host("cards"); ann.MT.Invite("Bob"); Pump(); bob.MT.AcceptInvite(); Pump()
ann.MT.AddComputer(); ann.MT.AddComputer(); Pump()
ann.MT.RemoveSeat(2); Pump()
local t5 = ann.MT.table
check(t5.seats[2] == "Computer 1" and t5.ai[2] and t5.ai[3] and not t5.ai[4], "after Bob is removed, the computers' seats are still marked as computers")
ann.MT.AddComputer(); ann.MT.AddComputer()
check(#t5.seats == 4 and (ann.MT.lastNotice or ""):find("full", 1, true), "a full table says it's full (" .. tostring(ann.MT.lastNotice) .. ")")
local names = {}
for _, n in ipairs(t5.seats) do check(not names[n], "no two seats share a name (" .. n .. ")"); names[n] = true end
ann.MT.Leave(); bob.MT.Leave(); Pump()

-- 5b. a friend and a computer at the same table ----------------------------------
for _, g in ipairs({ "cards", "dice", "four", "ttt" }) do
  ann.MT.Host(g); ann.MT.Invite("Bob"); Pump(); bob.MT.AcceptInvite(); Pump()
  local G5 = ann.MT.Games[g]
  local added = #ann.MT.table.seats < G5.maxP and ann.MT.AddComputer()
  Pump()
  if added then
    check(#ann.MT.table.seats == 3 and #bob.MT.table.seats == 3 and bob.MT.table.ai[3], g .. ": Bob sees the computer's seat")
    check(ann.MT.Start(), g .. ": the game starts with a friend and a computer"); Pump()
    local who = { ann, bob }
    for _ = 1, 3000 do
      local t = ann.MT.table
      if t.status ~= "playing" then break end
      local waiting = G5.Waiting and G5.Waiting(t.state) or { G5.Turn(t.state) }
      for _, s in ipairs(waiting) do
        local p = who[s]
        if p and p.MT.table.state and p.MT.table.status == "playing" then p.MT.MakeMove(G5.AI(p.MT.table.state, s)) end
      end
      Tick(1); Deliver()
    end
    check(ann.MT.table.status == "over" and bob.MT.table.status == "over", g .. ": friend + computer game plays to the end (" .. ann.MT.table.status .. "/" .. tostring(bob.MT.table.status) .. ")")
  else
    print("  " .. g .. " has room for 2 only")
  end
  ann.MT.Leave(); bob.MT.Leave(); Pump()
end

-- 5c. the game writes the realm another way ("Test Realm", or a realm on party units) -----
FROM_FMT = function(n) return n .. "-Test Realm" end
REALM_OF = function() return "Test Realm" end
local grp = { "Hal", "Ida" }
local hal, ida = Player("Hal", grp), Player("Ida", grp)
hal.MT.Host("ttt"); hal.MT.InviteParty(); Pump()
check(not hal.invite, "realm written differently: the host still isn't invited to their own table")
check(ida.invite, "and the friend is")
ida.MT.AcceptInvite(); Pump()
check(#hal.MT.table.seats == 2 and ida.MT.MySeat() == 2, "the friend sits down and finds their own seat")
check(hal.MT.Start(), "the game starts"); Pump()
for _ = 1, 40 do
  local t = hal.MT.table
  if t.status ~= "playing" then break end
  local G = hal.MT.Games.ttt
  local who = G.Turn(t.state) == 1 and hal or ida
  who.MT.MakeMove(G.AI(who.MT.table.state, G.Turn(t.state))); Pump(2)
end
check(hal.MT.table.status == "over" and ida.MT.table.status == "over", "and plays to the end")
hal.MT.Leave(); ida.MT.Leave(); Pump()
-- the old group-channel invite still works when the group can't be read
hal.MT.Host("ttt")
local oldUnitName = hal.env.UnitName
hal.env.UnitName = function(u) if u == "player" then return "Hal" end end
hal.MT.InviteParty(); Pump()
check(ida.invite and not hal.invite, "group unreadable: everyone's asked on the group channel, not the host")
hal.env.UnitName = oldUnitName
ida.MT.DeclineInvite(); hal.MT.Leave(); Pump()
FROM_FMT, REALM_OF = nil, nil

-- 6. four in a party: Wild Cards ------------------------------------------------
local party = { "Cat", "Dan", "Eve", "Fay", "Gus" }
local cat, dan, eve, fay, gus = Player("Cat", party), Player("Dan", party), Player("Eve", party), Player("Fay", party), Player("Gus", party)
cat.MT.Host("cards")
cat.MT.InviteParty()
Pump()
check(dan.invite and eve.invite and fay.invite and gus.invite, "everyone in the party is invited")
check(not cat.invite, "the host isn't invited to their own table")
check((cat.MT.lastNotice or ""):find("Dan", 1, true) and (cat.MT.lastNotice or ""):find("Gus", 1, true), "the host is told who was asked: " .. tostring(cat.MT.lastNotice))
dan.MT.AcceptInvite(); eve.MT.AcceptInvite(); fay.MT.AcceptInvite(); Pump()
gus.MT.AcceptInvite(); Pump()
check(#cat.MT.table.seats == 4, "four seats taken")
check(gus.MT.table == nil and (gus.MT.lastNotice or ""):find("full", 1, true), "a fifth is told the table is full")
cat.MT.Start(); Pump()
local four = { cat, dan, eve, fay }
local W = cat.MT.Games.cards
for _ = 1, 3000 do
  local t = cat.MT.table
  if t.status ~= "playing" then break end
  local who = four[W.Turn(t.state)]
  who.MT.MakeMove(W.AI(who.MT.table.state, who.MT.MySeat()))
  Pump(1)
end
check(cat.MT.table.status == "over", "a four-player game of Wild Cards finishes")
Pump()
local agree = true
for _, p in ipairs(four) do
  if p.MT.table.status ~= "over" or p.MT.table.state.result.winners[1] ~= cat.MT.table.state.result.winners[1] then agree = false end
  if p.MT.table.seq ~= cat.MT.table.seq then agree = false end
end
check(agree, "all four agree on every move and the winner")
check(gus.MT.table == nil, "the party member who didn't join isn't bothered")

-- busy players say so
local hal = Player("Hal")
dan.MT.Leave(); eve.MT.Leave(); fay.MT.Leave(); cat.MT.Leave(); Pump()
cat.MT.Host("ttt"); cat.MT.InviteParty(); Pump(); eve.MT.AcceptInvite(); Pump()
check(eve.MT.table and eve.MT.table.status == "lobby", "(Eve sits at Cat's new table)")
cat.MT.Start(); Pump()
check(eve.MT.table.status == "playing", "(and their game starts: only a game being played makes you busy)")
eve.invite = nil
hal.MT.Host("ttt")
hal.MT.Invite("Eve")
Pump()
check(eve.invite == nil, "Eve isn't bothered by a second invite")
check((hal.MT.lastNotice or ""):find("Eve", 1, true) and hal.MT.lastNotice:find("busy", 1, true), "the host is told Eve is busy")

check(SENT_MAX <= 255, "every message fits the game's 255 limit (longest " .. SENT_MAX .. ")")
H.Finish()
