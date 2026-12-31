-- MilkTable: what the boards share: pictures, a small animation runner, card
-- and die pieces, and the player nameplate.
local _, MT = ...
MT.Boards = MT.Boards or {}
local K = {}
MT.Kit = K
K.ART = "Interface\\AddOns\\MilkTable\\Art\\"
K.WHITE = "Interface\\Buttons\\WHITE8X8"

function K.Tex(parent, layer, file, w, h, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    t:SetTexture(file:find("\\", 1, true) and file or (K.ART .. file))
    if w then t:SetSize(w, h or w) end
    return t
end

function K.Colour(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

-- Turns a picture, where the game can (it's only for looks).
function K.Rotate(tex, rad)
    if tex.SetRotation then pcall(tex.SetRotation, tex, rad or 0) end
end

-- Puts a picture at x, y (its middle) from the top left of "frame".
function K.At(obj, frame, x, y)
    obj:ClearAllPoints()
    obj:SetPoint("CENTER", frame, "TOPLEFT", x, -y)
end

-- animations -------------------------------------------------------------------
-- K.Run(key, seconds, step, done): calls step(p) each frame with p going 0 to 1,
-- then done(). A new run with the same key replaces the old one (its done is
-- still called, so nothing is left half-way).
local runs, loops = {}, {}
local clock = CreateFrame("Frame", nil, UIParent)
K.clock = { ticks = 0, at = nil, running = function() local n = 0; for _ in pairs(runs) do n = n + 1 end; return n end }
clock:SetScript("OnUpdate", function(_, elapsed)
    K.clock.ticks, K.clock.at = K.clock.ticks + 1, GetTime()
    local now_ = {}
    for key, r in pairs(runs) do now_[#now_ + 1] = key end   -- a finished run may start another
    for _, key in ipairs(now_) do
        local r = runs[key]
        if r then
        r.t = r.t + (elapsed or 0)
        local p = math.min(1, r.t / r.len)
        local ok, err = pcall(r.step, p)
        if not ok and MT.Caught then MT.Caught("animation step", err) end
        if p >= 1 and runs[key] == r then
            runs[key] = nil
            if r.done then
                local ok2, err2 = pcall(r.done)
                if not ok2 and MT.Caught then MT.Caught("animation end", err2) end
            end
        end
        end
    end
    local now = GetTime()
    for tex, l in pairs(loops) do
        if tex:IsVisible() then tex:SetAlpha(l.lo + (l.hi - l.lo) * (0.5 + 0.5 * math.sin(now * l.speed))) end
    end
end)
if not geterrorhandler then geterrorhandler = function() return function() end end end

function K.Run(key, seconds, step, done)
    local old = runs[key]
    if old then
        runs[key] = nil
        pcall(old.step, 1)
        if old.done then old.done() end
    end
    runs[key] = { t = 0, len = math.max(0.01, seconds), step = step, done = done }
end
function K.Running(key) return runs[key] ~= nil end
function K.Finish(key)
    local r = runs[key]
    if r then runs[key] = nil; pcall(r.step, 1); if r.done then r.done() end end
end
-- a gentle glow that comes and goes
function K.Pulse(tex, on, lo, hi, speed)
    if on then loops[tex] = { lo = lo or 0.35, hi = hi or 1, speed = speed or 4 } else loops[tex] = nil end
    tex:SetShown(on and true or false)
end

function K.EaseOut(p) return 1 - (1 - p) ^ 3 end
function K.Lerp(a, b, p) return a + (b - a) * p end

-- shared look ----------------------------------------------------------------------
-- seat colours: red, yellow, blue, green
K.SEAT = { { 0.9, 0.22, 0.2 }, { 1, 0.8, 0.12 }, { 0.25, 0.55, 1 }, { 0.3, 0.82, 0.35 } }
K.LEVEL_COLOUR = { easy = { 0.4, 0.85, 0.4 }, normal = { 1, 0.82, 0.2 }, hard = { 1, 0.3, 0.25 } }

-- A big rounded panel (tinted).
function K.Panel(parent, w, h, r, g, b, a)
    local t = K.Tex(parent, "BACKGROUND", "panel", w, h)
    t:SetVertexColor(r, g, b, a or 1)
    return t
end

-- nameplates --------------------------------------------------------------------
local CLASS_COORDS = CLASS_ICON_TCOORDS or {
    WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
    DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
    PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 }, PALADIN = { 0, 0.25, 0.5, 0.75 },
}

local function Realm() return (GetNormalizedRealmName and GetNormalizedRealmName()) or "" end
-- The unit (you, or someone in your group) for a player's name, for their portrait.
function K.UnitFor(name)
    if MT.IsMe(name) then return "player" end
    if not (UnitName and IsInGroup and IsInGroup()) then return nil end
    local list = {}
    if IsInRaid and IsInRaid() then for i = 1, 40 do list[#list + 1] = "raid" .. i end
    else for i = 1, 4 do list[#list + 1] = "party" .. i end end
    for _, u in ipairs(list) do
        local n, r = UnitName(u)
        if n and (n .. "-" .. ((r and r ~= "") and r or Realm())) == name then return u end
    end
end

-- The game won't crop (SetTexCoord) a picture that has a mask, so the mask comes off first.
local function Crop(tex, ...)
    if tex.msMasked then
        if tex.SetMask then pcall(tex.SetMask, tex, "") end
        tex.msMasked = nil
    end
    pcall(tex.SetTexCoord, tex, ...)
end
K.Crop = Crop
local function RoundOff(tex)
    if tex.SetMask and pcall(tex.SetMask, tex, "Interface\\CharacterFrame\\TempPortraitAlphaMask") then tex.msMasked = true end
end

-- A nameplate: portrait in a ring, the name in class colours, and a line
-- like "Level 60 Orc Warrior" (or "Computer - Hard"). Hover for the guild.
function K.Plate(parent, w)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(w or 176, 46)
    p.glow = K.Tex(p, "BACKGROUND", "glow")
    p.glow:SetPoint("TOPLEFT", -18, 14); p.glow:SetPoint("BOTTOMRIGHT", 18, -14)
    p.glow:SetVertexColor(1, 0.85, 0.3, 1)
    p.glow:Hide()
    p.bg = K.Panel(p, 10, 10, 0.1, 0.1, 0.13, 0.95)
    p.bg:SetAllPoints()
    p.stripe = K.Colour(p, "BORDER", 1, 1, 1, 1)
    p.stripe:SetPoint("TOPLEFT", 46, -4); p.stripe:SetPoint("BOTTOMLEFT", 46, 4); p.stripe:SetWidth(3)
    p.face = p:CreateTexture(nil, "ARTWORK")
    p.face:SetSize(36, 36)
    p.face:SetPoint("LEFT", 5, 0)
    p.ring = K.Tex(p, "OVERLAY", "ring", 42, 42)
    p.ring:SetPoint("CENTER", p.face, "CENTER")
    p.name = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.name:SetPoint("TOPLEFT", 54, -8)
    p.name:SetSize((w or 176) - 60, 14)
    p.name:SetJustifyH("LEFT")
    p.sub = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.sub:SetPoint("TOPLEFT", 54, -26)
    p.sub:SetSize((w or 176) - 60, 12)
    p.sub:SetJustifyH("LEFT")
    p.sub:SetTextColor(0.75, 0.75, 0.78)
    p:EnableMouse(true)
    p:SetScript("OnEnter", function(self)
        if not (GameTooltip and self.who) then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.nameText or "?")
        if self.subText then GameTooltip:AddLine(self.subText, 1, 1, 1) end
        if self.guild and self.guild ~= "" then GameTooltip:AddLine("<" .. self.guild .. ">", 0.25, 1, 0.25) end
        GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return p
end

-- Fills a nameplate for seat i of table t.
function K.SetPlate(p, t, i)
    local name = t and t.seats[i]
    p.who = name
    if not name then p:Hide() return end
    p:Show()
    local seatCol = K.SEAT[i] or K.SEAT[1]
    p.stripe:SetVertexColor(seatCol[1], seatCol[2], seatCol[3], 1)
    Crop(p.face, 0, 1, 0, 1)
    local computer = MT.IsComputer(name) or (t.ai[i] and true)
    if MT.IsComputer(name) then
        local lv = t.level or "normal"
        local c = K.LEVEL_COLOUR[lv]
        p.face:SetTexture(K.ART .. "bot")
        p.ring:SetVertexColor(c[1], c[2], c[3])
        p.name:SetText(name)
        p.name:SetTextColor(0.75, 0.85, 1)
        p.subText = "Computer - " .. (MT.LEVEL_NAMES[lv] or lv)
        p.guild = nil
    else
        local prof = MT.Profile(name)
        local unit = K.UnitFor(name)
        if unit and SetPortraitTexture then
            SetPortraitTexture(p.face, unit)
            RoundOff(p.face)
        elseif prof and CLASS_COORDS[prof.class] then
            p.face:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
            Crop(p.face, unpack(CLASS_COORDS[prof.class]))
        else
            p.face:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            RoundOff(p.face)
        end
        p.ring:SetVertexColor(1, 0.82, 0.35)
        local short = MT.Short(name)
        p.name:SetText(MT.IsMe(name) and (short .. "  |cff9d9d9d(you)|r") or short)
        local cc = prof and RAID_CLASS_COLORS and RAID_CLASS_COLORS[prof.class]
        if cc then p.name:SetTextColor(cc.r, cc.g, cc.b) else p.name:SetTextColor(1, 1, 1) end
        if prof and (prof.level or 0) > 0 then
            local className = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[prof.class])
                or (prof.class ~= "" and (prof.class:sub(1, 1) .. prof.class:sub(2):lower())) or ""
            p.subText = ("Level %d %s %s"):format(prof.level, prof.race or "", className):gsub("%s+", " ")
        else
            p.subText = "MilkTable player"
        end
        if t.ai[i] then p.subText = "A computer plays for them" end
        p.guild = prof and prof.guild
    end
    p.nameText = MT.Short(name)
    p.sub:SetText(p.subText)
    if computer and not MT.IsComputer(name) then p.sub:SetTextColor(1, 0.6, 0.3) else p.sub:SetTextColor(0.75, 0.75, 0.78) end
end

-- Shows the glow on whoever's turn it is.
function K.PlateTurn(p, on) K.Pulse(p.glow, on, 0.25, 0.85, 4) end

-- cards ----------------------------------------------------------------------------
K.CARD = { R = { 0.86, 0.2, 0.18 }, G = { 0.16, 0.62, 0.3 }, B = { 0.18, 0.42, 0.9 }, Y = { 0.96, 0.78, 0.12 }, W = { 0.1, 0.1, 0.12 } }
local INK = { R = { 0.75, 0.12, 0.1 }, G = { 0.1, 0.5, 0.22 }, B = { 0.12, 0.32, 0.78 }, Y = { 0.78, 0.55, 0 }, W = { 0.1, 0.1, 0.12 } }

-- A card that can show any face, or its back.
function K.Card(parent, w, h)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(w, h)
    c.shadow = K.Colour(c, "BACKGROUND", 0, 0, 0, 0.35)
    c.shadow:SetPoint("TOPLEFT", 3, -3); c.shadow:SetPoint("BOTTOMRIGHT", 3, -3)
    c.base = K.Tex(c, "BORDER", "card"); c.base:SetAllPoints()
    c.face = K.Tex(c, "ARTWORK", "face"); c.face:SetAllPoints()
    c.diamond = K.Tex(c, "ARTWORK", "diamond", w * 0.78, w * 0.9, 1)
    c.diamond:SetPoint("CENTER")
    c.icon = K.Tex(c, "OVERLAY", "skip", w * 0.55, w * 0.55)
    c.icon:SetPoint("CENTER")
    c.big = c:CreateFontString(nil, "OVERLAY", w >= 54 and "GameFontNormalHuge" or "GameFontNormalLarge")
    c.big:SetPoint("CENTER", 0, 1)
    c.tl = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.tl:SetPoint("TOPLEFT", 6, -6)
    c.br = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.br:SetPoint("BOTTOMRIGHT", -6, 6)
    c.back = K.Tex(c, "OVERLAY", "cardback", nil, nil, 2); c.back:SetAllPoints(); c.back:Hide()
    c.glow = K.Tex(c, "BACKGROUND", "glow", nil, nil, -1)
    c.glow:SetPoint("TOPLEFT", -14, 14); c.glow:SetPoint("BOTTOMRIGHT", 14, -14)
    c.glow:SetVertexColor(1, 0.9, 0.4, 0.9); c.glow:Hide()
    c.dim = K.Colour(c, "OVERLAY", 0, 0, 0, 0.45)
    c.dim:SetDrawLayer("OVERLAY", 3)
    c.dim:SetAllPoints(); c.dim:Hide()
    return c
end

local SHORT = { S = "", V = "", D = "+2" }
function K.CardFace(c, card)
    c.back:Hide()
    c.card = card
    local col = card:sub(1, 1)
    local k = card:sub(2)
    local tint = K.CARD[col] or K.CARD.W
    c.face:SetVertexColor(tint[1], tint[2], tint[3])
    local wild = col == "W"
    c.diamond:SetShown(not wild)
    local ink = INK[col] or INK.W
    c.icon:SetVertexColor(1, 1, 1)
    if wild then
        c.icon:SetTexture(K.ART .. "wild"); c.icon:Show()
        c.big:SetText("")   -- the corners say +4
        c.big:SetTextColor(1, 1, 1)
        c.tl:SetText(card == "W4" and "+4" or "W"); c.br:SetText(card == "W4" and "+4" or "W")
    elseif k == "S" or k == "V" then
        c.icon:SetTexture(K.ART .. (k == "S" and "skip" or "rev")); c.icon:Show()
        c.icon:SetVertexColor(ink[1], ink[2], ink[3])
        c.big:SetText("")
        local s = k == "S" and "S" or "R"
        c.tl:SetText(s); c.br:SetText(s)
    else
        c.icon:Hide()
        local text = SHORT[k] or k
        c.big:SetText(text)
        c.big:SetTextColor(ink[1], ink[2], ink[3])
        c.tl:SetText(text); c.br:SetText(text)
    end
end

function K.CardBack(c)
    c.card = nil
    c.back:Show()
end

-- dice --------------------------------------------------------------------------
local PIPS = { [1] = { 5 }, [2] = { 3, 7 }, [3] = { 3, 5, 7 }, [4] = { 1, 3, 7, 9 }, [5] = { 1, 3, 5, 7, 9 }, [6] = { 1, 3, 4, 6, 7, 9 } }
function K.Die(parent, size)
    local d = CreateFrame("Button", nil, parent)
    d:SetSize(size, size)
    d.shadow = K.Tex(d, "BACKGROUND", "glow")
    d.shadow:SetPoint("TOPLEFT", -4, -2); d.shadow:SetPoint("BOTTOMRIGHT", 8, -10)
    d.shadow:SetVertexColor(0, 0, 0, 0.6)
    d.kept = K.Tex(d, "BACKGROUND", "glow", nil, nil, 1)
    d.kept:SetPoint("TOPLEFT", -14, 14); d.kept:SetPoint("BOTTOMRIGHT", 14, -14)
    d.kept:SetVertexColor(1, 0.82, 0.2, 1)
    d.kept:Hide()
    d.body = K.Tex(d, "BORDER", "die"); d.body:SetAllPoints()
    d.pips = {}
    local step, pipSize = size * 0.27, size * 0.2
    for p = 1, 9 do
        local x, y = (p - 1) % 3, math.floor((p - 1) / 3)
        local pip = K.Tex(d, "ARTWORK", "pip", pipSize, pipSize)
        pip:SetPoint("CENTER", d, "CENTER", (x - 1) * step, (1 - y) * step)
        d.pips[p] = pip
    end
    local hl = K.Colour(d, "HIGHLIGHT", 1, 1, 1, 0.12)
    hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
    return d
end

function K.DieFace(d, face)
    local on = {}
    for _, p in ipairs(PIPS[face] or {}) do on[p] = true end
    for p = 1, 9 do d.pips[p]:SetShown(on[p] or false) end
end
