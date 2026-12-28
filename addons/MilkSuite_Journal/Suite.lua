-- Quest Journal's page in the MilkSuite window (/milk journal).
local _, J = ...
local Suite = MilkSuite
local W = Suite.W
local ns = Suite:Module("journal", { title = "Quest Journal", icon = "Interface\\Icons\\INV_Misc_Book_09" })

function ns.GetStatusLines()
    if not J.DB then return {} end
    return { ("%d active quests, %d handed in since install"):format(#J.quests, #J.History()) }
end
function ns.AfterImport()
    -- the saved table was refilled from the old addon: pick up its history
    if J.LoadDB then J.LoadDB() end
    if J.Refresh then J.Refresh() end
end

function ns.BuildPage(page)
    local y = 0
    W.Header(page, "Quest Journal", 0, y, 700)
    local about = W.Label(page, "Your quests in a pixel-art book: sort them by level, zone, XP or gold, see each quest's rewards, and keep a history of every quest you hand in.", "GameFontHighlightSmall", 680)
    about:SetPoint("TOPLEFT", 4, y - 22)
    y = y - 56
    local function Flag(label, tip, key, after)
        W.Check(page, label, tip, function() return J.DB and J.DB.settings[key] end, function(v)
            J.DB.settings[key] = v and true or false
            if after then after() end
            if J.Refresh then J.Refresh() end
        end, 0, y)
        y = y - 28
    end
    Flag("Show item rewards (loot)", "Show the items a quest gives on the right-hand page.", "showLoot")
    Flag("Sort the quest tracker to match", "Puts the quests on your on-screen tracker in the same order as the journal.", "sortTracker", function() J.SortTracker(true) end)
    Flag("Completed quests on top of the tracker", "Quests ready to hand in move to the top of your on-screen quest list. Also on the book button beside the tracker.", "completedOnTop", function() J.SortTracker(true) end)
    Flag("Let go of extra tracked quests", "Off (the default): Quest Journal never untracks anything. On: tracking a quest or changing the sort keeps only the number below tracked, the ones at the top of the book.", "autoUntrack", function() J.TrackTop() end)
    W.Slider(page, "Quests to keep tracked: %d", "Used only when \"Let go of extra tracked quests\" is on.", 1, 25, 1, 220,
        function() return J.Keep and J.Keep() or 10 end,
        function(v) J.DB.settings.keepTracked = v; if J.DB.settings.autoUntrack then J.TrackTop() end end, 24, y - 14)
    y = y - 44
    Flag("Tracker shows the newest quest on top", "Your game's quest tracker lists the quest added last at the top, so the journal adds them bottom-up to match the book. Untick this if the tracker comes out upside down.", "trackerNewestFirst", function() J.SortTracker(true) end)
    Flag("Clicking a quest tracks it", "Off (the default): clicking a quest only shows it, and the \"Track this quest\" button tracks it. On: clicking tracks it straight away.", "clickTracks")
    Flag("Button beside the quest tracker", "A small book to the left of your on-screen quest list. Left-click: pick how to sort it. Right-click: open the journal.", "trackerButton", function() if J.PlaceTrackerButton then J.PlaceTrackerButton() end end)
    Flag("Lock the book in place", "Stops the book being dragged around.", "locked")
    local open = W.Button(page, "Open the journal", 160, 22, function() J.Toggle() end)
    open:SetPoint("TOPLEFT", 4, y - 4)
    local cmds = W.Label(page, "|cffaaaaaa/journal or /qj opens it.  /qj reset moves it back to the middle.  /qj debug shows what the game tells it.|r", "GameFontHighlightSmall", 680)
    cmds:SetPoint("TOPLEFT", 4, y - 36)
end
