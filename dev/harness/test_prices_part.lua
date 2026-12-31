-- Price Check: auction house prices on every tooltip. Its data kept safe, the usual price, the scan,
-- the tooltip lines.
-- lua5.1 test_prices_part.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

NOW = 1767200000
time = function() return NOW end
function GetRealmName() return "Forever" end
function UnitFactionGroup() return "Horde", "Horde" end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.1)
check(#ERRORS == 0, "loads with no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
local P = _G.MilkSuite_Prices

-- A part like every other, its data kept safe.
check(type(MilkSuite_PricesDB) == "table" and type(MilkSuite_PricesDB.realms) == "table", "MilkSuite_PricesDB exists")
check(Suite.MODULE_ADDONS.prices and Suite.MODULE_ADDONS.prices.addon == "MilkSuite_Prices", "the core lists the part")
local inOrder = false
for _, k in ipairs(Suite.MODULE_ORDER) do if k == "prices" then inOrder = true end end
check(inOrder, "Price Check has its own tab")
local declared
for _, d in ipairs(Suite.DATA) do if d.var == "MilkSuite_PricesDB" and d.module == "prices" then declared = d end end
check(declared and declared.count, "the core keeps its data safe (Suite.DATA, with a count)")
local toc, core = ReadToc("MilkSuite_Prices"), ReadToc("MilkSuite")
check(toc.fields.SavedVariables == nil and core.fields.SavedVariables:find("MilkSuite_PricesDB", 1, true)
    and core.fields["X-MilkSuite-Parts"]:find("MilkSuite_Prices", 1, true), "only the core TOC declares its table, and lists the part")
check(toc.fields.Version == core.fields.Version, "same version as the core")

-- The usual price: the middle of the last scans within two weeks.
local function scan(at, list) NOW = at; P.Record(list, at) end
scan(NOW - 3 * 86400, { [2589] = { p = 100, q = 20 }, [4306] = { p = 900, q = 5 } })
scan(NOW + 3600, { [2589] = { p = 5, q = 1 }, [4306] = { p = 1000, q = 4 } })          -- someone's silly listing
scan(NOW + 3600, { [2589] = { p = 120, q = 30 }, [4306] = { p = 950, q = 6 } })
local usual, age, count = P.Usual(2589)
check(usual == 100 and age == 0 and count == 30, "usual: the middle of recent scans, not one silly listing: " .. tostring(usual) .. " " .. tostring(age) .. " " .. tostring(count))
for i = 1, 6 do scan(NOW + 60, { [2589] = { p = 200 + i, q = 1 } }) end
local raw = MilkSuite_PricesDB.realms["Forever-Horde"].items[2589]
local n = 0; for _ in raw:gmatch("[^;]+") do n = n + 1 end
check(n == 5, "each item keeps its last 5 scans: " .. n)
check(P.Seen(2589) == "listed" and P.Seen(4306) == "gone", "an item the last scan didn't see is gone from the AH")
check(P.Seen(12345) == nil and P.Usual(12345) == nil, "never seen: nothing")
NOW = NOW + 20 * 86400
local u2, a2 = P.Usual(4306)
check(u2 == 950 and a2 >= 20 * 86400 - 3700, "older than two weeks: the last price, with its age")
local items = 0; for _ in pairs(MilkSuite_PricesDB.realms["Forever-Horde"].items) do items = items + 1 end
check(declared.count(MilkSuite_PricesDB) == items, "the safeguard counts the items priced")

-- The scan. A stand-in for the newer auction house.
NOW = 1767200000 + 30 * 86400
local AH = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
AuctionHouseFrame = AH
REPL, BROWSE, MORE = {}, {}, 0
REPL_OK, READY = true, true
Enum = Enum or {}; Enum.AuctionHouseSortOrder = { Price = 0, Name = 1 }
C_AuctionHouse = {
    ReplicateItems = function() if not REPL_OK then error("not allowed") end; REPL_ASKED = (REPL_ASKED or 0) + 1 end,
    GetNumReplicateItems = function() return #REPL end,
    GetReplicateItemInfo = function(i) local r = REPL[i + 1]; if r then return "x", 1, r[2], 1, true, 1, 0, 0, 0, r[3], 0, false, nil, "s", "s", 0, r[1], true end end,
    IsThrottledMessageSystemReady = function() return READY end,
    SendBrowseQuery = function(q) BROWSE_ASKED = (BROWSE_ASKED or 0) + 1; SHOWN = 0 end,
    GetBrowseResults = function() local t = {}; for i = 1, SHOWN or 0 do t[i] = BROWSE[i] end return t end,
    HasFullBrowseResults = function() return (SHOWN or 0) >= #BROWSE end,
    RequestMoreBrowseResults = function() MORE = MORE + 1; SHOWN = math.min(#BROWSE, (SHOWN or 0) + 2) end,
}
Fire("ADDON_LOADED", "Blizzard_AuctionHouseUI"); Fire("AUCTION_HOUSE_SHOW"); Tick(0.1)
local btn = _G.MilkSuite_PricesScan
check(btn and btn:GetText():find("Scan"), "a Scan button on the auction house")
-- 1. The fast way: every listing at once.
REPL = { { 2589, 10, 1000 }, { 2589, 5, 400 }, { 2589, 20, 0 }, { 4306, 1, 900 }, { 0, 1, 50 } }
for i = 1, 900 do REPL[#REPL + 1] = { 30000 + i, 1, 100 + i } end
btn:Click()
check(REPL_ASKED == 1 and P.Scanning(), "asks for every listing at once")
Fire("REPLICATE_ITEM_LIST_UPDATE")
Tick(0.05)
check(P.Scanning(), "works through them a few hundred a frame, not all at once")
for _ = 1, 10 do Tick(0.05) end
check(not P.Scanning(), "then finishes")
local u = P.Usual(2589)
check(u == 80, "the cheapest for one (bid-only listings left out): " .. tostring(u))
check(select(3, P.Usual(2589)) == 15, "and how many were up (with a buyout)")
check(P.Usual(30900) == 1000 and P.Seen(30900) == "listed", "every item in the scan is priced")
check(P.StatusText():find("902", 1, true), "says how many items it priced: " .. P.StatusText())
-- 2. Again within 15 minutes: the fast way isn't allowed yet, so it browses page by page.
NOW = NOW + 300
BROWSE = {
    { itemKey = { itemID = 2589 }, minPrice = 90, totalQuantity = 12 }, { itemKey = { itemID = 4306 }, minPrice = 950, totalQuantity = 2 },
    { itemKey = { itemID = 2592 }, minPrice = 40, totalQuantity = 7 }, { itemKey = { itemID = 82800 }, minPrice = 5000, totalQuantity = 1 },
    { itemKey = { itemID = 2770 }, minPrice = 15, totalQuantity = 200 },
}
REPL_ASKED = 0
btn:Click()
check(REPL_ASKED == 0 and BROWSE_ASKED == 1, "too soon for the fast way: browses instead")
SHOWN = 2; Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
READY = false; Tick(0.3)
check(MORE == 0, "waits while the auction house says wait")
READY = true
for _ = 1, 10 do Tick(0.3); Fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED") end
check(not P.Scanning() and MORE >= 2, "asks for more pages until it has them all")
check(P.Seen(2770) == "listed" and P.Usual(2770) == 15 and P.Seen(30900) == "gone", "a full browse is a full scan: items not seen are gone")
-- 3. The auction house closes part way: what it had is kept, nothing is marked gone.
NOW = NOW + 300
BROWSE[#BROWSE + 1] = { itemKey = { itemID = 2771 }, minPrice = 30, totalQuantity = 3 }
btn:Click(); SHOWN = 2; Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
AH:Hide(); Fire("AUCTION_HOUSE_CLOSED"); Tick(0.3)
check(not P.Scanning() and P.StatusText():find("closed", 1, true), "closing the auction house stops the scan and says so")
check(P.Seen(2770) == "listed", "and a half scan marks nothing gone")
AH:Show(); Fire("AUCTION_HOUSE_SHOW")
check(#ERRORS == 0, "no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))

out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
