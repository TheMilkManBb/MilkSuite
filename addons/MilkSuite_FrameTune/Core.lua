-- FrameTune: core (saved settings, safe CVar access, snapshots, events, slash)

-- MilkSuite: this is the FrameTune part. Its settings are kept by the core
-- addon in MilkSuite_FrameTuneDB (the old addon used FrameTuneDB).
local ADDON_NAME = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local FT = Suite:Module("frametune", {
  title = "FrameTune",
  icon  = "Interface\\Icons\\INV_Gizmo_02",
})
FT.VERSION = "1.2.0"

local DEFAULTS = {
  -- overlay
  enabled = true,            -- MilkSuite: the part's on/off switch (General tab)
  hud = true, hudLocked = false, hudGraph = true, hudScale = 1,
  minimap = false, minimapAngle = 200,  -- MilkSuite has its own button; General tab turns part buttons on
  -- monitor / advisor
  targetFPS = 60,
  linkCap = true,            -- keep the game's frame cap matched to the target
  refreshHz = 0,             -- your monitor's refresh rate (0 = use what the game reports)
  qualityCap = 60,           -- the cap picked for Max quality
  hideUnavailable = false,
  -- auto tuner
  auto = false,
  autoInCombat = false,
  autoChat = true,
  autoRestoreOnLogin = true,  -- start each session from your own settings
  autoRaise = true,           -- give settings back when there is headroom
  autoDownHold = 8,           -- seconds under target before lowering
  autoUpHold = 45,            -- seconds well above target before raising
  autoMargin = 10,            -- percent under target that counts as "too low"
  autoHeadroom = 30,          -- percent over target that counts as "headroom"
  ladderOff = {},             -- [cvar] = true to keep auto away from it
  floors = {},                -- [cvar] = lowest value auto may use
  placeShots = true,          -- 2.5.4: log busy places and use their one-shots
  pauseInBackground = true,   -- 2.5.4: hold still while WoW sits at the background frame limit
}
FT.DEFAULTS = DEFAULTS

local function Copy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = Copy(v) end
  return c
end
FT.Copy = Copy

function FT.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff59ccffFrameTune|r: " .. tostring(msg))
end

---------------------------------------------------------------------------
-- CVar access. Every call is guarded: a CVar the client lacks returns nil
-- and setting it does nothing, so one missing name never breaks the addon.
---------------------------------------------------------------------------
local C = C_CVar

function FT.Exists(name)
  if C and C.GetCVarInfo then
    return C.GetCVarInfo(name) ~= nil
  end
  local ok, v = pcall(GetCVar, name)
  return ok and v ~= nil
end

function FT.Locked(name)
  if C and C.GetCVarInfo then
    local _, _, _, _, locked, _, readOnly = C.GetCVarInfo(name)
    return (locked or readOnly) and true or false
  end
  return false
end

function FT.Get(name)
  local ok, v
  if C and C.GetCVar then ok, v = pcall(C.GetCVar, name) else ok, v = pcall(GetCVar, name) end
  if ok then return v end
end

function FT.GetNum(name)
  return tonumber(FT.Get(name))
end

function FT.Default(name)
  local ok, v
  if C and C.GetCVarDefault then ok, v = pcall(C.GetCVarDefault, name)
  elseif GetCVarDefault then ok, v = pcall(GetCVarDefault, name) end
  if ok then return v end
end

local function Fmt(v)
  if type(v) == "number" then
    if v == math.floor(v) then return tostring(v) end
    return (string.format("%.3f", v):gsub("0+$", ""):gsub("%.$", ""))
  end
  return tostring(v)
end
FT.FmtValue = Fmt

-- Returns true when the client accepted the change. `why` is stored with the
-- change so the History list can say who did it ("you", "auto", "advice").
FT.history = {}
function FT.Set(name, value, why)
  if not FT.Exists(name) then return false end
  if FT.Locked(name) then return false end
  local before = FT.Get(name)
  local s = Fmt(value)
  if before == s then return true end
  local ok
  if C and C.SetCVar then ok = pcall(C.SetCVar, name, s) else ok = pcall(SetCVar, name, s) end
  if not ok then return false end
  local after = FT.Get(name)
  table.insert(FT.history, 1, { t = time(), cvar = name, from = before, to = after, why = why or "you" })
  while #FT.history > 200 do table.remove(FT.history) end
  if FT.CapChanged then FT.CapChanged(name) end
  if FT.OnCVarChanged then FT.OnCVarChanged(name) end
  return true
