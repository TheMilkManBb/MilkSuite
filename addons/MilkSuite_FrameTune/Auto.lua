-- FrameTune: auto tuner
-- Keeps you near your target FPS by lowering one setting at a time (cheapest
-- looking loss first) and giving them back when there is room.
--
-- "Within reason" means:
--   * it never goes above your own settings (it only gives back what it took)
--   * it never goes under the floor set for each setting on the Auto tab
--   * it does not touch anything in combat unless you allow it
--   * it waits several seconds of low FPS before acting, and a while after
--     each change, so a one-off dip never triggers it
--   * your own settings come back when you turn it off, log out, or /ft restore

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local FT = Suite:Module("frametune")
local A = {}
FT.Auto = A

local COOLDOWN = 6      -- seconds between changes
local belowSince, aboveSince, lastChange = nil, nil, 0
A.state = "off"

local function DB()
  FT.db.auto = FT.db.auto or { stack = {}, baseline = {} }
  return FT.db.auto
end

local function Ladder(cvar)
  for _, l in ipairs(FT.LADDER) do if l.cvar == cvar then return l end end
end

function A.Floor(cvar)
  local f = FT.S().floors[cvar]
  if f ~= nil then return f end
  local l = Ladder(cvar)
  return l and l.floor or 0
end

local function Say(msg)
  if FT.S().autoChat then FT.Print(msg) end
end

local function Label(cvar)
  local base = cvar:gsub("^raidG", "g")
  local it = FT.ITEMS[base] or FT.ITEMS[cvar]
  local l = it and it.label or cvar
  if base ~= cvar then l = l .. " (raid)" end
  return l
end

function A.Lower(st)
  local d = DB()
  for _, l in ipairs(FT.LADDER) do
    if not FT.S().ladderOff[l.cvar] then
      local eff = FT.Effective(l.cvar)
      local cur = FT.GetNum(eff)
      local floor = A.Floor(l.cvar)
      if cur and not FT.Locked(eff) and cur > floor + 1e-6 then
        local new = math.max(floor, cur - (l.stepBy or 1))
        if FT.Set(eff, new, "auto") then
          local got = FT.GetNum(eff)
          if got and math.abs(got - cur) > 1e-6 then
            if d.baseline[eff] == nil then d.baseline[eff] = FT.FmtValue(cur) end
            table.insert(d.stack, { cvar = eff, from = FT.FmtValue(cur), to = FT.Get(eff) })
            if FT.Places then FT.Places.NoteLowered(eff, got) end
            Say(string.format("FPS %d under target %d: %s %s -> %s",
              st and st.avg + 0.5 or 0, FT.S().targetFPS, Label(eff),
              FT.Advisor.LevelName(l.cvar, cur), FT.Advisor.LevelName(l.cvar, got)))
            return true
          end
        end
      end
    end
  end
  if A.state ~= "floor" then Say("Everything the auto tuner may lower is at its floor. See the Advice tab for other ideas.") end
  A.state = "floor"
  return false
end

function A.Raise(st)
  local d = DB()
  while #d.stack > 0 do
    local e = table.remove(d.stack)
    -- only give back a setting that is still where auto left it
    if FT.Get(e.cvar) == e.to then
      FT.Set(e.cvar, e.from, "auto")
      A.lastRaised = e
      local base = e.cvar:gsub("^raidG", "g")
      Say(string.format("Headroom (%d FPS): %s back to %s", st and st.avg + 0.5 or 0, Label(e.cvar),
        FT.Advisor.LevelName(base, tonumber(e.from) or 0)))
      if #d.stack == 0 then d.baseline = {} end
      return true
    end
  end
  d.baseline = {}
  return false
end

-- Put every setting auto changed back to your own value
function A.Restore(verbose)
  local d = DB()
  local n = 0
  for i = #d.stack, 1, -1 do
    local e = d.stack[i]
    if FT.Get(e.cvar) == e.to and FT.Set(e.cvar, e.from, "auto") then n = n + 1 end
  end
  d.stack, d.baseline = {}, {}
  belowSince, aboveSince = nil, nil
  if A.state == "floor" then A.state = FT.S().auto and "watching" or "off" end
  if verbose then FT.Print(n > 0 and ("restored " .. n .. " setting(s) to your own values") or "nothing to restore") end
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
  return n
end

-- The game's frame cap sits at (or just above) the target, so FPS can never
-- climb past it and "well above target" can't be seen: steady at the cap then
-- counts as room to give a setting back.
function A.Capped()
  if FT.Get("useMaxFPS") ~= "1" then return false end
  local cap = FT.GetNum("maxFPS")
  return cap ~= nil and cap <= FT.S().targetFPS * 1.05
