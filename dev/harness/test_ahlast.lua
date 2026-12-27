-- GoldTrail: "Last sold on AH" line on item tooltips.
dofile(arg[2] .. "/mockwow.lua")
local T0 = time()
local DAY = 86400
-- real hooks, so taking mail money reaches GoldTrail
local HOOKS = {}
hooksecurefunc = function(a, b, c)
  local name, fn = a, b
  if type(a) == "table" then name, fn = b, c end
  local old = _G[name]
  if type(a) == "table" then return end
  HOOKS[name] = true
  _G[name] = function(...) local r = { old and old(...) } fn(...) return unpack(r) end
end
TakeInboxMoney = function() end
AUCTION_SOLD_MAIL_SUBJECT = "Auction successful: %s"
local MAIL = {}
GetInboxHeaderInfo = function(i) local m = MAIL[i]; return nil, nil, "Auction House", m.subject, m.money, 0, m.days end
GetInboxInvoiceInfo = function(i) return "seller", MAIL[i].item end
local CBS = {}
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) CBS[#CBS + 1] = fn end }
Enum = Enum or {}; Enum.TooltipDataType = { Item = 0 }
local NAMES = { [1] = "Fel Iron Ore", [2] = "Linen Cloth", [3] = "Thorium Bar", [4] = "Never Sold" }
GetItemInfo = function(id) return NAMES[id] end

LEGACY_LOADED.GoldTrail = true
GoldTrailDB = { version = 1, settings = {},
  chars = { ["Milkman - Test Realm"] = {
      events = { { T0 - 9 * DAY, 900000, 0, "start" },
                 { T0 - 5 * DAY, 905000, 5000, "auction", "Linen Cloth", 5 },
                 { T0 - 1800, 1200000, 300000, "auction", "|cff1eff00|Hitem:1|h[Fel Iron Ore]|h|r", 20 } },
      segs = {}, notes = {}, name = "Milkman", realm = "Test Realm", money = 1200000 },
    ["Alt - Test Realm"] = { events = { { T0 - 9 * DAY, 0, 0, "start" },
                 { T0 - 2 * DAY, 8000, 8000, "auction", "Linen Cloth", 4 } },
      segs = {}, notes = {}, name = "Alt", realm = "Test Realm", money = 8000 } } }
UnitName = function() return "Milkman" end
MONEY = 1200000

local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN")
Fire("PLAYER_ENTERING_WORLD", true, false)
RunTimers(); Tick(0.6)

local fails = 0
local out = function(s) io.stdout:write(s .. "\n") end
local function check(c, w) if not c then fails = fails + 1; out("FAIL: " .. w) else out("ok:   " .. w) end end
local GT = Suite.modules.gold
local S = MilkSuite_GoldDB.settings

local function tipFor(id)
  local lines = {}
  local tip = { AddLine = function(_, t) lines[#lines + 1] = t end, Show = function() end,
    GetItem = function() return NAMES[id] end }
  for _, cb in ipairs(CBS) do cb(tip, { id = id }) end
  local found
  for _, l in ipairs(lines) do if l:find("Last sold on AH") then found = l end end
  return found, lines
end
local plain = function(s)
  if not s then return nil end
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  s = s:gsub("|T[^|]*Gold[^|]*|t", "g"):gsub("|T[^|]*Silver[^|]*|t", "s"):gsub("|T[^|]*Copper[^|]*|t", "c"):gsub("|T.-|t", "")
  return s
end

check(#CBS > 0, "GoldTrail adds to item tooltips")
check(S.ahTooltip == true and S.ahTooltipDate == true and S.ahTooltipChar == true, "the three settings default on")

-- an older sale, stored as a link
local l = plain(tipFor(1))
out("  Fel Iron Ore: " .. tostring(l))
check(l and l:find("Last sold on AH:") and l:find(date("%b %d", T0 - 1800), 1, true), "old sale shows with its date")
check(l and l:find("1g 50s") and l:find("each"), "price per item (300000 / 20 = 1g 50s)")
check(l and not l:find("Milkman"), "your own character isn't named")

-- the newest sale wins, from any character
l = plain(tipFor(2))
out("  Linen Cloth: " .. tostring(l))
check(l and l:find("20s") and l:find("Alt") and l:find(date("%b %d", T0 - 2 * DAY), 1, true), "newest sale is the alt's, and names the alt")

-- never sold: nothing
local none, all = tipFor(4)
check(none == nil and #all == 0, "an item never sold on the AH gets no line")

-- a new sale from the mailbox, taken 2 days after it sold
Fire("MAIL_SHOW")
MAIL[1] = { subject = "Auction successful: Thorium Bar (10)", item = "Thorium Bar", money = 50000, days = 28 }
TakeInboxMoney(1)
MONEY = MONEY + 50000; Fire("PLAYER_MONEY"); Tick(0.2)
Fire("MAIL_CLOSED")
l = plain(tipFor(3))
out("  Thorium Bar: " .. tostring(l))
check(HOOKS.TakeInboxMoney, "taking mail money is watched")
check(l and l:find("50s") and l:find("each"), "new mail sale shows per item (50000 / 10)")
check(l and l:find(date("%b %d", T0 - 2 * DAY), 1, true), "dated the day it sold (mail had 28 of 30 days left)")

-- less clutter
S.ahTooltipDate = false
l = plain(tipFor(2))
check(l and not l:find(date("%b %d", T0 - 2 * DAY), 1, true) and l:find("Alt"), "date off: no date, character still named")
S.ahTooltipChar = false
l = plain(tipFor(2))
check(l and not l:find("Alt") and l:find("20s"), "character off: just the price")
S.ahTooltip = false
check(tipFor(2) == nil, "main switch off: no line at all")
S.ahTooltip, S.ahTooltipDate, S.ahTooltipChar = true, true, true

-- the options page has the switches
Suite:Open("gold"); Tick(0.6)
for _, f in ipairs(AllFrames()) do
  local fn = f._scripts.OnClick
  if fn and f:IsVisible() then pcall(fn, f, "LeftButton") end
end
check(AnyText("Last Auction House sale on item tooltips") and AnyText("with the date") and AnyText("which character sold it"), "options show the three switches")

out("Suite errors:"); for k, v in pairs(Suite.errors) do out("  " .. k .. " = " .. v) end
out("Harness errors: " .. #ERRORS); for _, e in ipairs(ERRORS) do out("  " .. e) end
out(fails == 0 and #ERRORS == 0 and next(Suite.errors) == nil and "ALL GOOD" or ("PROBLEMS: " .. fails))
