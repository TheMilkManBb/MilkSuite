-- Finder's page in the MilkSuite window (/milk find).
local _, FD = ...
local Suite = MilkSuite
local W = Suite.W
local ns = Suite:Module("finder", { title = "Finder", icon = "Interface\\Icons\\INV_Misc_Spyglass_03" })

FD.tabWidgets = {}

local function FillLine()
    if not FD.db then return "" end
    local pct, line = FD.ProgressText()
    return line .. " (" .. pct .. ")"
end

function ns.GetStatusLines()
    if not FD.db then return {} end
    return { FillLine() }
end

-- Reset puts the settings back; the item list and seen items are kept.
function ns.ResetSettings()
    if not FD.db then return end
    local s = FD.db.settings
    for k in pairs(s) do s[k] = nil end
    for k, v in pairs(FD.SETTINGS) do s[k] = v end
    if FD.ApplySize then FD.ApplySize() end
    if FD.Refresh then FD.Refresh() end
end

function ns.AfterImport()
    FD.SetUpDB()
    if FD.NamesChanged then FD.NamesChanged() end
    if FD.OnReady then FD.OnReady() end
end

StaticPopupDialogs["MILKSUITE_FINDER_RESCAN"] = {
    text = "Finder: check every item again?\n\nChanged names are updated, items that are gone are removed and new ones are added. It runs quietly while you play; searching keeps working.",
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function() FD.StartRescan(); Suite:RefreshWindow() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function ns.BuildPage(page)
    local y = 0
    W.Header(page, "Finder", 0, y, 700)
    local about = W.Label(page, "Search every item in the game by name. Point at a result to see its real tooltip; Shift-click it to put it in chat.", "GameFontHighlightSmall", 680)
    about:SetPoint("TOPLEFT", 4, y - 22)
    y = y - 52
    FD.tabWidgets.seen = W.Check(page, "Only items I've seen", "Search only items you've had in your bags or bank, looted, bought, or pointed at. Off: search every item in the game.",
        function() return FD.db and FD.db.settings.onlySeen end,
        function(v)
            FD.db.settings.onlySeen = v and true or false
            if FD.Refresh then FD.Refresh() end
        end, 0, y)
    y = y - 34
    -- how far the list of names has got
    local fill = W.Label(page, "", "GameFontHighlight", 680)
    fill:SetPoint("TOPLEFT", 4, y)
    local bar = CreateFrame("StatusBar", nil, page)
    bar:SetSize(680, 18)
    bar:SetPoint("TOPLEFT", 4, y - 20)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, 1)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    W.SetColor(back, 0, 0, 0, 0.55)
    local pctText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pctText:SetPoint("CENTER")
    FD.tabWidgets.bar, FD.tabWidgets.barText, FD.tabWidgets.fill = bar, pctText, fill
    W.Register(page, function()
        if not FD.db then return end
        local p = FD.Progress()
        local pct, line = FD.ProgressText()
        fill:SetText(line)
        pctText:SetText(pct)
        bar:SetValue(p.part)
        if p.done then bar:SetStatusBarColor(0.25, 0.8, 0.35)          -- green: finished
        elseif p.paused then bar:SetStatusBarColor(0.6, 0.6, 0.6)      -- grey: waiting for the fight to end
        else bar:SetStatusBarColor(0.25, 0.65, 1) end                  -- blue: working
    end)
    page.liveRefresh = true   -- the bar moves while you watch
    local more = W.Label(page, "|cffaaaaaaFinder is always on. The list builds itself quietly while you play and is shared by all your characters. It pauses in combat, and only has to fill once.|r", "GameFontHighlightSmall", 680)
    more:SetPoint("TOPLEFT", 4, y - 46)
    y = y - 80
    local open = W.Button(page, "Open Finder", 160, 22, function() FD.ToggleWindow() end)
    open:SetPoint("TOPLEFT", 4, y)
    local rescan = W.Button(page, "Rescan", 120, 22, function() StaticPopup_Show("MILKSUITE_FINDER_RESCAN") end)
    rescan:SetPoint("LEFT", open, "RIGHT", 12, 0)
    W.Tooltip(rescan, "Rescan", "Check every item again, in case the game changed: updates names, removes items that are gone, adds new ones.")
    FD.tabWidgets.rescan = rescan
    y = y - 36
    local cmds = W.Label(page, "|cffaaaaaa/find opens the window (/find copper searches straight away).  To open it with a key: Game Menu, Key Bindings, AddOns, \"Open Finder\".|r", "GameFontHighlightSmall", 680)
    cmds:SetPoint("TOPLEFT", 4, y)
end
