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
    Flag("Sorting tracks the top quests", "When you change the sort, the quests at the top of the book become the ones on your tracker (as many as it holds), in the book's order.", "trackTop", function() J.TrackTop() end)
    Flag("Tracker shows the newest quest on top", "Your game's quest tracker lists the quest added last at the top, so the journal adds them bottom-up to match the book. Untick this if the tracker comes out upside down.", "trackerNewestFirst", function() J.SortTracker(true) end)
    Flag("Clicking a quest tracks it", "Clicking a quest in the journal makes it your tracked quest in the game.", "clickTracks")
    Flag("Lock the book in place", "Stops the book being dragged around.", "locked")
    local open = W.Button(page, "Open the journal", 160, 22, function() J.Toggle() end)
    open:SetPoint("TOPLEFT", 4, y - 4)
    local cmds = W.Label(page, "|cffaaaaaa/journal or /qj opens it.  /qj reset moves it back to the middle.  /qj debug shows what the game tells it.|r", "GameFontHighlightSmall", 680)
    cmds:SetPoint("TOPLEFT", 4, y - 36)
end
