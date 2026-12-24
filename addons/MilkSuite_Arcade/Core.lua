-- MilkSuite's hidden arcade: little games in their own small, movable window.
-- Core: the window, the game picker, the game loop, keys, pausing and high scores.
local ADDON, A = ...
A = A or {}
_G.MilkSuite_Arcade = A

A.FIELD = 320               -- every game draws in a 320 wide play field (320 tall unless it asks for more)
A.FIELD_H = 320
A.games, A.order = {}, {}

local DEFAULTS = { scale = 1, sound = true, wrap = false }
local W, H = 344, 404       -- window size at scale 1
local db, win, field, cur, state   -- state: "menu", "play", "pause", "over"

function A.Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffd100MilkArcade|r: " .. msg) end

------------------------------------------------------------------------
-- Games register themselves (Snake.lua, Rocks.lua)
------------------------------------------------------------------------
-- game = { id, title, blurb, icon, help, keys = { KEY = true },
--          Start(field), Stop(), Update(dt), Key(key) }
function A.Register(game)
    A.games[game.id] = game
    A.order[#A.order + 1] = game.id
end

------------------------------------------------------------------------
-- Sounds (the game's own, so nothing to ship)
------------------------------------------------------------------------
local SOUNDS = { pick = 856, eat = 1210, boom = 3175, shoot = 3337, over = 847, start = 857, life = 888 }
function A.Sound(what)
    if not (db and db.settings.sound and PlaySound) then return end
    local id = SOUNDS[what]
    if id then pcall(PlaySound, id, "SFX") end
end

------------------------------------------------------------------------
-- Drawing helpers: a pool of plain textures on the play field
------------------------------------------------------------------------
local pool, used = {}, 0
function A.BeginDraw() used = 0 end
-- a box centred on x, y (field coords, 0,0 = bottom left)
function A.Box(x, y, w, h, r, g, b, a, rot, tex)
    used = used + 1
    local t = pool[used]
    if not t then
        t = A.layer:CreateTexture(nil, "ARTWORK")
        pool[used] = t
    end
    if tex then
        t:SetTexture(tex); t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
        if tex:find("\\Icons\\") then t:SetTexCoord(0.08, 0.92, 0.08, 0.92) else t:SetTexCoord(0, 1, 0, 1) end
    else t:SetColorTexture(r or 1, g or 1, b or 1, a or 1); t:SetTexCoord(0, 1, 0, 1) end
    t:ClearAllPoints()
    t:SetPoint("CENTER", field, "BOTTOMLEFT", x, y)
    t:SetSize(w, h or w)
    if t.SetRotation then t:SetRotation(rot or 0) end
    t:Show()
    return t
end
function A.EndDraw() for i = used + 1, #pool do pool[i]:Hide() end end

------------------------------------------------------------------------
-- High scores: top 5 per game, account-wide, with who set them
------------------------------------------------------------------------
local function Me()
    local n, r = UnitName("player"), GetRealmName and GetRealmName() or ""
    return (n or "?") .. (r ~= "" and ("-" .. r) or "")
end
function A.Best(id) local t = db.scores[id]; return t and t[1] and t[1].s or 0 end
local function AddScore(id, score)
    db.scores[id] = db.scores[id] or {}
    local t = db.scores[id]
    local rank
    for i = 1, 5 do
        if not t[i] or score > t[i].s then rank = i break end
    end
    if not rank or score <= 0 then return nil end
    table.insert(t, rank, { s = score, who = Me(), d = date and date("%Y-%m-%d") or "" })
    while #t > 5 do table.remove(t) end
    return rank
end

------------------------------------------------------------------------
-- Keys: only while a game is running, and only the keys the game uses
------------------------------------------------------------------------
local held = {}
function A.Held(key) return held[key] end
local ALIASES = { W = "UP", A = "LEFT", S = "DOWN", D = "RIGHT" }
local MOVE_KEYS = { UP = true, DOWN = true, LEFT = true, RIGHT = true, Q = true, E = true, SPACE = true }

local function InCombat() return InCombatLockdown and InCombatLockdown() end
local function Release()
    wipe(held)
    if win and win:IsKeyboardEnabled() and not InCombat() then win:EnableKeyboard(false) end
end
-- the window only takes keys while it shows a game, out of combat; keys a game
-- doesn't use (and every key once you pause) go on to WoW as normal
local function Capture()
    if not win or InCombat() then return end
    win:EnableKeyboard(true)
end
local function Propagate(frame, yes)
    if frame.SetPropagateKeyboardInput and not InCombat() then frame:SetPropagateKeyboardInput(yes) end
end

------------------------------------------------------------------------
-- States
------------------------------------------------------------------------
local Show   -- forward
function A.State() return state end
function A.SetInfo(text) if win then win.info:SetText(text or "") end end

-- a game can ask for a bigger play field (pinball); the window grows with it
local function FieldSize(w, h)
    w, h = w or A.FIELD, h or A.FIELD
    field:SetSize(w, h)
    win:SetSize(W + w - A.FIELD, H + h - A.FIELD)
    A.FIELD_W, A.FIELD_H = w, h
    if win.menu then win.menu:ClearAllPoints(); win.menu:SetPoint("TOPLEFT"); win.menu:SetSize(A.FIELD, A.FIELD) end
end

local function Overlay(title, sub, hint)
    win.ovTitle:SetText(title or "")
    win.ovSub:SetText(sub or "")
    win.ovHint:SetText(hint or "")
    win.overlay:Show()
end

function A.Menu()
    if cur and cur.Stop then cur.Stop() end
    cur, state = nil, "menu"
    Release()
    FieldSize(nil, nil)
    A.BeginDraw(); A.EndDraw()
    win.overlay:Hide()
    win.menu:Show()
    win.title:SetText("MilkArcade")
    A.SetInfo("")
    for _, b in ipairs(win.menu.buttons) do
        b.best:SetText(("Best: %d"):format(A.Best(b.id)))
    end
    win.pause:Hide()
    win.back:Hide()
end

function A.Play(id)
    local g = A.games[id]
    if not g then return end
    if cur and cur.Stop then cur.Stop() end
    cur, state = g, "play"
    FieldSize(g.width, g.height)
    win.menu:Hide()
    win.overlay:Hide()
    win.title:SetText(g.title)
    win.pause:Show(); win.pause:SetText("Pause")
    win.back:Show()
    A.Sound("start")
    g.Start(field)
    Capture()
end

function A.Pause(why)
    if state ~= "play" then return end
    state = "pause"
    wipe(held)
    win.pause:SetText("Resume")
    Overlay("Paused", why or "", "Space or Resume to carry on. Esc closes the window.")
end

function A.Resume()
    if state ~= "pause" then return end
    if InCombatLockdown and InCombatLockdown() then A.Print("not during combat.") return end
    state = "play"
    win.overlay:Hide()
    win.pause:SetText("Pause")
    Capture()
end

-- called by a game when it's over
function A.GameOver(score, line)
    if state ~= "play" then return end
    state = "over"
    wipe(held)
    local rank = AddScore(cur.id, score)
    A.Sound("over")
    local sub = ("Score: %d"):format(score) .. (line and ("\n" .. line) or "")
    if rank == 1 then sub = sub .. "\n|cff40ff40New best score!|r"
    elseif rank then sub = sub .. ("\n|cff40ff40#%d on your high scores|r"):format(rank) end
    Overlay("Game over", sub, "Space to play again, Menu for other games.")
    win.pause:Hide()
end

------------------------------------------------------------------------
-- The window
------------------------------------------------------------------------
local function SavePlace()
    db.settings.left, db.settings.top = win:GetLeft(), win:GetTop()
end

local function Place()
    local s = db.settings.scale or 1
    win:SetScale(s)
    win:ClearAllPoints()
    if db.settings.left and db.settings.top then
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.settings.left, db.settings.top)
    else
        win:SetPoint("CENTER", UIParent, "CENTER", 260, 60)
    end
end

-- resize by scale, keeping the top-left corner where it is
function A.SetScale(s)
    s = math.max(0.6, math.min(1.8, s))
    local old = db.settings.scale or 1
    local left, top = win:GetLeft(), win:GetTop()
    win:SetScale(s)
    db.settings.scale = s
    if left and top then
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / s, top * old / s)
    end
    SavePlace()
