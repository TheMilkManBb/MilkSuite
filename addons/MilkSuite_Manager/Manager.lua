-- MilkSuite - MilkMan-ager module
-- Clickable Cooldown Manager icons + a marquee outline when an ability comes off cooldown.

local ADDON_NAME = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("manager", {
    title = "MilkMan-ager",
    icon  = "Interface\\Icons\\Ability_Warrior_PunishingBlow",
})
local W = Suite.W

------------------------------------------------------------------------
-- Settings
------------------------------------------------------------------------
local DEFAULTS = {
    enabled        = true,           -- whole module on/off
    clickable      = true,           -- put clickable cast buttons over the icons
    marquee        = true,           -- play the "ready" marquee
    duration       = 1.0,            -- how long the marquee plays (seconds)
    minCooldown    = 2.0,            -- ignore cooldowns shorter than this (filters the GCD)
    color          = { 1, 0.82, 0 }, -- marquee color (gold)
}

local db

-- The Cooldown Manager viewers that hold castable spells.
-- (The buff viewers show auras, so they are left alone.)
local VIEWERS = { "EssentialCooldownViewer", "UtilityCooldownViewer" }

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------
local function Print(msg)
    print("|cffffd100MilkMan-ager:|r " .. tostring(msg))
end

local function SafeCall(obj, method)
    if obj and obj[method] then
        local ok, result = pcall(obj[method], obj)
        if ok then return result end
    end
end

-- The game can hand out "secret" values (in combat and other restricted
-- times). They can't be compared or used as keys, so check before using one.
local issecret = issecretvalue or function() return false end
local function Usable(v) return v ~= nil and not issecret(v) end

-- Our own notes about the game's frames. Writing them onto the game's frames
-- would "taint" those frames (Edit Mode looks after both the Cooldown Manager and
-- the action bars), and the game then blocks action bar updates in combat.
local notes = setmetatable({}, { __mode = "k" })
local function Note(frame)
    local t = notes[frame]
    if not t then t = {}; notes[frame] = t end
    return t
end

-- Spell ID shown by a Cooldown Manager item

local function GetItemSpellID(item)
    local id = SafeCall(item, "GetSpellID")
    if id ~= nil then return id end

    local cdID = SafeCall(item, "GetCooldownID") or item.cooldownID
    if cdID and C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCooldownInfo then
        local ok, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, cdID)
        if ok and Usable(info) then
            local o, s = info.overrideSpellID, info.spellID
            if o ~= nil and (issecret(o) or o ~= 0) then return o end
            return s
        end
    end
end

-- Returns nil for a missing or secret ID or name.
local function GetSpellNameSafe(spellID)
    if not Usable(spellID) then return end
    local ok, name
    if C_Spell and C_Spell.GetSpellName then
        ok, name = pcall(C_Spell.GetSpellName, spellID)
    elseif GetSpellInfo then
        ok, name = pcall(GetSpellInfo, spellID)
    end
    if ok and Usable(name) and name ~= "" then return name end
end

