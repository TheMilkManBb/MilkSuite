-- MilkTable 0.2.3: one part of the window failing mustn't freeze the rest
-- lua5.1 test_stuck.lua <MilkTable dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua"); dofile("helper.lua")
UnitName = function(u) if u == "player" then return "Economy" end end
C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end, SendAddonMessage = function() end }
local MT = H.Load(arg[1])
Fire("ADDON_LOADED", "MilkTable"); Fire("PLAYER_LOGIN")
MilkTableButton:Click()
local said = {}
local old = MT.Notice; MT.Notice = function(m) said[#said + 1] = m; old(m) end
local K = MT.Kit
local realPlate = K.SetPlate
K.SetPlate = function(p, t, i) if t and MT.IsComputer(t.seats[i] or "") then error("plate broke") end return realPlate(p, t, i) end
local w = MT.UI.Widgets()
MT.Host("rps"); MT.UI.Refresh()
w.addComputer:Click()
check(#MT.table.seats == 2, "the computer sits down")
check(not w.addComputer:IsShown(), "and + Computer goes away, so you're never told 'full' for a table you can't see is full")
local rows = 0
for _, o in ipairs(ALL_TEXT) do if o._text == "Computer 1" and o._parent and o._parent:IsShown() then rows = rows + 1 end end
check(rows >= 1, "the computer's seat is listed")
MT.SetLevel("hard"); MT.UI.Refresh()
check(MT.table.level == "hard", "difficulty can still be changed")
local n = 0
for _, m in ipairs(said) do if m:find("plate broke", 1, true) then n = n + 1 end end
check(n == 1, "the error is said once, not on every redraw: " .. n)
K.SetPlate = realPlate
H.Finish()
