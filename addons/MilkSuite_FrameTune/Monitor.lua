-- FrameTune: performance monitor
-- Measures every frame, and once a second stores a sample:
--   fps, worst frame time, home/world latency, Lua memory and what you were
--   doing (combat, raid, city, how many nameplates were on screen).
-- Keeps the last 10 minutes in memory (nothing is saved to disk).

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local FT = Suite:Module("frametune")
local M = {}
FT.Monitor = M

local KEEP = 600
M.samples = {}        -- ring buffer, newest last
M.pauseUntil = 0      -- skip samples right after loading screens
M.ctx = {}

local frames, acc, worst = 0, 0, 0
local memTimer = 0

local function CountPlates()
  if C_NamePlate and C_NamePlate.GetNamePlates then
    local ok, t = pcall(C_NamePlate.GetNamePlates)
    if ok and type(t) == "table" then return #t end
  end
  return 0
end

function M.UpdateContext()
  local c = M.ctx
  local inInst, kind = IsInInstance()
  c.instance = inInst and kind or "none"
  c.raid = inInst and (kind == "raid" or kind == "pvp") or false
  c.combat = UnitAffectingCombat and UnitAffectingCombat("player") or false
  c.resting = IsResting and IsResting() or false
  c.group = (GetNumGroupMembers and GetNumGroupMembers()) or 0
  c.raidProfile = FT.RaidProfileActive()
end

function M.OnContext(event)
  if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    M.pauseUntil = GetTime() + 6
  end
  M.UpdateContext()
  if FT.UI and FT.UI.OnContext then FT.UI.OnContext() end
end

-- 2.5.4: WoW in the background. The game holds itself to the background frame
-- limit (Max background FPS, often 30) while another window is in front. Those
-- seconds look exactly like low FPS, so a second counts as "background" when the
-- background limit is on and under your target, FPS sits right at it, and frames
-- come evenly (a capped game paces them). Two such seconds in a row, and those two
-- are marked too; the first second that isn't ends it.
M.bgRun = 0
function M.LooksBackground(fps, worstMs)
  if not FT.db or FT.S().pauseInBackground == false then return false end
  if FT.Get("useMaxFPSBk") ~= "1" then return false end
  local bk = FT.GetNum("maxFPSBk")
  if not bk or bk <= 0 or bk >= FT.S().targetFPS * 0.95 then return false end
  if fps < bk - 1.5 or fps > bk + 1.0 then return false end
  return worstMs <= (1000 / bk) * 1.6
end

local function PushSample()
  local now = GetTime()
  local fps = frames / acc
  local _, _, home, world = GetNetStats()
  if FT.ctxDirty then M.UpdateContext() end
  local s = {
    t = now, fps = fps, worst = worst * 1000,
    home = home or 0, world = world or 0,
    mem = M.mem or 0,
    plates = CountPlates(),
    combat = M.ctx.combat, raid = M.ctx.raid, resting = M.ctx.resting,
    skip = now < M.pauseUntil,
  }
  if M.LooksBackground(fps, s.worst) then
    M.bgRun = M.bgRun + 1
    if M.bgRun >= 2 then
      s.bg = true
      local prev = M.samples[#M.samples]
      if prev and M.bgRun == 2 then prev.bg = true end
    end
  else
    M.bgRun = 0
  end
  M.background = s.bg or false
  local list = M.samples
  list[#list + 1] = s
  if #list > KEEP then table.remove(list, 1) end
  M.last = s
  if FT.Headroom then FT.Headroom.OnSample(s) end
  if FT.Quality then FT.Quality.Tick(s) end
  if FT.Auto then FT.Auto.Tick(s) end
  if FT.UI and FT.UI.OnSample then FT.UI.OnSample(s) end
end

function M.Start()
  if M.frame then return end
  M.UpdateContext()
  M.mem = collectgarbage("count") / 1024
  local f = CreateFrame("Frame")
  f:SetScript("OnUpdate", function(_, dt)
    frames = frames + 1
    acc = acc + dt
    if dt > worst then worst = dt end
    memTimer = memTimer + dt
    if memTimer > 5 then
      memTimer = 0
      M.mem = collectgarbage("count") / 1024
      M.UpdateContext()
    end
    if acc >= 1 then
      PushSample()
      frames, acc, worst = 0, 0, 0
    end
  end)
  M.frame = f
end

-- MilkSuite: the part was turned off on the General tab
function M.Stop()
  if not M.frame then return end
  M.frame:SetScript("OnUpdate", nil)
  M.frame = nil
  M.last = nil
  frames, acc, worst = 0, 0, 0
end

local function Percentile(sorted, p)
  if #sorted == 0 then return 0 end
  local i = math.max(1, math.min(#sorted, math.floor(#sorted * p + 0.5)))
  return sorted[i]
end

-- Stats for the last `secs` seconds (samples during loading screens skipped).
-- filter(s) can narrow the samples further, for example to combat only.
function M.Stats(secs, filter)
  local list = M.samples
  local now = GetTime()
  local fpsList, sum, n = {}, 0, 0
  local hSum, wSum, stutters, plates, combatN, raidN, worstMs = 0, 0, 0, 0, 0, 0, 0
  for i = #list, 1, -1 do
    local s = list[i]
    if now - s.t > secs then break end
    if not s.skip and not s.bg and (not filter or filter(s)) then
      n = n + 1
      sum = sum + s.fps
      fpsList[#fpsList + 1] = s.fps
      hSum = hSum + s.home
      wSum = wSum + s.world
      plates = plates + s.plates
      if s.combat then combatN = combatN + 1 end
      if s.raid then raidN = raidN + 1 end
      -- a stutter: one frame took 2.5x as long as that second's average and over 50 ms
      if s.fps > 0 and s.worst > math.max(50, 2500 / s.fps) then stutters = stutters + 1 end
      if s.worst > worstMs then worstMs = s.worst end
    end
  end
  if n == 0 then return nil end
  table.sort(fpsList)
  return {
    n = n,
    avg = sum / n,
    low = Percentile(fpsList, 0.05),   -- the slowest 5% of seconds
    min = fpsList[1],
    max = fpsList[#fpsList],
    home = hSum / n,
    world = wSum / n,
    stutters = stutters,
    worstMs = worstMs,
    plates = plates / n,
    combatShare = combatN / n,
    raidShare = raidN / n,
  }
end

-- Addon memory scan (on demand only: it is slow with many addons)
function M.ScanAddons()
  if UpdateAddOnMemoryUsage then UpdateAddOnMemoryUsage() end
  local getNum = (C_AddOns and C_AddOns.GetNumAddOns) or GetNumAddOns
  local getInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
  local getMem = GetAddOnMemoryUsage or (C_AddOns and C_AddOns.GetAddOnMemoryUsage)
  local out = {}
  if not (getNum and getInfo and getMem) then return out end
  for i = 1, getNum() do
    local name, title = getInfo(i)
    local ok, kb = pcall(getMem, i)
    if ok and kb and kb > 0 then
      out[#out + 1] = { name = name, title = title or name, kb = kb }
    end
  end
  table.sort(out, function(a, b) return a.kb > b.kb end)
  M.mem = collectgarbage("count") / 1024
  return out
end
