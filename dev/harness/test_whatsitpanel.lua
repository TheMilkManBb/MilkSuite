-- Whatsit4 recipe panel: item pictures on each row, real resizing, text-size buttons.
dofile(arg[2] .. "/mockwow.lua")
local CBS = {}
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) CBS[#CBS + 1] = fn end }
local function TIPCB(tip, data) for _, cb in ipairs(CBS) do cb(tip, data) end end
Enum = Enum or {}; Enum.TooltipDataType = { Item = 0 }
IsShiftKeyDown = function() return true end
C_Item = C_Item or {}
C_Item.GetItemInfo = function(id) return "Item" .. id, "|Hitem:" .. id .. "|h[Item" .. id .. "]|h", 1 end
C_Item.GetItemIconByID = function(id) return 100000 + id end
GetItemInfo = C_Item.GetItemInfo
UnitName = function() return "Milkman" end

-- textures remember what they show (the mock drops it otherwise)
do
  local probe = CreateFrame("Frame"):CreateTexture()
  local mt = getmetatable(probe)
  local old = mt.__index
  mt.__index = function(t, k)
    if k == "SetTexture" then return function(s, v) s._tex = v end end
    if k == "GetTexture" then return function(s) return s._tex end end
    -- frames remember their size
    if k == "SetSize" then return function(s, w, h) s._w, s._h = w, h end end
    if k == "SetWidth" then return function(s, w) s._w = w end end
    if k == "SetHeight" then return function(s, h) s._h = h end end
    if k == "GetWidth" then return function(s) return s._w or 100 end end
    if k == "GetHeight" then return function(s) return s._h or 20 end end
    return old(t, k)
  end
end

local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN")
RunTimers()
Fire("PLAYER_ENTERING_WORLD", true, false)
Tick(0.6)

local fails = 0
local out = function(s) io.stdout:write(s .. "\n") end
local function check(c, w) if not c then fails = fails + 1; out("FAIL: " .. w) else out("ok:   " .. w) end end
local ns = Suite.modules.whatsit
local db = MilkSuite_WhatsitDB
local panel = _G.MilkSuite_WhatsitList

-- hover Linen Cloth: the panel lists what it makes, each with its picture
TIPCB({ AddLine = function() end, Show = function() end }, { id = 2589 })
check(panel and panel:IsShown(), "panel opens")
local rows = ns.ListRows()
local shown, pictured = 0, 0
for _, r in ipairs(rows) do
  if r:IsShown() then
    shown = shown + 1
    local id = r.entryID
    if r.icon and id and r.icon._tex == 100000 + id and r.icon:IsShown() then pictured = pictured + 1 end
  end
end
out(("  %d rows shown, %d with the right picture"):format(shown, pictured))
check(shown == 12 and pictured == shown, "every row shows the made item's picture")

-- drag the corner: taller shows more rows, size is saved
local grip = ns.ListSizeGrip()
check(grip and grip._scripts.OnMouseDown and grip._scripts.OnMouseUp, "a corner grip resizes the panel")
check(panel:GetWidth() == 300 and panel:GetHeight() == 300, "panel starts at the saved size")
panel:SetSize(420, 420)
grip._scripts.OnMouseDown(grip, "LeftButton")
panel._scripts.OnSizeChanged(panel, 420, 420)
grip._scripts.OnMouseUp(grip, "LeftButton")
shown = 0
for _, r in ipairs(ns.ListRows()) do if r:IsShown() then shown = shown + 1 end end
out("  rows shown at 420 tall: " .. shown)
check(shown == 14, "taller panel shows all 14 recipes")
check(db.settings.listW == 420 and db.settings.listH == 420, "new size saved")
check((Suite.db.sizes.whatsitList or 1) == 1, "resizing doesn't zoom the text")

-- text size buttons
local plus, minus = ns.ListTextButtons()
check(plus and minus, "A+ and A- buttons on the panel")
plus:Click(); plus:Click()
check(math.abs((Suite.db.sizes.whatsitList or 1) - 1.2) < 0.001, "A+ twice: text 120%")
minus:Click()
check(math.abs((Suite.db.sizes.whatsitList or 1) - 1.1) < 0.001, "A- once: text 110%")
for _ = 1, 20 do minus:Click() end
check((Suite.db.sizes.whatsitList or 1) >= 0.7, "A- stops at a readable size")

-- hovering a recipe: each ingredient line has its picture
local lines = {}
local tip = { AddLine = function(_, t) lines[#lines + 1] = t end, Show = function() end }
ns.AddRecipeLines(tip, 2996)
local withPic = 0
for _, l in ipairs(lines) do if l:find("|T1%d%d%d%d%d:0|t ") then withPic = withPic + 1 end end
check(withPic >= 1, "recipe ingredients show their pictures (" .. withPic .. ")")

-- reset all settings puts the panel's size back
Suite:ResetAllSettings()
check(db.settings.listW == 300 and db.settings.listH == 300, "reset all: panel size back to normal")

out("Suite errors:"); for k, v in pairs(Suite.errors) do out("  " .. k .. " = " .. v) end
out("Harness errors: " .. #ERRORS); for _, e in ipairs(ERRORS) do out("  " .. e) end
out(fails == 0 and #ERRORS == 0 and next(Suite.errors) == nil and "ALL GOOD" or ("PROBLEMS: " .. fails))
