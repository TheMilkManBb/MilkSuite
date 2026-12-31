-- MilkTable: the small button, the window (games, lobby, board), the invite
-- pop-up and /table.
local _, MT = ...
local U = {}
MT.UI = U

local W, H = 780, 600
local win, panels, widgets, tiles = nil, {}, {}, {}
local view
local prevStatus, prevTurnSeq

U.SEAT_COLOURS = MT.Kit.SEAT
local K = MT.Kit
-- the picture on each game's tile
local TILE_ART = { four = { "disc", 0.9, 0.22, 0.2 }, ttt = { "x", 0.25, 0.55, 1 }, dice = { "die" }, cards = { "cardback" }, rps = { "scissors" } }

-- little helpers -------------------------------------------------------------
function U.Btn(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h or 22)
    b:SetText(text)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end
function U.Text(parent, font, text, w)
    local f = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    if w then f:SetWidth(w) end
    f:SetJustifyH("LEFT")
    f:SetText(text or "")
    return f
end
function U.Box(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(r, g, b, a or 1)
    return t
end
function U.Name(n) return MT.Short(n) end
function U.SeatName(t, i)
    local n = t.seats[i]
    if not n then return "?" end
    if MT.IsMe(n) then return "You" end
    if t.ai[i] and not MT.IsComputer(n) then return MT.Short(n) .. " (computer)" end
    return MT.Short(n)
end

-- "Computer level: Easy Normal Hard"
local pickers = {}
function U.LevelPicker(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(360, 26)
    local l = U.Text(f, "GameFontNormal", "Computer level:")
    l:SetPoint("LEFT", 0, 0)
    f.buttons = {}
    for i, lv in ipairs(MT.LEVELS) do
        local b = U.Btn(f, MT.LEVEL_NAMES[lv], 74, 22, function() MT.SetLevel(lv) end)
        b:SetPoint("LEFT", 112 + (i - 1) * 78, 0)
        b.mark = K.Tex(b, "OVERLAY", "glow")
        b.mark:SetPoint("TOPLEFT", -6, 6); b.mark:SetPoint("BOTTOMRIGHT", 6, -6)
        local c = K.LEVEL_COLOUR[lv]
        b.mark:SetVertexColor(c[1], c[2], c[3], 0.55)
        b.level = lv
        f.buttons[lv] = b
    end
    f.text = U.Text(f, "GameFontHighlight", "")
    f.text:SetPoint("LEFT", 112, 0)
    pickers[#pickers + 1] = f
    return f
end
local function RefreshPicker(f, level, canChange)
    for lv, b in pairs(f.buttons) do
        b:SetShown(canChange)
        b.mark:SetShown(canChange and lv == level)
    end
    f.text:SetText(canChange and "" or (MT.LEVEL_NAMES[level] or level))
end

-- the window ---------------------------------------------------------------
local function Panel()
    local p = CreateFrame("Frame", nil, win)
    p:SetPoint("TOPLEFT", 12, -36)
    p:SetPoint("BOTTOMRIGHT", -12, 12)
    p:Hide()
    return p
end

local function BuildHome()
    local p = Panel()
    panels.home = p
    local hint = U.Text(p, "GameFontNormal", "Pick a game: play the computer, or open a table and invite friends (they need MilkTable too).", W - 30)
    hint:SetPoint("TOPLEFT", 4, -2)
    for i, key in ipairs(MT.GameOrder) do
        local G = MT.Games[key]
        local tile = CreateFrame("Button", nil, p)
        tile:SetSize(W - 28, 72)
        tile:SetPoint("TOPLEFT", 2, -24 - (i - 1) * 78)
        local bg = K.Panel(tile, 10, 10, 0.16, 0.16, 0.2, 0.95)
        bg:SetAllPoints()
        local hl = U.Box(tile, "HIGHLIGHT", 1, 0.9, 0.6, 0.07)
        hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        local art = TILE_ART[key] or { "disc" }
        tile.icon = K.Tex(tile, "ARTWORK", art[1], 54, art[1] == "cardback" and 64 or 54)
        if art[2] then tile.icon:SetVertexColor(art[2], art[3], art[4]) end
        tile.icon:SetPoint("LEFT", 12, 0)
        tile.title = U.Text(tile, "GameFontNormalLarge", G.name)
        tile.title:SetPoint("TOPLEFT", 78, -10)
        local players = G.minP == G.maxP and (G.minP .. " players") or (G.minP .. "-" .. G.maxP .. " players")
        tile.players = U.Text(tile, "GameFontDisableSmall", players)
        tile.players:SetPoint("LEFT", tile.title, "RIGHT", 10, 0)
        tile.about = U.Text(tile, "GameFontHighlightSmall", G.about, W - 270)
        tile.about:SetPoint("TOPLEFT", 78, -32)
        tile.stats = U.Text(tile, "GameFontDisableSmall", "")
        tile.stats:SetPoint("LEFT", tile.players, "RIGHT", 14, 0)
        tile.key = key
        tile:SetScript("OnClick", function() MT.Host(key) end)
        tile.computer = U.Btn(tile, "Play the computer", 140, 24, function() MT.QuickPlay(key) end)
        tile.computer:SetPoint("TOPRIGHT", -12, -12)
        tile.friends = U.Btn(tile, "Play friends", 140, 24, function() MT.Host(key) end)
        tile.friends:SetPoint("TOPRIGHT", tile.computer, "BOTTOMRIGHT", 0, -4)
        tiles[i] = tile
    end
    widgets.homeLevel = U.LevelPicker(p)
    widgets.homeLevel:SetPoint("BOTTOMLEFT", 2, 2)
    local testing = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
    testing:SetSize(22, 22)
    testing:SetPoint("BOTTOMLEFT", 380, 2)
    testing:SetScript("OnClick", function(self) MT.db.aiTesting = self:GetChecked() and true or false; U.Refresh() end)
    local tl = U.Text(p, "GameFontHighlightSmall", "If a friend leaves mid-game, a computer takes their seat")
    tl:SetPoint("LEFT", testing, "RIGHT", 2, 0)
    widgets.testing = testing
end

local seatRows = {}
local function BuildLobby()
    local p = Panel()
    panels.lobby = p
    widgets.lobbyTitle = U.Text(p, "GameFontNormalLarge", "")
    widgets.lobbyTitle:SetPoint("TOPLEFT", 4, -2)
    widgets.lobbyHint = U.Text(p, "GameFontHighlightSmall", "", W - 40)
    widgets.lobbyHint:SetPoint("TOPLEFT", 4, -26)
    local seatsLabel = U.Text(p, "GameFontNormal", "Seats")
    seatsLabel:SetPoint("TOPLEFT", 4, -56)
    for i = 1, 4 do
        local r = CreateFrame("Frame", nil, p)
        r:SetSize(330, 50)
        r:SetPoint("TOPLEFT", 4, -78 - (i - 1) * 56)
        r.plate = K.Plate(r, 290)
        r.plate:SetPoint("LEFT", 0, 0)
        r.name = U.Text(r, "GameFontHighlight", "")   -- the seat as words (tests read it)
        r.name:SetAlpha(0)
        r.name:SetPoint("LEFT", 60, 0)
        r.remove = U.Btn(r, "X", 26, 22, function() MT.RemoveSeat(i) end)
        r.remove:SetPoint("RIGHT", 0, 0)
        seatRows[i] = r
    end
    -- invites (host)
    local inv = U.Text(p, "GameFontNormal", "Invite")
    inv:SetPoint("TOPLEFT", 380, -56)
    widgets.inviteLabel = inv
    local box = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    box:SetSize(150, 20)
    box:SetPoint("TOPLEFT", 386, -78)
    box:SetAutoFocus(false)
    local function Send()
        local name = box:GetText() or ""
        if name:match("%S") and MT.Invite(name) then box:SetText("") end
        box:ClearFocus()
    end
    box:SetScript("OnEnterPressed", Send)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    widgets.inviteBox = box
    widgets.invite = U.Btn(p, "Invite", 70, 22, Send)
    widgets.invite:SetPoint("LEFT", box, "RIGHT", 6, 0)
    widgets.inviteGroup = U.Btn(p, "Invite my group", 150, 22, function() MT.InviteParty() end)
    widgets.inviteGroup:SetPoint("TOPLEFT", 380, -106)
    widgets.addComputer = U.Btn(p, "+ Computer", 150, 22, function() MT.AddComputer() end)
    widgets.addComputer:SetPoint("TOPLEFT", 380, -134)
    widgets.lobbyLevel = U.LevelPicker(p)
    widgets.lobbyLevel:SetPoint("TOPLEFT", 380, -170)
    widgets.start = U.Btn(p, "Start", 120, 26, function() MT.Start() end)
    widgets.start:SetPoint("BOTTOMRIGHT", 0, 0)
    widgets.lobbyLeave = U.Btn(p, "Leave", 90, 26, function() MT.Leave() end)
    widgets.lobbyLeave:SetPoint("BOTTOMLEFT", 0, 0)
end

local function BuildJoining()
    local p = Panel()
    panels.joining = p
    widgets.joiningText = U.Text(p, "GameFontNormalLarge", "", W - 40)
    widgets.joiningText:SetPoint("TOPLEFT", 4, -2)
    local leave = U.Btn(p, "Leave", 90, 26, function() MT.Leave() end)
    leave:SetPoint("BOTTOMLEFT", 0, 0)
end

local boards = {}
local function BuildGame()
    local p = Panel()
    panels.game = p
    widgets.status = U.Text(p, "GameFontNormalLarge", "", W - 60)
    widgets.status:SetPoint("TOPLEFT", 4, -2)
    widgets.leave = U.Btn(p, "Leave", 90, 24, function() MT.Leave() end)
    widgets.leave:SetPoint("BOTTOMLEFT", 0, 0)
    widgets.rematch = U.Btn(p, "Rematch", 100, 24, function() MT.Rematch() end)
    widgets.rematch:SetPoint("BOTTOMRIGHT", 0, 0)
    widgets.result = U.Text(p, "GameFontNormal", "", 300)
    widgets.result:SetPoint("BOTTOM", 0, 6)
    widgets.result:SetJustifyH("CENTER")
    widgets.plates = {}
    for i = 1, 4 do
        local pl = K.Plate(p, 180)
        pl:SetPoint("TOPLEFT", (i - 1) * 189, -24)
        widgets.plates[i] = pl
    end
    widgets.boardArea = CreateFrame("Frame", nil, p)
    widgets.boardArea:SetPoint("BOTTOMRIGHT", 0, 30)
end
local function PlaceBoard(ownPlates)
    widgets.boardArea:SetPoint("TOPLEFT", 0, ownPlates and -24 or -76)
end

local function BuildWindow()
    win = CreateFrame("Frame", "MilkTableWindow", UIParent, "BackdropTemplate")
    win:SetSize(W, H)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        MT.db.winPos = { point, x, y }
    end)
    if win.SetBackdrop then
        win:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", tile = true, tileSize = 16, edgeSize = 26,
            insets = { left = 6, right = 6, top = 6, bottom = 6 } })
        win:SetBackdropColor(0.06, 0.06, 0.08, 0.97)
    end
    local pos = MT.db.winPos
    if type(pos) == "table" and pos[1] then win:ClearAllPoints(); win:SetPoint(pos[1], UIParent, pos[1], pos[2] or 0, pos[3] or 0) end
    tinsert(UISpecialFrames, "MilkTableWindow")
    local logo = win:CreateTexture(nil, "ARTWORK")
    logo:SetTexture("Interface\\Icons\\INV_Misc_Dice_02")
    logo:SetSize(20, 20)
    logo:SetPoint("TOPLEFT", 14, -10)
    local title = U.Text(win, "GameFontNormalLarge", "MilkTable")
    title:SetPoint("LEFT", logo, "RIGHT", 6, 0)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    win:Hide()
    BuildHome(); BuildLobby(); BuildJoining(); BuildGame()
