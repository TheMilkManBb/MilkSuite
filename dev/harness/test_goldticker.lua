-- GoldTrail mini ticker: profit/loss, gold per hour or gold you have; right-click switches.
-- lua5.1 test_goldticker.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
UnitName = function() return "Milkman" end
MONEY = 15299   -- 1g 52s 99c
local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.6)
local GT = Suite.modules.gold
local UI = GT.UI or Suite.modules.gold.UI
check(GT.db.settings.tickerShow == "net", "new setting defaults to profit or loss")
GT.db.settings.ticker = true
UI.UpdateTicker()
local t = MilkSuite_GoldTicker
check(t and t:IsShown(), "ticker shows when turned on")
local plain = function() return (t.text:GetText():gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- gain 48s 47c this session
MONEY = MONEY + 4847; GT.CheckMoney(false); UI.RefreshTicker()
out("  net:  " .. plain())
check(plain():find("^ 24h: %+48") ~= nil, "profit or loss: says the period (24h) and the amount")
t:Click("RightButton")
check(GT.db.settings.tickerShow == "gph" and plain():find("/hr$") ~= nil, "right-click: gold per hour -> " .. plain())
t:Click("RightButton")
out("  have: " .. plain())
check(GT.db.settings.tickerShow == "have" and plain():find("^ 2 1 46$") ~= nil, "right-click: gold you have (2g 1s 46c)")
t:Click("RightButton")
check(GT.db.settings.tickerShow == "net", "right-click again: back to profit or loss")
GT.db.settings.periodMode = "daily"; UI.RefreshTicker()
check(plain():find("^ Today: ") ~= nil, "daily period: says Today")
GT.db.settings.periodMode = "rolling"
GT.db.settings.tickerShow = "junk"; UI.RefreshTicker()
check(GT.db.settings.tickerShow == "net", "an unknown setting falls back to profit or loss")
-- settings button in the window
Slash("/gold settings"); Tick(0.6)
local btn = AnyText("^Ticker shows:")
check(btn ~= nil, "Settings has a 'Ticker shows' button: " .. tostring(btn and btn._text))
-- left click still opens the window
local opened
local real = Suite.Toggle
Suite.Toggle = function(self, key) opened = key; return real(self, key) end
t:Click("LeftButton")
Suite.Toggle = real
check(opened == "gold" and GT.db.settings.tickerShow == "net", "left click opens GoldTrail and doesn't switch")
check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
