-- FrameTune: main window, overlay (HUD), minimap button

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local FT = Suite:Module("frametune")
local W = FT.W
local UI = {}
FT.UI = UI

-- MilkSuite: the size of the FrameTune tab in the /milk window (it was a 780 x 540 window)
local FW, FH = 732, 528
local function S() return FT.S() end

local function Color(fps, target) return FT.FpsColor(fps, target) end
local function MsColor(ms)
  if ms < 100 then return 0.35, 0.9, 0.4 end
  if ms < 200 then return 1, 0.8, 0.2 end
  return 1, 0.3, 0.3
end
local function Hex(r, g, b) return string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255) end

local function Tip(frame, text)
  frame:SetScript("OnEnter", function(self)
    local t = type(text) == "function" and text(self) or text
    if not t then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(t, 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

---------------------------------------------------------------------------
-- Bar graph of the last N seconds of FPS, with a target line
---------------------------------------------------------------------------
local function Graph(parent, bars)
  local g = CreateFrame("Frame", nil, parent)
  W.Fill(g, { 0.03, 0.03, 0.04, 1 })
  g.bars = {}
  for i = 1, bars do
    local t = g:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(0.35, 0.9, 0.4, 0.9)
    g.bars[i] = t
  end
  g.line = g:CreateTexture(nil, "OVERLAY")
  g.line:SetHeight(1)
  g.line:SetColorTexture(0.35, 0.8, 1, 0.8)
  g.top = W.Label(g, "", "GameFontDisableSmall")
  g.top:SetPoint("TOPLEFT", 3, -2)
  function g:Update()
    local list = FT.Monitor.samples
    local target = S().targetFPS
    local w, h = self:GetWidth(), self:GetHeight()
    if w < 10 then return end
    local peak = target * 1.5
    for i = math.max(1, #list - bars + 1), #list do
      if list[i].fps > peak then peak = list[i].fps end
    end
    peak = math.ceil(peak / 30) * 30
    local bw = w / bars
    for i = 1, bars do
      local s = list[#list - bars + i]
      local t = self.bars[i]
      if s then
        local bh = math.max(1, (s.fps / peak) * (h - 2))
        t:ClearAllPoints()
        t:SetPoint("BOTTOMLEFT", (i - 1) * bw, 0)
        t:SetSize(math.max(1, bw - 1), bh)
        local r, gg, b = Color(s.fps, target)
        if s.skip or s.bg then r, gg, b = 0.4, 0.4, 0.45 end
        t:SetColorTexture(r, gg, b, 0.85)
        t:Show()
      else
        t:Hide()
      end
    end
    self.line:ClearAllPoints()
    self.line:SetPoint("BOTTOMLEFT", 0, (target / peak) * (h - 2))
    self.line:SetPoint("BOTTOMRIGHT", 0, (target / peak) * (h - 2))
    self.top:SetText(peak .. " fps")
  end
  return g
end

---------------------------------------------------------------------------
-- Overlay
---------------------------------------------------------------------------
function UI.UpdateHUD()
  local s = S()
  if not s.hud or not FT.IsEnabled() then if UI.hud then UI.hud:Hide() end return end
  if not UI.hud then
    local h = CreateFrame("Button", "MilkSuite_FrameTuneHUD", UIParent)
    h:SetSize(150, 44)
    h:SetFrameStrata("MEDIUM")
    h:SetClampedToScreen(true)
    h:SetMovable(true)
    h:RegisterForDrag("LeftButton")
    h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    W.Fill(h, { 0, 0, 0, 0.55 })
    h:SetScript("OnDragStart", function(self) if not S().hudLocked then self:StartMoving() end end)
    h:SetScript("OnDragStop", function(self)
      self:StopMovingOrSizing()
      local p, _, rp, x, y = self:GetPoint()
      S().hudPos = { p, rp, x, y }
    end)
    h:SetScript("OnClick", function(_, btn)
      if btn == "RightButton" then S().hudGraph = not S().hudGraph; UI.UpdateHUD()
      else UI.Toggle() end
    end)
    Tip(h, function()
      local st = FT.Monitor.Stats(60)
      local t = "FrameTune\n"
      if st then
        t = t .. string.format("Last minute: avg %d, slowest %d, best %d FPS\nLatency: home %d ms, world %d ms\nAddon memory: %.1f MB\n",
          st.avg + 0.5, st.low + 0.5, st.max + 0.5, st.home, st.world, FT.Monitor.mem or 0)
      end
      t = t .. "Auto: " .. (FT.Auto.STATE_TEXT[FT.Auto.state] or FT.Auto.state)
      return t .. "\n|cff888888Click: open   Right-click: graph on/off   Drag: move|r"
    end)
    h.fps = W.Label(h, "", "GameFontNormalLarge")
    h.fps:SetPoint("TOPLEFT", 5, -4)
    h.ms = W.Label(h, "", "GameFontHighlightSmall")
    h.ms:SetPoint("TOPRIGHT", -5, -6)
    h.ms:SetJustifyH("RIGHT")
    h.auto = h:CreateTexture(nil, "OVERLAY")
    h.auto:SetSize(6, 6)
    h.auto:SetPoint("TOPRIGHT", -2, -2)
    h.graph = Graph(h, 60)
    h.graph:SetPoint("BOTTOMLEFT", 3, 3)
    h.graph:SetPoint("BOTTOMRIGHT", -3, 3)
    h.graph:SetHeight(16)
    h.graph.top:Hide()
    UI.hud = h
  end
  local h = UI.hud
  h:ClearAllPoints()
  if s.hudPos then h:SetPoint(s.hudPos[1], UIParent, s.hudPos[2], s.hudPos[3], s.hudPos[4])
  else h:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -180) end
  h:SetScale(s.hudScale or 1)
  h.graph:SetShown(s.hudGraph)
  h:SetHeight(s.hudGraph and 44 or 24)
  h:Show()
  UI.RefreshHUD()
end

function UI.RefreshHUD()
  local h = UI.hud
  if not h or not h:IsShown() then return end
  local s = FT.Monitor.last
  if not s then h.fps:SetText("-- fps"); return end
  local r, g, b = Color(s.fps, S().targetFPS)
  h.fps:SetText(string.format("%s%d|r |cff999999fps|r", Hex(r, g, b), s.fps + 0.5))
  local mr, mg, mb = MsColor(s.world)
  h.ms:SetText(string.format("%s%d|r / %d ms", Hex(mr, mg, mb), s.world, s.home))
  local st = FT.Auto.state
  h.auto:SetShown(S().auto)
  if st == "low" or st == "floor" then h.auto:SetColorTexture(1, 0.6, 0.1, 1)
  elseif st == "combat" then h.auto:SetColorTexture(1, 0.3, 0.3, 1)
  else h.auto:SetColorTexture(0.35, 0.8, 1, 1) end
  if S().hudGraph then h.graph:Update() end
end

---------------------------------------------------------------------------
-- Tab: Monitor
---------------------------------------------------------------------------
local function BuildMonitor(p)
  local tiles = {}
  local names = { "FPS now", "Avg (1 min)", "Slowest 5%", "World ms", "Home ms", "Hitches", "Addon memory" }
  local tw = (FW - 20 - 6 * 6) / 7
  for i, n in ipairs(names) do
    local t = W.Panel(p)
    t:SetSize(tw, 52)
    t:SetPoint("TOPLEFT", (i - 1) * (tw + 6), 0)
    t.cap = W.Label(t, n, "GameFontDisableSmall")
    t.cap:SetPoint("TOPLEFT", 6, -6)
    t.val = W.Label(t, "--", "GameFontHighlightLarge")
    t.val:SetPoint("BOTTOMLEFT", 6, 8)
    tiles[i] = t
  end
  local g = Graph(p, 180)
  g:SetPoint("TOPLEFT", 0, -60)
  g:SetPoint("TOPRIGHT", 0, -60)
  g:SetHeight(150)
  local cap = W.Label(p, "Last 3 minutes, one bar per second. Blue line = your target FPS. Grey = loading screen.", "GameFontDisableSmall")
  cap:SetPoint("TOPLEFT", g, "BOTTOMLEFT", 0, -4)

  local ctx = W.Label(p, "", "GameFontHighlightSmall")
  ctx:SetPoint("TOPLEFT", cap, "BOTTOMLEFT", 0, -10)
  ctx:SetWidth(FW - 30)

  local bottleneck = W.Label(p, "", "GameFontHighlightSmall")
  bottleneck:SetPoint("TOPLEFT", ctx, "BOTTOMLEFT", 0, -6)
  bottleneck:SetWidth(FW - 30)

  local addons = W.Panel(p, "Addon memory")
  addons:SetPoint("TOPLEFT", bottleneck, "BOTTOMLEFT", 0, -10)
  addons:SetPoint("BOTTOMRIGHT", 0, 0)
  local scan = W.Button(addons, "Scan addon memory", 140, 20)
  scan:SetPoint("TOPRIGHT", -6, -4)
  scan.tip = "Asks the game how much memory each addon is using. Can cause a short hitch with many addons."
  local lines = {}
  for i = 1, 10 do
    local l = W.Label(addons, "", "GameFontHighlightSmall")
    l:SetPoint("TOPLEFT", 10 + ((i - 1) >= 5 and 370 or 0), -26 - ((i - 1) % 5) * 15)
    l:SetWidth(360)
    lines[i] = l
  end
  lines[1]:SetText("|cff888888Press Scan to see which addons use the most memory.|r")
  scan:SetScript("OnClick", function()
    local list = FT.Monitor.ScanAddons()
    for i = 1, 10 do
      local a = list[i]
      lines[i]:SetText(a and string.format("%d. %s  |cff59ccff%.1f MB|r", i, a.title, a.kb / 1024) or "")
    end
    if #list == 0 then lines[1]:SetText("No addon memory info available.") end
  end)

  function p:Refresh()
    local s = FT.Monitor.last
    local st = FT.Monitor.Stats(60)
    local target = S().targetFPS
    local function set(i, text, r, gg, b)
      tiles[i].val:SetText(text)
      tiles[i].val:SetTextColor(r or 1, gg or 1, b or 1)
    end
    local function pct(v) return string.format("%d |cff999999%d%%|r", v + 0.5, FT.Pct(v, target)) end
    if s then set(1, pct(s.fps), Color(s.fps, target)) end
    if st then
      set(2, pct(st.avg), Color(st.avg, target))
      set(3, pct(st.low), Color(st.low, target))
      set(4, string.format("%d", st.world), MsColor(st.world))
      set(5, string.format("%d", st.home), MsColor(st.home))
      set(6, string.format("%d", st.stutters), st.stutters > 3 and 1 or 0.35, st.stutters > 3 and 0.6 or 0.9, 0.3)
    end
    set(7, string.format("%.0f MB", FT.Monitor.mem or 0))
    g:Update()
    local c = FT.Monitor.ctx
    local where = c.instance == "none" and (c.resting and "City / inn" or "Open world")
      or (c.instance == "raid" and "Raid") or (c.instance == "pvp" and "Battleground")
      or (c.instance == "party" and "Dungeon") or c.instance
    local plates = s and s.plates or 0
    ctx:SetText(string.format("Where: |cffffffff%s|r    Combat: %s    Group: %d    Nameplates on screen: %d    Graphics set in use: |cffffffff%s|r    Target: |cff59ccff%d FPS|r",
      where, c.combat and "|cffff7777yes|r" or "no", c.group or 0, plates,
      c.raidProfile and "Raid & BG" or "Normal", target))
    if st and st.n >= 15 then
      local busy = st.plates >= 15 or st.raidShare > 0.5 or c.resting
      local msg
      if st.world > 200 then
        msg = "|cffff7777Likely limit: your connection.|r High world latency feels like lag even at good FPS; graphics changes won't fix it."
      elseif st.avg >= target * 0.97 then
        msg = "|cff55ff55At or above your target.|r"
      elseif busy then
        msg = "|cffffaa00Likely limit: CPU.|r Lots of players, effects or objects around you. Spell density, particle density, shadows and view distance help most here; render scale helps little."
      else
        msg = "|cffffaa00Likely limit: graphics card.|r Render scale, ambient occlusion, shadows and liquid detail help most here."
      end
      bottleneck:SetText(msg)
    else
      bottleneck:SetText("|cff888888Collecting data...|r")
    end
  end
end

---------------------------------------------------------------------------
-- Tab: Advice
---------------------------------------------------------------------------
local SEV = { [0] = { 0.5, 0.5, 0.55 }, { 0.35, 0.8, 1 }, { 1, 0.75, 0.2 }, { 1, 0.35, 0.3 } }

local function BuildAdvice(p)
  local intro = W.Label(p, "Tips from the last 90 seconds of play. Nothing changes until you press Apply. Undo anything from the Profiles tab (History).", "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT", 0, 0)
  intro:SetWidth(FW - 260)
  local tgt = W.Slider(p, "Your target FPS", 20, 500, 5, 220,
    function() return S().targetFPS end,
    function(v) FT.SetTarget(v, true) end)
  tgt:SetPoint("TOPRIGHT", 0, 2)

  local refresh = W.Button(p, "Refresh tips", 100, 20, function() p:Refresh(true) end)
  refresh:SetPoint("TOPLEFT", 0, -22)
  local status = W.Label(p, "", "GameFontDisableSmall")
  status:SetPoint("LEFT", refresh, "RIGHT", 10, 0)

  local list = W.List(p, 62, function(parent)
    local r = CreateFrame("Frame", nil, parent)
    W.Fill(r, { 0.09, 0.09, 0.11, 1 })
    r.stripe = r:CreateTexture(nil, "ARTWORK")
    r.stripe:SetPoint("TOPLEFT"); r.stripe:SetPoint("BOTTOMLEFT", 0, 3)
    r.stripe:SetWidth(4)
    r.title = W.Label(r, "", "GameFontNormal")
    r.title:SetPoint("TOPLEFT", 12, -6)
    r.title:SetPoint("RIGHT", -110, 0)
    r.text = W.Label(r, "", "GameFontHighlightSmall")
    r.text:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -3)
    r.text:SetPoint("RIGHT", -110, 0)
    r.text:SetJustifyV("TOP")
    r.text:SetHeight(30)
    r.apply = W.Button(r, "Apply", 90, 22)
    r.apply:SetPoint("RIGHT", -10, 0)
    return r
  end, function(r, tip)
    local c = SEV[tip.sev] or SEV[1]
    r.stripe:SetColorTexture(c[1], c[2], c[3], 1)
    r.title:SetText(tip.title)
    r.title:SetTextColor(c[1], c[2], c[3])
    r.text:SetText(tip.text or "")
    r.apply:SetShown(tip.changes and #tip.changes > 0)
    r.apply:SetLabel(tip.applied and "Applied" or "Apply")
    r.apply:SetSelected(tip.applied)
    r.apply:SetScript("OnClick", function()
      if tip.applied then return end
      local n = FT.Advisor.Apply(tip)
      tip.applied = true
      r.apply:SetLabel("Applied"); r.apply:SetSelected(true)
      FT.Print(string.format("applied: %s (%d change%s)", tip.title, n, n == 1 and "" or "s"))
    end)
  end)
  list:SetPoint("TOPLEFT", 0, -50)
  list:SetPoint("BOTTOMRIGHT", 0, 0)

  local lastBuilt = 0
  function p:Refresh(force)
    -- rebuild at most every 15 s so the list doesn't jump while you read
    if not force and GetTime() - lastBuilt < 15 and list.items and #list.items > 0 then return end
    lastBuilt = GetTime()
    local tips, st = FT.Advisor.Build()
    list:SetItems(tips)
    status:SetText(st and string.format("Based on %d seconds: avg %d FPS, slowest %d, %d ms world", st.n, st.avg + 0.5, st.low + 0.5, st.world) or "")
  end
  p.OnShowTab = function() p:Refresh(true) end
end

---------------------------------------------------------------------------
-- Tab: Auto
---------------------------------------------------------------------------
local function BuildAuto(p)
  local left = W.Panel(p, "Auto tuning")
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT")
  left:SetWidth(300)
  local y = -24
  local controls = {}
  local function place(c, h) c:SetPoint("TOPLEFT", 10, y); y = y - (h or 24); controls[#controls + 1] = c; return c end

  place(W.Check(left, "Auto tune my graphics", function() return S().auto end,
    function(v) FT.Auto.SetEnabled(v) end,
    "Lowers one setting at a time when FPS stays under your target, and gives them back when there is room. Turning it off puts your own settings back."), 26)
  place(W.Slider(left, "Target FPS (and frame cap)", 20, 500, 5, 270, function() return S().targetFPS end,
    function(v) FT.SetTarget(v, true) end), 37)
  place(W.Slider(left, "Act when FPS is this far under target", 0, 40, 5, 270, function() return S().autoMargin end,
    function(v) S().autoMargin = v end, function(v) return v .. "%" end), 37)
  place(W.Slider(left, "...for this long", 3, 30, 1, 270, function() return S().autoDownHold end,
    function(v) S().autoDownHold = v end, function(v) return v .. " s" end), 37)
  place(W.Check(left, "Give settings back when there's headroom", function() return S().autoRaise end,
    function(v) S().autoRaise = v end))
  place(W.Slider(left, "Headroom = slowest moments this far over target", 10, 100, 5, 270, function() return S().autoHeadroom end,
    function(v) S().autoHeadroom = v end, function(v) return v .. "%" end), 37)
  place(W.Slider(left, "...for this long", 15, 300, 5, 270, function() return S().autoUpHold end,
    function(v) S().autoUpHold = v end, function(v) return v .. " s" end), 37)
  place(W.Check(left, "Allow changes during combat", function() return S().autoInCombat end,
    function(v) S().autoInCombat = v end, "Off by default: a graphics change can cause a short hitch, which you don't want mid-pull."))
  place(W.Check(left, "Tell me in chat when it changes something", function() return S().autoChat end,
    function(v) S().autoChat = v end))
  place(W.Check(left, "Start each session from my own settings", function() return S().autoRestoreOnLogin end,
    function(v) S().autoRestoreOnLogin = v end, "Puts back anything auto lowered when you log out, so your saved settings stay yours."))
  place(W.Check(left, "Pause while WoW is in the background", function() return S().pauseInBackground ~= false end,
    function(v) S().pauseInBackground = v end,
    "When you switch to another window, WoW drops to its background frame limit (Max background FPS on the Graphics tab). FrameTune spots FPS sitting right at that limit and changes nothing until you're back. If your FPS really does sit at that number while you play (vsync can do this), untick this."))

  local state = W.Label(left, "", "GameFontHighlightSmall")
  state:SetPoint("BOTTOMLEFT", 10, 34)
  state:SetWidth(280)
  local restore = W.Button(left, "Restore my settings now", 180, 22, function() FT.Auto.Restore(true) end)
  restore:SetPoint("BOTTOMLEFT", 10, 8)

  local right = W.Panel(p, "What auto may lower, in order, and how low")
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
  right:SetPoint("BOTTOMRIGHT")
  local hint = W.Label(right, "Untick anything you never want touched. The floor is the lowest it will go on its own.", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", 8, -22)
  local rows = {}
  for i, l in ipairs(FT.LADDER) do
    local it = FT.ITEMS[l.cvar] or { label = l.cvar }
    local r = CreateFrame("Frame", nil, right)
    r:SetHeight(30)
    r:SetPoint("TOPLEFT", 8, -40 - (i - 1) * 31)
    r:SetPoint("RIGHT", right, "RIGHT", -8, 0)
    W.Fill(r, i % 2 == 0 and { 0.12, 0.12, 0.15, 1 } or { 0.09, 0.09, 0.11, 1 })
    r.check = W.Check(r, i .. ". " .. it.label, function() return not S().ladderOff[l.cvar] end,
      function(v) S().ladderOff[l.cvar] = (not v) or nil end)
    r.check:SetPoint("LEFT", 6, 0)
    r.cur = W.Label(r, "", "GameFontDisableSmall")
    r.cur:SetPoint("LEFT", 200, 0)
    local step = l.stepBy or 1
    local function setFloor(d)
      local f = FT.Auto.Floor(l.cvar) + d * step
      f = math.max(it.min or 0, math.min(it.max or f, f))
      S().floors[l.cvar] = f
      p:Refresh()
    end
    r.plus = W.Button(r, "+", 20, 20, function() setFloor(1) end)
    r.plus:SetPoint("RIGHT", -6, 0)
    r.floor = W.Label(r, "", "GameFontHighlightSmall")
    r.floor:SetPoint("RIGHT", r.plus, "LEFT", -6, 0)
    r.floor:SetWidth(100)
    r.floor:SetJustifyH("CENTER")
    r.minus = W.Button(r, "-", 20, 20, function() setFloor(-1) end)
    r.minus:SetPoint("RIGHT", r.floor, "LEFT", -6, 0)
    r.l = l
    rows[i] = r
  end

  function p:Refresh()
    for _, c in ipairs(controls) do if c.Refresh then c:Refresh() end end
    local n = FT.Auto.Changed()
    state:SetText("Status: " .. (FT.Auto.STATE_TEXT[FT.Auto.state] or FT.Auto.state)
      .. "   |cff888888(" .. n .. " lowered)|r")
    for _, r in ipairs(rows) do
      local eff = FT.Effective(r.l.cvar)
      local have = FT.Exists(eff)
      local cur = FT.GetNum(eff)
      r.cur:SetText(have and ("now: " .. FT.Advisor.LevelName(r.l.cvar, cur or 0)) or "|cff666666not in this build|r")
      r.floor:SetText("floor: " .. FT.Advisor.LevelName(r.l.cvar, FT.Auto.Floor(r.l.cvar)))
      r.check:Refresh()
      r:SetAlpha(have and 1 or 0.45)
    end
  end
end

---------------------------------------------------------------------------
-- Tab: Busy places (2.5.4)
---------------------------------------------------------------------------
local function BuildPlaces(p)
  local Pl = FT.Places
  local top = W.Panel(p, "Busy places: learned while auto tuning is on")
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(112)
  local use = W.Check(top, "Log the places I visit and use their one-shot settings",
    function() return S().placeShots ~= false end,
    function(v) S().placeShots = v and true or false; Pl.OnAuto(v and S().auto) end,
    "Needs auto tuning on. Every place you visit is logged. After 3 visits, a place where auto had to lower settings gets a one-shot. Next time your FPS dips there, it all goes on at once, and goes back when you leave.")
  use:SetPoint("TOPLEFT", 10, -24)
  local about = W.Label(top, "After 3 visits to a place, if auto had to lower settings there at least half the time, FrameTune saves a one-shot: those settings at the level they usually needed. "
    .. "Next time, if your FPS dips a few seconds after you arrive, the whole one-shot goes on at once. When you leave, your settings come back. Floors and unticked settings on the Auto tab still apply.", "GameFontDisableSmall")
  about:SetPoint("TOPLEFT", 10, -46); about:SetPoint("RIGHT", top, "RIGHT", -10, 0)
  local here = W.Label(top, "", "GameFontHighlightSmall")
  here:SetPoint("BOTTOMLEFT", 10, 8)
  local saveNow = W.Button(top, "Save what auto has lowered now for this place", 290, 20, function() Pl.SaveNow() end)
  saveNow:SetPoint("BOTTOMRIGHT", -10, 6)
  saveNow.tip = "Makes the settings auto has lowered right now this place's one-shot. Learning won't change a one-shot you saved this way."

  local box = W.Panel(p, "Places")
  box:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8); box:SetPoint("BOTTOMRIGHT")
  local empty = W.Label(box, "Nothing logged yet. Turn on auto tuning (Auto tab) and play: each place you visit gets logged here.", "GameFontDisableSmall")
  empty:SetPoint("TOPLEFT", 10, -26)
  local list = W.List(box, 46, function(parent)
    local r = CreateFrame("Frame", nil, parent)
    r.bg = W.Fill(r, { 0.09, 0.09, 0.11, 1 })
    r.name = W.Label(r, "", "GameFontNormal"); r.name:SetPoint("TOPLEFT", 8, -6)
    r.info = W.Label(r, "", "GameFontDisableSmall"); r.info:SetPoint("LEFT", r.name, "RIGHT", 10, 0)
    r.shot = W.Label(r, "", "GameFontHighlightSmall"); r.shot:SetPoint("TOPLEFT", 8, -26); r.shot:SetPoint("RIGHT", r, "RIGHT", -170, 0)
    r.forget = W.Button(r, "Forget", 70, 20, function() if r.zone then Pl.Forget(r.zone) end end)
    r.forget:SetPoint("RIGHT", -6, 0)
    r.forget.tip = "Clears this place's log and its one-shot."
    r.use = W.Button(r, "", 80, 20, function() if r.zone then Pl.SetUse(r.zone, r.off) end end)
    r.use:SetPoint("RIGHT", r.forget, "LEFT", -6, 0)
    return r
  end, function(r, e, i)
    local pl = e.place
    r.zone, r.off = e.zone, pl.off
    r.bg:SetColorTexture(i % 2 == 0 and 0.12 or 0.09, i % 2 == 0 and 0.12 or 0.09, i % 2 == 0 and 0.15 or 0.11, 1)
    r.name:SetText(e.zone)
    r.info:SetText(("%d visit%s, %d min%s"):format(e.visits, e.visits == 1 and "" or "s", math.floor(e.secs / 60 + 0.5),
      (pl.used or 0) > 0 and (", one-shot used " .. pl.used .. "x") or ""))
    if pl.shot then
      r.shot:SetText((pl.off and "|cff888888one-shot (off): " or "|cff55ff55one-shot:|r ") .. Pl.Describe(pl.shot) .. (pl.byHand and "  |cff888888(saved by you)|r" or ""))
      r.use:Show(); r.use:SetLabel(pl.off and "Use it" or "Don't use")
    else
      r.shot:SetText("|cff888888" .. (pl.why or "learning") .. "|r")
      r.use:Hide()
    end
  end)
  list:SetPoint("TOPLEFT", 8, -22); list:SetPoint("BOTTOMRIGHT", -8, 8)

  function p:Refresh()
    use:Refresh()
    local items = Pl.List()
    empty:SetShown(#items == 0)
    list:SetItems(items)
    local v = Pl.visit
    if not S().auto then here:SetText("|cffff7777Auto tuning is off, so nothing is logged.|r")
    elseif S().placeShots == false then here:SetText("|cff888888Logging is off.|r")
    elseif v then here:SetText("Logging: " .. v.zone)
    else here:SetText("") end
  end
end

---------------------------------------------------------------------------
-- Setting row (shared by the Graphics tab)
---------------------------------------------------------------------------
local pendingToken = 0
local function Debounced(fn)
  pendingToken = pendingToken + 1
  local tok = pendingToken
  C_Timer.After(0.35, function() if tok == pendingToken then fn() end end)
end

local function SettingRow(parent)
  local r = CreateFrame("Frame", nil, parent)
  r.bg = W.Fill(r, { 0.09, 0.09, 0.11, 1 })
  r.label = W.Label(r, "", "GameFontHighlight")
  r.label:SetPoint("LEFT", 8, 0)
  r.label:SetWidth(240)
  r.note = W.Label(r, "", "GameFontDisableSmall")
  r.note:SetPoint("LEFT", 250, 0)
  r.note:SetWidth(80)
  r:EnableMouse(true)
  Tip(r, function(self)
    local it = self.it
    if not it then return end
    local t = it.label .. "\n|cff888888Console name: " .. it.cvar .. "|r"
    local d = FT.Default(it.cvar)
    if d then t = t .. "\n|cff888888Game default: " .. d .. "|r" end
    if it.tip then t = t .. "\n\n" .. it.tip end
    if it.restart then t = t .. "\n\n|cffffaa00Takes effect after restarting the game.|r" end
    if it.reload then t = t .. "\n\n|cffffaa00Takes effect after /reload.|r" end
    return t
  end)

  -- level / number control: [-] value [+] and a step bar
  r.minus = W.Button(r, "<", 22, 20)
  r.minus:SetPoint("LEFT", 340, 0)
  r.value = W.Button(r, "", 120, 20)
  r.value:SetPoint("LEFT", r.minus, "RIGHT", 4, 0)
  r.value.tip = "Click to type an exact value"
  r.plus = W.Button(r, ">", 22, 20)
  r.plus:SetPoint("LEFT", r.value, "RIGHT", 4, 0)
  r.edit = W.Edit(r, 120)
  r.edit:SetPoint("CENTER", r.value)
  r.edit:Hide()
  r.edit:SetScript("OnEditFocusLost", function(self) self:Hide() end)
  r.edit:SetScript("OnEnterPressed", function(self)
    self:ClearFocus(); self:Hide()
    local v = tonumber(self:GetText())
    if v and r.it then FT.Set(r.it.cvar, v, "you"); r:Fill(r.it) end
  end)
  r.value:SetScript("OnClick", function()
    if not r.it or r.disabled then return end
    r.edit:SetText(FT.Get(r.it.cvar) or ""); r.edit:Show(); r.edit:SetFocus(); r.edit:HighlightText()
  end)

  -- slider (sliders and levels)
  local s = CreateFrame("Slider", nil, r)
  s:SetOrientation("HORIZONTAL")
  s:SetPoint("LEFT", r.plus, "RIGHT", 12, 0)
  s:SetPoint("RIGHT", -60, 0)
  s:SetHeight(14)
  local track = s:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(4)
  track:SetColorTexture(0.25, 0.25, 0.3, 1)
  s.fill = s:CreateTexture(nil, "BORDER")
  s.fill:SetPoint("LEFT"); s.fill:SetHeight(4)
  s.fill:SetColorTexture(W.ACCENT[1], W.ACCENT[2], W.ACCENT[3], 0.7)
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  local th = s:GetThumbTexture()
  if th then th:SetSize(26, 26) end
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(false)
  r.slider = s

  r.reset = W.Button(r, "Default", 50, 18)
  r.reset:SetPoint("RIGHT", -6, 0)
  r.reset.tip = "Set back to the game's default"

  local function stepOf(it) return it.kind == "slider" and it.step or 1 end
  local function show(v)
    local it = r.it
    r.value:SetLabel(FT.Advisor.LevelName(it.cvar, v))
    local lo, hi = it.min or 0, it.max or 1
    local frac = hi > lo and (v - lo) / (hi - lo) or 0
    s.fill:SetWidth(math.max(0.01, math.max(0, math.min(1, frac)) * s:GetWidth()))
  end
  s:SetScript("OnValueChanged", function(self, v, user)
    if r.filling or not r.it then return end
    local it = r.it
    v = math.floor(v / stepOf(it) + 0.5) * stepOf(it)
    show(v)
    Debounced(function() FT.Set(it.cvar, v, "you") end)
  end)
  local function nudge(d)
    if not r.it or r.disabled then return end
    local it = r.it
    local cur = FT.GetNum(it.cvar) or it.min or 0
    local v = math.max(it.min or -math.huge, math.min(it.max or math.huge, cur + d * stepOf(it)))
    FT.Set(it.cvar, v, "you")
    r:Fill(it)
  end
  r.minus:SetScript("OnClick", function() nudge(-1) end)
  r.plus:SetScript("OnClick", function() nudge(1) end)

  -- checkbox
  r.check = W.Button(r, "", 70, 20)
  r.check:SetPoint("LEFT", 340, 0)
  r.check:SetScript("OnClick", function()
    if not r.it or r.disabled then return end
    FT.Set(r.it.cvar, FT.Get(r.it.cvar) == "1" and 0 or 1, "you")
    r:Fill(r.it)
  end)
  r.reset:SetScript("OnClick", function()
    if not r.it or r.disabled then return end
    local d = FT.Default(r.it.cvar)
    if d then FT.Set(r.it.cvar, d, "you"); r:Fill(r.it) end
  end)

  function r:Fill(it)
    self.it = it
    local have = FT.Exists(it.cvar)
    local locked = have and FT.Locked(it.cvar)
    self.disabled = not have or locked
    self.label:SetText(it.label)
    local note = ""
    if not have then note = "|cff666666not in this build|r"
    elseif locked then note = "|cffff7777locked|r"
    elseif it.restart then note = "|cffffaa00restart|r"
    elseif it.reload then note = "|cffffaa00/reload|r"
    elseif it.preset then note = "|cff59ccffpreset|r" end
    self.note:SetText(note)
    self:SetAlpha(have and 1 or 0.4)
    local isCheck = it.kind == "check"
    self.check:SetShown(isCheck)
    self.minus:SetShown(not isCheck)
    self.plus:SetShown(not isCheck)
    self.value:SetShown(not isCheck)
    self.slider:SetShown(not isCheck)
    self.reset:SetShown(have and not locked)
    local v = FT.GetNum(it.cvar)
    if isCheck then
      local on = FT.Get(it.cvar) == "1"
      self.check:SetLabel(have and (on and "On" or "Off") or "-")
      self.check:SetSelected(on)
    else
      self.filling = true
      s:SetMinMaxValues(it.min or 0, it.max or 1)
      s:SetValueStep(stepOf(it))
      s:SetValue(v or it.min or 0)
      self.filling = false
      if v then show(v) else self.value:SetLabel("-") end
      if s.SetEnabled then s:SetEnabled(not self.disabled) end
    end
  end
  return r
end

---------------------------------------------------------------------------
-- Tab: Graphics (mirrors the game's options, plus the hidden ones)
---------------------------------------------------------------------------
local function BuildGraphics(p)
  local secBtns = {}
  local desc = W.Label(p, "", "GameFontHighlightSmall")
  desc:SetPoint("TOPLEFT", 150, 0)
  desc:SetPoint("RIGHT", 0, 0)
  desc:SetHeight(28)
  desc:SetJustifyV("TOP")
  local list = W.List(p, 30, function(parent)
    local r = SettingRow(parent)
    return r
  end, function(r, it, i)
    r.bg:SetColorTexture(i % 2 == 0 and 0.12 or 0.09, i % 2 == 0 and 0.12 or 0.09, i % 2 == 0 and 0.15 or 0.11, 1)
    r:Fill(it)
  end)
  list:SetPoint("TOPLEFT", 150, -32)
  list:SetPoint("BOTTOMRIGHT", 0, 0)

  local function Select(i)
    p.sel = i
    local sec = FT.SECTIONS[i]
    for j, b in ipairs(secBtns) do b:SetSelected(j == i) end
    local items = {}
    for _, it in ipairs(sec.items) do
      if not (S().hideUnavailable and not FT.Exists(it.cvar)) then items[#items + 1] = it end
    end
    desc:SetText(sec.desc)
    list.offset = 0
    list:SetItems(items)
  end
  for i, sec in ipairs(FT.SECTIONS) do
    local b = W.Button(p, sec.title, 140, 24, function() Select(i) end)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * 28)
    secBtns[i] = b
  end
  local hide = W.Check(p, "Hide missing", function() return S().hideUnavailable end,
    function(v) S().hideUnavailable = v; Select(p.sel or 1) end,
    "Hide settings your game build doesn't have.")
  hide:SetPoint("TOPLEFT", 0, -(#FT.SECTIONS) * 28 - 10)
  local help = W.Label(p, "Hover a setting for what it does and its console name. Click a value to type an exact number.\n\nChanges here are the same as changing them in the game's own options and are saved by the game.", "GameFontDisableSmall")
  help:SetPoint("TOPLEFT", hide, "BOTTOMLEFT", 0, -14)
  help:SetWidth(138)

  function p:Refresh() list:Refresh() end
  p.OnShowTab = function() Select(p.sel or 1) end
end

---------------------------------------------------------------------------
-- Tab: All CVars (every console variable the client has)
---------------------------------------------------------------------------
local function AllCVars()
  local out = {}
  if not (C_Console and C_Console.GetAllCommands) then return out end
  local ok, cmds = pcall(C_Console.GetAllCommands)
  if not ok or type(cmds) ~= "table" then return out end
  local cvarType = Enum and Enum.ConsoleCommandType and Enum.ConsoleCommandType.Cvar or 0
  local catName = {}
  if Enum and Enum.ConsoleCategory then
    for k, v in pairs(Enum.ConsoleCategory) do catName[v] = k end
  end
  for _, c in ipairs(cmds) do
    if c.commandType == cvarType and c.command then
      out[#out + 1] = { name = c.command, help = c.help, cat = catName[c.category] or tostring(c.category or "") }
    end
  end
  table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
  return out
end

local function BuildAll(p)
  local search = W.Edit(p, 240, function() p:Refresh() end)
  search:SetPoint("TOPLEFT", 0, 0)
  search:SetScript("OnTextChanged", function() p:Refresh() end)
  local sl = W.Label(p, "Search", "GameFontDisableSmall")
  sl:SetPoint("BOTTOMLEFT", search, "TOPLEFT", 0, 2)
  local gfx = W.Check(p, "Graphics only", function() return p.gfxOnly end,
    function(v) p.gfxOnly = v; p:Refresh() end)
  gfx:SetPoint("LEFT", search, "RIGHT", 12, 0)
  p.gfxOnly = true
  local count = W.Label(p, "", "GameFontDisableSmall")
  count:SetPoint("LEFT", gfx, "RIGHT", 110, 0)
  local warn = W.Label(p, "|cffffaa00Advanced:|r type a value and press Enter. Wrong values can make the game look odd; use Default to undo.", "GameFontDisableSmall")
  warn:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -6)

  local list = W.List(p, 24, function(parent)
    local r = CreateFrame("Frame", nil, parent)
    r.bg = W.Fill(r, { 0.09, 0.09, 0.11, 1 })
    r.name = W.Label(r, "", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 6, 0); r.name:SetWidth(250)
    r.cat = W.Label(r, "", "GameFontDisableSmall")
    r.cat:SetPoint("LEFT", 260, 0); r.cat:SetWidth(90)
    r.edit = W.Edit(r, 140)
    r.edit:SetPoint("LEFT", 355, 0)
    r.def = W.Label(r, "", "GameFontDisableSmall")
    r.def:SetPoint("LEFT", r.edit, "RIGHT", 8, 0); r.def:SetWidth(120)
    r.reset = W.Button(r, "Default", 60, 18)
    r.reset:SetPoint("RIGHT", -6, 0)
    r:EnableMouse(true)
    Tip(r, function(self) return self.c and (self.c.name .. (self.c.help and self.c.help ~= "" and ("\n\n" .. self.c.help) or "")) end)
    r.edit:SetScript("OnEnterPressed", function(self)
      self:ClearFocus()
      if r.c then
        if not FT.Set(r.c.name, self:GetText(), "you") then FT.Print("the game refused that value for " .. r.c.name) end
        self:SetText(FT.Get(r.c.name) or "")
      end
    end)
    r.reset:SetScript("OnClick", function()
      local d = r.c and FT.Default(r.c.name)
      if d then FT.Set(r.c.name, d, "you"); r.edit:SetText(FT.Get(r.c.name) or "") end
    end)
    return r
  end, function(r, c, i)
    r.c = c
    local shade = i % 2 == 0 and 0.12 or 0.09
    r.bg:SetColorTexture(shade, shade, shade + 0.03, 1)
    local v, d = FT.Get(c.name), FT.Default(c.name)
    local changed = d and v and v ~= d
    r.name:SetText((changed and "|cff59ccff" or "") .. c.name)
    r.cat:SetText(c.cat or "")
    if not r.edit:HasFocus() then r.edit:SetText(v or "") end
    r.def:SetText(d and ("default " .. d) or "")
  end)
  list:SetPoint("TOPLEFT", 0, -44)
  list:SetPoint("BOTTOMRIGHT", 0, 0)

  function p:Refresh()
    p.all = p.all or AllCVars()
    local q = (search:GetText() or ""):lower()
    local items = {}
    for _, c in ipairs(p.all) do
      local isGfx = (c.cat or ""):lower():find("graphic") or FT.ITEMS[c.name]
      if (not p.gfxOnly or isGfx) and (q == "" or c.name:lower():find(q, 1, true) or (c.help or ""):lower():find(q, 1, true)) then
        items[#items + 1] = c
      end
    end
    if #p.all == 0 then count:SetText("This client doesn't list its console variables.")
    else count:SetText(#items .. " of " .. #p.all .. " console variables") end
    list:SetItems(items)
  end
end

---------------------------------------------------------------------------
-- Tab: Profiles & history
---------------------------------------------------------------------------
local function BuildProfiles(p)
  local left = W.Panel(p, "Your saved profiles")
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT")
  left:SetWidth(370)
  local name = W.Edit(left, 220)
  name:SetPoint("TOPLEFT", 8, -24)
  local save = W.Button(left, "Save current", 120, 20, function()
    local n = name:GetText()
    if n == "" then FT.Print("type a name for the profile first"); return end
    FT.db.profiles[n] = { saved = time(), values = FT.Snapshot() }
    name:SetText(""); name:ClearFocus()
    FT.Print("saved profile '" .. n .. "'")
    p:Refresh()
  end)
  save:SetPoint("LEFT", name, "RIGHT", 6, 0)
  local plist = W.List(left, 26, function(parent)
    local r = CreateFrame("Frame", nil, parent)
    W.Fill(r, { 0.09, 0.09, 0.11, 1 })
    r.n = W.Label(r, "", "GameFontHighlightSmall"); r.n:SetPoint("LEFT", 6, 0)
    r.del = W.Button(r, "Delete", 54, 20); r.del:SetPoint("RIGHT", -4, 0)
    r.load = W.Button(r, "Load", 54, 20); r.load:SetPoint("RIGHT", r.del, "LEFT", -4, 0)
    return r
  end, function(r, e)
    r.n:SetText(e.label)
    r.load:SetScript("OnClick", function()
      local n = FT.ApplySnapshot(e.values, e.preset and "preset" or "profile")
      FT.Print(string.format("loaded '%s' (%d change%s)", e.name, n, n == 1 and "" or "s"))
      p:Refresh()
    end)
    r.del:SetShown(not e.preset)
    r.del:SetScript("OnClick", function()
      Suite:AllowShrink("MilkSuite_FrameTuneDB")   -- you deleted it: not a lost-data bug
      FT.db.profiles[e.name] = nil; p:Refresh()
    end)
  end)
  plist:SetPoint("TOPLEFT", 8, -52)
  plist:SetPoint("BOTTOMRIGHT", -8, 8)

  local right = W.Panel(p, "History (last 200 changes)")
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
  right:SetPoint("BOTTOMRIGHT")
  local undo = W.Button(right, "Undo newest", 100, 18, function()
    local h = FT.history[1]
    if h and h.from then FT.Set(h.cvar, h.from, "undo"); p:Refresh() end
  end)
  undo:SetPoint("TOPRIGHT", -6, -3)
  local hlist = W.List(right, 20, function(parent)
    local r = CreateFrame("Frame", nil, parent)
    r.t = W.Label(r, "", "GameFontHighlightSmall"); r.t:SetPoint("LEFT", 4, 0); r.t:SetPoint("RIGHT", -60, 0)
    r.u = W.Button(r, "Undo", 50, 16); r.u:SetPoint("RIGHT", -4, 0)
    return r
  end, function(r, h)
    local who = ({ you = "|cffffffffyou|r", auto = "|cff59ccffauto|r", advice = "|cffffd100tip|r",
      profile = "|cffaaffaaprofile|r", preset = "|cffaaffaapreset|r", undo = "|cff888888undo|r" })[h.why] or h.why
    r.t:SetText(string.format("|cff888888%s|r %s  %s: %s -> %s", date("%H:%M", h.t), who, h.cvar, h.from or "?", h.to or "?"))
    r.u:SetScript("OnClick", function() if h.from then FT.Set(h.cvar, h.from, "undo"); p:Refresh() end end)
  end)
  hlist:SetPoint("TOPLEFT", 6, -24)
  hlist:SetPoint("BOTTOMRIGHT", -6, 6)

  function p:Refresh()
    local items = {}
    for _, pr in ipairs(FT.PRESETS) do
      items[#items + 1] = { name = pr.name, label = "|cff59ccffPreset:|r " .. pr.name, values = pr.values, preset = true }
    end
    local names = {}
    for n in pairs(FT.db.profiles) do names[#names + 1] = n end
    table.sort(names)
    for _, n in ipairs(names) do
      local pr = FT.db.profiles[n]
      items[#items + 1] = { name = n, label = n .. "  |cff888888" .. date("%b %d %H:%M", pr.saved or 0) .. "|r", values = pr.values }
    end
    plist:SetItems(items)
    hlist:SetItems(FT.history)
  end
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Tab: Headroom
---------------------------------------------------------------------------
local function BuildHeadroom(p)
  local H, Q = FT.Headroom, FT.Quality
  local left = W.Panel(p, "Headroom test")
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT")
  left:SetWidth(356)
  local intro = W.Label(left, "With a frame cap on, FPS sits at the cap, so it can't show how much faster the game could go. "
    .. "The test lifts the cap for 15 seconds, measures, and puts it back. Stand somewhere typical, out of combat, with the game in front.", "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT", 10, -24); intro:SetWidth(336)
  local runB = W.Button(left, "Run headroom test (15 s)", 170, 22, function()
    if H.Running() then H.Abort("cancelled"); return end
    local ok, why = H.Start()
    if not ok then H.lastMessage = "|cffff7777Can't run it: " .. tostring(why) .. ".|r" end
    p:Refresh()
  end)
  runB:SetPoint("TOPLEFT", 10, -86)
  local msg = W.Label(left, "", "GameFontHighlightSmall")
  msg:SetPoint("TOPLEFT", 10, -114); msg:SetWidth(336)

  local resHead = W.Label(left, "Results (uncapped average / slowest second)", "GameFontNormalSmall")
  resHead:SetPoint("TOPLEFT", 10, -170)
  local resRows = {}
  for i, k in ipairs(H.PLACE_ORDER) do
    local r = W.Label(left, "", "GameFontHighlightSmall")
    r:SetPoint("TOPLEFT", 14, -170 - i * 18); r:SetWidth(330)
    resRows[k] = r
  end

  local hzHead = W.Label(left, "Monitor refresh rate", "GameFontNormalSmall")
  hzHead:SetPoint("TOPLEFT", 10, -270)
  local hzEdit = W.Edit(left, 60, function(text)
    S().refreshHz = math.max(0, math.min(1000, math.floor(tonumber(text) or 0)))
    p:Refresh()
  end)
  hzEdit:SetPoint("TOPLEFT", 10, -288)
  hzEdit:SetNumeric(true)
  local hzNote = W.Label(left, "", "GameFontHighlightSmall")
  hzNote:SetPoint("LEFT", hzEdit, "RIGHT", 8, 0); hzNote:SetWidth(270)
  local hzHint = W.Label(left, "Type your monitor's Hz and press Enter (0 = use what the game reports).", "GameFontDisableSmall")
  hzHint:SetPoint("TOPLEFT", 10, -312); hzHint:SetWidth(336)

  local link = W.Check(left, "Keep the game's frame cap matched to my target", function() return S().linkCap end,
    function(v) FT.SetLinkCap(v) end,
    "On: changing your target changes the game's frame cap too, and changing the cap in the game's options changes your target.")
  link:SetPoint("TOPLEFT", 10, -340)

  local right = W.Panel(p, "What to do with it")
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
  right:SetPoint("BOTTOMRIGHT")
  local mfHead = W.Label(right, "More frames", "GameFontNormal")
  mfHead:SetPoint("TOPLEFT", 10, -26)
  local mfText = W.Label(right, "", "GameFontHighlightSmall")
  mfText:SetPoint("TOPLEFT", 10, -46); mfText:SetWidth(346)
  local mfB = W.Button(right, "", 150, 22, function()
    local fps = H.SuggestFrames()
    if fps then FT.SetTarget(fps) end
    p:Refresh()
  end)
  mfB:SetPoint("TOPLEFT", 10, -92)

  local mqHead = W.Label(right, "Max quality at a lower cap", "GameFontNormal")
  mqHead:SetPoint("TOPLEFT", 10, -134)
  local mqText = W.Label(right, "Pick a cap. FrameTune sets it, then raises graphics one step at a time, best-looking first, "
    .. "keeping each step only if your slowest moments still hold the cap. Your settings are saved first. Takes a few minutes; stay out of combat.", "GameFontHighlightSmall")
  mqText:SetPoint("TOPLEFT", 10, -154); mqText:SetWidth(346)
  local capS = W.Slider(right, "Cap", 30, 240, 5, 220, function() return S().qualityCap end,
    function(v) S().qualityCap = v end, function(v) return v .. " FPS" end)
  capS:SetPoint("TOPLEFT", 10, -214)
  local startB = W.Button(right, "Start", 80, 22, function()
    local ok, why = Q.Start(S().qualityCap)
    if not ok then Q.lastMessage = "|cffff7777Can't start: " .. tostring(why) .. ".|r" end
    p:Refresh()
  end)
  startB:SetPoint("TOPLEFT", 10, -256)
  local keepB = W.Button(right, "Keep these", 100, 22, function() Q.Keep(); p:Refresh() end)
  keepB:SetPoint("LEFT", startB, "RIGHT", 6, 0)
  local backB = W.Button(right, "Put my settings back", 150, 22, function() Q.Restore(true); p:Refresh() end)
  backB:SetPoint("LEFT", keepB, "RIGHT", 6, 0)
  local mqStatus = W.Label(right, "", "GameFontHighlightSmall")
  mqStatus:SetPoint("TOPLEFT", 10, -288); mqStatus:SetWidth(346)

  function p:Refresh()
    local left = H.Left()
    runB:SetText(left and ("Stop test (" .. math.ceil(left) .. " s)") or "Run headroom test (15 s)")
    msg:SetText(left and "|cff59ccffMeasuring with the cap lifted... keep the game in front.|r" or (H.lastMessage or ""))
    local res = H.Results()
    for _, k in ipairs(H.PLACE_ORDER) do
      local r = res[k]
      resRows[k]:SetText(H.PLACES[k] .. ": " .. (r and string.format("|cffffffff%d|r / |cffffffff%d|r FPS  |cff888888%s, %s|r",
        r.avg, r.low, r.zone ~= "" and r.zone or "?", date("%d %b %H:%M", r.t)) or "|cff666666not tested yet|r"))
    end
    local hz, src = FT.RefreshHz()
    if not hzEdit:HasFocus() then hzEdit:SetText(tostring(S().refreshHz or 0)) end
    local det, dsrc = FT.DetectHz()
    hzNote:SetText(hz and string.format("Using |cffffffff%d Hz|r (%s)", hz, src == "you" and "you typed it" or ("from " .. src))
      or ("|cffffaa00Not detected.|r Type it here."))
    link:Refresh()
    local fps, why = H.SuggestFrames()
    mfText:SetText((fps and string.format("Your PC can hold about |cff55ff55%d FPS|r with these graphics settings. ", fps) or "") .. why
      .. (hz and "" or " (Set your refresh rate so it never suggests more than your monitor shows.)"))
    mfB:SetText(fps and ("Use " .. fps .. " FPS") or "Use it")
    mfB:SetEnabled(fps ~= nil)
    capS:Refresh()
    local active, searching = Q.Active(), Q.Searching()
    startB:SetEnabled(not active)
    keepB:SetEnabled(active and not searching)
    backB:SetEnabled(active)
    mqStatus:SetText(Q.StatusText())
  end
end

local TABS = {
  { key = "monitor",  title = "Monitor",   build = BuildMonitor },
  { key = "advice",   title = "Advice",    build = BuildAdvice },
  { key = "auto",     title = "Auto",      build = BuildAuto },
  { key = "places",   title = "Places",    build = BuildPlaces },
  { key = "graphics", title = "Graphics",  build = BuildGraphics },
  { key = "all",      title = "All CVars", build = BuildAll },
  { key = "profiles", title = "Profiles",  build = BuildProfiles },
  { key = "headroom", title = "Headroom",  build = BuildHeadroom },
}

-- MilkSuite: the tabs are built inside the FrameTune tab of the MilkSuite
-- window instead of a window of their own.
function FT.BuildPage(root)
  if UI.frame then return end
  UI.tabs, UI.pages = {}, {}
  local tx = 0
  for i, t in ipairs(TABS) do
    local b = W.Button(root, t.title, 76, 22, function() UI.SelectTab(i) end)
    b:SetPoint("TOPLEFT", tx, 0)
    tx = tx + 79
    UI.tabs[i] = b
    local page = CreateFrame("Frame", nil, root)
    page:SetPoint("TOPLEFT", 0, -30)
    page:SetPoint("BOTTOMRIGHT", 0, 0)
    page:Hide()
    t.build(page)
    UI.pages[i] = page
  end
  local hudBtn = W.Button(root, "Overlay", 70, 22, function()
    S().hud = not S().hud; UI.UpdateHUD(); UI.Refresh()
  end)
  hudBtn:SetPoint("TOPRIGHT", 0, 0)
  hudBtn.tip = "Show or hide the small FPS / latency overlay"
  UI.hudBtn = hudBtn
  -- live FPS / auto state goes in the MilkSuite tab header, left of /ft
  local header = root:GetParent() or root
  UI.top = W.Label(header, "", "GameFontHighlightSmall")
  UI.top:SetPoint("TOPRIGHT", header, "TOPRIGHT", -46, -28)
  UI.top:SetJustifyH("RIGHT")
  root:SetScript("OnShow", function() UI.Refresh() end)
  UI.frame = root
  UI.SelectTab(S().lastTab or 1)
end

function UI.SelectTab(i)
  if type(i) == "string" then
    for j, t in ipairs(TABS) do if t.key == i then i = j end end
    if type(i) == "string" then i = 1 end
  end
  UI.current = i
  S().lastTab = i
  for j, p in ipairs(UI.pages) do
    p:SetShown(j == i)
    UI.tabs[j]:SetSelected(j == i)
  end
  local p = UI.pages[i]
  if p.OnShowTab then p.OnShowTab() end
  UI.Refresh()
end

function UI.Refresh()
  if not UI.frame or not UI.frame:IsVisible() then return end
  local s = FT.Monitor.last
  UI.top:SetText((s and string.format("%d fps   %d ms   ", s.fps + 0.5, s.world) or "")
    .. "Auto: " .. (FT.Auto.STATE_TEXT[FT.Auto.state] or FT.Auto.state))
  UI.hudBtn:SetSelected(S().hud)
  local p = UI.pages[UI.current]
  if p and p.Refresh then p:Refresh() end
end

function UI.Toggle(tab)
  if tab then
    Suite:Open("frametune")
    if UI.frame then UI.SelectTab(tab) end
  else
    Suite:Toggle("frametune")
  end
end

-- once a second from the monitor
function UI.OnSample()
  UI.RefreshHUD()
  if UI.frame and UI.frame:IsVisible() then
    local key = TABS[UI.current] and TABS[UI.current].key
    -- the Graphics and All CVars tabs refresh on change, not every second
    if key ~= "graphics" and key ~= "all" then UI.Refresh()
    else
      local s = FT.Monitor.last
      UI.top:SetText(string.format("%d fps   %d ms   ", s.fps + 0.5, s.world) .. "Auto: " .. (FT.Auto.STATE_TEXT[FT.Auto.state] or FT.Auto.state))
    end
  end
end

function UI.OnContext()
  if UI.frame and UI.frame:IsVisible() then UI.Refresh() end
end

local cvarRefreshQueued
FT.OnCVarChanged = function()
  if cvarRefreshQueued or not (UI.frame and UI.frame:IsVisible()) then return end
  cvarRefreshQueued = true
  C_Timer.After(0.2, function()
    cvarRefreshQueued = false
    local key = TABS[UI.current] and TABS[UI.current].key
    if key == "graphics" or key == "auto" or key == "profiles" or key == "places" then UI.Refresh() end
  end)
end

---------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------
function UI.UpdateMinimap()
  if not S().minimap or not FT.IsEnabled() then if UI.mini then UI.mini:Hide() end return end
  if not UI.mini and Minimap then
    local b = CreateFrame("Button", "MilkSuite_FrameTuneMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local ic = b:CreateTexture(nil, "BACKGROUND")
    ic:SetSize(20, 20); ic:SetPoint("TOPLEFT", 7, -5)
    ic:SetTexture("Interface\\Icons\\INV_Gizmo_02")
    ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53); border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    local function Place()
      local a = math.rad(S().minimapAngle)
      local r = (Minimap:GetWidth() / 2) + 5
      b:ClearAllPoints()
      b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    b:SetScript("OnDragStart", function(self)
      self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local sc = Minimap:GetEffectiveScale()
        S().minimapAngle = math.deg(math.atan2(cy / sc - my, cx / sc - mx))
        Place()
      end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function(_, btn)
      if btn == "RightButton" then FT.Auto.SetEnabled(not S().auto) else UI.Toggle() end
    end)
    Tip(b, function()
      local s = FT.Monitor.last
      return "FrameTune\n" .. (s and string.format("%d fps, %d ms world\n", s.fps + 0.5, s.world) or "")
        .. "Auto: " .. (FT.Auto.STATE_TEXT[FT.Auto.state] or "") .. "\n|cff888888Left-click: open   Right-click: auto on/off   Drag: move|r"
    end)
    b.Place = Place
    UI.mini = b
  end
  if UI.mini then UI.mini.Place(); UI.mini:Show() end
end

function UI.OnLogin()
  UI.UpdateHUD()
  UI.UpdateMinimap()
end

function UI.AfterImport()
  UI.UpdateHUD()
  UI.UpdateMinimap()
  if UI.frame then UI.Refresh() end
end
