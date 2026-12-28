-- FrameTune: headroom
--
-- With a frame cap on, FPS sits at the cap, so it can't show how much faster
-- the game could go. The headroom test lifts the cap for a few seconds,
-- measures, and puts the cap back. From the results FrameTune suggests:
--   * More frames: a higher target/cap your PC can hold, graphics unchanged
--   * Max quality: a lower cap with graphics raised as high as still holds it
--
-- Safety: your cap is saved before the test and put back after it, also after
-- a /reload, crash or logout in the middle. Max quality saves your settings
-- first and one button puts every one of them back.

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local FT = Suite:Module("frametune")
local H = {}
FT.Headroom = H

H.WARMUP, H.MEASURE = 3, 12          -- seconds
H.STEPS = { 30, 45, 60, 75, 90, 100, 120, 144, 165, 180, 200, 240, 280, 300, 360, 400, 480, 500 }
H.PLACES = { open = "Open world", city = "City / inn", dungeon = "Dungeon", raid = "Raid / battleground" }
H.PLACE_ORDER = { "open", "city", "dungeon", "raid" }

local function DB()
  FT.db.headroom = FT.db.headroom or {}
  return FT.db.headroom
end

function H.PlaceKind()
  local c = FT.Monitor and FT.Monitor.ctx or {}
  if c.instance == "raid" or c.instance == "pvp" or c.instance == "arena" then return "raid" end
  if c.instance == "party" or c.instance == "scenario" then return "dungeon" end
  if c.resting then return "city" end
  return "open"
end

---------------------------------------------------------------------------
-- The test
---------------------------------------------------------------------------
local run          -- the test in progress: { start, fps = {}, worst = 0, kind }

function H.Running() return run ~= nil end

local function PutCapBack()
  local p = FT.db and FT.db.headroomPending
  if not p then return end
  FT.linking = true
  if p.maxFPS then FT.Set("maxFPS", p.maxFPS, "headroom test") end
  if p.useMaxFPS then FT.Set("useMaxFPS", p.useMaxFPS, "headroom test") end
  FT.linking = false
  FT.db.headroomPending = nil
end
H.PutCapBack = PutCapBack

function H.Start()
  if run then return false, "a test is already running" end
  if not FT.IsEnabled() or not FT.Monitor or not FT.Monitor.frame then return false, "FrameTune is turned off" end
  if InCombatLockdown and InCombatLockdown() or (FT.Monitor.ctx and FT.Monitor.ctx.combat) then
    return false, "not during combat"
  end
  if GetTime() < (FT.Monitor.pauseUntil or 0) then return false, "wait a few seconds after a loading screen" end
  if FT.Quality and FT.Quality.Active() and FT.Quality.Searching() then return false, "Max quality is still searching" end
  -- save the cap first (kept in saved data, so a reload or crash still puts it back)
  FT.db.headroomPending = { useMaxFPS = FT.Get("useMaxFPS"), maxFPS = FT.Get("maxFPS"), t = time() }
  FT.linking = true
  local ok = FT.Set("useMaxFPS", 0, "headroom test")
  FT.linking = false
  if not ok then PutCapBack(); return false, "this game client won't let addons lift the frame cap" end
  run = { start = GetTime(), fps = {}, worst = 0, kind = H.PlaceKind(), zone = GetZoneText and GetZoneText() or "" }
  Suite:Log("FrameTune", "headroom test started (" .. H.PLACES[run.kind] .. ")")
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
  return true
end

function H.Abort(why)
  if not run then PutCapBack(); return end
  run = nil
  PutCapBack()
  H.lastMessage = "|cffff7777Test stopped: " .. (why or "cancelled") .. ".|r Your frame cap is back."
  FT.Print("headroom test stopped (" .. (why or "cancelled") .. "), your frame cap is back")
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

-- Seconds left, or nil
function H.Left()
  if not run then return nil end
  return math.max(0, H.WARMUP + H.MEASURE - (GetTime() - run.start))
