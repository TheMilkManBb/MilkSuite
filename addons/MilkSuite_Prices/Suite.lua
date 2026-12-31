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

-- The two choices that aren't on/off: which price leads (and drives the hint), and the silly-price limit.
local MAINS = { nil, "cheapest", "average" }
local MAIN_NAMES = { usual = "Usual", cheapest = "Cheapest", average = "Average" }
function P.CycleMain()
    local cur = P.db.show.main
    P.db.show.main = (cur == nil and "cheapest") or (cur == "cheapest" and "average") or nil
end
function P.MainText() return "Main price: " .. MAIN_NAMES[P.db.show.main or "usual"] end
function P.CycleSilly()
    local cur = P.SillyLimit()
    P.db.show.silly = (cur == 5 and 10) or (cur == 10 and 3) or nil
end
function P.SillyText() return "Silly prices: over " .. P.SillyLimit() .. "x usual" end

function ns.BuildPage(page)
    local y = 0
    W.Header(page, "Price Check", 0, y, 700)
    local about = W.Label(page, "At the auction house, open the Price Check tab at the bottom of its window. Full scan reads every listing at every price in seconds (the game allows it about every 15 minutes); Cheapest prices goes page by page for the cheapest of each item, any time. After that, every item's tooltip shows what it sells for and whether to vendor or auction it. It only reads what the auction house shows you: no logins, nothing sent anywhere.", "GameFontHighlightSmall", 680)
    about:SetPoint("TOPLEFT", 4, y - 22)
    y = y - 84
    local function Box(label, tip, key, x, yy)
        W.Check(page, label, tip, function() return P.db and P.db.show[key] end, function(v) P.db.show[key] = v end, x, yy)
    end
    Box("Prices on tooltips", "Add the AH and Vendor lines to item tooltips.", "tip", 0, y)
    Box("Vendor or auction hint", "Say whether an item is worth more on the auction house (after its 5% cut) or at a vendor.", "hint", 340, y)
    y = y - 28
    Box("Cheapest", "The cheapest listing, when it's lower than the main price.", "cheapest", 0, y)
    Box("Average", "The average of every listing (full scans), silly prices left out.", "avg", 340, y)
    y = y - 28
    Box("Highest", "The highest listing (full scans), silly prices left out.", "high", 0, y)
    Box("How many up, and when", "How many were listed at the last scan, how long ago, and how many silly prices were left out.", "count", 340, y)
    y = y - 28
    Box("Sold a day (rough guess)", "How many went between your scans, per day. Cancelled and expired listings count too, so it's only a guess; it needs scans a few hours apart.", "sold", 0, y)
    Box("Vendor price on unscanned items", "Show the vendor price even for items the scan hasn't seen.", "vendor", 340, y)
    y = y - 38
    local main
    main = W.Button(page, P.MainText(), 220, 22, function() P.CycleMain(); main:SetText(P.MainText()) end)
    main:SetPoint("TOPLEFT", 4, y)
    W.Tooltip(main, "Main price", "Which price the tooltip leads with, and the vendor-or-auction hint goes by: Usual (the middle of your recent scans, from the cheaper listings), Cheapest, or Average.")
    local silly
    silly = W.Button(page, P.SillyText(), 220, 22, function() P.CycleSilly(); silly:SetText(P.SillyText()) end)
    silly:SetPoint("TOPLEFT", 344, y)
    W.Tooltip(silly, "Silly prices", "Listings priced this far above the going price are left out of the average and the highest. 3x, 5x or 10x. Takes effect from your next full scan.")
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
    if msg:find("^%s*craft") then P.CraftReport()
    elseif msg:find("^%s*scan") then P.StartScan(msg:find("cheap") and "cheapest" or nil)
    elseif Suite.Open then Suite:Open("prices") end
end
