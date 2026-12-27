-- The Emote bar's page in the MilkSuite window (/milk emotes).
local _, EM = ...
local Suite = MilkSuite
local W = Suite.W
local ns = Suite:Module("emotes", { title = "Emote bar", icon = "Interface\\Icons\\Spell_Holy_Silence" })

EM.tabWidgets = {}

function ns.IsEnabled() return EM.db and EM.db.shown ~= false end
function ns.SetEnabled(v)
    if not EM.db then return end
    EM.db.shown = v and true or false
    if EM.button then EM.button:SetShown(EM.db.shown) end
    if not EM.db.shown then EM.HideBar(); if EM.CancelWheel then EM.CancelWheel() end end
end
function ns.GetStatusLines()
    if not EM.db then return {} end
    return { ("%d emotes, %s"):format(#EM.Chosen(), EM.db.style == "wheel" and "wheel" or "bar") }
end

-- Back to the default eight, bar, 4 a row. The list is changed in place and
-- the core's data guard is told the shorter list is on purpose.
function ns.ResetSettings()
    local db = EM.db
    if not db then return end
    if Suite.AllowShrink then Suite:AllowShrink("MilkSuite_EmotesDB") end
    for i = #db.chosen, 1, -1 do db.chosen[i] = nil end
    for i, t in ipairs(EM.DEFAULT_CHOSEN) do db.chosen[i] = t end
    for k, v in pairs(EM.DEFAULTS) do db[k] = v end
    if EM.button then EM.button:SetShown(true) end
    EM.Refresh()
    EM.RefreshEdit()
end

function ns.AfterImport()
    EM.SetUpDB()
    EM.Refresh()
    EM.RefreshEdit()
end

function ns.BuildPage(page)
    local y = 0
    W.Header(page, "Emote bar", 0, y, 700)
    local about = W.Label(page, "A small button you can drag anywhere. Click it for your favourite emotes, each with a picture. Emotes aim at your target if you have one, the same as typing them.", "GameFontHighlightSmall", 680)
    about:SetPoint("TOPLEFT", 4, y - 22)
    y = y - 56
    W.Check(page, "Show the emote button", "The small button on your screen. Off hides it.",
        function() return EM.db and EM.db.shown ~= false end, function(v) ns.SetEnabled(v) end, 0, y)
    y = y - 34
    local style = W.Label(page, "", "GameFontHighlight", 680)
    style:SetPoint("TOPLEFT", 4, y)
    W.Register(page, function()
        if not EM.db then return end
        style:SetText(EM.db.style == "wheel"
            and "Look: |cffffd100wheel|r. Hold the mouse button down on the emote button, move toward an emote and let go. Let go in the middle to close. Shift-drag or right-drag moves it."
            or ("Look: |cffffd100bar|r, %d a row. Click the emote button, then an emote. Drag the button to move it."):format(EM.db.perRow))
    end)
    y = y - 40
    local edit = W.Button(page, "Open Edit", 140, 22, function() EM.OpenEdit() end)
    edit:SetPoint("TOPLEFT", 4, y)
    W.Tooltip(edit, "Open Edit", "Choose your emotes, put them in order, pick bar or wheel and how many a row.")
    EM.tabWidgets.edit = edit
    y = y - 34
    local cmds = W.Label(page, "|cffaaaaaa/emotes opens this tab, /emotes edit opens Edit. Every emote the game has is in Edit; the ones without their own picture yet show a speech bubble with their first letter.|r", "GameFontHighlightSmall", 680)
    cmds:SetPoint("TOPLEFT", 4, y)
end
