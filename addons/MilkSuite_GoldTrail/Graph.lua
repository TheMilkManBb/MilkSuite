-- MilkSuite - GoldTrail module: line graph of your gold over time, with note pins and an end icon
local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local GT = Suite:Module("gold")
local W = GT.W

GT.LINE_COLORS = {
  gold  = { 1.00, 0.80, 0.20 },
  green = { 0.35, 0.95, 0.45 },
  blue  = { 0.40, 0.70, 1.00 },
  white = { 0.95, 0.95, 0.95 },
  pink  = { 1.00, 0.45, 0.75 },
}
GT.LINE_COLOR_ORDER = { "gold", "green", "blue", "white", "pink" }

-- Money-looking icons offered for the end of the line
GT.END_ICONS = {
  "Interface\\AddOns\\MilkSuite\\Media\\GoldTrail\\partyguy",
  "Interface\\Icons\\INV_Misc_Coin_01",
  "Interface\\Icons\\INV_Misc_Coin_02",
  "Interface\\Icons\\INV_Misc_Coin_03",
  "Interface\\Icons\\INV_Misc_Coin_04",
  "Interface\\Icons\\INV_Misc_Coin_05",
  "Interface\\Icons\\INV_Misc_Coin_06",
  "Interface\\Icons\\INV_Misc_Coin_17",
  "Interface\\Icons\\INV_Misc_Coin_18",
  "Interface\\MoneyFrame\\UI-GoldIcon",
  "Interface\\MoneyFrame\\UI-SilverIcon",
  "Interface\\MoneyFrame\\UI-CopperIcon",
  "Interface\\Icons\\INV_Misc_Bag_10",
  "portrait",
}

-- Turn what the player typed into a texture: a file ID, a full path,
-- an icon name like INV_Misc_Coin_01, or a file in GoldTrail\Media
function GT.ResolveIcon(v)
  if not v or v == "" then return nil end
  v = v:gsub("^%s+", ""):gsub("%s+$", "")
  if tonumber(v) then return tonumber(v) end
  if v:find("[/\\]") then return (v:gsub("/", "\\")) end
  if v:lower():find("^inv_") or v:lower():find("^spell_") or v:lower():find("^ability_") then
    return "Interface\\Icons\\" .. v
  end
  return "Interface\\AddOns\\MilkSuite\\Media\\GoldTrail\\" .. v
end

function GT.CurrentEndIcon()
  local s = GT.db.settings
  local custom = GT.ResolveIcon(s.endIconCustom)
  if custom then return custom end
  return s.endIcon
end

local function SetIcon(tex, icon, ch)
  if icon == "portrait" then
    if ch == GT.char and SetPortraitTexture then
      SetPortraitTexture(tex, "player")
      return
    end
    icon = "Interface\\Icons\\INV_Misc_Coin_01"
  end
  tex:SetTexture(icon)
  if type(icon) == "string" and icon:find("^Interface\\Icons\\") then
    tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  else
    tex:SetTexCoord(0, 1, 0, 1)
  end
end
GT.SetIcon = SetIcon

local PAD_L, PAD_R, PAD_T, PAD_B = 62, 16, 10, 20

