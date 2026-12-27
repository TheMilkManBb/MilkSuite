-- Finder: the search window.
-- lua5.1 test_finder_window.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

SHIFT = false
IsShiftKeyDown = function() return SHIFT end
local LINKED = {}
ChatEdit_InsertLink = function(l) LINKED[#LINKED + 1] = l; return true end
local LOADED = {}   -- items the game has a link for
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = function() return nil end   -- keep the filler quiet
C_Item.GetItemInfo = function(id)
  if LOADED[id] then return "Name" .. id, "|cffffffff|Hitem:" .. id .. "::|h[Name" .. id .. "]|h|r", 1 end
end
C_Item.GetItemIconByID = function(id) return 100000 + id end
local TIP = {}
GameTooltip.SetItemByID = function(_, id) TIP.id = id end

-- frames remember sizes and textures (the mock forgets them otherwise)
do
  local probe = CreateFrame("Frame"):CreateTexture()
  local mt = getmetatable(probe)
  local old = mt.__index
  mt.__index = function(t, k)
    if k == "SetTexture" then return function(s, v) s._tex = v end end
    if k == "GetTexture" then return function(s) return s._tex end end
    if k == "SetSize" then return function(s, w, h) s._w, s._h = w, h end end
    if k == "SetWidth" then return function(s, w) s._w = w end end
    if k == "SetHeight" then return function(s, h) s._h = h end end
    if k == "GetWidth" then return function(s) return s._w or 100 end end
    if k == "GetHeight" then return function(s) return s._h or 20 end end
    if k == "SetScale" then return function(s, v) s._scale = v end end
    return old(t, k)
  end
end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
local FD = MilkSuite_Finder
local db = MilkSuite_FinderDB
-- 30 bars (10 weapons, 20 other), and a pick
for i = 1, 30 do FD.Store(i, ("Bar %02d"):format(i)); db.kinds[i] = (i <= 10) and 2 or 7 end
FD.Store(99, "Mining Pick"); db.kinds[99] = 2
db.fill.done = true

check(FD.SetQuery and FD.Rows and FD.SetTab and FD.SizeGrip and FD.TextButtons, "the window's parts are there")
if not (FD.SetQuery and FD.Rows) then out(fails .. " FAILED"); os.exit(1) end

-- a 10-row window
db.settings.w, db.settings.h = 420, 320
FD.ToggleWindow()
local w = _G.MilkSuite_FinderWindow
check(w:IsShown() and w:GetFrameStrata() == "DIALOG", "opens on top")
local special = false
for _, n in ipairs(UISpecialFrames) do if n == "MilkSuite_FinderWindow" then special = true end end
check(special, "Escape closes it")

local function Shown()
  local list = {}
  for _, r in ipairs(FD.Rows()) do if r:IsShown() then list[#list + 1] = r end end
  return list
end
check(#Shown() == 0, "an empty box shows no rows")

FD.SetQuery("bar")
local rows = Shown()
check(#rows == 10, "10 rows fit (" .. #rows .. ")")
check(rows[1].itemID == 1 and rows[10].itemID == 10, "in search order")
check(rows[1].icon._tex == 100001, "with the item's picture")
check(rows[1].text:GetText():find("Bar 01", 1, true) ~= nil, "and its name")

-- the mouse wheel scrolls 3 rows a notch
w._scripts.OnMouseWheel(w, -1)
check(Shown()[1].itemID == 4, "one notch down: starts at the 4th")
for _ = 1, 20 do w._scripts.OnMouseWheel(w, -1) end
check(Shown()[10].itemID == 30, "it stops at the last one")
w._scripts.OnMouseWheel(w, 1)
check(Shown()[1].itemID == 18, "one notch up")

-- hover: the real tooltip
local r1 = Shown()[1]
r1._scripts.OnEnter(r1)
check(TIP.id == 18, "pointing at a row shows that item's tooltip")

-- shift-click links it, loaded or not
SHIFT = true
LOADED[18] = true
r1:Click()
check(LINKED[1] and LINKED[1]:find("|Hitem:18:", 1, true), "Shift-click links a loaded item")
local r2 = Shown()[2]
r2:Click()
check(LINKED[2] and LINKED[2]:find("item:19", 1, true) and LINKED[2]:find("Bar 19", 1, true), "and one the game hasn't loaded yet")
SHIFT = false
r2:Click()
check(#LINKED == 2, "a plain click doesn't link")

-- tabs
FD.SetTab("weapons")
rows = Shown()
check(#rows == 10 and rows[1].itemID == 1 and rows[10].itemID == 10, "Weapons tab keeps the weapons")
FD.SetQuery("pick")
check(#Shown() == 1 and Shown()[1].itemID == 99, "a weapon that isn't a bar")
FD.SetTab("other"); FD.SetQuery("bar")
check(Shown()[1].itemID == 11, "Other tab")
FD.SetTab("all")

-- the status line
local function Status() return w.status:GetText() or "" end
check(Status() == "All items: 31", "done: \"" .. Status() .. "\"")
db.fill.done = false
FD.Refresh()
check(Status():find("^Counting items: %d+%%$") ~= nil, "filling: \"" .. Status() .. "\"")
db.fill.done = true
db.seen[3] = true; db.seen[99] = true
db.settings.onlySeen = true
FD.Refresh()
check(Status() == "Items you've seen: 2", "seen: \"" .. Status() .. "\"")
check(#Shown() == 1 and Shown()[1].itemID == 3, "only seen items are listed")
db.settings.onlySeen = false
FD.Refresh()

-- drag the corner: more rows, size saved
local grip = FD.SizeGrip()
w:SetSize(600, 500)
grip._scripts.OnMouseDown(grip, "LeftButton")
w._scripts.OnSizeChanged(w, 600, 500)
grip._scripts.OnMouseUp(grip, "LeftButton")
check(#Shown() == 20, "a taller window shows more rows (" .. #Shown() .. ")")
check(db.settings.w == 600 and db.settings.h == 500, "the new size is saved")

-- text size
local plus, minus = FD.TextButtons()
for _ = 1, 8 do plus:Click() end
check(math.abs(Suite.db.sizes.finder - 1.5) < 0.001, "A+ stops at 150%")
for _ = 1, 12 do minus:Click() end
check(math.abs(Suite.db.sizes.finder - 0.7) < 0.001, "A- stops at 70%")
plus:Click(); plus:Click(); plus:Click()
check(math.abs(Suite.db.sizes.finder - 1.0) < 0.001 and math.abs(w._scale - 1.0) < 0.001, "steps of 10%")

-- names arriving while it's open show up
db.fill.done = false
FD.Store(40, "Bar 00")
Tick(1.1)
local found = false
for _, r in ipairs(FD.Rows()) do if r.itemID == 40 and r:IsShown() then found = true end end
check(found, "names that arrive while it's open show up")

Slash("/find")
check(not w:IsShown(), "/find closes it")

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
