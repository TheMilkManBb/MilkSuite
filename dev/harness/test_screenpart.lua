-- Mini Screen: the part in the game. It loads, keeps its settings safe, paints a
-- sharp strip at any UI scale, and switches pages from commands and its button.
-- lua5.1 test_screenpart.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local Decode = dofile(arg[2] .. "/strip_decode.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

-- Record what gets drawn: colours, sizes and places.
local function Record(o)
    o.SetColorTexture = function(t, r, g, b) t._rgb = { r, g, b } end
    o.SetSize = function(t, w, h) t._w, t._h = w, h end
    o.SetPoint = function(t, ...) t._pt = { ... } end
    o.ClearAllPoints = function(t) t._pt = nil end
    return o
end
local realCreate = CreateFrame
CreateFrame = function(...)
    local f = Record(realCreate(...))
    local ct = f.CreateTexture
    f.CreateTexture = function(self, ...) return Record(ct(self, ...)) end
    return f
end
function GetPhysicalScreenSize() return 1920, 1080 end
BAGS = { [0] = { size = 16, [3] = { 2287, 12, 1 } } }
C_Container = {
    GetContainerNumSlots = function(b) return BAGS[b] and BAGS[b].size or 0 end,
    GetContainerItemInfo = function(b, s)
        local it = BAGS[b] and BAGS[b][s]
        if it then return { itemID = it[1], stackCount = it[2], quality = it[3] } end
    end,
    ContainerIDToInventoryID = function(b) return 30 + b end,
}
function GetInventoryItemID() return nil end
MONEY = 4321

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.1)
check(#ERRORS == 0, "loads with no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))

-- Registered and kept safe like every part.
local db = MilkSuite_ScreenDB
check(type(db) == "table", "MilkSuite_ScreenDB exists")
db = db or {}
check(db.on == false, "the strip starts off")
check(db.corner == "TOPLEFT" and db.block == 3 and db.button == true and db.page == 1, "default settings")
check(Suite.MODULE_ADDONS.screen and Suite.MODULE_ADDONS.screen.addon == "MilkSuite_MiniScreen", "the core lists the part")
local inOrder = false
for _, k in ipairs(Suite.MODULE_ORDER) do if k == "screen" then inOrder = true end end
check(inOrder, "Mini Screen has a tab")
local declared = false
for _, d in ipairs(Suite.DATA) do if d.var == "MilkSuite_ScreenDB" and d.module == "screen" then declared = true end end
check(declared, "the core keeps the settings safe (Suite.DATA)")
local toc = ReadToc("MilkSuite_MiniScreen")
check(not toc.fields.SavedVariables, "the part declares no saved tables itself")
check(toc.fields["X-MilkSuite-About"] == Suite.MODULE_ADDONS.screen.about, "About line matches the core")
local core = ReadToc("MilkSuite")
check(core.fields.SavedVariables:find("MilkSuite_ScreenDB", 1, true) ~= nil, "core TOC declares MilkSuite_ScreenDB")
check(core.fields["X-MilkSuite-Parts"]:find("MilkSuite_MiniScreen", 1, true) ~= nil, "core TOC lists the part")

local MS = _G.MilkSuite_MiniScreen
local strip = _G.MilkSuite_ScreenStrip
check(MS and strip, "the strip frame exists")
check(strip and not strip:IsShown(), "and is hidden while off")

local function Read()
    local blocks = {}
    for i = 1, 192 do
        local c = MS.tex[i]._rgb
        blocks[i] = { math.floor(c[1] * 3 + 0.5), math.floor(c[2] * 3 + 0.5), math.floor(c[3] * 3 + 0.5) }
    end
    return Decode(blocks)
end
local SIZE = { 2, 5, 6, 9 }
local function Has(bytes, rec)
    local i = 1
    while i <= #bytes do
        local same = true
        for k = 1, #rec do if bytes[i + k - 1] ~= rec[k] then same = false end end
        if same then return true end
        i = i + (SIZE[bytes[i]] or 1e9)
    end
    return false
end

Suite.modules.screen.SetEnabled(true)
check(db.on == true and strip:IsShown(), "turning it on shows the strip")
check(strip:GetFrameStrata() == "TOOLTIP", "the strip sits above everything")
local found, okAll, seqs, firstThree = false, true, {}, {}
for i = 1, 20 do
    Tick(0.1)
    local seq, bytes, ok = Read()
    okAll = okAll and ok
    seqs[seq] = true
    if i <= 3 then firstThree[seq] = true end
    if Has(bytes, MS.Strip.Record.slot(0, 3, 2287, 12, 1)) then found = true end
end
check(okAll, "every painted frame decodes")
check(found, "the stack of 12 in backpack slot 3 reaches the strip")
local n = 0
for _ in pairs(firstThree) do n = n + 1 end
check(n == 3, "a new frame every 0.1 s while things are being sent")

-- Sharp at any UI scale: each block is exactly `block` real pixels.
for _, sc in ipairs({ 1, 0.64, 1.15 }) do
    strip.GetEffectiveScale = function() return sc end
    MS.Layout()
    local px = MS.tex[50]._w * sc * 1080 / 768
    local x = MS.tex[50]._pt[4] * sc * 1080 / 768
    check(math.abs(px - 3) < 1e-6 and math.abs(x - 3) < 1e-6, ("UI scale %.2f: blocks are 3 real pixels, on whole pixels"):format(sc))
end
db.block = 5; MS.Layout()
check(math.abs(MS.tex[1]._w * 1.15 * 1080 / 768 - 5) < 1e-6, "bigger blocks for high UI scales")
db.block = 3
db.corner = "BOTTOMRIGHT"; MS.Layout()
check(strip._pt and strip._pt[1] == "BOTTOMRIGHT" and strip._pt[3] == "BOTTOMRIGHT", "the corner can be changed")
db.corner = "TOPLEFT"; MS.Layout()

-- Pages from commands.
Slash("/milk screen gold"); Tick(0.1)
local _, bytes = Read()
check(db.page == 2 and bytes[1] == 1 and bytes[2] == 2, "/milk screen gold picks the Gold page")
Slash("/miniscreen map"); Tick(0.1)
_, bytes = Read()
check(db.page == 3 and bytes[2] == 3, "/miniscreen map picks the Minimap page")
Slash("/miniscreen"); Tick(0.1)
check(db.page == 1, "/miniscreen alone goes to the next page")
Slash("/milk screen")
check(MilkSuiteFrame and MilkSuiteFrame:IsShown() and Suite.db.lastTab == "screen", "/milk screen opens the tab")
MilkSuiteFrame:Hide()

-- The test pattern for setting up.
db.test = true; Tick(0.2)
local seq
seq, bytes = Read()
check(seq == 4095 and #bytes == 2 and bytes[1] == 1 and bytes[2] == 9, "the test pattern paints a fixed frame")
db.test = false

-- Quiet when nothing changes: one frame a second.
for _ = 1, 40 do Tick(0.1) end
local before = Read()
for _ = 1, 20 do Tick(0.1); if Read() ~= before then break end end
before = Read()
Tick(0.5)
check(Read() == before, "no new frame within half a second once everything is sent")
Tick(0.6)
check(Read() ~= before, "but still one about every second, for an app that starts late")

-- The page button.
local b = _G.MilkSuite_ScreenButton
check(b and b:IsShown(), "the page button shows while the strip is on")
local p = db.page
b:Click("LeftButton")
check(db.page == p % 3 + 1, "clicking it goes to the next page")
b:Click("LeftButton"); b:Click("LeftButton")
check(db.page == p, "and around again")
if b and b._scripts.OnDragStop then
    b.GetPoint = function() return "CENTER", UIParent, "CENTER", 120, -40 end
    b._scripts.OnDragStop(b)
end
check(type(db.pos) == "table" and db.pos[4] == 120 and db.pos[5] == -40, "dragging it remembers where")
db.button = false; MS.Layout()
check(not b:IsShown(), "it can be hidden")
db.button = true; MS.Layout()

Suite.modules.screen.SetEnabled(false)
check(not strip:IsShown() and not b:IsShown(), "turning it off hides the strip and the button")

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