function GT.CreateGraph(parent)
  local g = CreateFrame("Frame", nil, parent)
  g.viewOffset = 0       -- seconds back from now (panning)
  W.Fill(g, { 0.03, 0.03, 0.045, 1 })
  W.Border(g, { 0.25, 0.25, 0.3, 1 })

  local plot = CreateFrame("Frame", nil, g)
  plot:SetPoint("TOPLEFT", PAD_L, -PAD_T)
  plot:SetPoint("BOTTOMRIGHT", -PAD_R, PAD_B)
  plot:EnableMouse(true)
  plot:EnableMouseWheel(true)
  g.plot = plot

  local empty = W.Label(plot, "No gold history in this range yet.", "GameFontDisable")
  empty:SetPoint("CENTER")
  empty:SetJustifyH("CENTER")

  -- pools
  local lines, grids, ylabels, xlabels, bands, pins, dots = {}, {}, {}, {}, {}, {}, {}
  local hasLines = plot.CreateLine ~= nil

  local function Grid(i)
    if not grids[i] then
      local t = plot:CreateTexture(nil, "BACKGROUND", nil, 1)
      t:SetColorTexture(1, 1, 1, 0.06)
      grids[i] = t
    end
    return grids[i]
  end
  local function YLabel(i)
    if not ylabels[i] then
      local fs = g:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
      fs:SetJustifyH("RIGHT")
      fs:SetWidth(PAD_L - 6)
      ylabels[i] = fs
    end
    return ylabels[i]
  end
  local function XLabel(i)
    if not xlabels[i] then
      local fs = g:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
      xlabels[i] = fs
    end
    return xlabels[i]
  end
  local function Band(i)
    if not bands[i] then
      local t = plot:CreateTexture(nil, "BACKGROUND", nil, 0)
      t:SetColorTexture(0.25, 0.25, 0.32, 0.25)
      bands[i] = t
    end
    return bands[i]
  end
  local function Line(i)
    if not lines[i] then
      if hasLines then
        local l = plot:CreateLine(nil, "ARTWORK")
        lines[i] = l
      else
        lines[i] = plot:CreateTexture(nil, "ARTWORK")
      end
    end
    return lines[i]
  end

  -- crosshair
  local cross = plot:CreateTexture(nil, "OVERLAY")
  cross:SetColorTexture(1, 1, 1, 0.3)
  cross:SetWidth(1)
  cross:Hide()
  local hdot = plot:CreateTexture(nil, "OVERLAY")
  hdot:SetTexture("Interface\\Buttons\\WHITE8X8")
  hdot:SetSize(5, 5)
  hdot:Hide()

  -- end-of-line icon with optional pulse
  local endF = CreateFrame("Frame", nil, plot)
  endF:SetFrameLevel(plot:GetFrameLevel() + 5)
  endF:SetSize(22, 22)
  local glow = endF:CreateTexture(nil, "BACKGROUND")
  glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  glow:SetBlendMode("ADD")
  glow:SetPoint("CENTER")
  local icon = endF:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  local mask
  if endF.CreateMaskTexture then
    local ok, m = pcall(endF.CreateMaskTexture, endF)
    if ok and m then
      mask = m
      mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
      mask:SetAllPoints(icon)
    end
  end
  local anim
  if glow.CreateAnimationGroup then
    anim = glow:CreateAnimationGroup()
    anim:SetLooping("BOUNCE")
    local a = anim:CreateAnimation("Alpha")
    a:SetFromAlpha(0.15); a:SetToAlpha(0.9); a:SetDuration(0.9)
  end
  endF:EnableMouse(true)
  endF:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Now", 1, 0.82, 0)
    GameTooltip:AddLine(GT.Money(g.lastBal or 0), 1, 1, 1)
    GameTooltip:AddLine("Change the picture in Settings.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  endF:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- info strip below graph is drawn by UI; we expose numbers in g.info
  g.info = {}

  -------------------------------------------------------------------------
  -- Time <-> x mapping (real time, or played time only)
  -------------------------------------------------------------------------
  local map = {}
  local function BuildMap(ch, a, b, played)
    map.a, map.b, map.played = a, b, false
    if played then
      local list, cum = {}, 0
      for _, s in ipairs(ch.segs) do
        local e = s[2]
        if ch == GT.char and s == ch.segs[#ch.segs] and GT.IsCounting() then e = GT.Now() end
        local lo, hi = math.max(s[1], a), math.min(e, b)
        if hi > lo then
          list[#list + 1] = { lo, hi, cum }
          cum = cum + (hi - lo)
        end
      end
      if cum >= 60 then
        map.played, map.segs, map.total = true, list, cum
      end
    end
  end
  local function TimeToU(t) -- 0..1
    if not map.played then return (t - map.a) / math.max(1, map.b - map.a) end
    local u = 0
    for _, s in ipairs(map.segs) do
      if t < s[1] then break end
      u = s[3] + (math.min(t, s[2]) - s[1])
    end
    return u / map.total
  end
  local function UToTime(u)
    if not map.played then return map.a + u * (map.b - map.a) end
    local target = u * map.total
    for _, s in ipairs(map.segs) do
      if target <= s[3] + (s[2] - s[1]) then return s[1] + (target - s[3]) end
    end
    local last = map.segs[#map.segs]
    return last and last[2] or map.b
  end
  g.TimeToU, g.UToTime = TimeToU, UToTime

  -------------------------------------------------------------------------
  -- Range
  -------------------------------------------------------------------------
  function g:Range(ch)
    local s = GT.db.settings
    local tNow = GT.Now()
    local b = tNow - self.viewOffset
    local a
    if s.graphHours == 0 then
      local first = ch.events[1]
      a = first and first[1] or (tNow - 3600)
      b = tNow
      self.viewOffset = 0
    else
      a = b - s.graphHours * 3600
    end
    if b - a < 60 then a = b - 60 end
    return a, b
  end

  local function NiceStep(range, n)
    local raw = range / n
    local mag = 10 ^ math.floor(math.log10(raw))
    local f = raw / mag
    local nice = (f < 1.5 and 1) or (f < 3 and 2) or (f < 7 and 5) or 10
    return nice * mag
  end

  -------------------------------------------------------------------------
  -- Draw
  -------------------------------------------------------------------------
  function g:Refresh()
    if not GT.db or not self:IsVisible() then return end
    local s = GT.db.settings
    local ch = GT.ViewChar()
    local a, b = self:Range(ch)
    self.ch = ch
    BuildMap(ch, a, b, s.graphPlayedAxis)

    local pw, ph = plot:GetWidth(), plot:GetHeight()
    if pw < 10 or ph < 10 then return end

    -- collect points
    local pts = {}
    local ev = ch.events
    local bal0, idx = GT.BalanceAt(ch, a)
    if bal0 then pts[1] = { a, bal0 } end
    for i = (idx or 0) + 1, #ev do
      local e = ev[i]
      if e[1] > b then break end
      pts[#pts + 1] = { e[1], e[2] }
    end
    local tNow = GT.Now()
    if #pts > 0 then
      local endT = math.min(b, tNow)
      if pts[#pts][1] < endT then pts[#pts + 1] = { endT, pts[#pts][2] } end
    end

    -- hide everything first
    for _, l in ipairs(lines) do l:Hide() end
    for _, t in ipairs(grids) do t:Hide() end
    for _, t in ipairs(ylabels) do t:Hide() end
    for _, t in ipairs(xlabels) do t:Hide() end
    for _, t in ipairs(bands) do t:Hide() end
    for _, p in ipairs(pins) do p:Hide() end
    endF:Hide()
    self.pts = pts

    if #pts < 2 then
      empty:Show()
      self.info = { a = a, b = b }
      if self.onRefresh then self.onRefresh(self.info) end
      return
    end
    empty:Hide()

    -- downsample: keep first, min, max and last point per 2px bucket
    local draw = {}
    local bucketW = 2
    local cur, bmin, bmax, blast
    local function flush()
      if not cur then return end
      local set = {}
      for _, p in ipairs({ bmin, bmax, blast }) do set[p] = true end
      local ordered = {}
      for p in pairs(set) do ordered[#ordered + 1] = p end
      table.sort(ordered, function(x, y) return x[1] < y[1] end)
      for _, p in ipairs(ordered) do draw[#draw + 1] = p end
    end
    for i, p in ipairs(pts) do
      local bk = math.floor(TimeToU(p[1]) * pw / bucketW)
      if bk ~= cur or i == 1 then
        flush()
        cur, bmin, bmax, blast = bk, p, p, p
      else
        if p[2] < bmin[2] then bmin = p end
        if p[2] > bmax[2] then bmax = p end
        blast = p
      end
    end
    flush()

    -- y range
    local lo, hi = math.huge, -math.huge
    for _, p in ipairs(pts) do
      if p[2] < lo then lo = p[2] end
      if p[2] > hi then hi = p[2] end
    end
    local rawLo, rawHi = lo, hi
    if hi - lo < 100 then lo, hi = lo - 100, hi + 100 end
    local step = NiceStep(hi - lo, 4)
    lo = math.floor(lo / step) * step
    hi = math.ceil(hi / step) * step
    if lo < 0 and rawLo >= 0 then lo = 0 end
    local function Y(v) return (v - lo) / (hi - lo) * ph end
    local function X(t) return TimeToU(t) * pw end

    -- horizontal grid + y labels
    local gi = 0
    local v = lo
    while v <= hi + 0.5 and gi < 12 do
      gi = gi + 1
      local y = Y(v)
      local gl = Grid(gi)
      gl:ClearAllPoints()
      gl:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", 0, y)
      gl:SetSize(pw, 1)
      gl:Show()
      local yl = YLabel(gi)
      yl:ClearAllPoints()
      yl:SetPoint("RIGHT", plot, "BOTTOMLEFT", -5, y)
      yl:SetText(GT.MoneyShort(v))
      yl:Show()
      v = v + step
    end

    -- x labels
    local span = b - a
    local withDate = span > 20 * 3600 or map.played
    local nx = math.max(2, math.min(6, math.floor(pw / (withDate and 130 or 80))))
    for i = 0, nx do
      local u = i / nx
      local t = UToTime(u)
      local xl = XLabel(i + 1)
      xl:ClearAllPoints()
      if i == 0 then xl:SetPoint("TOPLEFT", plot, "BOTTOMLEFT", 0, -4)
      elseif i == nx then xl:SetPoint("TOPRIGHT", plot, "BOTTOMRIGHT", 0, -4)
      else xl:SetPoint("TOP", plot, "BOTTOMLEFT", u * pw, -4) end
      xl:SetText(GT.TimeText(t, withDate))
      xl:Show()
      local gl = Grid(gi + i + 1)
      gl:ClearAllPoints()
      gl:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", u * pw, 0)
      gl:SetSize(1, ph)
      gl:Show()
    end

    -- offline bands (real-time axis only)
    if not map.played and s.graphOffline then
      local bi, prevEnd = 0, nil
      local segs = ch.segs
      local function band(t1, t2)
        if t2 - t1 < 300 or bi >= 80 then return end
        local x1, x2 = math.max(0, X(t1)), math.min(pw, X(t2))
        if x2 - x1 < 1 then return end
        bi = bi + 1
        local bd = Band(bi)
        bd:ClearAllPoints()
        bd:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", x1, 0)
        bd:SetSize(x2 - x1, ph)
        bd:Show()
      end
      for _, sg in ipairs(segs) do
        if prevEnd and sg[1] > a and prevEnd < b then band(math.max(prevEnd, a), math.min(sg[1], b)) end
        prevEnd = sg[2]
      end
      if ch ~= GT.char and prevEnd and prevEnd < b then band(math.max(prevEnd, a), math.min(b, tNow)) end
    end

    -- the line
    local col = GT.LINE_COLORS[s.lineColor] or GT.LINE_COLORS.gold
    local thick = s.lineThickness
    for i = 2, #draw do
      local p1, p2 = draw[i - 1], draw[i]
      local x1, y1, x2, y2 = X(p1[1]), Y(p1[2]), X(p2[1]), Y(p2[2])
      local l = Line(i - 1)
      if hasLines then
        l:SetThickness(thick)
        l:SetColorTexture(col[1], col[2], col[3], 1)
        l:SetStartPoint("BOTTOMLEFT", plot, x1, y1)
        l:SetEndPoint("BOTTOMLEFT", plot, x2, y2)
      else
        l:SetColorTexture(col[1], col[2], col[3], 1)
        l:ClearAllPoints()
        l:SetPoint("CENTER", plot, "BOTTOMLEFT", x2, y2)
        l:SetSize(thick + 1, thick + 1)
      end
      l:Show()
    end

    -- end icon (only when the view reaches "now")
    local last = pts[#pts]
    self.lastBal = last[2]
    g.lastBal = last[2]
    if b >= tNow - 5 then
      local sz = s.endIconSize
      endF:SetSize(sz, sz)
      endF:ClearAllPoints()
      endF:SetPoint("CENTER", plot, "BOTTOMLEFT", X(last[1]), Y(last[2]))
      SetIcon(icon, GT.CurrentEndIcon(), ch)
      if mask then
        if s.endIconRound then pcall(icon.AddMaskTexture, icon, mask) else pcall(icon.RemoveMaskTexture, icon, mask) end
      end
      glow:SetSize(sz * 1.9, sz * 1.9)
      glow:SetVertexColor(col[1], col[2], col[3])
      if anim then
        if s.endIconPulse then glow:Show(); anim:Play() else anim:Stop(); glow:Hide() end
      else
        glow:SetShown(s.endIconPulse)
      end
      endF:Show()
    end

    -- note pins
    if s.graphNotes then
      local pi = 0
      for _, n in ipairs(ch.notes) do
        if n.t >= a and n.t <= b then
          pi = pi + 1
          local p = pins[pi]
          if not p then
            p = CreateFrame("Button", nil, plot)
            p:SetSize(14, 14)
            p:SetFrameLevel(plot:GetFrameLevel() + 4)
            p.tex = p:CreateTexture(nil, "ARTWORK")
            p.tex:SetAllPoints()
            p.tex:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
            p.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            p.stem = plot:CreateTexture(nil, "BORDER")
            p.stem:SetColorTexture(1, 0.85, 0.4, 0.35)
            p.stem:SetWidth(1)
            p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            p:SetScript("OnEnter", function(self)
              GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
              GameTooltip:AddLine(GT.TimeText(self.note.t, true), 1, 0.82, 0)
              if self.note.g then GameTooltip:AddLine(GT.Money(self.note.g), 1, 1, 1) end
              local nt = self.note
              if nt.auto then
                GameTooltip:AddLine("Daily high (automatic note)", 0.9, 0.9, 0.9)
                if nt.top and #nt.top > 0 then
                  GameTooltip:AddLine("Best sellers that day:", 1, 0.82, 0)
                  for i, r in ipairs(nt.top) do
                    GameTooltip:AddDoubleLine(i .. ". " .. (r.link or r.name) .. (r.qty > 1 and (" x" .. r.qty) or ""),
                      GT.Money(r.total, false, true), 1, 1, 1, 1, 1, 1)
                    GameTooltip:AddLine("    sold at: " .. r.src, 0.6, 0.6, 0.6)
                  end
                else
                  GameTooltip:AddLine("No items sold that day.", 0.6, 0.6, 0.6)
                end
              else
                GameTooltip:AddLine(nt.text ~= "" and nt.text or "(empty note)", 0.9, 0.9, 0.9, true)
              end
              GameTooltip:AddLine("Click to edit", 0.5, 0.5, 0.5)
              GameTooltip:Show()
            end)
            p:SetScript("OnLeave", function() GameTooltip:Hide() end)
            p:SetScript("OnClick", function(self) if GT.OpenNoteEditor then GT.OpenNoteEditor(self.note) end end)
            pins[pi] = p
          end
          p.note = n
          if n.auto then
            p.tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"); p.tex:SetTexCoord(0, 1, 0, 1)
          else
            p.tex:SetTexture("Interface\\Icons\\INV_Misc_Note_01"); p.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
          end
          local x = X(n.t)
          local bal = GT.BalanceAt(ch, n.t) or n.g or lo
          local y = math.max(0, math.min(ph, Y(bal)))
          p:ClearAllPoints()
          p:SetPoint("BOTTOM", plot, "BOTTOMLEFT", x, math.min(ph - 14, y + 8))
          p.stem:ClearAllPoints()
          p.stem:SetPoint("BOTTOM", plot, "BOTTOMLEFT", x, y)
          p.stem:SetHeight(math.max(1, math.min(ph - 14, y + 8) - y))
          p:Show(); p.stem:Show()
        end
      end
      for i = pi + 1, #pins do pins[i]:Hide(); pins[i].stem:Hide() end
    else
      for _, p in ipairs(pins) do p:Hide(); p.stem:Hide() end
    end

    self.yLo, self.yHi = lo, hi
    local first = pts[1]
    self.info = {
      a = a, b = b, startBal = first[2], endBal = last[2],
      high = rawHi, low = rawLo, net = last[2] - first[2],
      played = GT.ActiveBetween(ch, a, b), playedAxis = map.played,
    }
    if self.onRefresh then self.onRefresh(self.info) end
  end

  -------------------------------------------------------------------------
  -- Mouse: hover, right-click note, wheel zoom, drag pan
  -------------------------------------------------------------------------
  local function CursorU()
    local x = GetCursorPosition() / plot:GetEffectiveScale()
    return math.max(0, math.min(1, (x - plot:GetLeft()) / plot:GetWidth()))
  end

  local dragging, dragX, dragOff
  plot:SetScript("OnMouseDown", function(self, btn)
    if btn == "LeftButton" and GT.db.settings.graphHours ~= 0 then
      dragging = true
      dragX = GetCursorPosition() / plot:GetEffectiveScale()
      dragOff = g.viewOffset
    end
  end)
  plot:SetScript("OnMouseUp", function(self, btn)
    if btn == "LeftButton" then dragging = false end
    if btn == "RightButton" and g.hoverT and GT.OpenNoteEditor then
      GT.OpenNoteEditor(nil, g.hoverT)
    end
  end)
  plot:SetScript("OnMouseWheel", function(self, d)
    local s = GT.db.settings
    local h = s.graphHours
    if h == 0 then
      local first = g.ch and g.ch.events[1]
      h = first and math.max(1, (GT.Now() - first[1]) / 3600) or 24
    end
    h = d > 0 and h * 0.8 or h * 1.25
    h = math.max(0.25, math.min(24 * 365, h))
    s.graphHours = h
    if g.onZoom then g.onZoom() end
    g:Refresh()
  end)
  plot:SetScript("OnLeave", function()
    cross:Hide(); hdot:Hide(); g.hoverT = nil; g.lastU = nil
    GameTooltip:Hide()
  end)
  plot:SetScript("OnUpdate", function(self)
    if dragging then
      if not IsMouseButtonDown("LeftButton") then dragging = false return end
      local x = GetCursorPosition() / plot:GetEffectiveScale()
      local secPerPx = (map.b - map.a) / plot:GetWidth()
      local off = math.max(0, dragOff + (x - dragX) * secPerPx)
      if math.abs(off - g.viewOffset) > secPerPx then
        g.viewOffset = off
        g:Refresh()
      end
    end
    if not self:IsMouseOver() or not g.pts or #g.pts < 2 then return end
    local u = CursorU()
    if g.lastU and math.abs(u - g.lastU) < 0.0005 and GameTooltip:IsOwned(plot) then return end
    g.lastU = u
    local t = UToTime(u)
    g.hoverT = t
    local bal = GT.BalanceAt(g.ch, t)
    if not bal then bal = g.pts[1][2] end
    local x = u * plot:GetWidth()
    cross:ClearAllPoints()
    cross:SetPoint("BOTTOM", plot, "BOTTOMLEFT", x, 0)
    cross:SetHeight(plot:GetHeight())
    cross:Show()
    if g.yHi and g.yHi > g.yLo then
      hdot:ClearAllPoints()
      hdot:SetPoint("CENTER", plot, "BOTTOMLEFT", x, (bal - g.yLo) / (g.yHi - g.yLo) * plot:GetHeight())
      hdot:Show()
    end
    GameTooltip:SetOwner(plot, "ANCHOR_CURSOR")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(GT.TimeText(t, true), 1, 0.82, 0)
    GameTooltip:AddDoubleLine("Gold", GT.Money(bal), 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Since range start", GT.Money(bal - g.pts[1][2], true), 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddLine("Right-click: add a note here", 0.5, 0.5, 0.5)
    GameTooltip:AddLine("Drag: pan    Wheel: zoom", 0.5, 0.5, 0.5)
    GameTooltip:Show()
  end)

  g:SetScript("OnSizeChanged", function(self) self:Refresh() end)
  g:SetScript("OnShow", function(self) self:Refresh() end)
  return g
end