end

local function Button(parent, text, w, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Build()
    win = CreateFrame("Frame", "MilkSuite_ArcadeWindow", UIParent, "BackdropTemplate")
    win:SetSize(W, H)
    win:SetFrameStrata("HIGH")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePlace() end)
    if win.SetBackdrop then
        win:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 } })
    end
    tinsert(UISpecialFrames, "MilkSuite_ArcadeWindow")

    win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.title:SetPoint("TOPLEFT", 16, -14)
    win.info = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.info:SetPoint("TOPRIGHT", -36, -15)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    -- the play field
    field = CreateFrame("Frame", nil, win)
    field:SetSize(A.FIELD, A.FIELD)
    field:SetPoint("TOPLEFT", 12, -36)
    if field.SetClipsChildren then field:SetClipsChildren(true) end
    local bg = field:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.02, 0.03, 0.06, 1)
    A.field = field
    -- moving things draw on their own layer, above any fixed art a game puts on the field
    A.layer = CreateFrame("Frame", nil, field)
    A.layer:SetAllPoints(field)
    A.layer:SetFrameLevel(field:GetFrameLevel() + 10)

    -- the picker
    local menu = CreateFrame("Frame", nil, field)
    menu:SetPoint("TOPLEFT")
    menu:SetSize(A.FIELD, A.FIELD)
    menu.buttons = {}
    local head = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    head:SetPoint("TOP", 0, -18)
    head:SetText("Pick a game")
    for i, id in ipairs(A.order) do
        local g = A.games[id]
        local b = CreateFrame("Button", nil, menu)
        b:SetSize(290, 58)
        b:SetPoint("TOP", 0, -50 - (i - 1) * 66)
        local hl = b:CreateTexture(nil, "BACKGROUND")
        hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.06)
        local hov = b:CreateTexture(nil, "HIGHLIGHT")
        hov:SetAllPoints(); hov:SetColorTexture(1, 0.82, 0, 0.15)
        local ic = b:CreateTexture(nil, "ARTWORK")
        ic:SetSize(44, 44); ic:SetPoint("LEFT", 7, 0); ic:SetTexture(g.icon)
        local t = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("TOPLEFT", ic, "TOPRIGHT", 10, -2); t:SetText(g.title)
        local d = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4); d:SetWidth(220); d:SetJustifyH("LEFT"); d:SetText(g.blurb)
        b.best = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        b.best:SetPoint("TOPRIGHT", -6, -6)
        b.id = id
        b:SetScript("OnClick", function() A.Sound("pick"); A.Play(id) end)
        menu.buttons[i] = b
    end
    local tips = menu:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tips:SetPoint("BOTTOM", 0, 14); tips:SetWidth(290)
    tips:SetText("Drag the window to move it. While a game runs your character stays put. It pauses itself in combat.")
    win.menu = menu

    -- pause / game over overlay
    local ov = CreateFrame("Frame", nil, field)
    ov:SetAllPoints()
    ov:SetFrameLevel(field:GetFrameLevel() + 20)
    local shade = ov:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(); shade:SetColorTexture(0, 0, 0, 0.65)
    win.ovTitle = ov:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    win.ovTitle:SetPoint("CENTER", 0, 50)
    win.ovSub = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    win.ovSub:SetPoint("TOP", win.ovTitle, "BOTTOM", 0, -12)
    win.ovHint = ov:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.ovHint:SetPoint("BOTTOM", 0, 24); win.ovHint:SetWidth(290)
    ov:Hide()
    win.overlay = ov

    -- bottom bar
    win.back = Button(win, "Menu", 70, function() A.Menu() end)
    win.back:SetPoint("BOTTOMLEFT", 14, 14)
    win.pause = Button(win, "Pause", 80, function()
        if state == "play" then A.Pause() elseif state == "pause" then A.Resume() end
    end)
    win.pause:SetPoint("LEFT", win.back, "RIGHT", 6, 0)
    win.scores = Button(win, "Scores", 70, function() A.ShowScores() end)
    win.scores:SetPoint("LEFT", win.pause, "RIGHT", 6, 0)
    local snd = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
    snd:SetSize(22, 22)
    snd:SetPoint("LEFT", win.scores, "RIGHT", 6, 0)
    snd.text = snd:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    snd.text:SetPoint("LEFT", snd, "RIGHT", 0, 0); snd.text:SetText("Sound")
    snd:SetScript("OnClick", function(self) db.settings.sound = self:GetChecked() and true or false end)
    win.sound = snd

    -- keys (only while a game runs; anything the game doesn't use goes on to WoW)
    win:SetScript("OnKeyDown", function(self, key)
        if InCombat() then return end
        key = ALIASES[key] or key
        if key == "ESCAPE" then
            Propagate(self, false)
            if state == "play" then A.Pause() else win:Hide() end
            return
        end
        if state ~= "play" then
            if key == "SPACE" then
                Propagate(self, false)
                if state == "pause" then A.Resume() elseif state == "over" and cur then A.Play(cur.id) end
            else
                Propagate(self, true)
            end
            return
        end
        local used = cur and cur.keys and cur.keys[key]
        -- while a game runs, movement keys (WASD, arrows, Q/E, Space) never
        -- walk your character, even ones this game doesn't use
        Propagate(self, not (used or MOVE_KEYS[key]))
        if used then
            held[key] = true
            if cur.Key then cur.Key(key) end
        end
    end)
    win:SetScript("OnKeyUp", function(_, key) held[ALIASES[key] or key] = nil end)

    -- the loop
    win:SetScript("OnUpdate", function(_, elapsed)
        if state == "play" and cur then
            local dt = math.min(elapsed, 0.05)   -- a long hitch shouldn't teleport things
            local ok, err = pcall(cur.Update, dt)
            if not ok then A.Print("game error: " .. tostring(err)); A.Menu() end
        end
    end)
    win:SetScript("OnHide", function() A.Pause(); Release() end)
    win:Hide()
end

-- Space starts / resumes from the overlay (keyboard is released there, so use a click catcher too)
local function OverlayKeys()
    local ov = win.overlay
    ov:EnableMouse(true)
    ov:SetScript("OnMouseDown", function()
        if state == "pause" then A.Resume() elseif state == "over" and cur then A.Play(cur.id) end
    end)
end

------------------------------------------------------------------------
-- High score list
------------------------------------------------------------------------
function A.ShowScores()
    if state == "play" then A.Pause() end
    local lines = {}
    for _, id in ipairs(A.order) do
        lines[#lines + 1] = "|cffffd100" .. A.games[id].title .. "|r"
        local t = db.scores[id] or {}
        if #t == 0 then lines[#lines + 1] = "   no scores yet" end
        for i, e in ipairs(t) do
            lines[#lines + 1] = ("   %d. %d  |cff999999%s  %s|r"):format(i, e.s, e.who or "?", e.d or "")
        end
    end
    win.menu:Hide()
    Overlay("High scores", table.concat(lines, "\n"), "Click to go back.")
    win.overlay:SetScript("OnMouseDown", function()
        win.overlay:SetScript("OnMouseDown", nil)
        OverlayKeys()
        if state == "pause" then Overlay("Paused", "", "Space or Resume to carry on. Esc closes the window.")
        else A.Menu() end
    end)
end

------------------------------------------------------------------------
-- Open / close, combat
------------------------------------------------------------------------
function A.Toggle()
    if not win then Build(); OverlayKeys() end
    if win:IsShown() then win:Hide() return end
    db.settings.scale = 1   -- the games are a fixed size
    Place()
    win.sound:SetChecked(db.settings.sound)
    win:Show()
    if state ~= "pause" then A.Menu() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_DEAD")
f:RegisterEvent("LOADING_SCREEN_ENABLED")
f:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        MilkSuite_ArcadeDB = type(MilkSuite_ArcadeDB) == "table" and MilkSuite_ArcadeDB or {}
        db = MilkSuite_ArcadeDB
        db.settings = db.settings or {}
        for k, v in pairs(DEFAULTS) do if db.settings[k] == nil then db.settings[k] = v end end
        db.scores = db.scores or {}
        db.settings.scale = 1   -- the games are a fixed size
        A.db = db
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- this runs just before combat lockdown: let go of the keyboard now
        A.Pause("You went into combat.")
        wipe(held)
        if win then win:EnableKeyboard(false) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if win and win:IsShown() and (state == "pause" or state == "over") then Capture() end
    else
        A.Pause()
    end
end)

-- No chat command of its own: it's MilkSuite's Easter egg. MilkSuite opens it
-- with MilkSuite_Arcade.Toggle() (see the core's UI\MainWindow.lua).
