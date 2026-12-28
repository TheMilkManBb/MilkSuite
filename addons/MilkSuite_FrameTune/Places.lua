-- FrameTune: busy places (2.5.4)
-- While auto tuning is on, every place you visit gets a short log: how long you
-- stayed, your frame rate, and how low auto had to take each setting there.
-- Once a place has 3 visits and auto had to step in on at least half of them,
-- FrameTune works out a one-shot from those visits: each setting auto lowered
-- on at least half of them, at the level it typically (median) needed. On your
-- next visit, if your FPS dips a few seconds
-- after you arrive, the whole one-shot goes on at once instead of auto taking
-- a step every few seconds. When you leave, those settings go back.
--
-- It never goes under your floors, never touches a setting you took off auto's
-- list, never raises anything, and does nothing unless auto tuning is on.

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local FT = Suite:Module("frametune")
local P = {}
FT.Places = P

P.KEEP = 10          -- visits kept per place
P.MIN_SECS = 60      -- a visit shorter than this doesn't count
P.LEARN_AFTER = 3    -- visits before a one-shot is worked out
P.WAIT = 3           -- seconds after arriving (loading done) before a dip counts
P.WINDOW = 120       -- a one-shot is only used in the first 2 minutes of a visit

local visit          -- the visit in progress
P.visit = nil

local function DB()
  FT.db.places = FT.db.places or {}
  return FT.db.places
end

function P.Zone()
  local z = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
  if z == "" and GetZoneText then z = GetZoneText() or "" end
  return z
end

function P.Place(zone)
  local d = DB()
  d[zone] = d[zone] or { visits = {} }
  d[zone].visits = d[zone].visits or {}
  return d[zone]
end

local function On() return FT.db and FT.S().auto and FT.IsEnabled() and FT.S().placeShots ~= false end

---------------------------------------------------------------------------
-- Visits
---------------------------------------------------------------------------
function P.Start(zone)
  P.Finish()
  if not On() or zone == "" then return end
  visit = { zone = zone, at = GetTime(), when = time(), lowered = {}, sum = 0, n = 0, low = nil, ready = nil }
  P.visit = visit
end

-- auto lowered a setting (or a one-shot did): remember how low it went here
function P.NoteLowered(cvar, value)
  if not visit then return end
  local base = cvar:gsub("^raidG", "g")
  local v = tonumber(value)
  if not v then return end
  local cur = visit.lowered[base]
  if cur == nil or v < cur then visit.lowered[base] = v end
end

function P.Finish()
  local v = visit
  visit, P.visit = nil, nil
  if not v then return end
  -- put back what the one-shot set here (if nothing else changed it since)
  if v.shot then P.TakeBack(v.zone) end
  local secs = GetTime() - v.at
  if secs < P.MIN_SECS or v.n == 0 then return end
  local place = P.Place(v.zone)
  local low = {}
  for k, val in pairs(v.lowered) do low[k] = val end
  table.insert(place.visits, { t = v.when, secs = math.floor(secs + 0.5), avg = math.floor(v.sum / v.n + 0.5),
    low = math.floor((v.low or 0) + 0.5), lowered = low, shot = v.shot and true or nil })
  while #place.visits > P.KEEP do table.remove(place.visits, 1) end
  P.Learn(v.zone)
end

---------------------------------------------------------------------------
-- Working out the one-shot
---------------------------------------------------------------------------
local function Median(t)
  table.sort(t)
  local n = #t
  if n == 0 then return nil end
  if n % 2 == 1 then return t[(n + 1) / 2] end
  -- an even count: the higher of the middle two (the gentler setting)
  return t[n / 2 + 1]
end

function P.Work(place)
  local visits = place.visits or {}
  if #visits < P.LEARN_AFTER then return nil, "needs " .. (P.LEARN_AFTER - #visits) .. " more visit(s)" end
  local dipped, values = 0, {}
  for _, vv in ipairs(visits) do
    if next(vv.lowered or {}) then
      dipped = dipped + 1
      for k, val in pairs(vv.lowered) do values[k] = values[k] or {}; table.insert(values[k], val) end
    end
  end
  if dipped * 2 < #visits then return nil, "FPS holds up here" end
  local shot, any = {}, false
  for k, list in pairs(values) do
    if #list * 2 >= dipped then shot[k] = Median(list); any = true end
  end
  if not any then return nil, "nothing lowered often enough" end
  return shot
