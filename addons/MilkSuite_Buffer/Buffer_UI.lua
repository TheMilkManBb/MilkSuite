--[[
    MilkSuite - MilkMans Buffer module: settings page (General / Checks /
    Players sub-tabs), player memory browser, minimap button.
    Open with /mmb or the MilkSuite window.
]]

local ADDON_NAME = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("buffer")
local UI = {}
ns.UI = UI

local main    -- the Buffer tab page inside the MilkSuite window
local pages, tabButtons = {}, {}
local refreshers = {}
local selectedPlayer
local playerRows, abilityBoxes = {}, {}

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------
local function ClassColor(class)
    local t = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = class and t and t[class]
    if c then return c.r, c.g, c.b end
    return 0.8, 0.8, 0.8
end

local function ClassHex(class)
    local r, g, b = ClassColor(class)
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

local function ClassName(class)
    return (LOCALIZED_CLASS_NAMES_MALE and class and LOCALIZED_CLASS_NAMES_MALE[class]) or class or "Unknown"
end

local function Label(parent, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetText(text or "")
    fs:SetJustifyH("LEFT")
    return fs
end

local function Tooltip(widget, title, body)
    widget:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        if body then GameTooltip:AddLine(body, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Checkbox(parent, text, get, set, tip, noRegister)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    if cb.Text then cb.Text:SetText("") end
    cb.label = Label(cb, text)
    cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 1)
    cb.get, cb.set = get, set
    cb:SetScript("OnClick", function(self)
        self.set(self:GetChecked() and true or false)
        UI.Refresh()
    end)
    if tip then Tooltip(cb, text, tip) end
    cb.Update = function() if cb.get then cb:SetChecked(cb.get() and true or false) end end
    if not noRegister then refreshers[#refreshers + 1] = cb.Update end
    return cb
end

local function Button(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 100, h or 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Stepper(parent, text, minV, maxV, step, suffix, get, set, tip)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(270, 24)
    local l = Label(f, text)
    l:SetPoint("LEFT")
    local plus = Button(f, "+", 24, 22)
    plus:SetPoint("RIGHT")
    local val = Label(f, "", "GameFontNormal")
    val:SetWidth(44)
    val:SetJustifyH("CENTER")
    val:SetPoint("RIGHT", plus, "LEFT", -2, 0)
    local minus = Button(f, "-", 24, 22)
    minus:SetPoint("RIGHT", val, "LEFT", -2, 0)
    local function change(d)
        local v = (get() or minV) + d
        v = math.max(minV, math.min(maxV, v))
        set(v)
        f.Update()
    end
    plus:SetScript("OnClick", function() change(IsShiftKeyDown() and step * 5 or step) end)
    minus:SetScript("OnClick", function() change(-(IsShiftKeyDown() and step * 5 or step)) end)
    f.Update = function() val:SetText(tostring(get()) .. (suffix or "")) end
    refreshers[#refreshers + 1] = f.Update
    if tip then
        local hit = CreateFrame("Frame", nil, f)
        hit:SetPoint("TOPLEFT"); hit:SetPoint("BOTTOMRIGHT", minus, "BOTTOMLEFT", -4, 0)
        hit:EnableMouse(true)
        Tooltip(hit, text, tip .. "\n(Shift-click +/- for bigger steps)")
    end
    return f
end

local function Header(parent, text)
    local fs = Label(parent, text, "GameFontNormal")
    return fs
end

------------------------------------------------------------------------
-- General page
------------------------------------------------------------------------
local function BuildGeneral(page)
    local DB = ns.DB
    local y = 0
    local function col1(widget, h)
        widget:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
        y = y - (h or 26)
    end

    local h1 = Header(page, "What to watch")
    col1(h1, 20)
    col1(Checkbox(page, "Addon enabled", function() return ns.DB.enabled end, function(v) ns.DB.enabled = v end))
    col1(Checkbox(page, "Buffs (Battle Shout, Fort, blessings...)", function() return ns.DB.buffs end, function(v) ns.DB.buffs = v end,
        "Call out missing class buffs and self-buffs."))
    col1(Checkbox(page, "Dispellable debuffs on the group", function() return ns.DB.dispels end, function(v) ns.DB.dispels = v end,
        "Magic / Curse / Poison / Disease on a group member: ask someone who can remove it."))
    col1(Checkbox(page, "Debuffs on elite/boss target", function() return ns.DB.targetDebuffs end, function(v) ns.DB.targetDebuffs = v end,
        "Sunder Armor, Faerie Fire, Hunter's Mark, Curses... while in combat."))

    y = y - 6
    col1(Header(page, "When"), 20)
    col1(Checkbox(page, "Only while I'm in combat", function() return ns.DB.onlyInCombat end, function(v) ns.DB.onlyInCombat = v end))
    col1(Checkbox(page, "Only call out players near me", function() return ns.DB.nearOnly end, function(v) ns.DB.nearOnly = v end,
        "Uses the same range check that dims far-away players on your raid frames (about 40 yards). Players farther away aren't called out, and their missing buffs aren't counted until they come back."))
    col1(Checkbox(page, "Stay quiet in cities and inns", function() return ns.DB.quietWhenResting end, function(v) ns.DB.quietWhenResting = v end))
    col1(Checkbox(page, "Remind me about my own buffs when solo", function() return ns.DB.solo end, function(v) ns.DB.solo = v end))

    y = y - 6
    col1(Header(page, "Other"), 20)
    col1(Checkbox(page, "Use remembered player info", function() return ns.DB.useKnowledge end, function(v) ns.DB.useKnowledge = v end,
        "Use what the addon learned in earlier sessions (who has which buffs, which paladin blesses whom)."))
    col1(Checkbox(page, "Remember my friends list", function() return ns.DB.recordFriends end,
        function(v) ns.DB.recordFriends = v; if v then ns.ImportFriends() end end))
    col1(Checkbox(page, "Only one addon user announces", function() return ns.DB.coordinate end, function(v) ns.DB.coordinate = v end,
        "If several people in the group run MilkMans Buffer, only one of them posts to chat."))

    -- Right column
    local x = 320
    y = 0
    local function col2(widget, h)
        widget:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
        y = y - (h or 26)
    end

    col2(Header(page, "Send callouts by"), 20)
    col2(Checkbox(page, "Whisper the player", function() return ns.DB.whisper end, function(v) ns.DB.whisper = v end))
    col2(Checkbox(page, "Party / raid chat (@Name)", function() return ns.DB.partyChat end, function(v) ns.DB.partyChat = v end))
    col2(Checkbox(page, "Say (/s) - dungeons and raids only", function() return ns.DB.sayChat end, function(v) ns.DB.sayChat = v end,
        "The game blocks addons from using /say outside dungeons and raids, so it's only sent there. Everyone nearby sees /say, not just your group."))
    col2(Checkbox(page, "Also list them in my chat window", function() return ns.DB.showOnScreen end, function(v) ns.DB.showOnScreen = v end,
        "Shows callouts meant for other players in your own chat window. Only you see these. Untick everything above to test without sending anything."))

    y = y - 6
    col2(Header(page, "Timing"), 20)
    col2(Stepper(page, "Buff missing for", 1, 60, 1, "s",
        function() return ns.DB.delay end, function(v) ns.DB.delay = v end,
        "How long a buff must be missing before a callout."))
    col2(Stepper(page, "Repeat same callout after", 10, 600, 5, "s",
        function() return ns.DB.cooldown end, function(v) ns.DB.cooldown = v end))
    col2(Stepper(page, "Debuff before dispel call", 0, 15, 1, "s",
        function() return ns.DB.dispelDelay end, function(v) ns.DB.dispelDelay = v end))
    col2(Stepper(page, "Repeat dispel call after", 5, 120, 5, "s",
        function() return ns.DB.dispelCooldown end, function(v) ns.DB.dispelCooldown = v end))
    col2(Stepper(page, "Combat before target check", 1, 60, 1, "s",
        function() return ns.DB.targetDelay end, function(v) ns.DB.targetDelay = v end))

    y = y - 6
    col2(Header(page, "Alerts aimed at me"), 20)
    col2(Checkbox(page, "Big on-screen text", function() return ns.DB.screenAlert end, function(v) ns.DB.screenAlert = v end))
    col2(Checkbox(page, "Sound", function() return ns.DB.sound end, function(v) ns.DB.sound = v end))

    local test = Button(page, "Test callout", 120, 22, function() ns.TestCallout() end)
    test:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", x, 0)
    local defaults = Button(page, "Reset settings", 120, 22, function() ns.ResetSettings(); UI.Refresh() end)
    defaults:SetPoint("LEFT", test, "RIGHT", 8, 0)
    Tooltip(defaults, "Reset settings", "Restores default settings. Remembered players are kept.")

    page.status = Label(page, "", "GameFontDisableSmall")
    page.status:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 4)
    refreshers[#refreshers + 1] = function()
        page.status:SetText(("Other addon users in group: %d  |  %s"):format(
            ns.CountUsers(), ns.IsAnnouncer() and "you announce" or "another user announces"))
    end
end

------------------------------------------------------------------------
-- Checks page
------------------------------------------------------------------------
local function BuildChecks(page)
    local intro = Label(page, "Untick anything you don't want called out.", "GameFontNormal")
    intro:SetPoint("TOPLEFT", 0, 0)

    local items = {}
    for _, f in ipairs(ns.BUFFS) do
        items[#items + 1] = { key = f.key, label = f.label, class = f.class,
            kind = f.scope == "self" and "self buff" or "group buff" }
    end
    for _, f in ipairs(ns.TARGET_DEBUFFS) do
        items[#items + 1] = { key = f.key, label = f.label, class = f.classes[1], kind = "target debuff" }
    end

    local perCol = math.ceil(#items / 2)
    for i, it in ipairs(items) do
        local colX = (i <= perCol) and 0 or 300
        local row = (i <= perCol) and (i - 1) or (i - 1 - perCol)
        local text = ClassHex(it.class) .. it.label .. "|r |cff888888(" .. it.kind .. ")|r"
        local cb = Checkbox(page, text,
            function() return not ns.DB.disabled[it.key] end,
            function(v) ns.DB.disabled[it.key] = (not v) or nil end)
        cb:SetPoint("TOPLEFT", page, "TOPLEFT", colX, -24 - row * 24)
    end
end

------------------------------------------------------------------------
-- Players page
------------------------------------------------------------------------
local function SortedPlayers(filter)
    local list = {}
    filter = filter and filter:lower() or ""
    for name, p in pairs(ns.PDB or {}) do
        if filter == "" or name:lower():find(filter, 1, true)
           or (p.class and p.class:lower():find(filter, 1, true)) then
            list[#list + 1] = name
        end
    end
    table.sort(list, function(a, b)
        local la, lb = ns.PDB[a].lastSeen or 0, ns.PDB[b].lastSeen or 0
        if la ~= lb then return la > lb end
        return a < b
    end)
    return list
end

local function AbilitiesFor(class)
    local out = {}
    if not class then return out end
    for _, f in ipairs(ns.BUFFS) do
        if f.class == class then out[#out + 1] = f end
    end
    for _, f in ipairs(ns.TARGET_DEBUFFS) do
        for _, c in ipairs(f.classes) do
            if c == class then out[#out + 1] = f; break end
        end
    end
    return out
end

local function RefreshDetail(page)
    local d = page.detail
    local p = selectedPlayer and ns.PDB[selectedPlayer]
    for _, cb in ipairs(abilityBoxes) do cb:Hide() end
    if not p then
        d.name:SetText("Select a player")
        d.info:SetText("The addon remembers everyone you group with and their buffs.\nTick boxes to teach it things it hasn't seen yet.")
        d.abilHeader:Hide(); d.received:SetText(""); d.forget:Hide(); d.friend:Hide()
        return
    end
    local short = ns.Short(selectedPlayer)
    d.name:SetText(ClassHex(p.class) .. short .. "|r")
    local parts = {}
    parts[#parts + 1] = ("Level %s %s"):format(tostring(p.level or "?"), ClassName(p.class))
    parts[#parts + 1] = ("grouped %d time%s"):format(p.timesGrouped or 0, (p.timesGrouped == 1) and "" or "s")
    parts[#parts + 1] = "last seen " .. (p.lastSeen and date("%Y-%m-%d", p.lastSeen) or "never")
    d.info:SetText(table.concat(parts, "  |  ") .. "\n|cff888888" .. selectedPlayer .. "|r")
    d.forget:Show()
    d.friend:Show()
    d.friend:SetChecked(p.friend and true or false)

    local abil = AbilitiesFor(p.class)
    d.abilHeader:SetShown(#abil > 0)
    if #abil == 0 then
        d.abilHeader:Show()
        d.abilHeader:SetText(p.class and "Nothing to track for this class." or "Class unknown - group with them once.")
    else
        d.abilHeader:SetText("Known buffs / debuffs (ticked = they have it):")
    end
    for i, f in ipairs(abil) do
        local cb = abilityBoxes[i]
        if not cb then
            cb = Checkbox(d, "", nil, nil, nil, true)
            abilityBoxes[i] = cb
        end
        local key = f.key
        local variant = p.provides and p.variant and p.variant[key]
        local text = f.label
        if variant and variant ~= f.label then text = text .. " |cff88ccff(" .. variant .. ")|r" end
        cb.label:SetText(text)
        cb.get = function() return p.provides and p.provides[key] end
        cb.set = function(v)
            p.provides = p.provides or {}
            p.provides[key] = v or nil
        end
        cb:ClearAllPoints()
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        cb:SetPoint("TOPLEFT", d.abilHeader, "BOTTOMLEFT", col * 165, -4 - row * 24)
        cb:Update()
        cb:Show()
    end

    local rec = {}
    for key, r in pairs(p.received or {}) do
        local f = ns.FAMILY_BY_KEY[key]
        local giver = ns.PDB[r.by]
        rec[#rec + 1] = ("%s from %s%s|r"):format(f and f.label or key,
            ClassHex(giver and giver.class), ns.Short(r.by))
    end
    table.sort(rec)
    local rows = math.ceil(#abil / 2)
    d.received:ClearAllPoints()
    d.received:SetPoint("TOPLEFT", d.abilHeader, "BOTTOMLEFT", 0, -12 - rows * 24)
    d.received:SetText(#rec > 0 and ("Usually receives:\n" .. table.concat(rec, "\n")) or "")
end

local function RefreshPlayers()
    local page = pages.players
    if not page or not ns.PDB then return end
    local list = SortedPlayers(page.filter:GetText())
    local content = page.content
    for i, name in ipairs(list) do
        local row = playerRows[i]
        if not row then
            row = CreateFrame("Button", nil, content)
            row:SetSize(200, 18)
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * 18)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            row.sel = row:CreateTexture(nil, "BACKGROUND")
            row.sel:SetAllPoints()
            row.sel:SetColorTexture(1, 0.82, 0, 0.25)
            row.text = Label(row, "", "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", 4, 0)
            row.text:SetWidth(190)
            row:SetScript("OnClick", function(self)
                selectedPlayer = self.player
                RefreshPlayers()
            end)
            playerRows[i] = row
        end
        local p = ns.PDB[name]
        row.player = name
        local tag = p.friend and " |cff66ff66*|r" or ""
        row.text:SetText(ClassHex(p.class) .. ns.Short(name) .. "|r |cff888888" .. tostring(p.level or "") .. "|r" .. tag)
        row.sel:SetShown(name == selectedPlayer)
        row:Show()
    end
    for i = #list + 1, #playerRows do playerRows[i]:Hide() end
    content:SetHeight(math.max(1, #list * 18))

    local total = 0
    for _ in pairs(ns.PDB) do total = total + 1 end
    page.count:SetText(("%d remembered  (|cff66ff66*|r = friend)"):format(total))

    if selectedPlayer and not ns.PDB[selectedPlayer] then selectedPlayer = nil end
    RefreshDetail(page)
end
UI.RefreshPlayers = RefreshPlayers

StaticPopupDialogs["MILKSUITE_BUFFER_CLEAR"] = {
    text = "MilkMans Buffer: forget ALL remembered players?",
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function() ns.ClearPlayers(); selectedPlayer = nil; RefreshPlayers() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function BuildPlayers(page)
    local filterLabel = Label(page, "Search:", "GameFontNormalSmall")
    filterLabel:SetPoint("TOPLEFT", 0, -4)
    local filter = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    filter:SetSize(150, 20)
    filter:SetPoint("LEFT", filterLabel, "RIGHT", 10, 0)
    filter:SetAutoFocus(false)
    filter:ClearFocus()
    filter:SetScript("OnTextChanged", function() RefreshPlayers() end)
    filter:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    page.filter = filter

    local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -30)
    scroll:SetSize(205, 300)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(205, 1)
    scroll:SetScrollChild(content)
    page.content = content

    local bg = page:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", scroll, -2, 2)
    bg:SetPoint("BOTTOMRIGHT", scroll, 2, -2)
    bg:SetColorTexture(0, 0, 0, 0.3)

    page.count = Label(page, "", "GameFontDisableSmall")
    page.count:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", 0, -6)

    local import = Button(page, "Import friends", 110, 22, function()
        local n = ns.ImportFriends()
        ns.Print(("imported %d new friend%s."):format(n, n == 1 and "" or "s"))
        RefreshPlayers()
    end)
    import:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
    local clear = Button(page, "Clear all", 90, 22, function() StaticPopup_Show("MILKSUITE_BUFFER_CLEAR") end)
    clear:SetPoint("LEFT", import, "RIGHT", 6, 0)

    -- detail panel
    local d = CreateFrame("Frame", nil, page)
    d:SetPoint("TOPLEFT", page, "TOPLEFT", 240, 0)
    d:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    page.detail = d

    d.name = Label(d, "", "GameFontNormalLarge")
    d.name:SetPoint("TOPLEFT", 0, 0)
    d.info = Label(d, "", "GameFontHighlightSmall")
    d.info:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -6)
    d.info:SetWidth(340)

    d.friend = Checkbox(d, "Friend", function() return selectedPlayer and ns.PDB[selectedPlayer] and ns.PDB[selectedPlayer].friend end,
        function(v) if selectedPlayer and ns.PDB[selectedPlayer] then ns.PDB[selectedPlayer].friend = v or nil end end, nil, true)
    d.friend:SetPoint("TOPRIGHT", d, "TOPRIGHT", -50, 2)

    d.abilHeader = Label(d, "", "GameFontNormal")
    d.abilHeader:SetPoint("TOPLEFT", d.info, "BOTTOMLEFT", 0, -14)

    d.received = Label(d, "", "GameFontHighlightSmall")
    d.received:SetWidth(340)

    d.forget = Button(d, "Forget player", 110, 22, function()
        if selectedPlayer then ns.ForgetPlayer(selectedPlayer); selectedPlayer = nil; RefreshPlayers() end
    end)
    d.forget:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", 0, 0)
end

------------------------------------------------------------------------
-- Tab page inside the MilkSuite window
------------------------------------------------------------------------
local function ShowPage(name)
    for k, p in pairs(pages) do p:SetShown(k == name) end
    for k, b in pairs(tabButtons) do
        if k == name then b:LockHighlight() else b:UnlockHighlight() end
    end
    UI.current = name
    if name == "players" then RefreshPlayers() end
end

function ns.BuildPage(f)
    main = f

    local tabs = { { "general", "General" }, { "checks", "Checks" }, { "players", "Players" } }
    for i, t in ipairs(tabs) do
        local b = Button(f, t[2], 100, 22, function() ShowPage(t[1]) end)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * 104, 0)
        tabButtons[t[1]] = b

        local page = CreateFrame("Frame", nil, f)
        page:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -32)
        page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
        page:Hide()
        pages[t[1]] = page
    end

    BuildGeneral(pages.general)
    BuildChecks(pages.checks)
    BuildPlayers(pages.players)

    -- refresh the player list while it's open and the memory changes
    local acc = 0
    f:SetScript("OnUpdate", function(self, el)
        acc = acc + el
        if acc < 2 then return end
        acc = 0
        if UI.current == "players" and ns.playersChanged then
            ns.playersChanged = false
            RefreshPlayers()
        end
    end)

    ShowPage("general")
end

-- Called by the MilkSuite window when this tab is refreshed.
function ns.RefreshPage()
    if not main or not main:IsVisible() then return end
    for _, fn in ipairs(refreshers) do pcall(fn) end
    if UI.current == "players" then RefreshPlayers() end
end

function UI.Refresh() Suite:RefreshWindow() end
function UI.Toggle() Suite:Toggle("buffer") end

------------------------------------------------------------------------
-- Minimap button (hidden unless "module minimap buttons" is on)
------------------------------------------------------------------------
function ns.SetMinimapShown(show)
    if ns.DB then ns.DB.minimap = show and true or false end
    if UI.minimapButton then UI.minimapButton:SetShown(show and true or false) end
end

local function CreateMinimapButton()
    local b = Suite.W.MinimapButton({
        name = "MilkSuite_BufferMinimapButton",
        icon = ns.icon,
        getAngle = function() return ns.DB.minimapAngle end,
        setAngle = function(a) ns.DB.minimapAngle = a end,
        onClick = function(btn)
            if btn == "RightButton" then
                ns.DB.enabled = not ns.DB.enabled
                ns.Print(ns.DB.enabled and "enabled" or "disabled")
                UI.Refresh()
            else
                UI.Toggle()
            end
        end,
        onTooltip = function(tt)
            tt:SetText("MilkMans Buffer")
            tt:AddLine("Left-click: settings", 1, 1, 1)
            tt:AddLine("Right-click: turn on/off (" .. (ns.DB.enabled and "|cff00ff00on|r" or "|cffff0000off|r") .. ")", 1, 1, 1)
            tt:AddLine("Drag: move button", 0.7, 0.7, 0.7)
        end,
    })
    if not b then return end
    b:SetShown(ns.DB.minimap and true or false)
    UI.minimapButton = b
end

function UI.Init()
    Suite:SafeCall("Buffer", CreateMinimapButton)
end
