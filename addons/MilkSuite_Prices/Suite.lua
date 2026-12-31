-- Price Check's page in the MilkSuite window (/milk prices) and /prices.
local _, P = ...
local Suite = MilkSuite
local W = Suite.W
local ns = Suite:Module("prices", { title = "Price Check", icon = "Interface\\Icons\\INV_Misc_Coin_02" })

function ns.IsEnabled() return true end
function ns.SetEnabled() end
local function Counts()
    local r = P.Realm()
    local n = 0
    for _ in pairs(r.items) do n = n + 1 end
    return n, r.lastScan
end
function ns.GetStatusLines()
    local n, last = Counts()
    return { n .. " items priced on " .. P.Key() .. (last and ("; last scan " .. P.Age(time() - last)) or "; no scan yet") }
end
function ns.ResetSettings()
    if not P.db then return end
    P.db.show = nil
    P.SetUpDB()
end
function ns.AfterImport() P.SetUpDB() end

function ns.BuildPage(page)
    local y = 0
    W.Header(page, "Price Check", 0, y, 700)
    local about = W.Label(page, "At the auction house, open the Price Check tab at the bottom of its window. Full scan reads every listing at every price in seconds (the game allows it about every 15 minutes); Cheapest prices goes page by page for the cheapest of each item, any time. After that, every item's tooltip shows what it usually sells for, the cheapest, how many were up, its vendor price and whether to vendor or auction it. Scan again whenever you like. It only reads what the auction house shows you: no logins, nothing sent anywhere.", "GameFontHighlightSmall", 680)
    about:SetPoint("TOPLEFT", 4, y - 22)
    y = y - 100
    W.Check(page, "Prices on tooltips", "Add the AH and Vendor lines to item tooltips.",
        function() return P.db and P.db.show.tip end, function(v) P.db.show.tip = v end, 0, y)
    y = y - 30
    W.Check(page, "Vendor or auction hint", "Say whether an item is worth more on the auction house (after its 5% cut) or at a vendor.",
        function() return P.db and P.db.show.hint end, function(v) P.db.show.hint = v end, 0, y)
    y = y - 30
    W.Check(page, "Vendor price on unscanned items", "Show the vendor price even for items the scan hasn't seen.",
        function() return P.db and P.db.show.vendor end, function(v) P.db.show.vendor = v end, 0, y)
    y = y - 40
    local status = W.Label(page, "", "GameFontNormalSmall", 680)
    status:SetPoint("TOPLEFT", 4, y)
    local function Update() status:SetText(ns.GetStatusLines()[1] .. ".  " .. P.StatusText()) end
    Update()
    P.OnStatus = Update
    if page.HookScript then page:HookScript("OnShow", Update) end
end

SLASH_MILKSUITE_PRICES1 = "/prices"
SlashCmdList.MILKSUITE_PRICES = function(msg)
    msg = tostring(msg or ""):lower()
    if msg:find("^%s*scan") then P.StartScan(msg:find("cheap") and "cheapest" or nil)
    elseif Suite.Open then Suite:Open("prices") end
end
