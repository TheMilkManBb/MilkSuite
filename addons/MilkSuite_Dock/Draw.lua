-- Stream Dock: draws its dot strip in a corner (beside Mini Screen's if they share
-- one) and keeps it fresh. The MilkSuite Log app reads it for the N4's buttons.
local ADDON_NAME, D = ...
_G.MilkSuite_Dock = D

D.DEFAULTS = { on = false, corner = "TOPLEFT", block = 3 }
local CORNERS = { TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }

function D.SetUpDB()
    local db = type(MilkSuite_DockDB) == "table" and MilkSuite_DockDB or {}
    MilkSuite_DockDB = db
    for k, v in pairs(D.DEFAULTS) do if db[k] == nil then db[k] = v end end
    if not CORNERS[db.corner] then db.corner = "TOPLEFT" end
    db.block = math.max(3, math.min(5, math.floor(tonumber(db.block) or 3)))
    D.db = db
    return db
end

local strip = CreateFrame("Frame", "MilkSuite_DockStrip", UIParent)
strip:SetFrameStrata("TOOLTIP")
strip:SetFrameLevel(9000)
if strip.SetIgnoreParentScale then strip:SetIgnoreParentScale(true) end
strip:Hide()
D.strip = strip
D.tex = {}
for i = 1, D.Strip.BLOCKS do
    local t = strip:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(0, 0, 0, 1)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    D.tex[i] = t
end

function D.PixelSize()
    local _, h = 0, 768
    if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
    if not h or h <= 0 then h = 768 end
    return 768 / h / (strip:GetEffectiveScale() or 1)
end

function D.Layout()
    local db = D.db
    if not db then return end
    local px = D.PixelSize()
    local b = db.block * px
    -- Next to Mini Screen's strip when it's on in the same corner (one dot's gap).
    local y = 0
    local ms = MilkSuite_ScreenDB
    if type(ms) == "table" and ms.on and ms.corner == db.corner then
        local gap = (4 * (tonumber(ms.block) or 3) + db.block) * px
        y = db.corner:find("^TOP") and -gap or gap
    end
    strip:ClearAllPoints()
    strip:SetPoint(db.corner, UIParent, db.corner, 0, y)
    strip:SetSize(D.Strip.COLS * b, D.Strip.ROWS * b)
    for i, t in ipairs(D.tex) do
        local col, row = (i - 1) % D.Strip.COLS, math.floor((i - 1) / D.Strip.COLS)
        t:ClearAllPoints()
        t:SetSize(b, b)
        t:SetPoint("TOPLEFT", strip, "TOPLEFT", col * b, -row * b)
    end
    strip:SetShown(db.on)
end

function D.SetEnabled(on)
    if not D.db then return end
    D.db.on = on and true or false
    D.Keys.Set(D.db.on)
    D.Layout()
end

local function Paint(blocks)
    for i, c in ipairs(blocks) do D.tex[i]:SetColorTexture(c[1] / 3, c[2] / 3, c[3] / 3, 1) end
end

-- A new frame within a quarter second of a change, otherwise once a second.
local acc, scanAcc, seq, lastStill = 0, 0, 0, nil
local function Same(a, b)
    if not b or #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end
strip:SetScript("OnUpdate", function(_, elapsed)
    acc, scanAcc = acc + elapsed, scanAcc + elapsed
    if scanAcc < 0.25 - 1e-6 then return end
    scanAcc = 0
    local still = D.Info.Payload(D.Keys.Ready(), true)   -- the session clock alone isn't a change
    if Same(still, lastStill) and acc < 1 - 1e-6 then return end
    acc, lastStill = 0, still
    local p = D.Info.Payload(D.Keys.Ready())
    seq = (seq + 1) % 4095
    Paint(D.Strip.Frame(seq, p))
end)

local boot = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP",
        "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do boot:RegisterEvent(e) end
boot:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then return end
        D.SetUpDB()
        D.Info.StartSession(D.db)
        D.Keys.Set(D.db.on)
        D.Layout()
    elseif event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP" then
        D.Info.CountXP()
    else
        D.Layout()
    end
end)
