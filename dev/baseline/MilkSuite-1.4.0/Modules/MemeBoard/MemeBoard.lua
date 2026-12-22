--[[
    MilkSuite - MemeBoard module
    Play your own sounds and pop up your own pictures when things happen in
    game. Your files live in Interface\AddOns\MilkSuite\Media\MemeBoard\
    (Sounds\ and Images\), and the MemeBoard Media Converter writes its list
    of files to Library.lua in that folder.
]]

local ADDON_NAME, Suite = ...
local ns = Suite:Module("meme", {
    title = "MemeBoard",
    icon  = "Interface\\Icons\\INV_Misc_Drum_01",
})
local MB = ns
ns.MB = MB

MB.MEDIA     = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\MemeBoard\\"
MB.OLD_MEDIA = "Interface\\AddOns\\MemeBoard\\Media\\"   -- the old addon's folder, tried if a sound is missing
MB.KINDS = { "sounds", "images" }
MB.EXT = {
  sounds = { ogg = true, mp3 = true, wav = true },
  images = { tga = true, blp = true },
}

MB.CHANNELS = { "Master", "SFX", "Music", "Ambience", "Dialog" }

-- Trigger types. param = what the extra text box means (nil = no box).
MB.TYPES = {
  { key = "DEATH",       label = "I die" },
  { key = "LEVELUP",     label = "I level up" },
  { key = "UNGHOST",     label = "I come back from being a ghost" },
  { key = "COMBAT_IN",   label = "I enter combat" },
  { key = "COMBAT_OUT",  label = "I leave combat" },
  { key = "LOWHP",       label = "My health drops below X%",       param = "Health %",                  default = "30" },
  { key = "KILLINGBLOW", label = "I land a killing blow" },
  { key = "WHISPER",     label = "I get a whisper" },
  { key = "CHATTEXT",    label = "A chat message contains text",   param = "Text to look for" },
  { key = "LOOT",        label = "I loot an item",                 param = "Item name contains (blank = any)" },
  { key = "QUEST_ACCEPT",label = "I accept a quest" },
  { key = "QUEST_DONE",  label = "I turn in a quest" },
  { key = "DUEL",        label = "I get a duel request" },
  { key = "READYCHECK",  label = "A ready check starts" },
  { key = "TRADE",       label = "A trade window opens" },
  { key = "LOGIN",       label = "I log in" },
  { key = "SLASH",       label = "Slash command: /mb play <word>",  param = "Word",                      default = "test" },
  { key = "CUSTOM",      label = "Custom WoW event",               param = "EVENT_NAME (optional: EVENT_NAME text)" },
}
MB.TYPE_BY_KEY = {}
for _, t in ipairs(MB.TYPES) do MB.TYPE_BY_KEY[t.key] = t end

