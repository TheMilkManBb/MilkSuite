-- Stream Dock's page in the MilkSuite window (/milk dock).
local _, D = ...
local Suite = MilkSuite
local W = Suite.W
local ns = Suite:Module("dock", { title = "Stream Dock", icon = "Interface\\Icons\\INV_Misc_Gear_01" })

function ns.IsEnabled() return D.db and D.db.on end
function ns.SetEnabled(v) D.SetEnabled(v) end
function ns.Slash(msg)
    if type(msg) == "string" and msg:lower():match("^%s*binds") then D.Binds.Report(); return end
    if Suite.Open then Suite:Open("dock") end
end
function ns.GetStatusLines()
    if not D.db then return {} end
    return { D.db.on and ("sending; game keys " .. (D.Keys.Ready() and "set" or "waiting for combat to end")) or "off" }
end
function ns.ResetSettings()
    if not D.db then return end
    for k, v in pairs(D.DEFAULTS) do D.db[k] = v end
    D.SetEnabled(false)
end
function ns.AfterImport() D.SetUpDB(); D.SetEnabled(D.db.on) end

local CORNER_NAMES = { { "TOPLEFT", "Top left" }, { "TOPRIGHT", "Top right" }, { "BOTTOMLEFT", "Bottom left" }, { "BOTTOMRIGHT", "Bottom right" } }

function ns.BuildPage(page)
    local y = 0
    W.Header(page, "Stream Dock", 0, y, 700)
    local about = W.Label(page, "Shows your gold, XP, bag space, mail, durability and more on a Stream Dock (N4), and lets its buttons press a few game keys. The MilkSuite Log app does the work: turn on Stream Dock in the app and install its plugin. This part paints a small strip of coloured dots in a corner, and the app reads it. WoW has to be in a window or Windowed (Fullscreen).", "GameFontHighlightSmall", 680)
    about:SetPoint("TOPLEFT", 4, y - 22)
    y = y - 78
    W.Check(page, "Send to the Stream Dock", "Shows the dot strip and sets up the game keys. Off hides it and frees the keys.",
        function() return D.db and D.db.on end, function(v) ns.SetEnabled(v) end, 0, y)
    y = y - 40
    local cl = W.Label(page, "Corner for the strip:", "GameFontHighlight", 200)
    cl:SetPoint("TOPLEFT", 4, y)
    for i, c in ipairs(CORNER_NAMES) do
        local btn = W.Button(page, c[2], 100, 22, function() D.db.corner = c[1]; D.Layout(); W.RefreshPage(page) end)
        btn:SetPoint("TOPLEFT", 150 + (i - 1) * 106, y + 4)
    end
    y = y - 34
    W.Slider(page, "Dot size: %d pixels", "Bigger dots if the app can't read the strip (very large UI scale).", 3, 5, 1, 200,
        function() return D.db and D.db.block or 3 end, function(v) D.db.block = v; D.Layout() end, 0, y)
    y = y - 56
    local keys = W.Label(page, "|cffaaaaaaGame keys the N4 can press (set up while this is on): Ctrl+Shift+F1 Hearthstone, F2 character info, F3 interact with target, F4 world map, F5 open all bags, F6 screenshot. They change only out of combat. Nothing about combat or your target is sent.|r", "GameFontHighlightSmall", 680)
    keys:SetPoint("TOPLEFT", 4, y)
end

SLASH_MILKSUITE_DOCK1 = "/streamdock"
SlashCmdList.MILKSUITE_DOCK = function(msg) ns.Slash(msg) end