end

function A.Changed()
  return #DB().stack
end

function A.SetEnabled(on)
  FT.S().auto = on and true or false
  belowSince, aboveSince = nil, nil
  if FT.Places then FT.Places.OnAuto(on) end
  if on then
    A.state = "watching"
    FT.Print(string.format("auto tuning ON, target %d FPS", FT.S().targetFPS))
  else
    A.Restore(false)
    A.state = "off"
    FT.Print("auto tuning OFF, your settings are back")
  end
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

-- Called once a second by the monitor
function A.Tick(s)
  if FT.Headroom and FT.Headroom.Running() then A.state = "testing"; return end
  if FT.Quality and FT.Quality.Active() then A.state = "quality"; return end
  if not FT.S().auto or not FT.IsEnabled() then A.state = "off"; return end
  local now = s.t
  -- a busy place's one-shot: when FPS dips just after you arrive, it all goes on at once
  if FT.Places and FT.Places.Tick(s) then
    lastChange, belowSince, aboveSince = now, nil, nil
    A.state = "settling"
    return
  end
  -- a setting just given back while capped: if FPS drops, take it straight back
  if A.probe and now - A.probe.at < 30 then
    local q = FT.Monitor.Stats(5)
    if q and q.n >= 4 and q.avg < FT.S().targetFPS * 0.95 and now - A.probe.at >= 5 then
      local e = A.probe
      A.probe = nil
      if FT.Get(e.cvar) == e.from and FT.Set(e.cvar, e.to, "auto") then
        table.insert(DB().stack, e)
        A.raiseBlockUntil = now + 300
        lastChange = now
        Say(("FPS dropped after giving back %s: lowered it again, trying again in 5 minutes."):format(Label(e.cvar)))
        return
      end
    end
  elseif A.probe then
    A.probe = nil
  end
  if s.skip then belowSince, aboveSince = nil, nil; A.state = "loading"; return end
  if s.bg then belowSince, aboveSince = nil, nil; A.state = "background"; return end
  if s.combat and not FT.S().autoInCombat then
    A.state = "combat"   -- hold, but keep the timers so it can act right after
    return
  end
  if now - lastChange < COOLDOWN then A.state = "settling"; return end
  local st = FT.Monitor.Stats(10)
  if not st or st.n < 5 then A.state = "watching"; return end
  local S = FT.S()
  local target = S.targetFPS
  if st.avg < target * (1 - S.autoMargin / 100) then
    aboveSince = nil
    belowSince = belowSince or now
    A.state = "low"
    if now - belowSince >= S.autoDownHold then
      if A.Lower(st) then
        lastChange = now
        -- far under target: take a second step right away
        if st.avg < target * 0.6 then A.Lower(st) end
      end
      belowSince = nil
    end
  elseif S.autoRaise and A.Changed() > 0 and now >= (A.raiseBlockUntil or 0)
      and (A.Capped() and st.low >= target * 0.97 or st.low > target * (1 + S.autoHeadroom / 100)) then
    belowSince = nil
    aboveSince = aboveSince or now
    A.state = "headroom"
    if now - aboveSince >= S.autoUpHold then
      if A.Raise(st) then
        lastChange = now
        if A.Capped() then A.probe = A.lastRaised and { cvar = A.lastRaised.cvar, from = A.lastRaised.from, to = A.lastRaised.to, at = now } end
      end
      aboveSince = nil
    end
  else
    belowSince, aboveSince = nil, nil
    if A.state ~= "floor" or st.avg >= target then A.state = "watching" end
  end
end

function A.OnLogin()
  if FT.S().autoRestoreOnLogin and A.Changed() > 0 then A.Restore(false) end
  A.state = FT.S().auto and "watching" or "off"
end

function A.OnLogout()
  if FT.S().autoRestoreOnLogin then A.Restore(false) end
end

A.STATE_TEXT = {
  off = "|cff888888Off|r",
  watching = "|cff55ff55Watching|r",
  low = "|cffffaa00FPS low, waiting to be sure|r",
  headroom = "|cff59ccffHeadroom, waiting to give settings back|r",
  settling = "|cffaaaaaaLetting the last change settle|r",
  combat = "|cffff7777Holding during combat|r",
  loading = "|cffaaaaaaLoading screen, paused|r",
  background = "|cffaaaaaaWoW is in the background, paused|r",
  floor = "|cffff5555At the floor, nothing left to lower|r",
  testing = "|cff59ccffHeadroom test running|r",
  quality = "|cff59ccffMax quality is in charge|r",
}