local SIMPLE_EVENTS = {
  DEATH = "PLAYER_DEAD", LEVELUP = "PLAYER_LEVEL_UP", UNGHOST = "PLAYER_UNGHOST",
  COMBAT_IN = "PLAYER_REGEN_DISABLED", COMBAT_OUT = "PLAYER_REGEN_ENABLED",
  QUEST_ACCEPT = "QUEST_ACCEPTED", QUEST_DONE = "QUEST_TURNED_IN",
  DUEL = "DUEL_REQUESTED", READYCHECK = "READY_CHECK", TRADE = "TRADE_SHOW",
  LOGIN = "PLAYER_LOGIN",
}
local CHAT_EVENTS = {
  "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
  "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
  "CHAT_MSG_WHISPER", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_CHANNEL", "CHAT_MSG_EMOTE",
  "CHAT_MSG_TEXT_EMOTE", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
MB.trim = trim

function MB.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00MemeBoard:|r " .. tostring(msg))
end

function MB.Ext(name)
  return (name:match("%.([%w]+)$") or ""):lower()
end

-- Clean a file name typed by the user or found in the manifest. Returns nil if not usable.
function MB.CleanName(kind, name)
  if type(name) ~= "string" then return nil end
  name = trim(name):gsub("^.*[\\/]", "")
  if name == "" then return nil end
  if MB.Ext(name) == "" then
    name = name .. (kind == "sounds" and ".ogg" or ".tga")
  end
  if not MB.EXT[kind][MB.Ext(name)] then return nil end
  return name
end

local function indexOf(list, name)
  if type(name) ~= "string" then return nil end
  local key = name:lower()
  for i, v in ipairs(list) do
    if v:lower() == key then return i end
  end
end
MB.IndexOf = indexOf

function MB.SoundPath(name, base) return (base or MB.MEDIA) .. "Sounds\\" .. name end
function MB.ImagePath(name)
  -- WoW finds .tga/.blp textures without the extension
  return MB.MEDIA .. "Images\\" .. name:gsub("%.[Tt][Gg][Aa]$", ""):gsub("%.[Bb][Ll][Pp]$", "")
end

-- "128" -> 128,128 ; "128x64" -> 128,64
function MB.ParseSize(s)
  s = tostring(s or "")
  local w, h = s:match("^%s*(%d+)%s*[xX*]%s*(%d+)%s*$")
  if w then return tonumber(w), tonumber(h) end
  local n = tonumber(s)
  if n then return n, n end
  return 128, 128
end

---------------------------------------------------------------------------
-- Saved data (MilkSuite_MemeDB, copied from MemeBoardDB the first time)
---------------------------------------------------------------------------
local function NewTrigger(fields)
  local t = {
    name = "New trigger", enabled = true, type = "DEATH", param = "",
    sound = "", channel = "Master",
    image = "", size = "128", duration = 3,
    point = { "CENTER", 0, 120 },
    cooldown = 5, chance = 100,
  }
  for k, v in pairs(fields or {}) do t[k] = v end
  return t
end
MB.NewTrigger = NewTrigger

local function Defaults()
  return {
    version = 2,
    enabled = true,
    lib = { sounds = { "test.ogg" }, images = { "smiley.tga" } },
    auto = { sounds = {}, images = {} },      -- lower-case names that came from Library.lua
    hidden = { sounds = {}, images = {} },    -- auto names the user removed by hand
    triggers = {
      NewTrigger({ name = "Test (/mb play test)", type = "SLASH", param = "test",
                   sound = "test.ogg", image = "smiley.tga", duration = 2, cooldown = 0 }),
      NewTrigger({ name = "Level up!", type = "LEVELUP", sound = "test.ogg",
                   image = "smiley.tga", duration = 3 }),
    },
  }
end

local function FixDB()
  local db = MilkSuite_MemeDB
  if type(db) ~= "table" or next(db) == nil then
    local fresh = Defaults()
    if type(db) == "table" then
      for k, v in pairs(fresh) do db[k] = v end   -- keep the same table
    else
      db = fresh; MilkSuite_MemeDB = db
    end
  end
  if db.enabled == nil then db.enabled = true end
  db.lib = db.lib or { sounds = {}, images = {} }
  db.auto = db.auto or {}
  db.hidden = db.hidden or {}
  for _, kind in ipairs(MB.KINDS) do
    db.lib[kind] = db.lib[kind] or {}
    db.auto[kind] = db.auto[kind] or {}
    db.hidden[kind] = db.hidden[kind] or {}
  end
  db.triggers = db.triggers or {}
  for _, t in ipairs(db.triggers) do
    t._last = nil
    local d = NewTrigger()
    for k, v in pairs(d) do if t[k] == nil then t[k] = v end end
  end
  MB.db = db
  ns.DB = db
end

---------------------------------------------------------------------------
-- Library.lua (written by the MemeBoard Media Converter)
---------------------------------------------------------------------------
-- Adds every file listed in MemeBoard_MediaManifest to the library, skips
-- names that are already there, and drops entries that came from the
-- manifest earlier but are no longer in it. Names added by hand are never
-- touched. The starter Library.lua that ships with MilkSuite is skipped, so
-- nothing is dropped before you've moved your own files over.
function MB:SyncManifest()
  local man = MemeBoard_MediaManifest
  if type(man) ~= "table" or man.starter then return 0, 0 end
  local db = self.db
  local added, removed = 0, 0
  for _, kind in ipairs(MB.KINDS) do
    local list, auto, hidden = db.lib[kind], db.auto[kind], db.hidden[kind]
    local want, order = {}, {}
    if type(man[kind]) == "table" then
      for _, raw in ipairs(man[kind]) do
        local name = MB.CleanName(kind, raw)
        if name and not want[name:lower()] then
          want[name:lower()] = name
          order[#order + 1] = name
        end
      end
    end
    -- drop stale manifest entries
    for i = #list, 1, -1 do
      local key = list[i]:lower()
      if auto[key] and not want[key] then
        table.remove(list, i); removed = removed + 1
      end
    end
    for key in pairs(auto) do if not want[key] then auto[key] = nil end end
    for key in pairs(hidden) do if not want[key] then hidden[key] = nil end end
    -- add new ones
    for _, name in ipairs(order) do
      local key = name:lower()
      if not hidden[key] and not indexOf(list, name) then
        list[#list + 1] = name
        auto[key] = true
        added = added + 1
      end
    end
  end
  return added, removed
end

function MB:IsAuto(kind, name) return self.db.auto[kind][name:lower()] == true end

function MB:AddMedia(kind, raw)
  local name = MB.CleanName(kind, raw)
  if not name then
    return nil, kind == "sounds" and "Sounds must end in .ogg, .mp3 or .wav" or "Images must end in .tga or .blp"
  end
  if indexOf(self.db.lib[kind], name) then return nil, name .. " is already in the list" end
  table.insert(self.db.lib[kind], name)
  self.db.hidden[kind][name:lower()] = nil
  table.sort(self.db.lib[kind], function(a, b) return a:lower() < b:lower() end)
  return name
end

function MB:RemoveMedia(kind, name)
  local list = self.db.lib[kind]
  local i = indexOf(list, name)
  if not i then return end
  table.remove(list, i)
  local key = name:lower()
  if self.db.auto[kind][key] then
    -- keep it out even though the converter still lists it
    self.db.auto[kind][key] = nil
    self.db.hidden[kind][key] = true
  end
end

---------------------------------------------------------------------------
-- Playing sounds and showing images
---------------------------------------------------------------------------
function MB:PlaySound(name, channel)
  if not name or name == "" then return end
  local ok = PlaySoundFile(MB.SoundPath(name), channel or "Master")
  if not ok then
    -- not moved over yet? try the old MemeBoard folder
    ok = PlaySoundFile(MB.SoundPath(name, MB.OLD_MEDIA), channel or "Master")
  end
  if not ok then
    MB.Print("Couldn't play " .. name .. ". Check the file is in MilkSuite\\Media\\MemeBoard\\Sounds and that you restarted WoW after adding it.")
    Suite:Log("MemeBoard", "couldn't play " .. name, "debug")
  end
end

local popups = {}
local function GetPopup(key)
  local f = popups[key]
  if f then return f end
  f = CreateFrame("Frame", nil, UIParent)
  f:SetFrameStrata("HIGH")
  f:SetClampedToScreen(true)
  f.tex = f:CreateTexture(nil, "ARTWORK")
  f.tex:SetAllPoints()
  f:Hide()
  f:SetScript("OnUpdate", function(self, elapsed)
    if self.moving then return end
    self.left = self.left - elapsed
    if self.left <= 0 then self:Hide(); return end
    self:SetAlpha(self.left < 0.5 and (self.left / 0.5) or 1)
  end)
  popups[key] = f
  return f
end

function MB:ShowImage(trig, key)
  if not trig.image or trig.image == "" then return end
  local f = GetPopup(key or trig)
  local w, h = MB.ParseSize(trig.size)
  f:SetSize(w, h)
  f:ClearAllPoints()
  local p = trig.point or { "CENTER", 0, 120 }
  f:SetPoint(p[1] or "CENTER", UIParent, p[1] or "CENTER", p[2] or 0, p[3] or 0)
  f.tex:SetTexture(MB.ImagePath(trig.image))
  f.left = math.max(tonumber(trig.duration) or 3, 0.5)
  f:SetAlpha(1)
  f:Show()
end

-- Drag/resize mode for a trigger's picture
function MB:StartMove(trig, onDone)
  if not trig.image or trig.image == "" then
    MB.Print("Pick an image for this trigger first.")
    return
  end
  local f = GetPopup(trig)
  MB:ShowImage(trig)
  f.moving = true
  f:SetAlpha(1)
  f:EnableMouse(true)
  f:EnableMouseWheel(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  if not f.border then
    f.border = f:CreateTexture(nil, "BACKGROUND")
    f.border:SetPoint("TOPLEFT", -2, 2)
    f.border:SetPoint("BOTTOMRIGHT", 2, -2)
    Suite.W.SetColor(f.border, 0, 1, 0, 0.35)
    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.hint:SetPoint("TOP", f, "BOTTOM", 0, -4)
    f.hint:SetText("Drag to move, mouse wheel to resize, right-click when done")
  end
  f.border:Show(); f.hint:Show()
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetScript("OnMouseWheel", function(self, delta)
    local w, h = self:GetSize()
    local s = delta > 0 and 1.1 or (1 / 1.1)
    w = math.max(16, math.min(1024, math.floor(w * s + 0.5)))
    h = math.max(16, math.min(1024, math.floor(h * s + 0.5)))
    self:SetSize(w, h)
  end)
  f:SetScript("OnMouseUp", function(self, button)
    if button ~= "RightButton" then return end
    self:StopMovingOrSizing()
    local cx, cy = self:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local scale = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
    trig.point = { "CENTER", math.floor(cx * scale - ux + 0.5), math.floor(cy * scale - uy + 0.5) }
    local w, h = self:GetSize()
    trig.size = (math.floor(w + 0.5) == math.floor(h + 0.5)) and tostring(math.floor(w + 0.5))
                or (math.floor(w + 0.5) .. "x" .. math.floor(h + 0.5))
    self.moving = false
    self:EnableMouse(false); self:EnableMouseWheel(false)
    self.border:Hide(); self.hint:Hide()
    self:Hide()
    MB.Print("Saved the picture position for \"" .. (trig.name or "") .. "\".")
    if onDone then onDone() end
  end)
end

-- force = a test from the settings tab: ignores on/off, cooldown and chance.
local function Fire(trig, force)
  if not force then
    if not MB.db.enabled or not trig.enabled then return end
    local now = GetTime()
    local cd = tonumber(trig.cooldown) or 0
    if trig._last and now - trig._last < cd then return end
    local chance = tonumber(trig.chance) or 100
    if chance < 100 and math.random(1, 100) > chance then return end
    trig._last = now
  end
  Suite:Debug("MemeBoard", "fired \"" .. tostring(trig.name) .. "\"")
  MB:PlaySound(trig.sound, trig.channel)
  MB:ShowImage(trig)
end
MB.Fire = Fire

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
MB.eventFrame = ev
local lowArmed = {}

local function containsText(hay, needle)
  if not needle or trim(needle) == "" then return true end
  return type(hay) == "string" and hay:lower():find(trim(needle):lower(), 1, true) ~= nil
end

function MB:RegisterEvents()
  ev:UnregisterAllEvents()
  ev:RegisterEvent("PLAYER_LOGIN")
  if not self.db or not self.db.enabled then return end
  local need = {}
  for _, t in ipairs(self.db.triggers) do
    if t.enabled then
      local e = SIMPLE_EVENTS[t.type]
      if e then need[e] = true
      elseif t.type == "LOWHP" then need.UNIT_HEALTH = true
      elseif t.type == "KILLINGBLOW" then need.COMBAT_LOG_EVENT_UNFILTERED = true
      elseif t.type == "WHISPER" then need.CHAT_MSG_WHISPER = true; need.CHAT_MSG_BN_WHISPER = true
      elseif t.type == "CHATTEXT" then for _, c in ipairs(CHAT_EVENTS) do need[c] = true end
      elseif t.type == "LOOT" then need.CHAT_MSG_LOOT = true
      elseif t.type == "CUSTOM" then
        local name = trim(t.param or ""):match("^(%S+)")
        if name then need[name:upper()] = true end
      end
    end
  end
  for e in pairs(need) do pcall(ev.RegisterEvent, ev, e) end
end

local function OnEvent(event, ...)
  if event == "PLAYER_LOGIN" and MB._syncMsg then MB.Print(MB._syncMsg); MB._syncMsg = nil end

  for _, t in ipairs(MB.db.triggers) do
    local typ = t.type
    if SIMPLE_EVENTS[typ] == event then
      Fire(t)
    elseif typ == "LOWHP" and event == "UNIT_HEALTH" then
      if ... == "player" then
        local max = UnitHealthMax("player")
        local pct = max > 0 and (UnitHealth("player") / max * 100) or 100
        local limit = tonumber(t.param) or 30
        if pct < limit and not UnitIsDeadOrGhost("player") then
          if lowArmed[t] ~= false then lowArmed[t] = false; Fire(t) end
        elseif pct >= limit then
          lowArmed[t] = true
        end
      end
    elseif typ == "KILLINGBLOW" and event == "COMBAT_LOG_EVENT_UNFILTERED" then
      if CombatLogGetCurrentEventInfo then
        local _, sub, _, src = CombatLogGetCurrentEventInfo()
        if sub == "PARTY_KILL" and src == UnitGUID("player") then Fire(t) end
      end
    elseif typ == "WHISPER" and (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER") then
      Fire(t)
    elseif typ == "CHATTEXT" and event:find("^CHAT_MSG_") and event ~= "CHAT_MSG_LOOT" then
      if trim(t.param or "") ~= "" and containsText((...), t.param) then Fire(t) end
    elseif typ == "LOOT" and event == "CHAT_MSG_LOOT" then
      local msg = ...
      local guid = select(12, ...)
      local mine = (guid and guid == UnitGUID("player"))
      if not guid and type(msg) == "string" then mine = msg:find("^You ") ~= nil end
      if mine and containsText(msg, t.param) then Fire(t) end
    elseif typ == "CUSTOM" then
      local name, text = trim(t.param or ""):match("^(%S+)%s*(.*)$")
      if name and name:upper() == event then
        if text == "" then Fire(t)
        else
          for i = 1, select("#", ...) do
            local a = select(i, ...)
            if type(a) == "string" and containsText(a, text) then Fire(t); break end
          end
        end
      end
    end
  end
end

local function Sync()
  local added, removed = MB:SyncManifest()
  if added > 0 or removed > 0 then
    local msg = "Picked up " .. added .. " new file(s) from the converter" ..
      (removed > 0 and (", removed " .. removed .. " that are gone") or "") .. "."
    Suite:Log("MemeBoard", msg)
    return msg
  end
end

ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(self, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON_NAME then return end
    FixDB()
    MB._syncMsg = Sync()
    MB:RegisterEvents()
    Suite:Log("MemeBoard", ("loaded, %d trigger(s)"):format(#MB.db.triggers))
    return
  end
  if not MB.db then return end
  local ok, err = pcall(OnEvent, event, ...)
  if not ok then Suite:Error("MemeBoard", err) end
end)

---------------------------------------------------------------------------
-- Suite hooks
---------------------------------------------------------------------------
function ns.IsEnabled() return MB.db and MB.db.enabled end
function ns.SetEnabled(v)
  if not MB.db then return end
  MB.db.enabled = v and true or false
  MB:RegisterEvents()
  Suite:Log("MemeBoard", MB.db.enabled and "turned on" or "turned off")
end

-- Settings were copied in from the old MemeBoard addon.
function ns.AfterImport()
  FixDB()
  local msg = Sync()
  if msg then MB.Print(msg) end
  MB:RegisterEvents()
  if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
end

-- "Reset all settings": turn it back on. Your triggers and library are kept.
function ns.ResetSettings()
  if not MB.db then return end
  MB.db.enabled = true
  MB:RegisterEvents()
end

function ns.GetStatusLines()
  if not MB.db then return { "not loaded" } end
  local on = 0
  for _, t in ipairs(MB.db.triggers) do if t.enabled then on = on + 1 end end
  return {
    ("Triggers: %d (%d on)   Sounds: %d   Images: %d"):format(
      #MB.db.triggers, on, #MB.db.lib.sounds, #MB.db.lib.images),
    ("Converter list: %s"):format(
      type(MemeBoard_MediaManifest) ~= "table" and "missing"
      or (MemeBoard_MediaManifest.starter and "starter (none converted yet)")
      or ("%d sound(s), %d image(s)"):format(#(MemeBoard_MediaManifest.sounds or {}), #(MemeBoard_MediaManifest.images or {}))),
  }
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_MILKSUITE_MB1 = "/mb"
SLASH_MILKSUITE_MB2 = "/memeboard"
SlashCmdList["MILKSUITE_MB"] = function(msg)
  if not MB.db then return end
  msg = trim(msg or "")
  local cmd, rest = msg:match("^(%S*)%s*(.*)$")
  cmd = (cmd or ""):lower()
  if cmd == "play" then
    local hit = false
    for _, t in ipairs(MB.db.triggers) do
      if t.type == "SLASH" and trim(t.param or ""):lower() == rest:lower() then
        Fire(t); hit = true
      end
    end
    if not hit then MB.Print("No slash trigger uses the word \"" .. rest .. "\".")
    elseif not MB.db.enabled then MB.Print("MemeBoard is turned off. Turn it on in /mb.") end
  elseif cmd == "sound" and rest ~= "" then
    MB:PlaySound(MB.CleanName("sounds", rest) or rest, "Master")
  elseif cmd == "list" then
    MB.Print("Sounds: " .. table.concat(MB.db.lib.sounds, ", "))
    MB.Print("Images: " .. table.concat(MB.db.lib.images, ", "))
  elseif cmd == "help" then
    MB.Print("/mb opens the MemeBoard tab. /mb play <word> fires slash triggers. /mb sound <file> plays a file. /mb list shows your library.")
  else
    Suite:Toggle("meme")
  end
end
