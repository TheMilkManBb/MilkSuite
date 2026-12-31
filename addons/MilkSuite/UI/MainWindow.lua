--[[
    MilkSuite - UI/MainWindow.lua
    The one settings window: tabs down the left (General, one per module,
    Debug), the MilkSuite minimap button, the Interface Options entry and
    the /milk command.
]]

local _, Suite = ...
local W = Suite.W

local WIN_W, WIN_H = 908, 580
local NAV_W        = 154   -- "Milkman's Journey" has to fit

local window, content
local navButtons, pages = {}, {}
local current
local minimapButton

local TABS  -- built in CreateWindow: { key, label, icon, module }

local MODULE_INFO = {
    threat  = { desc = "Calls out group members who pull aggro off you, or are about to. For tanks.",
                cmd = "/tc", onLabel = "Enabled" },
    buffer  = { desc = "Watches group buffs and debuffs and asks the right player to fix them.",
                cmd = "/mmb", onLabel = "Enabled" },
    manager = { desc = "Clickable Cooldown Manager icons, and a marquee when a cooldown is ready.",
                cmd = "/milkman", onLabel = "Enabled" },
    journey = { desc = "Draws your path and deaths on the world map, with a replay timeline. Saved per character.",
                cmd = "/mmj", onLabel = "Recording" },
    meme    = { desc = "Plays your own sounds and pops up your own pictures when things happen in game.",
                cmd = "/mb", onLabel = "Enabled" },
    gold    = { desc = "Tracks your gold: gains and losses, gold per played hour, where it came from, and a graph with notes.",
                cmd = "/gold", onLabel = "Tracking" },
    whatsit = { desc = "Hold Shift over a reagent to see which recipes use it, and which of them you know.",
                cmd = "/whatsit", onLabel = "Enabled" },
    bagsort = { desc = "Sorts one bag at a time, with a small sort button on each bag.",
                cmd = "/obs", onLabel = "Bag buttons" },
    journal = { desc = "A pixel-art quest journal: sort quests by level, zone, XP or gold, see rewards, keep a history.",
                cmd = "/journal" },
    emotes  = { desc = "A small button you can drag anywhere that opens your favourite emotes, with pictures, as a bar or a wheel.",
                cmd = "/emotes", onLabel = "Button shown" },
    finder  = { desc = "Search every item in the game by name, with real tooltips and Shift-click to link.",
                cmd = "/find" },
    frametune = { desc = "FPS and latency monitor, graphics tips, optional auto tuning toward a target FPS, and every hidden graphics setting.",
                cmd = "/ft", onLabel = "Enabled" },
}

local TAB_ALIASES = {
    general = "general", gen = "general", main = "general",
    screen = "screen", miniscreen = "screen", dock = "dock", streamdock = "dock", n4 = "dock", consumables = "consumables", food = "consumables", elixirs = "consumables", prices = "prices", price = "prices", pricecheck = "prices", ah = "prices",
    threat = "threat", tc = "threat", threatcallouts = "threat", threats = "threat",
    buffer = "buffer", buff = "buffer", buffs = "buffer", mmb = "buffer",
    manager = "manager", mmgr = "manager", milkman = "manager", cooldowns = "manager", cd = "manager",
    journey = "journey", mmj = "journey", map = "journey",
    meme = "meme", memeboard = "meme", mb = "meme", memes = "meme", sounds = "meme",
    gold = "gold", goldtrail = "gold", gtrail = "gold", money = "gold",
    whatsit = "whatsit", whatsit4 = "whatsit", wsit = "whatsit", recipes = "whatsit",
    frametune = "frametune", ft = "frametune", tune = "frametune", fps = "frametune", graphics = "frametune",
    bagsort = "bagsort", obs = "bagsort", bags = "bagsort", bag = "bagsort", onebagsort = "bagsort",
    emotes = "emotes", emote = "emotes", emotebar = "emotes",
    finder = "finder", find = "finder", search = "finder",
    journal = "journal", qj = "journal", quests = "journal", questjournal = "journal",
    addons = "addons", all = "addons", parts = "addons", list = "addons",
    debug = "debug", log = "debug",
}

local function OnOff(v) return v and "|cff40ff40on|r" or "|cffff4040off|r" end

------------------------------------------------------------------------
-- Refreshing
------------------------------------------------------------------------
local function RefreshNav()
    for _, t in ipairs(TABS) do
        local b = navButtons[t.key]
        local label = t.label
        if t.module and t.module.IsEnabled and not t.module.IsEnabled() then
            label = "|cff888888" .. label .. "|r"
        elseif t.key == current then
            label = "|cff40ff40" .. label .. "|r"
        end
        b:SetText(label)
        if t.key == current then b:LockHighlight() else b:UnlockHighlight() end
        if b.icon then b.icon:SetDesaturated(t.module and t.module.IsEnabled and not t.module.IsEnabled()) end
    end
end

