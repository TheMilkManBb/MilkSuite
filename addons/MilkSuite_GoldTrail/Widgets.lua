-- MilkSuite - GoldTrail module: small flat widget kit (plain textures only, so it works on any client)
local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local GT = Suite:Module("gold")
local W = {}
GT.W = W

W.BG      = { 0.05, 0.05, 0.07, 0.96 }
W.PANEL   = { 0.10, 0.10, 0.13, 0.95 }
W.EDGE    = { 0.55, 0.45, 0.20, 0.9 }
W.ACCENT  = { 1.00, 0.80, 0.25 }
W.DIM     = { 0.60, 0.60, 0.65 }

function W.Fill(frame, c, layer)
  local t = frame:CreateTexture(nil, layer or "BACKGROUND")
  t:SetAllPoints()
  t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  return t
end

-- 1px border made of four textures
function W.Border(frame, c)
  c = c or W.EDGE
  local function edge(p1, p2, horiz)
    local t = frame:CreateTexture(nil, "BORDER")
    t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    t:SetPoint(p1); t:SetPoint(p2)
    if horiz then t:SetHeight(1) else t:SetWidth(1) end
    return t
  end
  frame.borders = {
    edge("TOPLEFT", "TOPRIGHT", true), edge("BOTTOMLEFT", "BOTTOMRIGHT", true),
    edge("TOPLEFT", "BOTTOMLEFT", false), edge("TOPRIGHT", "BOTTOMRIGHT", false),
  }
end

function W.Panel(parent, title)
  local p = CreateFrame("Frame", nil, parent)
  W.Fill(p, W.PANEL)
  W.Border(p, { 0.25, 0.25, 0.3, 1 })
  if title then
    p.title = W.Label(p, title, "GameFontNormalSmall")
    p.title:SetPoint("TOPLEFT", 6, -5)
    p.title:SetTextColor(W.ACCENT[1], W.ACCENT[2], W.ACCENT[3])
  end
  return p
end