end

-- showing the right thing ---------------------------------------------------
local RefreshInner
local function Show(name)
    view = name
    for k, p in pairs(panels) do p:SetShown(k == name) end
end

local function StatsLine(key)
    local st = MT.db.stats[key]
    if not st or (st.w + st.l + st.d) == 0 then return "Not played yet" end
    return ("%s: %d won, %d lost%s"):format(MT.Games[key].name, st.w, st.l, st.d > 0 and (", " .. st.d .. " drawn") or "")
end

local function RefreshHome()
    for _, tile in ipairs(tiles) do tile.stats:SetText(StatsLine(tile.key)) end
    widgets.testing:SetChecked(MT.db.aiTesting and true or false)
    RefreshPicker(widgets.homeLevel, MT.db.level or "normal", true)
end

local function RefreshLobby(t)
    local G = MT.Games[t.game]
    local host = MT.IsHost()
    widgets.lobbyTitle:SetText(G.name)
    if host then
        local need = G.minP - #t.seats
        widgets.lobbyHint:SetText(need > 0 and ("Invite %d more to start."):format(need)
            or ("Ready. Up to %d players; press Start when everyone's in."):format(G.maxP))
    else
        widgets.lobbyHint:SetText("Waiting for " .. U.Name(t.host) .. " to start.")
    end
    for i, r in ipairs(seatRows) do
        local n = t.seats[i]
        r:SetShown(n ~= nil and i <= G.maxP)
        if n then
            r.name:SetText(U.SeatName(t, i) .. (n == t.host and "  (host)" or ""))
            r.remove:SetShown(host and i > 1)
            -- the plate (portrait, class, level) is drawn on its own: if it fails, the rest still updates
            U.Safely("seat " .. i, function()
                K.SetPlate(r.plate, t, i)
                if n == t.host then r.plate.sub:SetText((r.plate.subText or "") .. "  |cffffd100(host)|r") end
            end)
        end
    end
    local anyComputer = false
    for i in pairs(t.ai) do if t.seats[i] then anyComputer = true end end
    widgets.lobbyLevel:SetShown(host or anyComputer)
    RefreshPicker(widgets.lobbyLevel, t.level or "normal", host)
    local full = #t.seats >= G.maxP
    widgets.inviteLabel:SetShown(host)
    widgets.inviteBox:SetShown(host and not full)
    widgets.invite:SetShown(host and not full)
    widgets.inviteGroup:SetShown(host and not full)
    widgets.addComputer:SetShown(host and not full)
    widgets.start:SetShown(host)
    widgets.start:SetEnabled(MT.CanStart())
