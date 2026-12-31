-- Price Check: auction house prices on every tooltip. Its data kept safe, the usual price, the scan,
-- the tooltip lines.
-- lua5.1 test_prices_part.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
UNKNOWN_EVENTS = { AUCTION_ITEM_LIST_UPDATE = true }
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

NOW = 1767200000
time = function() return NOW end
function GetRealmName() return "Forever" end
function UnitFactionGroup() return "Horde", "Horde" end

local Suite = LoadAddon()
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) TooltipDataProcessor_HOOKED = fn end }
Enum = Enum or {}; Enum.TooltipDataType = { Item = 0 }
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

CHAT = {}
SlashCmdList.MILKSUITE_PRICES("scan")
check(table.concat(CHAT, " "):find("Open the auction house", 1, true), "/prices scan away from the auction house says so in chat")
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
    GetReplicateItemInfo = function(i) local r = REPL[i + 1]
        if r and r.late and not r.read then r.read = true; return nil, nil, r[2], 1, true, 1, 0, 0, 0, nil, 0, false, nil, nil, nil, 0, r[1], false end
        if r then return "x", 1, r[2], 1, true, 1, 0, 0, 0, r[3], 0, false, nil, "s", "s", 0, r[1], true end end,
    IsThrottledMessageSystemReady = function() return READY end,
    SendBrowseQuery = function(q) BROWSE_ASKED = (BROWSE_ASKED or 0) + 1; SHOWN = 0 end,
    GetBrowseResults = function() local t = {}; for i = 1, SHOWN or 0 do t[i] = BROWSE[i] end return t end,
    HasFullBrowseResults = function() return (SHOWN or 0) >= #BROWSE end,
    RequestMoreBrowseResults = function() MORE = MORE + 1; SHOWN = math.min(#BROWSE, (SHOWN or 0) + 2) end,
}
Fire("ADDON_LOADED", "Blizzard_AuctionHouseUI"); Fire("AUCTION_HOUSE_SHOW"); Tick(0.1)
local tab = _G.MilkSuite_PricesAHTab
check(tab and tab:GetText() == "Price Check" and tab:IsShown(), "a Price Check tab along the bottom of the auction house")
check(_G.MilkSuite_PricesScan == nil, "no button squeezed into the title bar")
local pane = _G.MilkSuite_PricesAHPanel
tab:Click()
check(pane and pane:IsShown(), "clicking it opens Price Check in the window")
_G.MilkSuite_ConsumablesAHTab:Click()
check(not pane:IsShown() and _G.MilkSuite_ConsumablesNewAH:IsShown(), "the Consumables tab swaps it for its own panel")
tab:Click()
check(pane:IsShown() and not _G.MilkSuite_ConsumablesNewAH:IsShown(), "and back")
local btn, cheap, bar = _G.MilkSuite_PricesFull, _G.MilkSuite_PricesCheapest, _G.MilkSuite_PricesBar
check(btn and cheap and bar, "with a Full scan button, a Cheapest prices button and a progress bar")
check(not bar:IsShown(), "the bar shows only while scanning")
-- 1. The fast way: every listing at once.
REPL = { { 2589, 10, 1000 }, { 2589, 5, 400 }, { 2589, 20, 0 }, { 4306, 1, 900 }, { 0, 1, 50 } }
for i = 1, 900 do REPL[#REPL + 1] = { 30000 + i, 1, 100 + i } end
REPL[#REPL + 1] = { 31000, 2, 600, late = true }        -- its details weren't loaded on the first read
-- One item at many prices: the usual price comes from the cheaper listings, not just the cheapest one.
for _, unit in ipairs({ 1000, 100, 100, 50, 100, 100, 100, 100, 100, 100 }) do REPL[#REPL + 1] = { 40000, 1, unit } end
btn:Click()
check(REPL_ASKED == 1 and P.Scanning(), "asks for every listing at once")
Fire("REPLICATE_ITEM_LIST_UPDATE")
Tick(0.05)
check(P.Scanning(), "works through them a few hundred a frame, not all at once")
check(bar:IsShown() and bar.text:GetText():find("of 916 listings", 1, true), "the bar shows how far through all the listings it is: " .. tostring(bar.text:GetText()))
for _ = 1, 10 do Tick(0.05) end
for _ = 1, 40 do Tick(0.1) end
check(not P.Scanning(), "then finishes")
check(P.Usual(31000) == 300, "listings that weren't loaded yet are read again: " .. tostring(P.Usual(31000)))
local u = P.Usual(2589)
check(u == 80, "the cheapest for one (bid-only listings left out): " .. tostring(u))
check(select(3, P.Usual(2589)) == 15, "and how many were up (with a buyout)")
check(P.Usual(30900) == 1000 and P.Seen(30900) == "listed", "every item in the scan is priced")
do
    local tip = { added = {} }
    function tip:AddDoubleLine(l, r) self.added[#self.added + 1] = l .. " | " .. r end
    function tip:GetName() return nil end
    function tip:Show() end
    P.AddToTooltip(tip, 40000)
    local spread = table.concat(tip.added, "\n")
    check(spread:find("AH usual | 83|T", 1, true) and spread:find("Cheapest | 50|T", 1, true), "listed at many prices: usual, and the cheapest too: " .. spread)
    check(spread:find("Average | 94|T", 1, true) and spread:find("Highest | 1|T", 1, true), "the average and the highest, with the silly 10s listing left out: " .. spread)
    check(spread:find("1 silly price left out", 1, true), "and says it left it out")
    check(not spread:find("Sold a day", 1, true), "sold a day is off unless switched on")
    MilkSuite_PricesDB.show.high = false
    tip.added = {}; P.AddToTooltip(tip, 40000)
    check(not table.concat(tip.added, "\n"):find("Highest", 1, true), "each line can be switched off (Highest)")
    MilkSuite_PricesDB.show.high = true
end
check(P.Usual(40000) == 83 and select(4, P.Usual(40000)) == 50, "full scan: usual from the cheaper listings (83), cheapest 50: " .. tostring(P.Usual(40000)) .. " " .. tostring(select(4, P.Usual(40000))))
check(not bar:IsShown() and pane.total:GetText():find("916 listings", 1, true) and pane.total:GetText():find("904 different items", 1, true), "then the auction house's totals: " .. tostring(pane.total:GetText()))
check(P.StatusText():find("904", 1, true), "says how many items it priced: " .. P.StatusText())
check(P.StatusText():find("916 listings", 1, true) and P.StatusText():find("1 had no buyout", 1, true), "and how many listings it read and skipped: " .. P.StatusText())
-- 2. Again within 15 minutes: the fast way isn't allowed yet, so it browses page by page.
NOW = NOW + 300
BROWSE = {
    { itemKey = { itemID = 2589 }, minPrice = 90, totalQuantity = 12 }, { itemKey = { itemID = 4306 }, minPrice = 950, totalQuantity = 2 },
    { itemKey = { itemID = 2592 }, minPrice = 40, totalQuantity = 7 }, { itemKey = { itemID = 82800 }, minPrice = 5000, totalQuantity = 1 },
    { itemKey = { itemID = 2770 }, minPrice = 15, totalQuantity = 200 },
}
REPL_ASKED = 0
btn:Click()
check(REPL_ASKED == 0 and not P.Scanning() and P.StatusText():find("10 min", 1, true), "a full scan again too soon: says when it can: " .. P.StatusText())
cheap:Click()
check(REPL_ASKED == 0 and BROWSE_ASKED == 1, "Cheapest prices goes page by page instead")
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
cheap:Click(); SHOWN = 2; Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
AH:Hide(); Fire("AUCTION_HOUSE_CLOSED"); Tick(0.3)
check(not P.Scanning() and P.StatusText():find("closed", 1, true), "closing the auction house stops the scan and says so")
check(P.Seen(2770) == "listed", "and a half scan marks nothing gone")
AH:Show(); Fire("AUCTION_HOUSE_SHOW")
check(#ERRORS == 0, "no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))

-- The tooltip: the going price, the vendor price and a hint, on any item.
VENDOR = { [2589] = 13, [4306] = 150, [2771] = 500, [19019] = 0, [6948] = 0 }
function GetItemInfo(id) id = tonumber(tostring(id):match("%d+")); if VENDOR[id] then return "Item" .. id, "item:" .. id, 1, 1, 1, "Trade Goods", "Cloth", 20, "", 1, VENDOR[id] end end
local function Tip(id, lines)
    lines = lines or { "Item" .. id }
    local tip = { added = {} }
    for i, l in ipairs(lines) do _G["FakeTipTextLeft" .. i] = { GetText = function() return l end } end
    function tip:GetName() return "FakeTip" end
    function tip:AddDoubleLine(l, r) self.added[#self.added + 1] = l .. " | " .. r end
    function tip:AddLine(l) self.added[#self.added + 1] = l end
    function tip:NumLines() return #lines end
    function tip:Show() end
    P.AddToTooltip(tip, id)
    return table.concat(tip.added, "\n"), tip
end
local listed = Tip(2770)
check(listed:find("AH usual | 15|TInterface\\MoneyFrame\\UI-CopperIcon", 1, true) and listed:find("200 up", 1, true), "a listed item: its usual price, how many were up: " .. listed)
check(listed:find("ago", 1, true), "and how old the price is")
check(P.Money(12345):find("1|TInterface\\MoneyFrame\\UI-GoldIcon", 1, true) and P.Money(12345):find("23|TInterface\\MoneyFrame\\UI-SilverIcon", 1, true)
    and P.Money(12345):find("45|TInterface\\MoneyFrame\\UI-CopperIcon", 1, true) and not P.Money(12345):find("g ", 1, true), "money shows gold, silver and copper coins, not letters: " .. P.Money(12345))
check(not listed:find("cheapest", 1, true), "only one price: just the one")
local cloth = Tip(2589)
check(cloth:find("Vendor", 1, true) and cloth:find("Auction it", 1, true), "worth more on the AH: Auction it: " .. cloth)
VENDOR[30900] = 50
local gone = Tip(30900)
check(gone:find("not listed", 1, true) and gone:find("10|TInterface\\MoneyFrame\\UI-SilverIcon", 1, true), "not on the AH in the last scan: says so, with the price it last went for: " .. gone)
VENDOR[2592] = 60
check(Tip(2592):find("Vendor it", 1, true), "worth about the same either way: Vendor it: " .. Tip(2592))
local never = Tip(19019)
check(never == "", "never seen and no vendor price: nothing added")
local bound = Tip(2589, { "Item2589", ITEM_SOULBOUND or "Soulbound" })
check(bound == "", "soulbound: no AH lines")
MilkSuite_PricesDB.show.tip = false
check(Tip(2589) == "", "switched off: nothing")
MilkSuite_PricesDB.show.tip = true
check(TooltipDataProcessor_HOOKED or GameTooltip._scripts and GameTooltip._scripts.OnTooltipSetItem or HOOKED_TIP, "hooked into the game's item tooltips")

-- The main price for the hint can be the cheapest instead.
MilkSuite_PricesDB.show.main = "cheapest"
check(P.MainPrice(40000) == select(4, P.Usual(40000)), "main price: the cheapest when chosen")
MilkSuite_PricesDB.show.main = nil
check(P.MainPrice(40000) == P.Usual(40000), "the usual by default")

-- Its page and commands.
check(Suite.modules.prices ~= nil, "a page in the MilkSuite window")
local lines = Suite.modules.prices.GetStatusLines()
check(lines[1]:find("items", 1, true), "its status says how many items are priced: " .. tostring(lines[1]))
SCANNED = nil; local real = P.StartScan; P.StartScan = function() SCANNED = true end
SlashCmdList.MILKSUITE_PRICES("scan")
check(SCANNED, "/prices scan starts a scan")
P.StartScan = real

-- Consumables shows Price Check's price when it hasn't checked the item itself.
local C = _G.MilkSuite_Consumables
if C then
    local p, age = C.Price(2770)
    check(p == 15 and age ~= nil, "Consumables uses Price Check's prices: " .. tostring(p))
end

-- Sold a day (rough): what went from scan to scan. Needs two scans a few hours apart.
local T0 = NOW
P.Record({ [50000] = { p = 100, q = 40 } }, T0)
check(P.SoldPerDay(50000) == nil, "one scan: no guess")
P.Record({ [50000] = { p = 100, q = 25 } }, T0 + 12 * 3600)
NOW = T0 + 12 * 3600
check(P.SoldPerDay(50000) == 30, "15 gone in half a day: about 30 a day: " .. tostring(P.SoldPerDay(50000)))
P.Record({ [50000] = { p = 100, q = 45 } }, T0 + 24 * 3600)
NOW = T0 + 24 * 3600
check(P.SoldPerDay(50000) == 15, "more listed later doesn't count as sold: " .. tostring(P.SoldPerDay(50000)))
MilkSuite_PricesDB.show.sold = true
local soldTip = Tip(50000)
check(soldTip:find("Sold a day | about 15 (rough)", 1, true), "switched on, it shows: " .. soldTip)
-- The silly-price limit can be changed.
MilkSuite_PricesDB.show.silly = 10
check(P.SillyLimit() == 10, "the silly-price limit is a setting")
local _, _, _, outN = P.Market({ 600, 1, 100, 8, 50, 1 })
check(outN == 0, "at 10 times, a 6s listing stays in (left out at 5 times)")

-- The page: a box for each tooltip line, and buttons for the main price and the silly-price limit.
local page = CreateFrame("Frame", nil, UIParent)
local okPage, errPage = pcall(Suite.modules.prices.BuildPage, page)
check(okPage, "the Price Check page builds: " .. tostring(errPage))
MilkSuite_PricesDB.show.main = nil
P.CycleMain(); check(MilkSuite_PricesDB.show.main == "cheapest", "main price: usual, then cheapest")
P.CycleMain(); check(MilkSuite_PricesDB.show.main == "average", "then average")
P.CycleMain(); check(MilkSuite_PricesDB.show.main == nil, "then back to usual")
MilkSuite_PricesDB.show.silly = nil
P.CycleSilly(); check(P.SillyLimit() == 10, "silly limit: 5, then 10")
P.CycleSilly(); check(P.SillyLimit() == 3, "then 3")
P.CycleSilly(); check(P.SillyLimit() == 5, "then back to 5")
check(P.MainText():find("Usual", 1, true) and P.SillyText():find("5", 1, true), "the buttons say what's chosen: " .. P.MainText() .. " / " .. P.SillyText())

out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
