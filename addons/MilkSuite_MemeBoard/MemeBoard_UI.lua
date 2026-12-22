--[[
    MilkSuite - MemeBoard module: settings tab
    Two sub-tabs, the same as the old /mb window: Triggers, and the sound &
    image Library.
]]

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("meme")
local MB = ns.MB
local W = Suite.W
local ROW = 20

local UI = {}
ns.UI = UI

local main                  -- the MemeBoard tab page inside the MilkSuite window
local pages, tabButtons = {}, {}

---------------------------------------------------------------------------
-- Small widgets
---------------------------------------------------------------------------
local function Label(parent, text, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
  fs:SetText(text)
  fs:SetJustifyH("LEFT")
  return fs
end

local function Button(parent, text, w, onClick)
  return W.Button(parent, text, w or 80, 22, onClick)
end

local function Edit(parent, w, onChange)
  local e = W.EditBox(parent, w, 20)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  if onChange then
    e:SetScript("OnTextChanged", function(self, user) if user then onChange(self:GetText()) end end)
  end
  return e
end

local function Backdrop(f, edge, alpha)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    edgeSize = edge, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0, 0, 0, alpha)
  else
    local bg = f:CreateTexture(nil, "BACKGROUND")
    W.SetColor(bg, 0, 0, 0, alpha)
    bg:SetAllPoints()
  end
end

