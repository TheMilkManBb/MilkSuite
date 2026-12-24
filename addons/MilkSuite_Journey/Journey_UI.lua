--[[
    MilkSuite - MilkMan's Journey module: settings page and suite hooks
    The journey is saved per character, so this tab shows the character
    you're logged in on.
]]

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("journey")
local MMJ = ns.MMJ
local W = Suite.W

-- Settings reset by "Defaults" (the journey itself is kept).
local SETTING_KEYS = { "recording", "pathMode", "autoplay", "xKey", "showMarkers", "markerCap", "maxPoints", "lineWidth", "lineStyle" }

------------------------------------------------------------------------
-- Suite hooks
------------------------------------------------------------------------
function ns.IsEnabled() return MMJ.db and MMJ.db.recording end
function ns.SetEnabled(v)
    if MMJ.db and (MMJ.db.recording and true or false) ~= (v and true or false) then
        MMJ:SetRecording(v)
    end
end

function ns.FillDefaults()
    if ns.CopyDefaults and MMJ.db then ns.CopyDefaults(ns.DEFAULTS, MMJ.db) end
end

function ns.AfterImport()
    ns.FillDefaults()
    MMJ:Notify("reset")
end

function ns.ResetSettings()
    if not MMJ.db then return end
    for _, k in ipairs(SETTING_KEYS) do MMJ.db[k] = nil end
    ns.FillDefaults()
    MMJ:SetPathMode(MMJ.db.pathMode)
    if ns.Timeline and ns.Timeline.ApplyXKey and ns.Timeline.map then ns.Timeline:ApplyXKey() end
    MMJ:Notify("marker")
end

local function Counts()
    local db = MMJ.db
    local hearths, portals = 0, 0
    for _, mk in ipairs(db.markers) do
        if mk.kind == "hearth" then hearths = hearths + (mk.count or 1) else portals = portals + (mk.count or 1) end
    end
    return #db.points, #db.deaths, hearths, portals
end

function ns.GetStatusLines()
    if not MMJ.db then return { "not loaded" } end
    local steps, deaths, hearths, portals = Counts()
    return {
        ("Steps: %d / %d   Deaths: %d   Hearths: %d   Portals: %d"):format(
            steps, MMJ.db.maxPoints or 0, deaths, hearths, portals),
        ("Recording: %s   On map: %s   World map hooked: %s"):format(
            MMJ.db.recording and "yes" or "PAUSED", MMJ.db.pathMode and "yes" or "no",
            (ns.Overlay and ns.Overlay.frame) and "yes" or "no"),
    }
end