end

function U.Board(key)
    if not boards[key] then
        local B = MT.Boards[key]
        local f = CreateFrame("Frame", nil, widgets.boardArea)
        f:SetAllPoints()
        boards[key] = B.Build(f)
        boards[key].frame = f
    end
    return boards[key]
end

local function RefreshGame(t)
    local G = MT.Games[t.game]
    for k, b in pairs(boards) do b.frame:SetShown(k == t.game) end
    local board = U.Board(t.game)
    board.frame:Show()
    local own = MT.Boards[t.game].ownPlates
    PlaceBoard(own)
    local turn = t.status == "playing" and G.Turn(t.state)
    local waiting = t.status == "playing" and G.Waiting and G.Waiting(t.state)
    for i, pl in ipairs(widgets.plates) do
        if own or not t.seats[i] then pl:Hide(); K.PlateTurn(pl, false)
        else
            K.SetPlate(pl, t, i)
            K.PlateTurn(pl, turn == i and not waiting)
        end
    end
    if t.status == "over" then
        widgets.status:SetText(G.name .. ": game over")
    elseif waiting then
        local mineToo = false
        for _, s in ipairs(waiting) do if s == MT.MySeat() then mineToo = true end end
        widgets.status:SetText(G.name .. (mineToo and ": your pick" or ""))
    elseif turn == MT.MySeat() then
        widgets.status:SetText("Your turn")
    elseif turn then
        widgets.status:SetText(U.SeatName(t, turn) .. "'s turn")
    end
    if t.status == "over" then
        local r = t.state.result
        local text = t.ended or MT.lastNotice or ""
        if r and not t.ended then
            local seat, won = MT.MySeat(), false
            for _, w in ipairs(r.winners) do if w == seat then won = true end end
            if #r.winners == 0 then text = "A draw."
            elseif won then text = #r.winners > 1 and "You share the win!" or "You win!"
            else
                local names = {}
                for _, w in ipairs(r.winners) do names[#names + 1] = U.SeatName(t, w) end
                text = table.concat(names, " and ") .. " won."
            end
        end
        widgets.result:SetText(text)
    else
        widgets.result:SetText("")
    end
    widgets.rematch:SetShown(MT.CanRematch())
    MT.Boards[t.game].Update(board, t)
end

-- 0.2.3: a part of the window that fails says so once in chat (send it to the developer)
-- instead of quietly leaving the whole window stuck.
local told = {}
function U.Safely(what, f, ...)
    local ok, err = xpcall(f, function(e) return tostring(e) .. ((debugstack and ("\n" .. debugstack(2, 6, 0))) or "") end, ...)
    MT.lastDraw = { at = GetTime(), what = what, ok = ok }
    if not ok then
        if MT.Caught then MT.Caught("drawing the " .. what, err) end
        err = tostring(err):match("^[^\n]*")
        if not told[err] then
            told[err] = true
            MT.Notice("|cffff6060something went wrong drawing the " .. what .. "|r (please send this to MilkMan): " .. err)
        end
    end
    return ok
end

function U.Refresh()
    if not win then return end
    U.Safely("window", RefreshInner)
end

RefreshInner = function()
    local t = MT.table
    if not t then Show("home"); RefreshHome()
    elseif t.status == "joining" then
        Show("joining")
        widgets.joiningText:SetText("Joining " .. U.Name(t.host) .. "'s " .. MT.Games[t.game].name .. " table...")
    elseif t.status == "lobby" then Show("lobby"); RefreshLobby(t)
    else Show("game"); RefreshGame(t) end
    -- open the window when a game starts; tell a player with it closed that it's their turn
    local status = t and t.status
    if status == "playing" and prevStatus ~= "playing" then win:Show() end
    if status == "playing" and t.state then
        local G = MT.Games[t.game]
        if G.Turn(t.state) == MT.MySeat() and prevTurnSeq ~= t.seq then
            prevTurnSeq = t.seq
            if not win:IsShown() then MT.Notice("Your turn in " .. G.name .. ". /table to play.") end
        end
    end
    prevStatus = status
end
MT.Refresh = U.Refresh

function U.View() return view end
function U.GameTiles() return tiles end
function U.Widgets() return widgets end
function U.Toggle()
    if win:IsShown() then win:Hide() else win:Show(); U.Refresh() end
end

-- the invite pop-up -----------------------------------------------------------
local pop
local function BuildInvite()
    pop = CreateFrame("Frame", "MilkTableInvite", UIParent, "BackdropTemplate")
    pop:SetSize(320, 96)
    pop:SetPoint("TOP", 0, -140)
    pop:SetFrameStrata("DIALOG")
    if pop.SetBackdrop then
        pop:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 } })
    end
    pop.text = U.Text(pop, "GameFontHighlight", "", 290)
    pop.text:SetPoint("TOP", 0, -18)
    pop.text:SetJustifyH("CENTER")
    pop.join = U.Btn(pop, "Join", 110, 24, function() pop:Hide(); MT.AcceptInvite(); win:Show(); U.Refresh() end)
    pop.join:SetPoint("BOTTOMLEFT", 30, 14)
    pop.no = U.Btn(pop, "No thanks", 110, 24, function() pop:Hide(); MT.DeclineInvite() end)
    pop.no:SetPoint("BOTTOMRIGHT", -30, 14)
    pop:SetScript("OnUpdate", function(self)
        if self.until_ and GetTime() > self.until_ then self:Hide(); MT.invite = nil end
    end)
    pop:Hide()
