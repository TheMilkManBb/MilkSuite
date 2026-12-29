-- Mini Screen's page in the MilkSuite window (/milk screen).
local _, MS = ...
local Suite = MilkSuite
local W = Suite.W
local ns = Suite:Module("screen", { title = "Mini Screen", icon = "Interface\\Icons\\INV_Misc_Spyglass_02" })

function ns.IsEnabled() return MS.db and MS.db.on end
function ns.SetEnabled(v)
    if not MS.db then return end
    MS.db.on = v and true or false
    MS.Layout()
end
function ns.Slash(msg) MS.Slash(msg) end
function ns.GetStatusLines()
    if not MS.db then return {} end
    return { MS.db.on and ("sending, page: " .. MS.PAGE_NAMES[MS.db.page]) or "off" }
end
function ns.ResetSettings()
    if not MS.db then return end
    for k, v in pairs(MS.DEFAULTS) do MS.db[k] = v end
    MS.db.pos = nil
    MS.SetPage(1)
    MS.Layout()
end
function ns.AfterImport() MS.SetUpDB(); MS.Layout() end

local CORNER_NAMES = { { "TOPLEFT", "Top left" }, { "TOPRIGHT", "Top right" }, { "BOTTOMLEFT", "Bottom left" }, { "BOTTOMRIGHT", "Bottom right" } }

function ns.BuildPage(page)
    local y = 0
    W.Header(page, "Mini Screen", 0, y, 700)
    local about = W.Label(page, "Shows your bags, gold or minimap on a small second monitor. The MilkSuite Log app draws it: turn on Mini screen in the app and choose the monitor. This part paints a small strip of coloured dots in a corner of your screen, and the app reads it. WoW has to be in a window or Windowed (Fullscreen), not Fullscreen, for the app to see it.", "GameFontHighlightSmall", 680)
    about:SetPoint("TOPLEFT", 4, y - 22)
    y = y - 78
    W.Check(page, "Send to the mini screen", "Shows the dot strip. Off hides it and the page button.",
        function() return MS.db and MS.db.on end, function(v) ns.SetEnabled(v) end, 0, y)
    y = y - 30
    W.Check(page, "Show the page button", "A small button you can drag anywhere. Click it for the next page: Bags, Gold, Minimap.",
        function() return MS.db and MS.db.button end, function(v) MS.db.button = v and true or false; MS.Layout() end, 0, y)
    y = y - 30
    W.Check(page, "Test pattern", "Paints a fixed pattern so the app can show it has found the strip. Turn it off when you're set up.",
        function() return MS.db and MS.db.test end, function(v) MS.db.test = v and true or false end, 0, y)
    y = y - 40
    local cl = W.Label(page, "Corner for the strip:", "GameFontHighlight", 200)
    cl:SetPoint("TOPLEFT", 4, y)
    for i, c in ipairs(CORNER_NAMES) do
        local btn = W.Button(page, c[2], 100, 22, function() MS.db.corner = c[1]; MS.Layout(); W.RefreshPage(page) end)
        btn:SetPoint("TOPLEFT", 150 + (i - 1) * 106, y + 4)
    end
    y = y - 34
    W.Slider(page, "Dot size: %d pixels", "Bigger dots if the app can't read the strip (very large UI scale).", 3, 5, 1, 200,
        function() return MS.db and MS.db.block or 3 end, function(v) MS.db.block = v; MS.Layout() end, 0, y)
    y = y - 56
    local cmds = W.Label(page, "|cffaaaaaa/miniscreen goes to the next page. /miniscreen bags, /miniscreen gold and /miniscreen map pick one (/milk screen gold works too). Only your bags, gold and the chosen page are sent, never anything about combat.|r", "GameFontHighlightSmall", 680)
    cmds:SetPoint("TOPLEFT", 4, y)
end