------------------------------------------------------------------------
-- Settings page
------------------------------------------------------------------------
function ns.BuildPage(page)
    local L, R, CW = 0, 320, 290
    local function Bool(key, after)
        return function() return MMJ.db[key] end,
               function(v) MMJ.db[key] = v; if after then after(v) end end
    end

    W.Header(page, "On the world map", L, 0, CW)
    local get, set = Bool("pathMode")
    W.Check(page, "Show my journey on the world map", "The green path, red X's and the replay timeline.",
        get, function(v) MMJ:SetPathMode(v) end, L, -18)
    get, set = Bool("showMarkers", function() MMJ:Notify("marker") end)
    W.Check(page, "Hearthstone & portal icons", "Mark where you hearthed, teleported or took a portal.",
        get, set, L, -42)
    get, set = Bool("autoplay")
    W.Check(page, "Replay from the start when opened", "Opening from the minimap button or /mmj plays the journey from the beginning.",
        get, set, L, -66)
    get, set = Bool("xKey", function()
        if ns.Timeline and ns.Timeline.map then ns.Timeline:ApplyXKey() end
    end)
    W.Check(page, "X key toggles the journey on the map", "Press X while the world map is open, like in Zelda.",
        get, set, L, -90)

    W.Header(page, "Recording", R, 0, CW)
    W.Check(page, "Record my steps", "Pause this to stop recording without hiding the map path.",
        function() return MMJ.db.recording end, function(v) ns.SetEnabled(v) end, R, -18)
    W.Slider(page, function(v) return v == 0 and "Icons per area: unlimited" or ("Icons per area: %d"):format(v) end,
        "Most icons of one kind (hearth or portal) kept in one area. The oldest is replaced after that. 0 = unlimited.",
        0, 10, 1, 250,
        function() return MMJ.db.markerCap end,
        function(v) MMJ.db.markerCap = v end, R + 10, -66)

    -- Path line ----------------------------------------------------------
    W.Header(page, "Path line", L, -126, 610)
    W.Slider(page, function(v) return ("Thickness: %d px"):format(v) end,
        "How thick the path is on the map.", 1, 10, 1, 250,
        function() return MMJ.db.lineWidth end,
        function(v) MMJ.db.lineWidth = v end, L + 10, -160)
    local STYLES = { "solid", "dotted", "gradient" }
    local STYLE_TEXT = { solid = "Solid", dotted = "Dotted", gradient = "Gradient (old to new)" }
    local styleBtns = {}
    local sl = W.Label(page, "Style:", "GameFontNormal")
    sl:SetPoint("TOPLEFT", R, -150)
    local function SyncStyle()
        for _, b in ipairs(styleBtns) do
            local on = (MMJ.db.lineStyle or "solid") == b.style
            b:SetText((on and "|cff40ff60" or "") .. STYLE_TEXT[b.style] .. (on and "|r" or ""))
        end
    end
    local bx = R
    for i, st in ipairs(STYLES) do
        local b = W.Button(page, STYLE_TEXT[st], st == "gradient" and 130 or 70, 22, function()
            MMJ.db.lineStyle = st
            SyncStyle()
        end)
        b.style = st
        b:SetPoint("TOPLEFT", bx, -168)
        bx = bx + (st == "gradient" and 130 or 70) + 4
        styleBtns[i] = b
    end
    W.Tooltip(styleBtns[1], "Solid", "One green line.")
    W.Tooltip(styleBtns[2], "Dotted", "A trail of dots.")
    W.Tooltip(styleBtns[3], "Gradient", "Your oldest steps are faded blue and your newest bright green, so you can see which way you went.")
    W.Register(page, SyncStyle)
    SyncStyle()

    -- Stats --------------------------------------------------------------
    local SH = 70   -- everything below moves down by this much
    W.Header(page, "This character's journey", L, -130 - SH, 610)
    local stats = W.LiveText(page, "GameFontHighlight", 600, function()
        local steps, deaths, hearths, portals = Counts()
        local pts = MMJ.db.points
        local lines = {
            ("Steps: |cffffffff%s|r     Deaths: |cffff5050%d|r     Hearthstones: |cffffffff%d|r     Portals/teleports: |cffffffff%d|r"):format(
                MMJ:FormatNumber(steps), deaths, hearths, portals),
            ("Recording: %s"):format(MMJ.db.recording and "|cff40ff60on|r" or "|cffff4040paused|r"),
        }
        local first, last = pts[1], pts[#pts]
        if first and last then
            lines[#lines + 1] = "|cffaaaaaaJourney began " .. date("%b %d %Y, %I:%M %p", first[4]) ..
                "  -  last step " .. date("%b %d %Y, %I:%M %p", last[4]) .. "|r"
        end
        local d = MMJ.db.deaths[#MMJ.db.deaths]
        if d then
            lines[#lines + 1] = ("|cffaaaaaaLast death: %s%s, level %s%s|r"):format(
                d.zone or "?", (d.sub and d.sub ~= "") and (" - " .. d.sub) or "", tostring(d.level or "?"),
                d.killer and (", killed by " .. d.killer) or "")
        end
        return table.concat(lines, "\n")
    end)
    stats:SetPoint("TOPLEFT", L + 4, -150 - SH)
    stats:SetSpacing(4)

    local open = W.Button(page, "Open map & replay", 140, 24, function()
        Suite:Hide()
        MMJ:OpenJourney()
    end)
    open:SetPoint("TOPLEFT", L, -236 - SH + 10)
    W.Tooltip(open, "Open map & replay", "Opens the world map on your continent and plays your journey.")

    local help = W.Label(page,
        "|cff999999On the map, the timeline buttons jump to the start or to now, rewind, fast-forward " ..
        "(press again for up to 32x) and play or pause. Click a red X or an icon to jump the timeline there.|r",
        "GameFontHighlightSmall", 600)
    help:SetPoint("TOPLEFT", L + 4, -266 - SH + 10)

    -- Troubleshooting -----------------------------------------------------
    W.Header(page, "If the path doesn't show up on the map", L, -306 - SH + 10, 610)
    get, set = Bool("drawMode")
    W.Check(page, "Draw the path as dots", "For clients where the line doesn't show up. Same as /mmj dots.",
        function() return MMJ.db.drawMode == "dots" end,
        function(v) MMJ.db.drawMode = v and "dots" or "lines" end, L, -324 - SH + 10)
    W.Check(page, "Draw the journey above the map", "For when another map addon covers the path. Same as /mmj ontop.",
        function() return MMJ.db.onTop end, function(v) MMJ.db.onTop = v end, R, -324 - SH + 10)
    local test = W.Button(page, "Map drawing test", 130, 22, function()
        Suite:Hide()
        MMJ:SafeCall("test", MMJ.RunDrawTest, MMJ)
    end)
    test:SetPoint("TOPLEFT", L, -352 - SH + 10)
    W.Tooltip(test, "Map drawing test", "Opens the map and draws a red line, a blue line, a yellow square and a green square for 20 seconds, then prints a report in chat. Same as /mmj test.")
    local report = W.Button(page, "Debug report", 110, 22, function() MMJ:SafeCall("debug", MMJ.DebugReport, MMJ) end)
    report:SetPoint("LEFT", test, "RIGHT", 6, 0)
    W.Tooltip(report, "Debug report", "Prints what the addon sees (client, position, map layers, frames covering the map) in chat. Same as /mmj debug.")

    local clear = W.Button(page, "Clear journey...", 120, 22, function() StaticPopup_Show("MILKSUITE_JOURNEY_CLEAR") end)
    clear:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    W.Tooltip(clear, "Clear journey", "Erase this character's whole journey, deaths and icons. Asks first.")

    local defaults = W.Button(page, "Defaults", 90, 22, function() ns.ResetSettings(); Suite:RefreshWindow() end)
    defaults:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
    W.Tooltip(defaults, "Defaults", "Reset this tab's settings. Your journey is kept.")
end