-- Every cooldown item inside a viewer
local function GetViewerItems(viewer)
    local items = {}
    if viewer.GetItemFrames then
        local ok, frames = pcall(viewer.GetItemFrames, viewer)
        if ok and type(frames) == "table" then
            for _, f in pairs(frames) do items[#items + 1] = f end
            if #items > 0 then return items end
        end
    end
    local function scan(parent, depth)
        for _, child in ipairs({ parent:GetChildren() }) do
            if child.Cooldown and (child.GetSpellID or child.GetCooldownID or child.cooldownID) then
                items[#items + 1] = child
            elseif depth < 2 then
                scan(child, depth + 1)
            end
        end
    end
    scan(viewer, 0)
    return items
end

------------------------------------------------------------------------
-- Marquee outline (marching dashes drawn with plain color textures)
------------------------------------------------------------------------
local DASHES    = 8     -- dashes around the border
local DASH_LEN  = 7     -- dash length in pixels
local THICK     = 2     -- line thickness
local SPEED     = 60    -- pixels per second
local PAD       = 2     -- how far outside the icon the outline sits

local function PlaceDash(tex, f, s, w, h, L, t)
    local x1, y1, x2, y2
    if s < w then                                   -- top edge, left -> right
        x1, y1, x2, y2 = s, 0, math.min(s + L, w), t
    elseif s < w + h then                           -- right edge, top -> bottom
        local a = s - w
        x1, y1, x2, y2 = w - t, a, w, math.min(a + L, h)
    elseif s < 2 * w + h then                       -- bottom edge, right -> left
        local a = s - w - h
        x1, y1, x2, y2 = math.max(w - a - L, 0), h - t, w - a, h
    else                                            -- left edge, bottom -> top
        local a = s - 2 * w - h
        x1, y1, x2, y2 = 0, math.max(h - a - L, 0), t, h - a
    end
    local dw, dh = x2 - x1, y2 - y1
    if dw < 0.5 or dh < 0.5 then tex:Hide() return end
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", f, "TOPLEFT", x1, -y1)
    tex:SetSize(dw, dh)
    tex:Show()
end

local function Marquee_OnUpdate(f, elapsed)
    if not f.item:IsVisible() then f:Hide() return end
    f.elapsed = f.elapsed + elapsed
    local total = db.duration
    if f.elapsed >= total then
        f:Hide()
        return
    end

    local w, h = f:GetWidth(), f:GetHeight()
    if w <= 0 or h <= 0 then return end

    local perimeter = 2 * (w + h)
    local spacing   = perimeter / DASHES
    local offset    = (f.elapsed * SPEED) % spacing

    for i = 1, DASHES do
        local s = (offset + (i - 1) * spacing) % perimeter
        PlaceDash(f.dashes[i], f, s, w, h, DASH_LEN, THICK)
    end

    -- fade out over the last 25%
    local fadeStart = total * 0.75
    if f.elapsed > fadeStart then
        f:SetAlpha(1 - (f.elapsed - fadeStart) / (total - fadeStart))
    else
        f:SetAlpha(1)
    end
end

local marqueeLayer = CreateFrame("Frame", "MilkSuite_ManagerMarquees", UIParent)
marqueeLayer:SetAllPoints(UIParent)
marqueeLayer:SetFrameStrata("MEDIUM")
marqueeLayer:SetFrameLevel(50)

local function GetMarquee(item)
    if Note(item).marquee then return Note(item).marquee end

    -- our own frame (not a child of the game's icon), laid over the icon
    local f = CreateFrame("Frame", nil, marqueeLayer)
    f:SetPoint("TOPLEFT", item, "TOPLEFT", -PAD, PAD)
    f:SetPoint("BOTTOMRIGHT", item, "BOTTOMRIGHT", PAD, -PAD)
    f.item = item
    f:Hide()

    -- faint solid glow underneath the dashes
    f.glow = f:CreateTexture(nil, "BACKGROUND")
    f.glow:SetPoint("TOPLEFT", -1, 1)
    f.glow:SetPoint("BOTTOMRIGHT", 1, -1)

    f.dashes = {}
    for i = 1, DASHES do
        local t = f:CreateTexture(nil, "OVERLAY")
        f.dashes[i] = t
    end

    f:SetScript("OnUpdate", Marquee_OnUpdate)
    Note(item).marquee = f
    return f
end

local function PlayMarquee(item, force)
    if not item:IsVisible() then return end
    if not force and (not db.enabled or not db.marquee) then return end
    local f = GetMarquee(item)
    local r, g, b = unpack(db.color)
    for _, t in ipairs(f.dashes) do t:SetColorTexture(r, g, b, 1) end
    f.glow:SetColorTexture(r, g, b, 0.15)
    f.elapsed = 0
    f:SetAlpha(1)
    f:Show()
end

------------------------------------------------------------------------
-- Cooldown tracking
-- We never read cooldown numbers (they can be restricted in combat).
-- The Cooldown widget shows itself while a cooldown runs and hides /
-- fires OnCooldownDone when it ends, so we time that instead.
------------------------------------------------------------------------
local function CooldownStarted(cd)
    if not Note(cd).active then
        Note(cd).active = true
        Note(cd).start = GetTime()
    end
end

local function CooldownEnded(cd)
    if not Note(cd).active then return end
    Note(cd).active = false
    local item = Note(cd).item
    if not item or not item:IsVisible() then return end -- whole icon was hidden, not a real "ready"
    if GetTime() - (Note(cd).start or 0) >= db.minCooldown then
        PlayMarquee(item)
    end
end

local function HookItem(item)
    if Note(item).hooked or not item.Cooldown then return end
    Note(item).hooked = true

    local cd = item.Cooldown
    Note(cd).item = item

    cd:HookScript("OnShow", CooldownStarted)
    cd:HookScript("OnHide", function(self)
        -- defer one frame so the parent's visibility is settled
        C_Timer.After(0, function() CooldownEnded(self) end)
    end)
    cd:HookScript("OnCooldownDone", CooldownEnded)

    if cd:IsShown() then CooldownStarted(cd) end
end

------------------------------------------------------------------------
-- Clickable secure buttons
-- Secure buttons can only be created, moved, shown or hidden OUT of combat.
-- They sit on UIParent at the icon's screen position (anchoring them to the
-- Blizzard icons would taint the Cooldown Manager).
------------------------------------------------------------------------
local buttons = {}   -- [item] = button
local pending = false
local container = CreateFrame("Frame", "MilkSuite_ManagerContainer", UIParent)
container:SetAllPoints(UIParent)

local function Button_OnEnter(self)
    if Usable(self.spellID) then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(self.spellID)
        GameTooltip:Show()
    end
end

local function GetButton(item)
    local btn = buttons[item]
    if btn then return btn end

    btn = CreateFrame("Button", nil, container, "SecureActionButtonTemplate")
    btn:RegisterForClicks("AnyUp", "AnyDown")
    btn:SetAttribute("type", "spell")
    btn:SetFrameStrata("HIGH")
    btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    btn:SetScript("OnEnter", Button_OnEnter)
    btn:SetScript("OnLeave", GameTooltip_Hide)
    btn:Hide()

    buttons[item] = btn
    return btn
end

local function PlaceButton(btn, item)
    local left, bottom, width, height = item:GetRect()
    if not Usable(left) or not Usable(bottom) or not Usable(width) or not Usable(height) then return "secret" end
    if width == 0 then return false end
    local s = item:GetEffectiveScale() / UIParent:GetEffectiveScale()
    btn:ClearAllPoints()
    btn:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * s, bottom * s)
    btn:SetSize(width * s, height * s)
    return true
end

local function Sync()
    if InCombatLockdown() then
        pending = true
        return
    end
    pending = false

    local used = {}
    for _, name in ipairs(VIEWERS) do
        local viewer = _G[name]
        if viewer then
            for _, item in ipairs(GetViewerItems(viewer)) do
                HookItem(item)

                local spellID   = GetItemSpellID(item)
                local secret    = spellID ~= nil and issecret(spellID)
                local spellName = GetSpellNameSafe(spellID)
                if spellName then
                    Note(item).spellName, Note(item).spellID = spellName, spellID
                elseif secret then
                    -- hidden from addons right now: keep the last spell we saw on this icon
                    spellName, spellID = Note(item).spellName, Note(item).spellID
                end

                if db.enabled and db.clickable and spellName and item:IsVisible() then
                    local btn = GetButton(item)
                    local cur = btn:GetAttribute("spell")
                    if not Usable(cur) or cur ~= spellName then
                        btn:SetAttribute("spell", spellName)
                    end
                    btn.spellID = spellID
                    local placed = PlaceButton(btn, item)
                    if placed == true then
                        btn:Show()
                        used[btn] = true
                    elseif placed == "secret" and btn:IsShown() then
                        used[btn] = true   -- can't read the position now: leave it where it was
                    end
                end
            end
        end
    end

    for _, btn in pairs(buttons) do
        if not used[btn] then btn:Hide() end
    end
end

local function QueueSync()
    C_Timer.After(0.1, Sync)
end

-- Hook viewer layout functions so we follow Edit Mode moves / icon changes
local function HookViewers()
    for _, name in ipairs(VIEWERS) do
        local viewer = _G[name]
        if viewer and not Note(viewer).hooked then
            Note(viewer).hooked = true
            for _, fn in ipairs({ "RefreshLayout", "Layout", "RefreshData", "UpdateLayout" }) do
                if type(viewer[fn]) == "function" then
                    hooksecurefunc(viewer, fn, QueueSync)
                end
            end
            viewer:HookScript("OnShow", QueueSync)
            viewer:HookScript("OnHide", QueueSync)
        end
    end
end

------------------------------------------------------------------------
-- MilkSuite hooks
------------------------------------------------------------------------
function ns.FillDefaults()
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then
            db[k] = (type(v) == "table") and { unpack(v) } or v
        end
    end
end

function ns.AfterImport()
    ns.FillDefaults()
    if not InCombatLockdown() then Sync() end
end

function ns.IsEnabled() return db and db.enabled end
function ns.SetEnabled(v)
    if not db then return end
    db.enabled = v and true or false
    if InCombatLockdown() then pending = true else Sync() end
end

function ns.ResetSettings()
    for k in pairs(db) do db[k] = nil end
    ns.FillDefaults()
    if InCombatLockdown() then pending = true else Sync() end
end

-- Plays the marquee on every icon. Returns how many icons were found.
function ns.TestMarquee()
    local n = 0
    for _, name in ipairs(VIEWERS) do
        local viewer = _G[name]
        if viewer then
            for _, item in ipairs(GetViewerItems(viewer)) do
                PlayMarquee(item, true); n = n + 1
            end
        end
    end
    return n
end

function ns.CountIcons()
    local icons, shown = 0, 0
    for _, name in ipairs(VIEWERS) do
        local viewer = _G[name]
        if viewer then icons = icons + #GetViewerItems(viewer) end
    end
    for _, btn in pairs(buttons) do if btn:IsShown() then shown = shown + 1 end end
    return icons, shown
end

function ns.GetStatusLines()
    local icons, shown = ns.CountIcons()
    local found = {}
    for _, name in ipairs(VIEWERS) do found[#found + 1] = name .. (_G[name] and " yes" or " no") end
    return {
        ("Cooldown Manager icons: %d   Clickable buttons showing: %d   Waiting for combat to end: %s"):format(
            icons, shown, pending and "yes" or "no"),
        "Viewers found: " .. table.concat(found, ", "),
    }
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then return end
        MilkSuite_ManagerDB = MilkSuite_ManagerDB or {}
        db = MilkSuite_ManagerDB
        ns.FillDefaults()
        events:UnregisterEvent("ADDON_LOADED")
        Suite:Log("Manager", "loaded")

        -- light out-of-combat watcher to keep buttons lined up with the icons
        C_Timer.NewTicker(0.5, function()
            if not InCombatLockdown() then Sync() end
        end)
        return
    end

    if not db then return end

    if event == "PLAYER_REGEN_DISABLED" then
        -- last chance to update secure buttons before combat lockdown
        Sync()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then Sync() else QueueSync() end
    else
        HookViewers()
        QueueSync()
    end
end)

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------
SLASH_MILKSUITE_MMGR1 = "/milkman"
SLASH_MILKSUITE_MMGR2 = "/mmgr"

SlashCmdList.MILKSUITE_MMGR = function(msg)
    if not db then return end
    local cmd, arg = strsplit(" ", strtrim(msg or ""):lower(), 2)

    if cmd == "" or cmd == nil or cmd == "config" or cmd == "options" then
        Suite:Toggle("manager")
    elseif cmd == "on" or cmd == "off" then
        ns.SetEnabled(cmd == "on")
        Print("MilkMan-ager " .. (db.enabled and "ON" or "OFF"))
    elseif cmd == "click" then
        db.clickable = (arg == "on") or (arg ~= "off" and not db.clickable)
        Print("Clickable icons " .. (db.clickable and "ON" or "OFF") ..
              (InCombatLockdown() and " (applies after combat)" or ""))
        Sync()
    elseif cmd == "marquee" then
        db.marquee = (arg == "on") or (arg ~= "off" and not db.marquee)
        Print("Ready marquee " .. (db.marquee and "ON" or "OFF"))
    elseif cmd == "duration" and tonumber(arg) then
        db.duration = math.max(0.2, math.min(5, tonumber(arg)))
        Print("Marquee duration set to " .. db.duration .. "s")
    elseif cmd == "color" and arg then
        local r, g, b = strsplit(" ", arg)
        r, g, b = tonumber(r), tonumber(g), tonumber(b)
        if r and g and b then
            db.color = { r, g, b }
            Print(("Marquee color set to %.2f %.2f %.2f"):format(r, g, b))
        else
            Print("Usage: /milkman color <r> <g> <b>   (0-1 each, e.g. /milkman color 1 0.82 0)")
        end
    elseif cmd == "test" then
        local n = ns.TestMarquee()
        Print(n > 0 and ("Playing marquee on " .. n .. " icons.")
              or "No Cooldown Manager icons found. Enable it in Options > Gameplay Enhancements > Cooldown Manager.")
    elseif cmd == "reset" then
        ns.ResetSettings()
        Print("Settings reset.")
    else
        Print("Commands:")
        print("  /milkman                 - open the settings (MilkSuite window)")
        print("  /milkman on|off          - turn MilkMan-ager on or off")
        print("  /milkman click [on|off]  - toggle clickable Cooldown Manager icons")
        print("  /milkman marquee [on|off] - toggle the ready marquee")
        print("  /milkman duration <sec>  - marquee length (default 1)")
        print("  /milkman color <r> <g> <b> - marquee color, 0-1 each")
        print("  /milkman test            - preview the marquee")
        print("  /milkman reset           - reset settings")
    end
    Suite:RefreshWindow()
end

------------------------------------------------------------------------
-- Settings page
------------------------------------------------------------------------
local COLORS = {
    { "Gold",   1,    0.82, 0    },
    { "White",  1,    1,    1    },
    { "Green",  0.25, 1,    0.35 },
    { "Blue",   0.3,  0.7,  1    },
    { "Red",    1,    0.25, 0.25 },
    { "Purple", 0.75, 0.4,  1    },
}

local function SetColor(r, g, b)
    db.color = { r, g, b }
    Suite:RefreshWindow()
end

-- Opens the game's color picker (its API differs between game versions).
local function OpenColorPicker()
    local r, g, b = unpack(db.color)
    local function fromPicker()
        local nr, ng, nb = ColorPickerFrame:GetColorRGB()
        SetColor(nr, ng, nb)
    end
    local function cancel(prev)
        if type(prev) == "table" then
            SetColor(prev.r or prev[1] or r, prev.g or prev[2] or g, prev.b or prev[3] or b)
        else
            SetColor(r, g, b)
        end
    end
    if ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({
            r = r, g = g, b = b, hasOpacity = false,
            swatchFunc = fromPicker, cancelFunc = cancel,
        })
    elseif ColorPickerFrame then
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.previousValues = { r = r, g = g, b = b }
        ColorPickerFrame.func = fromPicker
        ColorPickerFrame.cancelFunc = cancel
        ColorPickerFrame:SetColorRGB(r, g, b)
        ColorPickerFrame:Hide()
        ColorPickerFrame:Show()
    end
end

function ns.BuildPage(page)
    local L, R, CW = 0, 320, 290

    W.Header(page, "Clickable icons", L, 0, CW)
    W.Check(page, "Make Cooldown Manager icons clickable",
        "Put an invisible cast button on every icon in the Essential and Utility rows. Changes apply after combat.",
        function() return db.clickable end,
        function(v) db.clickable = v; if InCombatLockdown() then pending = true else Sync() end end, L, -18)
    local note = W.Label(page,
        "|cff999999Every icon stays clickable, not only the ready ones: addons can't show, hide or move " ..
        "cast buttons during combat. If the icons move mid-fight, the buttons catch up after combat.|r",
        "GameFontHighlightSmall", CW)
    note:SetPoint("TOPLEFT", L + 4, -48)

    W.Header(page, "Ready marquee", R, 0, CW)
    W.Check(page, "Play a marquee when a cooldown is ready",
        "A moving outline around the icon when an ability comes off cooldown.",
        function() return db.marquee end, function(v) db.marquee = v end, R, -18)
    W.Slider(page, function(v) return ("Marquee length: %.1f s"):format(v) end,
        "How long the marquee plays.", 0.2, 5, 0.1, 250,
        function() return db.duration end, function(v) db.duration = v end, R + 10, -66)
    W.Slider(page, function(v) return ("Ignore cooldowns under %.1f s"):format(v) end,
        "Cooldowns shorter than this (like the global cooldown) don't get a marquee.", 0.5, 10, 0.5, 250,
        function() return db.minCooldown end, function(v) db.minCooldown = v end, R + 10, -116)

    -- color
    local colorLabel = W.Label(page, "Color:", "GameFontHighlight")
    colorLabel:SetPoint("TOPLEFT", R, -158)
    local swatch = CreateFrame("Button", nil, page)
    swatch:SetSize(22, 22)
    swatch:SetPoint("LEFT", colorLabel, "RIGHT", 8, 0)
    local edge = swatch:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints()
    W.SetColor(edge, 0, 0, 0, 1)
    local fill = swatch:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    swatch:SetScript("OnClick", function() Suite:SafeCall("Manager", OpenColorPicker) end)
    W.Tooltip(swatch, "Marquee color", "Click to pick any color.")
    W.Register(page, function() W.SetColor(fill, db.color[1], db.color[2], db.color[3], 1) end)
    for i, c in ipairs(COLORS) do
        local b = W.Button(page, c[1], 60, 20, function() SetColor(c[2], c[3], c[4]) end)
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        b:SetPoint("TOPLEFT", R + col * 64, -186 - row * 24)
    end

    -- status
    W.Header(page, "Status", L, -248, 610)
    local status = W.LiveText(page, "GameFontHighlightSmall", 600, function()
        local icons, shown = ns.CountIcons()
        if icons == 0 then
            return "|cffff8040No Cooldown Manager icons found.|r Turn it on in Options > Gameplay Enhancements > Cooldown Manager."
        end
        return ("Icons found: |cffffffff%d|r   Clickable buttons showing: |cffffffff%d|r%s"):format(
            icons, shown, pending and "   |cffffd100(updates after combat)|r" or "")
    end)
    status:SetPoint("TOPLEFT", L + 4, -268)
    page.liveRefresh = true

    local test = W.Button(page, "Test marquee", 110, 22, function()
        local n = ns.TestMarquee()
        if n == 0 then Print("No Cooldown Manager icons found. Enable it in Options > Gameplay Enhancements > Cooldown Manager.") end
    end)
    test:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", L, 0)
    W.Tooltip(test, "Test marquee", "Play the marquee on every icon now.")
    local reset = W.Button(page, "Defaults", 90, 22, function() ns.ResetSettings(); Suite:RefreshWindow() end)
    reset:SetPoint("LEFT", test, "RIGHT", 6, 0)
end
