-- OneBagSort's page in the MilkSuite window (/milk bags).
local _, OBS = ...
local Suite = MilkSuite
local W = Suite.W
local ns = Suite:Module("bagsort", { title = "OneBagSort", icon = "Interface\\Icons\\INV_Misc_Bag_08" })

function ns.IsEnabled() return OBS.db and OBS.db.buttons end
function ns.SetEnabled(v)
    if not OBS.db then return end
    OBS.db.buttons = v and true or false
    if OBS.RefreshButtons then OBS.RefreshButtons() end
end
function ns.GetStatusLines()
    if not OBS.db then return {} end
    return { "Sort order: " .. (OBS.ORDER_TEXT[OBS.db.order] or OBS.db.order) }
end
function ns.ResetSettings()
    for k, v in pairs(OBS.DEFAULTS) do OBS.db[k] = v end
    if OBS.RefreshButtons then OBS.RefreshButtons() end
end
function ns.AfterImport() if OBS.RefreshButtons then OBS.RefreshButtons() end end

function ns.BuildPage(page)
    local y = 0
    W.Header(page, "OneBagSort", 0, y, 700)
    local about = W.Label(page, "Sorts ONE bag at a time, so the rest of your bags stay how you like them. Click the small button on a bag, or open the window to pick a bag.", "GameFontHighlightSmall", 680)
    about:SetPoint("TOPLEFT", 4, y - 22)
    y = y - 56
    local function Flag(label, tip, key)
        W.Check(page, label, tip, function() return OBS.db and OBS.db[key] end, function(v)
            OBS.db[key] = v and true or false
            if (key == "buttons" or key == "eachBag") and OBS.RefreshButtons then OBS.RefreshButtons() end
        end, 0, y)
        y = y - 28
    end
    Flag("Sort button on each bag", "A small sort button on every bag window.", "buttons")
    Flag("Combined bag: a button for each bag", "On the big combined bag, show one small button per bag. Off: one button that opens a list.", "eachBag")
    Flag("Combine part stacks first", "Joins half-full stacks of the same item before sorting.", "stack")
    Flag("Grey items last", "Junk goes at the end of the bag, before the free slots.", "junkLast")
    Flag("Free slots at the end", "Empty slots go to the end of the bag.", "emptyAtEnd")
    local order = W.Button(page, "", 220, 22, function()
        local idx = 1
        for i, o in ipairs(OBS.ORDERS) do if o == OBS.db.order then idx = i end end
        OBS.db.order = OBS.ORDERS[idx % #OBS.ORDERS + 1]
        if OBS.RefreshWindow then pcall(OBS.RefreshWindow) end
        Suite:RefreshWindow()
    end)
    order:SetPoint("TOPLEFT", 4, y - 4)
    W.Register(page, function() order:SetText("Order: " .. (OBS.ORDER_TEXT[OBS.db and OBS.db.order] or "?")) end)
    local open = W.Button(page, "Open OneBagSort", 160, 22, function() OBS.ToggleWindow() end)
    open:SetPoint("LEFT", order, "RIGHT", 12, 0)
    local cmds = W.Label(page, "|cffaaaaaa/obs opens the window.  /obs 0 sorts the backpack, /obs 1-4 a bag, /obs 5 the reagent bag.  /obs stop stops.|r", "GameFontHighlightSmall", 680)
    cmds:SetPoint("TOPLEFT", 4, y - 40)
end