-- One shared pop-up list used by every "picker" button
local menu
local function OpenMenu(anchor, items, onPick)
  if not menu then
    menu = W.TryCreate("Frame", nil, UIParent, "BackdropTemplate")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    Backdrop(menu, 14, 0.95)
    menu:EnableMouse(true)
    menu:EnableMouseWheel(true)
    menu.rows = {}
    menu.offset = 0
    menu:SetScript("OnMouseWheel", function(self, d)
      self.offset = math.max(0, math.min(#self.items - #self.rows, self.offset - d * 3))
      self:Refresh()
    end)
    function menu:Refresh()
      for i, r in ipairs(self.rows) do
        local it = self.items[i + self.offset]
        if it then r.text:SetText(it.text); r.value = it.value; r:Show() else r:Hide() end
      end
    end
    menu:SetScript("OnHide", function(self) self.items = {} end)
  end
  local shown = math.min(#items, 16)
  menu.all = menu.all or {}
  for i = #menu.all + 1, shown do
    local r = CreateFrame("Button", nil, menu)
    r:SetHeight(18)
    r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 18)
    r:SetPoint("RIGHT", -6, 0)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", 4, 0)
    r.text:SetPoint("RIGHT", -4, 0)
    r.text:SetJustifyH("LEFT")
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r:SetScript("OnClick", function(self) menu:Hide(); if menu.onPick then menu.onPick(self.value) end end)
    menu.all[i] = r
  end
  menu.rows = {}
  for i, r in ipairs(menu.all) do
    if i <= shown then menu.rows[i] = r else r:Hide() end
  end
  menu.items, menu.onPick, menu.offset = items, onPick, 0
  menu:SetSize(math.max(anchor:GetWidth(), 220), shown * 18 + 12)
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  menu:Refresh()
  menu:Show()
end

local function Picker(parent, w, getItems, onPick)
  local b = Button(parent, "", w)
  local fs = b:GetFontString() or b.Text
  if fs then
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", 8, 0)
    fs:SetPoint("RIGHT", -8, 0)
    fs:SetJustifyH("LEFT")
  end
  b:SetScript("OnClick", function(self)
    if menu and menu:IsShown() then menu:Hide(); return end
    OpenMenu(self, getItems(), onPick)
  end)
  return b
end

-- Simple scrolling list: rows + mouse wheel + up/down buttons
local function List(parent, w, rows, build, fill)
  local f = W.TryCreate("Frame", nil, parent, "BackdropTemplate")
  f:SetSize(w, rows * ROW + 8)
  Backdrop(f, 12, 0.5)
  f.offset, f.data, f.rows = 0, {}, {}
  for i = 1, rows do
    local r = build(f, i)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW)
    r:SetPoint("RIGHT", -22, 0)
    f.rows[i] = r
  end
  local up = Button(f, "^", 18); up:SetPoint("TOPRIGHT", -3, -4); up:SetHeight(18)
  local dn = Button(f, "v", 18); dn:SetPoint("BOTTOMRIGHT", -3, 4); dn:SetHeight(18)
  function f:Refresh(data)
    if data then self.data = data end
    self.offset = math.max(0, math.min(self.offset, #self.data - rows))
    for i, r in ipairs(self.rows) do
      local item = self.data[i + self.offset]
      if item then fill(r, item, i + self.offset); r:Show() else r:Hide() end
    end
  end
  local function scroll(d) f.offset = f.offset - d; f:Refresh() end
  up:SetScript("OnClick", function() scroll(3) end)
  dn:SetScript("OnClick", function() scroll(-3) end)
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, d) scroll(d) end)
  return f
end

---------------------------------------------------------------------------
-- Triggers sub-tab
---------------------------------------------------------------------------
local function BuildTriggers(tp)
  local selected
  local list = List(tp, 180, 18, function(parent)
    local r = CreateFrame("Button", nil, parent)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", 4, 0); r.text:SetPoint("RIGHT", -4, 0); r.text:SetJustifyH("LEFT")
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints(); W.SetColor(r.sel, 1, 0.8, 0, 0.25)
    r:SetScript("OnClick", function(self) selected = self.item; UI.RefreshTriggers() end)
    return r
  end, function(r, t)
    r.item = t
    r.text:SetText((t.enabled and "" or "|cff808080") .. (t.name ~= "" and t.name or "(no name)"))
    r.sel:SetShown(t == selected)
  end)
  list:SetPoint("TOPLEFT", 0, 0)

  local newB = Button(tp, "New", 56, function()
    local t = MB.NewTrigger()
    table.insert(MB.db.triggers, t)
    selected = t
    MB:RegisterEvents()
    list.offset = #MB.db.triggers
    UI.RefreshTriggers()
  end)
  newB:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -6)
  local copyB = Button(tp, "Copy", 56, function()
    if not selected then return end
    local t = MB.NewTrigger()
    for k, v in pairs(selected) do if k:sub(1, 1) ~= "_" then t[k] = v end end
    t.point = { unpack(selected.point or { "CENTER", 0, 120 }) }
    t.name = t.name .. " (copy)"
    table.insert(MB.db.triggers, t)
    selected = t
    MB:RegisterEvents()
    UI.RefreshTriggers()
  end)
  copyB:SetPoint("LEFT", newB, "RIGHT", 6, 0)
  local delB = Button(tp, "Delete", 56, function()
    if not selected then return end
    for i, t in ipairs(MB.db.triggers) do
      if t == selected then Suite:AllowShrink("MilkSuite_MemeDB"); table.remove(MB.db.triggers, i); break end
    end
    selected = MB.db.triggers[1]
    MB:RegisterEvents()
    UI.RefreshTriggers()
  end)
  delB:SetPoint("LEFT", copyB, "RIGHT", 6, 0)

  local ed = CreateFrame("Frame", nil, tp)
  ed:SetPoint("TOPLEFT", list, "TOPRIGHT", 16, 0)
  ed:SetPoint("BOTTOMRIGHT", 0, 0)
  local empty = Label(tp, "Click New to make your first trigger.", "GameFontDisable")
  empty:SetPoint("CENTER", ed, "CENTER")

  local y = 0
  local function Row(text, h)
    local l = Label(ed, text)
    l:SetPoint("TOPLEFT", 0, y - 4)
    l:SetWidth(96)
    local at = y
    y = y - (h or 30)
    return l, at
  end
  local function Place(w, at, x) w:SetPoint("TOPLEFT", ed, "TOPLEFT", 100 + (x or 0), at) end
  local function changed() MB:RegisterEvents(); list:Refresh() end

  local _, at = Row("Name")
  local nameE = Edit(ed, 220, function(v) selected.name = v; list:Refresh() end)
  Place(nameE, at, 6)
  local enC = W.TryCreate("CheckButton", nil, ed, "UICheckButtonTemplate")
  enC:SetSize(24, 24)
  enC:SetPoint("LEFT", nameE, "RIGHT", 10, 0)
  local enL = Label(ed, "On", "GameFontHighlightSmall"); enL:SetPoint("LEFT", enC, "RIGHT", 2, 0)
  enC:SetScript("OnClick", function(self) selected.enabled = self:GetChecked() and true or false; changed() end)

  _, at = Row("When")
  local typeP = Picker(ed, 300, function()
    local items = {}
    for _, t in ipairs(MB.TYPES) do items[#items + 1] = { text = t.label, value = t.key } end
    return items
  end, function(v)
    local def = MB.TYPE_BY_KEY[v]
    if selected.type ~= v then selected.param = def.default or "" end
    selected.type = v
    changed(); UI.RefreshTriggers()
  end)
  Place(typeP, at)

  local paramL; paramL, at = Row("")
  paramL:SetFontObject("GameFontNormalSmall")
  local paramE = Edit(ed, 300, function(v) selected.param = v; changed() end)
  Place(paramE, at, 6)

  _, at = Row("Play sound")
  local SHUFFLE_TEXT = "|cff66ccffShuffle|r (random sound)"
  local function mediaItems(kind)
    local items = { { text = "(none)", value = "" } }
    if kind == "sounds" then items[2] = { text = SHUFFLE_TEXT, value = MB.SHUFFLE } end
    for _, n in ipairs(MB.db.lib[kind]) do items[#items + 1] = { text = n, value = n } end
    return items
  end
  local soundP = Picker(ed, 160, function() return mediaItems("sounds") end,
    function(v) selected.sound = v; UI.RefreshTriggers() end)
  Place(soundP, at)
  W.Tooltip(soundP, "Play sound", "Pick one sound, or Shuffle to play a random one from your library each time. Shuffle never plays the same sound twice in a row.")
  local chanP = Picker(ed, 84, function()
    local items = {}
    for _, c in ipairs(MB.CHANNELS) do items[#items + 1] = { text = c, value = c } end
    return items
  end, function(v) selected.channel = v; UI.RefreshTriggers() end)
  chanP:SetPoint("LEFT", soundP, "RIGHT", 4, 0)
  local testS = Button(ed, "Test", 50, function() MB:PlaySound(selected.sound, selected.channel) end)
  testS:SetPoint("LEFT", chanP, "RIGHT", 4, 0)

  _, at = Row("Show image")
  local imgP = Picker(ed, 160, function() return mediaItems("images") end,
    function(v) selected.image = v; UI.RefreshTriggers() end)
  Place(imgP, at)
  local testI = Button(ed, "Test", 50, function() MB:ShowImage(selected) end)
  testI:SetPoint("LEFT", imgP, "RIGHT", 4, 0)

  _, at = Row("Size / seconds")
  local sizeE = Edit(ed, 70, function(v) selected.size = v end)
  Place(sizeE, at, 6)
  local sizeHint = Label(ed, "e.g. 128 or 256x128", "GameFontDisableSmall")
  sizeHint:SetPoint("LEFT", sizeE, "RIGHT", 6, 0)
  local durE = Edit(ed, 40, function(v) selected.duration = tonumber(v) or 3 end)
  durE:SetPoint("LEFT", sizeHint, "RIGHT", 10, 0)
  local durL = Label(ed, "sec", "GameFontHighlightSmall"); durL:SetPoint("LEFT", durE, "RIGHT", 4, 0)

  _, at = Row("")
  local moveB = Button(ed, "Move / resize on screen", 190, function()
    Suite:Hide()
    MB:StartMove(selected, function() Suite:Open("meme") end)
  end)
  Place(moveB, at)
  W.Tooltip(moveB, "Move / resize on screen",
    "Shows the picture: drag it, mouse wheel to resize, right-click to save. This window comes back after.")

  _, at = Row("Cooldown (sec)")
  local cdE = Edit(ed, 50, function(v) selected.cooldown = tonumber(v) or 0 end)
  Place(cdE, at, 6)
  local chL = Label(ed, "Chance %", "GameFontNormal"); chL:SetPoint("LEFT", cdE, "RIGHT", 20, 0)
  local chE = Edit(ed, 50, function(v) selected.chance = tonumber(v) or 100 end)
  chE:SetPoint("LEFT", chL, "RIGHT", 10, 0)

  _, at = Row("", 26)
  local fireB = Button(ed, "Test this trigger", 150, function() MB.Fire(selected, true) end)
  Place(fireB, at)

  local help = Label(ed, "", "GameFontHighlightSmall")
  help:SetPoint("TOPLEFT", 0, y - 6)
  help:SetPoint("RIGHT", ed, "RIGHT", 0, 0)
  help:SetJustifyV("TOP")

  local offNote = Label(ed, "", "GameFontHighlightSmall")
  offNote:SetPoint("TOPLEFT", help, "BOTTOMLEFT", 0, -8)
  offNote:SetPoint("RIGHT", ed, "RIGHT", 0, 0)

  local function setEdit(e, v) if not e:HasFocus() then e:SetText(tostring(v or "")) end end

  function UI.RefreshTriggers()
    local trigs = MB.db.triggers
    local found = false
    for _, t in ipairs(trigs) do if t == selected then found = true end end
    if not found then selected = trigs[1] end
    list:Refresh(trigs)
    ed:SetShown(selected ~= nil)
    empty:SetShown(selected == nil)
    copyB:SetEnabled(selected ~= nil); delB:SetEnabled(selected ~= nil)
    if not selected then return end
    local t = selected
    local def = MB.TYPE_BY_KEY[t.type] or MB.TYPES[1]
    setEdit(nameE, t.name)
    enC:SetChecked(t.enabled)
    typeP:SetText(def.label)
    paramL:SetText(def.param or "")
    paramE:SetShown(def.param ~= nil)
    setEdit(paramE, t.param)
    local missingS = t.sound ~= "" and t.sound ~= MB.SHUFFLE and not MB.IndexOf(MB.db.lib.sounds, t.sound)
    local missingI = t.image ~= "" and not MB.IndexOf(MB.db.lib.images, t.image)
    soundP:SetText(t.sound == "" and "(none)" or t.sound == MB.SHUFFLE and SHUFFLE_TEXT or (t.sound .. (missingS and " |cffff5555(missing)" or "")))
    imgP:SetText(t.image == "" and "(none)" or (t.image .. (missingI and " |cffff5555(missing)" or "")))
    chanP:SetText(t.channel or "Master")
    setEdit(sizeE, t.size)
    setEdit(durE, t.duration)
    setEdit(cdE, t.cooldown)
    setEdit(chE, t.chance)
    local tip = ""
    if t.type == "SLASH" then
      tip = "Type /mb play " .. ((t.param ~= "" and t.param) or "<word>") .. " in chat or put it in a macro."
    elseif t.type == "CUSTOM" then
      tip = "Any WoW event name, like UNIT_SPELLCAST_SUCCEEDED. Add text after it to fire only when one of the event's values contains that text."
    elseif t.type == "KILLINGBLOW" then
      tip = "Uses the combat log. If the game blocks it, this trigger won't fire."
    end
    help:SetText(tip)
    offNote:SetText(MB.db.enabled and "" or
      "|cffff8040MemeBoard is turned off (tick Enabled at the top). Test buttons still work.|r")
  end
end

---------------------------------------------------------------------------
-- Library sub-tab
---------------------------------------------------------------------------
local function BuildLibrary(lp)
  local intro = Label(lp,
    "|cffffd100MemeBoard Converter|r (a button in the MilkSuite Log app): turns sounds and pictures into files " ..
    "MemeBoard can use and saves them for you. New files show up here (marked |cff66ccffauto|r) " ..
    "the next time you start WoW.\n" ..
    "|cffffd100By hand:|r put .ogg/.mp3 files in MilkSuite\\Media\\MemeBoard\\Sounds and 32-bit .tga files " ..
    "(32, 64, 128, 256 or 512 px sides) in ...\\MemeBoard\\Images, fully restart WoW (/reload isn't enough " ..
    "for new files), then type the file name below and click Add.", "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT", 0, 0)
  intro:SetPoint("RIGHT", lp, "RIGHT", 0, 0)
  intro:SetJustifyV("TOP")
  intro:SetHeight(70)

  local cols = {}
  local function Column(kind, title, x)
    local c = {}
    local h = Label(lp, title)
    h:SetPoint("TOPLEFT", x, -78)
    c.list = List(lp, 296, 13, function(parent)
      local r = CreateFrame("Frame", nil, parent)
      r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      r.text:SetPoint("LEFT", 4, 0); r.text:SetPoint("RIGHT", -80, 0); r.text:SetJustifyH("LEFT")
      r.del = Button(r, "X", 24, function()
        if not r.name then return end
        MB:RemoveMedia(kind, r.name)
        UI.RefreshLibrary()
      end)
      r.del:SetHeight(18); r.del:SetPoint("RIGHT", 0, 0)
      r.test = Button(r, kind == "sounds" and "Play" or "Show", 46, function()
        local n = r.name
        if not n then return end
        if kind == "sounds" then MB:PlaySound(n, "Master")
        else MB:ShowImage({ image = n, size = "128", duration = 3, point = { "CENTER", 0, 120 } }, "preview") end
      end)
      r.test:SetHeight(18); r.test:SetPoint("RIGHT", r.del, "LEFT", -2, 0)
      return r
    end, function(r, name)
      r.name = name
      r.text:SetText(name .. (MB:IsAuto(kind, name) and "  |cff66ccffauto|r" or ""))
    end)
    c.list:SetPoint("TOPLEFT", x, -96)
    c.edit = Edit(lp, 200)
    c.edit:SetPoint("TOPLEFT", c.list, "BOTTOMLEFT", 6, -6)
    c.add = Button(lp, "Add", 70, function()
      local name, err = MB:AddMedia(kind, c.edit:GetText())
      if name then c.edit:SetText(""); MB.Print("Added " .. name) else MB.Print(err) end
      UI.RefreshLibrary()
    end)
    c.add:SetPoint("LEFT", c.edit, "RIGHT", 8, 0)
    c.edit:SetScript("OnEnterPressed", function() c.add:Click() end)
    cols[kind] = c
  end
  Column("sounds", "Sounds (Media\\MemeBoard\\Sounds)", 0)
  Column("images", "Images (Media\\MemeBoard\\Images)", 312)

  function UI.RefreshLibrary()
    for kind, c in pairs(cols) do c.list:Refresh(MB.db.lib[kind]) end
  end
end

---------------------------------------------------------------------------
-- Tab page inside the MilkSuite window
---------------------------------------------------------------------------
local function ShowPage(name)
  for k, p in pairs(pages) do p:SetShown(k == name) end
  for k, b in pairs(tabButtons) do
    if k == name then b:LockHighlight() else b:UnlockHighlight() end
  end
  if menu then menu:Hide() end
  UI.current = name
  if name == "triggers" then UI.RefreshTriggers() else UI.RefreshLibrary() end
end

---------------------------------------------------------------------------
-- Kill switch row (top right of the tab)
---------------------------------------------------------------------------
local MODIFIER = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
                   LMETA = true, RMETA = true, UNKNOWN = true }

local function BuildKillSwitch(f)
  local killB = Button(f, "", 96, function() MB:KillSwitch() end)
  killB:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
  local keyB
  keyB = Button(f, "", 118, function(self)
    if self.capturing then return end
    if InCombatLockdown and InCombatLockdown() then MB.Print("Can't change key bindings in combat."); return end
    self.capturing = true
    self:SetText("|cffffff00Press a key...|r")
    self:EnableKeyboard(true)
    if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
  end)
  keyB:SetPoint("RIGHT", killB, "LEFT", -6, 0)
  local function StopCapture()
    keyB.capturing = false
    keyB:EnableKeyboard(false)
    UI.RefreshKillSwitch()
  end
  keyB:SetScript("OnKeyDown", function(self, key)
    if not self.capturing or MODIFIER[key] then return end
    if key == "ESCAPE" then StopCapture(); return end
    local combo = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") ..
                  (IsShiftKeyDown() and "SHIFT-" or "") .. key
    local ok, info = MB:SetKillKey(combo)
    if not ok then MB.Print("Couldn't set the key: " .. tostring(info))
    else
      MB.Print("Kill switch key: " .. (MB.KillKeyText() or combo) ..
        (info and (" (it was bound to " .. (_G["BINDING_NAME_" .. info] or info) .. ")") or ""))
    end
    StopCapture()
  end)
  keyB:SetScript("OnHide", function(self) if self.capturing then StopCapture() end end)
  W.Tooltip(keyB, "Kill switch key", "Click, then press the key (with Shift, Ctrl or Alt if you like). Esc cancels. You can also set it in the game's Key Bindings, under MilkSuite.")
  W.Tooltip(killB, "Kill switch", "Stops every MemeBoard sound and picture right now and turns MemeBoard off, so nothing else fires. Press it (or its key, or /mb kill) again to turn MemeBoard back on.")
  local clearB = Button(f, "Unbind", 56, function()
    local ok, why = MB:SetKillKey(nil)
    if not ok then MB.Print("Couldn't unbind: " .. tostring(why)) end
    UI.RefreshKillSwitch()
  end)
  clearB:SetPoint("RIGHT", keyB, "LEFT", -4, 0)
  local label = Label(f, "Kill switch", "GameFontNormalSmall")
  label:SetPoint("RIGHT", clearB, "LEFT", -6, 0)

  function UI.RefreshKillSwitch()
    if not MB.db then return end
    killB:SetText(MB.db.enabled and "|cffff4040Kill now|r" or "|cff40ff40Turn back on|r")
    if not keyB.capturing then
      local k = MB.KillKeyText()
      keyB:SetText(k and ("Key: |cffffffff" .. k .. "|r") or "Set a key...")
    end
    clearB:SetShown(MB.KillKeyText() ~= nil)
  end
  W.Register(f, UI.RefreshKillSwitch)
  UI.RefreshKillSwitch()
end

function ns.BuildPage(f)
  main = f
  local tabs = { { "triggers", "Triggers", 100 }, { "library", "Sound & image library", 170 } }
  local x = 0
  for _, t in ipairs(tabs) do
    local b = W.Button(f, t[2], t[3], 22, function() ShowPage(t[1]) end)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
    x = x + t[3] + 4
    tabButtons[t[1]] = b

    local page = CreateFrame("Frame", nil, f)
    page:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -32)
    page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    page:Hide()
    pages[t[1]] = page
  end

  BuildTriggers(pages.triggers)
  BuildLibrary(pages.library)
  BuildKillSwitch(f)
  f:SetScript("OnHide", function() if menu then menu:Hide() end end)

  ShowPage("triggers")
end

-- Called by the MilkSuite window when this tab is refreshed.
function ns.RefreshPage()
  if not main or not main:IsVisible() or not MB.db then return end
  if UI.current == "library" then UI.RefreshLibrary() else UI.RefreshTriggers() end
end

function UI.Refresh() Suite:RefreshWindow() end
