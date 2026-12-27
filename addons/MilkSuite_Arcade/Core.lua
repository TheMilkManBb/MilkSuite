-- MilkSuite's hidden arcade: little games in their own small, movable window.
-- Core: the window, the game picker, the game loop, keys, pausing and high scores.
local ADDON, A = ...
A = A or {}
_G.MilkSuite_Arcade = A

A.FIELD = 320               -- every game draws in a 320 wide play field (320 tall unless it asks for more)
A.FIELD_H = 320
A.games, A.order = {}, {}

local DEFAULTS = { scale = 1.35, sound = true, wrap = false, volume = 0.7, music = 0.5 }
local W, H = 344, 404       -- window size at scale 1
local db, win, field, cur, state   -- state: "menu", "play", "pause", "over"

function A.Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffd100MilkArcade|r: " .. msg) end

------------------------------------------------------------------------
-- Games register themselves (Snake.lua, Rocks.lua, Pinball.lua, Bricks.lua, Murloc.lua)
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
local SOUNDS = { pick = 856, eat = 1210, boom = 3175, shoot = 3337, over = 847, start = 857, life = 888,
    -- Loot Breaker
    block = 1183, crack = 1203, coin = 120, quest = 878, murloc = 416 }
-- WoW has no volume for a single sound, only for a whole channel. The arcade uses the Dialog channel, and turns it
-- to your arcade volume while the window is open. What it was before is saved, and put back when the window closes
-- (or at the next login, should WoW have crashed in between).
local function GetSet()
    return GetCVar or C_CVar and C_CVar.GetCVar, SetCVar or C_CVar and C_CVar.SetCVar
end
local function Borrow(list)
    local get, set = GetSet()
    if not (db and get and set) then return end
    db.was = db.was or {}
    for name, value in pairs(list) do
        local ok, old = pcall(get, name)
        if ok and old ~= nil then
            if db.was[name] == nil then db.was[name] = tostring(old) end
            pcall(set, name, value)
        end
    end
end
local function GiveBack(what)
    local _, set = GetSet()
    if not (db and db.was and set) then return end
    for _, name in ipairs({ "Sound_DialogVolume", "Sound_EnableDialog", "Sound_MusicVolume", "Sound_EnableMusic" }) do
        if db.was[name] ~= nil and (not what or name:find(what)) then pcall(set, name, db.was[name]); db.was[name] = nil end
    end
end
A.GiveBack = GiveBack
function A.Loudness()
    if win and win:IsShown() then Borrow({ Sound_DialogVolume = tostring(db.settings.volume), Sound_EnableDialog = "1" }) end
end
function A.Sound(what)
    if not (db and db.settings.sound and PlaySound) then return end
    local id = SOUNDS[what]
    if id then pcall(PlaySound, id, "Dialog") end
end
-- a sound file of ours
function A.SoundFile(path)
    if not (db and db.settings.sound and PlaySoundFile) then return end
    pcall(PlaySoundFile, path, "Dialog")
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
-- music that is already part of the game, for games that ask for it; nil stops it
local song
-- one of the game's own sounds, by file number; false if this version of the game does not have it
function A.GameSound(id)
    if not (db and db.settings.sound and PlaySoundFile) then return true end
    local ok, plays = pcall(PlaySoundFile, id, "Dialog")
    return ok and plays and true or false
end
function A.Music(id)
    if not (db and db.settings.sound) or db.settings.music <= 0 then id = nil end
    if id == song then return end
    song = id
    if id then
        Borrow({ Sound_MusicVolume = tostring(db.settings.music), Sound_EnableMusic = "1" })
        if PlayMusic then PlayMusic(id) end
    else
        if StopMusic then StopMusic() end
        GiveBack("Music")
    end
end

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
local Fit
local function FieldSize(w, h)
    w, h = w or A.FIELD, h or A.FIELD
    field:SetSize(w, h)
    win:SetSize(W + w - A.FIELD, H + h - A.FIELD)
    A.FIELD_W, A.FIELD_H = w, h
    Fit()
    if win.menu then win.menu:ClearAllPoints(); win.menu:SetPoint("TOPLEFT"); win.menu:SetSize(A.FIELD, A.FIELD) end
end

local function Overlay(title, sub, hint)
    win.ovTitle:ClearAllPoints()
    win.ovTitle:SetPoint("CENTER", 0, 50)
    win.ovTitle:SetText(title or "")
    win.ovSub:SetText(sub or "")
    win.ovHint:SetText(hint or "")
    if win.panel then win.panel:Hide() end
    win.overlay:Show()
end

