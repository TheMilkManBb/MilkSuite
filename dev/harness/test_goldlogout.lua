-- GoldTrail across logouts: the game may report 0 gold while logging out or
-- just after logging in. That must never count as gold gained or lost.
-- lua5.1 test_goldlogout.lua <AddOns dir> <harness dir> <phase> <saved file>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
local phase, file = arg[3], arg[4]
if phase == "r" then
  -- history as 1.6.3 left it: two logouts saved 0, two logins counted the whole balance
  local T = 1700000000
  MilkSuite_GoldDB = { offlineFix = nil, settings = { enabled = true }, chars = { ["Realm-Milkman"] = {
    money = 0, segs = {}, notes = {}, events = {
      { T, 14700, 0, "start" }, { T + 60, 15000, 300, "sell" },
      { T + 86400, 15000, 15000, "offline" }, { T + 86500, 15473, 473, "sell" },
      { T + 172800, 15473, 15473, "offline" }, { T + 172900, 15000, -473, "repair" } } } } }
elseif phase ~= "1" then dofile(file) end
local Suite = LoadAddon()
local GT = Suite.modules.gold

local function offlineSum(ch)
  local s, n = 0, 0
  for _, e in ipairs(ch.events) do if e[4] == "offline" then s = s + (e[3] or 0); n = n + 1 end end
  return s, n
end
local function login(money)
  Fire("PLAYER_LOGIN"); Fire("PLAYER_ENTERING_WORLD", true, false); RunTimers(); Tick(0.5)
end
local function logout()
  MONEY = 0                        -- what the client reports while logging out
  Tick(16)                         -- a heartbeat lands during logout
  Fire("PLAYER_LOGOUT")
end

if phase == "1" then
  MONEY = 14700
  login()
  Fire("MERCHANT_SHOW"); MONEY = 15000; Fire("PLAYER_MONEY"); Fire("MERCHANT_CLOSED")
  logout()
elseif phase == "2" then
  -- next day: the old bug saved 0 at logout and counted all 1g50s as earned offline
  NOW_OFFSET = (NOW_OFFSET or 0) + 86400
  MONEY = 15000
  login()
  local ch = GT.char
  local s, n = offlineSum(ch)
  check(s == 0, "logging back in counts no gold earned offline (got " .. s .. " copper in " .. n .. " entries)")
  local st = GT.Stats(ch, GT.SessionStart())
  check(st.net == 0 and st.gains == 0, "session net 0 (got " .. st.net .. ")")
  logout()
elseif phase == "3" then
  -- money not loaded yet when the world appears, real value a moment later
  NOW_OFFSET = 2 * 86400
  MONEY = 0
  Fire("PLAYER_LOGIN"); Fire("PLAYER_ENTERING_WORLD", true, false)
  Tick(16)
  MONEY = 15000; Fire("PLAYER_MONEY"); RunTimers(); Tick(12)
  local ch = GT.char
  local losses, gains = 0, 0
  for _, e in ipairs(ch.events) do
    local d = e[3] or 0
    if d < 0 then losses = losses + d elseif d > 0 then gains = gains + d end
  end
  check(losses == 0 and gains == 300, "a 0 read at login records nothing (gains " .. gains .. ", losses " .. losses .. ")")
  -- a real drop to 0 still counts
  Fire("MERCHANT_SHOW"); MONEY = 0; Fire("PLAYER_MONEY"); Fire("MERCHANT_CLOSED")
  local e = ch.events[#ch.events]
  check(e[3] == -15000 and e[2] == 0, "really spending it all is still recorded")
  -- money change missed by events is picked up by the heartbeat as a real entry
  MONEY = 500; Tick(16)
  e = ch.events[#ch.events]
  check(e[3] == 500, "a change with no money event is still recorded, not silently absorbed")
end
if phase == "r" then
  login()
  local ch = MilkSuite_GoldDB.chars["Realm-Milkman"]
  local s, n = offlineSum(ch)
  check(n == 2 and s == 0, "old phantom offline gains repaired to 0 (" .. s .. " copper, " .. n .. " entries kept)")
  check(#ch.events == 6, "no entries deleted (" .. #ch.events .. ")")
  check(ch.events[4][3] == 473 and ch.events[6][3] == -473, "real entries untouched")
  local logged
  for _, e in ipairs(MilkSuite_Log.entries) do if e.msg:find("fixed 2") then logged = true end end
  check(logged, "the repair is logged")
  check(MilkSuite_GoldDB.offlineFix == 1, "runs once")
end
WriteSavedVariables(file, { "MilkSuiteDB", "MilkSuite_GoldDB" })
out("Harness errors: " .. #ERRORS)
for _, e in ipairs(ERRORS) do out("  " .. e) end
if #ERRORS > 0 then fails = fails + 1 end
out(fails == 0 and "ALL GOOD" or ("PROBLEMS: " .. fails))