end

---------------------------------------------------------------------------
-- FPS colour: how close you are to your target. 97% or more is green (a 120
-- cap measures 118-119), then a smooth fade through yellow to red at 60%.
---------------------------------------------------------------------------
local GREEN, YELLOW, RED = { 0.35, 0.9, 0.4 }, { 1, 0.8, 0.2 }, { 1, 0.3, 0.3 }
local function Mix(a, b, f) return a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f end
function FT.FpsColor(fps, target)
  local r = (fps or 0) / math.max(1, target or 60)
  if r >= 0.97 then return GREEN[1], GREEN[2], GREEN[3] end
  if r >= 0.8 then return Mix(YELLOW, GREEN, (r - 0.8) / 0.17) end
  if r >= 0.6 then return Mix(RED, YELLOW, (r - 0.6) / 0.2) end
  return RED[1], RED[2], RED[3]
end
function FT.Pct(fps, target) return math.floor((fps or 0) / math.max(1, target or 60) * 100 + 0.5) end

---------------------------------------------------------------------------
-- Monitor refresh rate: what you typed on the Headroom tab wins; otherwise
-- whatever the game reports (not every client does). Returns hz, source.
---------------------------------------------------------------------------
function FT.DetectHz()
  local v = tonumber(FT.Get("gxRefresh"))
  if v and v >= 30 and v <= 1000 then return math.floor(v + 0.5), "the game's refresh setting" end
  if GetRefreshRates then
    local ok, a, b, c, d, e = pcall(GetRefreshRates)
    if ok then
      local best = 0
      local list = type(a) == "table" and a or { a, b, c, d, e }
      for _, x in pairs(list) do x = tonumber(x) if x and x > best and x <= 1000 then best = x end end
      if best >= 30 then return math.floor(best + 0.5), "the rates your display offers" end
    end
  end
end
function FT.RefreshHz()
  local mine = tonumber(FT.S().refreshHz) or 0
  if mine >= 30 then return math.floor(mine), "you" end
  return FT.DetectHz()
end

---------------------------------------------------------------------------
-- Target and the game's frame cap, kept matched (setting "linkCap").
---------------------------------------------------------------------------
-- quiet: no chat line. force: set the cap even if linking is off.
function FT.SetTarget(v, quiet, force)
  v = math.max(15, math.min(500, math.floor(tonumber(v) or 60)))
  FT.S().targetFPS = v
  if (FT.S().linkCap or force) and FT.Exists("maxFPS") then
    FT.linking = true
    FT.Set("useMaxFPS", 1, "target")
    FT.Set("maxFPS", v, "target")
    FT.linking = false
    local got = FT.GetNum("maxFPS")
    if got and math.abs(got - v) >= 1 then
      FT.S().targetFPS = math.floor(got + 0.5)
      if not quiet then FT.Print(("the game only allows a frame cap of %d, so your target is %d too."):format(got, got)) end
    end
  end
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
  return FT.S().targetFPS
end

