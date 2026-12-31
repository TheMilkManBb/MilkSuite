dofile(arg[2] .. "/mockwow.lua")
local order = arg[3] or "pew-first"
local T0 = time()
LEGACY_LOADED.GoldTrail = true
GoldTrailDB = { version = 1, settings = { periodHours = 24, minimap = true, goal = 50000000, pos = { "CENTER", "CENTER", 1, 2 } },
  chars = { ["Milkman - Test Realm"] = {
      events = { { T0 - 7200, 1000000, 0, "start" }, { T0 - 3600, 1200000, 200000, "loot" },
                 { T0 - 1800, 1500000, 300000, "auction", "|cff1eff00|Hitem:1|h[Fel Iron Ore]|h|r", 20 } },
      segs = { { T0 - 7200, T0 - 600 } }, notes = { { t = T0 - 3000, text = "farm start", g = 1100000 } },
      name = "Milkman", realm = "TestRealm", class = "WARRIOR", money = 1500000, lastSeen = T0 - 600 },
    ["Alt - Test Realm"] = { events = { { T0 - 9000, 50000, 0, "start" } }, segs = {}, notes = {}, name = "Alt", money = 50000 } } }
UnitName = function() return "Milkman" end
MONEY = 1600000

local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN")
if order == "pew-first" then Fire("PLAYER_ENTERING_WORLD", true, false); RunTimers()
else RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false) end
Tick(0.6)

local fails = 0
local out = function(s) io.stdout:write(s .. "\n") end
local function check(c, w) if not c then fails = fails + 1; out("FAIL: " .. w) else out("ok:   " .. w) end end
local GT = Suite.modules.gold
local db = MilkSuite_GoldDB
local ch = db.chars["Milkman - Test Realm"]
check(GT.char == ch, "GT.char points at the imported character")
check(#ch.notes >= 1 and ch.notes[1].text == "farm start", "notes imported")
check(db.chars["Alt - Test Realm"], "alts imported")
check(db.settings.minimap == false and db.settings.pos == nil and db.settings.goal == 50000000, "settings imported, own button off")
check(ch.events[#ch.events][4] == "offline" and ch.events[#ch.events][3] == 100000, "offline money change recorded")
check(ch.events ~= GoldTrailDB.chars["Milkman - Test Realm"].events, "deep copy")

-- money while tracking
MONEY = 1650000; Fire("CHAT_MSG_MONEY"); Fire("PLAYER_MONEY")
check(ch.events[#ch.events][4] == "loot" and ch.events[#ch.events][3] == 50000, "loot gain tagged")
Fire("MERCHANT_SHOW"); MONEY = 1640000; Fire("PLAYER_MONEY"); Fire("MERCHANT_CLOSED")
check(ch.events[#ch.events][4] == "buy", "vendor buy tagged")
-- At a capital the mailbox stands by the auction house: money spent while both are open (or just
-- after the mail closes) is the auction house's. Mail can only cost postage or a COD payment.
Fire("MAIL_SHOW"); Fire("AUCTION_HOUSE_SHOW"); MONEY = 1600000; Fire("PLAYER_MONEY")
check(ch.events[#ch.events][4] == "auction", "spent with the mailbox and auction house both open: auction house, not mail: " .. tostring(ch.events[#ch.events][4]))
Fire("MAIL_CLOSED"); MONEY = 1590000; Fire("PLAYER_MONEY")
check(ch.events[#ch.events][4] == "auction", "spent at the auction house just after closing the mail: auction house")
Fire("AUCTION_HOUSE_CLOSED"); Tick(5)
Fire("MAIL_SHOW"); MONEY = 1589970; Fire("PLAYER_MONEY")
check(ch.events[#ch.events][4] == "mail", "postage at the mailbox alone is still mail")
Fire("AUCTION_HOUSE_SHOW"); MONEY = 1640000; Fire("PLAYER_MONEY"); Fire("MAIL_CLOSED"); Fire("AUCTION_HOUSE_CLOSED"); Tick(5)
check(ch.events[#ch.events][4] == "mail", "money taken from mail with both open stays mail (auction sales come by mail)")
MONEY = 1640000
local n = #ch.events
GT.SetEnabled(false)
MONEY = 1700000; Fire("PLAYER_MONEY")
check(#ch.events == n, "no tracking while off")
GT.SetEnabled(true)
check(#ch.events == n + 1 and ch.events[#ch.events][4] == "offline" and ch.events[#ch.events][3] == 60000, "change while off recorded on turn on")
local lines = GT.GetStatusLines()
out("  status: " .. lines[1]); out("  status: " .. lines[2])
check(lines[1]:find("Gold: 170g"), "status line gold")

for _, c in ipairs({ "/gold", "/gold graph", "/gold notes", "/gold history", "/gold settings", "/gold summary", "/gold stats",
  "/gold note test note", "/gold ticker", "/gold ticker", "/gold minimap", "/gold minimap", "/gold off", "/gold on", "/gold help", "/goldtrail", "/gtrail", "/milk gold", "/milk goldtrail" }) do
  Slash(c); Tick(0.6)
end
check(ch.notes[#ch.notes].text == "test note" or (function() for _, x in ipairs(ch.notes) do if x.text == "test note" then return true end end end)(), "slash note saved")
check(GT.IsEnabled(), "on again")

-- click every button on every page
local clicked = 0
for _, f in ipairs(AllFrames()) do
  local fn = f._scripts.OnClick
  if fn and f:IsVisible() then pcall(fn, f, "LeftButton"); clicked = clicked + 1 end
end
for i = 1, 5 do GT.UI.SelectTab(i); Tick(0.6) end
for _, f in ipairs(AllFrames()) do
  local fn = f._scripts.OnClick
  if fn and f:IsVisible() then local ok, err = pcall(fn, f, "LeftButton"); if not ok then ERRORS[#ERRORS + 1] = "click: " .. err end end
end
Tick(16)  -- heartbeat
check(ch.segs[#ch.segs][2] >= T0, "played segment advancing")
Suite:ResetAllSettings()
check(db.settings.goal == 50000000 and #ch.events > 3, "reset all keeps goal and history")

out("Suite errors:"); for k, v in pairs(Suite.errors) do out("  " .. k .. " = " .. v) end
for _, l in ipairs(Suite.log) do if l:find("Gold") or l:find("rror") then out("  " .. l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end end
out("Harness errors: " .. #ERRORS); for _, e in ipairs(ERRORS) do out("  " .. e) end
out(fails == 0 and #ERRORS == 0 and next(Suite.errors) == nil and "ALL GOOD" or ("PROBLEMS: " .. fails))