end

local function Finish()
  local r = run
  run = nil
  PutCapBack()
  table.sort(r.fps)
  local sum = 0
  for _, v in ipairs(r.fps) do sum = sum + v end
  local res = {
    t = time(), zone = r.zone,
    avg = math.floor(sum / #r.fps + 0.5),
    low = math.floor(r.fps[1] + 0.5),                       -- slowest second
    spike = r.worst > 0 and math.floor(1000 / r.worst + 0.5) or nil,   -- slowest single frame, as FPS
    vsync = FT.Get("vsync") == "1",
  }
  DB()[r.kind] = res
  local tgt = FT.S().targetFPS
  H.lastMessage = string.format("|cff55ff55Done.|r %s: about |cffffffff%d FPS|r uncapped (slowest second %d), %s your %d target.",
    H.PLACES[r.kind], res.avg, res.low,
    res.low >= tgt and string.format("|cff55ff55%d%% above|r", math.floor((res.low / tgt - 1) * 100 + 0.5))
      or string.format("|cffffaa00%d%% under|r", math.floor((1 - res.low / tgt) * 100 + 0.5)), tgt)
  if res.vsync then
    H.lastMessage = H.lastMessage .. " |cffffaa00Vertical sync is on, so this can't go above your refresh rate.|r"
  end
  FT.Print((H.lastMessage:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
  Suite:Log("FrameTune", ("headroom test: %s avg %d, slowest second %d, target %d"):format(r.kind, res.avg, res.low, tgt))
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

-- Once a second from the monitor
function H.OnSample(s)
  if not run then return end
  if s.skip then H.Abort("loading screen"); return end
  if s.bg then H.Abort("WoW went to the background"); return end
  if s.combat then H.Abort("combat started"); return end
  local age = s.t - run.start
  if age > H.WARMUP then
    run.fps[#run.fps + 1] = s.fps
    if s.worst > run.worst then run.worst = s.worst end
  end
  if age >= H.WARMUP + H.MEASURE and #run.fps >= math.floor(H.MEASURE * 0.75) then Finish() end
end

-- Login: a test cut short by a /reload, crash or logout puts the cap back.
function H.OnLogin()
  run = nil
  if FT.db.headroomPending then
    PutCapBack()
    Suite:Log("FrameTune", "a headroom test was cut short; frame cap put back")
  end
end

---------------------------------------------------------------------------
-- Suggestions
---------------------------------------------------------------------------
function H.Results() return DB() end

-- The result to plan with: the slowest place measured (so the suggestion holds
-- everywhere you've tested), plus which place that was.
function H.Basis()
  local best, kind
  for _, k in ipairs(H.PLACE_ORDER) do
    local r = DB()[k]
    if r and r.low and (not best or r.low < best.low) then best, kind = r, k end
  end
  return best, kind
end

local function Snap(v, maxV)
  local pick
  for _, s in ipairs(H.STEPS) do
    if s <= v and (not maxV or s <= maxV) then pick = s end
  end
  return pick
end
H.Snap = Snap

-- More frames: the highest common step you hold with 10% to spare, up to your
-- monitor's refresh rate. Returns fps, reason.
function H.SuggestFrames()
  local b, kind = H.Basis()
  if not b then return nil, "Run the headroom test first." end
  local hz = FT.RefreshHz()
  local s = Snap(b.low * 0.9, hz)
  local tgt = FT.S().targetFPS
  if not s or s <= tgt then
    return nil, string.format("Your %d target already uses what you have (slowest measured: %d FPS in %s).",
      tgt, b.low, H.PLACES[kind]:lower())
  end
  local why = string.format("You held %d FPS or more %s.", b.low,
    kind == "open" and "in the open world" or ("in " .. H.PLACES[kind]:lower()))
  if hz and s >= hz then why = why .. " That's your monitor's full " .. hz .. " Hz." end
  return s, why
end