-- Refresh the tab that is showing. With onlyTab, only if that tab is showing.
function Suite:RefreshWindow(onlyTab)
    if not window or not window:IsShown() or not current then return end
    if onlyTab and onlyTab ~= current then return end
    local page = pages[current]
    if page then
        W.RefreshPage(page)
        if page.module and page.module.RefreshPage then
            Suite:SafeCall(page.module.title or current, page.module.RefreshPage)
        end
    end
    RefreshNav()
    if minimapButton then minimapButton.icon:SetDesaturated(false) end
end

------------------------------------------------------------------------
-- Pages
------------------------------------------------------------------------
local function ModuleHeader(page, t)
    local info = MODULE_INFO[t.key] or {}
    local icon = page:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(t.icon)
    icon:SetSize(32, 32)
    icon:SetPoint("TOPLEFT", 0, 0)
    local title = W.Label(page, t.module.title or t.label, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
    local desc = W.Label(page, "|cffaaaaaa" .. (info.desc or "") .. "|r", "GameFontHighlightSmall", 440)
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)

    if t.module.SetEnabled then
        local cb = W.Check(page, info.onLabel or "Enabled", "Turn this module on or off.",
            function() return t.module.IsEnabled and t.module.IsEnabled() end,
            function(v) t.module.SetEnabled(v) end)
        cb:SetPoint("TOPRIGHT", page, "TOPRIGHT", -cb.label:GetStringWidth() - 6, -2)
    end
    if info.cmd then
        local cmd = W.Label(page, "|cff888888" .. info.cmd .. "|r", "GameFontHighlightSmall")
        cmd:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -28)
    end

    local line = page:CreateTexture(nil, "ARTWORK")
    W.SetColor(line, 1, 1, 1, 0.12)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 0, -40)
    line:SetPoint("TOPRIGHT", 0, -40)
end