end

local function Same(a, b)
  if not a or not b then return a == b end
  for k, v in pairs(a) do if b[k] ~= v then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

local function Label(cvar)
  local it = FT.ITEMS[cvar]
  return it and it.label or cvar
end

function P.Describe(shot)
  if not shot then return "" end
  local parts = {}
  for _, l in ipairs(FT.LADDER) do
    if shot[l.cvar] then parts[#parts + 1] = Label(l.cvar) .. " " .. FT.Advisor.LevelName(l.cvar, shot[l.cvar]) end
  end
  for k, v in pairs(shot) do
    local inLadder = false
    for _, l in ipairs(FT.LADDER) do if l.cvar == k then inLadder = true end end
    if not inLadder then parts[#parts + 1] = Label(k) .. " " .. tostring(v) end
  end
  return table.concat(parts, ", ")
end

function P.Learn(zone)
  local place = P.Place(zone)
  local shot, why = P.Work(place)
  place.why = why
  if place.byHand then shot = nil end   -- one you saved yourself stays as you saved it
  if shot and not Same(shot, place.shot) then
    local first = place.shot == nil
    place.shot = shot
    place.learned = #place.visits
    if FT.S().autoChat then
      FT.Print(("%s one-shot for %s: %s. It goes on when your FPS dips there; /ft places to see them all.")
        :format(first and "Learned a" or "Updated the", zone, P.Describe(shot)))
    end
  elseif not place.byHand and place.shot and why == "FPS holds up here" then
    place.shot = nil   -- recent visits didn't need it any more
  end
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

---------------------------------------------------------------------------
-- Using it
---------------------------------------------------------------------------
function P.Apply(zone, st)
  local place = DB()[zone]
  if not (place and place.shot) or place.off then return false end
  local d = FT.db.auto or { stack = {}, baseline = {} }
  FT.db.auto = d
  local n, names = 0, {}
  for cvar, val in pairs(place.shot) do
    if not FT.S().ladderOff[cvar] then
      local eff = FT.Effective(cvar)
      local cur = FT.GetNum(eff)
      local want = math.max(val, FT.Auto.Floor(cvar))
      if cur and cur > want + 1e-6 and not FT.Locked(eff) and FT.Set(eff, want, "one-shot") then
        local got = FT.GetNum(eff)
        if got and math.abs(got - cur) > 1e-6 then
          if d.baseline[eff] == nil then d.baseline[eff] = FT.FmtValue(cur) end
          table.insert(d.stack, { cvar = eff, from = FT.FmtValue(cur), to = FT.Get(eff), place = zone })
          P.NoteLowered(eff, got)
          n = n + 1
          names[#names + 1] = Label(cvar)
        end
      end
    end
  end
  place.used = (place.used or 0) + 1
  if n > 0 and FT.S().autoChat then
    FT.Print(("%s: FPS %d, used its one-shot (%s)."):format(zone, st and st.avg + 0.5 or 0, table.concat(names, ", ")))
  end
  return n > 0
end

-- your settings back from a place's one-shot, unless something changed them since
function P.TakeBack(zone)
  local d = FT.db.auto
  if not d then return 0 end
  local n = 0
  for i = #d.stack, 1, -1 do
    local e = d.stack[i]
    if e.place == zone then
      if FT.Get(e.cvar) == e.to then
        FT.Set(e.cvar, e.from, "one-shot"); n = n + 1
        table.remove(d.stack, i)
      else
        e.place = nil   -- changed since (auto lowered it more): auto gives it back step by step
      end
    end
  end
  if #d.stack == 0 then d.baseline = {} end
  return n
end

-- once a second from the auto tuner, before it decides anything.
-- Returns true when the one-shot went on (auto then waits as after any change).
function P.Tick(s, st)
  if not visit then return false end
  -- each second is tallied one second late: by then the monitor knows whether it
  -- was the first second of WoW sitting in the background
  local p = visit.pend
  visit.pend = s
  if p and not p.skip and not p.bg then
    visit.sum = visit.sum + (p.fps or 0); visit.n = visit.n + 1
    if not visit.low or p.fps < visit.low then visit.low = p.fps end
  end
  if s.bg then
    -- in the background: none of it counts, and the "just arrived" clock waits
    if visit.ready then visit.ready = visit.ready + 1 end
    return false
  end
  if not s.skip then visit.ready = visit.ready or s.t end
  if visit.shot ~= nil or not visit.ready then return false end
  local age = s.t - visit.ready
  if age < P.WAIT then return false end
  if age > P.WINDOW then visit.shot = false; return false end
  if s.combat and not FT.S().autoInCombat then return false end
  local q = FT.Monitor.Stats(3)
  if not q or q.n < 3 then return false end
  if q.avg < FT.S().targetFPS * (1 - FT.S().autoMargin / 100) then
    visit.shot = P.Apply(visit.zone, q) or false
    return visit.shot
  end
  return false
end

function P.OnZone()
  if not FT.db then return end
  local z = P.Zone()
  if visit and visit.zone == z then return end
  P.Start(z)
end

-- auto turned on or off
function P.OnAuto(on)
  if on then P.OnZone() else P.Finish() end
end

---------------------------------------------------------------------------
-- For the Places tab and /ft places
---------------------------------------------------------------------------
function P.List()
  local out = {}
  for zone, place in pairs(DB()) do
    local n, secs = #(place.visits or {}), 0
    for _, vv in ipairs(place.visits or {}) do secs = secs + (vv.secs or 0) end
    out[#out + 1] = { zone = zone, place = place, visits = n, secs = secs }
  end
  table.sort(out, function(a, b)
    if (a.place.shot ~= nil) ~= (b.place.shot ~= nil) then return a.place.shot ~= nil end
    if a.visits ~= b.visits then return a.visits > b.visits end
    return a.zone < b.zone
  end)
  return out
end

function P.Forget(zone)
  if visit and visit.zone == zone then visit.lowered = {} end
  Suite:AllowShrink("MilkSuite_FrameTuneDB")   -- you asked: the data guard lets this go
  DB()[zone] = nil
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

function P.SetUse(zone, on)
  local place = DB()[zone]
  if place then place.off = (not on) or nil end
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

-- "Save what I have now": the settings auto has lowered right now become this place's one-shot
function P.SaveNow(zone)
  zone = zone or P.Zone()
  local d = FT.db.auto
  local shot, any = {}, false
  for _, e in ipairs(d and d.stack or {}) do
    local base = e.cvar:gsub("^raidG", "g")
    local v = tonumber(FT.Get(e.cvar))
    if v and (shot[base] == nil or v < shot[base]) then shot[base] = v; any = true end
  end
  if not any then FT.Print("auto hasn't lowered anything right now, so there's nothing to save for " .. zone .. ".") return false end
  local place = P.Place(zone)
  place.shot, place.byHand, place.off = shot, true, nil
  FT.Print(("saved a one-shot for %s: %s."):format(zone, P.Describe(shot)))
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
  return true
end

function P.PrintAll()
  local list = P.List()
  if #list == 0 then FT.Print("no places logged yet. Turn on auto tuning and play: each place you visit is logged.") return end
  FT.Print("places logged while auto tuning was on:")
  for _, e in ipairs(list) do
    local p = e.place
    local s = ("  %s: %d visit(s), %d min"):format(e.zone, e.visits, math.floor(e.secs / 60 + 0.5))
    if p.shot then s = s .. (p.off and " - one-shot OFF: " or " - one-shot: ") .. P.Describe(p.shot)
    elseif p.why then s = s .. " - " .. p.why end
    FT.Print(s)
  end
end