end

function MT.ShowInvite(inv)
    pop.text:SetText(U.Name(inv.host) .. " invites you to " .. MT.Games[inv.game].name .. ".")
    pop.until_ = GetTime() + 60
    pop:Show()
    if PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK then pcall(PlaySound, SOUNDKIT.READY_CHECK) end
end

-- the small button ----------------------------------------------------------------
local button
local function BuildButton()
    button = CreateFrame("Button", "MilkTableButton", UIParent)
    button:SetSize(32, 32)
    local pos = MT.db.buttonPos
    if type(pos) == "table" and pos[1] then button:SetPoint(pos[1], UIParent, pos[1], pos[2] or 0, pos[3] or 0)
    else button:SetPoint("CENTER", UIParent, "CENTER", 260, -200) end
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self) self:StartMoving() end)
    button:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self.draggedAt = GetTime()
        local point, _, _, x, y = self:GetPoint()
        MT.db.buttonPos = { point, x, y }
    end)
    button:SetScript("OnClick", function(self)
        if self.draggedAt and GetTime() - self.draggedAt < 0.3 then return end
        U.Toggle()
    end)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture("Interface\\Icons\\INV_Misc_Dice_02")
    local hl = U.Box(button, "HIGHLIGHT", 1, 1, 1, 0.2)
    hl:SetAllPoints()
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("MilkTable")
        GameTooltip:AddLine("Click for games with friends. Drag to move.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetShown(MT.db.shown ~= false)
end

-- /table debug: what MilkTable sent and heard, its errors and the table, in a box to copy (Ctrl+A, Ctrl+C).
local dbg
function U.ShowDebug()
    if not dbg then
        dbg = CreateFrame("Frame", "MilkTableDebug", UIParent, "BackdropTemplate")
        dbg:SetSize(620, 420)
        dbg:SetPoint("CENTER")
        dbg:SetFrameStrata("DIALOG")
        dbg:SetMovable(true); dbg:EnableMouse(true); dbg:RegisterForDrag("LeftButton")
        dbg:SetScript("OnDragStart", dbg.StartMoving); dbg:SetScript("OnDragStop", dbg.StopMovingOrSizing)
        if dbg.SetBackdrop then
            dbg:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                edgeSize = 14, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        end
        local title = dbg:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 12, -10)
        title:SetText("MilkTable troubleshooting: Ctrl+A then Ctrl+C to copy, and send it over")
        local scroll = CreateFrame("ScrollFrame", "MilkTableDebugScroll", dbg, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, -32)
        scroll:SetPoint("BOTTOMRIGHT", -32, 44)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(560)
        edit:SetAutoFocus(false)
        edit:SetScript("OnEscapePressed", function() dbg:Hide() end)
        scroll:SetScrollChild(edit)
        dbg.edit = edit
        local again = U.Btn(dbg, "Refresh", 100, 24, function() edit:SetText(MT.DebugText()); edit:HighlightText() end)
        again:SetPoint("BOTTOMLEFT", 12, 12)
        local close = U.Btn(dbg, "Close", 100, 24, function() dbg:Hide() end)
        close:SetPoint("BOTTOMRIGHT", -12, 12)
    end
    dbg.edit:SetText(MT.DebugText())
    dbg:Show()
    dbg.edit:SetFocus()
    dbg.edit:HighlightText()
end

SLASH_MILKTABLE1 = "/table"
SLASH_MILKTABLE2 = "/milktable"
SlashCmdList.MILKTABLE = function(msg)
    msg = strtrim and strtrim((msg or ""):lower()) or (msg or ""):lower()
    if msg == "hide" then
        MT.db.shown = false; button:Hide()
        MT.Notice("Button hidden. /table show brings it back; /table still opens the games.")
    elseif msg == "show" then
        MT.db.shown = true; button:Show()
    elseif msg == "debug" then
        U.ShowDebug()
    else
        win:Show(); U.Refresh()
    end
end

local oldReady = MT.OnReady
function MT.OnReady()
    if oldReady then oldReady() end
    BuildWindow()
    BuildInvite()
    BuildButton()
    U.Refresh()
end
