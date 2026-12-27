-- MilkSuite - GoldTrail module: main window, tabs, minimap button, ticker and slash commands
local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local GT = Suite:Module("gold")
local W = GT.W

local UI = {}
GT.UI = UI

local function S() return GT.db.settings end

local function ClassColor(class)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if c then return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end
  return "|cffffffff"
end

-- a character's name with what tells two of the same name apart: level, class and realm
local function CharLabel(c, key)
  if c.all then return "|cffffd100All characters|r" end
  local bits = {}
  if c.level then bits[#bits + 1] = tostring(c.level) end
  if c.class then bits[#bits + 1] = c.class:sub(1, 1) .. c.class:sub(2):lower() end
  if c.realm and c.realm ~= "" then bits[#bits + 1] = c.realm end
  return ClassColor(c.class) .. (c.name or key) .. "|r |cff777777" .. table.concat(bits, " ") .. "|r"
end
UI.CharLabel = CharLabel

-- the ways to sort the character list, in the order the button steps through them
local SORTS = { gold = "gold", name = "name", class = "class", level = "level", recent = "recent" }
local SORT_ORDER = { "gold", "name", "class", "level", "recent" }
local function SortChars(items, how)
  local function name(x) return ((x.ch.name or x.key) .. " " .. (x.ch.realm or "")):lower() end
  local by = {
    gold = function(x, y) return (x.ch.money or 0) > (y.ch.money or 0) end,
    name = function(x, y) return name(x) < name(y) end,
    class = function(x, y) local a, b = x.ch.class or "~", y.ch.class or "~"; if a ~= b then return a < b end return name(x) < name(y) end,
    level = function(x, y) local a, b = x.ch.level or 0, y.ch.level or 0; if a ~= b then return a > b end return name(x) < name(y) end,
    recent = function(x, y) return (x.ch.lastSeen or 0) > (y.ch.lastSeen or 0) end,
  }
  local f = by[how] or by.gold
  table.sort(items, function(x, y) if f(x, y) then return true end if f(y, x) then return false end return x.key < y.key end)
end
UI.SortChars = SortChars

local function Refresh()
  if UI.frame and UI.frame:IsVisible() then UI.RefreshTab() end
  if UI.ticker then UI.RefreshTicker() end
end
GT.OnDataChanged = Refresh
GT.OnTick = Refresh

---------------------------------------------------------------------------
-- Shared pop-up menu
---------------------------------------------------------------------------
local menu
local function OpenMenu(anchor, items)
  if not menu then
    menu = CreateFrame("Frame", nil, UIParent)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    W.Fill(menu, { 0.06, 0.06, 0.08, 0.98 })
    W.Border(menu)
    menu:EnableMouse(true)
    menu.btns = {}
    menu:SetScript("OnShow", function(self) self.t = 0 end)
    menu:SetScript("OnUpdate", function(self, dt)
      self.t = (self.t or 0) + dt
      if self.t > 0.3 and not self:IsMouseOver() and IsMouseButtonDown() then self:Hide() end
    end)
  end
  for _, b in ipairs(menu.btns) do b:Hide() end
  local w = 200
  for i, it in ipairs(items) do
    local b = menu.btns[i]
    if not b then
      b = W.Button(menu, "", w - 8, 18)
      b.text:SetJustifyH("LEFT")
      b.text:ClearAllPoints(); b.text:SetPoint("LEFT", 6, 0); b.text:SetPoint("RIGHT", -6, 0)
      menu.btns[i] = b
    end
    b:SetWidth(w - 8)
    b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 19)
    b:SetLabel(it.text)
    b:SetSelected(it.checked)
    b:SetScript("OnClick", function() menu:Hide(); it.func() end)
    b:Show()
  end
  menu:SetSize(w, #items * 19 + 8)
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  menu:Show()
end

---------------------------------------------------------------------------
-- Note editor
---------------------------------------------------------------------------
local editor
function GT.OpenNoteEditor(note, t)
  if not editor then
    editor = CreateFrame("Frame", "MilkSuite_GoldNoteEditor", UIParent)
    editor:SetSize(360, 128)
    editor:SetPoint("CENTER", 0, 120)
    editor:SetFrameStrata("FULLSCREEN")   -- above the MilkSuite window
    editor:EnableMouse(true)
    editor:SetMovable(true)
    editor:RegisterForDrag("LeftButton")
    editor:SetScript("OnDragStart", editor.StartMoving)
    editor:SetScript("OnDragStop", editor.StopMovingOrSizing)
    Suite:Resizable(editor, "goldNote")
    W.Fill(editor, W.BG)
    W.Border(editor)
    editor.title = W.Label(editor, "", "GameFontNormal")
    editor.title:SetPoint("TOPLEFT", 10, -10)
    editor.sub = W.Label(editor, "", "GameFontDisableSmall")
    editor.sub:SetPoint("TOPLEFT", editor.title, "BOTTOMLEFT", 0, -3)
    editor.edit = W.Edit(editor, 340, function() editor.save:Click() end)
    editor.edit:SetPoint("TOPLEFT", 10, -48)
    editor.edit:SetMaxLetters(240)
    editor.save = W.Button(editor, "Save", 80, 22, function()
      local text = editor.edit:GetText()
      local n = editor.note
      if n then
        n.text = text
        if n.auto then
          -- your edit makes it your own note; that day won't get a new auto note
          local ch = GT.ViewChar()
          if ch.all then ch = ch.noteOwner[n] or GT.char end
          ch.autoDismissed = ch.autoDismissed or {}
          ch.autoDismissed[n.day] = true
          n.auto, n.day = nil, nil
        end
      else GT.AddNote(editor.t, text) end
      editor:Hide()
      Refresh()
    end)
    editor.save:SetPoint("BOTTOMLEFT", 10, 10)
    editor.del = W.Button(editor, "Delete", 80, 22, function()
      if editor.note then GT.DeleteNote(editor.note) end
      editor:Hide()
      Refresh()
    end)
    editor.del:SetPoint("LEFT", editor.save, "RIGHT", 6, 0)
    editor.cancel = W.Button(editor, "Cancel", 80, 22, function() editor:Hide() end)
    editor.cancel:SetPoint("BOTTOMRIGHT", -10, 10)
    editor.edit:SetScript("OnEscapePressed", function() editor:Hide() end)
    tinsert(UISpecialFrames, "MilkSuite_GoldNoteEditor")
  end
  local ch = GT.ViewChar()
  editor.note = note
  editor.t = note and note.t or t or GT.Now()
  local bal = note and note.g or GT.BalanceAt(ch, editor.t) or ch.money or 0
  editor.title:SetText(note and "Edit note" or "New note")
  editor.sub:SetText(GT.TimeText(editor.t, true) .. "   " .. GT.Money(bal) ..
    ((note and note.auto) and "   |cff999999(saving makes this your own note)|r" or ""))
  editor.edit:SetText(note and note.text or "")
  editor.del:SetShown(note ~= nil)
  editor:Show()
  editor.edit:SetFocus()
end

---------------------------------------------------------------------------
-- Stat row helper: label on the left, value on the right
---------------------------------------------------------------------------
local function StatRows(panel, labels, top, rowH)
  local rows = {}
  for i, text in ipairs(labels) do
    local l = W.Label(panel, text)
    l:SetPoint("TOPLEFT", 8, -top - (i - 1) * rowH)
    l:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3])
    local v = W.Label(panel, "", "GameFontHighlightSmall")
    v:SetPoint("TOPRIGHT", -8, -top - (i - 1) * rowH)
    v:SetJustifyH("RIGHT")
    rows[i] = v
  end
  return rows
end

---------------------------------------------------------------------------
-- Summary tab
---------------------------------------------------------------------------
local function BuildSummary(page)
  local P = {}
  local colW = 350

  local per = W.Panel(page, "This period")
  per:SetPoint("TOPLEFT", 0, 0)
  per:SetSize(colW, 194)
  P.perTitle = per.title
  P.per = StatRows(per, {
    "Net change", "Gained", "Spent / lost", "Net gold per played hour",
    "Earned per played hour (gains only)", "Played time in period",
    "Gold at period start", "Transactions", "Top item sold",
  }, 24, 18)

  local ses = W.Panel(page, "This session (a /reload keeps the session)")
  ses:SetPoint("TOPLEFT", per, "BOTTOMLEFT", 0, -6)
  ses:SetSize(colW, 84)
  P.ses = StatRows(ses, { "Session length / played", "Net change", "Net gold per played hour" }, 24, 18)

  local chars = W.Panel(page, "Characters")
  P.sort = W.Button(chars, "", 110, 16, function()
    local cur = S().charSort or "gold"
    for i, v in ipairs(SORT_ORDER) do if v == cur then S().charSort = SORT_ORDER[i % #SORT_ORDER + 1] break end end
    UI.RefreshTab()
  end)
  P.sort:SetPoint("TOPRIGHT", -108, -3)
  P.sort.tip = "Click to sort the list another way. Click a character to view them."
  chars:SetPoint("TOPLEFT", ses, "BOTTOMLEFT", 0, -6)
  chars:SetPoint("BOTTOM", page, "BOTTOM", 0, 0)
  chars:SetWidth(colW)
  P.total = W.Label(chars, "", "GameFontNormalSmall")
  P.total:SetPoint("TOPRIGHT", -8, -5)
  P.total:SetJustifyH("RIGHT")
  local list = W.List(chars, 16, function(parent)
    local r = CreateFrame("Button", nil, parent)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.07)
    r.sel = W.Fill(r, { 0.45, 0.35, 0.08, 0.35 })
    r.name = W.Label(r, ""); r.name:SetPoint("LEFT", 4, 0); r.name:SetWidth(160); r.name:SetJustifyH("LEFT")
    r.net = W.Label(r, ""); r.net:SetPoint("RIGHT", -110, 0); r.net:SetJustifyH("RIGHT")
    r.gold = W.Label(r, ""); r.gold:SetPoint("RIGHT", -2, 0); r.gold:SetJustifyH("RIGHT")
    r:SetScript("OnClick", function(self) GT.viewKey = self.key; UI.RefreshTab() end)
    return r
  end, function(r, it)
    r.key = it.key
    r.name:SetText(CharLabel(it.ch, it.key))
    r.net:SetText(GT.Money(it.net, true, true))
    r.gold:SetText(GT.Money(it.ch.money or 0, false, true))
    r.sel:SetShown(it.key == GT.viewKey)
  end)
  list:SetPoint("TOPLEFT", 4, -22)
  list:SetPoint("BOTTOMRIGHT", -4, 4)
  P.chars = list

  -- right column
  local br = W.Panel(page, "Where it came from / where it went (this period)")
  br:SetPoint("TOPLEFT", per, "TOPRIGHT", 8, 0)
  br:SetPoint("RIGHT", page, "RIGHT", 0, 0)
  br:SetHeight(266)
  P.cats = {}
  for i, c in ipairs(GT.CATS) do
    local y = -24 - (i - 1) * 18
    local name = W.Label(br, c.name)
    name:SetPoint("TOPLEFT", 8, y)
    name:SetWidth(90)
    local gain = W.Bar(br, 5); gain:SetPoint("TOPLEFT", 100, y - 2); gain:SetWidth(70)
    local loss = W.Bar(br, 5); loss:SetPoint("TOPLEFT", 100, y - 8); loss:SetWidth(70)
    local val = W.Label(br, "")
    val:SetPoint("TOPRIGHT", -8, y)
    val:SetJustifyH("RIGHT")
    P.cats[i] = { name = name, gain = gain, loss = loss, val = val, key = c.key }
  end

  local goal = W.Panel(page, "Gold goal")
  goal:SetPoint("TOPLEFT", br, "BOTTOMLEFT", 0, -6)
  goal:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  local gl = W.Label(goal, "Goal (gold):")
  gl:SetPoint("TOPLEFT", 8, -26)
  P.goalEdit = W.Edit(goal, 90, function(text)
    local n = tonumber((text or ""):gsub("[^%d%.]", ""))
    S().goal = n and math.floor(n * 10000) or 0
    UI.RefreshTab()
  end)
  P.goalEdit:SetPoint("LEFT", gl, "RIGHT", 6, 0)
  local hint = W.Label(goal, "Enter to save, 0 to turn off", "GameFontDisableSmall")
  hint:SetPoint("LEFT", P.goalEdit, "RIGHT", 6, 0)
  P.goalBar = W.Bar(goal, 10)
  P.goalBar:SetPoint("TOPLEFT", 8, -54)
  P.goalBar:SetPoint("RIGHT", goal, "RIGHT", -8, 0)
  P.goalText = W.Label(goal, "")
  P.goalText:SetPoint("TOPLEFT", P.goalBar, "BOTTOMLEFT", 0, -6)
  P.goalText:SetPoint("RIGHT", goal, "RIGHT", -8, 0)
  P.goalText2 = W.Label(goal, "", "GameFontDisableSmall")
  P.goalText2:SetPoint("TOPLEFT", P.goalText, "BOTTOMLEFT", 0, -4)
  P.goalText2:SetPoint("RIGHT", goal, "RIGHT", -8, 0)

  function page:Refresh()
    local ch = GT.ViewChar()
    local tNow = GT.Now()
    local st = GT.Stats(ch, GT.PeriodStart(tNow), tNow)
    P.perTitle:SetText("This period: " .. GT.PeriodLabel())
    local v = P.per
    v[1]:SetText(GT.Money(st.net, true))
    v[2]:SetText("|cff55ff55" .. GT.Money(st.gains) .. "|r")
    v[3]:SetText("|cffff5555" .. GT.Money(-st.losses) .. "|r")
    v[4]:SetText(st.gph and GT.Money(st.gph, true) or "|cff777777needs 1m played|r")
    v[5]:SetText(st.earnph and GT.Money(st.earnph) or "|cff777777-|r")
    v[6]:SetText(GT.Duration(st.active) .. ((ch == GT.char and not GT.IsCounting()) and " |cffffaa00(paused: AFK)|r" or ""))
    v[7]:SetText(st.startBalance and GT.Money(st.startBalance) or "|cff777777before tracking|r")
    v[8]:SetText(tostring(st.count))
    local top = GT.ItemSales(ch, st.a, st.b + 1)[1]
    if top then
      v[9]:SetText((top.link or top.name) .. " " .. GT.Money(top.total, false, true) ..
        " |cff999999" .. (top.ah > 0 and top.vendor > 0 and "AH + vendor" or (top.ah > 0 and "AH" or "vendor")) .. "|r")
    else
      v[9]:SetText("|cff777777none yet|r")
    end

    if ch == GT.char then
      local ss = GT.SessionStart()
      local sst = GT.Stats(ch, ss, tNow)
      P.ses[1]:SetText(GT.Duration(tNow - ss) .. " / " .. GT.Duration(sst.active))
      P.ses[2]:SetText(GT.Money(sst.net, true))
      P.ses[3]:SetText(sst.gph and GT.Money(sst.gph, true) or "|cff777777-|r")
    else
      P.ses[1]:SetText("|cff777777viewing another character|r")
      P.ses[2]:SetText(ch.lastSeen and ("last seen " .. GT.TimeText(ch.lastSeen, true)) or "")
      P.ses[3]:SetText("")
    end

    -- categories
    local maxV = 1
    for _, c in pairs(st.cats) do maxV = math.max(maxV, c.gain, -c.loss) end
    for _, row in ipairs(P.cats) do
      local c = st.cats[row.key]
      local col = GT.CAT_BY_KEY[row.key].color
      if c then
        row.gain:SetPct(c.gain / maxV, 0.3, 0.9, 0.35)
        row.loss:SetPct(-c.loss / maxV, 0.9, 0.3, 0.3)
        local parts = {}
        if c.gain > 0 then parts[#parts + 1] = "|cff55ff55+" .. GT.Money(c.gain, false, true) .. "|r" end
        if c.loss < 0 then parts[#parts + 1] = "|cffff5555-" .. GT.Money(-c.loss, false, true) .. "|r" end
        row.val:SetText(table.concat(parts, "  ") .. "  |cff777777x" .. c.n .. "|r")
        row.name:SetTextColor(col[1], col[2], col[3])
      else
        row.gain:SetPct(0); row.loss:SetPct(0)
        row.val:SetText("|cff555555-|r")
        row.name:SetTextColor(0.4, 0.4, 0.4)
      end
    end

    -- characters
    local items, total = {}, 0
    for key, c in pairs(GT.db.chars) do
      local cs = GT.Stats(c, GT.PeriodStart(tNow), tNow)
      items[#items + 1] = { key = key, ch = c, net = cs.net }
      total = total + (c.money or 0)
    end
    SortChars(items, S().charSort)
    local all = GT.AllChars()
    table.insert(items, 1, { key = GT.ALL, ch = all, net = GT.Stats(all, GT.PeriodStart(tNow), tNow).net })
    P.chars:SetItems(items)
    P.sort:SetLabel("Sort: " .. (SORTS[S().charSort] or SORTS.gold))
    P.total:SetText("Total: " .. GT.Money(total, false, true))

    -- goal
    local goalC = S().goal or 0
    if not P.goalEdit:HasFocus() then
      P.goalEdit:SetText(goalC > 0 and tostring(math.floor(goalC / 10000)) or "")
    end
    local money = ch.money or 0
    if goalC > 0 then
      P.goalBar:SetPct(money / goalC, 1, 0.8, 0.2)
      local left = goalC - money
      if left <= 0 then
        P.goalText:SetText("|cff55ff55Goal reached!|r  " .. GT.Money(money) .. " of " .. GT.Money(goalC))
        P.goalText2:SetText("")
      else
        P.goalText:SetText(string.format("%d%%  -  %s to go", math.floor(money / goalC * 100), GT.Money(left)))
        if st.gph and st.gph > 0 then
          P.goalText2:SetText("About " .. GT.Duration(left / st.gph * 3600) .. " of play at this period's rate")
        else
          P.goalText2:SetText("No estimate yet: this period's rate isn't positive")
        end
      end
    else
      P.goalBar:SetPct(0)
      P.goalText:SetText("|cff777777Set a goal to see progress and an estimate.|r")
      P.goalText2:SetText("")
    end
  end
end

---------------------------------------------------------------------------
-- Graph tab
---------------------------------------------------------------------------
local RANGES = {
  { "1h", 1 }, { "6h", 6 }, { "12h", 12 }, { "24h", 24 }, { "3d", 72 },
  { "7d", 168 }, { "30d", 720 }, { "All", 0 },
}

local function BuildGraphTab(page)
  local graph
  local btns = {}
  local slider

  local function SyncControls()
    local h = S().graphHours
    for _, b in ipairs(btns) do b:SetSelected(math.abs(b.hours - h) < 0.01) end
    if slider then slider:Refresh() end
  end

  local x = 0
  for i, r in ipairs(RANGES) do
    local b = W.Button(page, r[1], 40, 20, function(self)
      S().graphHours = self.hours
      graph.viewOffset = 0
      SyncControls()
      graph:Refresh()
    end)
    b.hours = r[2]
    b:SetPoint("TOPLEFT", x, 0)
    x = x + 43
    btns[i] = b
  end
  local nowB = W.Button(page, "Jump to now", 90, 20, function()
    graph.viewOffset = 0; graph:Refresh()
  end)
  nowB:SetPoint("TOPLEFT", x + 6, 0)
  nowB.tip = "Clears any panning so the right edge is the current time."
  local noteB = W.Button(page, "+ Note now", 90, 20, function() GT.OpenNoteEditor(nil, GT.Now()) end)
  noteB:SetPoint("TOPRIGHT", 0, 0)
  noteB.tip = "Add a note at the current time. You can also right-click anywhere on the graph."

  slider = W.Slider(page, "Look back (hours)", 1, 720, 1, 250,
    function() local h = S().graphHours; return h == 0 and 720 or math.max(1, h) end,
    function(v) S().graphHours = v; graph.viewOffset = 0; SyncControls(); graph:Refresh() end,
    function(v)
      local h = S().graphHours
      if h == 0 then return "everything" end
      return GT.Duration(h * 3600)
    end)
  slider:SetPoint("TOPLEFT", 0, -26)

  local c1 = W.Check(page, "Played time only",
    function() return S().graphPlayedAxis end,
    function(v) S().graphPlayedAxis = v; graph:Refresh() end,
    "Squeeze out time you were logged off or AFK, so the line only covers time you actually played.")
  c1:SetPoint("TOPLEFT", 270, -36)
  local c2 = W.Check(page, "Show notes",
    function() return S().graphNotes end,
    function(v) S().graphNotes = v; graph:Refresh() end)
  c2:SetPoint("TOPLEFT", 400, -36)
  local c3 = W.Check(page, "Shade offline time",
    function() return S().graphOffline end,
    function(v) S().graphOffline = v; graph:Refresh() end,
    "Darkens stretches where you were logged off (5 minutes or more).")
  c3:SetPoint("TOPLEFT", 510, -36)

  graph = GT.CreateGraph(page)
  graph:SetPoint("TOPLEFT", 0, -66)
  graph:SetPoint("BOTTOMRIGHT", 0, 40)
  graph.onZoom = SyncControls

  local info = W.Panel(page)
  info:SetPoint("TOPLEFT", graph, "BOTTOMLEFT", 0, -4)
  info:SetPoint("BOTTOMRIGHT", 0, 0)
  local l1 = W.Label(info, ""); l1:SetPoint("TOPLEFT", 8, -5); l1:SetPoint("RIGHT", -8, 0)
  local l2 = W.Label(info, ""); l2:SetPoint("TOPLEFT", 8, -19); l2:SetPoint("RIGHT", -8, 0)
  graph.onRefresh = function(i)
    local range = GT.TimeText(i.a, true) .. "  to  " ..
      ((i.b >= GT.Now() - 5) and "now" or GT.TimeText(i.b, true))
    if not i.startBal then
      l1:SetText("|cffaaaaaaRange:|r " .. range); l2:SetText("")
      return
    end
    l1:SetText("|cffaaaaaaRange:|r " .. range .. "    |cffaaaaaaPlayed:|r " .. GT.Duration(i.played) ..
      (i.playedAxis and "  |cffffd100(played-time axis)|r" or ""))
    local gph = i.played >= 60 and (i.net / (i.played / 3600)) or nil
    l2:SetText(string.format("|cffaaaaaaStart|r %s   |cffaaaaaaEnd|r %s   |cffaaaaaaChange|r %s   |cffaaaaaaHigh|r %s   |cffaaaaaaLow|r %s%s",
      GT.Money(i.startBal, false, true), GT.Money(i.endBal, false, true), GT.Money(i.net, true, true),
      GT.Money(i.high, false, true), GT.Money(i.low, false, true),
      gph and ("   |cffaaaaaaPer hr|r " .. GT.Money(gph, true, true)) or ""))
  end

  function page:Refresh()
    SyncControls()
    graph:Refresh()
  end
  UI.graph = graph
end

---------------------------------------------------------------------------
-- Notes tab
---------------------------------------------------------------------------
local function BuildNotes(page)
  local quick = W.Edit(page, 480, function(text)
    if text and text ~= "" then GT.AddNote(GT.Now(), text) end
  end)
  quick:SetPoint("TOPLEFT", 0, 0)
  local add = W.Button(page, "Add note now", 110, 20, function()
    local text = quick:GetText()
    if text ~= "" then GT.AddNote(GT.Now(), text); quick:SetText("")
    else GT.OpenNoteEditor(nil, GT.Now()) end
  end)
  add:SetPoint("LEFT", quick, "RIGHT", 6, 0)
  local tip = W.Label(page, "Notes are saved and show as pins on the graph. Right-click the graph to add one at any time.", "GameFontDisableSmall")
  tip:SetPoint("TOPLEFT", quick, "BOTTOMLEFT", 0, -6)

  local hdr = W.Panel(page)
  hdr:SetPoint("TOPLEFT", 0, -44); hdr:SetPoint("RIGHT", 0, 0); hdr:SetHeight(18)
  local function H(text, x) local l = W.Label(hdr, text, "GameFontNormalSmall"); l:SetPoint("LEFT", x, 0) end
  H("When", 6); H("Gold then", 140); H("Note", 260)

  local list = W.List(page, 20, function(parent)
    local r = CreateFrame("Button", nil, parent)
    local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.07)
    r.when = W.Label(r, ""); r.when:SetPoint("LEFT", 6, 0)
    r.gold = W.Label(r, ""); r.gold:SetPoint("LEFT", 140, 0)
    r.text = W.Label(r, ""); r.text:SetPoint("LEFT", 260, 0); r.text:SetPoint("RIGHT", -60, 0)
    r.text:SetWordWrap(false)
    r.del = W.Button(r, "Delete", 50, 16, function(self) GT.DeleteNote(self:GetParent().note); Refresh() end)
    r.del:SetPoint("RIGHT", -2, 0)
    r:SetScript("OnClick", function(self) GT.OpenNoteEditor(self.note) end)
    return r
  end, function(r, n)
    r.note = n
    r.when:SetText(GT.TimeText(n.t, true))
    r.gold:SetText(n.g and GT.Money(n.g, false, true) or "")
    r.text:SetText((n.auto and "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12|t " or "") .. (n.text ~= "" and n.text or "|cff777777(empty)|r"))
  end)
  list:SetPoint("TOPLEFT", 0, -64)
  list:SetPoint("BOTTOMRIGHT", 0, 0)

  function page:Refresh()
    local ch = GT.ViewChar()
    local items = {}
    for i = #ch.notes, 1, -1 do items[#items + 1] = ch.notes[i] end
    list:SetItems(items)
  end
end

---------------------------------------------------------------------------
-- History tab
---------------------------------------------------------------------------
local function BuildHistory(page)
  local COLS = { { "Day", 6 }, { "Gained", 120 }, { "Spent", 230 }, { "Net", 340 },
                 { "Played", 450 }, { "Net / hr", 520 }, { "Gold at end", 620 } }
  local hdr = W.Panel(page)
  hdr:SetPoint("TOPLEFT", 0, 0); hdr:SetPoint("RIGHT", 0, 0); hdr:SetHeight(18)
  for _, c in ipairs(COLS) do
    local l = W.Label(hdr, c[1], "GameFontNormalSmall"); l:SetPoint("LEFT", c[2], 0)
  end
  local note = W.Label(page, "", "GameFontDisableSmall")
  note:SetPoint("BOTTOMLEFT", 0, 0)
  local list = W.List(page, 18, function(parent)
    local r = CreateFrame("Frame", nil, parent)
    local hl = W.Fill(r, { 1, 1, 1, 0.03 }); r.stripe = hl
    r.cols = {}
    for i, c in ipairs(COLS) do
      local l = W.Label(r, ""); l:SetPoint("LEFT", c[2], 0); r.cols[i] = l
    end
    return r
  end, function(r, st, idx)
    r.stripe:SetShown(idx % 2 == 0)
    local c = r.cols
    c[1]:SetText(date("%a %b %d", st.dayStart))
    c[2]:SetText("|cff55ff55" .. GT.Money(st.gains, false, true) .. "|r")
    c[3]:SetText("|cffff5555" .. GT.Money(-st.losses, false, true) .. "|r")
    c[4]:SetText(GT.Money(st.net, true, true))
    c[5]:SetText(GT.Duration(st.active))
    c[6]:SetText(st.gph and GT.Money(st.gph, true, true) or "|cff777777-|r")
    c[7]:SetText(st.endBalance and GT.Money(st.endBalance, false, true) or "")
  end)
  list:SetPoint("TOPLEFT", 0, -20)
  list:SetPoint("BOTTOMRIGHT", 0, 16)

  function page:Refresh()
    local s = S()
    list:SetItems(GT.DailyRows(GT.ViewChar(), s.retentionDays))
    if s.periodMode == "daily" then
      note:SetText(string.format("Days split at your reset time (%s). Only days with activity are listed.", GT.TimeText(GT.PeriodStart())))
    else
      note:SetText("Days split at midnight. Only days with activity are listed.")
    end
  end
end

---------------------------------------------------------------------------
-- Settings tab
---------------------------------------------------------------------------
local function BuildSettings(page)
  local controls = {}
  local function add(c) controls[#controls + 1] = c; return c end

  local left = W.Panel(page, "Tracking")
  left:SetPoint("TOPLEFT", 0, 0); left:SetPoint("BOTTOM", 0, 30); left:SetWidth(340)
  local right = W.Panel(page, "Graph look")
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0); right:SetPoint("BOTTOMRIGHT", 0, 30)

  -- period mode
  local ml = W.Label(left, "Period:"); ml:SetPoint("TOPLEFT", 10, -26)
  local rollB, dailyB
  local function SyncMode()
    rollB:SetSelected(S().periodMode == "rolling")
    dailyB:SetSelected(S().periodMode == "daily")
  end
  local function RebuildAuto() GT.ClearAutoNotes(GT.char); GT.UpdateAutoNotes(GT.char, false) end
  rollB = W.Button(left, "Rolling window", 110, 20, function() S().periodMode = "rolling"; RebuildAuto(); SyncMode(); Refresh() end)
  rollB:SetPoint("LEFT", ml, "RIGHT", 8, 0)
  rollB.tip = "Always shows the last N hours (default 24). Nothing ever resets; old gold just slides out."
  dailyB = W.Button(left, "Daily reset", 90, 20, function() S().periodMode = "daily"; RebuildAuto(); SyncMode(); Refresh() end)
  dailyB:SetPoint("LEFT", rollB, "RIGHT", 4, 0)
  dailyB.tip = "Starts fresh once a day at the hour you choose below."
  add({ Refresh = SyncMode })

  local y = -54
  local function place(c, h) c:SetPoint("TOPLEFT", 10, y); y = y - (h or 40); return add(c) end
  place(W.Slider(left, "Rolling window length", 1, 72, 1, 316,
    function() return S().periodHours end, function(v) S().periodHours = v; Refresh() end,
    function(v) return v .. " hours" end))
  place(W.Slider(left, "Daily reset time", 0, 23, 1, 316,
    function() return S().resetHour end, function(v) S().resetHour = v; if S().periodMode == "daily" then RebuildAuto() end; Refresh() end,
    function(v) return S().clock24 and string.format("%02d:00", v) or (((v + 11) % 12 + 1) .. (v < 12 and " AM" or " PM")) end))
  place(W.Slider(left, "Keep history for", 7, 365, 1, 316,
    function() return S().retentionDays end, function(v) S().retentionDays = v end,
    function(v) return v .. " days" end))
  place(W.Check(left, "Pause played time while AFK",
    function() return S().pauseAFK end, function(v) S().pauseAFK = v; GT.Heartbeat() end,
    "While you're flagged AFK, the clock for gold per hour stops."), 22)
  place(W.Check(left, "24-hour clock", function() return S().clock24 end,
    function(v) S().clock24 = v; Refresh() end), 22)
  place(W.Check(left, "Compact gold (hide silver and copper above 1 gold)",
    function() return S().compactMoney end, function(v) S().compactMoney = v; Refresh() end), 22)
  place(W.Check(left, "Coin minimap button", function() return S().minimap end,
    function(v) S().minimap = v; UI.UpdateMinimap() end,
    "GoldTrail's own minimap button. The MilkSuite button opens this tab too. The General tab's \"module minimap buttons\" setting turns every module's own button on or off at once."), 22)
  place(W.Check(left, "Mini ticker on screen", function() return S().ticker end,
    function(v) S().ticker = v; UI.UpdateTicker() end), 22)
  do
    local b = W.Button(left, "", 300, 22, function() UI.CycleTicker() end)
    local function label() b:SetLabel("Ticker shows: " .. (UI.TICKER_SHOW_TEXT[S().tickerShow] or UI.TICKER_SHOW_TEXT.net)) end
    label()
    b:SetPoint("TOPLEFT", 30, y); y = y - 28
    add({ Refresh = label })
  end
  place(W.Check(left, "Lock ticker in place", function() return S().tickerLocked end,
    function(v) S().tickerLocked = v; UI.UpdateTicker() end), 22)
  place(W.Check(left, "Auto note at each day's high (top item sold)",
    function() return S().autoNotes end,
    function(v)
      S().autoNotes = v
      if v then GT.UpdateAutoNotes(GT.char, false) else GT.ClearAutoNotes(GT.char) end
      Refresh()
    end,
    "Pins a star on the graph at each day's highest gold, naming the item that made you the most that day and whether it sold on the Auction House or to a vendor."), 22)
  place(W.Check(left, "...also on days with no item sales",
    function() return S().autoNotesNoSales end,
    function(v) S().autoNotesNoSales = v; RebuildAuto(); Refresh() end), 22)
  place(W.Check(left, "Last Auction House sale on item tooltips",
    function() return S().ahTooltip end, function(v) S().ahTooltip = v end,
    "Items one of your characters sold on the Auction House show \"Last sold on AH\" and the price each (after the Auction House's cut). Items never sold there show nothing."), 22)
  place(W.Check(left, "...with the date", function() return S().ahTooltipDate end,
    function(v) S().ahTooltipDate = v end, "Turn off for a shorter line."), 22)
  place(W.Check(left, "...with which character sold it", function() return S().ahTooltipChar end,
    function(v) S().ahTooltipChar = v end, "Names the character when it wasn't the one you're on. Turn off for a shorter line."), 22)

  -- graph look
  local cl = W.Label(right, "Line color:"); cl:SetPoint("TOPLEFT", 10, -26)
  local colorBtns = {}
  local function SyncColors()
    for _, b in ipairs(colorBtns) do b:SetSelected(S().lineColor == b.key) end
  end
  local px = 80
  for _, key in ipairs(GT.LINE_COLOR_ORDER) do
    local c = GT.LINE_COLORS[key]
    local b = W.Button(right, "", 22, 16, function(self) S().lineColor = self.key; SyncColors() end)
    local sw = b:CreateTexture(nil, "ARTWORK")
    sw:SetPoint("TOPLEFT", 4, -4); sw:SetPoint("BOTTOMRIGHT", -4, 4)
    sw:SetColorTexture(c[1], c[2], c[3], 1)
    b.key = key
    b:SetPoint("TOPLEFT", px, -24)
    px = px + 26
    colorBtns[#colorBtns + 1] = b
  end
  add({ Refresh = SyncColors })

  local ry = -50
  local function rplace(c, h) c:SetPoint("TOPLEFT", 10, ry); ry = ry - (h or 40); return add(c) end
  rplace(W.Slider(right, "Line thickness", 1, 6, 1, 330,
    function() return S().lineThickness end, function(v) S().lineThickness = v end))

  local il = W.Label(right, "Picture at the end of the line:")
  il:SetPoint("TOPLEFT", 10, ry); ry = ry - 16
  local iconBtns = {}
  local function SyncIcons()
    local custom = GT.ResolveIcon(S().endIconCustom)
    for _, b in ipairs(iconBtns) do b:SetSelected(not custom and S().endIcon == b.icon) end
  end
  for i, ic in ipairs(GT.END_ICONS) do
    local b = W.Button(right, "", 28, 28, function(self)
      S().endIcon = self.icon; S().endIconCustom = ""
      UI.iconEdit:SetText(""); SyncIcons()
    end)
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetPoint("TOPLEFT", 3, -3); t:SetPoint("BOTTOMRIGHT", -3, 3)
    GT.SetIcon(t, ic, GT.char)
    b.icon = ic
    b.tip = ic == "portrait" and "Your character's portrait" or ic:match("([^\\]+)$")
    local col, row = (i - 1) % 9, math.floor((i - 1) / 9)
    b:SetPoint("TOPLEFT", 10 + col * 31, ry - row * 31)
    iconBtns[i] = b
  end
  ry = ry - 31 * math.ceil(#GT.END_ICONS / 9) - 4
  add({ Refresh = SyncIcons })

  local cl2 = W.Label(right, "Or your own:"); cl2:SetPoint("TOPLEFT", 10, ry - 4)
  UI.iconEdit = W.Edit(right, 160, function(text) S().endIconCustom = text; SyncIcons() end)
  UI.iconEdit:SetPoint("LEFT", cl2, "RIGHT", 6, 0)
  UI.iconEdit:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Your own picture", 1, 0.82, 0)
    GameTooltip:AddLine("Type an icon name (INV_Misc_Gem_Ruby_01), a texture file ID, a full path, or the name of a picture you put in Interface\\AddOns\\MilkSuite\\Media\\GoldTrail (32-bit TGA, sides a power of two such as 64x64). Press Enter.", 1, 1, 1, true)
    GameTooltip:AddLine("Pictures added to the Media folder need a full game restart.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  UI.iconEdit:SetScript("OnLeave", function() GameTooltip:Hide() end)
  UI.iconEdit:HookScript("OnEditFocusLost", function(self) self:SetText(S().endIconCustom or "") end)
  add({ Refresh = function() if not UI.iconEdit:HasFocus() then UI.iconEdit:SetText(S().endIconCustom or "") end end })
  local preview = right:CreateTexture(nil, "ARTWORK")
  preview:SetSize(24, 24)
  preview:SetPoint("LEFT", UI.iconEdit, "RIGHT", 8, 0)
  add({ Refresh = function() GT.SetIcon(preview, GT.CurrentEndIcon(), GT.char) end })
  ry = ry - 30

  rplace(W.Slider(right, "Picture size", 12, 64, 2, 330,
    function() return S().endIconSize end, function(v) S().endIconSize = v end,
    function(v) return v .. " px" end))
  rplace(W.Check(right, "Pulsing glow", function() return S().endIconPulse end,
    function(v) S().endIconPulse = v end), 22)
  rplace(W.Check(right, "Round picture", function() return S().endIconRound end,
    function(v) S().endIconRound = v end), 22)

  -- danger zone
  local confirm
  local reset = W.Button(page, "Reset this character's data", 180, 22, nil)
  reset:SetPoint("BOTTOMLEFT", 0, 0)
  reset.tip = "Clears gold history and played time for the character you're viewing. Notes are kept. Click twice to confirm."
  reset:SetScript("OnClick", function(self)
    if GT.viewKey == GT.ALL then self:SetLabel("Pick one character first"); return end
    if confirm == GT.viewKey then
      GT.ResetChar(GT.viewKey); confirm = nil; self:SetLabel("Reset this character's data")
    else
      confirm = GT.viewKey; self:SetLabel("|cffff5555Click again to confirm|r")
    end
  end)
  local ver = W.Label(page, "GoldTrail " .. GT.VERSION .. "   /gold help", "GameFontDisableSmall")
  ver:SetPoint("BOTTOMRIGHT", 0, 4)

  function page:Refresh()
    for _, c in ipairs(controls) do c:Refresh() end
    if confirm ~= GT.viewKey then confirm = nil; reset:SetLabel("Reset this character's data") end
  end
end

---------------------------------------------------------------------------
-- Main frame
---------------------------------------------------------------------------
local TABS = {
  { "Summary", BuildSummary }, { "Graph", BuildGraphTab }, { "Notes", BuildNotes },
  { "History", BuildHistory }, { "Settings", BuildSettings },
}

-- MilkSuite: the tabs are built inside the GoldTrail tab of the MilkSuite
-- window instead of a window of their own.
function GT.BuildPage(root)
  if UI.frame then return end

  -- tabs
  UI.tabs, UI.pages = {}, {}
  local tx = 0
  for i, t in ipairs(TABS) do
    local b = W.Button(root, t[1], 76, 22, function() UI.SelectTab(i) end)
    b:SetPoint("TOPLEFT", tx, 0)
    tx = tx + 80
    UI.tabs[i] = b
    local page = CreateFrame("Frame", nil, root)
    page:SetPoint("TOPLEFT", 0, -30)
    page:SetPoint("BOTTOMRIGHT", 0, 0)
    page:Hide()
    t[2](page)
    UI.pages[i] = page
  end

  UI.charBtn = W.Button(root, "", 150, 22, function(self)
    local items = {}
    local list = {}
    for k, c in pairs(GT.db.chars) do list[#list + 1] = { key = k, ch = c } end
    SortChars(list, S().charSort)
    table.insert(list, 1, { key = GT.ALL, ch = { all = true } })
    for _, it in ipairs(list) do
      local k = it.key
      items[#items + 1] = {
        text = CharLabel(it.ch, k),
        checked = k == GT.viewKey,
        func = function() GT.viewKey = k; UI.RefreshTab() end,
      }
    end
    OpenMenu(self, items)
  end)
  UI.charBtn:SetPoint("TOPRIGHT", 0, 0)
  UI.charBtn.tip = "Pick which character to view"

  UI.gold = W.Label(root, "", "GameFontHighlight")
  UI.gold:SetPoint("RIGHT", UI.charBtn, "LEFT", -10, 0)
  UI.gold:SetJustifyH("RIGHT")

  -- "Tracking" / "Paused (AFK)" goes in the MilkSuite tab header, left of /gold
  local header = root:GetParent() or root
  local status = W.Label(header, "", "GameFontDisableSmall")
  status:SetPoint("TOPRIGHT", header, "TOPRIGHT", -46, -28)
  status:SetJustifyH("RIGHT")
  UI.status = status

  root:SetScript("OnShow", function() UI.RefreshTab() end)
  UI.frame = root
  UI.SelectTab(S().lastTab or 1)
end

function UI.SelectTab(i)
  UI.current = i
  S().lastTab = i
  for j, p in ipairs(UI.pages) do
    p:SetShown(j == i)
    UI.tabs[j]:SetSelected(j == i)
  end
  UI.RefreshTab()
end

function UI.RefreshTab()
  if not UI.frame or not GT.db then return end
  local ch = GT.ViewChar()
  UI.gold:SetText(GT.Money(ch.money or 0))
  UI.charBtn:SetLabel((ch.all and "|cffffd100All characters|r" or ClassColor(ch.class) .. (ch.name or "?") .. "|r") .. "  v")
  if not GT.IsEnabled() then
    UI.status:SetText("|cffff5555Off|r")
  elseif ch == GT.char then
    UI.status:SetText(GT.IsCounting() and "|cff55ff55Tracking|r" or "|cffffaa00Paused (AFK)|r")
  elseif ch.all then
    UI.status:SetText("|cffaaaaaaAll characters, added up|r")
  else
    UI.status:SetText("|cffaaaaaaViewing an alt|r")
  end
  local p = UI.pages[UI.current]
  if p and p.Refresh then p:Refresh() end
end

function UI.Toggle(tab)
  if tab then
    Suite:Open("gold")
    if UI.frame then UI.SelectTab(tab) end
  else
    Suite:Toggle("gold")
  end
end

---------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------
function UI.UpdateMinimap()
  local s = S()
  if not s.minimap or not GT.IsEnabled() then
    if UI.mini then UI.mini:Hide() end
    return
  end
  if not UI.mini and Minimap then
    local b = CreateFrame("Button", "MilkSuite_GoldMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local ic = b:CreateTexture(nil, "BACKGROUND")
    ic:SetSize(20, 20); ic:SetPoint("TOPLEFT", 7, -5)
    ic:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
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
    b:SetScript("OnClick", function(self, btn)
      if btn == "RightButton" then UI.Toggle(2) else UI.Toggle() end
    end)
    b:SetScript("OnEnter", function(self)
      local st = GT.Stats(GT.char, GT.PeriodStart(), GT.Now())
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine("GoldTrail", 1, 0.82, 0)
      GameTooltip:AddDoubleLine("Gold", GT.Money(GT.char.money or 0), 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddDoubleLine(GT.PeriodLabel(), GT.Money(st.net, true), 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddDoubleLine("Per played hour", st.gph and GT.Money(st.gph, true) or "-", 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddLine("Left-click: open   Right-click: graph   Drag: move", 0.5, 0.5, 0.5)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.Place = Place
    UI.mini = b
  end
  if UI.mini then UI.mini.Place(); UI.mini:Show() end
end

---------------------------------------------------------------------------
-- Ticker
---------------------------------------------------------------------------
UI.TICKER_SHOWS = { "net", "gph", "have" }
UI.TICKER_SHOW_TEXT = { net = "Profit or loss this period", gph = "Gold per hour", have = "Gold you have" }

-- "24h", "6h" or "Today": the period, short, for the ticker
function UI.PeriodShort()
  local s = S()
  if s.periodMode == "daily" then return "Today" end
  return s.periodHours .. "h"
end

function UI.GoldNow()
  local m = GetMoney and GetMoney() or 0
  if (m or 0) <= 0 and GT.LastBalance then m = GT.LastBalance(GT.char) or m end
  return m or 0
end

-- The three values the ticker can show, as text
function UI.TickerValues()
  local st = GT.Stats(GT.char, GT.PeriodStart(), GT.Now())
  return {
    net = UI.PeriodShort() .. ": " .. GT.Money(st.net, true, false),
    gph = (st.gph and GT.Money(st.gph, true, false) or "-") .. " /hr",
    have = GT.Money(UI.GoldNow(), false, false),
  }
end

function UI.RefreshTicker()
  local t = UI.ticker
  if not t or not t:IsShown() then return end
  local show = S().tickerShow
  if not UI.TICKER_SHOW_TEXT[show] then show = "net"; S().tickerShow = show end
  t.text:SetText("|TInterface\\Icons\\INV_Misc_Coin_01:14:14:0:0:64:64:5:59:5:59|t " .. UI.TickerValues()[show])
  t:SetWidth(t.text:GetStringWidth() + 16)
end

-- Next thing to show (right-click on the ticker, or the Settings button)
function UI.CycleTicker()
  local cur, idx = S().tickerShow, 1
  for i, k in ipairs(UI.TICKER_SHOWS) do if k == cur then idx = i end end
  S().tickerShow = UI.TICKER_SHOWS[idx % #UI.TICKER_SHOWS + 1]
  UI.RefreshTicker()
  if UI.frame and UI.frame:IsVisible() then UI.RefreshTab() end
end

function UI.UpdateTicker()
  local s = S()
  if not s.ticker or not GT.IsEnabled() then
    if UI.ticker then UI.ticker:Hide() end
    return
  end
  if not UI.ticker then
    local t = CreateFrame("Button", "MilkSuite_GoldTicker", UIParent)
    t:SetSize(180, 22)
    t:SetClampedToScreen(true)
    t:SetMovable(true)
    t:RegisterForDrag("LeftButton")
    if t.RegisterForClicks then t:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    W.Fill(t, { 0, 0, 0, 0.6 })
    W.Border(t, { 0.4, 0.33, 0.15, 0.8 })
    t.text = W.Label(t, "")
    t.text:SetPoint("CENTER")
    t:SetScript("OnDragStart", function(self) if not S().tickerLocked then self:StartMoving() end end)
    t:SetScript("OnDragStop", function(self)
      self:StopMovingOrSizing()
      local p, _, rp, x, y = self:GetPoint()
      S().tickerPos = { p, rp, x, y }
    end)
    t:SetScript("OnClick", function(self, button)
      if button == "RightButton" then
        UI.CycleTicker()
        if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
      else
        UI.Toggle()
      end
    end)
    t:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine("GoldTrail", 1, 0.82, 0)
      local v = UI.TickerValues()
      GameTooltip:AddDoubleLine("Profit or loss (" .. GT.PeriodLabel():lower() .. ")", v.net:gsub("^[^:]+: ", ""), 1, 1, 1)
      GameTooltip:AddDoubleLine("Gold per played hour", v.gph, 1, 1, 1)
      GameTooltip:AddDoubleLine("Gold you have", v.have, 1, 1, 1)
      GameTooltip:AddLine("Showing: " .. UI.TICKER_SHOW_TEXT[S().tickerShow or "net"], 0.6, 0.8, 1)
      GameTooltip:AddLine("Right-click to switch. Click to open. Drag to move (unless locked).", 0.5, 0.5, 0.5)
      GameTooltip:Show()
    end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local pos = s.tickerPos
    if pos then t:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else t:SetPoint("TOP", 0, -120) end
    UI.ticker = t
  end
  UI.ticker:Show()
  UI.RefreshTicker()
end

---------------------------------------------------------------------------
-- Start-up and slash commands
---------------------------------------------------------------------------
GT.OnStart = function()
  UI.UpdateMinimap()
  UI.UpdateTicker()
end
GT.OnEnabledChanged = function()
  UI.UpdateMinimap()
  UI.UpdateTicker()
  Suite:RefreshWindow()
end

-- General tab: "module minimap buttons"
function GT.SetMinimapShown(show)
  if not GT.db then return end
  S().minimap = show and true or false
  UI.UpdateMinimap()
end

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100GoldTrail:|r " .. msg)
end

local function Slash(msg)
  if not GT.db then Print("still loading, try again in a moment."); return end
  msg = msg or ""
  local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "" then UI.Toggle()
  elseif cmd == "on" then GT.SetEnabled(true); Print("tracking on.")
  elseif cmd == "off" then GT.SetEnabled(false); Print("tracking off.")
  elseif cmd == "summary" then UI.Toggle(1)
  elseif cmd == "graph" then UI.Toggle(2)
  elseif cmd == "notes" then UI.Toggle(3)
  elseif cmd == "history" then UI.Toggle(4)
  elseif cmd == "settings" or cmd == "config" then UI.Toggle(5)
  elseif cmd == "note" then
    if rest == "" then GT.OpenNoteEditor(nil, GT.Now())
    else GT.viewKey = GT.charKey; GT.AddNote(GT.Now(), rest); Print("note saved.") end
  elseif cmd == "ticker" then
    S().ticker = not S().ticker; UI.UpdateTicker()
  elseif cmd == "minimap" then
    S().minimap = not S().minimap; UI.UpdateMinimap()
  elseif cmd == "stats" then
    local st = GT.Stats(GT.char, GT.PeriodStart(), GT.Now())
    Print(string.format("%s: %s (gained %s, spent %s), %s per played hour over %s played.",
      GT.PeriodLabel(), GT.Money(st.net, true), GT.Money(st.gains), GT.Money(-st.losses),
      st.gph and GT.Money(st.gph, true) or "-", GT.Duration(st.active)))
  else
    Print("commands:")
    Print("/gold - open or close the GoldTrail tab (also /goldtrail, /gtrail)")
    Print("/gold on | off - turn tracking on or off")
    Print("/goldtrail graph | notes | history | settings - open a tab")
    Print("/goldtrail note <text> - save a note right now")
    Print("/goldtrail stats - print this period's numbers in chat")
    Print("/goldtrail ticker | minimap - show or hide those. Right-click the ticker to switch what it shows.")
  end
end

SLASH_MILKSUITE_GOLD1 = "/gold"
SLASH_MILKSUITE_GOLD2 = "/goldtrail"
SLASH_MILKSUITE_GOLD3 = "/gtrail"
SlashCmdList.MILKSUITE_GOLD = Slash
