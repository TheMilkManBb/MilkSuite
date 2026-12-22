--[[
    MilkSuite - Threat Callouts module: settings page and minimap button
]]

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("threat")
local W = Suite.W

local minimapButton

local CHANNEL_INFO = {
    YELL    = "Yell (inside dungeons/raids)",
    SAY     = "Say (inside dungeons/raids)",
    PARTY   = "Party chat",
    RAID    = "Raid chat",
    WHISPER = "Whisper the offender only",
    SELF    = "Only me (no chat message)",
}

------------------------------------------------------------------------
-- Minimap button (hidden unless "module minimap buttons" is on)
------------------------------------------------------------------------
local function UpdateMinimap()
    if not minimapButton or not ns.db then return end
    minimapButton:SetShown(ns.db.showMinimap and true or false)
    minimapButton.icon:SetDesaturated(not ns.db.enabled)
end

function ns.SetMinimapShown(show)
    if ns.db then ns.db.showMinimap = show and true or false end
    UpdateMinimap()
end

-- Called by the core file on ADDON_LOADED.
function ns.InitUI()
    minimapButton = W.MinimapButton({
        name = "MilkSuite_ThreatMinimapButton",
        icon = ns.icon,
        getAngle = function() return ns.db.minimapAngle end,
        setAngle = function(a) ns.db.minimapAngle = a end,
        onClick = function(button)
            if button == "RightButton" then
                ns.db.enabled = not ns.db.enabled
                ns.Print(ns.db.enabled and "enabled." or "disabled.")
                ns.RefreshUI()
            else
                Suite:Toggle("threat")
            end
        end,
        onTooltip = function(tt)
            tt:SetText("Threat Callouts", 1, 0.4, 0)
            tt:AddLine("Status: " .. (ns.db.enabled and "|cff00ff00ON|r" or "|cffff0000OFF|r"))
            tt:AddLine("Left-click: open settings", 1, 1, 1)
            tt:AddLine("Right-click: turn on / off", 1, 1, 1)
            tt:AddLine("Drag: move this button", 1, 1, 1)
        end,
    })
    UpdateMinimap()
end

function ns.RefreshUI()
    UpdateMinimap()
    Suite:RefreshWindow()
end

ns.OnLogUpdated = function() Suite:RefreshWindow("threat") end