-- The cap changed somewhere else (the game's own options, the Graphics tab):
-- the target follows it.
function FT.CapChanged(name)
  if FT.linking or not FT.db or not FT.S().linkCap then return end
  if name ~= "maxFPS" and name ~= "useMaxFPS" then return end
  if FT.Quality and FT.Quality.Active() then return end
  if FT.Get("useMaxFPS") == "1" then
    local cap = FT.GetNum("maxFPS")
    if cap and cap >= 15 then FT.S().targetFPS = math.floor(cap + 0.5) end
  end
end
function FT.SyncFromCap() FT.CapChanged("maxFPS") end

function FT.SetLinkCap(on)
  FT.S().linkCap = on and true or false
  if on then
    if FT.Get("useMaxFPS") == "1" then FT.SyncFromCap() else FT.SetTarget(FT.S().targetFPS, true) end
  end
  if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

-- The setting that is in effect right now: in a raid or battleground with the
-- raid profile on, the game uses raidGraphics* instead of graphics*.
function FT.RaidProfileActive()
  if FT.Get("RAIDsettingsEnabled") ~= "1" then return false end
  local inInst, kind = IsInInstance()
  return inInst and (kind == "raid" or kind == "pvp") or false
end

function FT.Effective(name)
  local it = FT.ITEMS[name]
  if it and it.raid and FT.RaidProfileActive() and FT.Exists(it.raid) then return it.raid end
  return name
end

---------------------------------------------------------------------------
-- Snapshots (your own settings, profiles)
---------------------------------------------------------------------------
function FT.Snapshot()
  local snap = {}
  for name in pairs(FT.ITEMS) do
    if FT.Exists(name) then snap[name] = FT.Get(name) end
  end
  return snap
end

function FT.ApplySnapshot(snap, why)
  local n = 0
  -- presets first, so they don't overwrite the detail settings afterwards
  for _, pass in ipairs({ true, false }) do
    for name, v in pairs(snap) do
      local it = FT.ITEMS[name]
      if (it and it.preset and true or false) == pass then
        if FT.Get(name) ~= Fmt(v) and FT.Set(name, v, why) then n = n + 1 end
      end
    end
  end
  return n
end

---------------------------------------------------------------------------
-- Saved variables and events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
FT.events = ev
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("CVAR_UPDATE")

ev:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
    if type(MilkSuite_FrameTuneDB) ~= "table" then MilkSuite_FrameTuneDB = {} end
    FT.InitDB()
    local n = 0 for _ in pairs(FT.db.profiles) do n = n + 1 end
    Suite:Log("FrameTune", ("loaded, %d profile(s), %d change(s) in history"):format(n, #FT.history))
  elseif event == "PLAYER_LOGIN" then
    FT.loggedIn = true
    if FT.Headroom then Suite:SafeCall("FrameTune", FT.Headroom.OnLogin) end
    if FT.Quality then Suite:SafeCall("FrameTune", FT.Quality.OnLogin) end
    FT.SyncFromCap()
    if FT.Auto then Suite:SafeCall("FrameTune", FT.Auto.OnLogin) end
    if FT.Places then Suite:SafeCall("FrameTune", FT.Places.OnZone) end
    if FT.IsEnabled() and FT.Monitor then FT.Monitor.Start() end
    if FT.UI then Suite:SafeCall("FrameTune", FT.UI.OnLogin) end
  elseif event == "PLAYER_LOGOUT" then
    if FT.Headroom and FT.Headroom.Running() then FT.Headroom.Abort("logout") end
    if FT.Places then FT.Places.Finish() end
    if FT.Auto then FT.Auto.OnLogout() end
  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED"
      or event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    if FT.Monitor then FT.Monitor.OnContext(event) end
    if (event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA") and FT.Places and FT.loggedIn then
      Suite:SafeCall("FrameTune", FT.Places.OnZone)
    end
  elseif event == "CVAR_UPDATE" then
    if FT.CapChanged then FT.CapChanged(arg1) end
    if FT.OnCVarChanged then FT.OnCVarChanged(arg1) end
  end
end)

function FT.S() return FT.db.settings end

-- Fills in defaults. The tables are changed in place (never replaced), so the
-- MilkSuite data guard and the import from the old addon both keep working.
function FT.InitDB()
  local db = MilkSuite_FrameTuneDB
  db.settings = db.settings or {}
  for k, v in pairs(DEFAULTS) do
    if db.settings[k] == nil then db.settings[k] = Copy(v) end
  end
  db.profiles = db.profiles or {}
  db.history = db.history or {}
  FT.history = db.history
  FT.db = db
end

---------------------------------------------------------------------------
-- MilkSuite hooks
---------------------------------------------------------------------------
-- Settings copied from the old FrameTune addon land in the same table after
-- we started.
function FT.AfterImport()
  local db = MilkSuite_FrameTuneDB
  if type(db) == "table" and type(db.settings) == "table" then
    db.settings.minimap = false   -- the MilkSuite button replaces it (General tab)
    db.settings.pos = nil
  end
  FT.InitDB()
  if FT.Auto then FT.Auto.state = FT.S().auto and "watching" or "off" end
  if FT.UI and FT.UI.AfterImport then FT.UI.AfterImport() end
end

function FT.IsEnabled() return not FT.db or FT.db.settings.enabled ~= false end

-- Off: auto tuning gives your own settings back, the overlay and the
-- monitor stop. Nothing else changes; your saved profiles stay.
function FT.SetEnabled(v)
  if not FT.db then return end
  v = v and true or false
  if FT.S().enabled == v then return end
  FT.S().enabled = v
  if v then
    if FT.loggedIn and FT.Monitor then FT.Monitor.Start() end
    if FT.Auto then FT.Auto.state = FT.S().auto and "watching" or "off" end
  else
    if FT.Auto and FT.Auto.Changed() > 0 then FT.Auto.Restore(false) end
    if FT.Auto then FT.Auto.state = "off" end
    if FT.Headroom and FT.Headroom.Running() then FT.Headroom.Abort("FrameTune turned off") end
    if FT.Monitor then FT.Monitor.Stop() end
  end
  if FT.UI then FT.UI.UpdateHUD(); FT.UI.UpdateMinimap() end
  Suite:Log("FrameTune", v and "turned on" or "turned off")
  Suite:RefreshWindow()
end

function FT.GetStatusLines()
  if not FT.db then return { "Starts when you log in" } end
  if not FT.IsEnabled() then return { "Off" } end
  local s = FT.Monitor and FT.Monitor.last
  local auto = FT.Auto and (FT.Auto.STATE_TEXT[FT.Auto.state] or FT.Auto.state) or ""
  auto = auto:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  return {
    (s and ("%d fps   %d ms world"):format(s.fps + 0.5, s.world) or "Measuring...") .. "   Auto: " .. auto,
    ("Target %d FPS   Overlay %s"):format(FT.S().targetFPS, FT.S().hud and "on" or "off"),
  }
end

-- General tab: "each part's own minimap button"
function FT.SetMinimapShown(show)
  if not FT.db then return end
  FT.S().minimap = show and true or false
  if FT.UI then FT.UI.UpdateMinimap() end
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_MILKSUITE_FRAMETUNE1 = "/frametune"
SLASH_MILKSUITE_FRAMETUNE2 = "/ft"
SLASH_MILKSUITE_FRAMETUNE3 = "/tune"
SlashCmdList.MILKSUITE_FRAMETUNE = function(msg)
  if not FT.db then FT.Print("still loading, try again in a moment."); return end
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, rest = msg:match("^(%S*)%s*(.*)$")
  if cmd == "" then FT.UI.Toggle()
  elseif cmd == "hud" then
    FT.S().hud = not FT.S().hud; FT.UI.UpdateHUD(); Suite:RefreshWindow()
    FT.Print("overlay " .. (FT.S().hud and "shown" or "hidden"))
  elseif cmd == "auto" then
    local on
    if rest == "on" then on = true elseif rest == "off" then on = false else on = not FT.S().auto end
    FT.Auto.SetEnabled(on)
  elseif cmd == "target" and tonumber(rest) then
    FT.SetTarget(tonumber(rest))
    FT.Print("target FPS set to " .. FT.S().targetFPS .. (FT.S().linkCap and " (frame cap too)" or ""))
  elseif cmd == "hz" and tonumber(rest) then
    FT.S().refreshHz = math.max(0, math.min(1000, math.floor(tonumber(rest))))
    local hz, src = FT.RefreshHz()
    FT.Print(hz and ("monitor refresh rate: " .. hz .. " Hz (from " .. src .. ")") or "refresh rate cleared")
  elseif cmd == "headroom" then
    local ok, why = FT.Headroom.Start()
    if not ok then FT.Print("can't run the headroom test: " .. tostring(why)) end
  elseif cmd == "places" then
    FT.Places.PrintAll()
  elseif cmd == "saveplace" then
    FT.Places.SaveNow()
  elseif cmd == "restore" then
    FT.Auto.Restore(true)
  elseif cmd == "advice" or cmd == "tips" then
    FT.UI.Toggle("advice")
  elseif cmd == "get" and rest ~= "" then
    local v = FT.Get(rest)
    FT.Print(rest .. " = " .. (v and v or "|cffff5555not in this build|r"))
  elseif cmd == "set" then
    local name, val = rest:match("^(%S+)%s+(%S+)$")
    if name and FT.Set(name, val, "you") then
      FT.Print(name .. " = " .. tostring(FT.Get(name)))
    else
      FT.Print("usage: /ft set <cvar> <value> (CVar must exist and not be locked)")
    end
  elseif cmd == "minimap" then
    FT.S().minimap = not FT.S().minimap; FT.UI.UpdateMinimap()
  else
    FT.Print("/ft  open the FrameTune tab (/milk)   |  /ft hud  overlay on/off   |  /ft auto [on|off]")
    FT.Print("/ft target <fps>   |  /ft restore  undo auto changes   |  /ft advice")
    FT.Print("/ft places  busy places and their one-shots   |  /ft saveplace  save what auto lowered here")
    FT.Print("/ft headroom  run the headroom test   |  /ft hz <rate>  your monitor's refresh rate")
    FT.Print("/ft get <cvar>   |  /ft set <cvar> <value>   |  /ft minimap")
  end
end
