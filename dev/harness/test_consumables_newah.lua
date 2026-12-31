-- Consumables at the newer auction house (Buy / Sell / Auctions tabs, other addons' tabs after them):
-- its own tab, Blizzard's panels hidden while it shows, prices through the newer search.
-- lua5.1 test_consumables_newah.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
-- The newer auction house client has none of the old auction house's events.
UNKNOWN_EVENTS = { AUCTION_ITEM_LIST_UPDATE = true, AUCTION_HOUSE_BROWSE_RESULTS_ADDED = true }
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
function UnitClass() return "Hunter", "HUNTER" end
function UnitLevel() return 60 end
HOOKS = {}
local realHook = hooksecurefunc
hooksecurefunc = function(a, b, c)
    if type(a) == "table" then HOOKS[#HOOKS + 1] = { a, b, c } else return realHook(a, b, c) end
end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.1)
local C = _G.MilkSuite_Consumables

-- The newer auction house, as a stand-in.
local AH = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
AuctionHouseFrame = AH
local CONTENT = { "CategoriesList", "BrowseResultsFrame", "SearchBar", "ItemSellFrame", "AuctionsFrame" }
for _, k in ipairs(CONTENT) do AH[k] = CreateFrame("Frame", nil, AH) end
AH.ItemSellFrame:Hide(); AH.AuctionsFrame:Hide()
AH.SearchBar.SearchBox = CreateFrame("EditBox", nil, AH.SearchBar)
SEARCHED = nil
function AH.SearchBar:StartSearch() SEARCHED = self.SearchBox:GetText() end
AuctionHouseFrameDisplayMode = { Buy = { "CategoriesList", "BrowseResultsFrame", "SearchBar" }, ItemSell = { "ItemSellFrame" }, Auctions = { "AuctionsFrame" } }
MODE = "Buy"
function AH:SetDisplayMode(mode)
    if self.displayMode == mode then return end      -- the real one does nothing when it's already there
    self.displayMode = mode
    for _, k in ipairs(CONTENT) do self[k]:Hide() end
    for _, k in ipairs(mode) do self[k]:Show() end
    for name, m in pairs(AuctionHouseFrameDisplayMode) do if m == mode then MODE = name end end
    for _, h in ipairs(HOOKS) do if h[1] == self and h[2] == "SetDisplayMode" then h[3](self, mode) end end
end
AH.Tabs = {}
local modes = { "Buy", "ItemSell", "Auctions" }
for i = 1, 3 do
    local t = CreateFrame("Button", "AuctionHouseFrameTab" .. i, AH)
    t:SetScript("OnClick", function() AH:SetDisplayMode(AuctionHouseFrameDisplayMode[modes[i]]) end)
    AH.Tabs[i] = t
end
local addonTab = CreateFrame("Button", "SomeAddonTab", AH)   -- another addon's tab (TSM and the like)
AH.Tabs[4] = addonTab
function PanelTemplates_SetNumTabs(f, n) f.numTabs = n end
function PanelTemplates_SetTab(f, id) f.selectedTab = id end
THROTTLE_READY, QUERIES = true, {}
RESULTS = {}
Enum = Enum or {}
Enum.AuctionHouseSortOrder = { Price = 0 }
C_AuctionHouse = {
    MakeItemKey = function(id) return { itemID = id } end,
    IsThrottledMessageSystemReady = function() return THROTTLE_READY end,
    SendSearchQuery = function(key) QUERIES[#QUERIES + 1] = key.itemID; THROTTLE_READY = false end,
    GetNumCommoditySearchResults = function(id) return RESULTS[id] and #RESULTS[id] or 0 end,
    GetCommoditySearchResultInfo = function(id, i) return RESULTS[id] and { unitPrice = RESULTS[id][i] } end,
    GetNumItemSearchResults = function() return 0 end,
}
Fire("ADDON_LOADED", "Blizzard_AuctionHouseUI")
Fire("AUCTION_HOUSE_SHOW"); Tick(0.1); RunTimers()

local tab = _G.MilkSuite_ConsumablesAHTab
check(tab and tab:GetText() == "Consumables", "a Consumables tab on the newer auction house")
check(AH.Tabs[5] == tab and AH.Tabs[6] == _G.MilkSuite_PricesAHTab and AH.numTabs == 6, "after every tab already there, other addons' too, then Price Check's")
Fire("AUCTION_HOUSE_SHOW"); Tick(0.1); RunTimers()
check(#AH.Tabs == 6, "added only once")
local panel = _G.MilkSuite_ConsumablesNewAH
check(panel and not panel:IsShown(), "our list waits until the tab is clicked")
tab:Click()
check(panel:IsShown() and not AH.BrowseResultsFrame:IsShown() and not AH.CategoriesList:IsShown() and not AH.SearchBar:IsShown(),
    "clicking it shows the list and hides the Buy page")
check(AH.selectedTab == 5, "and our tab looks picked")
AH.Tabs[2]:Click()
check(not panel:IsShown() and AH.ItemSellFrame:IsShown(), "the game's Sell tab hides ours and works as before")
tab:Click()
addonTab:Click()
check(not panel:IsShown(), "another addon's tab hides ours too")
tab:Click()
local L = panel.list
C.db.filter.text = "agility"; C.db.filter.stats = {}; C.db.filter.types = {}; C.db.filter.usable = false; C.Refresh()
check(#L.ids >= 2, "the list shows")
THROTTLE_READY = false
panel.check:Click(); Tick(0.5)
check(#QUERIES == 0, "no asking while the auction house says wait")
THROTTLE_READY = true; Tick(0.5)
local first = L.ids[1]
check(#QUERIES == 1 and QUERIES[1] == first, "then one item, by its item number")
Tick(0.5); THROTTLE_READY = true; Tick(0.5)
check(#QUERIES == 1, "never a second ask before the answer")
RESULTS[first] = { 750, 900 }
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", first)
check(C.Price(first) == 750, "the cheapest price for one: " .. tostring(C.Price(first)))
THROTTLE_READY = true; Tick(0.5)
local second = L.ids[2]
check(QUERIES[2] == second, "then the next item")
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", second)
check(C.Price(second) == false, "nobody selling: none seen")
AH:Hide(); Fire("AUCTION_HOUSE_CLOSED"); THROTTLE_READY = true
local n = #QUERIES; Tick(0.5); Tick(0.5)
check(#QUERIES == n, "closing the auction house stops the check")
AH:Show(); Fire("AUCTION_HOUSE_SHOW"); Tick(0.1); RunTimers()
check(not panel:IsShown(), "opening it again starts on the game's own page, not ours")
tab:Click()
L.rows[1]:Click()
check(MODE == "Buy" and SEARCHED == C.ITEMS[L.ids[1]].n and not panel:IsShown(), "clicking a row searches for it on Buy")
-- When the window can open an item directly (Blizzard's SelectBrowseResult), it goes straight to it.
C_AuctionHouse.MakeItemKey = function(id) return { itemID = id } end
function AH:SelectBrowseResult(r) OPENED = r and r.itemKey and r.itemKey.itemID end
SEARCHED, OPENED = nil, nil
T_SHOW = AH.Tabs[#AH.Tabs]
_G.MilkSuite_ConsumablesAHTab:Click()
panel.list.rows[1]:Click()
check(OPENED == L.ids[1] and MODE == "Buy" and not panel:IsShown(), "clicking a row opens that item on Buy")
check(AH.SearchBar.SearchBox:GetText() == C.ITEMS[L.ids[1]].n, "with its name in the search box")
AH.SelectBrowseResult = nil
check(#ERRORS == 0, "no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))

-- The buttons fit their words.
C.Toggle()
local win = _G.MilkSuite_ConsumablesWindow
local WL = win.list
local function words(b) return #(b:GetText() or "") end
local tight = nil
for k, b in pairs(WL.statButtons) do if b:GetWidth() < words(b) * 7 + 12 then tight = k end end
for k, b in pairs(WL.typeButtons) do if b:GetWidth() < words(b) * 7 + 12 then tight = k end end
check(tight == nil, "every button is wide enough for its word: " .. tostring(tight))

-- Placing the tab when the auction house keeps its tabs another way (no Tabs list).
local AH2 = CreateFrame("Frame", nil, UIParent)
AH2.BuyTab = CreateFrame("Button", nil, AH2); AH2.SellTab = CreateFrame("Button", nil, AH2); AH2.AuctionsTab = CreateFrame("Button", nil, AH2)
AuctionHouseFrameTab4 = CreateFrame("Button", "AuctionHouseFrameTab4", AH2)   -- another addon's tab, by the usual name
AuctionHouseFrameTab5 = CreateFrame("Button", "AuctionHouseFrameTab5", AH2)
local tabs = C.FindTabs(AH2)
check(#tabs == 5 and tabs[#tabs] == AuctionHouseFrameTab5, "finds the game's tabs and other addons' without a Tabs list: " .. #tabs)
AuctionHouseFrameTab4, AuctionHouseFrameTab5 = nil, nil
check(#C.FindTabs(AuctionHouseFrame) == 5, "and uses the Tabs list when there is one (our own tab left out)")
-- The tab's look: a template the game really has, else a plain tab that still shows.
C_XMLUtil = { GetTemplateInfo = function(n) if n == "AuctionHouseFrameDisplayModeTabTemplate" then return { type = "Button" } end end }
check(C.TabTemplate() == "AuctionHouseFrameDisplayModeTabTemplate", "picks a template the game has: " .. tostring(C.TabTemplate()))
C_XMLUtil = { GetTemplateInfo = function() return nil end }
check(C.TabTemplate() == nil, "none known: no template")
local plain = C.MakeTab(AH2, nil, AH2.AuctionsTab)
check(plain:GetWidth() >= 80 and plain:GetText() == "Consumables" and plain._fs ~= nil, "a plain tab has a size and its word")
C_XMLUtil = nil

-- Blank page: on Buy, open Consumables, then back to Buy. The game thinks it's still on Buy and does
-- nothing, so its parts we hid must be put back by us.
AH:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
tab:Click()
check(not AH.BrowseResultsFrame:IsShown(), "(the Consumables tab hides the Buy page)")
AH.Tabs[1]:Click()
check(AH.BrowseResultsFrame:IsShown() and AH.SearchBar:IsShown() and not panel:IsShown(), "back to Buy: the Buy page shows again, not a blank page")
-- A row click that ends on a blank page anyway (the item never opens): after a few seconds,
-- back to the Consumables list.
tab:Click()
C_AuctionHouse.MakeItemKey = function(id) return { itemID = id } end
function AH:SelectBrowseResult() for _, k in ipairs(CONTENT) do self[k]:Hide() end end   -- opens nothing
panel.list.rows[1]:Click()
check(not panel:IsShown(), "(a row click leaves the list)")
TIMERS_AFTER = nil
for _ = 1, 3 do RunTimers() end
check(panel:IsShown(), "a blank page goes back to the Consumables list")
AH.SelectBrowseResult = nil
AH:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)

-- Blank for any other reason: a few seconds on, back to the last MilkSuite tab used.
tab:Click()
AH.Tabs[1]:Click()
for _, k in ipairs(CONTENT) do AH[k]:Hide() end
Tick(1)
check(not panel:IsShown(), "a moment of blank page is left alone (pages load)")
Tick(1); Tick(1); Tick(1)
check(panel:IsShown(), "blank for a few seconds: back to the Consumables list")
AH:SetDisplayMode(AuctionHouseFrameDisplayMode.Auctions); AH:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
Tick(5)
check(not panel:IsShown() and AH.BrowseResultsFrame:IsShown(), "a page that shows is never taken over")

-- /consumables ah: what the game sees at the auction house, to send when the tab doesn't show.
CHAT = {}
SlashCmdList.MILKSUITE_CONSUMABLES("ah")
local said = table.concat(CHAT, "\n")
check(said:find("Consumables " .. Suite.VERSION, 1, true), "says which version is running")
check(said:find("AuctionHouseFrame: yes", 1, true) and said:find("AuctionFrame: no", 1, true), "which auction house the game has")
check(said:find("Blizzard_AuctionHouseUI", 1, true) and said:find("AUCTION_HOUSE_SHOW", 1, true), "which auction house events came: " .. said)
check(said:find("Our tab: made", 1, true) and said:find("shown", 1, true) and said:find("size ", 1, true) and said:find("next to ", 1, true), "where our tab is and how big")
check(said:find("Tabs found: 5", 1, true), "how many other tabs it found")
check(said:find("Errors: none", 1, true), "and any errors")
check(said:find("Window: ", 1, true) and said:find("alpha ", 1, true) and said:find("scale ", 1, true), "where the auction house window itself is: " .. said)
check(said:find("Price Check tab: ", 1, true), "and Price Check's tab")
check(said:find("Under the mouse: ", 1, true), "and what's under the mouse")
local before = #CHAT
SlashCmdList.MILKSUITE_CONSUMABLES("")
check(#CHAT == before, "plain /consumables still just opens the list")

out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
