-- Mini Screen: draws the dot strip in a corner of the screen, the small page
-- button, and /miniscreen. The MilkSuite Log app reads the strip and shows your
-- bags, gold or minimap on a second monitor. The app only looks; it never
-- touches the game.
local ADDON_NAME, MS = ...
_G.MilkSuite_MiniScreen = MS

MS.DEFAULTS = { on = false, corner = "TOPLEFT", block = 3, button = true, page = 1, test = false }
MS.PAGE_NAMES = { "Bags", "Gold", "Minimap" }
MS.PAGE_ICONS = { "Interface\\Icons\\INV_Misc_Bag_08", "Interface\\Icons\\INV_Misc_Coin_01", "Interface\\Icons\\INV_Misc_Map_01" }
local CORNERS = { TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }
local TEST_SEQ = 4095   -- frame counter kept for the test pattern

-- Fill in anything missing, in place (the core's data guard keeps the same table).
function MS.SetUpDB()
    local db = type(MilkSuite_ScreenDB) == "table" and MilkSuite_ScreenDB or {}
    MilkSuite_ScreenDB = db
    for k, v in pairs(MS.DEFAULTS) do if db[k] == nil then db[k] = v end end
    if not CORNERS[db.corner] then db.corner = "TOPLEFT" end
    db.block = math.max(3, math.min(5, math.floor(tonumber(db.block) or 3)))
    db.page = math.max(1, math.min(3, math.floor(tonumber(db.page) or 1)))
    db.test = false
    MS.db = db
    MS.State.SetPage(db.page)
    return db
end

local strip = CreateFrame("Frame", "MilkSuite_ScreenStrip", UIParent)
strip:SetFrameStrata("TOOLTIP")
strip:SetFrameLevel(9000)
if strip.SetIgnoreParentScale then strip:SetIgnoreParentScale(true) end
strip:Hide()
MS.strip = strip
MS.tex = {}
for i = 1, MS.Strip.BLOCKS do
    local t = strip:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(0, 0, 0, 1)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    MS.tex[i] = t
end

-- One real screen pixel, in this frame's units.
function MS.PixelSize()
    local _, h = 0, 768
    if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
    if not h or h <= 0 then h = 768 end
    return 768 / h / (strip:GetEffectiveScale() or 1)
end

function MS.Paint(blocks)
    for i, b in ipairs(blocks) do MS.tex[i]:SetColorTexture(b[1] / 3, b[2] / 3, b[3] / 3, 1) end
end

function MS.Layout()
    local db = MS.db
    if not db then return end
    local b = db.block * MS.PixelSize()
    strip:ClearAllPoints()
    strip:SetPoint(db.corner, UIParent, db.corner, 0, 0)
    strip:SetSize(MS.Strip.COLS * b, MS.Strip.ROWS * b)
    for i, t in ipairs(MS.tex) do
        local col, row = (i - 1) % MS.Strip.COLS, math.floor((i - 1) / MS.Strip.COLS)
        t:ClearAllPoints()
        t:SetSize(b, b)
        t:SetPoint("TOPLEFT", strip, "TOPLEFT", col * b, -row * b)
    end
    strip:SetShown(db.on)
    if MS.button then MS.button:SetShown(db.on and db.button) end
end

-- Painting: about every 0.1 s while there's news, once a second when all is sent.
local acc, scanAcc, seq, dirty = 0, 0, 0, true
strip:SetScript("OnUpdate", function(_, elapsed)
    local db = MS.db
    if not db then return end
    acc, scanAcc = acc + elapsed, scanAcc + elapsed
    local wait = (MS.State.RoundDone() and not dirty and not db.test) and 1 or 0.1
    if acc < wait - 1e-6 then return end
    acc = 0
    if db.test then MS.Paint(MS.Strip.Frame(TEST_SEQ, MS.Strip.Record.page(9))); return end
    if dirty or scanAcc >= 5 then MS.State.Scan(); dirty, scanAcc = false, 0 end
    seq = (seq + 1) % TEST_SEQ
    MS.Paint(MS.Strip.Frame(seq, MS.State.NextPayload()))
end)

function MS.SetPage(n)
    local db = MS.db
    if not db then return end
    db.page = math.max(1, math.min(3, math.floor(tonumber(n) or 1)))
    MS.State.SetPage(db.page)
    if MS.button then MS.button.icon:SetTexture(MS.PAGE_ICONS[db.page]) end
end
function MS.NextPage() MS.SetPage(MS.db and (MS.db.page % 3 + 1) or 1) end

local function BuildButton()
    local b = CreateFrame("Button", "MilkSuite_ScreenButton", UIParent)
    b:SetSize(24, 24)
    b:SetFrameStrata("MEDIUM")
    b:SetMovable(true)
    b:SetClampedToScreen(true)
    b:RegisterForDrag("LeftButton")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture(MS.PAGE_ICONS[MS.db.page])
    local pos = MS.db.pos
    b:ClearAllPoints()
    if type(pos) == "table" and pos[1] then b:SetPoint(pos[1], UIParent, pos[3] or pos[1], pos[4] or 0, pos[5] or 0)
    else b:SetPoint("TOP", UIParent, "TOP", 0, -40) end
    b:SetScript("OnClick", function() MS.NextPage() end)
    b:SetScript("OnDragStart", function(self) self:StartMoving() end)
    b:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        MS.db.pos = { p, "UIParent", rp, x, y }
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Mini screen: " .. MS.PAGE_NAMES[MS.db.page])
        GameTooltip:AddLine("Click for the next page. Drag to move.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    MS.button = b
end

local PAGE_WORDS = { bags = 1, bag = 1, gold = 2, money = 2, map = 3, minimap = 3 }
function MS.Slash(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "" or msg == "next" then MS.NextPage()
    elseif PAGE_WORDS[msg] then MS.SetPage(PAGE_WORDS[msg])
    else
        if MilkSuite and MilkSuite.Open then MilkSuite:Open("screen") end
        return
    end
    if MilkSuite and MilkSuite.Print then MilkSuite:Print("Mini screen: " .. MS.PAGE_NAMES[MS.db.page]) end
end
SLASH_MILKSUITE_SCREEN1 = "/miniscreen"
SlashCmdList.MILKSUITE_SCREEN = function(msg) MS.Slash(msg) end

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_MONEY",
        "UNIT_INVENTORY_CHANGED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do boot:RegisterEvent(e) end
boot:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then return end
        MS.SetUpDB()
        BuildButton()
        MS.Layout()
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        MS.Layout(); dirty = true
    else
        dirty = true
    end
end)