------------------------------------------------------------------------
-- Debug tab status
------------------------------------------------------------------------
function ns.GetStatusLines()
    local fighting, mobs, mode = ns.GetStatus()
    return {
        ("Combat: %s   Mobs on you: %d   Threat data: %s"):format(
            fighting and "yes" or "no", mobs, mode or "not tested yet"),
        ("Channel: %s   Warn %d%% / re-arm %d%%   Callouts logged: %d"):format(
            ns.db.channel, ns.db.warnPct, ns.db.resetPct, #ns.log),
    }
end

------------------------------------------------------------------------
-- Settings page (about 610 x 500)
------------------------------------------------------------------------
function ns.BuildPage(page)
    local db = function() return ns.db end
    local function Bool(key)
        return function() return db()[key] end, function(v) db()[key] = v end
    end
    local L, R = 0, 320      -- column x
    local CW = 290           -- column width

    -- Alerts (left column) --------------------------------------------
    W.Header(page, "Alerts", L, 0, CW)
    local y = -18
    local checks = {
        { "Pulled aggro",       "Call out a player who takes a mob off you.", "announcePulls" },
        { "About to pull",      "Warn a player who is close to taking a mob off you.", "announceWarnings" },
        { "Whisper them too",   "Also send the offender a private whisper.", "whisperToo" },
        { "Flash on my screen", "Show the alert in the middle of your screen as well.", "showLocal" },
        { "Ignore other tanks", "Never call out players with the Tank role, Main Tank assignment, or on your tank list.", "ignoreTanks" },
    }
    for _, c in ipairs(checks) do
        local get, set = Bool(c[3])
        W.Check(page, c[1], c[2], get, set, L, y)
        y = y - 24
    end

    -- Channel (left column) -------------------------------------------
    W.Header(page, "Announce in", L, -146, CW)
    local chButtons = {}
    for i, ch in ipairs(ns.CHANNELS) do
        local label = ch:sub(1, 1) .. ch:sub(2):lower()
        local b = W.Button(page, label, 74, 22, function()
            ns.db.channel = ch
            Suite:RefreshWindow()
        end)
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        b:SetPoint("TOPLEFT", L + col * 78, -166 - row * 26)
        W.Tooltip(b, label, CHANNEL_INFO[ch])
        chButtons[i] = { b = b, ch = ch, label = label }
    end
    local chNote = W.Label(page, "", "GameFontHighlightSmall", CW)
    chNote:SetPoint("TOPLEFT", L, -222)
    W.Register(page, function()
        for _, e in ipairs(chButtons) do
            if ns.db.channel == e.ch then
                e.b:SetText("|cff00ff00" .. e.label .. "|r"); e.b:LockHighlight()
            else
                e.b:SetText(e.label); e.b:UnlockHighlight()
            end
        end
        local extra = ""
        if ns.db.channel == "SAY" or ns.db.channel == "YELL" then
            extra = "\n|cff999999(Party/raid chat is used outside instances.)|r"
        end
        chNote:SetText("|cffffd100Now:|r " .. CHANNEL_INFO[ns.db.channel] .. extra)
    end)

    -- Thresholds (right column) ---------------------------------------
    W.Header(page, "Thresholds", R, 0, CW)
    W.Slider(page, "Warn at %d%% threat",
        "How close (as % of what it takes to pull) a player must get before being warned. 100% = they pull.",
        50, 99, 1, 250,
        function() return ns.db.warnPct end,
        function(v)
            ns.db.warnPct = v
            if ns.db.resetPct >= v then ns.db.resetPct = v - 5 end
        end, R + 10, -36)
    W.Slider(page, "Re-arm below %d%%",
        "After a warning, the player must drop below this before they can be warned again for that mob.",
        0, 95, 1, 250,
        function() return ns.db.resetPct end,
        function(v)
            ns.db.resetPct = math.min(v, ns.db.warnPct - 5)
        end, R + 10, -86)
    W.Slider(page, "Same player: %ds cooldown",
        "Minimum seconds before the same player can be called out again.",
        5, 60, 1, 250,
        function() return ns.db.playerCooldown end,
        function(v) ns.db.playerCooldown = v end, R + 10, -136)
    W.Slider(page, "Any callout: %ds cooldown",
        "Minimum seconds between any two warnings (pull alerts use a shorter 2s gap).",
        1, 30, 1, 250,
        function() return ns.db.globalCooldown end,
        function(v) ns.db.globalCooldown = v end, R + 10, -186)

    -- Tanks (full width) ----------------------------------------------
    W.Header(page, "Other tanks (never called out)", L, -262, 610)
    local box = W.EditBox(page, 140, 20)
    box:SetPoint("TOPLEFT", L + 6, -280)
    local function AddFromBox()
        local name = box:GetText():gsub("%s", "")
        if name ~= "" then ns.ToggleTank(name) end
        box:SetText("")
        box:ClearFocus()
    end
    box:SetScript("OnEnterPressed", AddFromBox)
    local addBtn = W.Button(page, "Add / Remove", 100, 22, AddFromBox)
    addBtn:SetPoint("LEFT", box, "RIGHT", 6, 0)
    W.Tooltip(addBtn, "Add / Remove", "Type a name and click to add it. Click again with the same name to remove it.")
    local tgtBtn = W.Button(page, "Target", 80, 22, function()
        if UnitIsPlayer("target") then ns.ToggleTank(UnitName("target"))
        else ns.Print("target a player first.") end
    end)
    tgtBtn:SetPoint("LEFT", addBtn, "RIGHT", 4, 0)
    W.Tooltip(tgtBtn, "Target", "Add or remove your current target.")

    local tankList = W.LiveText(page, "GameFontHighlightSmall", 600, function()
        local t = {}
        for n in pairs(ns.db.tanks) do t[#t + 1] = n:sub(1, 1):upper() .. n:sub(2) end
        table.sort(t)
        return #t > 0 and table.concat(t, ", ")
            or "|cff999999None. Players with the Tank role / Main Tank are skipped automatically.|r"
    end)
    tankList:SetPoint("TOPLEFT", L + 4, -306)

    -- Recent callouts -------------------------------------------------
    W.Header(page, "Recent callouts", L, -328, 610)
    local logText = W.LiveText(page, "GameFontHighlightSmall", 600, function()
        if #ns.log == 0 then return "|cff999999Nothing yet. Callouts from your fights show up here.|r" end
        local lines = {}
        for _, e in ipairs(ns.log) do lines[#lines + 1] = "|cffaaaaaa" .. e.time .. "|r  " .. e.text end
        return table.concat(lines, "\n")
    end)
    logText:SetPoint("TOPLEFT", L + 4, -346)
    logText:SetSpacing(2)
    logText:SetWordWrap(false)

    -- Live status -----------------------------------------------------
    local status = W.LiveText(page, "GameFontNormalSmall", 600, function()
        local fighting, mobs, mode = ns.GetStatus()
        local group = IsInRaid() and ("Raid (" .. GetNumGroupMembers() .. ")")
            or (IsInGroup() and ("Party (" .. (GetNumSubgroupMembers() + 1) .. ")")) or "Solo"
        local modeText = (mode == "full" and "|cff40ff40full|r")
            or (mode == "limited" and "|cffffd100limited (pulls only)|r")
            or (mode == "hidden" and "|cffff4040hidden by game|r")
            or "|cff999999not tested yet|r"
        return ("Group: |cffffffff%s|r   Combat: %s   Mobs on you: |cffffffff%d|r   Threat data: %s"):format(
            group, fighting and "|cffff4040yes|r" or "|cff40ff40no|r", mobs, modeText)
    end)
    status:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", L, 30)
    page.liveRefresh = true  -- refresh twice a second while showing (status line)

    -- Bottom row ------------------------------------------------------
    local test = W.Button(page, "Test", 90, 22, ns.RunTest)
    test:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", L, 0)
    W.Tooltip(test, "Test", "Preview both messages. Only you see them; nothing is sent to chat.")
    local defaults = W.Button(page, "Defaults", 90, 22, function()
        ns.ResetToDefaults()
        ns.Print("settings reset to defaults (tank list kept).")
        ns.RefreshUI()
    end)
    defaults:SetPoint("LEFT", test, "RIGHT", 6, 0)
    W.Tooltip(defaults, "Defaults", "Reset this tab's settings. Your tank list is kept.")
end
