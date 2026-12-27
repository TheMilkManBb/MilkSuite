-- A small imitation of the WoW interface, just enough to run the arcade's own Lua
-- files (MilkSuite_Arcade) in the MilkSuite Log app. It runs inside a Lua 5.1 engine
-- in the app's page; the page asks it for a list of things to draw every frame.
-- Nothing here is WoW's code: it only copies how the parts the arcade uses behave.
--
-- The page uses:
--   WOW.Resize(w, h, px)   canvas size in UI units and pixels per unit
--   WOW.Frame(dt)          run one frame; returns the draw list (see Draw below)
--   WOW.Key(down, key)     key pressed (down = true) or let go, WoW key names
--   WOW.Mouse(kind, x, y, button)  kind = "move", "down", "up"; x, y in pixels from top left
--   WOW.Event(name, ...)   fire a WoW event (ADDON_LOADED and so on)
local WOW = {}
_G.WOW = WOW

local floor, max, min, huge = math.floor, math.max, math.min, math.huge
local screenW, screenH, PX = 1024, 768, 1      -- UI units, pixels per unit
local dirty = 0                                -- bumped by any change that moves things
local created = 0
local frames = {}                              -- every frame, in creation order
local keyboardFrames = {}

local function Bump() dirty = dirty + 1 end
local order = 0                                -- bumped when drawing order may change
local function Reorder() order = order + 1 end

------------------------------------------------------------------------
-- Globals the arcade reads
------------------------------------------------------------------------
WOW.cvars = { Sound_DialogVolume = "1", Sound_EnableDialog = "1", Sound_MusicVolume = "0.5", Sound_EnableMusic = "1" }
WOW.name, WOW.realm = "You", ""
WOW.sounds = {}          -- WoW sound numbers the page has a stand-in for
WOW.messages = {}        -- chat lines, for tests
local out = {}           -- sounds and music asked for this frame

function GetCVar(name) return WOW.cvars[name] end
function SetCVar(name, value) WOW.cvars[name] = value ~= nil and tostring(value) or nil end
function InCombatLockdown() return false end
function UnitName() return WOW.name end
function GetRealmName() return WOW.realm end
function IsShiftKeyDown() return WOW.held and (WOW.held.LSHIFT or WOW.held.RSHIFT) or false end
date = os and os.date or function() return "" end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, tremove = table.insert, table.remove
UISpecialFrames = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) WOW.messages[#WOW.messages + 1] = tostring(msg) end }
SOUNDKIT = {}

-- sounds: a file of the game's own, or a WoW sound number (played only if the page has a
-- stand-in). The volume goes with it: the arcade sets WoW's channel volumes while it's open.
local function Volume(channel)
    local c = WOW.cvars
    if channel == "Music" then
        if c.Sound_EnableMusic == "0" then return 0 end
        return tonumber(c.Sound_MusicVolume) or 0.5
    end
    if channel == "Dialog" then
        if c.Sound_EnableDialog == "0" then return 0 end
        return tonumber(c.Sound_DialogVolume) or 1
    end
    return 1