local function BuildGeneral(page)
    local y = 0
    W.Header(page, "Modules", 0, y, 710)
    y = -22
    for _, key in ipairs(Suite:InstalledParts()) do
        local ns = Suite.modules[key]
        local addon = Suite.MODULE_ADDONS[key] or {}
        local info = MODULE_INFO[key] or {}
        local title = (ns and ns.title) or addon.title or key
        local icon = page:CreateTexture(nil, "ARTWORK")
        icon:SetTexture((ns and ns.icon) or addon.icon)
        icon:SetSize(24, 24)
        icon:SetPoint("TOPLEFT", 4, y)
        if not ns then icon:SetDesaturated(true) end
        local name = W.Label(page, ns and title or ("|cff888888" .. title .. "|r"), "GameFontNormal")
        name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
        if ns and ns.SetEnabled then
            W.Check(page, info.onLabel or "Enabled", "Turn " .. title .. " on or off without a reload.",
                function() return ns.IsEnabled and ns.IsEnabled() end,
                function(v) if ns.SetEnabled then ns.SetEnabled(v) end end, 200, y)
        end
        local status = W.LiveText(page, "GameFontHighlightSmall", 206, function()
            local st = Suite:ModuleAddonState(key)
            if ns then
                if st.willLoad == false then return "|cffff8040Turns off after a reload|r" end
                local lines = ns.GetStatusLines and ns.GetStatusLines()
                return "|cffaaaaaa" .. ((lines and lines[1]) or "") .. "|r"
            end
            if not st.installed then return "|cffff5050Not installed (folder " .. (addon.addon or "?") .. " missing)|r" end
            if st.willLoad then return "|cff40ff40Turns on after a reload|r" end
            return "|cff888888Off in the AddOn list|r"
        end)
        status:SetPoint("TOPLEFT", ns and 314 or 200, y - 6)
        status:SetWordWrap(false)
        local toggle = W.Button(page, "", 110, 22, function()
            local st = Suite:ModuleAddonState(key)
            Suite:SetModuleAddon(key, not st.willLoad)
        end)
        toggle:SetPoint("TOPRIGHT", page, "TOPRIGHT", ns and -76 or 0, y - 1)
        W.Register(page, function()
            local st = Suite:ModuleAddonState(key)
            toggle:SetText(st.willLoad and "Turn off (reload)" or "Turn on (reload)")
            toggle:SetEnabled(st.installed and true or false)
        end)
        if ns then
            local open = W.Button(page, "Settings", 70, 22, function() Suite:Open(key) end)
            open:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y - 1)
        end
        y = y - 26
    end
    local note = W.Label(page, "|cffaaaaaaThe buttons on the right turn a part off or on in the game's AddOn list (it loads or not after a reload). " ..
        "Turning a part off never deletes its saved data.|r", "GameFontHighlightSmall", 710)
    note:SetPoint("TOPLEFT", 4, y + 2)
    y = y - 18

    y = y - 10
    W.Header(page, "MilkSuite", 0, y, 710)
    y = y - 18
    W.Check(page, "Show the MilkSuite minimap button", "Left-click opens this window, right-click opens your journey map.",
        function() return not Suite.db.minimap.hide end,
        function(v) Suite.db.minimap.hide = not v; Suite:UpdateMinimapButton() end, 0, y)
    W.Check(page, "Also show each module's own minimap button", "The old per-addon buttons (Threat Callouts, Buffer, Journey, GoldTrail's coin).",
        function() return Suite.db.moduleButtons end,
        function(v) Suite.db.moduleButtons = v; Suite:ApplyModuleButtons() end, 0, y - 24)
    W.Check(page, "Open this window when I log in", nil,
        function() return Suite.db.openOnLogin end,
        function(v) Suite.db.openOnLogin = v end, 0, y - 48)
    W.Check(page, "Pop up a picture when I point at a tab", "One of the pictures in Media\\MemeBoard\\Images (pop_...) pops up over the tab.",
        function() return Suite.db.tabPictures end,
        function(v) Suite.db.tabPictures = v; if not v then Suite:HideTabPicture() end end, 0, y - 72)

    W.Slider(page, function(v) return ("Window size: %d%%"):format(v * 100 + 0.5) end,
        "Scale of this window.", 0.7, 1.3, 0.05, 220,
        function() return Suite.db.scale end,
        function(v) Suite.db.scale = v; if window then window:SetScale(v) end end, 340, y - 16)
    local resetPos = W.Button(page, "Reset window position", 160, 22, function()
        Suite.db.pos = nil
        Suite.db.scale = 1
        window:SetScale(1)
        window:ClearAllPoints()
        window:SetPoint("CENTER")
        Suite:RefreshWindow()
    end)
    resetPos:SetPoint("TOPLEFT", 370, y - 56)

    y = y - 100
    W.Header(page, "Chat commands", 0, y, 710)
    -- only the parts you have
    local parts = {}
    for _, key in ipairs(Suite:InstalledParts()) do
        local info = Suite.MODULE_ADDONS[key]
        if info and info.slash then parts[#parts + 1] = "|cffffff00" .. info.slash[1] .. "|r  " .. info.title end
    end
    local cmds = W.Label(page,
        "|cffffff00/milk|r  open or close this window   (|cffffff00/milk debug|r, |cffffff00/milk addons|r ... open a tab)\n" ..
        table.concat(parts, "     ") .. "\n" ..
        "|cffaaaaaaEach one opens its tab here. Add |r|cffffff00help|r|cffaaaaaa to list its chat commands.|r",
        "GameFontHighlightSmall", 710)
    cmds:SetPoint("TOPLEFT", 4, y - 20)
    cmds:SetSpacing(3)

    local legacy = W.LiveText(page, "GameFontHighlightSmall", 610, function()
        local list = Suite:LoadedLegacy()
        if #list == 0 then return "" end
        local names = {}
        for _, L in ipairs(list) do names[#names + 1] = L.title end
        return "|cffff8040The old separate addons are still turned on: " .. table.concat(names, ", ") ..
            ". Turn them off in the AddOns list (or click below) so nothing runs twice.|r"
    end)
    legacy:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 30)
    local legacyBtn = W.Button(page, "Turn off old addons & reload", 200, 22, function() Suite:DisableLegacy() end)
    legacyBtn:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
    W.Register(page, function()
        local old = #Suite:LoadedLegacy() > 0
        legacyBtn:SetShown(old)
        cmds:SetShown(not old)
    end)

    local ver = W.Label(page, "|cff888888MilkSuite v" .. Suite.VERSION .. "|r", "GameFontHighlightSmall")
    ver:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 4)
    page.liveRefresh = true
end