function W.Label(parent, text, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  fs:SetText(text or "")
  fs:SetJustifyH("LEFT")
  return fs
end

-- Flat button with hover and "selected" state
function W.Button(parent, text, w, h, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w or 80, h or 20)
  b.bg = W.Fill(b, { 0.16, 0.16, 0.2, 1 })
  W.Border(b, { 0.32, 0.32, 0.38, 1 })
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.text:SetPoint("CENTER")
  b.text:SetText(text or "")
  b:SetScript("OnEnter", function(self)
    if not self.selected then self.bg:SetColorTexture(0.24, 0.24, 0.3, 1) end
    if self.tip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    self:SetSelected(self.selected)
    GameTooltip:Hide()
  end)
  b:SetScript("OnClick", onClick)
  function b:SetSelected(on)
    self.selected = on
    if on then
      self.bg:SetColorTexture(0.45, 0.35, 0.08, 1)
      self.text:SetTextColor(1, 0.9, 0.5)
    else
      self.bg:SetColorTexture(0.16, 0.16, 0.2, 1)
      self.text:SetTextColor(1, 1, 1)
    end
  end
  function b:SetLabel(t) self.text:SetText(t) end
  return b
end

-- Checkbox: small box + label. get() returns bool, set(bool) stores it
function W.Check(parent, text, get, set, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(16, 16)
  W.Fill(b, { 0.12, 0.12, 0.15, 1 })
  W.Border(b, { 0.45, 0.45, 0.5, 1 })
  b.mark = b:CreateTexture(nil, "ARTWORK")
  b.mark:SetPoint("TOPLEFT", 3, -3); b.mark:SetPoint("BOTTOMRIGHT", -3, 3)
  b.mark:SetColorTexture(W.ACCENT[1], W.ACCENT[2], W.ACCENT[3], 1)
  b.label = W.Label(b, text)
  b.label:SetPoint("LEFT", b, "RIGHT", 6, 0)
  b:SetHitRectInsets(0, -(b.label:GetStringWidth() + 8), 0, 0)
  function b:Refresh() self.mark:SetShown(get() and true or false) end
  b:SetScript("OnClick", function(self)
    set(not get()); self:Refresh()
  end)
  if tip then
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(tip, 1, 1, 1, 1, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  b:Refresh()
  return b
end

-- Slider with label and live value text. fmt(v) formats the value.
function W.Slider(parent, text, minV, maxV, step, w, get, set, fmt)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(w, 34)
  holder.label = W.Label(holder, text)
  holder.label:SetPoint("TOPLEFT")
  holder.value = W.Label(holder, "", "GameFontNormalSmall")
  holder.value:SetPoint("TOPRIGHT")
  holder.value:SetJustifyH("RIGHT")

  local s = CreateFrame("Slider", nil, holder)
  s:SetOrientation("HORIZONTAL")
  s:SetPoint("BOTTOMLEFT", 0, 2); s:SetPoint("BOTTOMRIGHT", 0, 2)
  s:SetHeight(14)
  local track = s:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("LEFT"); track:SetPoint("RIGHT")
  track:SetHeight(4)
  track:SetColorTexture(0.25, 0.25, 0.3, 1)
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  local th = s:GetThumbTexture()
  if th then th:SetSize(28, 28) end
  s:SetMinMaxValues(minV, maxV)
  s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(true)
  s:SetScript("OnMouseWheel", function(self, d)
    self:SetValue(math.max(minV, math.min(maxV, self:GetValue() + d * step)))
  end)
  local busy
  s:SetScript("OnValueChanged", function(self, v)
    v = math.floor(v / step + 0.5) * step
    holder.value:SetText(fmt and fmt(v) or tostring(v))
    if not busy then set(v) end
  end)
  function holder:Refresh()
    busy = true
    s:SetValue(get())
    holder.value:SetText(fmt and fmt(get()) or tostring(get()))
    busy = false
  end
  holder.slider = s
  holder:Refresh()
  return holder
end

function W.Edit(parent, w, onEnter)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(w, 20)
  e:SetAutoFocus(false)
  e:ClearFocus()
  e:SetFontObject("ChatFontNormal")
  e:SetTextInsets(5, 5, 0, 0)
  W.Fill(e, { 0.02, 0.02, 0.03, 1 })
  W.Border(e, { 0.35, 0.35, 0.4, 1 })
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    if onEnter then onEnter(self:GetText()) end
  end)
  return e
end

-- Scrolling list of rows. makeRow(parent) builds a row; fill(row, item) fills it.
function W.List(parent, rowH, makeRow, fill)
  local l = CreateFrame("Frame", nil, parent)
  l.rows, l.items, l.offset = {}, {}, 0
  l:EnableMouseWheel(true)
  local bar = CreateFrame("Slider", nil, l)
  bar:SetOrientation("VERTICAL")
  bar:SetWidth(8)
  bar:SetPoint("TOPRIGHT", 0, 0); bar:SetPoint("BOTTOMRIGHT", 0, 0)
  local bt = bar:CreateTexture(nil, "BACKGROUND"); bt:SetAllPoints()
  bt:SetColorTexture(0.12, 0.12, 0.15, 1)
  bar:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
  local thumb = bar:GetThumbTexture()
  thumb:SetVertexColor(0.5, 0.42, 0.2, 1)
  thumb:SetSize(8, 30)
  bar:SetValueStep(1)
  bar:SetScript("OnValueChanged", function(self, v)
    v = math.floor(v + 0.5)
    if v ~= l.offset then l.offset = v; l:Refresh() end
  end)
  l.bar = bar
  l:SetScript("OnMouseWheel", function(self, d)
    local maxOff = math.max(0, #self.items - #self.rows)
    self.offset = math.max(0, math.min(maxOff, self.offset - d * 2))
    self:Refresh()
  end)
  function l:Layout()
    local n = math.max(1, math.floor(self:GetHeight() / rowH))
    for i = #self.rows + 1, n do
      local r = makeRow(self)
      r:SetHeight(rowH)
      r:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
      r:SetPoint("RIGHT", bar, "LEFT", -2, 0)
      self.rows[i] = r
    end
    for i = n + 1, #self.rows do self.rows[i]:Hide() end
    self.visible = n
  end
  function l:SetItems(items)
    self.items = items or {}
    self:Refresh()
  end
  function l:Refresh()
    if not self.visible then self:Layout() end
    local n = self.visible
    local maxOff = math.max(0, #self.items - n)
    if self.offset > maxOff then self.offset = maxOff end
    bar:SetMinMaxValues(0, maxOff)
    bar:SetValue(self.offset)
    bar:SetShown(maxOff > 0)
    for i = 1, n do
      local r, it = self.rows[i], self.items[i + self.offset]
      if it then fill(r, it, i + self.offset); r:Show() else r:Hide() end
    end
  end
  l:SetScript("OnSizeChanged", function(self) self:Layout(); self:Refresh() end)
  return l
end

-- Horizontal bar (for category breakdown / goal progress)
function W.Bar(parent, h)
  local b = CreateFrame("Frame", nil, parent)
  b:SetHeight(h or 6)
  W.Fill(b, { 0.15, 0.15, 0.18, 1 })
  b.fill = b:CreateTexture(nil, "ARTWORK")
  b.fill:SetPoint("TOPLEFT"); b.fill:SetPoint("BOTTOMLEFT")
  b.fill:SetColorTexture(1, 0.8, 0.2, 1)
  function b:SetPct(p, r, g, bb)
    p = math.max(0, math.min(1, p or 0))
    local w = self:GetWidth() * p
    self.fill:SetWidth(math.max(0.01, w))
    self.fill:SetShown(w > 0.5)
    if r then self.fill:SetColorTexture(r, g, bb, 1) end
  end
  return b
end
