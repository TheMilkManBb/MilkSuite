-- FrameTune: Max quality at a lower cap
--
-- Pick a cap (say 60). FrameTune sets the cap, then raises graphics one step
-- at a time, best-looking first. After each step it watches for a while: if
-- the slowest moments still hold the cap the step stays, otherwise it goes
-- back and that setting is done. It ends at the highest settings that hold.
--
-- Your own settings (and cap and target) are saved before anything changes.
-- "Put my settings back" restores all of them; "Keep these" makes the new
-- ones yours. Nothing changes in combat or during loading screens.

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local FT = Suite:Module("frametune")
local Q = {}
FT.Quality = Q

Q.CHECK = 12      -- seconds to measure before starting
Q.HOLD = 20       -- seconds to watch each step
Q.HOLD_PCT = 0.97 -- the slowest 5% of seconds must stay at 97% of the cap or more

-- Best-looking first: the reverse of the order auto lowers things in, without
-- render scale (above 100% it costs far more than it shows).
function Q.Order()
  local t = {}
  for i = #FT.LADDER, 1, -1 do
    local l = FT.LADDER[i]
    if l.cvar ~= "renderScale" then t[#t + 1] = l end
  end
  return t
end

local function DB() return FT.db.quality end
function Q.Active() return DB() ~= nil end
function Q.Searching() local d = DB(); return d and d.phase ~= "done" end

local function Say(msg) FT.Print(msg) end

local function Label(cvar)
  local base = cvar:gsub("^raidG", "g")
  local it = FT.ITEMS[base] or FT.ITEMS[cvar]
  return it and it.label or cvar
end

function Q.Start(cap)
  if DB() then return false, "already running" end
  cap = math.floor(tonumber(cap) or 60)
  if InCombatLockdown and InCombatLockdown() then return false, "not during combat" end
  if FT.Headroom and FT.Headroom.Running() then return false, "the headroom test is running" end
  if FT.Auto and FT.Auto.Changed() > 0 then FT.Auto.Restore(false) end
  FT.db.quality = {
    cap = cap, phase = "check", since = GetTime(), idx = 1,
    before = { targetFPS = FT.S().targetFPS, useMaxFPS = FT.Get("useMaxFPS"), maxFPS = FT.Get("maxFPS"),
               auto = FT.S().auto },
    orig = {},      -- [cvar] = your value before Max quality touched it
    done = {},      -- [cvar] = true when it can't go higher
    raised = {},    -- list of { cvar, from, to } kept
  }
  FT.S().auto = false   -- the two would fight; Auto comes back with your settings
  FT.SetTarget(cap, true, true)
  Suite:Log("FrameTune", "max quality at " .. cap .. " FPS: started")
  Say(("Max quality at %d FPS: checking you can hold %d first. Stay out of combat; this takes a few minutes."):format(cap, cap))
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
  return true
end

-- Puts back every setting it changed, your cap and target, and Auto.
function Q.Restore(verbose)
  local d = DB()
  if not d then return 0 end
  local n = 0
  for cvar, v in pairs(d.orig) do
    if FT.Set(cvar, v, "max quality") then n = n + 1 end
  end
  FT.linking = true
  if d.before.maxFPS then FT.Set("maxFPS", d.before.maxFPS, "max quality") end
  if d.before.useMaxFPS then FT.Set("useMaxFPS", d.before.useMaxFPS, "max quality") end
  FT.linking = false
  FT.S().targetFPS = d.before.targetFPS
  FT.S().auto = d.before.auto and true or false
  FT.db.quality = nil
  if FT.Auto then FT.Auto.state = FT.S().auto and "watching" or "off" end
  Suite:Log("FrameTune", "max quality: your settings put back (" .. n .. ")")
  if verbose then Say("your own graphics settings, cap and target are back.") end
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
  return n
end

-- The new settings become yours.
function Q.Keep()
  local d = DB()
  if not d then return end
  FT.db.quality = nil
  if d.before.auto then FT.S().auto = true; if FT.Auto then FT.Auto.state = "watching" end end
  Suite:Log("FrameTune", ("max quality: kept, %d step(s) raised, cap %d"):format(#d.raised, d.cap))
  Say(("keeping these settings, cap %d FPS."):format(d.cap))
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

-- The next setting that can go up one step: cvar, current, next
local function NextStep(d)
  local order = Q.Order()
  while d.idx <= #order do
    local l = order[d.idx]
    local eff = FT.Effective(l.cvar)
    local it = FT.ITEMS[l.cvar] or {}
    local cur = FT.GetNum(eff)
    if not d.done[eff] and not FT.S().ladderOff[l.cvar] and cur and FT.Exists(eff) and not FT.Locked(eff)
        and it.max and cur + (l.stepBy or 1) <= it.max + 1e-6 then
      return eff, cur, cur + (l.stepBy or 1)
    end
    d.idx = d.idx + 1
  end
end

local function Holds(d, secs)
  local st = FT.Monitor.Stats(secs)
  if not st or st.n < secs * 0.7 then return nil end
  return st.low >= d.cap * Q.HOLD_PCT, st
end

local function Finish(d)
  d.phase = "done"
  local msg = #d.raised == 0 and "nothing could go higher and still hold the cap."
    or (#d.raised .. " step(s) raised and still holding " .. d.cap .. " FPS.")
  Say("Max quality done: " .. msg .. " Keep these, or put your settings back (FrameTune > Headroom).")
  Suite:Log("FrameTune", "max quality: done, " .. #d.raised .. " step(s)")
end

-- Once a second from the monitor
function Q.Tick(s)
  local d = DB()
  if not d or d.phase == "done" then return end
  local now = s.t
  if s.skip or s.bg or s.combat then d.since = now; return end   -- start the watch over afterwards
  if d.phase == "check" then
    if now - d.since < Q.CHECK then return end
    local ok, st = Holds(d, Q.CHECK)
    if ok == nil then return end
    if not ok then
      Say(("can't hold %d FPS here even at your current settings (slowest %d). Putting your settings back; try a lower cap."):format(d.cap, st.low + 0.5))
      Q.Restore(false)
      Q.lastMessage = ("Couldn't hold %d FPS at your current settings (slowest %d). Nothing was raised."):format(d.cap, st.low + 0.5)
      return
    end
    d.phase = "raise"
  end
  if d.phase == "raise" then
    local eff, cur, nxt = NextStep(d)
    if not eff then Finish(d); return end
    if d.orig[eff] == nil then d.orig[eff] = FT.FmtValue(cur) end
    if FT.Set(eff, nxt, "max quality") and FT.GetNum(eff) ~= cur then
      d.trying = { cvar = eff, from = FT.FmtValue(cur), to = FT.Get(eff) }
      d.phase, d.since = "hold", now
    else
      d.done[eff] = true
    end
    return
  end
  if d.phase == "hold" then
    local t = d.trying
    local ok, st = Holds(d, Q.HOLD)
    if now - d.since < Q.HOLD or ok == nil then
      -- give up on a step early if it's clearly too much
      local quick = FT.Monitor.Stats(5)
      if now - d.since >= 6 and quick and quick.n >= 4 and quick.avg < d.cap * 0.85 then ok = false else return end
    end
    if ok then
      d.raised[#d.raised + 1] = t
      Suite:Debug("FrameTune", ("max quality: %s %s -> %s holds"):format(Label(t.cvar), t.from, t.to))
    else
      FT.Set(t.cvar, t.from, "max quality")
      d.done[t.cvar] = true
      Suite:Debug("FrameTune", ("max quality: %s %s -> %s too much, back to %s"):format(Label(t.cvar), t.from, t.to, t.from))
    end
    d.trying = nil
    d.phase, d.since = "raise", now
  end
end

-- Login: a search cut short carries on (the step being watched starts over).
function Q.OnLogin()
  local d = DB()
  if d and d.phase == "hold" then d.since = GetTime() end
  if d and d.phase == "check" then d.since = GetTime() end
end

function Q.StatusText()
  local d = DB()
  if not d then return Q.lastMessage or "" end
  if d.phase == "check" then return ("Checking you can hold %d FPS at your current settings..."):format(d.cap) end
  if d.phase == "hold" and d.trying then
    return ("Trying %s %s -> %s, watching for %d s..."):format(Label(d.trying.cvar),
      FT.Advisor.LevelName(d.trying.cvar:gsub("^raidG", "g"), tonumber(d.trying.from) or 0),
      FT.Advisor.LevelName(d.trying.cvar:gsub("^raidG", "g"), tonumber(d.trying.to) or 0), Q.HOLD)
  end
  if d.phase == "done" then
    local parts = {}
    for _, r in ipairs(d.raised) do
      local base = r.cvar:gsub("^raidG", "g")
      parts[#parts + 1] = Label(r.cvar) .. " " .. FT.Advisor.LevelName(base, tonumber(r.to) or 0)
    end
    -- show each setting once, at its final level
    local seen, final = {}, {}
    for i = #parts, 1, -1 do
      local name = Label(d.raised[i].cvar)
      if not seen[name] then seen[name] = true; table.insert(final, 1, parts[i]) end
    end
    return ("|cff55ff55Done at %d FPS.|r Raised: %s"):format(d.cap, #final > 0 and table.concat(final, ", ") or "nothing")
  end
  return "Working..."
end