-- the pause menu: volume and size for every game, and whatever the game itself lets you change
local function Percent(v) return v <= 0 and "Off" or ("%d%%"):format(v * 100 + 0.5) end
local function Turn(key, up) db.settings[key] = math.floor(math.max(0, math.min(1, db.settings[key] + (up and 0.1 or -0.1))) * 10 + 0.5) / 10 end
local ROWS = {
    { "Game volume", function() return db.settings.sound and Percent(db.settings.volume) or "Sound is off" end,
        function(up)
            if up and not db.settings.sound then db.settings.sound = true; win.sound:SetChecked(true) else Turn("volume", up) end
            A.Loudness(); A.Sound("coin")
        end },
    { "Music volume", function() return Percent(db.settings.music) end, function(up) Turn("music", up) end },
    { "Window size", function() return ("%d%%"):format(db.settings.scale * 100 + 0.5) end, function(up) A.SetScale(db.settings.scale + (up and 0.1 or -0.1)) end },
}
local function Refresh()
    local list = {}
    for _, r in ipairs(ROWS) do
        if not (A.Look and r[1] == "Window size") then list[#list + 1] = r end    -- the desktop app sizes the window itself
    end
    for _, r in ipairs(cur and cur.settings or {}) do list[#list + 1] = r end
    win.panel.list = list
    for i, line in ipairs(win.panel.lines) do
        local r = list[i]
        if r then line.name:SetText(r[1]); line.value:SetText(r[2]()); line:Show() else line:Hide() end
    end
end
local function PauseMenu(why)
    if not win.panel then
        local f = CreateFrame("Frame", nil, win.overlay)
        f:SetSize(300, 160); f:SetPoint("CENTER", 0, -14)
        f:EnableMouse(true)                          -- a click beside a button must not resume the game
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.08, 0.07, 0.14, 0.95)
        f.lines = {}
        for i = 1, 6 do
            local line = CreateFrame("Frame", nil, f)
            line:SetSize(280, 24); line:SetPoint("TOP", 0, -6 - (i - 1) * 25)
            line.name = line:CreateFontString(nil, "OVERLAY", "GameFontNormal"); line.name:SetPoint("LEFT", 6, 0)
            line.value = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); line.value:SetPoint("CENTER", line, "RIGHT", -76, 0)
            for k, sign in ipairs({ "-", "+" }) do
                local b = CreateFrame("Button", nil, line, "UIPanelButtonTemplate")
                b:SetSize(24, 22); b:SetText(sign); b:SetPoint("CENTER", line, "RIGHT", k == 1 and -140 or -14, 0)
                b:SetScript("OnClick", function() f.list[i][3](k == 2); Refresh() end)
                line[k == 1 and "less" or "more"] = b
            end
            f.lines[i] = line
        end
        win.panel = f
    end
    Overlay("Paused", why or "", A.Look and "Space, Esc or Resume to carry on." or "Space or Resume to carry on. Esc closes the window.")
    win.ovTitle:ClearAllPoints(); win.ovTitle:SetPoint("CENTER", 0, 118)
    Refresh()
    win.panel:Show()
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
    if cur and cur.InCoop and cur.InCoop() then return end      -- playing with friends: pausing would stop everyone
    state = "pause"
    wipe(held)
    A.Music(nil)
    win.pause:SetText("Resume")
    PauseMenu(why)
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
function A.GameOver(score, line, title, board)
    if state ~= "play" then return end
    state = "over"
    wipe(held)
    A.Music(nil)
    local rank = AddScore(board or cur.id, score)
    A.Sound("over")
    local sub = ("Score: %d"):format(score) .. (line and ("\n" .. line) or "")
    if rank == 1 then sub = sub .. "\n|cff40ff40New best score!|r"
    elseif rank then sub = sub .. ("\n|cff40ff40#%d on your high scores|r"):format(rank) end
    Overlay(title or "Game over", sub, "Space to play again, Menu for other games.")
    win.pause:Hide()
end

------------------------------------------------------------------------
-- The window
------------------------------------------------------------------------
local function SavePlace()
    db.settings.left, db.settings.top, db.settings.at = win:GetLeft(), win:GetTop(), win:GetScale()
end

-- the size you chose, or as much of it as fits on the screen; the top-left corner stays where it is
function Fit()
    local s = db.settings.scale or 1
    local tall, high = UIParent:GetHeight(), win:GetHeight()
    if tall and high and tall > 0 and high > 0 then s = math.min(s, tall * 0.97 / high) end
    local old, left, top = win:GetScale() or 1, win:GetLeft(), win:GetTop()
    if s == old then return end
    win:SetScale(s)
    if left and top then
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / s, top * old / s)
    end
end
function A.SetScale(s)
    db.settings.scale = math.max(0.6, math.min(2.5, s))
    Fit()
    SavePlace()
end