end
-- a number is one of WoW's own sound files: the page fetches it (WOW.offline once it can't, and
-- then the game uses its own sounds instead)
function PlaySoundFile(file, channel)
    if type(file) == "number" then
        if WOW.offline then return false end
        out[#out + 1] = { "sound", "fid:" .. file, Volume(channel or "SFX") }
        return true, 1
    end
    out[#out + 1] = { "sound", tostring(file), Volume(channel or "SFX") }
    return true, 1
end
-- WoW's sound numbers (sound kits): the page plays the real file, or a stand-in
function PlaySound(id, channel)
    if not WOW.sounds[id] then return false end
    out[#out + 1] = { "sound", tostring(id), Volume(channel or "SFX") }
    return true, 1
end
function PlayMusic(file)
    out[#out + 1] = { "music", type(file) == "number" and "fid:" .. file or tostring(file), Volume("Music") }
    return true
end
function StopMusic() out[#out + 1] = { "music", "", 0 } end

local cursorX, cursorY = 0, 0     -- pixels, from the bottom left, like WoW
function GetCursorPosition() return cursorX, cursorY end

------------------------------------------------------------------------
-- Regions: what textures, text and frames have in common
------------------------------------------------------------------------
local Region = {}
Region.__index = Region

local function NewRegion(class, parent)
    created = created + 1
    local r = setmetatable({ _parent = parent, _points = {}, _shown = true, _alpha = 1, _id = created }, class)
    return r
end

function Region:GetParent() return self._parent end
function Region:GetName() return self._name end
function Region:SetAlpha(a) self._alpha = a or 1 end
function Region:GetAlpha() return self._alpha end
function Region:IsShown() return self._shown end
function Region:IsVisible()
    local r = self
    while r do
        if not r._shown then return false end
        r = r._parent
    end
    return true
end
function Region:Show() if not self._shown then self._shown = true; Bump(); if self._Shown then self:_Shown() end end end
function Region:Hide() if self._shown then local was = self:IsVisible(); self._shown = false; Bump(); if was and self._Hidden then self:_Hidden() end end end
function Region:SetShown(on) if on then self:Show() else self:Hide() end end

function Region:SetSize(w, h) self._w, self._h = w, h; Bump() end
function Region:SetWidth(w) self._w = w; Bump() end
function Region:SetHeight(h) self._h = h; Bump() end
function Region:ClearAllPoints() self._points = {}; Bump() end

local function Named(rel)
    if type(rel) == "string" then return _G[rel] end
    return rel
end
function Region:SetPoint(point, rel, relPoint, x, y)
    if type(rel) == "number" then            -- SetPoint("TOP", x, y)
        x, y, rel, relPoint = rel, relPoint, nil, nil
    elseif type(relPoint) == "number" then   -- SetPoint("TOP", frame, x, y)
        x, y, relPoint = relPoint, x, nil
    end
    rel = Named(rel) or self._parent
    self._points[point] = { rel, relPoint or point, x or 0, y or 0 }
    Bump()
end
function Region:SetAllPoints(rel)
    rel = Named(rel) or self._parent
    self._points = { TOPLEFT = { rel, "TOPLEFT", 0, 0 }, BOTTOMRIGHT = { rel, "BOTTOMRIGHT", 0, 0 } }
    Bump()
end
function Region:GetNumPoints() local n = 0 for _ in pairs(self._points) do n = n + 1 end return n end

-- scale: frames have their own, everything else uses its frame's
function Region:GetEffectiveScale()
    if self._esAt == dirty then return self._es end
    local p = self._parent
    local s = (p and p:GetEffectiveScale() or 1) * (self._scale or 1)
    self._es, self._esAt = s, dirty
    return s
end

-- where it is: left, bottom, right, top in the region's own units
local XPART = { TOPLEFT = "L", LEFT = "L", BOTTOMLEFT = "L", TOPRIGHT = "R", RIGHT = "R", BOTTOMRIGHT = "R", TOP = "C", CENTER = "C", BOTTOM = "C" }
local YPART = { TOPLEFT = "T", TOP = "T", TOPRIGHT = "T", BOTTOMLEFT = "B", BOTTOM = "B", BOTTOMRIGHT = "B", LEFT = "C", CENTER = "C", RIGHT = "C" }

function Region:_Rect()
    if self._at == dirty then return self._l, self._b, self._r, self._t end
    self._at = dirty                       -- a loop of anchors stops here
    self._l = nil
    local s = self:GetEffectiveScale()
    local L, R, CX, T, B, CY
    for point, a in pairs(self._points) do
        local rel = a[1]
        local rl, rb, rr, rt = rel:_Rect()
        if rl then
            local rs = rel:GetEffectiveScale() / s       -- their units into ours
            rl, rb, rr, rt = rl * rs, rb * rs, rr * rs, rt * rs
            local xp, yp = XPART[a[2]], YPART[a[2]]
            local ax = xp == "L" and rl or xp == "R" and rr or (rl + rr) / 2
            local ay = yp == "B" and rb or yp == "T" and rt or (rb + rt) / 2
            ax, ay = ax + a[3], ay + a[4]
            local mx, my = XPART[point], YPART[point]
            if mx == "L" then L = ax elseif mx == "R" then R = ax else CX = ax end
            if my == "B" then B = ay elseif my == "T" then T = ay else CY = ay end
        end
    end
    local w, h = self:_Size()
    if L and R then w = R - L elseif L then R = L + w elseif R then L = R - w elseif CX then L = CX - w / 2; R = L + w end
    if B and T then h = T - B elseif B then T = B + h elseif T then B = T - h elseif CY then B = CY - h / 2; T = B + h end
    if L and B then self._l, self._b, self._r, self._t = L, B, R, T end
    return self._l, self._b, self._r, self._t
end
function Region:_Size() return self._w or 0, self._h or 0 end
function Region:GetLeft() local l = self:_Rect() return l end
function Region:GetRight() local _, _, r = self:_Rect() return r end
function Region:GetTop() local _, _, _, t = self:_Rect() return t end
function Region:GetBottom() local _, b = self:_Rect() return b end
function Region:GetWidth() local l, _, r = self:_Rect() if l then return r - l end return (self:_Size()) end
function Region:GetHeight() local _, b, _, t = self:_Rect() if b then return t - b end local _, h = self:_Size() return h end
function Region:GetSize() return self:GetWidth(), self:GetHeight() end
function Region:GetCenter() local l, b, r, t = self:_Rect() if l then return (l + r) / 2, (b + t) / 2 end end
function Region:GetRect() local l, b, r, t = self:_Rect() if l then return l, b, r - l, t - b end end

-- anything else WoW has does nothing here (and says what it was, for tests)
WOW.missing = {}
local function Fallback(class)
    return function(t, k)
        local v = class[k]
        if v ~= nil then return v end
        if type(k) == "string" and k:match("^%u") then
            WOW.missing[k] = true
            return function() end
        end
    end
end

------------------------------------------------------------------------
-- Textures
------------------------------------------------------------------------
local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local Texture = setmetatable({}, { __index = Region })
Texture.__index = Fallback(Texture)

function Texture:SetTexture(path, wrapH) self._file, self._color, self._wrap = path, nil, wrapH == "REPEAT" or wrapH == true; return true end
function Texture:GetTexture() return self._file end
function Texture:SetColorTexture(r, g, b, a) self._file, self._color = nil, { r or 1, g or 1, b or 1, a or 1 } end
function Texture:SetTexCoord(l, r, t, b, ...)
    if select("#", ...) >= 4 then   -- the eight-number form: where each corner (top left, bottom left, top right, bottom right) sits on the picture
        local v = { l, r, t, b, ... }
        self._tc8 = v
        self._tc = { min(v[1], v[3], v[5], v[7]), max(v[1], v[3], v[5], v[7]), min(v[2], v[4], v[6], v[8]), max(v[2], v[4], v[6], v[8]) }
        return
    end
    self._tc8 = nil
    self._tc = { l, r, t, b }
end
function Texture:GetTexCoord() local c = self._tc or { 0, 1, 0, 1 } return c[1], c[3], c[1], c[4], c[2], c[3], c[2], c[4] end
function Texture:SetVertexColor(r, g, b, a) self._vc = { r or 1, g or 1, b or 1, a or 1 } end
function Texture:GetVertexColor() local c = self._vc or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end
function Texture:SetBlendMode(mode) self._add = mode == "ADD" end
function Texture:SetRotation(rad) self._rot = rad or 0 end
function Texture:SetDesaturated(on) self._grey = on and true or nil end
function Texture:SetDrawLayer(layer, sub) self._layer, self._sub = LAYERS[layer] or 3, sub or 0; self._parent._sorted = nil end
function Texture:SetAtlas() end

------------------------------------------------------------------------
-- Text
------------------------------------------------------------------------
local FONTS = {
    GameFontNormal = { 12, 1, 0.82, 0 },            GameFontHighlight = { 12, 1, 1, 1 },
    GameFontNormalSmall = { 10, 1, 0.82, 0 },       GameFontHighlightSmall = { 10, 1, 1, 1 },
    GameFontDisable = { 12, 0.5, 0.5, 0.5 },        GameFontDisableSmall = { 10, 0.5, 0.5, 0.5 },
    GameFontNormalLarge = { 16, 1, 0.82, 0 },       GameFontHighlightLarge = { 16, 1, 1, 1 },
    GameFontNormalHuge = { 20, 1, 0.82, 0 },        GameFontRed = { 12, 1, 0.1, 0.1 },
    GameFontGreen = { 12, 0.1, 1, 0.1 },
    NumberFontNormal = { 12, 1, 1, 1, true },       NumberFontNormalLarge = { 16, 1, 1, 1, true },
    NumberFontNormalHuge = { 30, 1, 1, 1, true },
}
local Text = setmetatable({}, { __index = Region })
Text.__index = Fallback(Text)

function Text:SetText(s) if s ~= nil then s = tostring(s) end self._text = s; Bump() end
function Text:SetFormattedText(f, ...) self:SetText(f:format(...)) end
function Text:GetText() return self._text end
function Text:SetTextColor(r, g, b, a) self._color = { r or 1, g or 1, b or 1, a or 1 } end
function Text:GetTextColor() local c = self._color return c[1], c[2], c[3], c[4] end
function Text:SetJustifyH(j) self._jh = j end
function Text:SetJustifyV(j) self._jv = j end
function Text:SetTextHeight(h) self._size = h; Bump() end
function Text:SetFont(_, size, flags) if size then self._size = size end self._outline = flags and flags ~= "" or nil; Bump() end
function Text:GetFont() return "Fonts\\FRIZQT__.TTF", self._size, self._outline and "OUTLINE" or "" end
function Text:SetFontObject(name)
    local f = FONTS[type(name) == "string" and name or ""] or FONTS.GameFontHighlight
    self._size, self._color, self._outline = f[1], { f[2], f[3], f[4], 1 }, f[5]
    Bump()
end
function Text:SetWordWrap(on) self._nowrap = not on end
function Text:SetNonSpaceWrap() end
function Text:SetShadowColor() end
function Text:SetShadowOffset() end
function Text:SetSpacing() end
function Text:SetMaxLines(n) self._maxLines = n end

-- how big the text is: guessed from its letters, as there's no real font here
local function Plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  ")) end
-- The page can measure text for real: WOW.Measure(text, size) gives its width (set by the page).
local CHAR = 0.56                 -- otherwise: average letter width, in font heights
local measured, nmeasured = {}, 0
local function Width(line, size)
    if line == "" then return 0 end
    if not WOW.Measure then return #line * size * CHAR end
    local key = size .. "\1" .. line
    local w = measured[key]
    if not w then
        if nmeasured > 4000 then measured, nmeasured = {}, 0 end
        w = tonumber(WOW.Measure(line, size)) or #line * size * CHAR
        measured[key], nmeasured = w, nmeasured + 1
    end
    return w
end
function Text:GetStringWidth()
    local s = self._text
    if not s or s == "" then return 0 end
    local wide = 0
    for line in (Plain(s) .. "\n"):gmatch("(.-)\n") do wide = max(wide, Width(line, self._size)) end
    return wide
end
function Text:_Lines()
    local s = self._text
    if not s or s == "" then return 0 end
    local per = self._w and self._w > 0 and self._w or huge
    local n = 0
    for line in (Plain(s) .. "\n"):gmatch("(.-)\n") do n = n + max(1, math.ceil(Width(line, self._size) / per - 0.02)) end
    return n
end
function Text:GetStringHeight() return self:_Lines() * self._size * 1.2 end
function Text:_Size()
    local w = self._w
    if not w or w <= 0 then w = self:GetStringWidth() end
    local h = self._h
    if not h or h <= 0 then h = self:GetStringHeight() end
    return w, h
end
function Text:GetNumLines() return self:_Lines() end

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local Frame = setmetatable({}, { __index = Region })
Frame.__index = Fallback(Frame)
WOW.Frame_ = Frame

function Frame:SetScale(s) self._scale = s; Bump() end
function Frame:GetScale() return self._scale or 1 end
local function Strata(f, v) f._strata = v; for _, c in ipairs(f._kids) do if not c._ownStrata then Strata(c, v) end end end
function Frame:SetFrameStrata(s) self._ownStrata = true; Strata(self, STRATA[s] or 3); Reorder() end
function Frame:GetFrameStrata() for k, v in pairs(STRATA) do if v == self._strata then return k end end return "MEDIUM" end
function Frame:SetFrameLevel(n)
    Reorder()
    local d = n - self._level
    self._level = n
    for _, c in ipairs(self._kids) do c:SetFrameLevel(c._level + d) end
end
function Frame:GetFrameLevel() return self._level end
function Frame:SetToplevel() end
function Frame:Raise() end
function Frame:Lower() end
function Frame:SetClampedToScreen() end
function Frame:SetMovable(on) self._movable = on end
function Frame:SetResizable() end
function Frame:SetUserPlaced() end
function Frame:IsMovable() return self._movable end
function Frame:StartMoving() end          -- the app keeps the arcade where it is
function Frame:StopMovingOrSizing() end
function Frame:RegisterForDrag(...) self._drag = select("#", ...) > 0 end
function Frame:EnableMouse(on) self._mouse = on and true or false end
function Frame:IsMouseEnabled() return self._mouse end
function Frame:EnableMouseWheel(on) self._wheel = on end
function Frame:EnableKeyboard(on) self._keys = on and true or false end
function Frame:IsKeyboardEnabled() return self._keys end
function Frame:SetPropagateKeyboardInput(on) self._propagate = on and true or false end
function Frame:GetPropagateKeyboardInput() return self._propagate end
function Frame:SetClipsChildren(on) self._clips = on and true or nil end
function Frame:SetHitRectInsets() end
function Frame:IsMouseOver() return WOW.over == self end

function Frame:SetScript(what, fn) self._scripts[what] = fn end
function Frame:GetScript(what) return self._scripts[what] end
function Frame:HookScript(what, fn)
    local old = self._scripts[what]
    self._scripts[what] = old and function(...) old(...); fn(...) end or fn
end
function Frame:HasScript() return true end
function Frame:RegisterEvent(e) self._events[e] = true end
function Frame:UnregisterEvent(e) self._events[e] = nil end
function Frame:UnregisterAllEvents() self._events = {} end
function Frame:IsEventRegistered(e) return self._events[e] or false end

local function Run(f, what, ...)
    local fn = f._scripts[what]
    if fn then
        local ok, err = pcall(fn, f, ...)
        if not ok then WOW.Error(err) end
    end
end
WOW.Run = Run

-- shown or hidden: the frame and whatever under it was showing too
local function Each(f, fn)
    fn(f)
    for _, c in ipairs(f._kids) do if c._shown then Each(c, fn) end end
end
function Frame:_Shown() if self:IsVisible() then Each(self, function(f) Run(f, "OnShow") end) end end
function Frame:_Hidden()
    Each(self, function(f) Run(f, "OnHide") end)
    if WOW.over and not WOW.over:IsVisible() then WOW.over = nil end
end

function Frame:CreateTexture(name, layer, template, sub)
    local t = NewRegion(Texture, self)
    t._layer, t._sub = LAYERS[layer or "ARTWORK"] or 3, sub or 0
    self._regions[#self._regions + 1] = t
    self._sorted = nil
    if name then _G[name] = t; t._name = name end
    return t
end
function Frame:CreateFontString(name, layer, font)
    local t = NewRegion(Text, self)
    t._isText = true
    t._layer, t._sub = LAYERS[layer or "ARTWORK"] or 3, 0
    t:SetFontObject(font)
    self._regions[#self._regions + 1] = t
    self._sorted = nil
    if name then _G[name] = t; t._name = name end
    return t
end
function Frame:GetRegions() return unpack(self._regions) end
function Frame:GetChildren() return unpack(self._kids) end

-- Buttons
function Frame:SetText(s)
    if not self._label then
        self._label = self:CreateFontString(nil, "OVERLAY", self._labelFont or "GameFontNormal")
        self._label:SetPoint("CENTER", 0, 0)
    end
    self._label:SetText(s)
end
function Frame:GetText() return self._label and self._label:GetText() end
function Frame:GetFontString() return self._label end
function Frame:SetNormalFontObject(f) self._labelFont = f; if self._label then self._label:SetFontObject(f) end end
function Frame:SetHighlightFontObject() end
function Frame:SetDisabledFontObject() end
function Frame:RegisterForClicks(...)
    self._clicks = {}
    for i = 1, select("#", ...) do
        local c = select(i, ...)
        if c == "AnyUp" or c == "AnyDown" then self._clicks.any = true end
        self._clicks[(c:gsub("Up$", ""):gsub("Down$", ""))] = true
    end
end
function Frame:Enable() self._disabled = nil; if self._label then self._label:SetAlpha(1) end end
function Frame:Disable() self._disabled = true; if self._label then self._label:SetAlpha(0.5) end end
function Frame:SetEnabled(on) if on then self:Enable() else self:Disable() end end
function Frame:IsEnabled() return not self._disabled end
function Frame:SetChecked(on) self._checked = on and true or false; if self._tick then self._tick:SetShown(self._checked) end end
function Frame:GetChecked() return self._checked or false end
function Frame:Click(button)
    if self._disabled then return end
    if self._check then self:SetChecked(not self._checked) end
    Run(self, "OnClick", button or "LeftButton", false)
end
function Frame:SetNormalTexture(t) end
function Frame:SetPushedTexture() end
function Frame:SetHighlightTexture(t) end
function Frame:SetDisabledTexture() end

-- the frame's look when made from one of WoW's templates
local function Box(f, r, g, b, a, layer, inset)
    local t = f:CreateTexture(nil, layer or "BACKGROUND")
    t:SetPoint("TOPLEFT", inset or 0, -(inset or 0)); t:SetPoint("BOTTOMRIGHT", -(inset or 0), inset or 0)
    t:SetColorTexture(r, g, b, a)
    return t
end
local TEMPLATES = {}
function TEMPLATES.UIPanelButtonTemplate(f)
    f._mouse = true
    Box(f, 0.55, 0.42, 0.1, 1, "BACKGROUND", 0)
    Box(f, 0.42, 0.05, 0.04, 1, "BORDER", 1)
    Box(f, 1, 1, 1, 0.12, "HIGHLIGHT", 1)
end
function TEMPLATES.UIPanelCloseButton(f)
    f._mouse = true
    f:SetSize(32, 32)
    Box(f, 0.42, 0.05, 0.04, 1, "BACKGROUND", 7)
    Box(f, 1, 1, 1, 0.15, "HIGHLIGHT", 7)
    local x = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    x:SetPoint("CENTER", 0, 0); x:SetText("X")
    f._scripts.OnClick = function(self) self._parent:Hide() end
end
function TEMPLATES.UICheckButtonTemplate(f)
    f._mouse, f._check = true, true
    Box(f, 0.1, 0.1, 0.1, 1, "BACKGROUND", 3)
    f._tick = Box(f, 1, 0.82, 0, 1, "ARTWORK", 7)
    f._tick:Hide()
    Box(f, 1, 1, 1, 0.12, "HIGHLIGHT", 3)
end
function TEMPLATES.BackdropTemplate(f) end
function Frame:SetBackdrop(b)
    if not b or self._backdrop then return end
    self._backdrop = { Box(self, 0.05, 0.05, 0.07, 0.95, "BACKGROUND", 4) }
    local edges = {
        { "TOPLEFT", "TOPRIGHT", 0, 0, 0, -3 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 3, 0, 0 },
        { "TOPLEFT", "BOTTOMLEFT", 0, 0, 3, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", -3, 0, 0, 0 },
    }
    for _, e in ipairs(edges) do
        local t = self:CreateTexture(nil, "BORDER")
        t:SetPoint(e[1], e[3], e[4]); t:SetPoint(e[2], e[5], e[6])
        if e[1] == "TOPLEFT" and e[2] == "TOPRIGHT" then t:SetPoint("BOTTOMRIGHT", self, "TOPRIGHT", 0, -3) end
        t:SetColorTexture(0.55, 0.55, 0.6, 1)
        self._backdrop[#self._backdrop + 1] = t
    end
end
function Frame:SetBackdropColor(r, g, b, a) if self._backdrop then self._backdrop[1]:SetColorTexture(r, g, b, a or 1) end end
function Frame:SetBackdropBorderColor(r, g, b, a) if self._backdrop then for i = 2, #self._backdrop do self._backdrop[i]:SetColorTexture(r, g, b, a or 1) end end end

local function NewFrame(kind, name, parent, template)
    local f = NewRegion(Frame, parent)
    f._kind, f._kids, f._regions, f._scripts, f._events = kind, {}, {}, {}, {}
    f._level = parent and parent._level + 1 or 0
    f._strata = parent and parent._strata or 3
    if kind == "Button" or kind == "CheckButton" then f._clicks, f._mouse = { Left = true }, true end
    if kind == "CheckButton" then f._check = true end
    if parent then parent._kids[#parent._kids + 1] = f end
    if name then _G[name] = f; f._name = name end
    for t in tostring(template or ""):gmatch("[^,%s]+") do
        if TEMPLATES[t] then TEMPLATES[t](f) end
    end
    frames[#frames + 1] = f
    Reorder()
    return f
end

function CreateFrame(kind, name, parent, template)
    return NewFrame(kind or "Frame", name, parent or UIParent, template)
end

UIParent = NewFrame("Frame", "UIParent", nil)
UIParent._scale = 1
function UIParent:_Rect() return 0, 0, screenW, screenH end
WorldFrame = UIParent

------------------------------------------------------------------------
-- Errors: kept for the page (and the tests), the game keeps going
------------------------------------------------------------------------
WOW.errors = {}
function WOW.Error(err)
    local e = tostring(err)
    if #WOW.errors < 50 then WOW.errors[#WOW.errors + 1] = e end
end
function geterrorhandler() return WOW.Error end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
function WOW.Event(name, ...)
    for _, f in ipairs(frames) do
        if f._events[name] then Run(f, "OnEvent", name, ...) end
    end
end

------------------------------------------------------------------------
-- Keys and the mouse
------------------------------------------------------------------------
WOW.held = {}
-- top first: the order things are drawn in, last drawn is on top
local function Order(a, b)
    if a._strata ~= b._strata then return a._strata > b._strata end
    if a._level ~= b._level then return a._level > b._level end
    return a._id > b._id
end
function WOW.Key(down, key)
    WOW.held[key] = down or nil
    local list = {}
    for _, f in ipairs(frames) do
        if f._keys and f:IsVisible() then list[#list + 1] = f end
    end
    table.sort(list, Order)
    for _, f in ipairs(list) do
        Run(f, down and "OnKeyDown" or "OnKeyUp", key)
        if not f._propagate then return true end
    end
    return false
end

local press             -- the frame a button went down on, and which button
local function Clip(f)  -- the box it can be clicked in, after the frames that clip it
    local l, b, r, t = f:_Rect()
    if not l then return end
    local s = f:GetEffectiveScale()
    l, b, r, t = l * s, b * s, r * s, t * s
    local p = f._parent
    while p do
        if p._clips then
            local pl, pb, pr, pt = p:_Rect()
            if pl then
                local ps = p:GetEffectiveScale()
                l, b, r, t = max(l, pl * ps), max(b, pb * ps), min(r, pr * ps), min(t, pt * ps)
            end
        end
        p = p._parent
    end
    return l, b, r, t
end
local function Under(x, y)    -- x, y in UI units from the bottom left
    local best
    for _, f in ipairs(frames) do
        if f._mouse and f:IsVisible() then
            local l, b, r, t = Clip(f)
            if l and x >= l and x <= r and y >= b and y <= t and (not best or Order(f, best)) then best = f end
        end
    end
    return best
end
WOW.Under = Under
local BUTTONS = { "LeftButton", "RightButton", "MiddleButton" }
function WOW.Mouse(kind, x, y, button)
    -- pixels from the top left into WoW's: from the bottom left
    cursorX, cursorY = x, screenH * PX - y
    local ux, uy = cursorX / PX, cursorY / PX
    local f = Under(ux, uy)
    if f ~= WOW.over then
        local old = WOW.over
        WOW.over = f
        if old then Run(old, "OnLeave") end
        if f then Run(f, "OnEnter", true) end
    end
    local name = BUTTONS[(button or 0) + 1] or "LeftButton"
    if kind == "down" then
        press = f and { f, name, ux, uy } or nil
        if f then Run(f, "OnMouseDown", name) end
    elseif kind == "up" then
        local p = press
        press = nil
        if p then
            Run(p[1], "OnMouseUp", name)
            if p[1]._dragging then p[1]._dragging = nil; Run(p[1], "OnDragStop") end
            local c = p[1]._clicks
            if f == p[1] and c and (c.any or c[name:gsub("Button$", "")]) then
                if f._check and not f._disabled then f:SetChecked(not f._checked) end
                if not f._disabled then Run(f, "OnClick", name, false) end
            end
        end
    elseif kind == "move" and press and press[1]._drag and not press[1]._dragging then
        if math.abs(ux - press[3]) + math.abs(uy - press[4]) > 4 then
            press[1]._dragging = true
            Run(press[1], "OnDragStart", press[2])
        end
    end
end

------------------------------------------------------------------------
-- One frame: OnUpdate for everything showing, then the list of things to draw
------------------------------------------------------------------------
function WOW.Resize(w, h, px)
    screenW, screenH, PX = w, h, px or 1
    Bump()
end

-- Every visible texture and text, bottom first, as one string the page splits on tabs.
-- Each item starts with a letter, then a fixed number of fields:
--   P index path                        (a texture file the first time it's used)
--   T x y w h file u0 u1 v0 v1 r g b a add rot clip    (a picture)
--   C x y w h r g b a add rot clip      (a plain colour)
--   S x y w h size r g b a outline justH justV nowrap clip text
--   K index x y w h                     (a clipping box, used by later items)
--   A kind file volume                  (a sound or music; music with no file stops it)
-- x, y, w, h are pixels with y from the top.
local files, nfiles = {}, 0
local buf, n
local function R(v) return floor(v + 0.5) end

local sortedFrames, sortedAt = {}, -1
local function RegionOrder(a, b)
    if a._layer ~= b._layer then return a._layer < b._layer end
    if a._sub ~= b._sub then return a._sub < b._sub end
    return a._id < b._id
end

function WOW.Draw()
    buf, n = {}, 0
    -- sounds asked for since last time
    for _, s in ipairs(out) do buf[n + 1], buf[n + 2], buf[n + 3], buf[n + 4] = "A", s[1], s[2], s[3]; n = n + 4 end
    out = {}
    if sortedAt ~= order then
        sortedFrames = {}
        for i, f in ipairs(frames) do if f ~= UIParent then sortedFrames[#sortedFrames + 1] = f end end
        table.sort(sortedFrames, function(a, b) return Order(b, a) end)
        sortedAt = order
    end
    -- what shows, and how see-through, worked out once per frame for each frame
    local vis, alphaOf, clipOf = { [UIParent] = true }, { [UIParent] = 1 }, { [UIParent] = false }
    local nclips = 0
    local function Visible(f)
        local v = vis[f]
        if v == nil then
            local p = f._parent
            v = f._shown and (p == nil or Visible(p)) or false
            vis[f] = v
            if v then
                alphaOf[f] = (p and alphaOf[p] or 1) * (f._alpha or 1)
                -- the clipping box: the parent's, cut down by this frame's own if it clips
                local c = p and clipOf[p] or false
                if f._clips then
                    local l, b, r, t = f:_Rect()
                    if l then
                        local s = f:GetEffectiveScale()
                        l, b, r, t = l * s, b * s, r * s, t * s
                        if c then l, b, r, t = max(c[1], l), max(c[2], b), min(c[3], r), min(c[4], t) end
                        nclips = nclips + 1
                        c = { l, b, r, t, nclips }
                        buf[n + 1], buf[n + 2], buf[n + 3], buf[n + 4], buf[n + 5], buf[n + 6] =
                            "K", nclips, R(l * PX), R((screenH - t) * PX), R(max(0, r - l) * PX), R(max(0, t - b) * PX)
                        n = n + 6
                    end
                end
                clipOf[f] = c
            end
        end
        return v
    end
    local over = WOW.over
    for _, f in ipairs(sortedFrames) do
        if f._shown and Visible(f) then
            local s = f:GetEffectiveScale()
            local c = clipOf[f]
            local clip = c and c[5] or 0
            local alpha = alphaOf[f]
            local regs = f._sorted
            if not regs then
                regs = {}
                for i, r in ipairs(f._regions) do regs[i] = r end
                table.sort(regs, RegionOrder)
                f._sorted = regs
            end
            local sp = s * PX
            for _, r in ipairs(regs) do
                if r._shown and (r._layer ~= 5 or over == f) then
                    local l, b, rr, t = r:_Rect()
                    if l then
                        local x, y = R(l * sp), R((screenH - t * s) * PX)
                        local w, h = R(rr * sp) - x, R((screenH - b * s) * PX) - y
                        local a = alpha * r._alpha
                        if r._isText then
                            local str = r._text
                            if str and str ~= "" then
                                local col = r._color
                                if str:find("[\t\n]") then str = str:gsub("\t", " "):gsub("\n", "\r") end
                                buf[n + 1], buf[n + 2], buf[n + 3], buf[n + 4], buf[n + 5], buf[n + 6], buf[n + 7], buf[n + 8], buf[n + 9], buf[n + 10],
                                    buf[n + 11], buf[n + 12], buf[n + 13], buf[n + 14], buf[n + 15], buf[n + 16] =
                                    "S", x, y, w, h, floor(r._size * sp * 10 + 0.5) / 10, col[1], col[2], col[3], (col[4] or 1) * a,
                                    r._outline and 1 or 0, r._jh or "CENTER", r._jv or "MIDDLE", (r._nowrap or not r._w or r._w <= 0) and 1 or 0, clip, str
                                n = n + 16
                            end
                        elseif r._color then
                            local col = r._color
                            buf[n + 1], buf[n + 2], buf[n + 3], buf[n + 4], buf[n + 5], buf[n + 6], buf[n + 7], buf[n + 8], buf[n + 9], buf[n + 10], buf[n + 11], buf[n + 12] =
                                "C", x, y, w, h, col[1], col[2], col[3], col[4] * a, r._add and 1 or 0, r._rot or 0, clip
                            n = n + 12
                        elseif r._file then
                            local file = r._file
                            local id = files[file]
                            if not id then
                                nfiles = nfiles + 1; id = nfiles; files[file] = id
                                buf[n + 1], buf[n + 2], buf[n + 3] = "P", id, tostring(file); n = n + 3
                            end
                            local tc, vc = r._tc, r._vc
                            local c8 = r._tc8
                            if c8 then
                                local cr, cg, cb, ca = 1, 1, 1, 1
                                if vc then cr, cg, cb, ca = vc[1], vc[2], vc[3], vc[4] or 1 end
                                buf[n + 1], buf[n + 2], buf[n + 3], buf[n + 4], buf[n + 5], buf[n + 6] = "Q", x, y, w, h, id
                                for k = 1, 8 do buf[n + 6 + k] = c8[k] end
                                buf[n + 15], buf[n + 16], buf[n + 17], buf[n + 18], buf[n + 19], buf[n + 20], buf[n + 21] =
                                    cr, cg, cb, ca * a, r._add and 1 or 0, r._wrap and 1 or 0, clip
                                n = n + 21
                            else
                            local u0, u1, v0, v1 = 0, 1, 0, 1
                            if tc then u0, u1, v0, v1 = tc[1], tc[2], tc[3], tc[4] end
                            local cr, cg, cb, ca = 1, 1, 1, 1
                            if vc then cr, cg, cb, ca = vc[1], vc[2], vc[3], vc[4] or 1 end
                            buf[n + 1], buf[n + 2], buf[n + 3], buf[n + 4], buf[n + 5], buf[n + 6], buf[n + 7], buf[n + 8], buf[n + 9], buf[n + 10],
                                buf[n + 11], buf[n + 12], buf[n + 13], buf[n + 14], buf[n + 15], buf[n + 16], buf[n + 17] =
                                "T", x, y, w, h, id, u0, u1, v0, v1, cr, cg, cb, ca * a, r._add and 1 or 0, r._rot or 0, clip
                            n = n + 17
                            end
                        end
                    end
                end
            end
        end
    end
    return table.concat(buf, "\t")
end
-- the page forgets its texture list (it reloaded): send every file again
function WOW.ForgetFiles() files, nfiles = {}, 0 end

function WOW.Frame(dt)
    WOW.now = (WOW.now or 0) + dt
    for _, f in ipairs(frames) do
        if f._scripts.OnUpdate and f:IsVisible() then Run(f, "OnUpdate", dt) end
    end
    if WOW.After then local ok, err = pcall(WOW.After) if not ok then WOW.Error(err) end end
    return WOW.Draw()
end
function GetTime() return WOW.now or 0 end

-- for tests: where a frame's centre is, in pixels from the top left
function WOW.Where(f)
    local x, y = f:GetCenter()
    if not x then return end
    local sc = f:GetEffectiveScale()
    return x * sc * PX, (screenH - y * sc) * PX
end
function WOW.Find(test)
    for _, f in ipairs(frames) do if f:IsVisible() and test(f) then return f end end
end

-- for tests: every visible text
function WOW.Texts()
    local t = {}
    for _, f in ipairs(frames) do
        if f:IsVisible() then
            for _, r in ipairs(f._regions) do
                if r._text and r._text ~= "" and r._shown then t[#t + 1] = r._text end
            end
        end
    end
    return t
end
WOW.All = frames

return WOW
