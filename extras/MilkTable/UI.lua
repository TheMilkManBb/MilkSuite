-- MilkTable: the small button, the window (games, lobby, board), the invite
-- pop-up and /table. Flat and simple, no animations.
local _, MT = ...
local U = {}
MT.UI = U

local W, H = 560, 470
local win, panels, widgets, tiles = nil, {}, {}, {}
local view
local prevStatus, prevTurnSeq

U.SEAT_COLOURS = { { 0.9, 0.3, 0.3 }, { 0.95, 0.8, 0.2 }, { 0.35, 0.6, 1 }, { 0.4, 0.85, 0.4 } }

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
    if n == MT.Me() then return "You" end
    if t.ai[i] and not MT.IsComputer(n) then return MT.Short(n) .. " (computer)" end
    return MT.Short(n)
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
    local hint = U.Text(p, "GameFontNormal", "Pick a game, then invite friends. Everyone playing needs MilkTable.", W - 30)
    hint:SetPoint("TOPLEFT", 4, -2)
    for i, key in ipairs(MT.GameOrder) do
        local G = MT.Games[key]
        local tile = CreateFrame("Button", nil, p)
        tile:SetSize(W - 40, 74)
        tile:SetPoint("TOPLEFT", 4, -26 - (i - 1) * 82)
        local bg = U.Box(tile, "BACKGROUND", 1, 1, 1, 0.06)
        bg:SetAllPoints()
        local hl = U.Box(tile, "HIGHLIGHT", 1, 1, 1, 0.08)
        hl:SetAllPoints()
        tile.icon = U.Box(tile, "ARTWORK", unpack(U.SEAT_COLOURS[i]))
        tile.icon:SetSize(8, 58)
        tile.icon:SetPoint("LEFT", 8, 0)
        tile.title = U.Text(tile, "GameFontNormalLarge", G.name)
        tile.title:SetPoint("TOPLEFT", 26, -10)
        local players = G.minP == G.maxP and (G.minP .. " players") or (G.minP .. "-" .. G.maxP .. " players")
        tile.players = U.Text(tile, "GameFontDisableSmall", players)
        tile.players:SetPoint("LEFT", tile.title, "RIGHT", 10, 0)
        tile.about = U.Text(tile, "GameFontHighlightSmall", G.about, W - 90)
        tile.about:SetPoint("TOPLEFT", 26, -32)
        tile.stats = U.Text(tile, "GameFontDisableSmall", "")
        tile.stats:SetPoint("BOTTOMLEFT", 26, 8)
        tile.key = key
        tile:SetScript("OnClick", function() MT.Host(key) end)
        tiles[i] = tile
    end
    local testing = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
    testing:SetSize(22, 22)
    testing:SetPoint("BOTTOMLEFT", 0, 0)
    testing:SetScript("OnClick", function(self) MT.db.aiTesting = self:GetChecked() and true or false; U.Refresh() end)
    local tl = U.Text(p, "GameFontHighlightSmall", "Computer players (for testing)")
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
        r:SetSize(260, 26)
        r:SetPoint("TOPLEFT", 4, -76 - (i - 1) * 30)
        r.swatch = U.Box(r, "ARTWORK", unpack(U.SEAT_COLOURS[i]))
        r.swatch:SetSize(14, 14)
        r.swatch:SetPoint("LEFT", 2, 0)
        r.name = U.Text(r, "GameFontHighlight", "")
        r.name:SetPoint("LEFT", 24, 0)
        r.remove = U.Btn(r, "X", 24, 20, function() MT.RemoveSeat(i) end)
        r.remove:SetPoint("RIGHT", 0, 0)
        seatRows[i] = r
    end
    -- invites (host)
    local inv = U.Text(p, "GameFontNormal", "Invite")
    inv:SetPoint("TOPLEFT", 300, -56)
    widgets.inviteLabel = inv
    local box = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    box:SetSize(150, 20)
    box:SetPoint("TOPLEFT", 306, -78)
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
    widgets.inviteGroup:SetPoint("TOPLEFT", 300, -106)
    widgets.addComputer = U.Btn(p, "+ Computer (testing)", 150, 22, function() MT.AddComputer() end)
    widgets.addComputer:SetPoint("TOPLEFT", 300, -134)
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
    widgets.boardArea = CreateFrame("Frame", nil, p)
    widgets.boardArea:SetPoint("TOPLEFT", 0, -26)
    widgets.boardArea:SetPoint("BOTTOMRIGHT", 0, 30)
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
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        win:SetBackdropColor(0.07, 0.07, 0.09, 0.96)
    end
    local pos = MT.db.winPos
    if type(pos) == "table" and pos[1] then win:ClearAllPoints(); win:SetPoint(pos[1], UIParent, pos[1], pos[2] or 0, pos[3] or 0) end
    tinsert(UISpecialFrames, "MilkTableWindow")
    local title = U.Text(win, "GameFontNormalLarge", "MilkTable")
    title:SetPoint("TOPLEFT", 14, -12)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    win:Hide()
    BuildHome(); BuildLobby(); BuildJoining(); BuildGame()
end

-- showing the right thing ---------------------------------------------------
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
        end
    end
    local full = #t.seats >= G.maxP
    widgets.inviteLabel:SetShown(host)
    widgets.inviteBox:SetShown(host and not full)
    widgets.invite:SetShown(host and not full)
    widgets.inviteGroup:SetShown(host and not full)
    widgets.addComputer:SetShown(host and MT.db.aiTesting and not full)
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
    local turn = t.status == "playing" and G.Turn(t.state)
    if t.status == "over" then
        widgets.status:SetText(G.name .. ": game over")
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

function U.Refresh()
    if not win then return end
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

SLASH_MILKTABLE1 = "/table"
SLASH_MILKTABLE2 = "/milktable"
SlashCmdList.MILKTABLE = function(msg)
    msg = strtrim and strtrim((msg or ""):lower()) or (msg or ""):lower()
    if msg == "hide" then
        MT.db.shown = false; button:Hide()
        MT.Notice("Button hidden. /table show brings it back; /table still opens the games.")
    elseif msg == "show" then
        MT.db.shown = true; button:Show()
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
