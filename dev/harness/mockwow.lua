-- Minimal mock of the WoW API, enough to load MilkSuite and click through it.
local ADDON_DIR = arg[1]
local now = 1000
local allFrames, eventFrames = {}, {}
local timers = {}
ERRORS = {}

local function noop() end
local Frame = {}
local numeric = { GetWidth = 100, GetHeight = 20, GetStringWidth = 60, GetEffectiveScale = 1, GetScale = 1,
    GetFrameLevel = 5, GetVerticalScrollRange = 0, GetValue = 0, GetNumChildren = 0 }

local frameMT = {}
frameMT.__index = function(t, k)
    if Frame[k] then return Frame[k] end
    if numeric[k] then return function() return numeric[k] end end
    if k == "TitleText" or k == "Text" or k == "ScrollContainer" or k == "Child" then return nil end
    if k:match("^[A-Z]") then return noop end
    return nil
end

ALL_TEXT = {}
function AnyText(pat) for _, o in ipairs(ALL_TEXT) do if tostring(o._text):find(pat) then return o end end end
local function NewObj(kind, name, parent)
    local o = setmetatable({ _kind = kind, _shown = true, _scripts = {}, _parent = parent, _text = "", _attrs = {} }, frameMT)
    if kind == "Frame" or kind == "Button" or kind == "CheckButton" or kind == "Slider" or kind == "EditBox"
        or kind == "ScrollFrame" or kind == "StatusBar" then
        allFrames[#allFrames + 1] = o
    end
    if kind == "FontString" then ALL_TEXT[#ALL_TEXT + 1] = o end
    if name then _G[name] = o end
    return o
end

function Frame:GetSize() return 100, 20 end
function Frame:GetFrameStrata() return self._strata or "MEDIUM" end
function Frame:SetFrameStrata(v) self._strata = v end
function Frame:GetCenter() return 50, 10 end
function Frame:GetRect() return 0, 0, 100, 20 end
function Frame:Show() self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end
function Frame:Hide() local was = self._shown; self._shown = false; if was and self._scripts.OnHide then self._scripts.OnHide(self) end end
function Frame:SetShown(v) if v then self:Show() else self:Hide() end end
function Frame:IsShown() return self._shown end
function Frame:IsVisible() local f = self; while f do if not f._shown then return false end f = f._parent end return true end
function Frame:SetScript(n, fn) self._scripts[n] = fn end
function Frame:GetScript(n) return self._scripts[n] end
function Frame:RegisterForClicks(...) self._clicks = {}; for _, c in ipairs({ ... }) do self._clicks[c] = true end end
function Frame:HookScript(n, fn) local old = self._scripts[n]; self._scripts[n] = function(...) if old then old(...) end fn(...) end end
-- A real client refuses event names it doesn't have (UNKNOWN_EVENTS lists them for a test).
UNKNOWN_EVENTS = UNKNOWN_EVENTS or {}
function Frame:RegisterEvent(e)
    if UNKNOWN_EVENTS[e] then error("Attempt to register unknown event \"" .. e .. "\"", 2) end
    eventFrames[e] = eventFrames[e] or {}; table.insert(eventFrames[e], self)
end
function Frame:UnregisterEvent(e) end
function Frame:CreateTexture() return NewObj("Texture", nil, self) end
function Frame:CreateMaskTexture() return NewObj("Texture", nil, self) end
function Frame:CreateLine() return NewObj("Texture", nil, self) end
function Frame:CreateFontString() return NewObj("FontString", nil, self) end
function Frame:SetText(t) self._text = t end
function Frame:GetText() return self._text end
-- Like the real game: a picture with a mask on it can't be cropped (SetTexCoord errors).
function Frame:SetMask(m) self._mask = (m ~= nil and m ~= "") and m or nil end
function Frame:SetTexCoord(...) if self._mask then error("Texture:SetTexCoord(): Cannot set tex coords when texture has mask.", 2) end self._coords = { ... } end
function Frame:SetChecked(v) self._checked = v end
function Frame:GetChecked() return self._checked end
function Frame:GetFontString() if not self._fs then self._fs = NewObj("FontString", nil, self) end return self._fs end
function Frame:SetFontString(fs) self._fs = fs end
function Frame:SetPoint(...) self._pts = self._pts or {}; self._pts[#self._pts + 1] = { ... } end   -- tests read _pts
function Frame:ClearAllPoints() self._pts = {} end
function Frame:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
function Frame:GetCenter() return 0, 0 end
function Frame:GetRect() return 10, 10, 30, 30 end
function Frame:GetChildren() return end
function Frame:GetParent() return self._parent end
function Frame:SetAttribute(k, v) self._attrs[k] = v end
function Frame:GetAttribute(k) return self._attrs[k] end
function Frame:Click(button) if self._scripts.OnClick then self._scripts.OnClick(self, button or "LeftButton") end end
function Frame:SetValue(v) self._value = v; if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, v) end end
function Frame:GetValue() return self._value or 0 end
function Frame:GetNormalTexture() return NewObj("Texture") end
-- animations: enough for Play/Stop and the setters to be called
local animMT = { __index = function(t, k)
    if k == "CreateAnimation" then return function() return setmetatable({}, getmetatable(t)) end end
    if k == "IsPlaying" then return function(self) return self._playing end end
    if k == "Play" then return function(self) self._playing = true end end
    if k == "Stop" then return function(self) self._playing = false end end
    return noop
end }
function Frame:CreateAnimationGroup() return setmetatable({}, animMT) end
function Frame:GetCanvas() if not self._canvas then self._canvas = NewObj("Frame", nil, self) end return self._canvas end

function CreateFrame(kind, name, parent, template)
    if template and template:find("Nope") then error("no template") end
    local f = NewObj(kind, name, parent)
    f._template = template
    return f
end

UIParent = NewObj("Frame", "UIParent")
Minimap = NewObj("Frame", "Minimap")
WorldMapFrame = NewObj("Frame", "WorldMapFrame"); WorldMapFrame._shown = false
WorldMapFrame.ScrollContainer = NewObj("Frame", nil, WorldMapFrame)
GameTooltip = NewObj("Frame", "GameTooltip")
DEFAULT_CHAT_FRAME = NewObj("Frame")
CHAT = {}
function DEFAULT_CHAT_FRAME:AddMessage(m) CHAT[#CHAT + 1] = m end
print = function(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end CHAT[#CHAT + 1] = table.concat(t, " ") end
RaidWarningFrame = NewObj("Frame")
ColorPickerFrame = NewObj("Frame")
function ColorPickerFrame:GetColorRGB() return 0.5, 0.5, 0.5 end
function ColorPickerFrame:SetupColorPickerAndShow(info) self._info = info; info.swatchFunc() end
UISpecialFrames, StaticPopupDialogs, SlashCmdList = {}, {}, {}
POPUPS = {}
function StaticPopup_Show(key, text) POPUPS[#POPUPS + 1] = { key = key, text = text } end
ChatTypeInfo = { RAID_WARNING = {} }
RAID_CLASS_COLORS = { WARRIOR = { r = 1, g = 0.5, b = 0.2 } }
LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior" }
SOUNDKIT = { RAID_WARNING = 8959 }
YES, NO, UNKNOWNOBJECT = "Yes", "No", "Unknown"
Enum = { UIMapType = { Continent = 2 } }

function GetTime() return now end
function time() return 1700000000 + now + (NOW_OFFSET or 0) end
date = os.date
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, unpack = table.insert, unpack
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strsplit(sep, s, n)
    local out, pos = {}, 1
    while true do
        if n and #out == n - 1 then out[#out + 1] = s:sub(pos); break end
        local a, b = s:find(sep, pos, true)
        if not a then out[#out + 1] = s:sub(pos); break end
        out[#out + 1] = s:sub(pos, a - 1); pos = b + 1
    end
    return unpack(out)
end
function hooksecurefunc() end
function PlaySound() end
function InCombatLockdown() return false end
function IsInGroup() return false end
function IsInRaid() return false end
function IsInInstance() return false end
function IsResting() return false end
function IsShiftKeyDown() return false end
function IsMouseButtonDown() return false end
function GetNumGroupMembers() return 0 end
function GetNumSubgroupMembers() return 0 end
function UnitName(u) if u == "player" then return "Milkman", nil end return nil end
function GetUnitName(u) return UnitName(u) end
function UnitGUID(u) if u == "player" then return "Player-1-ABC" end end
function UnitClass(u) if u == "player" then return "Warrior", "WARRIOR" end end
function UnitLevel() return 60 end
function UnitExists(u) return u == "player" end
function UnitIsConnected() return true end
function UnitIsDeadOrGhost() return false end
function UnitIsVisible() return true end
function UnitOnTaxi() return false end
function UnitAffectingCombat() return false end
function UnitIsUnit(a, b) return a == b end
function UnitIsPlayer() return false end
function UnitCanAttack() return false end
function UnitPosition() return 100 + now, 200, 0, 0 end
function UnitAura() return nil end
function UnitDetailedThreatSituation() return nil end
function GetRealmName() return "Test Realm" end
function GetNormalizedRealmName() return "TestRealm" end
function GetRealZoneText() return "Elwynn Forest" end
function GetSubZoneText() return "Goldshire" end
function GetBuildInfo() return "1.16.0", "1", "date", 11600 end
function GetCursorPosition() return 0, 0 end
function GetSpellInfo() return nil end
function ReloadUI() RELOADED = true end
function ClearOverrideBindings() end
function SetOverrideBindingClick() end
function SetOverrideBinding() end
function ClearOverrideBindings() end
function ToggleWorldMap() if WorldMapFrame:IsShown() then WorldMapFrame:Hide() else WorldMapFrame:Show() end end
function HideUIPanel(f) f:Hide() end
function ShowUIPanel(f) f:Show() end
function SendChatMessage(...) SENT = SENT or {}; SENT[#SENT + 1] = { ... } end
function RaidNotice_AddMessage() end
LEGACY_LOADED = {}
C_AddOns = {
    IsAddOnLoaded = function(n) return LEGACY_LOADED[n] or (ADDON_LOADED_SET and ADDON_LOADED_SET[n]) or false end,
    DisableAddOn = function(n, who)
        DISABLED = DISABLED or {}; DISABLED[#DISABLED + 1] = n .. ":" .. tostring(who)
        ADDON_ENABLED[n] = false
    end,
    EnableAddOn = function(n, who)
        ENABLED_CALLS = ENABLED_CALLS or {}; ENABLED_CALLS[#ENABLED_CALLS + 1] = n .. ":" .. tostring(who)
        ADDON_ENABLED[n] = true
    end,
    GetAddOnEnableState = function(n, who)
        if not INSTALLED(n) then return 0 end
        return ADDON_ENABLED[n] == false and 0 or 2
    end,
    GetAddOnInfo = function(n)
        if not INSTALLED(n) then return n, nil, nil, false, "MISSING" end
        return n, n, "", true, nil
    end,
}
NOT_INSTALLED = {}
function INSTALLED(n) return not NOT_INSTALLED[n] and (not n:match("^MilkSuite") or not SPLIT or io.open(ADDON_DIR .. "/" .. n .. "/" .. n .. ".toc") ~= nil) end
C_ChatInfo = { RegisterAddonMessagePrefix = noop, SendAddonMessage = noop }
C_FriendList = { GetNumFriends = function() return 0 end, ShowFriends = noop }
C_Timer = {
    After = function(_, fn) timers[#timers + 1] = fn end,
    NewTicker = function(sec, fn) local t = { fn = fn, Cancel = noop }; TICKERS = TICKERS or {}; TICKERS[#TICKERS + 1] = t; return t end,
}
local mapPos = { GetXY = function() return 0.5 + now / 100000, 0.5 end }
C_Map = {
    GetBestMapForUnit = function() return 1429 end,
    GetPlayerMapPosition = function() return mapPos end,
    GetMapInfo = function(id) return { mapID = id, mapType = 2, parentMapID = 0 } end,
}
Settings = { RegisterCanvasLayoutCategory = function() return {} end, RegisterAddOnCategory = noop }

function RunTimers() local n = 0 while #timers > 0 and n < 50 do local t = table.remove(timers, 1); t(); n = n + 1 end end
function Tick(sec)
    now = now + sec
    for _, f in ipairs(allFrames) do
        local fn = f._scripts.OnUpdate
        if fn and f:IsVisible() then
            local ok, err = pcall(fn, f, sec)
            if not ok then ERRORS[#ERRORS + 1] = "OnUpdate: " .. err end
        end
    end
    for _, t in ipairs(TICKERS or {}) do local ok, err = pcall(t.fn); if not ok then ERRORS[#ERRORS + 1] = "ticker: " .. err end end
    RunTimers()
end
function Fire(event, ...)
    for _, f in ipairs(eventFrames[event] or {}) do
        local fn = f._scripts.OnEvent
        if fn then
            local ok, err = pcall(fn, f, event, ...)
            if not ok then ERRORS[#ERRORS + 1] = event .. ": " .. err end
        end
    end
end
function Slash(cmd)
    for key, fn in pairs(SlashCmdList) do
        for i = 1, 5 do
            local s = _G["SLASH_" .. key .. i]
            if not s then break end
            local c, rest = cmd:match("^(%S+)%s*(.*)$")
            if s == c then
                local ok, err = pcall(fn, rest)
                if not ok then ERRORS[#ERRORS + 1] = cmd .. ": " .. err end
                return true
            end
        end
    end
    ERRORS[#ERRORS + 1] = "no slash " .. cmd
end
function AllFrames() return allFrames end

-- Load the addon in TOC order
local SuiteTable = {}
-- The AddOns folder: either one addon (old layout, ADDON_DIR/MilkSuite.toc)
-- or the split layout (ADDON_DIR/MilkSuite/ + ADDON_DIR/MilkSuite_*/).
local function exists(p) local f = io.open(p) if f then f:close() return true end return false end
SPLIT = not exists(ADDON_DIR .. "/MilkSuite.toc")
-- files a test leaves out (Finder's real starter list would crowd a test's own small item world)
SKIP_FILES = SKIP_FILES or { ["Starter.lua"] = true }
function ReadToc(folder)
    local dir = SPLIT and (ADDON_DIR .. "/" .. folder) or ADDON_DIR
    local toc = { files = {}, fields = {}, folder = folder, dir = dir }
    for line in io.lines(dir .. "/" .. folder .. ".toc") do
        line = line:gsub("\r", "")
        local k, v = line:match("^##%s*([%w%-_]+)%s*:%s*(.-)%s*$")
        if k then toc.fields[k] = v
        elseif line ~= "" and not line:match("^#") and not (SKIP_FILES and SKIP_FILES[line]) then toc.files[#toc.files + 1] = line end
    end
    return toc
end
function ListAddonFolders()
    if not SPLIT then return { "MilkSuite" } end
    local list = {}
    local p = io.popen('ls "' .. ADDON_DIR .. '"')
    for name in p:lines() do
        if name:match("^MilkSuite") and exists(ADDON_DIR .. "/" .. name .. "/" .. name .. ".toc") then list[#list + 1] = name end
    end
    p:close()
    table.sort(list)
    return list
end
-- Per-addon on/off for the next load (what the AddOn list shows). true unless set.
ADDON_ENABLED = ADDON_ENABLED or {}
ADDON_LOADED_SET = {}
local namespaces = {}
local function loadOne(folder)
    local toc = ReadToc(folder)
    namespaces[folder] = namespaces[folder] or {}
    for _, line in ipairs(toc.files) do
        local path = toc.dir .. "/" .. line:gsub("\\", "/")
        local chunk, lerr = loadfile(path)
        if not chunk then ERRORS[#ERRORS + 1] = "load " .. folder .. "/" .. line .. ": " .. tostring(lerr)
        else
            local ok, err = pcall(chunk, folder, namespaces[folder])
            if not ok then ERRORS[#ERRORS + 1] = "load " .. folder .. "/" .. line .. ": " .. err end
        end
    end
    ADDON_LOADED_SET[folder] = true
    if SPLIT then Fire("ADDON_LOADED", folder) end
end
-- Loads the core, then every module addon that's turned on, in the order
-- WoW uses (dependencies first), firing ADDON_LOADED after each one.
-- In the old single layout the test fires ADDON_LOADED itself.
function LoadAddon()
    loadOne("MilkSuite")
    if SPLIT then
        for _, folder in ipairs(ListAddonFolders()) do
            if folder ~= "MilkSuite" and ADDON_ENABLED[folder] ~= false then loadOne(folder) end
        end
    end
    return MilkSuite or namespaces.MilkSuite
end
SOUNDS_PLAYED = {}
function PlaySoundFile(path, ch) SOUNDS_PLAYED[#SOUNDS_PLAYED + 1] = path; return true end
CombatLogGetCurrentEventInfo = function() return 0, "SPELL_DAMAGE" end
UnitIsDeadOrGhost = UnitIsDeadOrGhost or function() return false end
UnitHealth = UnitHealth or function() return 50 end
UnitHealthMax = UnitHealthMax or function() return 100 end
local _handler = function(msg) ERRORS_SHOWN = (ERRORS_SHOWN or 0) + 1 end
function geterrorhandler() return _handler end
function seterrorhandler(f) _handler = f end
function debugstack() return "[Interface/AddOns/MilkSuite/Modules/Manager.lua]:291: in function <...>\n[C]: ?" end

-- Writes a table the way WoW writes SavedVariables files.
local function ser(out, v, indent)
    local t = type(v)
    if t == "string" then out[#out+1] = string.format("%q", v):gsub("\\\n", "\\n")
    elseif t == "number" or t == "boolean" then out[#out+1] = tostring(v)
    elseif t == "table" then
        out[#out+1] = "{\n"
        local n = #v
        for i = 1, n do
            out[#out+1] = indent .. "\t"; ser(out, v[i], indent .. "\t"); out[#out+1] = ", -- [" .. i .. "]\n"
        end
        local keys = {}
        for k in pairs(v) do if not (type(k) == "number" and k >= 1 and k <= n and k % 1 == 0) then keys[#keys+1] = k end end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for _, k in ipairs(keys) do
            out[#out+1] = indent .. "\t["
            if type(k) == "string" then out[#out+1] = string.format("%q", k) else out[#out+1] = tostring(k) end
            out[#out+1] = "] = "; ser(out, v[k], indent .. "\t"); out[#out+1] = ",\n"
        end
        out[#out+1] = indent .. "}"
    else out[#out+1] = "nil" end
end
function WriteSavedVariables(path, names)
    local out = {}
    for _, name in ipairs(names) do
        out[#out+1] = "\n" .. name .. " = "
        ser(out, _G[name], "")
        out[#out+1] = "\n"
    end
    local f = assert(io.open(path, "w")); f:write(table.concat(out)); f:close()
end

function EnumerateFrames(f) if not f then return allFrames[1] end for i, x in ipairs(allFrames) do if x == f then return allFrames[i + 1] end end end
UnitInRange = UnitInRange or function() return true, true end
IsInInstance = IsInInstance or function() return false end
CheckInteractDistance = CheckInteractDistance or function() return true end
MONEY = 1234567
GetMoney = function() return MONEY end
UnitIsAFK = UnitIsAFK or function() return false end
GetRealmName = GetRealmName or function() return "TestRealm" end
UnitFactionGroup = UnitFactionGroup or function() return "Alliance" end
UISpecialFrames = UISpecialFrames or {}
RAID_CLASS_COLORS = RAID_CLASS_COLORS or { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
GetCursorPosition = GetCursorPosition or function() return 0, 0 end
IsMouseButtonDown = IsMouseButtonDown or function() return false end
hooksecurefunc = hooksecurefunc or function(a, b, c) end

-- Console variables (FrameTune). Unknown names are "not in this build".
CVARS = CVARS or {}
CVAR_DEFAULTS = CVAR_DEFAULTS or {}
C_CVar = {
    GetCVarInfo = function(n) local v = CVARS[n]; if v == nil then return nil end return v, CVAR_DEFAULTS[n] or v, false, false, false, false, false end,
    GetCVar = function(n) return CVARS[n] end,
    SetCVar = function(n, v) if CVARS[n] == nil then return false end CVARS[n] = tostring(v); return true end,
    GetCVarDefault = function(n) return CVAR_DEFAULTS[n] end,
}
GetCVar = C_CVar.GetCVar
SetCVar = C_CVar.SetCVar
C_Console = { GetAllCommands = function()
    local t = {}
    for n in pairs(CVARS) do t[#t + 1] = { command = n, commandType = 0, category = 1, help = "test" } end
    return t
end }
NET_HOME, NET_WORLD = 40, 60
GetNetStats = function() return 0, 0, NET_HOME, NET_WORLD end
C_NamePlate = C_NamePlate or { GetNamePlates = function() return {} end }
UnitAffectingCombat = UnitAffectingCombat or function() return false end
IsResting = IsResting or function() return false end
GetNumGroupMembers = GetNumGroupMembers or function() return 0 end
UpdateAddOnMemoryUsage = UpdateAddOnMemoryUsage or function() end
GetAddOnMemoryUsage = GetAddOnMemoryUsage or function() return 100 end
function Frame:SetThumbTexture(t) self._thumb = self._thumb or self:CreateTexture(); self._thumb._tex = t end
function Frame:GetThumbTexture() self._thumb = self._thumb or self:CreateTexture(); return self._thumb end
function Frame:SetTexture(t) self._tex = t end
function Frame:GetTexture() return self._tex end
function Frame:SetSize(w, h) self._w, self._h = w, h end
function Frame:SetWidth(w) self._w = w end
function Frame:SetHeight(h) self._h = h end
function Frame:GetWidth() return self._w or 100 end
function Frame:GetHeight() return self._h or 20 end
function Frame:GetSize() return self:GetWidth(), self:GetHeight() end
-- sounds get handles so they can be stopped
SOUND_HANDLE = 0
STOPPED = {}
function PlaySoundFile(path, ch) SOUNDS_PLAYED[#SOUNDS_PLAYED + 1] = path; SOUND_HANDLE = SOUND_HANDLE + 1; return true, SOUND_HANDLE end
function StopSound(h) STOPPED[#STOPPED + 1] = h end
-- key bindings
BINDINGS, BINDINGS_SAVED = {}, 0
COMBAT = false
function InCombatLockdown() return COMBAT end
function SetBinding(key, action) if action then BINDINGS[key] = action else BINDINGS[key] = nil end return true end
function GetBindingKey(action) local t = {} for k, a in pairs(BINDINGS) do if a == action then t[#t + 1] = k end end table.sort(t) return unpack(t) end
function GetBindingAction(key) return BINDINGS[key] or "" end
function GetBindingText(key) return (key:gsub("CTRL%-", "Ctrl-"):gsub("SHIFT%-", "Shift-"):gsub("ALT%-", "Alt-")) end
function GetCurrentBindingSet() return 1 end
function SaveBindings() BINDINGS_SAVED = BINDINGS_SAVED + 1 end
CTRL_DOWN = false
function IsControlKeyDown() return CTRL_DOWN end
function IsAltKeyDown() return false end
IsShiftKeyDown = IsShiftKeyDown or function() return false end
-- SOUND_FILES = { [path] = true } makes only those files playable (unset: every file plays)
function PlaySoundFile(path, ch)
    if SOUND_FILES and not SOUND_FILES[path:lower()] then return false end
    SOUNDS_PLAYED[#SOUNDS_PLAYED + 1] = path; SOUND_HANDLE = SOUND_HANDLE + 1; return true, SOUND_HANDLE
end
-- move the clock without running any OnUpdate (for driving one frame by hand)
function Advance(sec) now = now + sec end