StaticPopupDialogs["MILKSUITE_RESET_ALL"] = {
    text = "MilkSuite: reset the settings of every module to their defaults?\n\n" ..
           "Your journey, remembered players, tank list, MemeBoard triggers and gold history are kept.",
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function() Suite:ResetAllSettings() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function Suite:ResetAllSettings()
    self:EachModule(function(ns)
        if ns.ResetSettings then self:SafeCall(ns.title or ns.key, ns.ResetSettings) end
    end)
    local keep = { imported = self.db.imported, minimap = self.db.minimap, lastTab = self.db.lastTab,
                   dataCounts = self.db.dataCounts, guardEvents = self.db.guardEvents }
    for k in pairs(self.db) do self.db[k] = nil end
    for k, v in pairs(keep) do self.db[k] = v end
    self.CopyDefaults(self.DeepCopy(self.DEFAULTS), self.db)
    if window then window:SetScale(1) end
    self:ApplyModuleButtons()
    self:Log("Suite", "all settings reset to defaults")
    self:Print("all settings reset to defaults.")
    self:RefreshWindow()
end

local function BuildDebug(page)
    W.Header(page, "Debug", 0, 0, 710)
    W.Check(page, "Debug logging", "Record extra detail from the modules in the log below. Errors are always recorded.",
        function() return Suite.db.debug end, function(v) Suite.db.debug = v end, 0, -18)
    W.Check(page, "Print debug lines & errors in chat", nil,
        function() return Suite.db.debugChat end, function(v) Suite.db.debugChat = v end, 150, -18)
    W.Check(page, "Save the log for the MilkSuite Log app",
        "Keeps the log in WTF\\Account\\<account>\\SavedVariables\\MilkSuite.lua. WoW writes that file when you " ..
        "reload, log out or exit, and the MilkSuite Log desktop app collects it into one file you can share.",
        function() return Suite.db.saveLog ~= false end, function(v) Suite.db.saveLog = v end, 372, -18)

    W.Header(page, "Module status", 0, -50, 710)
    local status = W.LiveText(page, "GameFontHighlightSmall", 610, function()
        local out = {}
        local client = select(4, GetBuildInfo())
        out[#out + 1] = ("|cffaaaaaaMilkSuite v%s   Game interface %s   Player %s|r"):format(
            Suite.VERSION, tostring(client), UnitName("player") or "?")
        Suite:EachModule(function(ns, key)
            local errs = Suite.errors[ns.title] or 0
            local short = ({ threat = "Threat", buffer = "Buffer", manager = "Manager", journey = "Journey", meme = "MemeBoard" })[key]
            errs = errs + (short and Suite.errors[short] or 0)
            out[#out + 1] = ("|cffffd100%s|r  %s%s"):format(ns.title or key,
                OnOff(not ns.IsEnabled or ns.IsEnabled()),
                errs > 0 and ("   |cffff5050" .. errs .. " error" .. (errs == 1 and "" or "s") .. "|r") or "")
            local ok, lines = pcall(function() return ns.GetStatusLines and ns.GetStatusLines() or {} end)
            if ok then
                for _, l in ipairs(lines) do out[#out + 1] = "     " .. l end
            else
                out[#out + 1] = "     |cffff5050status failed: " .. tostring(lines) .. "|r"
            end
        end)
        local legacy = Suite:LoadedLegacy()
        if #legacy > 0 then
            local names = {}
            for _, L in ipairs(legacy) do names[#names + 1] = L.addon end
            out[#out + 1] = "|cffff8040Old addons still loaded: " .. table.concat(names, ", ") .. "|r"
        end
        return table.concat(out, "\n")
    end)
    status:SetSpacing(2)
    -- in its own scroll area: with every part on, the list is taller than the room above the log
    local statusScroll = W.TryCreate("ScrollFrame", "MilkSuiteStatusScroll", page, "UIPanelScrollFrameTemplate")
    statusScroll:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -68)
    statusScroll:SetPoint("BOTTOMRIGHT", page, "TOPRIGHT", -26, -284)
    local statusBody = CreateFrame("Frame", nil, statusScroll)
    statusBody:SetSize(640, 10)
    statusScroll:SetScrollChild(statusBody)
    status:SetParent(statusBody)
    status:ClearAllPoints()
    status:SetPoint("TOPLEFT", statusBody, "TOPLEFT", 0, 0)
    W.Register(page, function()
        statusBody:SetHeight(math.max(10, (status:GetStringHeight() or 0) + 4))
        if statusScroll.UpdateScrollChildRect then statusScroll:UpdateScrollChildRect() end
    end)
    page.liveRefresh = true

    -- Log (an edit box, so it can be selected and copied)
    W.Header(page, "Log", 0, -292, 710)
    local scroll = W.TryCreate("ScrollFrame", "MilkSuiteLogScroll", page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -312)
    scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -26, 30)
    local bg = page:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", scroll, -4, 4)
    bg:SetPoint("BOTTOMRIGHT", scroll, 24, -4)
    W.SetColor(bg, 0, 0, 0, 0.4)

    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:ClearFocus()
    box:SetFontObject("GameFontHighlightSmall")
    box:SetWidth(570)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    -- read-only: put the log back if the text is edited
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput then page.UpdateLog() end
    end)
    scroll:SetScrollChild(box)

    function page.UpdateLog()
        if #Suite.log == 0 then
            box:SetText("Nothing logged yet.")
        else
            box:SetText(table.concat(Suite.log, "\n"))
        end
        if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
        C_Timer.After(0, function()
            local max = scroll:GetVerticalScrollRange() or 0
            scroll:SetVerticalScroll(max)
        end)
    end
    Suite.OnLogChanged = function()
        if page:IsVisible() then page.UpdateLog() end
    end
    page:SetScript("OnShow", page.UpdateLog)

    local clear = W.Button(page, "Clear log", 80, 22, function()
        wipe(Suite.log)
        wipe(Suite.errors)
        Suite:ClearSavedLog()
        page.UpdateLog()
        Suite:RefreshWindow()
    end)
    clear:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
    W.Tooltip(clear, "Clear log", "Empties this log and the saved one. The MilkSuite Log app keeps everything it already collected.")
    local selectBtn = W.Button(page, "Select all", 80, 22, function()
        box:SetFocus()
        box:HighlightText()
    end)
    selectBtn:SetPoint("LEFT", clear, "RIGHT", 6, 0)
    W.Tooltip(selectBtn, "Select all", "Selects the whole log. Then press Ctrl+C to copy it.")
    local send = W.Button(page, "Send to app", 100, 22, function() ReloadUI() end)
    send:SetPoint("LEFT", selectBtn, "RIGHT", 6, 0)
    W.Tooltip(send, "Send to the MilkSuite Log app",
        "Reloads the UI so WoW writes the log to disk, and the app picks it up. Same as /reload or /milk sendlog.")

    local reload = W.Button(page, "Reload UI", 80, 22, function() ReloadUI() end)
    reload:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    local resetAll = W.Button(page, "Reset all settings", 120, 22, function() StaticPopup_Show("MILKSUITE_RESET_ALL") end)
    resetAll:SetPoint("RIGHT", reload, "LEFT", -6, 0)
    W.Tooltip(resetAll, "Reset all settings", "Every module back to its default settings. Your journey, remembered players, tank list, MemeBoard triggers and gold history are kept.")
end

-- Every MilkSuite addon, with what it does and whether you have it.
-- (Parts you don't have appear nowhere else in the game.)
local function BuildAddons(page)
    W.Header(page, "All MilkSuite addons", 0, 0, 710)
    local sub = W.Label(page, "|cffaaaaaaEverything in MilkSuite. To add or remove one, open the MilkSuite app and use its Parts page; " ..
        "removing one keeps its saved data.|r", "GameFontHighlightSmall", 700)
    sub:SetPoint("TOPLEFT", 2, -24)
    local y = -50
    local art = Suite.PART_ICONS
    local STEP = 36   -- every part plus the extra addons fit in the smallest window (530 high)
    for _, key in ipairs(Suite.MODULE_ORDER) do
        local info = Suite.MODULE_ADDONS[key] or {}
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(710, STEP)
        row:SetPoint("TOPLEFT", 0, y)
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(32, 32)
        icon:SetPoint("LEFT", 2, 0)
        if art and art[key] then
            icon:SetTexture(art.file)
            icon:SetTexCoord(art[key][1], art[key][2], art[key][3], art[key][4])
        else
            icon:SetTexture(info.icon)
        end
        local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -3)
        name:SetText(info.title or key)
        local about = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        about:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
        about:SetText("|cffc8c8c8" .. (info.about or "") .. "|r")
        local status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        status:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        W.Register(page, function()
            local have = Suite.modules[key] or Suite:ModuleAddonState(key).installed
            status:SetText(have and "|cff40ff40Installed|r" or "|cff9a9a9aAdd it with the MilkSuite app|r")
            icon:SetDesaturated(not have)
            icon:SetAlpha(have and 1 or 0.6)
        end)
        y = y - STEP
    end
    -- separate addons from the same zip (MilkTable), with a button to open them
    for _, ex in ipairs(Suite.EXTRA_ADDONS or {}) do
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(710, STEP)
        row:SetPoint("TOPLEFT", 0, y)
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(32, 32)
        icon:SetPoint("LEFT", 2, 0)
        icon:SetTexture(ex.icon)
        local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -3)
        name:SetText(ex.title .. " |cff9a9a9a(its own addon)|r")
        local about = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        about:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
        about:SetText("|cffc8c8c8" .. ex.about .. "|r")
        local status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        status:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        local open = W.Button(row, "Open", 60, 20, function()
            local f = SlashCmdList and SlashCmdList[ex.slash]
            if f then f("") end
        end)
        open:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        W.Register(page, function()
            local st = Suite:AddonState(ex.addon)
            open:SetShown(st.loaded)
            status:SetShown(not st.loaded)
            if st.loaded then status:SetText("")
            elseif st.installed then status:SetText("|cffffd040Installed but off: tick it in the AddOns list, then /reload|r")
            else status:SetText("|cff9a9a9aAdd it with the MilkSuite app|r") end
            icon:SetDesaturated(not st.loaded)
            icon:SetAlpha(st.loaded and 1 or 0.6)
        end)
        y = y - STEP
    end
end

local function GetPage(t)
    if pages[t.key] then return pages[t.key] end
    local page = CreateFrame("Frame", nil, content)
    page:SetAllPoints(content)
    page.title = t.label
    page:Hide()
    pages[t.key] = page

    local ok, err
    if t.key == "general" then
        ok, err = pcall(BuildGeneral, page)
    elseif t.key == "debug" then
        ok, err = pcall(BuildDebug, page)
    elseif t.key == "addons" then
        ok, err = pcall(BuildAddons, page)
    else
        ModuleHeader(page, t)
        local inner = CreateFrame("Frame", nil, page)
        inner:SetPoint("TOPLEFT", 0, -50)
        inner:SetPoint("BOTTOMRIGHT", 0, 0)
        page.module = t.module
        page.inner = inner
        if t.module.BuildPage then
            ok, err = pcall(t.module.BuildPage, inner)
            -- the module's widgets registered on `inner`; refresh both
            local refreshers = inner.refreshers
            if refreshers then
                for _, fn in ipairs(refreshers) do W.Register(page, fn) end
            end
            page.liveRefresh = inner.liveRefresh
        else
            ok, err = false, "this module has no settings page"
        end
    end
    if not ok then
        Suite:Error(t.label, "page failed to build: " .. tostring(err))
        local msg = W.Label(page, "|cffff5050This tab failed to build:|r\n" .. tostring(err) ..
            "\n\nSee the Debug tab for details.", "GameFontHighlight", 600)
        msg:SetPoint("TOPLEFT", 0, -60)
    end
    return page
end

------------------------------------------------------------------------
-- A picture that pops up over a tab while you point at it
------------------------------------------------------------------------
local POP_SIZE, POP_TIME = 112, 0.14
local pop, lastPic

function Suite:ShowTabPicture(button)
    if not (self.db and self.db.tabPictures) or not window then return end
    local list = self.TAB_PICTURES
    if not list or #list == 0 then return end
    if not pop then
        pop = CreateFrame("Frame", nil, window)
        pop:SetFrameStrata("TOOLTIP")
        pop:EnableMouse(false)          -- clicks still reach the tab underneath
        pop.tex = pop:CreateTexture(nil, "ARTWORK")
        pop.tex:SetAllPoints()
        pop:SetScript("OnUpdate", function(f, dt)
            f.t = (f.t or 0) + dt
            local k = math.min(1, f.t / POP_TIME)
            k = 1 - (1 - k) * (1 - k)    -- ease out
            local s = POP_SIZE * (0.35 + 0.65 * k)
            f:SetSize(s, s)
            f:SetAlpha(k)
        end)
    end
    -- a different picture from last time
    local i = math.random(#list)
    if #list > 1 and i == lastPic then i = i % #list + 1 end
    lastPic = i
    pop.tex:SetTexture(self.PICTURES_DIR .. list[i]:gsub("%.tga$", ""))
    pop:ClearAllPoints()
    pop:SetPoint("BOTTOM", button, "TOP", 18, -6)   -- standing on the tab
    pop.t = 0
    pop:SetSize(POP_SIZE * 0.35, POP_SIZE * 0.35)
    pop:SetAlpha(0)
    pop:Show()
end

function Suite:HideTabPicture()
    if pop then pop:Hide() end
end

local function ShowTab(key)
    local tab
    for _, t in ipairs(TABS) do if t.key == key then tab = t end end
    if not tab then tab = TABS[1] end
    current = tab.key
    Suite.db.lastTab = current
    if window then W.ReleaseFocus(window) end
    for k, p in pairs(pages) do if k ~= current then p:Hide() end end
    GetPage(tab):Show()
    Suite:RefreshWindow()
end

------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------
local function CreateWindow()
    TABS = { { key = "general", label = "General", icon = "Interface\\Icons\\INV_Drink_Milk_01" } }
    for _, key in ipairs(Suite.MODULE_ORDER) do
        local ns = Suite.modules[key]
        if ns then
            local label = ({ threat = "Threat Callouts", buffer = "Buffer", manager = "MilkMan-ager",
                             journey = "Milkman's Journey", meme = "MemeBoard" })[key] or ns.title
            TABS[#TABS + 1] = { key = key, label = label, icon = ns.icon, module = ns }
        end
    end
    TABS[#TABS + 1] = { key = "addons", label = "All addons", icon = "Interface\\Icons\\INV_Misc_Book_11" }
    TABS[#TABS + 1] = { key = "debug", label = "Debug", icon = "Interface\\Icons\\INV_Misc_Gear_01" }

    local f, templated = W.TryCreate("Frame", "MilkSuiteFrame", UIParent, "BasicFrameTemplateWithInset")
    local n = #Suite:InstalledParts()
    f:SetSize(WIN_W, math.max(WIN_H, 312 + 26 * n, 194 + 30 * n))   -- room for the General page and the tabs
    if not templated then
        local bg = f:CreateTexture(nil, "BACKGROUND")
        W.SetColor(bg, 0.05, 0.05, 0.07, 0.94)
        bg:SetAllPoints()
        local bar = f:CreateTexture(nil, "ARTWORK")
        W.SetColor(bar, 0.1, 0.3, 0.45, 0.9)
        bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(24)
        local close = W.TryCreate("Button", nil, f, "UIPanelCloseButton")
        close:SetSize(24, 24)
        close:SetPoint("TOPRIGHT", 2, 2)
        if not close:GetNormalTexture() then
            close:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
            close:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
            close:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
        end
        close:SetScript("OnClick", function() f:Hide() end)
    end
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        Suite.db.pos = { point, relPoint, x, y }
    end)
    local p = Suite.db.pos
    if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER") end
    f:SetScale(Suite.db.scale or 1)
    f:Hide()
    tinsert(UISpecialFrames, "MilkSuiteFrame")  -- Escape closes it

    local title = f.TitleText or f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if not f.TitleText then title:SetPoint("TOP", 0, -5) end
    title:SetText("|cffffffffMilk|r|cff40c0ffSuite|r")

    -- left navigation
    local navBg = f:CreateTexture(nil, "BORDER")
    W.SetColor(navBg, 0, 0, 0, 0.25)
    navBg:SetPoint("TOPLEFT", 8, -28)
    navBg:SetPoint("BOTTOMLEFT", 8, 8)
    navBg:SetWidth(NAV_W + 8)

    local y = -36
    for i, t in ipairs(TABS) do
        if t.key == "addons" then y = y - 12 end  -- small gap before All addons and Debug
        local b = W.Button(f, t.label, NAV_W - 4, 26, function() ShowTab(t.key) end)
        b:SetPoint("TOPLEFT", 12, y)
        local fs = b:GetFontString()
        if fs then
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", 28, 0)
            fs:SetJustifyH("LEFT")
        end
        local icon = b:CreateTexture(nil, "OVERLAY")
        icon:SetTexture(t.icon)
        icon:SetSize(18, 18)
        icon:SetPoint("LEFT", 6, 0)
        b.icon = icon
        b:HookScript("OnEnter", function(self) Suite:ShowTabPicture(self) end)
        b:HookScript("OnLeave", function() Suite:HideTabPicture() end)
        navButtons[t.key] = b
        y = y - 30
        if i == 1 then y = y - 8 end         -- small gap after General
    end
    -- an Arcade button under the tabs (opens the Extras arcade)
    if Suite.modules.arcade then
        local b = W.Button(f, "Arcade", NAV_W - 4, 26, function()
            f:Hide()   -- the arcade opens in its own window, which this one would cover
            Suite:SafeCall("Extras", Suite.modules.arcade.Toggle)
        end)
        b:SetPoint("TOPLEFT", 12, y - 12)
        local fs = b:GetFontString()
        if fs then
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", 28, 0)
            fs:SetJustifyH("LEFT")
        end
        b.icon = b:CreateTexture(nil, "OVERLAY")
        b.icon:SetTexture("Interface\\Icons\\INV_Misc_Dice_01")
        b.icon:SetSize(18, 18)
        b.icon:SetPoint("LEFT", 6, 0)
        navButtons.arcade = b
    end


    content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", NAV_W + 26, -36)
    content:SetPoint("BOTTOMRIGHT", -16, 14)

    -- live refresh for status lines on the showing tab
    local tick = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        tick = tick + elapsed
        if tick < 0.5 then return end
        tick = 0
        local page = current and pages[current]
        if page and page.liveRefresh then Suite:RefreshWindow() end
    end)
    f:SetScript("OnShow", function() W.ReleaseFocus(f); Suite:RefreshWindow() end)
    f:SetScript("OnHide", function() W.ReleaseFocus(f) end)

    -- drag the bottom-right corner to resize (same setting as "Window size")
    function f:SaveSpot()
        local point, _, relPoint, x, y = self:GetPoint()
        Suite.db.pos = { point, relPoint, x, y }
    end
    W.ScaleGrip(f, function() return Suite.db.scale or 1 end,
        function(s) Suite.db.scale = s end, 0.6, 1.5)

    -- the Easter egg: click the title five times quickly
    local egg = CreateFrame("Button", nil, f)
    egg:SetSize(160, 20)
    egg:SetPoint("TOP", 0, -2)
    egg:RegisterForDrag("LeftButton")
    egg:SetScript("OnDragStart", function() f:StartMoving() end)
    egg:SetScript("OnDragStop", function() f:StopMovingOrSizing(); f:SaveSpot() end)
    egg:SetScript("OnClick", function(self)
        local now = GetTime()
        if not self.first or now - self.first > 2.5 then self.first, self.n = now, 0 end
        self.n = self.n + 1
        if self.n >= 5 then self.first = nil; Suite:OpenSecret() end
    end)

    window = f
end

-- Opens the hidden arcade, if its addon is on. Says nothing if it isn't.
function Suite:OpenSecret()
    local ns = self.modules.arcade
    if ns and ns.Toggle then
        if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST or 31578) end
        self:SafeCall("Extras", ns.Toggle)
    end
end

function Suite:Open(tab)
    if not self.db then return end
    if not window then
        local ok, err = pcall(CreateWindow)
        if not ok then
            window = nil
            self:Error("Window", "failed to build: " .. tostring(err))
            self:Print("|cffff5050the settings window failed to build: " .. tostring(err) .. "|r")
            return
        end
    end
    window:Show()
    ShowTab(TAB_ALIASES[tab or ""] or tab or self.db.lastTab or "general")
end

function Suite:Hide()
    if window then window:Hide() end
end

-- Opens the window on `tab`; closes it if it's already showing that tab.
function Suite:Toggle(tab)
    if window and window:IsShown() and (not tab or current == (TAB_ALIASES[tab] or tab)) then
        window:Hide()
    else
        self:Open(tab)
    end
end

------------------------------------------------------------------------
-- MilkSuite minimap button
------------------------------------------------------------------------
function Suite:UpdateMinimapButton()
    if minimapButton then minimapButton:SetShown(not self.db.minimap.hide) end
end

local function CreateMinimapButton()
    minimapButton = W.MinimapButton({
        name = "MilkSuiteMinimapButton",
        icon = "Interface\\Icons\\INV_Drink_Milk_01",
        getAngle = function() return Suite.db.minimap.angle end,
        setAngle = function(a) Suite.db.minimap.angle = a end,
        onClick = function(button)
            if button == "RightButton" then
                local j = Suite.modules.journey
                if j and j.MMJ and j.MMJ.db then
                    Suite:Hide()
                    j.MMJ:OpenJourney()
                end
            else
                Suite:Toggle()
            end
        end,
        onTooltip = function(tt)
            tt:SetText("|cffffffffMilk|r|cff40c0ffSuite|r")
            Suite:EachModule(function(ns)
                tt:AddDoubleLine(ns.title or ns.key, OnOff(not ns.IsEnabled or ns.IsEnabled()), 1, 1, 1)
            end)
            tt:AddLine(" ")
            tt:AddLine("|cffffff00Left-click|r settings", 0.8, 0.8, 0.8)
            tt:AddLine("|cffffff00Right-click|r replay your journey", 0.8, 0.8, 0.8)
            tt:AddLine("|cffffff00Drag|r move this button", 0.8, 0.8, 0.8)
        end,
    })
    Suite:UpdateMinimapButton()
end

------------------------------------------------------------------------
-- Interface Options > AddOns entry (a button that opens the window)
------------------------------------------------------------------------
local function RegisterOptionsPanel()
    local panel = CreateFrame("Frame")
    panel.name = "MilkSuite"
    local t = W.Label(panel, "MilkSuite", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    local d = W.Label(panel, "Threat Callouts, MilkMans Buffer, MilkMan-ager, MilkMan's Journey and MemeBoard.", "GameFontHighlight")
    d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
    local b = W.Button(panel, "Open settings", 140, 24, function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
        Suite:Open()
    end)
    b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -12)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local cat = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(cat)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

-- Called by Core.lua once everything has loaded.
function Suite.InitUI()
    Suite:SafeCall("Window", CreateMinimapButton)
    Suite:SafeCall("Window", RegisterOptionsPanel)
end

------------------------------------------------------------------------
-- /milk
------------------------------------------------------------------------
SLASH_MILKSUITE1 = "/milk"
SLASH_MILKSUITE2 = "/milksuite"
SlashCmdList["MILKSUITE"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "" then
        Suite:Toggle()
    elseif msg == "help" then
        Suite:Print("/milk - open or close the settings window")
        local tabs = { "general" }
        local short = { frametune = "ft", bagsort = "bags" }
        for _, key in ipairs(Suite:InstalledParts()) do tabs[#tabs + 1] = short[key] or key end
        tabs[#tabs + 1] = "addons"; tabs[#tabs + 1] = "debug"
        Suite:Print("/milk " .. table.concat(tabs, " | ") .. " - open a tab")
        Suite:Print("/milk minimap - show or hide the MilkSuite minimap button")
        Suite:Print("/milk sendlog - reload so the MilkSuite Log app gets the latest log")
    elseif msg == "moo" then
        Suite:OpenSecret()
    elseif msg == "sendlog" then
        ReloadUI()
    elseif msg == "minimap" then
        Suite.db.minimap.hide = not Suite.db.minimap.hide
        Suite:UpdateMinimapButton()
        Suite:Print("minimap button " .. (Suite.db.minimap.hide and "hidden" or "shown") .. ".")
    elseif msg:match("^%S+%s+%S") and TAB_ALIASES[msg:match("^(%S+)")]
            and Suite.modules[TAB_ALIASES[msg:match("^(%S+)")]] and Suite.modules[TAB_ALIASES[msg:match("^(%S+)")]].Slash then
        Suite.modules[TAB_ALIASES[msg:match("^(%S+)")]].Slash(msg:match("^%S+%s+(.-)$"))
    elseif TAB_ALIASES[msg] and not (Suite.MODULE_ADDONS[TAB_ALIASES[msg]] and not Suite.modules[TAB_ALIASES[msg]]
            and not Suite:ModuleAddonState(TAB_ALIASES[msg]).installed) then
        Suite:Open(TAB_ALIASES[msg])
    else
        Suite:Print("unknown option '" .. msg .. "'. Type /milk help.")
    end
end