local function Place()
    Fit()
    win:ClearAllPoints()
    if db.settings.left and db.settings.top then
        local k = (db.settings.at or 1) / (win:GetScale() or 1)
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.settings.left * k, db.settings.top * k)
    else
        win:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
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

    -- drag the bottom right corner to make everything bigger or smaller
    local grip = CreateFrame("Button", nil, win)
    grip:SetSize(18, 18); grip:SetPoint("BOTTOMRIGHT", -7, 7)
    local gt = grip:CreateTexture(nil, "OVERLAY")
    gt:SetAllPoints(); gt:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetScript("OnMouseDown", function()
        local x = GetCursorPosition()
        local left = (win:GetLeft() or 0) * win:GetEffectiveScale()
        local from, was = math.max(50, x - left), win:GetScale()
        grip:SetScript("OnUpdate", function() A.SetScale(was * (GetCursorPosition() - left) / from) end)
    end)
    grip:SetScript("OnMouseUp", function() grip:SetScript("OnUpdate", nil) end)
    grip:SetScript("OnHide", function() grip:SetScript("OnUpdate", nil) end)
    win.grip = grip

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
        b:SetSize(290, 44)
        b:SetPoint("TOP", 0, -42 - (i - 1) * 48)
        local hl = b:CreateTexture(nil, "BACKGROUND")
        hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.06)
        local hov = b:CreateTexture(nil, "HIGHLIGHT")
        hov:SetAllPoints(); hov:SetColorTexture(1, 0.82, 0, 0.15)
        local ic = b:CreateTexture(nil, "ARTWORK")
        ic:SetSize(36, 36); ic:SetPoint("LEFT", 6, 0); ic:SetTexture(g.icon)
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
    tips:SetPoint("BOTTOM", 0, 10); tips:SetWidth(290)
    tips:SetText("Drag the window to move it, its corner to resize it. While a game runs your character stays put. It pauses itself in combat.")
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
    snd:SetScript("OnClick", function(self)
        db.settings.sound = self:GetChecked() and true or false
        if win.panel and win.panel:IsShown() then Refresh() end
    end)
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
    win:SetScript("OnHide", function() A.Pause(); Release(); A.Music(nil); GiveBack() end)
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
        for i = 1, math.min(2, #t) do   -- the top 2, so every game fits
            local e = t[i]
            lines[#lines + 1] = ("   %d. %d  |cff999999%s  %s|r"):format(i, e.s, e.who or "?", e.d or "")
        end
        local more = A.games[id].board               -- a second list for a game with a score mode of its own
        local e = more and db.scores[more[1]] and db.scores[more[1]][1]
        if e then lines[#lines + 1] = ("   %s: %d  |cff999999%s  %s|r"):format(more[2], e.s, e.who or "?", e.d or "") end
    end
    win.menu:Hide()
    Overlay("High scores", table.concat(lines, "\n"), "Click to go back.")
    win.ovTitle:ClearAllPoints()
    win.ovTitle:SetPoint("TOP", 0, -10)
    win.overlay:SetScript("OnMouseDown", function()
        win.overlay:SetScript("OnMouseDown", nil)
        OverlayKeys()
        if state == "pause" then PauseMenu()
        else A.Menu() end
    end)
end

------------------------------------------------------------------------
-- Open / close, combat
------------------------------------------------------------------------
-- Fills in any missing settings. Runs at load, and again whenever the arcade
-- opens or data is restored: the core can swap in an older table after load
-- (data copied from the old separate MilkArcade, or a backup put back), and
-- a setting added later (like music) would otherwise be missing.
function A.SetUpDB()
    MilkSuite_ArcadeDB = type(MilkSuite_ArcadeDB) == "table" and MilkSuite_ArcadeDB or {}
    db = MilkSuite_ArcadeDB
    db.settings = type(db.settings) == "table" and db.settings or {}
    for k, v in pairs(DEFAULTS) do if db.settings[k] == nil then db.settings[k] = v end end
    db.scores = type(db.scores) == "table" and db.scores or {}
    if not db.settings.grown then db.settings.scale, db.settings.grown = 1.35, true end   -- drag the corner to change it
    A.db = db
    return db
end

function A.Toggle()
    A.SetUpDB()
    if not win then Build(); OverlayKeys() end
    if win:IsShown() then win:Hide() return end
    if not db.settings.grown then db.settings.scale, db.settings.grown = 1.35, true end   -- drag the corner to change it
    Place()
    win.sound:SetChecked(db.settings.sound)
    win:Show()
    A.Loudness()
    if state ~= "pause" then A.Menu() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_DEAD")
f:RegisterEvent("PLAYER_LOGOUT")
f:RegisterEvent("LOADING_SCREEN_ENABLED")
f:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        A.SetUpDB()
        GiveBack()                                   -- only does something after a crash
    elseif event == "PLAYER_LOGOUT" then
        A.Music(nil); GiveBack()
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
