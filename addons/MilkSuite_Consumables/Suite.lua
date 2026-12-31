-- Consumables' page in the MilkSuite window (/milk consumables).
local _, C = ...
local Suite = MilkSuite
local W = Suite.W
local ns = Suite:Module("consumables", { title = "Consumables", icon = "Interface\\Icons\\INV_Potion_32" })

function ns.IsEnabled() return true end
function ns.SetEnabled() end
function ns.Slash(msg)
    if tostring(msg or ""):lower():find("^%s*ah") and C.AHReport then C.AHReport(); return end
    if C.Toggle then C.Toggle() elseif Suite.Open then Suite:Open("consumables") end
end
function ns.GetStatusLines()
    local n, seen = 0, 0
    for _ in pairs(C.ITEMS or {}) do n = n + 1 end
    local realm = C.db and C.db.prices[GetRealmName and GetRealmName() or ""]
    for _ in pairs(realm or {}) do seen = seen + 1 end
    return { n .. " consumables; " .. seen .. " with a price seen on this realm" }
end
function ns.ResetSettings()
    if not C.db then return end
    C.db.filter = nil; C.db.sort = nil
    C.SetUpDB()
end
function ns.AfterImport() C.SetUpDB() end

function ns.BuildPage(page)
    local y = 0
    W.Header(page, "Consumables", 0, y, 700)
    local about = W.Label(page, "Every food, elixir, flask, potion, scroll and weapon or armor enhancement in the game. Pick a stat (Agility, Intellect...) or tick Best for me to see what suits your class and talents. At the auction house, the Consumables tab at the bottom shows the same list with prices.", "GameFontHighlightSmall", 680)
    about:SetPoint("TOPLEFT", 4, y - 22)
    y = y - 78
    local open = W.Button(page, "Open the list", 140, 24, function() if C.Toggle then C.Toggle() end end)
    open:SetPoint("TOPLEFT", 4, y)
    y = y - 40
    W.Check(page, "Usable only", "Hide what your level or class can't use yet.",
        function() return C.db and C.db.filter.usable end, function(v) C.db.filter.usable = v; if C.Refresh then C.Refresh() end end, 0, y)
    y = y - 30
    W.Check(page, "Best for me", "Pick the stats for your class and the talent tree with the most points.",
        function() return C.db and C.db.filter.best end, function(v) C.db.filter.best = v; if C.Refresh then C.Refresh() end end, 0, y)
end

SLASH_MILKSUITE_CONSUMABLES1 = "/consumables"
SlashCmdList.MILKSUITE_CONSUMABLES = function(msg) ns.Slash(msg) end
